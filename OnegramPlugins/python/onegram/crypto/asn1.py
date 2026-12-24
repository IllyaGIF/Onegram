import datetime

BOOLEAN = 0x01
INTEGER = 0x02
BIT_STRING = 0x03
OCTET_STRING = 0x04
NULL = 0x05
OBJECT_IDENTIFIER = 0x06
UTF8_STRING = 0x0c
SEQUENCE = 0x30
SET = 0x31
PRINTABLE_STRING = 0x13
T61_STRING = 0x14
IA5_STRING = 0x16
UTC_TIME = 0x17
GENERALIZED_TIME = 0x18
UNIVERSAL_STRING = 0x1c
BMP_STRING = 0x1e

STRING_TAGS = (UTF8_STRING, PRINTABLE_STRING, T61_STRING, IA5_STRING, UNIVERSAL_STRING, BMP_STRING, 0x12, 0x1a)


class DecodeError(ValueError):
    pass


class Element(object):
    __slots__ = ('tag', 'content', 'encoded', 'children_cache')

    def __init__(self, tag, content, encoded):
        self.tag = tag
        self.content = content
        self.encoded = encoded
        self.children_cache = None

    @property
    def constructed(self):
        return bool(self.tag & 0x20)

    @property
    def tag_class(self):
        return self.tag >> 6

    @property
    def number(self):
        return self.tag & 0x1f

    def is_context(self, number):
        return self.tag_class == 2 and self.number == number

    def children(self):
        if self.children_cache is None:
            if not self.constructed:
                raise DecodeError('primitive element has no children')
            self.children_cache = decode_all(self.content)
        return self.children_cache

    def integer(self):
        if self.tag != INTEGER:
            raise DecodeError('expected INTEGER, found tag 0x%02x' % self.tag)
        if not self.content:
            raise DecodeError('empty INTEGER')
        return int.from_bytes(self.content, 'big', signed=True)

    def oid(self):
        if self.tag != OBJECT_IDENTIFIER:
            raise DecodeError('expected OBJECT IDENTIFIER, found tag 0x%02x' % self.tag)
        return decode_oid(self.content)

    def bit_string(self):
        if self.tag != BIT_STRING or not self.content:
            raise DecodeError('expected BIT STRING')
        return self.content[1:], self.content[0]

    def octets(self):
        if self.tag != OCTET_STRING:
            raise DecodeError('expected OCTET STRING, found tag 0x%02x' % self.tag)
        return self.content

    def boolean(self):
        if self.tag != BOOLEAN or len(self.content) != 1:
            raise DecodeError('expected BOOLEAN')
        return self.content != b'\x00'

    def text(self):
        if self.tag == BMP_STRING:
            return self.content.decode('utf-16-be', 'replace')
        if self.tag == UNIVERSAL_STRING:
            return self.content.decode('utf-32-be', 'replace')
        if self.tag in (UTF8_STRING,):
            return self.content.decode('utf-8', 'replace')
        if self.tag == T61_STRING:
            return self.content.decode('latin-1')
        return self.content.decode('utf-8', 'replace')

    def time(self):
        text = self.content.decode('ascii')
        if self.tag == UTC_TIME:
            year = int(text[:2])
            year += 2000 if year < 50 else 1900
            rest = text[2:]
        elif self.tag == GENERALIZED_TIME:
            year = int(text[:4])
            rest = text[4:]
        else:
            raise DecodeError('expected time')
        rest = rest.rstrip('Z')
        fraction = 0
        if '.' in rest:
            rest, digits = rest.split('.', 1)
            fraction = int((digits + '000')[:3])
        month, day, hour, minute = int(rest[0:2]), int(rest[2:4]), int(rest[4:6]), int(rest[6:8])
        second = int(rest[8:10]) if len(rest) >= 10 else 0
        moment = datetime.datetime(year, month, day, hour, minute, second, tzinfo=datetime.timezone.utc)
        return int(moment.timestamp()) * 1000 + fraction


def _length(data, offset):
    if offset >= len(data):
        raise DecodeError('truncated length')
    first = data[offset]
    offset += 1
    if first < 0x80:
        return first, offset
    count = first & 0x7f
    if count == 0 or count > 8 or offset + count > len(data):
        raise DecodeError('unsupported length encoding')
    value = int.from_bytes(data[offset:offset + count], 'big')
    return value, offset + count


def decode_one(data, offset=0):
    if offset >= len(data):
        raise DecodeError('truncated element')
    start = offset
    tag = data[offset]
    offset += 1
    if tag & 0x1f == 0x1f:
        number = 0
        while True:
            if offset >= len(data):
                raise DecodeError('truncated tag')
            byte = data[offset]
            offset += 1
            number = (number << 7) | (byte & 0x7f)
            if not byte & 0x80:
                break
        tag = (tag & 0xe0) | min(number, 0x1e)
    length, offset = _length(data, offset)
    end = offset + length
    if end > len(data):
        raise DecodeError('element exceeds data')
    data = bytes(data)
    return Element(tag, data[offset:end], data[start:end]), end


def decode(data):
    element, end = decode_one(data, 0)
    if end != len(data):
        raise DecodeError('trailing data after element')
    return element


def decode_all(data):
    elements = []
    offset = 0
    while offset < len(data):
        element, offset = decode_one(data, offset)
        elements.append(element)
    return elements


def decode_oid(data):
    if not data:
        raise DecodeError('empty OBJECT IDENTIFIER')
    values = []
    value = 0
    for byte in data:
        value = (value << 7) | (byte & 0x7f)
        if not byte & 0x80:
            values.append(value)
            value = 0
    first = values[0]
    if first < 40:
        prefix = [0, first]
    elif first < 80:
        prefix = [1, first - 40]
    else:
        prefix = [2, first - 80]
    return '.'.join(str(part) for part in prefix + values[1:])


def encode_length(length):
    if length < 0x80:
        return bytes((length,))
    raw = length.to_bytes((length.bit_length() + 7) // 8, 'big')
    return bytes((0x80 | len(raw),)) + raw


def tlv(tag, content):
    content = bytes(content)
    return bytes((tag,)) + encode_length(len(content)) + content


def integer(value):
    length = max(1, (value.bit_length() + 8) // 8) if value >= 0 else max(1, ((~value).bit_length() + 8) // 8)
    return tlv(INTEGER, int(value).to_bytes(length, 'big', signed=True))


def sequence(*elements):
    return tlv(SEQUENCE, b''.join(elements))


def set_of(*elements):
    return tlv(SET, b''.join(sorted(elements)))


def octet_string(data):
    return tlv(OCTET_STRING, data)


def bit_string(data, unused=0):
    return tlv(BIT_STRING, bytes((unused,)) + bytes(data))


def null():
    return b'\x05\x00'


def boolean(value):
    return tlv(BOOLEAN, b'\xff' if value else b'\x00')


def utf8(text):
    return tlv(UTF8_STRING, text.encode('utf-8'))


def printable(text):
    return tlv(PRINTABLE_STRING, text.encode('ascii'))


def explicit(number, content):
    return tlv(0xa0 | number, content)


def implicit(number, content, constructed=False):
    return tlv((0xa0 if constructed else 0x80) | number, content)


def oid(text):
    parts = [int(part) for part in text.split('.')]
    if len(parts) < 2:
        raise ValueError('OBJECT IDENTIFIER needs two arcs')
    values = [parts[0] * 40 + parts[1]] + parts[2:]
    output = bytearray()
    for value in values:
        chunk = [value & 0x7f]
        value >>= 7
        while value:
            chunk.append(0x80 | (value & 0x7f))
            value >>= 7
        output.extend(reversed(chunk))
    return tlv(OBJECT_IDENTIFIER, output)


def utc_time(millis):
    moment = datetime.datetime.fromtimestamp(millis / 1000.0, datetime.timezone.utc)
    if 1950 <= moment.year < 2050:
        return tlv(UTC_TIME, moment.strftime('%y%m%d%H%M%SZ').encode('ascii'))
    return tlv(GENERALIZED_TIME, moment.strftime('%Y%m%d%H%M%SZ').encode('ascii'))


def algorithm(identifier, parameters=None):
    if parameters is None:
        return sequence(oid(identifier))
    return sequence(oid(identifier), parameters)
