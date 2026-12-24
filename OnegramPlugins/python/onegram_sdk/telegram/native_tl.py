import struct
import threading

from onegram import tl_schema


_VECTOR = 0x1cb5c415
_TRUE = 0x997275b5
_FALSE = 0xbc799737
_ROWS = {row[0]: row for row in tl_schema.CLASSES}
_ALIASES = {}
_WIRES = {}
_CLASSES = {}
_LOCK = threading.RLock()

for _row in tl_schema.CLASSES:
    if _row[2].startswith('TL_') and _row[1] != 'TLRPC':
        _ALIASES.setdefault('TLRPC.' + _row[2], _row[0])
    if _row[6] is not None:
        _wire = _row[6] & 0xffffffff
        if _wire not in _WIRES or ('_layer' not in _row[2] and '_layer' in _WIRES[_wire]):
            _WIRES[_wire] = _row[0]


class TLDecodeError(ValueError):
    pass


class _Reader:
    def __init__(self, data):
        self.data = memoryview(data)
        self.pos = 0
        self.depth = 0

    def take(self, size):
        if size < 0 or self.pos + size > len(self.data):
            raise TLDecodeError('Truncated TL response')
        start = self.pos
        self.pos += size
        return self.data[start:self.pos].tobytes()

    def number(self, name):
        size = struct.calcsize(name)
        return struct.unpack(name, self.take(size))[0]

    def blob(self):
        first = self.take(1)[0]
        if first < 254:
            size, prefix = first, 1
        elif first == 254:
            size, prefix = int.from_bytes(self.take(3), 'little'), 4
        else:
            raise TLDecodeError('Invalid TL bytes length prefix')
        if size > 32 * 1024 * 1024:
            raise TLDecodeError('TL bytes exceed memory budget')
        value = self.take(size)
        self.take((-(size + prefix)) % 4)
        return value


class Vector(list):
    @property
    def objects(self):
        return self

    def toByteArray(self):
        return _pack('<I', _VECTOR) + _pack('<i', len(self)) + b''.join(value.toByteArray() for value in self)


def _pack(format, value):
    if format == '<i':
        value = ((int(value) + 0x80000000) & 0xffffffff) - 0x80000000
    if format == '<q':
        value = ((int(value) + (1 << 63)) & ((1 << 64) - 1)) - (1 << 63)
    return struct.pack(format, value)


def _blob(value):
    raw = bytes(value)
    length = len(raw)
    if length < 254:
        prefix = bytes((length,))
    elif length <= 0xffffff:
        prefix = b'\xfe' + length.to_bytes(3, 'little')
    else:
        raise ValueError('TL bytes too long')
    return prefix + raw + b'\0' * ((-len(prefix) - length) % 4)


def _condition(spec):
    if '?' not in spec:
        return None, 0, spec
    bit, spec = spec.split('?', 1)
    name, position = bit.split('.', 1)
    return name, 1 << int(position), spec


def _values(row, data):
    flags = {name: int(data.get(name) or 0) for name, spec in row[10] or () if spec == '#'}
    for name, spec in row[10] or ():
        source, bit, kind = _condition(spec)
        if source is None:
            continue
        value = data.get(name)
        if kind == 'true':
            present = bool(value)
        elif value is None:
            present = False
        elif kind in ('int', 'long', 'double', 'string') or kind.startswith(('Vector<', 'vector<')):
            present = bool(value) or bool(flags[source] & bit)
        else:
            present = True
        flags[source] = (flags[source] | bit) if present else (flags[source] & ~bit)
    return flags


class TLObject:
    _tl_row = None
    _tl_method = False

    @property
    def constructor(self):
        return self._tl_row[6]

    def __init__(self, **values):
        self.__dict__.update(values)

    def __getattr__(self, key):
        for name, spec in self._tl_row[10] or ():
            if name == key:
                _, _, kind = _condition(spec)
                if kind == 'true':
                    return False
                if kind == '#':
                    return 0
                return None
        raise AttributeError(key)

    def toByteArray(self):
        row = self._tl_row
        if row[6] is None:
            raise ValueError('Cannot serialize abstract TL type: ' + row[0])
        flags = _values(row, self.__dict__)
        output = [_pack('<I', row[6] & 0xffffffff)]
        for name, spec in row[10] or ():
            source, bit, kind = _condition(spec)
            if kind == '#':
                output.append(_pack('<i', flags[name]))
            elif source is None or (flags[source] & bit):
                if kind != 'true':
                    output.append(_encode(kind, self.__dict__.get(name)))
        return b''.join(output)

    def __repr__(self):
        return '%s(%s)' % (type(self).__name__, ', '.join('%s=%r' % item for item in self.__dict__.items()))


def _class(key):
    with _LOCK:
        obj = _CLASSES.get(key)
        if obj is None:
            row = _ROWS[key]
            obj = type(row[2], (TLObject,), {'_tl_row': row, '_tl_method': bool(row[9]), '_tl_type': row[8], '__module__': __name__})
            _CLASSES[key] = obj
        return obj


def _matches_type(row, expected):
    if expected == '@TLObject':
        return True
    current = row
    while current is not None:
        if current[0] == expected:
            return True
        current = _ROWS.get(current[4])
    target = _ROWS.get(expected)
    if target is not None:
        for _, key in target[13] or ():
            current = row
            while current is not None:
                if current[0] == key:
                    return True
                current = _ROWS.get(current[4])
    return False


class _Container:
    def __init__(self, name):
        self.name = name

    def __getattr__(self, name):
        try:
            return _class(_ALIASES.get(self.name + '.' + name, self.name + '.' + name))
        except KeyError:
            raise AttributeError(name) from None

    def __getitem__(self, name):
        return getattr(self, name)

    def __iter__(self):
        return (row[2] for row in tl_schema.CLASSES if row[1] == self.name)


_CONTAINERS = {name: _Container(name) for name in {row[1] for row in tl_schema.CLASSES}}


def containers():
    return _CONTAINERS


def _encode(kind, value):
    if kind == 'int' or kind == '#':
        return _pack('<i', value or 0)
    if kind == 'long':
        return _pack('<q', value or 0)
    if kind == 'double':
        return _pack('<d', value or 0.0)
    if kind == 'Bool':
        return _pack('<I', _TRUE if value else _FALSE)
    if kind == 'string':
        return _blob(str(value or '').encode('utf-8'))
    if kind in ('bytes', 'buffer'):
        return _blob(value or b'')
    if kind in ('int128', 'int256'):
        length = 16 if kind == 'int128' else 32
        if len(value) != length:
            raise ValueError('Invalid length for ' + kind)
        return bytes(value)
    if kind.startswith(('Vector<', 'vector<')):
        inner = kind[7:-1]
        items = value or ()
        return (b'' if kind[0] == 'v' else _pack('<I', _VECTOR)) + _pack('<i', len(items)) + b''.join(_encode(inner, item) for item in items)
    if kind.startswith('%@'):
        return value.toByteArray()[4:]
    if kind.startswith(('@', '!')):
        if value is None:
            raise ValueError('Missing required TL object: ' + kind)
        if kind.startswith('@') and (not isinstance(value, TLObject) or not _matches_type(value._tl_row, kind[1:])):
            raise ValueError('Invalid TL object type for ' + kind)
        return value.toByteArray()
    raise ValueError('Unsupported TL value ' + kind)


def _decode(reader, kind):
    if kind in ('int', '#'):
        return reader.number('<i')
    if kind == 'long':
        return reader.number('<q')
    if kind == 'double':
        return reader.number('<d')
    if kind == 'Bool':
        value = reader.number('<I')
        if value not in (_TRUE, _FALSE):
            raise TLDecodeError('Invalid TL Bool constructor')
        return value == _TRUE
    if kind == 'string':
        return reader.blob().decode('utf-8', 'replace')
    if kind in ('bytes', 'buffer'):
        return reader.blob()
    if kind in ('int128', 'int256'):
        return reader.take(16 if kind == 'int128' else 32)
    if kind.startswith(('Vector<', 'vector<')):
        if reader.depth >= 96:
            raise TLDecodeError('TL nesting limit exceeded')
        reader.depth += 1
        try:
            if kind[0] == 'V' and reader.number('<I') != _VECTOR:
                raise TLDecodeError('Invalid TL vector constructor')
            count = reader.number('<i')
            if count < 0 or count > 100000 or count > len(reader.data) - reader.pos:
                raise TLDecodeError('Invalid TL vector length')
            return Vector(_decode(reader, kind[7:-1]) for _ in range(count))
        finally:
            reader.depth -= 1
    if kind.startswith('%@'):
        row = _ROWS[kind[2:]]
        return _decode_object(reader, row)
    if kind.startswith(('@', '!')):
        result = _decode_object(reader)
        if kind.startswith('@') and not _matches_type(result._tl_row, kind[1:]):
            raise TLDecodeError('Invalid TL object type for ' + kind)
        return result
    raise TLDecodeError('Unsupported TL value ' + kind)


def _decode_object(reader, row=None):
    if reader.depth >= 96:
        raise TLDecodeError('TL nesting limit exceeded')
    reader.depth += 1
    try:
        return _decode_object_fields(reader, row)
    finally:
        reader.depth -= 1


def _decode_object_fields(reader, row=None):
    if row is None:
        wire = reader.number('<I')
        key = _WIRES.get(wire)
        if key is None:
            raise TLDecodeError('Unknown TL constructor 0x%08x' % wire)
        row = _ROWS[key]
    result = _class(row[0])()
    for name, spec in row[10] or ():
        source, bit, kind = _condition(spec)
        if kind == '#':
            result.__dict__[name] = reader.number('<i')
        elif source is not None and kind == 'true':
            result.__dict__[name] = bool(result.__dict__[source] & bit)
        elif source is None or result.__dict__[source] & bit:
            result.__dict__[name] = _decode(reader, kind)
    return result


def deserialize(data, exception=True):
    reader = _Reader(data)
    result = _decode_object(reader)
    if exception and reader.pos != len(reader.data):
        raise TLDecodeError('Trailing bytes in TL response')
    return result


def deserialize_request(data, exception=True):
    result = deserialize(data, exception)
    if not result._tl_method:
        raise TLDecodeError('TL constructor is not an RPC method')
    return result


def make_error(code, text):
    return _class('TLRPC.TL_error')(code=int(code or 0), text=str(text or ''))


def deserialize_response(request, data, exception=True):
    spec = request._tl_row[15]
    reader = _Reader(data)
    if spec is not None and spec[0] == 'vector':
        result = _decode(reader, 'Vector<@' + spec[1] + '>')
    elif spec is not None and spec[0] == 'vector_int':
        result = _decode(reader, 'Vector<int>')
    elif spec is not None and spec[0] == 'vector_long':
        result = _decode(reader, 'Vector<long>')
    else:
        result = _decode_object(reader)
        if spec is not None and spec[0] == 'object' and not _matches_type(result._tl_row, spec[1]):
            raise TLDecodeError('Invalid TL response type for ' + spec[1])
    if exception and reader.pos != len(reader.data):
        raise TLDecodeError('Trailing bytes in TL response')
    return result
