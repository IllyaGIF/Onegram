import ctypes

POINTER_SIZE = ctypes.sizeof(ctypes.c_void_p)
QUALIFIERS = 'rnNoORVA+j'


class EncodingError(ValueError):
    pass


class CGPoint(ctypes.Structure):
    _fields_ = [('x', ctypes.c_double if POINTER_SIZE == 8 else ctypes.c_float),
                ('y', ctypes.c_double if POINTER_SIZE == 8 else ctypes.c_float)]

    def __repr__(self):
        return 'CGPoint(%g, %g)' % (self.x, self.y)


class CGSize(ctypes.Structure):
    _fields_ = [('width', CGPoint._fields_[0][1]), ('height', CGPoint._fields_[0][1])]

    def __repr__(self):
        return 'CGSize(%g, %g)' % (self.width, self.height)


class CGRect(ctypes.Structure):
    _fields_ = [('origin', CGPoint), ('size', CGSize)]

    @classmethod
    def make(cls, x, y, width, height):
        return cls(CGPoint(x, y), CGSize(width, height))

    def __repr__(self):
        return 'CGRect(%g, %g, %g, %g)' % (self.origin.x, self.origin.y, self.size.width, self.size.height)


class NSRange(ctypes.Structure):
    _fields_ = [('location', ctypes.c_ulong), ('length', ctypes.c_ulong)]

    def __repr__(self):
        return 'NSRange(%d, %d)' % (self.location, self.length)


class UIEdgeInsets(ctypes.Structure):
    _fields_ = [('top', CGPoint._fields_[0][1]), ('left', CGPoint._fields_[0][1]),
                ('bottom', CGPoint._fields_[0][1]), ('right', CGPoint._fields_[0][1])]


class CGAffineTransform(ctypes.Structure):
    _fields_ = [(name, CGPoint._fields_[0][1]) for name in ('a', 'b', 'c', 'd', 'tx', 'ty')]


class CATransform3D(ctypes.Structure):
    _fields_ = [('m%d%d' % (row, column), CGPoint._fields_[0][1]) for row in range(1, 5) for column in range(1, 5)]


STRUCTURES = {
    'CGPoint': CGPoint, 'NSPoint': CGPoint,
    'CGSize': CGSize, 'NSSize': CGSize,
    'CGRect': CGRect, 'NSRect': CGRect,
    '_NSRange': NSRange, 'NSRange': NSRange,
    'UIEdgeInsets': UIEdgeInsets,
    'CGAffineTransform': CGAffineTransform,
    'CATransform3D': CATransform3D,
}

SCALARS = {
    'c': ctypes.c_byte,
    'C': ctypes.c_ubyte,
    's': ctypes.c_short,
    'S': ctypes.c_ushort,
    'i': ctypes.c_int,
    'I': ctypes.c_uint,
    'l': ctypes.c_int32,
    'L': ctypes.c_uint32,
    'q': ctypes.c_longlong,
    'Q': ctypes.c_ulonglong,
    'f': ctypes.c_float,
    'd': ctypes.c_double,
    'D': ctypes.c_longdouble,
    'B': ctypes.c_bool,
    '*': ctypes.c_char_p,
    '@': ctypes.c_void_p,
    '#': ctypes.c_void_p,
    ':': ctypes.c_void_p,
    '?': ctypes.c_void_p,
}

KIND_VOID = 'void'
KIND_OBJECT = 'object'
KIND_CLASS = 'class'
KIND_SELECTOR = 'selector'
KIND_BLOCK = 'block'
KIND_POINTER = 'pointer'
KIND_STRING = 'string'
KIND_BOOL = 'bool'
KIND_INTEGER = 'integer'
KIND_FLOAT = 'float'
KIND_STRUCT = 'struct'
KIND_ARRAY = 'array'


class EncodedType(object):
    __slots__ = ('encoding', 'kind', 'ctype', 'name', 'fields', 'pointee')

    def __init__(self, encoding, kind, ctype, name=None, fields=None, pointee=None):
        self.encoding = encoding
        self.kind = kind
        self.ctype = ctype
        self.name = name
        self.fields = fields
        self.pointee = pointee

    def __repr__(self):
        return 'EncodedType(%r, %s)' % (self.encoding, self.kind)


_structure_cache = {}


def _structure(name, fields, union):
    if name and name in STRUCTURES and not union:
        return STRUCTURES[name]
    key = (name, tuple(field.encoding for field in fields), union)
    cached = _structure_cache.get(key)
    if cached is not None:
        return cached
    base = ctypes.Union if union else ctypes.Structure
    members = [('f%d' % index, field.ctype if field.ctype is not None else ctypes.c_void_p) for index, field in enumerate(fields)]
    generated = type(str(name or 'anonymous'), (base,), {'_fields_': members})
    _structure_cache[key] = generated
    return generated


class _Parser(object):
    def __init__(self, text):
        self.text = text
        self.position = 0

    def peek(self):
        return self.text[self.position] if self.position < len(self.text) else ''

    def take(self):
        character = self.peek()
        self.position += 1
        return character

    def skip_digits(self):
        while self.peek().isdigit() or self.peek() == '-':
            self.position += 1

    def skip_qualifiers(self):
        while self.peek() and self.peek() in QUALIFIERS:
            self.position += 1

    def parse(self):
        self.skip_qualifiers()
        start = self.position
        character = self.take()
        if not character:
            raise EncodingError('Unexpected end of type encoding %r' % self.text)
        if character == 'v':
            result = EncodedType('v', KIND_VOID, None)
        elif character == '@':
            if self.peek() == '?':
                self.position += 1
                if self.peek() == '<':
                    self._skip_balanced('<', '>')
                result = EncodedType('@?', KIND_BLOCK, ctypes.c_void_p)
            elif self.peek() == '"':
                end = self.text.index('"', self.position + 1)
                class_name = self.text[self.position + 1:end]
                self.position = end + 1
                result = EncodedType('@', KIND_OBJECT, ctypes.c_void_p, name=class_name)
            else:
                result = EncodedType('@', KIND_OBJECT, ctypes.c_void_p)
        elif character == '#':
            result = EncodedType('#', KIND_CLASS, ctypes.c_void_p)
        elif character == ':':
            result = EncodedType(':', KIND_SELECTOR, ctypes.c_void_p)
        elif character == '*':
            result = EncodedType('*', KIND_STRING, ctypes.c_char_p)
        elif character == 'B':
            result = EncodedType('B', KIND_BOOL, ctypes.c_bool)
        elif character in 'fdD':
            result = EncodedType(character, KIND_FLOAT, SCALARS[character])
        elif character in 'cCsSiIlLqQ':
            result = EncodedType(character, KIND_INTEGER, SCALARS[character])
        elif character == '?':
            result = EncodedType('?', KIND_POINTER, ctypes.c_void_p)
        elif character == '^':
            if self.peek() == '?':
                self.position += 1
                pointee = None
            else:
                pointee = self.parse()
            result = EncodedType(self.text[start:self.position], KIND_POINTER, ctypes.c_void_p, pointee=pointee)
        elif character == 'b':
            self.skip_digits()
            result = EncodedType(self.text[start:self.position], KIND_INTEGER, ctypes.c_uint)
        elif character == '[':
            count_start = self.position
            self.skip_digits()
            count = int(self.text[count_start:self.position] or 0)
            element = self.parse()
            if self.take() != ']':
                raise EncodingError('Malformed array encoding %r' % self.text)
            array_type = (element.ctype or ctypes.c_byte) * count
            result = EncodedType(self.text[start:self.position], KIND_ARRAY, array_type, fields=[element])
        elif character in '{(':
            closing = '}' if character == '{' else ')'
            name_start = self.position
            while self.peek() not in ('=', closing, ''):
                if self.peek() in '{(':
                    raise EncodingError('Malformed structure name in %r' % self.text)
                self.position += 1
            name = self.text[name_start:self.position]
            fields = []
            if self.peek() == '=':
                self.position += 1
                while self.peek() != closing:
                    if not self.peek():
                        raise EncodingError('Unterminated structure in %r' % self.text)
                    if self.peek() == '"':
                        end = self.text.index('"', self.position + 1)
                        self.position = end + 1
                    fields.append(self.parse())
            self.position += 1
            name = name if name != '?' else None
            if fields:
                ctype = _structure(name, fields, character == '(')
            elif name in STRUCTURES:
                ctype = STRUCTURES[name]
            else:
                ctype = None
            result = EncodedType(self.text[start:self.position], KIND_STRUCT, ctype, name=name, fields=fields)
        else:
            raise EncodingError('Unsupported type encoding %r in %r' % (character, self.text))
        self.skip_digits()
        return result

    def _skip_balanced(self, opening, closing):
        depth = 0
        while self.peek():
            character = self.take()
            if character == opening:
                depth += 1
            elif character == closing:
                depth -= 1
                if depth == 0:
                    return


def parse_type(text):
    parser = _Parser(text)
    result = parser.parse()
    return result


def parse_signature(text):
    parser = _Parser(text)
    types = []
    while parser.peek():
        types.append(parser.parse())
    if not types:
        raise EncodingError('Empty method signature')
    return types[0], types[1:]


def encode_ctype(ctype):
    if ctype is None:
        return 'v'
    for code, candidate in SCALARS.items():
        if candidate is ctype and code not in '@#:?*':
            return code
    if ctype is ctypes.c_void_p:
        return '^v'
    if ctype is ctypes.c_char_p:
        return '*'
    if isinstance(ctype, type) and issubclass(ctype, ctypes.Structure):
        name = next((key for key, value in STRUCTURES.items() if value is ctype and not key.startswith('NS')), ctype.__name__)
        return '{%s=%s}' % (name, ''.join(encode_ctype(field[1]) for field in ctype._fields_))
    raise EncodingError('Cannot encode ctypes type %r' % ctype)
