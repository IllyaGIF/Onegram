import math

from onegram import jcollections, jvm
from onegram.emulation import java_lang_core as core
from onegram.emulation.java_lang import Exception as JavaLangException
from onegram.jvm import JavaObject, java_class

_INT_MIN = -2147483648
_INT_MAX = 2147483647
_LONG_MIN = -9223372036854775808
_LONG_MAX = 9223372036854775807


@java_class('org.json.JSONException')
class JSONException(JavaLangException):
    pass


class _Null(JavaObject):
    def equals(self, other):
        return other is None or other is self

    def hashCode(self):
        return 0

    def toString(self):
        return 'null'

    def __eq__(self, other):
        return other is None or other is self

    def __hash__(self):
        return 0

    def __bool__(self):
        return False

    def __repr__(self):
        return 'null'


def _is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _type_name(value):
    if value is None:
        return 'null'
    if isinstance(value, bool):
        return 'java.lang.Boolean'
    if isinstance(value, str):
        return 'java.lang.String'
    if isinstance(value, core.Float32):
        return 'java.lang.Float'
    if isinstance(value, float):
        return 'java.lang.Double'
    if isinstance(value, int):
        return 'java.lang.Long' if isinstance(value, core.Long) or not _INT_MIN <= value <= _INT_MAX else 'java.lang.Integer'
    java = getattr(type(value), '__javaclass__', None)
    return java.getName() if java is not None else type(value).__name__


def _type_mismatch(name, value, required):
    if value is None:
        return JSONException('Value is null.') if name is None else JSONException('Value at %s is null.' % (name,))
    if isinstance(name, int):
        return JSONException('Value %s at %d of type %s cannot be converted to %s' % (value, name, _type_name(value), required))
    if name is None:
        return JSONException('Value %s of type %s cannot be converted to %s' % (value, _type_name(value), required))
    return JSONException('Value %s at %s of type %s cannot be converted to %s' % (value, name, _type_name(value), required))


def check_double(value):
    if math.isinf(value) or math.isnan(value):
        raise JSONException('Forbidden numeric value: ' + core.double_string(value))
    return value


def _double_value(value):
    if isinstance(value, float):
        return float(value)
    return float(int(value))


def _to_boolean(value):
    if isinstance(value, bool):
        return value
    if isinstance(value, str):
        lowered = value.lower()
        if lowered == 'true':
            return True
        if lowered == 'false':
            return False
    return None


def _to_double(value):
    if isinstance(value, bool):
        return None
    if _is_number(value):
        return _double_value(value)
    if isinstance(value, str):
        try:
            return float(core.Double.parseDouble(value))
        except Exception:
            return None
    return None


def _java_int(value, bits):
    if isinstance(value, float):
        return core.Math._to_int(float(value), bits)
    return core.wrap(int(value), bits)


def _to_integer(value):
    if isinstance(value, bool):
        return None
    if _is_number(value):
        return _java_int(value, 32)
    if isinstance(value, str):
        try:
            return core.Math._to_int(float(core.Double.parseDouble(value)), 32)
        except Exception:
            return None
    return None


def _to_long(value):
    if isinstance(value, bool):
        return None
    if _is_number(value):
        return _java_int(value, 64)
    if isinstance(value, str):
        try:
            return core.Math._to_int(float(core.Double.parseDouble(value)), 64)
        except Exception:
            return None
    return None


def _to_string(value):
    if isinstance(value, str):
        return value
    if value is not None:
        return core.value_string(value)
    return None


def number_to_string(number):
    if number is None:
        raise JSONException('Number must be non-null')
    if isinstance(number, float):
        value = float(number)
        check_double(value)
        single = isinstance(number, (core.Float32, core.Float))
        if not single and value == 0.0 and math.copysign(1.0, value) < 0:
            return '-0'
        long_value = core.Math._to_int(value, 64)
        if value == float(long_value):
            return str(long_value)
        return core.float_string(number) if single else core.double_string(value)
    return str(int(number))


def _is_array(value):
    java = getattr(type(value), '__javaclass__', None)
    return java is not None and java.isArray()


def wrap(value):
    if value is None:
        return NULL
    if isinstance(value, (JSONArray, JSONObject)) or value is NULL:
        return value
    try:
        if jcollections.is_map(value):
            return JSONObject(value)
        if _is_array(value) or isinstance(value, tuple):
            return JSONArray(value)
        if jcollections.is_collection(value) or isinstance(value, list):
            return JSONArray(value)
        if isinstance(value, (bool, int, float, str)):
            return value
        java = getattr(type(value), '__javaclass__', None)
        if java is not None and java.getName().startswith('java.'):
            return core.value_string(value)
    except Exception:
        pass
    return None


def quote(data):
    if data is None:
        return '""'
    stringer = JSONStringer()
    stringer._open(_NULL_SCOPE, '')
    stringer._string(data)
    stringer._close(_NULL_SCOPE, _NULL_SCOPE, '')
    return stringer.toString()


_EMPTY_ARRAY, _NONEMPTY_ARRAY, _EMPTY_OBJECT, _DANGLING_KEY, _NONEMPTY_OBJECT, _NULL_SCOPE = range(6)


@java_class('org.json.JSONStringer')
class JSONStringer(JavaObject):
    def __init__(self, indent_spaces=None):
        self._out = []
        self._stack = []
        self._indent = None if indent_spaces is None else ' ' * int(indent_spaces)

    def array(self):
        return self._open(_EMPTY_ARRAY, '[')

    def endArray(self):
        return self._close(_EMPTY_ARRAY, _NONEMPTY_ARRAY, ']')

    def object(self):
        return self._open(_EMPTY_OBJECT, '{')

    def endObject(self):
        return self._close(_EMPTY_OBJECT, _NONEMPTY_OBJECT, '}')

    def _open(self, empty, opening):
        if not self._stack and self._out:
            raise JSONException('Nesting problem: multiple top-level roots')
        self._before_value()
        self._stack.append(empty)
        self._out.append(opening)
        return self

    def _close(self, empty, nonempty, closing):
        context = self._peek()
        if context != nonempty and context != empty:
            raise JSONException('Nesting problem')
        self._stack.pop()
        if context == nonempty:
            self._newline()
        self._out.append(closing)
        return self

    def _peek(self):
        if not self._stack:
            raise JSONException('Nesting problem')
        return self._stack[-1]

    def _replace_top(self, scope):
        self._stack[-1] = scope

    def value(self, value):
        if not self._stack:
            raise JSONException('Nesting problem')
        if isinstance(value, JSONArray):
            value.writeTo(self)
            return self
        if isinstance(value, JSONObject):
            value.writeTo(self)
            return self
        self._before_value()
        if value is None or value is True or value is False or value is NULL:
            self._out.append('null' if value is None or value is NULL else ('true' if value else 'false'))
        elif isinstance(value, bool):
            self._out.append('true' if value else 'false')
        elif _is_number(value):
            self._out.append(number_to_string(value))
        else:
            self._string(core.value_string(value))
        return self

    def _string(self, value):
        out = self._out
        out.append('"')
        pieces = []
        for character in value:
            if character == '"' or character == '\\' or character == '/':
                pieces.append('\\' + character)
            elif character == '\t':
                pieces.append('\\t')
            elif character == '\b':
                pieces.append('\\b')
            elif character == '\n':
                pieces.append('\\n')
            elif character == '\r':
                pieces.append('\\r')
            elif character == '\f':
                pieces.append('\\f')
            elif ord(character) <= 0x1f:
                pieces.append('\\u%04x' % ord(character))
            else:
                pieces.append(character)
        out.append(''.join(pieces))
        out.append('"')

    def _newline(self):
        if self._indent is None:
            return
        self._out.append('\n')
        self._out.append(self._indent * len(self._stack))

    def key(self, name):
        if name is None:
            raise JSONException('Names must be non-null')
        self._before_key()
        self._string(str(name))
        return self

    def _before_key(self):
        context = self._peek()
        if context == _NONEMPTY_OBJECT:
            self._out.append(',')
        elif context != _EMPTY_OBJECT:
            raise JSONException('Nesting problem')
        self._newline()
        self._replace_top(_DANGLING_KEY)

    def _before_value(self):
        if not self._stack:
            return
        context = self._peek()
        if context == _EMPTY_ARRAY:
            self._replace_top(_NONEMPTY_ARRAY)
            self._newline()
        elif context == _NONEMPTY_ARRAY:
            self._out.append(',')
            self._newline()
        elif context == _DANGLING_KEY:
            self._out.append(': ' if self._indent is not None else ':')
            self._replace_top(_NONEMPTY_OBJECT)
        elif context != _NULL_SCOPE:
            raise JSONException('Nesting problem')

    def toString(self):
        return None if not self._out else ''.join(self._out)


@java_class('org.json.JSONTokener')
class JSONTokener(JavaObject):
    def __init__(self, text):
        if text is not None and text.startswith('\ufeff'):
            text = text[1:]
        self._in = text
        self._pos = 0

    def nextValue(self):
        character = self._next_clean_internal()
        if character == -1:
            raise self.syntaxError('End of input')
        if character == '{':
            return self._read_object()
        if character == '[':
            return self._read_array()
        if character == "'" or character == '"':
            return self.nextString(character)
        self._pos -= 1
        return self._read_literal()

    def _next_clean_internal(self):
        text = self._in
        while self._pos < len(text):
            character = text[self._pos]
            self._pos += 1
            if character in '\t \n\r':
                continue
            if character == '/':
                if self._pos == len(text):
                    return character
                peek = text[self._pos]
                if peek == '*':
                    self._pos += 1
                    end = text.find('*/', self._pos)
                    if end == -1:
                        raise self.syntaxError('Unterminated comment')
                    self._pos = end + 2
                    continue
                if peek == '/':
                    self._pos += 1
                    self._skip_to_end_of_line()
                    continue
                return character
            if character == '#':
                self._skip_to_end_of_line()
                continue
            return character
        return -1

    def _skip_to_end_of_line(self):
        text = self._in
        while self._pos < len(text):
            character = text[self._pos]
            if character == '\r' or character == '\n':
                self._pos += 1
                break
            self._pos += 1

    def nextString(self, quote):
        builder = None
        start = self._pos
        text = self._in
        while self._pos < len(text):
            character = text[self._pos]
            self._pos += 1
            if character == quote:
                if builder is None:
                    return text[start:self._pos - 1]
                builder.append(text[start:self._pos - 1])
                return ''.join(builder)
            if character == '\\':
                if self._pos == len(text):
                    raise self.syntaxError('Unterminated escape sequence')
                if builder is None:
                    builder = []
                builder.append(text[start:self._pos - 1])
                builder.append(self._read_escape_character())
                start = self._pos
        raise self.syntaxError('Unterminated string')

    def _read_escape_character(self):
        text = self._in
        escaped = text[self._pos]
        self._pos += 1
        if escaped == 'u':
            if self._pos + 4 > len(text):
                raise self.syntaxError('Unterminated escape sequence')
            digits = text[self._pos:self._pos + 4]
            self._pos += 4
            if not all(item in '0123456789abcdefABCDEF' for item in digits):
                raise self.syntaxError('Invalid escape sequence: ' + digits)
            return chr(int(digits, 16))
        return {'t': '\t', 'b': '\b', 'n': '\n', 'r': '\r', 'f': '\f'}.get(escaped, escaped)

    def _read_literal(self):
        literal = self._next_to_internal('{}[]/\\:,=;# \t\f\r\n')
        if not literal:
            raise self.syntaxError('Expected literal value')
        lowered = literal.lower()
        if lowered == 'null':
            return NULL
        if lowered == 'true':
            return True
        if lowered == 'false':
            return False
        if '.' not in literal:
            base = 10
            number = literal
            if number.startswith('0x') or number.startswith('0X'):
                number = number[2:]
                base = 16
            elif number.startswith('0') and len(number) > 1:
                number = number[1:]
                base = 8
            try:
                value = core.Long.parseLong(number, base)
            except Exception:
                value = None
            if value is not None:
                if _INT_MIN <= value <= _INT_MAX:
                    return core.Integer(value)
                return core.Long(value)
        try:
            return core.Double(core.Double.parseDouble(literal))
        except Exception:
            pass
        return str(literal)

    def _next_to_internal(self, excluded):
        start = self._pos
        text = self._in
        while self._pos < len(text):
            character = text[self._pos]
            if character == '\r' or character == '\n' or character in excluded:
                return text[start:self._pos]
            self._pos += 1
        return text[start:]

    def _read_object(self):
        result = JSONObject()
        first = self._next_clean_internal()
        if first == '}':
            return result
        if first != -1:
            self._pos -= 1
        while True:
            name = self.nextValue()
            if not isinstance(name, str):
                if name is None:
                    raise self.syntaxError('Names cannot be null')
                raise self.syntaxError('Names must be strings, but %s is of type %s' % (core.value_string(name), _type_name(name)))
            separator = self._next_clean_internal()
            if separator != ':' and separator != '=':
                raise self.syntaxError("Expected ':' after " + name)
            if self._pos < len(self._in) and self._in[self._pos] == '>':
                self._pos += 1
            result.put(name, self.nextValue())
            following = self._next_clean_internal()
            if following == '}':
                return result
            if following == ';' or following == ',':
                continue
            raise self.syntaxError('Unterminated object')

    def _read_array(self):
        result = JSONArray()
        trailing_separator = False
        while True:
            character = self._next_clean_internal()
            if character == -1:
                raise self.syntaxError('Unterminated array')
            if character == ']':
                if trailing_separator:
                    result.put(None)
                return result
            if character == ',' or character == ';':
                result.put(None)
                trailing_separator = True
                continue
            self._pos -= 1
            result.put(self.nextValue())
            following = self._next_clean_internal()
            if following == ']':
                return result
            if following == ',' or following == ';':
                trailing_separator = True
                continue
            raise self.syntaxError('Unterminated array')

    def syntaxError(self, message):
        return JSONException(message + str(self))

    def toString(self):
        return ' at character %d of %s' % (self._pos, self._in)

    def more(self):
        return self._pos < len(self._in)

    def next(self, *arguments):
        if not arguments:
            if self._pos < len(self._in):
                character = self._in[self._pos]
                self._pos += 1
                return character
            return '\x00'
        value = arguments[0]
        if isinstance(value, str) and len(value) == 1:
            result = self.next()
            if result != value:
                raise self.syntaxError('Expected %s but was %s' % (value, result))
            return result
        length = int(value)
        if self._pos + length > len(self._in):
            raise self.syntaxError('%d is out of bounds' % length)
        result = self._in[self._pos:self._pos + length]
        self._pos += length
        return result

    def nextClean(self):
        character = self._next_clean_internal()
        return '\x00' if character == -1 else character

    def nextTo(self, excluded):
        if excluded is None:
            raise jvm.require_class('java.lang.NullPointerException')._python_class('excluded == null')
        if isinstance(excluded, str) and len(excluded) != 1:
            return self._next_to_internal(excluded).strip()
        return self._next_to_internal(str(excluded)).strip()

    def skipTo(self, target):
        index = self._in.find(target, self._pos)
        if index == -1:
            return '\x00'
        self._pos = index
        return target

    def skipPast(self, thru):
        index = self._in.find(thru, self._pos)
        self._pos = len(self._in) if index == -1 else index + len(thru)

    def back(self):
        self._pos -= 1
        if self._pos == -1:
            self._pos = 0

    @staticmethod
    def dehexchar(hex_char):
        if '0' <= hex_char <= '9':
            return ord(hex_char) - ord('0')
        if 'A' <= hex_char <= 'F':
            return ord(hex_char) - ord('A') + 10
        if 'a' <= hex_char <= 'f':
            return ord(hex_char) - ord('a') + 10
        return -1


def _put_coerce(value):
    if isinstance(value, float) and not isinstance(value, bool):
        check_double(float(value))
    return value


@java_class('org.json.JSONObject')
class JSONObject(JavaObject):
    def __init__(self, *arguments):
        self._values = {}
        if not arguments:
            return
        source = arguments[0]
        if len(arguments) == 2:
            names = arguments[1]
            for name in names:
                value = source.opt(name)
                if value is not None:
                    self._values[name] = value
            return
        if isinstance(source, JSONTokener):
            parsed = source.nextValue()
            if not isinstance(parsed, JSONObject):
                raise _type_mismatch(None, parsed, 'JSONObject')
            self._values = parsed._values
            return
        if isinstance(source, str):
            parsed = JSONTokener(source).nextValue()
            if not isinstance(parsed, JSONObject):
                raise _type_mismatch(None, parsed, 'JSONObject')
            self._values = parsed._values
            return
        if source is None:
            raise jvm.require_class('java.lang.NullPointerException')._python_class('copyFrom == null')
        for key, value in _map_items(source):
            if key is None:
                raise jvm.require_class('java.lang.NullPointerException')._python_class('key == null')
            if not isinstance(key, str):
                raise jvm.ClassCastException('%s cannot be cast to java.lang.String' % _type_name(key))
            self._values[key] = wrap(value)

    def length(self):
        return len(self._values)

    def put(self, name, value):
        if value is None:
            self._values.pop(self._check_name(name), None)
            return self
        self._values[self._check_name(name)] = _put_coerce(value)
        return self

    def putOpt(self, name, value):
        if name is None or value is None:
            return self
        return self.put(name, value)

    def accumulate(self, name, value):
        current = self._values.get(self._check_name(name))
        if current is None:
            return self.put(name, value)
        if isinstance(current, JSONArray):
            current._check_put(value)
        else:
            array = JSONArray()
            array._check_put(current)
            array._check_put(value)
            self._values[name] = array
        return self

    def append(self, name, value):
        current = self._values.get(self._check_name(name))
        if isinstance(current, JSONArray):
            array = current
        elif current is None:
            array = JSONArray()
            self._values[name] = array
        else:
            raise JSONException('Key ' + name + ' is not a JSONArray')
        array._check_put(value)
        return self

    def _check_name(self, name):
        if name is None:
            raise JSONException('Names must be non-null')
        return name

    def remove(self, name):
        return self._values.pop(name, None)

    def isNull(self, name):
        value = self._values.get(name)
        return value is None or value is NULL

    def has(self, name):
        return name in self._values

    def get(self, name):
        if name not in self._values or self._values[name] is None:
            raise JSONException('No value for ' + str(name))
        return self._values[name]

    def opt(self, name):
        if name is None:
            return None
        return self._values.get(name)

    def getBoolean(self, name):
        value = self.get(name)
        result = _to_boolean(value)
        if result is None:
            raise _type_mismatch(name, value, 'boolean')
        return result

    def optBoolean(self, name, fallback=False):
        result = _to_boolean(self.opt(name))
        return fallback if result is None else result

    def getDouble(self, name):
        value = self.get(name)
        result = _to_double(value)
        if result is None:
            raise _type_mismatch(name, value, 'double')
        return result

    def optDouble(self, name, fallback=math.nan):
        result = _to_double(self.opt(name))
        return fallback if result is None else result

    def getInt(self, name):
        value = self.get(name)
        result = _to_integer(value)
        if result is None:
            raise _type_mismatch(name, value, 'int')
        return result

    def optInt(self, name, fallback=0):
        result = _to_integer(self.opt(name))
        return fallback if result is None else result

    def getLong(self, name):
        value = self.get(name)
        result = _to_long(value)
        if result is None:
            raise _type_mismatch(name, value, 'long')
        return result

    def optLong(self, name, fallback=0):
        result = _to_long(self.opt(name))
        return fallback if result is None else result

    def getString(self, name):
        value = self.get(name)
        result = _to_string(value)
        if result is None:
            raise _type_mismatch(name, value, 'String')
        return result

    def optString(self, name, fallback=''):
        result = _to_string(self.opt(name))
        return fallback if result is None else result

    def getJSONArray(self, name):
        value = self.get(name)
        if isinstance(value, JSONArray):
            return value
        raise _type_mismatch(name, value, 'JSONArray')

    def optJSONArray(self, name):
        value = self.opt(name)
        return value if isinstance(value, JSONArray) else None

    def getJSONObject(self, name):
        value = self.get(name)
        if isinstance(value, JSONObject):
            return value
        raise _type_mismatch(name, value, 'JSONObject')

    def optJSONObject(self, name):
        value = self.opt(name)
        return value if isinstance(value, JSONObject) else None

    def toJSONArray(self, names):
        result = JSONArray()
        if names is None:
            return None
        length = names.length()
        if length == 0:
            return None
        for index in range(length):
            result.put(self.opt(_to_string(names.opt(index))))
        return result

    def keys(self):
        return jcollections.JavaIterator(list(self._values.keys()), lambda key, _index: self._values.pop(key, None))

    def keySet(self):
        return jcollections.PythonSetView(_KeySet(self._values))

    def names(self):
        return None if not self._values else JSONArray(list(self._values.keys()))

    def toString(self, *arguments):
        try:
            stringer = JSONStringer(arguments[0]) if arguments else JSONStringer()
            self.writeTo(stringer)
            return stringer.toString()
        except JSONException:
            return None

    def writeTo(self, stringer):
        stringer.object()
        for key, value in self._values.items():
            stringer.key(key).value(value)
        stringer.endObject()

    @staticmethod
    def numberToString(number):
        return number_to_string(number)

    @staticmethod
    def quote(data):
        return quote(data)

    @staticmethod
    def wrap(value):
        return wrap(value)

    def __iter__(self):
        return iter(list(self._values.keys()))

    def __len__(self):
        return len(self._values)

    def __contains__(self, name):
        return name in self._values

    def __getitem__(self, name):
        return self.get(name)

    def __setitem__(self, name, value):
        self.put(name, value)

    def __str__(self):
        return self.toString()

    def __repr__(self):
        return self.toString()


class _KeySet(object):
    def __init__(self, values):
        self._values = values

    def __contains__(self, key):
        return key in self._values

    def __iter__(self):
        return iter(list(self._values))

    def __len__(self):
        return len(self._values)

    def add(self, key):
        raise jvm.require_class('java.lang.UnsupportedOperationException')._python_class()

    def discard(self, key):
        self._values.pop(key, None)

    def clear(self):
        self._values.clear()


def _map_items(source):
    if isinstance(source, dict):
        return list(source.items())
    if hasattr(source, 'entrySet'):
        return [(entry.getKey(), entry.getValue()) for entry in source.entrySet()]
    if hasattr(source, 'items'):
        return list(source.items())
    raise _type_mismatch(None, source, 'JSONObject')


@java_class('org.json.JSONArray')
class JSONArray(JavaObject):
    def __init__(self, source=None):
        self._values = []
        if source is None:
            return
        if isinstance(source, JSONTokener):
            parsed = source.nextValue()
            if not isinstance(parsed, JSONArray):
                raise _type_mismatch(None, parsed, 'JSONArray')
            self._values = parsed._values
            return
        if isinstance(source, str):
            parsed = JSONTokener(source).nextValue()
            if not isinstance(parsed, JSONArray):
                raise _type_mismatch(None, parsed, 'JSONArray')
            self._values = parsed._values
            return
        if _is_array(source) or isinstance(source, (list, tuple)) or jcollections.is_collection(source):
            for value in list(source):
                self.put(wrap(value))
            return
        raise JSONException('Not a primitive array: ' + _type_name(source))

    def length(self):
        return len(self._values)

    def put(self, *arguments):
        if len(arguments) == 1:
            value = arguments[0]
            if isinstance(value, float) and not isinstance(value, bool):
                check_double(float(value))
            self._values.append(value)
            return self
        index, value = int(arguments[0]), arguments[1]
        if isinstance(value, float) and not isinstance(value, bool):
            check_double(float(value))
        while len(self._values) <= index:
            self._values.append(None)
        self._values[index] = value
        return self

    def _check_put(self, value):
        if isinstance(value, float) and not isinstance(value, bool):
            check_double(float(value))
        self._values.append(value)

    def putAll(self, values):
        for value in list(values._values if isinstance(values, JSONArray) else values):
            self.put(wrap(value))
        return self

    def isNull(self, index):
        value = self.opt(index)
        return value is None or value is NULL

    def get(self, index):
        index = int(index)
        if index < 0 or index >= len(self._values):
            raise JSONException('Index %d out of range [0..%d)' % (index, len(self._values)))
        value = self._values[index]
        if value is None:
            raise JSONException('Value at %d is null.' % index)
        return value

    def opt(self, index):
        index = int(index)
        if index < 0 or index >= len(self._values):
            return None
        return self._values[index]

    def remove(self, index):
        index = int(index)
        if index < 0 or index >= len(self._values):
            return None
        return self._values.pop(index)

    def getBoolean(self, index):
        value = self.get(index)
        result = _to_boolean(value)
        if result is None:
            raise _type_mismatch(index, value, 'boolean')
        return result

    def optBoolean(self, index, fallback=False):
        result = _to_boolean(self.opt(index))
        return fallback if result is None else result

    def getDouble(self, index):
        value = self.get(index)
        result = _to_double(value)
        if result is None:
            raise _type_mismatch(index, value, 'double')
        return result

    def optDouble(self, index, fallback=math.nan):
        result = _to_double(self.opt(index))
        return fallback if result is None else result

    def getInt(self, index):
        value = self.get(index)
        result = _to_integer(value)
        if result is None:
            raise _type_mismatch(index, value, 'int')
        return result

    def optInt(self, index, fallback=0):
        result = _to_integer(self.opt(index))
        return fallback if result is None else result

    def getLong(self, index):
        value = self.get(index)
        result = _to_long(value)
        if result is None:
            raise _type_mismatch(index, value, 'long')
        return result

    def optLong(self, index, fallback=0):
        result = _to_long(self.opt(index))
        return fallback if result is None else result

    def getString(self, index):
        value = self.get(index)
        result = _to_string(value)
        if result is None:
            raise _type_mismatch(index, value, 'String')
        return result

    def optString(self, index, fallback=''):
        result = _to_string(self.opt(index))
        return fallback if result is None else result

    def getJSONArray(self, index):
        value = self.get(index)
        if isinstance(value, JSONArray):
            return value
        raise _type_mismatch(index, value, 'JSONArray')

    def optJSONArray(self, index):
        value = self.opt(index)
        return value if isinstance(value, JSONArray) else None

    def getJSONObject(self, index):
        value = self.get(index)
        if isinstance(value, JSONObject):
            return value
        raise _type_mismatch(index, value, 'JSONObject')

    def optJSONObject(self, index):
        value = self.opt(index)
        return value if isinstance(value, JSONObject) else None

    def toJSONObject(self, names):
        result = JSONObject()
        length = min(names.length(), len(self._values))
        if length == 0:
            return None
        for index in range(length):
            result.put(_to_string(names.opt(index)), self.opt(index))
        return result

    def join(self, separator):
        stringer = JSONStringer()
        stringer._open(_NULL_SCOPE, '')
        for index, value in enumerate(self._values):
            if index > 0:
                stringer._out.append(separator)
            stringer.value(value)
        stringer._close(_NULL_SCOPE, _NULL_SCOPE, '')
        return ''.join(stringer._out)

    def toString(self, *arguments):
        try:
            stringer = JSONStringer(arguments[0]) if arguments else JSONStringer()
            self.writeTo(stringer)
            return stringer.toString()
        except JSONException:
            return None

    def writeTo(self, stringer):
        stringer.array()
        for value in self._values:
            stringer.value(value)
        stringer.endArray()

    def equals(self, other):
        return isinstance(other, JSONArray) and jcollections.jequals(jcollections.ArrayList(self._values), jcollections.ArrayList(other._values))

    def hashCode(self):
        return jcollections.ArrayList(self._values).hashCode()

    def iterator(self):
        return jcollections.JavaIterator(self._values, lambda _value, index: self._values.pop(index))

    def __iter__(self):
        return iter(list(self._values))

    def __len__(self):
        return len(self._values)

    def __getitem__(self, index):
        return self.get(index)

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()

    def __str__(self):
        return self.toString()

    def __repr__(self):
        return self.toString()


NULL = _Null()
JSONObject.NULL = NULL
jvm.bind(_Null, 'org.json.JSONObject$1')
