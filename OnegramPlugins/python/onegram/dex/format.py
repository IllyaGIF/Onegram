import hashlib
import struct
import zlib

ACC_PUBLIC = 0x1
ACC_PRIVATE = 0x2
ACC_PROTECTED = 0x4
ACC_STATIC = 0x8
ACC_FINAL = 0x10
ACC_SYNCHRONIZED = 0x20
ACC_VOLATILE = 0x40
ACC_BRIDGE = 0x40
ACC_TRANSIENT = 0x80
ACC_VARARGS = 0x80
ACC_NATIVE = 0x100
ACC_INTERFACE = 0x200
ACC_ABSTRACT = 0x400
ACC_STRICT = 0x800
ACC_SYNTHETIC = 0x1000
ACC_ANNOTATION = 0x2000
ACC_ENUM = 0x4000
ACC_CONSTRUCTOR = 0x10000
ACC_DECLARED_SYNCHRONIZED = 0x20000

NO_INDEX = 0xffffffff

VALUE_BYTE = 0x00
VALUE_SHORT = 0x02
VALUE_CHAR = 0x03
VALUE_INT = 0x04
VALUE_LONG = 0x06
VALUE_FLOAT = 0x10
VALUE_DOUBLE = 0x11
VALUE_METHOD_TYPE = 0x15
VALUE_METHOD_HANDLE = 0x16
VALUE_STRING = 0x17
VALUE_TYPE = 0x18
VALUE_FIELD = 0x19
VALUE_METHOD = 0x1a
VALUE_ENUM = 0x1b
VALUE_ARRAY = 0x1c
VALUE_ANNOTATION = 0x1d
VALUE_NULL = 0x1e
VALUE_BOOLEAN = 0x1f


class DexFormatError(Exception):
    pass


def uleb128(data, position):
    result = 0
    shift = 0
    while True:
        byte = data[position]
        position += 1
        result |= (byte & 0x7f) << shift
        if byte < 0x80:
            return result, position
        shift += 7


def sleb128(data, position):
    result = 0
    shift = 0
    while True:
        byte = data[position]
        position += 1
        result |= (byte & 0x7f) << shift
        shift += 7
        if byte < 0x80:
            if byte & 0x40:
                result -= 1 << shift
            return result, position


def _mutf8_units(chunk):
    units = []
    position = 0
    size = len(chunk)
    while position < size:
        byte = chunk[position]
        if byte < 0x80:
            units.append(byte)
            position += 1
        elif byte & 0xe0 == 0xc0 and position + 1 < size:
            units.append(((byte & 0x1f) << 6) | (chunk[position + 1] & 0x3f))
            position += 2
        elif byte & 0xf0 == 0xe0 and position + 2 < size:
            units.append(((byte & 0x0f) << 12) | ((chunk[position + 1] & 0x3f) << 6) | (chunk[position + 2] & 0x3f))
            position += 3
        else:
            raise DexFormatError('Invalid MUTF-8 byte 0x%02x' % byte)
    return struct.pack('<%dH' % len(units), *units).decode('utf-16-le', 'surrogatepass')


def mutf8(data, position):
    end = data.find(0, position)
    if end < 0:
        raise DexFormatError('Unterminated MUTF-8 string')
    chunk = data[position:end]
    if chunk.isascii():
        return chunk.decode('ascii')
    if b'\xed' not in chunk and max(chunk) < 0xf0:
        try:
            return chunk.decode('utf-8')
        except UnicodeDecodeError:
            pass
    return _mutf8_units(chunk)


class Proto(object):
    __slots__ = ('shorty', 'return_type', 'parameters', 'descriptor', 'wide', 'register_count')

    def __init__(self, shorty, return_type, parameters):
        self.shorty = shorty
        self.return_type = return_type
        self.parameters = tuple(parameters)
        self.descriptor = '(' + ''.join(self.parameters) + ')' + return_type
        self.wide = tuple(parameter in ('J', 'D') for parameter in self.parameters)
        self.register_count = sum(2 if wide else 1 for wide in self.wide)


class FieldRef(object):
    __slots__ = ('class_type', 'type', 'name', 'resolved', 'index')

    def __init__(self, class_type, field_type, name, index=0):
        self.index = index
        self.class_type = class_type
        self.type = field_type
        self.name = name
        self.resolved = None


class MethodRef(object):
    __slots__ = ('class_type', 'proto', 'name', 'key', 'resolved', 'index')

    def __init__(self, class_type, proto, name, index=0):
        self.index = index
        self.class_type = class_type
        self.proto = proto
        self.name = name
        self.key = name + proto.descriptor
        self.resolved = None


class TryBlock(object):
    __slots__ = ('start', 'end', 'handlers', 'catch_all')

    def __init__(self, start, end, handlers, catch_all):
        self.start = start
        self.end = end
        self.handlers = handlers
        self.catch_all = catch_all


class CodeItem(object):
    __slots__ = ('registers', 'ins', 'outs', 'insns', 'tries', 'dex', 'offset')

    def __init__(self, dex, offset, registers, ins, outs, insns, tries):
        self.dex = dex
        self.offset = offset
        self.registers = registers
        self.ins = ins
        self.outs = outs
        self.insns = insns
        self.tries = tries


class EncodedField(object):
    __slots__ = ('ref', 'access', 'static')

    def __init__(self, ref, access, static):
        self.ref = ref
        self.access = access
        self.static = static


class EncodedMethod(object):
    __slots__ = ('ref', 'access', 'code', 'direct')

    def __init__(self, ref, access, code, direct):
        self.ref = ref
        self.access = access
        self.code = code
        self.direct = direct


class ClassDef(object):
    __slots__ = ('dex', 'type', 'access', 'superclass', 'interfaces', 'source_file', 'annotations_offset', 'data_offset', 'static_values_offset',
                 '_data')

    def __init__(self, dex, class_type, access, superclass, interfaces, source_file, annotations_offset, data_offset, static_values_offset):
        self.dex = dex
        self.type = class_type
        self.access = access
        self.superclass = superclass
        self.interfaces = interfaces
        self.source_file = source_file
        self.annotations_offset = annotations_offset
        self.data_offset = data_offset
        self.static_values_offset = static_values_offset
        self._data = None

    def data(self):
        if self._data is None:
            self._data = self.dex.class_data(self)
        return self._data

    def static_values(self):
        if not self.static_values_offset:
            return []
        return self.dex.encoded_array(self.static_values_offset)

    def annotations(self):
        return self.dex.class_annotations(self) if self.annotations_offset else {}


class MethodHandleItem(object):
    __slots__ = ('kind', 'target')

    def __init__(self, kind, target):
        self.kind = kind
        self.target = target


class EncodedEnum(object):
    __slots__ = ('field',)

    def __init__(self, field):
        self.field = field


class EncodedAnnotation(object):
    __slots__ = ('type', 'elements')

    def __init__(self, annotation_type, elements):
        self.type = annotation_type
        self.elements = elements


class EncodedConstant(object):
    __slots__ = ('kind', 'value')

    def __init__(self, kind, value):
        self.kind = kind
        self.value = value


class DexFile(object):
    def __init__(self, data, name='classes.dex'):
        data = bytes(data)
        if data[:4] != b'dex\n' or data[7] != 0:
            raise DexFormatError('Not a DEX file')
        self.version = int(data[4:7].decode('ascii'))
        if zlib.adler32(data[12:]) & 0xffffffff != struct.unpack_from('<I', data, 8)[0]:
            raise DexFormatError('DEX checksum mismatch')
        endian = struct.unpack_from('<I', data, 40)[0]
        if endian != 0x12345678:
            raise DexFormatError('Unsupported DEX endianness')
        self.data = data
        self.digest = hashlib.sha256(data).hexdigest()
        self.name = name
        (self.string_ids_size, self.string_ids_off, self.type_ids_size, self.type_ids_off, self.proto_ids_size, self.proto_ids_off,
         self.field_ids_size, self.field_ids_off, self.method_ids_size, self.method_ids_off, self.class_defs_size,
         self.class_defs_off) = struct.unpack_from('<12I', data, 56)
        self._strings = [None] * self.string_ids_size
        for index in range(self.string_ids_size):
            self.string(index)
        self._types = [None] * self.type_ids_size
        self._protos = [None] * self.proto_ids_size
        self._fields = [None] * self.field_ids_size
        self._methods = [None] * self.method_ids_size
        self._call_sites_off, self._call_sites_size, self._method_handles_off, self._method_handles_size = self._read_map()
        self._class_defs = {}
        for index in range(self.class_defs_size):
            offset = self.class_defs_off + 32 * index
            values = struct.unpack_from('<8I', data, offset)
            class_type = self.type(values[0])
            superclass = self.type(values[2]) if values[2] != NO_INDEX else None
            interfaces = self.type_list(values[3])
            source = self.string(values[4]) if values[4] != NO_INDEX else None
            self._class_defs[class_type] = ClassDef(self, class_type, values[1], superclass, interfaces, source, values[5], values[6], values[7])

    def _read_map(self):
        map_off = struct.unpack_from('<I', self.data, 52)[0]
        count = struct.unpack_from('<I', self.data, map_off)[0]
        call_sites = (0, 0)
        handles = (0, 0)
        for index in range(count):
            kind, _unused, size, offset = struct.unpack_from('<HHII', self.data, map_off + 4 + 12 * index)
            if kind == 0x0007:
                call_sites = (offset, size)
            elif kind == 0x0008:
                handles = (offset, size)
        return call_sites[0], call_sites[1], handles[0], handles[1]

    def class_types(self):
        return list(self._class_defs.keys())

    def class_def(self, class_type):
        return self._class_defs.get(class_type)

    def string(self, index):
        value = self._strings[index]
        if value is None:
            offset = struct.unpack_from('<I', self.data, self.string_ids_off + 4 * index)[0]
            _length, position = uleb128(self.data, offset)
            value = mutf8(self.data, position)
            self._strings[index] = value
        return value

    def type(self, index):
        value = self._types[index]
        if value is None:
            value = self.string(struct.unpack_from('<I', self.data, self.type_ids_off + 4 * index)[0])
            self._types[index] = value
        return value

    def type_list(self, offset):
        if not offset:
            return ()
        size = struct.unpack_from('<I', self.data, offset)[0]
        return tuple(self.type(index) for index in struct.unpack_from('<%dH' % size, self.data, offset + 4))

    def proto(self, index):
        value = self._protos[index]
        if value is None:
            shorty, return_type, parameters = struct.unpack_from('<III', self.data, self.proto_ids_off + 12 * index)
            value = Proto(self.string(shorty), self.type(return_type), self.type_list(parameters))
            self._protos[index] = value
        return value

    def field(self, index):
        value = self._fields[index]
        if value is None:
            class_index, type_index, name_index = struct.unpack_from('<HHI', self.data, self.field_ids_off + 8 * index)
            value = FieldRef(self.type(class_index), self.type(type_index), self.string(name_index), index)
            self._fields[index] = value
        return value

    def method(self, index):
        value = self._methods[index]
        if value is None:
            class_index, proto_index, name_index = struct.unpack_from('<HHI', self.data, self.method_ids_off + 8 * index)
            value = MethodRef(self.type(class_index), self.proto(proto_index), self.string(name_index), index)
            self._methods[index] = value
        return value

    def method_handle(self, index):
        if index >= self._method_handles_size:
            raise DexFormatError('Method handle index out of range')
        kind, _unused, target, _unused2 = struct.unpack_from('<HHHH', self.data, self._method_handles_off + 8 * index)
        reference = self.field(target) if kind <= 3 else self.method(target)
        return MethodHandleItem(kind, reference)

    def call_site(self, index):
        if index >= self._call_sites_size:
            raise DexFormatError('Call site index out of range')
        offset = struct.unpack_from('<I', self.data, self._call_sites_off + 4 * index)[0]
        return self.encoded_array(offset)

    def code_item(self, offset):
        registers, ins, outs, tries_size, _debug, insns_size = struct.unpack_from('<4HII', self.data, offset)
        insns_offset = offset + 16
        insns = struct.unpack_from('<%dH' % insns_size, self.data, insns_offset)
        tries = []
        if tries_size:
            tries_offset = insns_offset + 2 * insns_size
            if insns_size & 1:
                tries_offset += 2
            handlers_offset = tries_offset + 8 * tries_size
            handler_cache = {}
            for index in range(tries_size):
                start, count, handler = struct.unpack_from('<IHH', self.data, tries_offset + 8 * index)
                parsed = handler_cache.get(handler)
                if parsed is None:
                    parsed = self._catch_handler(handlers_offset + handler)
                    handler_cache[handler] = parsed
                tries.append(TryBlock(start, start + count, parsed[0], parsed[1]))
        return CodeItem(self, offset, registers, ins, outs, insns, tries)

    def _catch_handler(self, offset):
        size, position = sleb128(self.data, offset)
        handlers = []
        for _ in range(abs(size)):
            type_index, position = uleb128(self.data, position)
            address, position = uleb128(self.data, position)
            handlers.append((self.type(type_index), address))
        catch_all = None
        if size <= 0:
            catch_all, position = uleb128(self.data, position)
        return tuple(handlers), catch_all

    def class_data(self, class_def):
        if not class_def.data_offset:
            return [], [], [], []
        data = self.data
        position = class_def.data_offset
        static_count, position = uleb128(data, position)
        instance_count, position = uleb128(data, position)
        direct_count, position = uleb128(data, position)
        virtual_count, position = uleb128(data, position)
        static_fields = []
        instance_fields = []
        direct_methods = []
        virtual_methods = []
        for count, target, static in ((static_count, static_fields, True), (instance_count, instance_fields, False)):
            index = 0
            for _ in range(count):
                delta, position = uleb128(data, position)
                access, position = uleb128(data, position)
                index += delta
                target.append(EncodedField(self.field(index), access, static))
        for count, target, direct in ((direct_count, direct_methods, True), (virtual_count, virtual_methods, False)):
            index = 0
            for _ in range(count):
                delta, position = uleb128(data, position)
                access, position = uleb128(data, position)
                code_offset, position = uleb128(data, position)
                index += delta
                code = self.code_item(code_offset) if code_offset else None
                target.append(EncodedMethod(self.method(index), access, code, direct))
        return static_fields, instance_fields, direct_methods, virtual_methods

    def encoded_array(self, offset):
        values, _position = self._array(offset)
        return values

    def _array(self, position):
        size, position = uleb128(self.data, position)
        values = []
        for _ in range(size):
            value, position = self._value(position)
            values.append(value)
        return values, position

    def _value(self, position):
        data = self.data
        header = data[position]
        position += 1
        kind = header & 0x1f
        argument = header >> 5
        size = argument + 1
        if kind == VALUE_NULL:
            return None, position
        if kind == VALUE_BOOLEAN:
            return EncodedConstant(VALUE_BOOLEAN, bool(argument)), position
        if kind == VALUE_ARRAY:
            values, position = self._array(position)
            return EncodedConstant(VALUE_ARRAY, values), position
        if kind == VALUE_ANNOTATION:
            annotation, position = self._annotation(position)
            return EncodedConstant(VALUE_ANNOTATION, annotation), position
        raw = data[position:position + size]
        position += size
        if kind in (VALUE_BYTE, VALUE_SHORT, VALUE_INT, VALUE_LONG):
            value = int.from_bytes(raw, 'little', signed=True)
            return EncodedConstant(kind, value), position
        if kind == VALUE_CHAR:
            return EncodedConstant(kind, int.from_bytes(raw, 'little', signed=False)), position
        if kind == VALUE_FLOAT:
            value = struct.unpack('<f', (b'\0' * (4 - size)) + raw)[0]
            return EncodedConstant(kind, value), position
        if kind == VALUE_DOUBLE:
            value = struct.unpack('<d', (b'\0' * (8 - size)) + raw)[0]
            return EncodedConstant(kind, value), position
        index = int.from_bytes(raw, 'little', signed=False)
        if kind == VALUE_STRING:
            return EncodedConstant(kind, self.string(index)), position
        if kind == VALUE_TYPE:
            return EncodedConstant(kind, self.type(index)), position
        if kind == VALUE_FIELD:
            return EncodedConstant(kind, self.field(index)), position
        if kind == VALUE_ENUM:
            return EncodedConstant(kind, self.field(index)), position
        if kind == VALUE_METHOD:
            return EncodedConstant(kind, self.method(index)), position
        if kind == VALUE_METHOD_TYPE:
            return EncodedConstant(kind, self.proto(index)), position
        if kind == VALUE_METHOD_HANDLE:
            return EncodedConstant(kind, self.method_handle(index)), position
        raise DexFormatError('Unknown encoded value type 0x%02x' % kind)

    def _annotation(self, position):
        type_index, position = uleb128(self.data, position)
        size, position = uleb128(self.data, position)
        elements = {}
        for _ in range(size):
            name_index, position = uleb128(self.data, position)
            value, position = self._value(position)
            elements[self.string(name_index)] = value
        return EncodedAnnotation(self.type(type_index), elements), position

    def _annotation_set(self, offset):
        if not offset:
            return {}
        size = struct.unpack_from('<I', self.data, offset)[0]
        result = {}
        for index in range(size):
            item_offset = struct.unpack_from('<I', self.data, offset + 4 + 4 * index)[0]
            visibility = self.data[item_offset]
            annotation, _position = self._annotation(item_offset + 1)
            result[annotation.type] = (visibility, annotation)
        return result

    def class_annotations(self, class_def):
        offset = class_def.annotations_offset
        class_offset, fields_size, methods_size, parameters_size = struct.unpack_from('<4I', self.data, offset)
        result = {'class': self._annotation_set(class_offset), 'fields': {}, 'methods': {}, 'parameters': {}}
        position = offset + 16
        for _ in range(fields_size):
            field_index, annotations_offset = struct.unpack_from('<II', self.data, position)
            result['fields'][field_index] = self._annotation_set(annotations_offset)
            position += 8
        for _ in range(methods_size):
            method_index, annotations_offset = struct.unpack_from('<II', self.data, position)
            result['methods'][method_index] = self._annotation_set(annotations_offset)
            position += 8
        for _ in range(parameters_size):
            method_index, list_offset = struct.unpack_from('<II', self.data, position)
            sets = []
            if list_offset:
                count = struct.unpack_from('<I', self.data, list_offset)[0]
                for index in range(count):
                    sets.append(self._annotation_set(struct.unpack_from('<I', self.data, list_offset + 4 + 4 * index)[0]))
            result['parameters'][method_index] = sets
            position += 8
        return result


def load_container(data, name='classes.dex'):
    data = bytes(data)
    if data[:4] == b'dex\n':
        return [DexFile(data, name)]
    if data[:2] == b'PK':
        import io
        import zipfile
        from onegram.structured import StructuredPluginError, _validate_archive
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            try:
                _validate_archive(archive)
            except StructuredPluginError as error:
                raise DexFormatError(str(error)) from error
            names = sorted((entry for entry in archive.namelist() if entry.startswith('classes') and entry.endswith('.dex')),
                           key=lambda entry: (len(entry), entry))
            if not names:
                raise DexFormatError('Archive contains no classes.dex')
            return [DexFile(archive.read(entry), entry) for entry in names]
    raise DexFormatError('Unrecognized DEX container')
