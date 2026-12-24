import math
import struct
import threading

from onegram import jvm
from onegram.emulation import java_lang
from onegram.emulation.java_lang_core import Enum, String, define_enum
from onegram.jcollections import ArrayList, HashMap, jstr
from onegram.jvm import JavaObject, java_class, java_interface

VECTOR_CONSTRUCTOR = 0x1cb5c415
BOOL_TRUE = 0x997275b5
BOOL_FALSE = 0xbc799737
CONTAINER_PACKAGES = {'TLRPC': 'org.telegram.tgnet', 'TL_legacy_message': 'org.telegram.tgnet.tl.legacy'}
DEFAULT_PACKAGE = 'org.telegram.tgnet.tl'
LAYER = 0
class _LazyClasses(dict):
    def __missing__(self, key):
        if key not in _rows:
            raise KeyError(key)
        return _materialize(key)

    def __contains__(self, key):
        return key in _rows

    def __iter__(self):
        return iter(_rows)

    def __len__(self):
        return len(_rows)

    def keys(self):
        return _rows.keys()

    def get(self, key, default=None):
        return self[key] if key in _rows else default

    def items(self):
        return ((key, self[key]) for key in _rows)

    def values(self):
        return (self[key] for key in _rows)

    def copy(self):
        return {key: self[key] for key in _rows}


class _LazyMembers(dict):
    def __getitem__(self, name):
        value = dict.__getitem__(self, name)
        return CLASSES[value] if isinstance(value, str) else value

    def get(self, name, default=None):
        return self[name] if dict.__contains__(self, name) else default

    def items(self):
        return ((name, self[name]) for name in self)

    def values(self):
        return (self[name] for name in self)


class _LazyDispatch(dict):
    def __getitem__(self, constructor):
        return CLASSES[dict.__getitem__(self, constructor)]

    def get(self, constructor, default=None):
        return self[constructor] if dict.__contains__(self, constructor) else default

    def items(self):
        return ((constructor, self[constructor]) for constructor in self)

    def values(self):
        return (self[constructor] for constructor in self)


class _DeferredInit(tuple):
    @staticmethod
    def _resolve(step):
        kind, name, value = step
        if kind == 3 and isinstance(value, str):
            return kind, name, CLASSES[value]
        return step

    def __iter__(self):
        return (self._resolve(step) for step in tuple.__iter__(self))

    def __getitem__(self, index):
        if isinstance(index, slice):
            return tuple(self)[index]
        return self._resolve(tuple.__getitem__(self, index))

    def __eq__(self, other):
        return tuple(self) == tuple(other) if isinstance(other, tuple) else False

    __hash__ = None


class _ContainerMeta(jvm.JavaType):
    def __getattr__(cls, name):
        members = _container_members.get(cls.__name__)
        if members is None or name not in members:
            return super().__getattr__(name)
        value = members[name]
        setattr(cls, name, value)
        return value

    def __dir__(cls):
        return sorted(set(type.__dir__(cls)) | set(_container_members.get(cls.__name__, ())))


CLASSES = _LazyClasses()
CONTAINERS = {}
EXTERNAL_PACKAGES = {}
_registry = {}
_methods = {}
_types = {}
_hookable = ()
_install_lock = threading.RLock()
_installed = False
_external = {}
_container_members = {}
_rows = {}
_java_names = {}
_java_aliases = {}
_functions = {}
_message_key = None


def _exc(name, message=None):
    cls = jvm.require_class(name)._python_class
    return cls(message) if message is not None else cls()


def _file_log():
    return jvm.require_class('org.telegram.messenger.FileLog')._python_class


def _build_vars():
    return jvm.require_class('org.telegram.messenger.BuildVars')._python_class


def _log_error(message, error=None):
    if _build_vars().LOGS_ENABLED:
        log = _file_log()
        log.e(message)
        if error is not None:
            log.e(error)


def int32(value):
    value &= 0xffffffff
    return value - 0x100000000 if value & 0x80000000 else value


def int64(value):
    value &= 0xffffffffffffffff
    return value - 0x10000000000000000 if value & 0x8000000000000000 else value


def int16(value):
    value &= 0xffff
    return value - 0x10000 if value & 0x8000 else value


def int8(value):
    value &= 0xff
    return value - 0x100 if value & 0x80 else value


def ushr32(value, count):
    return int32((value & 0xffffffff) >> (count & 31))


def ushr64(value, count):
    return int64((value & 0xffffffffffffffff) >> (count & 63))


def idiv(left, right):
    if right == 0:
        raise _exc('java.lang.ArithmeticException', 'divide by zero')
    quotient = abs(left) // abs(right)
    return quotient if (left < 0) == (right < 0) else -quotient


def irem(left, right):
    if right == 0:
        raise _exc('java.lang.ArithmeticException', 'divide by zero')
    return left - idiv(left, right) * right


def fdiv(left, right):
    left = float(left)
    right = float(right)
    if right == 0.0:
        if left == 0.0 or math.isnan(left):
            return math.nan
        return math.copysign(math.inf, left) * math.copysign(1.0, right)
    return left / right


def frem(left, right):
    left = float(left)
    right = float(right)
    if right == 0.0 or math.isinf(left) or math.isnan(left) or math.isnan(right):
        return math.nan
    return math.fmod(left, right)


def d2i(value):
    if math.isnan(value):
        return 0
    if value >= 2147483647:
        return 2147483647
    if value <= -2147483648:
        return -2147483648
    return int(value)


def d2l(value):
    if math.isnan(value):
        return 0
    if value >= 9223372036854775807:
        return 9223372036854775807
    if value <= -9223372036854775808:
        return -9223372036854775808
    return int(value)


float32 = jvm.float32


def math_max(left, right):
    return left if left >= right else right


def math_min(left, right):
    return left if left <= right else right


def math_abs(value):
    return -value if value < 0 else value


def text_is_empty(value):
    return value is None or len(value) == 0


def external_class(name):
    cls = _external.get(name)
    if cls is None:
        cls = jvm.require_class(name)._python_class
        _external[name] = cls
    return cls


def exception_types(*names):
    return tuple(external_class(name) for name in names)


def monitor(instance):
    from onegram import jthreads
    return jthreads.monitor(instance)


def _java_name(cls):
    for klass in getattr(cls, '__mro__', ()):
        java = klass.__dict__.get('__javaclass__')
        if java is not None:
            return java.getName()
    return getattr(cls, '__name__', str(cls))


def checked_cast(cls, value):
    if value is not None and not isinstance(value, cls):
        raise _exc('java.lang.ClassCastException', '%s cannot be cast to %s' % (_java_name(type(value)), _java_name(cls)))
    return value


def reference_cast(name, value):
    if value is None:
        return None
    return jvm.require_class(name).cast(value)


def instance_of(value, name):
    return jvm.require_class(name).isInstance(value)


def new_array(component, size_or_items):
    if isinstance(size_or_items, int):
        if size_or_items < 0:
            raise _exc('java.lang.NegativeArraySizeException', str(size_or_items))
        if component == 'byte':
            return jvm.array_type('byte')(size_or_items)
        if component in ('int', 'long', 'short', 'float', 'double'):
            default = 0
        elif component == 'char':
            default = '\0'
        elif component == 'boolean':
            default = False
        else:
            default = None
        return jvm.array_type(component)([default] * size_or_items)
    if component == 'byte':
        return jvm.array_type('byte')(size_or_items)
    return jvm.array_type(component)(size_or_items)


def new_string(*arguments):
    return String(*arguments)


def clone_array(value):
    if isinstance(value, (bytes, bytearray)):
        return bytes(value)
    return type(value)(value)


@java_class('org.telegram.tgnet.TLDataSourceType')
class TLDataSourceType(Enum):
    pass


define_enum(TLDataSourceType, ('UNKNOWN', 'NETWORK'))
_SILENT_PARSE = (int32(0xcd78e586), int32(0xd18be2ef), int32(0xf35c6d01))


@java_class('org.telegram.tgnet.TLParseException')
class TLParseException(java_lang.RuntimeException):
    java_name = 'org.telegram.tgnet.TLParseException'

    @staticmethod
    def doThrowOrLog(stream, tlTypeName, constructorId, throwEnabled):
        source = stream.getDataSourceType() if stream is not None else None
        message = "can't parse magic %x in %s. Source: %s" % (constructorId & 0xffffffff, tlTypeName, jstr(source))
        failure = TLParseException(message)
        constructor = int32(constructorId)
        _file_log().e(failure, constructor != _SILENT_PARSE[0])
        if _build_vars().DEBUG_VERSION and constructor not in _SILENT_PARSE:
            center = external_class('org.telegram.messenger.NotificationCenter')
            external_class('org.telegram.messenger.AndroidUtilities').runOnUIThread(
                lambda: center.getGlobalInstance().postNotificationName(center.tlSchemeParseException, failure))
        if throwEnabled:
            raise failure


def _abstract_method(owner, name):
    def abstract(self, *arguments):
        raise _exc('java.lang.AbstractMethodError', 'abstract method "%s.%s"' % (owner, name))
    abstract.__name__ = name
    return abstract


def _interface(name, methods):
    namespace = {method: _abstract_method(name, method) for method in methods}
    namespace['__module__'] = __name__
    return java_interface(name)(type(name.rpartition('.')[2], (JavaObject,), namespace))


InputSerializedData = _interface('org.telegram.tgnet.InputSerializedData', (
    'getDataSourceType', 'readBool', 'readInt32', 'readInt64', 'readByte', 'readBytes', 'readData', 'readString', 'readByteArray',
    'readFloat', 'readDouble', 'readByteBuffer', 'length', 'skip', 'getPosition', 'remaining'))
OutputSerializedData = _interface('org.telegram.tgnet.OutputSerializedData', (
    'writeInt32', 'writeInt64', 'writeBool', 'writeBytes', 'writeByte', 'writeString', 'writeByteArray', 'writeFloat', 'writeDouble',
    'writeByteBuffer', 'skip', 'getPosition'))


@java_class('org.telegram.tgnet.AbstractSerializedData')
class AbstractSerializedData(InputSerializedData, OutputSerializedData):
    def __init__(self):
        self._data_source_type = TLDataSourceType.UNKNOWN

    def setDataSourceType(self, dataSourceType):
        self._data_source_type = dataSourceType

    def getDataSourceType(self):
        return self._data_source_type


def _bytes(value):
    if isinstance(value, (bytes, bytearray)):
        return bytes(value)
    return bytes(item & 0xff for item in value)


def _signed_bytes(data):
    return jvm.array_type('byte')([value - 256 if value > 127 else value for value in data])


def _fill(target, data):
    if isinstance(target, bytearray):
        target[:len(data)] = data
        return
    for index, value in enumerate(data):
        target[index] = value - 256 if value > 127 else value


def _read_fully(stream, size):
    array = jvm.array_type('byte')([0] * size)
    external_class('java.io.DataInputStream')(stream).readFully(array)
    return _bytes(array)


@java_class('org.telegram.tgnet.SerializedData')
class SerializedData(AbstractSerializedData):
    def __init__(self, *arguments):
        AbstractSerializedData.__init__(self)
        self.isOut = True
        self._out = None
        self._in = None
        self._in_position = 0
        self._just_calc = False
        self._len = 0
        if not arguments:
            self._out = bytearray()
            return
        value = arguments[0]
        if isinstance(value, bool):
            if not value:
                self._out = bytearray()
            self._just_calc = value
            return
        if isinstance(value, int):
            self._out = bytearray()
            return
        if isinstance(value, (bytes, bytearray, memoryview, jvm.JavaArray)):
            self._set(_bytes(value))
            return
        if isinstance(value, external_class('java.io.File')):
            stream = external_class('java.io.FileInputStream')(value)
            data = _read_fully(stream, int(value.length()))
            stream.close()
            self._set(data)
            return
        self._set(_read_fully(value, int(value.available())))

    def _set(self, data):
        self.isOut = False
        self._in = data
        self._in_position = 0
        self._len = 0

    def set(self, newData):
        self._set(_bytes(newData))

    def cleanup(self):
        self._in = None
        self._out = None

    def _next_byte(self):
        data = self._in
        position = self._in_position
        if position >= len(data):
            return -1
        self._in_position = position + 1
        return data[position]

    def _put(self, data):
        if self._out is None:
            raise _exc('java.lang.NullPointerException')
        self._out.extend(data)

    def writeInt32(self, x):
        if not self._just_calc:
            try:
                self._put(struct.pack('<I', x & 0xffffffff))
            except Exception as error:
                _log_error('write int32 error', error)
        else:
            self._len += 4

    def writeInt64(self, i):
        if not self._just_calc:
            try:
                self._put(struct.pack('<Q', i & 0xffffffffffffffff))
            except Exception as error:
                _log_error('write int64 error', error)
        else:
            self._len += 8

    def writeBool(self, value):
        if not self._just_calc:
            self.writeInt32(BOOL_TRUE if value else BOOL_FALSE)
        else:
            self._len += 4

    def writeBytes(self, b, *arguments):
        try:
            data = _bytes(b)
            if arguments:
                offset, count = int(arguments[0]), int(arguments[1])
                if offset < 0 or count < 0 or offset + count > len(data):
                    raise _exc('java.lang.IndexOutOfBoundsException')
                data = data[offset:offset + count]
            if not self._just_calc:
                self._put(data)
            else:
                self._len += len(data)
        except Exception as error:
            _log_error('write bytes error' if arguments else 'write raw error', error)

    def writeByte(self, i):
        try:
            if not self._just_calc:
                self._put(bytes((int(i) & 0xff,)))
            else:
                self._len += 1
        except Exception as error:
            _log_error('write byte error', error)

    def _write_counted(self, data):
        count = len(data)
        if count > 0xffffff:
            raise ValueError('TL byte array exceeds 24-bit length')
        if count <= 253:
            header = bytes((count,))
        else:
            header = bytes((254, count & 0xff, (count >> 8) & 0xff, (count >> 16) & 0xff))
        padding = (4 - (count + len(header)) % 4) % 4
        if not self._just_calc:
            self._put(header)
            self._put(data)
            self._put(bytes(padding))
        else:
            self._len += len(header) + count + padding

    def writeByteArray(self, b, *arguments):
        try:
            if b is None:
                raise _exc('java.lang.NullPointerException')
            data = _bytes(b)
            if arguments:
                offset, count = int(arguments[0]), int(arguments[1])
                if offset < 0 or count < 0 or offset + count > len(data):
                    raise _exc('java.lang.IndexOutOfBoundsException')
                data = data[offset:offset + count]
            self._write_counted(data)
        except Exception as error:
            _log_error('write byte array error', error)
            raise

    def writeString(self, s):
        try:
            if s is None:
                raise _exc('java.lang.NullPointerException')
            self.writeByteArray(s.encode('utf-8', 'surrogatepass'))
        except Exception as error:
            _log_error('write string error', error)
            raise

    def writeDouble(self, d):
        self.writeInt64(struct.unpack('<q', struct.pack('<d', float(d)))[0])

    def writeFloat(self, d):
        self.writeInt32(struct.unpack('<i', struct.pack('<f', float(d)))[0])

    def writeByteBuffer(self, buffer):
        self.writeByteArray(buffer.toByteArray())

    def readByteBuffer(self, exception):
        return NativeByteBuffer.wrap(self.readByteArray(exception))

    def length(self):
        if not self._just_calc:
            if self.isOut:
                return len(self._out)
            return len(self._in) - self._in_position
        return self._len

    def toByteArray(self):
        return bytes(self._out)

    def skip(self, count):
        if count == 0:
            return
        if not self._just_calc:
            if self._in is not None:
                self._in_position = min(len(self._in), self._in_position + max(0, count))
        else:
            self._len += count

    def getPosition(self):
        return self._len

    def remaining(self):
        if self._in is None:
            return 2147483647
        return len(self._in) - self._in_position

    def readBool(self, exception):
        constructor = self.readInt32(exception)
        if constructor == int32(BOOL_TRUE):
            return True
        if constructor == int32(BOOL_FALSE):
            return False
        if exception:
            raise _exc('java.lang.RuntimeException', 'Not bool value!')
        if _build_vars().LOGS_ENABLED:
            _file_log().e('Not bool value!')
        return False

    def readByte(self, exception):
        try:
            data = self._in
            if data is None:
                raise _exc('java.lang.NullPointerException')
            if self._in_position >= len(data):
                raise _exc('java.io.EOFException')
            value = data[self._in_position]
            self._in_position += 1
            self._len += 1
            return value - 256 if value > 127 else value
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read byte error') from error
            _log_error('read byte error', error)
        return 0

    def readBytes(self, b, exception):
        try:
            if self._in is None:
                raise _exc('java.lang.NullPointerException')
            if len(b) > self.remaining():
                raise _exc('java.io.EOFException')
            chunk = self._in[self._in_position:self._in_position + len(b)]
            self._in_position += len(b)
            _fill(b, chunk)
            self._len += len(b)
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read bytes error') from error
            _log_error('read bytes error', error)

    def readData(self, count, exception):
        if count < 0 or count > self.remaining():
            if exception:
                raise _exc('java.lang.RuntimeException', 'read data error')
            return b''
        array = bytearray(count)
        self.readBytes(array, exception)
        return bytes(array)

    def _counted(self, failure):
        if self._in is None:
            raise _exc('java.lang.NullPointerException')
        remaining = self.remaining()
        if remaining < 1:
            raise _exc('java.lang.RuntimeException', failure)
        position = self._in_position
        length = self._in[position]
        header = 1
        if length == 255:
            raise _exc('java.lang.RuntimeException', failure)
        if length == 254:
            if remaining < 4:
                raise _exc('java.lang.RuntimeException', failure)
            length = int.from_bytes(self._in[position + 1:position + 4], 'little')
            header = 4
        padding = (-(header + length)) % 4
        if header + length + padding > remaining:
            raise _exc('java.lang.RuntimeException', failure)
        self._in_position += header
        data = self._in[self._in_position:self._in_position + length]
        self._in_position += length + padding
        self._len += header + length + padding
        return data

    def readString(self, exception):
        try:
            return self._counted('string size too big').decode('utf-8', 'replace')
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read string error') from error
            _log_error('read string error', error)
        return None

    def readByteArray(self, exception):
        try:
            return self._counted('byte array size too big')
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read byte array error') from error
            _log_error('read byte array error', error)
        return None

    def readDouble(self, exception):
        return struct.unpack('<d', struct.pack('<q', self.readInt64(exception)))[0]

    def readFloat(self, exception):
        return float32(struct.unpack('<f', struct.pack('<i', self.readInt32(exception)))[0])

    def readInt32(self, exception):
        try:
            data = self._in
            if data is None:
                raise _exc('java.lang.NullPointerException')
            position = self._in_position
            if position + 4 > len(data):
                raise _exc('java.io.EOFException')
            self._in_position = position + 4
            self._len += 4
            return struct.unpack_from('<i', data, position)[0]
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read int32 error') from error
            _log_error('read int32 error', error)
        return 0

    def readInt64(self, exception):
        try:
            data = self._in
            if data is None:
                raise _exc('java.lang.NullPointerException')
            position = self._in_position
            if position + 8 > len(data):
                raise _exc('java.io.EOFException')
            self._in_position = position + 8
            self._len += 8
            return struct.unpack_from('<q', data, position)[0]
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read int64 error') from error
            _log_error('read int64 error', error)
        return 0


@java_class('org.telegram.tgnet.NativeByteBuffer')
class NativeByteBuffer(AbstractSerializedData):
    def __init__(self, value):
        AbstractSerializedData.__init__(self)
        self.address = 0
        self.buffer = None
        self.reused = True
        self._just_calc = False
        self._len = 0
        if isinstance(value, bool):
            self._just_calc = value
            return
        size = int(value)
        if size < 0:
            raise _exc('java.lang.Exception', 'invalid NativeByteBuffer size')
        self.buffer = external_class('java.nio.ByteBuffer').allocateDirect(size)
        self.buffer.position(0)
        self.buffer.limit(size)
        self.buffer.order(external_class('java.nio.ByteOrder').LITTLE_ENDIAN)

    @staticmethod
    def wrap(data):
        if data is None:
            return None
        result = NativeByteBuffer(len(data))
        result.buffer.put(_signed_bytes(_bytes(data)))
        result.buffer.position(0)
        result.reused = False
        return result

    def position(self, *arguments):
        if not arguments:
            return self.buffer.position()
        self.buffer.position(int(arguments[0]))

    def capacity(self):
        return self.buffer.capacity()

    def limit(self, *arguments):
        if not arguments:
            return self.buffer.limit()
        self.buffer.limit(int(arguments[0]))

    def put(self, buff):
        self.buffer.put(buff)

    def rewind(self):
        if self._just_calc:
            self._len = 0
        else:
            self.buffer.rewind()

    def compact(self):
        self.buffer.compact()

    def hasRemaining(self):
        return self.buffer.hasRemaining()

    def writeInt32(self, x):
        try:
            if not self._just_calc:
                self.buffer.putInt(int32(x))
            else:
                self._len += 4
        except Exception as error:
            _log_error('write int32 error', error)

    def writeInt64(self, x):
        try:
            if not self._just_calc:
                self.buffer.putLong(int64(x))
            else:
                self._len += 8
        except Exception as error:
            _log_error('write int64 error', error)

    def writeFloat(self, f):
        try:
            if not self._just_calc:
                self.buffer.putInt(struct.unpack('<i', struct.pack('<f', float(f)))[0])
            else:
                self._len += 4
        except Exception as error:
            _log_error('write float error', error)

    def writeBool(self, value):
        if not self._just_calc:
            self.writeInt32(BOOL_TRUE if value else BOOL_FALSE)
        else:
            self._len += 4

    def writeBytes(self, b, *arguments):
        if isinstance(b, NativeByteBuffer):
            if self._just_calc:
                self._len += b.limit()
            else:
                b.rewind()
                self.buffer.put(b.buffer)
            return
        try:
            data = _bytes(b)
            if arguments:
                offset, count = int(arguments[0]), int(arguments[1])
                if not self._just_calc:
                    self.buffer.put(_signed_bytes(data), offset, count)
                else:
                    self._len += count
                return
            if not self._just_calc:
                self.buffer.put(_signed_bytes(data))
            else:
                self._len += len(data)
        except Exception as error:
            _log_error('write bytes error' if arguments else 'write raw error', error)

    def writeByte(self, b):
        try:
            if not self._just_calc:
                self.buffer.put(int8(int(b)))
            else:
                self._len += 1
        except Exception as error:
            _log_error('write byte error', error)

    def writeString(self, s):
        if s is None:
            if _build_vars().LOGS_ENABLED:
                _file_log().e(_exc('java.lang.Throwable'))
            s = ''
        try:
            self.writeByteArray(s.encode('utf-8', 'surrogatepass'))
        except Exception as error:
            _log_error('write string error', error)
            raise

    def _put_counted(self, length, payload):
        if length > 0xffffff:
            raise ValueError('TL byte array exceeds 24-bit length')
        if length <= 253:
            header = (length,)
        else:
            header = (254, length & 0xff, (length >> 8) & 0xff, (length >> 16) & 0xff)
        padding = (4 - (length + len(header)) % 4) % 4
        if self._just_calc:
            self._len += len(header) + length + padding
            return
        for value in header:
            self.buffer.put(int8(value))
        payload()
        for _ in range(padding):
            self.buffer.put(0)

    def writeByteArray(self, b, *arguments):
        try:
            data = _bytes(b)
            if arguments:
                offset, count = int(arguments[0]), int(arguments[1])
                data = data[offset:offset + count]
            self._put_counted(len(data), lambda: self.buffer.put(_signed_bytes(data)))
        except Exception as error:
            _log_error('write byte array error', error)
            raise

    def writeDouble(self, d):
        self.writeInt64(struct.unpack('<q', struct.pack('<d', float(d)))[0])

    def writeByteBuffer(self, b):
        try:
            length = b.limit()

            def payload():
                b.rewind()
                self.buffer.put(b.buffer)
            self._put_counted(length, payload)
        except Exception as error:
            _file_log().e(error)

    def getIntFromByte(self, b):
        return b if b >= 0 else b + 256

    def length(self):
        if not self._just_calc:
            return self.buffer.position()
        return self._len

    def skip(self, count):
        if count == 0:
            return
        if not self._just_calc:
            self.buffer.position(self.buffer.position() + count)
        else:
            self._len += count

    def getPosition(self):
        return self.buffer.position()

    def readByte(self, exception):
        try:
            return self.buffer.get()
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read byte error') from error
            _log_error('read byte error', error)
        return 0

    def readInt32(self, exception):
        try:
            return self.buffer.getInt()
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read int32 error') from error
            _log_error('read int32 error', error)
        return 0

    def readFloat(self, exception):
        try:
            return float32(struct.unpack('<f', struct.pack('<i', self.buffer.getInt()))[0])
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read float error') from error
            _log_error('read float error', error)
        return 0.0

    def readBool(self, exception):
        constructor = self.readInt32(exception)
        if constructor == int32(BOOL_TRUE):
            return True
        if constructor == int32(BOOL_FALSE):
            return False
        if exception:
            raise _exc('java.lang.RuntimeException', 'Not bool value!')
        if _build_vars().LOGS_ENABLED:
            _file_log().e('Not bool value!')
        return False

    def readInt64(self, exception):
        try:
            return self.buffer.getLong()
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read int64 error') from error
            _log_error('read int64 error', error)
        return 0

    def readBytes(self, b, *arguments):
        exception = arguments[-1]
        try:
            if len(arguments) == 3:
                offset, count = int(arguments[0]), int(arguments[1])
            else:
                offset, count = 0, len(b)
            target = jvm.array_type('byte')([0] * count)
            self.buffer.get(target)
            data = _bytes(target)
            if offset == 0 and count == len(b):
                _fill(b, data)
            else:
                for index, value in enumerate(data):
                    b[offset + index] = value - 256 if value > 127 and not isinstance(b, bytearray) else value
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read raw error') from error
            _log_error('read raw error', error)

    def hex(self):
        try:
            data = self.readData(min(self.limit(), 1024), True)
            return external_class('org.telegram.messenger.Utilities').bytesToHex(data)
        except Exception as error:
            _file_log().e(error)
            return '<err>'

    def readData(self, count, exception):
        if count < 0 or count > self.remaining():
            if exception:
                raise _exc('java.lang.RuntimeException', 'read data error')
            return b''
        array = bytearray(count)
        self.readBytes(array, exception)
        return bytes(array)

    def _counted_length(self, failure):
        length = self.getIntFromByte(self.buffer.get())
        header = 1
        if length == 255:
            raise _exc('java.lang.RuntimeException', failure)
        if length == 254:
            length = self.getIntFromByte(self.buffer.get()) | (self.getIntFromByte(self.buffer.get()) << 8) | (self.getIntFromByte(self.buffer.get()) << 16)
            header = 4
        padding = (-(header + length)) % 4
        if length < 0 or length + padding > self.remaining():
            raise _exc('java.lang.RuntimeException', failure)
        return length, header

    def _skip_padding(self, length, header):
        index = header
        while (length + index) % 4 != 0:
            self.buffer.get()
            index += 1

    def _take(self, length):
        target = jvm.array_type('byte')([0] * length)
        self.buffer.get(target)
        return _bytes(target)

    def readString(self, exception):
        start = self.getPosition()
        try:
            length, header = self._counted_length('string size too big')
            data = self._take(length)
            self._skip_padding(length, header)
            return data.decode('utf-8', 'replace')
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read string error') from error
            _log_error('read string error', error)
            self.position(start)
        return ''

    def readByteArray(self, exception):
        try:
            length, header = self._counted_length('byte array size too big')
            data = self._take(length)
            self._skip_padding(length, header)
            return data
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read byte array error') from error
            _log_error('read byte array error', error)
        return b''

    def readByteBuffer(self, exception):
        try:
            length, header = self._counted_length('byte array size too big')
            result = NativeByteBuffer(length)
            old = self.buffer.limit()
            self.buffer.limit(self.buffer.position() + length)
            result.buffer.put(self.buffer)
            self.buffer.limit(old)
            result.buffer.position(0)
            self._skip_padding(length, header)
            return result
        except Exception as error:
            if exception:
                raise _exc('java.lang.RuntimeException', 'read byte array error') from error
            _log_error('read byte array error', error)
        return None

    def readDouble(self, exception):
        return struct.unpack('<d', struct.pack('<q', self.readInt64(exception)))[0]

    def reuse(self):
        self.reused = True

    def remaining(self):
        return self.buffer.remaining()

    def toByteArray(self):
        view = self.buffer.duplicate()
        view.position(0)
        return self._copy(view, self.buffer.limit())

    @staticmethod
    def _copy(view, count):
        target = jvm.array_type('byte')([0] * count)
        view.get(target)
        return _bytes(target)


def network_stream(data):
    stream = NativeByteBuffer.wrap(data)
    stream.setDataSourceType(TLDataSourceType.NETWORK)
    return stream


K_FLAGS, K_INT, K_LONG, K_DOUBLE, K_STRING, K_BYTES, K_BUFFER, K_INT128, K_INT256, K_BOOL, K_TRUE, K_OBJECT, K_BARE, K_VECTOR, K_QUERY, K_ANY = range(16)
_PRIMITIVE_KINDS = {'#': K_FLAGS, 'int': K_INT, 'long': K_LONG, 'double': K_DOUBLE, 'string': K_STRING, 'bytes': K_BYTES,
                    'buffer': K_BUFFER, 'int128': K_INT128, 'int256': K_INT256, 'Bool': K_BOOL, 'true': K_TRUE}
_OBJECT_KINDS = (K_OBJECT, K_ANY, K_BARE, K_QUERY)
_SCALAR_KINDS = (K_INT, K_LONG, K_DOUBLE, K_BOOL)


class _Param(object):
    __slots__ = ('name', 'kind', 'flags', 'mask', '_target', 'inner', 'boxed', 'text')

    def __init__(self, name, kind, flags, mask, text, target=None, inner=None, boxed=True):
        self.name = name
        self.kind = kind
        self.flags = flags
        self.mask = mask
        self._target = target
        self.inner = inner
        self.boxed = boxed
        self.text = text

    @property
    def target(self):
        return CLASSES[self._target] if isinstance(self._target, str) else self._target


def _compile_type(name, text):
    flags = None
    mask = 0
    original = text
    if '?' in text:
        condition, text = text.split('?', 1)
        flags, bit = condition.split('.')
        mask = int32(1 << int(bit))
    kind = _PRIMITIVE_KINDS.get(text)
    if kind is not None:
        return _Param(name, kind, flags, mask, original)
    if text.startswith('!'):
        return _Param(name, K_QUERY, flags, mask, original)
    if text.startswith('Vector<') or text.startswith('vector<'):
        return _Param(name, K_VECTOR, flags, mask, original, inner=_compile_type(None, text[7:-1]), boxed=text[0] == 'V')
    if text == '@TLObject':
        return _Param(name, K_ANY, flags, mask, original)
    if text.startswith('%@'):
        return _Param(name, K_BARE, flags, mask, original, target=text[2:], boxed=False)
    if text.startswith('@'):
        return _Param(name, K_OBJECT, flags, mask, original, target=text[1:])
    raise ValueError('unsupported TL type %s' % original)


def _call_deserializer(deserializer, stream, constructor, exception):
    if isinstance(deserializer, _VectorDeserializer):
        return deserializer.deserialize(stream, constructor, exception)
    if callable(deserializer):
        return deserializer(stream, constructor, exception)
    return deserializer.deserialize(stream, constructor, exception)


def _enter_depth(stream):
    previous = getattr(stream, '_tl_depth', 0)
    if previous >= 96:
        raise TLParseException('TL nesting limit exceeded')
    stream._tl_depth = previous + 1
    return previous


def _validate_size(count, item_size, remaining):
    return 0 <= count <= 100000 and item_size > 0 and count * item_size <= remaining


def _vector_minimum(kind, boxed=True):
    if kind in (K_LONG, K_DOUBLE):
        return 8
    if kind == K_INT128:
        return 16
    if kind == K_INT256:
        return 32
    if kind == K_VECTOR:
        return 8 if boxed else 4
    if kind == K_BARE or kind == K_TRUE:
        return 1
    return 4


def _read_vector(stream, param, exception):
    inner = param.inner
    objects = inner.kind in _OBJECT_KINDS or inner.kind == K_VECTOR
    if param.boxed:
        magic = stream.readInt32(exception)
        if magic != VECTOR_CONSTRUCTOR:
            TLParseException.doThrowOrLog(stream, 'Vector', magic, exception)
            return ArrayList()
        count = stream.readInt32(exception)
        if not _validate_size(count, _vector_minimum(inner.kind, inner.boxed), stream.remaining()):
            TLParseException.doThrowOrLog(stream, 'VectorWrongSize', magic, exception)
            return ArrayList()
    else:
        count = stream.readInt32(exception)
        if not _validate_size(count, _vector_minimum(inner.kind, inner.boxed), stream.remaining()):
            TLParseException.doThrowOrLog(stream, 'VectorWrongSize', count, exception)
            return ArrayList()
    result = ArrayList()
    if objects and inner.kind != K_VECTOR:
        for _ in range(count):
            value = read_value(stream, inner, exception)
            if value is not None:
                result.append(value)
    else:
        for _ in range(count):
            result.append(read_value(stream, inner, exception))
    return result


def read_value(stream, param, exception):
    if param.kind in _OBJECT_KINDS or param.kind == K_VECTOR:
        previous = _enter_depth(stream)
        try:
            return _read_value(stream, param, exception)
        finally:
            stream._tl_depth = previous
    return _read_value(stream, param, exception)


def _read_value(stream, param, exception):
    kind = param.kind
    if kind == K_INT or kind == K_FLAGS:
        return stream.readInt32(exception)
    if kind == K_LONG:
        return stream.readInt64(exception)
    if kind == K_OBJECT:
        constructor = stream.readInt32(exception)
        if param.target._tl_wire is not None and constructor & 0xffffffff == param.target._tl_wire & 0xffffffff:
            result = param.target()
            result.readParams(stream, exception)
            return result
        return param.target.TLdeserialize(stream, constructor, exception)
    if kind == K_STRING:
        return stream.readString(exception)
    if kind == K_VECTOR:
        return _read_vector(stream, param, exception)
    if kind == K_BOOL:
        return stream.readBool(exception)
    if kind == K_BYTES:
        return stream.readByteArray(exception)
    if kind == K_DOUBLE:
        return stream.readDouble(exception)
    if kind == K_BUFFER:
        return stream.readByteBuffer(exception)
    if kind == K_INT128:
        return stream.readData(16, exception)
    if kind == K_INT256:
        return stream.readData(32, exception)
    if kind == K_TRUE:
        return True
    if kind == K_BARE:
        result = param.target()
        result.readParams(stream, exception)
        return result
    return read_any(stream, stream.readInt32(exception), exception)


def _null_reference(signature):
    return _exc('java.lang.NullPointerException', "Attempt to invoke virtual method '%s' on a null object reference" % signature)


def _matches_target(value, target):
    if isinstance(value, target):
        return True
    table = target.__dict__.get('_tl_table') or {}
    accepted = table.get(getattr(type(value), '_tl_wire', 0) & 0xffffffff)
    return accepted is not None and isinstance(value, accepted)


def write_value(stream, param, value):
    kind = param.kind
    if kind == K_INT or kind == K_FLAGS:
        stream.writeInt32(int(value or 0))
    elif kind == K_LONG:
        stream.writeInt64(int(value or 0))
    elif kind == K_OBJECT or kind == K_ANY or kind == K_QUERY:
        if value is None:
            raise _null_reference('void org.telegram.tgnet.TLObject.serializeToStream(org.telegram.tgnet.OutputSerializedData)')
        if kind == K_OBJECT and not _matches_target(value, param.target):
            raise TypeError('Invalid TL object type for ' + param.text)
        value.serializeToStream(stream)
    elif kind == K_STRING:
        if isinstance(value, (bytes, bytearray)):
            stream.writeByteArray(value)
        else:
            stream.writeString(value)
    elif kind == K_VECTOR:
        if value is None:
            raise _null_reference('int java.util.ArrayList.size()')
        items = value.objects if isinstance(value, Vector) else value
        if param.boxed:
            stream.writeInt32(VECTOR_CONSTRUCTOR)
        stream.writeInt32(len(items))
        inner = param.inner
        for item in items:
            write_value(stream, inner, item)
    elif kind == K_BOOL:
        stream.writeBool(bool(value))
    elif kind == K_BYTES:
        stream.writeByteArray(value.encode('utf-8') if isinstance(value, str) else value)
    elif kind == K_DOUBLE:
        stream.writeDouble(value or 0.0)
    elif kind == K_BUFFER:
        if isinstance(value, NativeByteBuffer):
            stream.writeByteBuffer(value)
        else:
            stream.writeByteArray(value)
    elif kind == K_INT128 or kind == K_INT256:
        stream.writeBytes(value)
    elif kind == K_BARE:
        if value is None:
            raise _null_reference('void org.telegram.tgnet.TLObject.serializeToStream(org.telegram.tgnet.OutputSerializedData)')
        if not _matches_target(value, param.target):
            raise TypeError('Invalid TL object type for ' + param.text)
        value._serialize_params(stream)


def _present(value, kind):
    if kind == K_TRUE or kind in _SCALAR_KINDS:
        return bool(value)
    if kind == K_VECTOR:
        return value is not None and len(value) != 0
    if kind == K_STRING:
        return value is not None and value != ''
    return value is not None


class TLObject(JavaObject):
    _tl_params = None
    _tl_wire = 0
    _tl_name = None
    _tl_type = None
    _tl_result = None
    _tl_method = False
    _tl_key = None
    _tl_init = ((0, 'networkType', 0), (0, 'disableFree', False))
    _tl_java_constructors = None
    _tl_response = None
    __java_instance_fields__ = {'networkType': 'int', 'disableFree': 'boolean'}

    def __init__(self, *arguments, **values):
        data = self.__dict__
        initializers = type(self)._tl_init
        if isinstance(initializers, _DeferredInit):
            with _install_lock:
                initializers = type(self)._tl_init
                if isinstance(initializers, _DeferredInit):
                    initializers = tuple(initializers)
                    type(self)._tl_init = initializers
        for kind, name, value in initializers:
            if kind == 0:
                data[name] = value
            elif kind == 1:
                data[name] = ArrayList()
            elif kind == 2:
                data[name] = HashMap()
            elif kind == 3:
                data[name] = value()
            elif kind == 4:
                data[name] = value(self)
            else:
                value(self)
        if arguments:
            constructors = type(self)._tl_java_constructors
            target = constructors.get(len(arguments)) if constructors is not None else None
            if target is None:
                raise _exc('java.lang.NoSuchMethodError', 'no constructor of %s takes %d arguments' % (_java_name(type(self)), len(arguments)))
            target(self, *arguments)
        for name, value in values.items():
            setattr(self, name, value)

    @staticmethod
    def setFlag(flags, flag, value):
        return int32(flags | flag) if value else int32(flags & ~flag)

    @staticmethod
    def hasFlag(flags, flag):
        return (flags & flag) != 0

    def readParams(self, stream, exception):
        params = type(self)._tl_params
        if params is None:
            return
        data = self.__dict__
        for param in params:
            kind = param.kind
            if kind == K_FLAGS:
                data[param.name] = stream.readInt32(exception)
                continue
            if param.flags is not None:
                present = (data[param.flags] & param.mask) != 0
                if kind == K_TRUE:
                    data[param.name] = present
                    continue
                if not present:
                    continue
            data[param.name] = read_value(stream, param, exception)
        self._after_read()

    def _after_read(self):
        pass

    def _flag_values(self):
        params = type(self)._tl_params
        data = self.__dict__
        values = {}
        for param in params:
            if param.kind == K_FLAGS:
                values[param.name] = int32(int(data.get(param.name) or 0))
        presence = {}
        for param in params:
            if param.flags is None:
                continue
            kind = param.kind
            value = data.get(param.name)
            if kind == K_TRUE:
                state = bool(value)
            elif kind in _SCALAR_KINDS or kind == K_STRING or kind == K_VECTOR:
                state = _present(value, kind) or (value is not None and (values[param.flags] & param.mask) != 0)
            else:
                state = value is not None
            key = (param.flags, param.mask)
            presence[key] = presence.get(key, False) or state
        for (name, mask), state in presence.items():
            values[name] = int32(values[name] | mask) if state else int32(values[name] & ~mask)
        data.update(values)
        return values

    def _serialize_params(self, stream):
        params = type(self)._tl_params
        if params is None:
            return
        values = self._flag_values()
        data = self.__dict__
        for param in params:
            kind = param.kind
            if kind == K_FLAGS:
                stream.writeInt32(values[param.name])
                continue
            if param.flags is not None and (kind == K_TRUE or not values[param.flags] & param.mask):
                continue
            write_value(stream, param, data.get(param.name))

    def serializeToStream(self, stream):
        if type(self)._tl_params is None:
            return
        stream.writeInt32(type(self)._tl_wire)
        self._serialize_params(stream)

    def deserializeResponse(self, stream, constructor, exception):
        response = type(self)._tl_response
        if response is None:
            return None
        return response(stream, constructor, exception)

    def freeResources(self):
        pass

    def getObjectSize(self):
        calculator = _size_calculator()
        calculator.rewind()
        self.serializeToStream(calculator)
        return calculator.length()

    @staticmethod
    def TLdeserialize(tClass, object, stream, constructor, exception):
        if object is None:
            TLParseException.doThrowOrLog(stream, tClass.getName(), constructor, exception)
            return None
        object.readParams(stream, exception)
        return object

    @staticmethod
    def deepCopy(tlObject, deserializer):
        if tlObject is None:
            return None
        data = SerializedData(tlObject.getObjectSize())
        tlObject.serializeToStream(data)
        data = SerializedData(data.toByteArray())
        return _call_deserializer(deserializer, data, data.readInt32(False), False)

    def toByteArray(self):
        data = SerializedData()
        self.serializeToStream(data)
        return data.toByteArray()

    def __dump_fields__(self):
        return [(name, value) for name, value in sorted(self.__dict__.items()) if not name.startswith('_')]

    def __repr__(self):
        fields = []
        for name, value in self.__dict__.items():
            if name.startswith('_') or value is None or value is False or (isinstance(value, ArrayList) and not value):
                continue
            fields.append('%s=%r' % (name, value))
        return '%s(%s)' % (type(self).__name__, ', '.join(fields))


for _bit in range(32):
    setattr(TLObject, 'FLAG_%d' % _bit, int32(1 << _bit))
del _bit
_sizes = threading.local()


for _bit in range(32):
    setattr(TLObject, 'FLAG_%d' % _bit, int32(1 << _bit))
del _bit


def _size_calculator():
    calculator = getattr(_sizes, 'calculator', None)
    if calculator is None:
        calculator = NativeByteBuffer(True)
        _sizes.calculator = calculator
    return calculator


class TLMethod(TLObject):
    def deserializeResponse(self, stream, constructor, exception):
        return self.deserializeResponseT(stream, constructor, exception)

    def deserializeResponseT(self, stream, constructor, exception):
        response = type(self)._tl_response
        if response is None:
            raise _exc('java.lang.AbstractMethodError', '%s.deserializeResponseT' % _java_name(type(self)))
        return response(stream, constructor, exception)


class _VectorDeserializer(JavaObject):
    def deserialize(self, stream, constructor, exception):
        raise _exc('java.lang.AbstractMethodError', 'org.telegram.tgnet.Vector$TLDeserializer.deserialize')


class VectorInt(TLObject):
    _tl_init = TLObject._tl_init + ((0, 'value', 0),)
    __java_instance_fields__ = {'value': 'int'}

    def __init__(self, x):
        TLObject.__init__(self)
        self.value = int32(x)

    @staticmethod
    def TLDeserialize(stream, constructor, exception):
        return VectorInt(constructor)

    def readParams(self, stream, exception):
        self.value = stream.readInt32(exception)

    def serializeToStream(self, stream):
        stream.writeInt32(self.value)


class VectorLong(TLObject):
    _tl_init = TLObject._tl_init + ((0, 'value', 0),)
    __java_instance_fields__ = {'value': 'long'}

    def __init__(self, a, b):
        TLObject.__init__(self)
        self.value = int64((a << 32) | (b & 0xffffffff))

    @staticmethod
    def TLDeserialize(stream, constructor, exception):
        return VectorLong(constructor, stream.readInt32(exception))

    def readParams(self, stream, exception):
        self.value = stream.readInt64(exception)

    def serializeToStream(self, stream):
        stream.writeInt64(self.value)


def _write_each(stream, write, objects):
    stream.writeInt32(VECTOR_CONSTRUCTOR)
    stream.writeInt32(len(objects))
    for item in objects:
        write(item)


class Vector(TLObject):
    constructor = VECTOR_CONSTRUCTOR
    TLDeserializer = _VectorDeserializer
    Int = VectorInt
    Long = VectorLong
    __java_instance_fields__ = {'objects': 'java.util.ArrayList'}

    def __init__(self, source=None):
        TLObject.__init__(self)
        self.objects = ArrayList()
        self._item_deserializer = None
        if isinstance(source, (list, tuple)):
            self.objects.extend(source)
        elif source is not None:
            self._item_deserializer = source

    @staticmethod
    def TLDeserialize(stream, constructor, exception, deserializer):
        if constructor != VECTOR_CONSTRUCTOR:
            TLParseException.doThrowOrLog(stream, 'Vector', constructor, exception)
            return None
        vector = Vector(deserializer)
        vector.readParams(stream, exception)
        return vector

    def readParams(self, stream, exception):
        size = stream.readInt32(exception)
        if not _validate_size(size, 4, stream.remaining()):
            TLParseException.doThrowOrLog(stream, 'VectorWrongSize', size, exception)
            return
        for _ in range(size):
            self.objects.add(_call_deserializer(self._item_deserializer, stream, stream.readInt32(exception), exception))

    def serializeToStream(self, stream):
        Vector.serialize(stream, self.objects)

    @staticmethod
    def TLDeserializeInt(stream, constructor, exception):
        if constructor != VECTOR_CONSTRUCTOR:
            TLParseException.doThrowOrLog(stream, 'StarGift', constructor, exception)
            return None
        vector = Vector(VectorInt.TLDeserialize)
        vector.readParams(stream, exception)
        return vector

    @staticmethod
    def TLDeserializeLong(stream, constructor, exception):
        if constructor != VECTOR_CONSTRUCTOR:
            TLParseException.doThrowOrLog(stream, 'Vector', constructor, exception)
            return None
        vector = Vector(VectorInt.TLDeserialize)
        vector.readParams(stream, exception)
        return vector

    def toIntArray(self):
        result = ArrayList()
        for item in self.objects:
            if isinstance(item, VectorInt):
                result.add(item.value)
        return result

    @staticmethod
    def serialize(stream, *arguments):
        if len(arguments) == 2:
            write, objects = arguments
            _write_each(stream, write if callable(write) else write.run, objects)
            return
        _write_each(stream, lambda item: item.serializeToStream(stream), arguments[0])

    @staticmethod
    def serializeInt(stream, objects):
        _write_each(stream, stream.writeInt32, objects)

    @staticmethod
    def serializeLong(stream, objects):
        _write_each(stream, stream.writeInt64, objects)

    @staticmethod
    def serializeString(stream, objects):
        _write_each(stream, stream.writeString, objects)

    @staticmethod
    def serializeByteArray(stream, objects):
        _write_each(stream, stream.writeByteArray, objects)

    @staticmethod
    def _values(stream, read, exception, item_size=4):
        magic = stream.readInt32(exception)
        if magic != VECTOR_CONSTRUCTOR:
            TLParseException.doThrowOrLog(stream, 'Vector', magic, exception)
            return ArrayList()
        size = stream.readInt32(exception)
        if not _validate_size(size, item_size, stream.remaining()):
            TLParseException.doThrowOrLog(stream, 'VectorWrongSize', magic, exception)
            return ArrayList()
        result = ArrayList()
        for _ in range(size):
            result.append(read(exception))
        return result

    @staticmethod
    def deserializeInt(stream, exception):
        return Vector._values(stream, stream.readInt32, exception)

    @staticmethod
    def deserializeLong(stream, exception):
        return Vector._values(stream, stream.readInt64, exception, 8)

    @staticmethod
    def deserializeString(stream, exception):
        return Vector._values(stream, stream.readString, exception)

    @staticmethod
    def deserializeByteArray(stream, exception):
        return Vector._values(stream, stream.readByteArray, exception)

    @staticmethod
    def deserialize(stream, deserializer, exception):
        magic = stream.readInt32(exception)
        if magic != VECTOR_CONSTRUCTOR:
            TLParseException.doThrowOrLog(stream, 'Vector', magic, exception)
            return ArrayList()
        size = stream.readInt32(exception)
        if not _validate_size(size, 4, stream.remaining()):
            TLParseException.doThrowOrLog(stream, 'VectorWrongSize', magic, exception)
            return ArrayList()
        result = ArrayList()
        for _ in range(size):
            item = _call_deserializer(deserializer, stream, stream.readInt32(exception), exception)
            if item is not None:
                result.append(item)
        return result

    def __dump_items__(self):
        return list(self.objects)

    def __len__(self):
        return len(self.objects)

    def __iter__(self):
        return iter(self.objects)

    def __getitem__(self, index):
        return self.objects[index]

    def __repr__(self):
        return 'Vector(%r)' % (list(self.objects),)


class VectorLegacy(JavaObject):
    @staticmethod
    def deserialize_IntAsLong(stream, exception):
        return ArrayList(Vector.deserializeInt(stream, exception))

    @staticmethod
    def serialize_LongAsInt(stream, objects):
        Vector.serializeInt(stream, ArrayList(int32(value) for value in objects))

    @staticmethod
    def _peers(identifiers):
        result = ArrayList()
        for identifier in identifiers:
            user = CLASSES['TLRPC.TL_peerUser']()
            user.user_id = identifier
            result.add(user)
        return result

    @staticmethod
    def deserialize_IntUserIdAsPeer(stream, exception):
        return VectorLegacy._peers(Vector.deserializeInt(stream, exception))

    @staticmethod
    def serialize_PeerAsIntUserId(stream, objects):
        _write_each(stream, lambda item: stream.writeInt32(int32(item.user_id)), objects)

    @staticmethod
    def deserialize_LongUserIdAsPeer(stream, exception):
        return VectorLegacy._peers(Vector.deserializeLong(stream, exception))

    @staticmethod
    def serialize_PeerAsLongUserId(stream, objects):
        _write_each(stream, lambda item: stream.writeInt64(item.user_id), objects)


def instantiate(owner, constructor):
    factory = owner.__dict__['_tl_table'].get(constructor & 0xffffffff)
    return factory() if factory is not None else None


def _table_deserializer(owner):
    table = owner.__dict__['_tl_table']

    def TLdeserialize(stream, constructor, exception):
        factory = table.get(constructor & 0xffffffff)
        if factory is None:
            TLParseException.doThrowOrLog(stream, owner.__javaclass__.getName(), constructor, exception)
            return None
        result = factory()
        result.readParams(stream, exception)
        return result
    return staticmethod(TLdeserialize)


def read_any(stream, constructor, exception=False):
    previous = _enter_depth(stream)
    try:
        return _read_any(stream, constructor, exception)
    finally:
        stream._tl_depth = previous


def _read_any(stream, constructor, exception=False):
    key = constructor & 0xffffffff
    if key == VECTOR_CONSTRUCTOR:
        count = stream.readInt32(exception)
        if not _validate_size(count, 4, stream.remaining()):
            TLParseException.doThrowOrLog(stream, 'VectorWrongSize', count, exception)
            return None
        result = Vector(read_any)
        for _ in range(count):
            result.objects.append(read_any(stream, stream.readInt32(exception), exception))
        return result
    target_key = _registry.get(key) or _methods.get(key)
    target = CLASSES[target_key] if target_key is not None else None
    if target is None:
        TLParseException.doThrowOrLog(stream, 'org.telegram.tgnet.TLObject', constructor, exception)
        return None
    result = target()
    result.readParams(stream, exception)
    return result


def _response_reader(spec):
    kind = spec[0]
    if kind == 'object':
        return lambda stream, constructor, exception: CLASSES[spec[1]].TLdeserialize(stream, constructor, exception)
    if kind == 'vector':
        return lambda stream, constructor, exception: Vector.TLDeserialize(stream, constructor, exception, CLASSES[spec[1]].TLdeserialize)
    if kind == 'vector_int':
        return Vector.TLDeserializeInt
    if kind == 'vector_long':
        return Vector.TLDeserializeLong
    return read_any


def _ensure():
    if not _installed:
        install()


def _input(data):
    return data if isinstance(data, AbstractSerializedData) else network_stream(data)


def deserialize(data, exception=True):
    _ensure()
    stream = _input(data)
    return read_any(stream, stream.readInt32(exception), exception)


def _deserialize_legacy_send_request(stream, constructor, exception):
    identifier = constructor & 0xffffffff
    is_media = identifier == 0xb8d1262b
    modern_reply = identifier == 0x545cd15a
    key = 'TLRPC.TL_messages_sendMedia' if is_media else 'TLRPC.TL_messages_sendMessage'
    result = CLASSES[key]()
    params = {param.name: param for param in type(result)._tl_params}
    flags = stream.readInt32(exception)
    result.flags = int32(flags & ~(1 << 4))
    for param in params.values():
        if param.kind == K_TRUE:
            setattr(result, param.name, bool(flags & param.mask))
    result.peer = read_value(stream, params['peer'], exception)
    if flags & 1:
        if modern_reply:
            result.reply_to = read_value(stream, params['reply_to'], exception)
        else:
            result.reply_to = CLASSES['TLRPC.TL_inputReplyToMessage'](reply_to_msg_id=stream.readInt32(exception))
    if is_media:
        result.media = read_value(stream, params['media'], exception)
    result.message = read_value(stream, params['message'], exception)
    result.random_id = read_value(stream, params['random_id'], exception)
    if flags & 8:
        result.entities = read_value(stream, params['entities'], exception)
    if modern_reply and flags & (1 << 13):
        result.send_as = read_value(stream, params['send_as'], exception)
    return result


def deserialize_request(data, exception=True):
    _ensure()
    stream = _input(data)
    constructor = stream.readInt32(exception)
    if constructor & 0xffffffff in (0xfa88427a, 0x545cd15a, 0xb8d1262b):
        return _deserialize_legacy_send_request(stream, constructor, exception)
    target_key = _methods.get(constructor & 0xffffffff)
    target = CLASSES[target_key] if target_key is not None else None
    if target is None:
        TLParseException.doThrowOrLog(stream, 'org.telegram.tgnet.TLObject', constructor, exception)
        return None
    result = target()
    result.readParams(stream, exception)
    return result


def deserialize_response(request, data, exception=True):
    _ensure()
    stream = _input(data)
    return request.deserializeResponse(stream, stream.readInt32(exception), exception)


def make_error(code, text):
    _ensure()
    return CLASSES['TLRPC.TL_error'](int(code or 0), text or '')


def class_for_constructor(constructor):
    _ensure()
    key = _registry.get(constructor & 0xffffffff) or _methods.get(constructor & 0xffffffff)
    return CLASSES[key] if key is not None else None


def method_for_constructor(constructor):
    _ensure()
    key = _methods.get(constructor & 0xffffffff)
    return CLASSES[key] if key is not None else None


def class_by_java_name(name):
    _ensure()
    return _container_members['TLRPC'].get(name)


def class_by_key(key):
    _ensure()
    return CLASSES.get(key)


def type_class(name):
    _ensure()
    key = _types.get(name)
    return CLASSES[key] if key is not None else None


def containers():
    _ensure()
    return _container_members


def hookable_constructors():
    _ensure()
    return _hookable


def package_for_container(container):
    return CONTAINER_PACKAGES.get(container, DEFAULT_PACKAGE)


_PRIMITIVE_DEFAULTS = {'int': 0, 'long': 0, 'short': 0, 'byte': 0, 'char': '\0', 'boolean': False, 'float': 0.0, 'double': 0.0}


def _field_step(name, descriptor, spec, functions):
    if spec is None:
        return (0, name, _PRIMITIVE_DEFAULTS.get(descriptor))
    kind = spec[0]
    if kind == 'literal':
        value = spec[1]
        if descriptor in ('float', 'double'):
            value = float(value)
        elif descriptor == 'char' and isinstance(value, int):
            value = chr(value)
        return (0, name, value)
    if kind == 'float':
        return (0, name, float32(spec[1]))
    if kind == 'list':
        return (1, name, None)
    if kind == 'map':
        return (2, name, None)
    if kind == 'construct':
        return (3, name, spec[1])
    if kind == 'external':
        return (3, name, external_class(spec[1]))
    if kind == 'call':
        return (4, name, functions[spec[1]])
    raise ValueError('unsupported field default %r' % (spec,))


def _no_overload(count):
    return _exc('java.lang.NoSuchMethodError', 'no overload takes %d arguments' % count)


def _overloads(functions, entries):
    static = entries[0][2]
    targets = {count: functions[function_name] for function_name, count, _ in entries}
    if len(targets) == 1:
        function = next(iter(targets.values()))
        return staticmethod(function) if static else function
    if static:
        def dispatch_static(*arguments):
            target = targets.get(len(arguments))
            if target is None:
                raise _no_overload(len(arguments))
            return target(*arguments)
        return staticmethod(dispatch_static)

    def dispatch(self, *arguments):
        target = targets.get(len(arguments))
        if target is None:
            raise _no_overload(len(arguments))
        return target(self, *arguments)
    return dispatch


def _generic_method(name):
    if name == 'deserializeResponseT':
        return TLMethod.deserializeResponseT
    return getattr(TLObject, name)


def _base_class(name):
    if name in (None, 'TLObject', 'Object'):
        return TLObject
    if name == 'TLMethod':
        return TLMethod
    return CLASSES[name]


def _module_for(package, container):
    return package + '.' + container if container else package


def _materialize(key):
    with _install_lock:
        cls = dict.get(CLASSES, key)
        if cls is not None:
            return cls
        row = _rows[key]
        (key, container, name, package, base, kind, constructor, tl_name, tl_type, is_method, params, fields, statics,
         dispatch, dispatch_custom, response, custom, interfaces) = row
        bases = [JavaObject if kind == 'interface' else _base_class(base)]
        bases.extend(CLASSES[interface] for interface in interfaces)
        namespace = {'__module__': _module_for(package, container), '__qualname__': container + '.' + name if container else name,
                     '_tl_name': tl_name, '_tl_type': None if is_method else tl_type, '_tl_result': tl_type if is_method else None,
                     '_tl_method': is_method, '_tl_key': key,
                     '__java_instance_fields__': {field: descriptor for field, descriptor, _ in fields}}
        if kind == 'abstract':
            namespace['__java_abstract__'] = True
        if constructor is not None:
            namespace['constructor'] = constructor
        namespace.update(statics)
        body_steps = []
        for method_name, entries in custom:
            if entries == 'generic':
                namespace[method_name] = _generic_method(method_name)
                continue
            if entries == 'abstract':
                namespace[method_name] = _abstract_method(package + '.' + container + '$' + name if container else package + '.' + name, method_name)
                continue
            if method_name == '<init>':
                java_constructors = {}
                for function_name, count, _ in entries:
                    if count:
                        java_constructors[count] = _functions[function_name]
                    else:
                        body_steps.append((5, None, _functions[function_name]))
                namespace['_tl_java_constructors'] = java_constructors
                continue
            namespace[method_name] = _overloads(_functions, entries)
        cls = type(name, tuple(bases), namespace)
        if kind != 'interface':
            steps = tuple(_field_step(field, descriptor, spec, _functions) for field, descriptor, spec in fields) + tuple(body_steps)
            cls._tl_init = _DeferredInit(tuple.__add__(bases[0]._tl_init, steps))
        if params is not None:
            cls._tl_params = tuple(_compile_type(param_name, text) for param_name, text in params)
            cls._tl_wire = constructor
        if dispatch is not None:
            cls._tl_table = _LazyDispatch({identifier & 0xffffffff: target for identifier, target in dispatch})
            if not dispatch_custom and 'TLdeserialize' not in cls.__dict__:
                cls.TLdeserialize = _table_deserializer(cls)
        if response is not None:
            cls._tl_response = staticmethod(_response_reader(response))
        if key == _message_key:
            cls._after_read = _message_after_read
        java_name = package + '.' + container + '$' + name if container else package + '.' + name
        jvm.register(cls, java_name, kind == 'interface')
        for alias in _java_aliases.get(key, ()):
            jvm.alias(alias, cls)
        dict.__setitem__(CLASSES, key, cls)
        return cls


def _resolve_java(name):
    key = _java_names.get(name)
    if key is None:
        return None
    return CLASSES[key].__javaclass__


def install(schema=None, code=None):
    if _installed:
        return
    from onegram import execution
    with execution.engine_initialization():
        _install(schema, code)


def _install(schema=None, code=None):
    global _installed, _hookable, _message_key, _functions, LAYER
    with _install_lock:
        if _installed:
            return
        CLASSES.clear()
        CONTAINERS.clear()
        EXTERNAL_PACKAGES.clear()
        _registry.clear()
        _methods.clear()
        _types.clear()
        _rows.clear()
        _java_names.clear()
        _java_aliases.clear()
        _container_members.clear()
        _hookable = ()
        if schema is None:
            from onegram import tl_schema as schema
        if code is None:
            from onegram import tl_android as code
        LAYER = schema.LAYER
        _functions = vars(code)
        from onegram.tl_registry import hookable_constructors as schema_hooks
        for row in schema.CLASSES:
            (key, container, name, package, base, kind, constructor, tl_name, tl_type, is_method, params, fields, statics,
             dispatch, dispatch_custom, response, custom, interfaces) = row
            _rows[key] = row
            if not container:
                EXTERNAL_PACKAGES[key] = package
            java_name = package + '.' + container + '$' + name if container else package + '.' + name
            _java_names[java_name] = key
            _java_names[java_name.replace('$', '.')] = key
            if tl_name is not None and constructor is not None:
                identifier = constructor & 0xffffffff
                if is_method:
                    _methods.setdefault(identifier, key)
                else:
                    _registry.setdefault(identifier, key)
            if container:
                _container_members.setdefault(container, _LazyMembers())[name] = key
        for row in schema.CLASSES:
            if row[6] is not None:
                identifier = row[6] & 0xffffffff
                if row[9]:
                    if row[10] is not None or 'readParams' in dict(row[16] or ()):
                        _methods.setdefault(identifier, row[0])
                else:
                    _registry.setdefault(identifier, row[0])
            for identifier, target in row[13] or ():
                _registry.setdefault(identifier & 0xffffffff, target)
        for type_name, key in schema.TYPES.items():
            _types[type_name] = key
        _message_key = _types.get('Message')
        for legacy, key in schema.ALIASES:
            container, _, name = legacy.rpartition('.')
            _container_members.setdefault(container, _LazyMembers()).setdefault(name, key)
            java_name = package_for_container(container) + '.' + container + '$' + name
            _java_names.setdefault(java_name, key)
            _java_names.setdefault(java_name.replace('$', '.'), key)
            if _java_names[java_name] == key:
                _java_aliases.setdefault(key, []).append(java_name)
        legacy = _container_members.setdefault('TLRPC', _LazyMembers())
        for container, holder in list(_container_members.items()):
            if container != 'TLRPC':
                for name, key in dict.items(holder):
                    if dict.setdefault(legacy, name, key) == key:
                        java_name = package_for_container('TLRPC') + '.TLRPC$' + name
                        _java_names.setdefault(java_name, key)
                        _java_names.setdefault(java_name.replace('$', '.'), key)
                        if _java_names[java_name] == key:
                            _java_aliases.setdefault(key, []).append(java_name)
        legacy.setdefault('Vector', Vector)
        legacy.setdefault('TLObject', TLObject)
        for container, holder in _container_members.items():
            namespace = {'__module__': package_for_container(container), '__qualname__': container}
            namespace.update(schema.CONTAINER_STATICS.get(container, ()))
            for method_name, entries in schema.CONTAINER_METHODS.get(container, ()):
                namespace[method_name] = _overloads(_functions, entries)
            if container == 'TLRPC':
                namespace['LAYER'] = LAYER
                namespace['Vector'] = Vector
                namespace['TLObject'] = TLObject
            CONTAINERS[container] = _ContainerMeta(container, (JavaObject,), namespace)
        _hookable = schema_hooks(schema)
        _link()
        _installed = True


def _link():
    jvm.register(TLObject, 'org.telegram.tgnet.TLObject')
    jvm.register(TLMethod, 'org.telegram.tgnet.TLMethod')
    jvm.register(Vector, 'org.telegram.tgnet.Vector')
    jvm.register(VectorInt, 'org.telegram.tgnet.Vector$Int')
    jvm.register(VectorLong, 'org.telegram.tgnet.Vector$Long')
    jvm.register(Vector.TLDeserializer, 'org.telegram.tgnet.Vector$TLDeserializer', True)
    jvm.register(VectorLegacy, 'org.telegram.tgnet.VectorLegacy')
    for container, cls in CONTAINERS.items():
        package = package_for_container(container)
        jvm.register(cls, package + '.' + container)


def _message_dialog_id(message):
    peer = getattr(message, 'peer_id', None)
    if peer is None:
        return 0
    user_id = getattr(peer, 'user_id', 0)
    if user_id:
        return user_id
    chat_id = getattr(peer, 'chat_id', 0)
    if chat_id:
        return -chat_id
    channel_id = getattr(peer, 'channel_id', 0)
    if channel_id:
        return -channel_id
    return 0


def _message_after_read(self):
    if not self.__dict__.get('dialog_id'):
        self.__dict__['dialog_id'] = _message_dialog_id(self)


def _customize():
    message = type_class('Message')
    if message is not None:
        message._after_read = _message_after_read
