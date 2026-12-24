from onegram import jvm
from onegram.emulation import java_io
from onegram.emulation.java_lang_core import Double, Enum, Integer, Long, Math, _FloatBox, compose, define_enum, double_string, utf16, value_string
from onegram.jcollections import _exc
from onegram.jvm import java_class


@java_class('android.util.JsonToken')
class JsonToken(Enum):
    pass


define_enum(JsonToken, ('BEGIN_ARRAY', 'END_ARRAY', 'BEGIN_OBJECT', 'END_OBJECT', 'NAME', 'STRING', 'NUMBER', 'BOOLEAN', 'NULL', 'END_DOCUMENT'))


@java_class('android.util.MalformedJsonException')
class MalformedJsonException(java_io.IOException):
    java_name = 'android.util.MalformedJsonException'


_EMPTY_ARRAY = 'EMPTY_ARRAY'
_NONEMPTY_ARRAY = 'NONEMPTY_ARRAY'
_EMPTY_OBJECT = 'EMPTY_OBJECT'
_DANGLING_NAME = 'DANGLING_NAME'
_NONEMPTY_OBJECT = 'NONEMPTY_OBJECT'
_EMPTY_DOCUMENT = 'EMPTY_DOCUMENT'
_NONEMPTY_DOCUMENT = 'NONEMPTY_DOCUMENT'
_CLOSED = 'CLOSED'
_TRUE = 'true'
_FALSE = 'false'
_LITERAL_LENIENT = frozenset('/\\;#=')
_LITERAL_END = frozenset('{}[]:, \t\f\r\n')


@java_class('android.util.JsonReader')
class JsonReader(java_io.Closeable):
    def __init__(self, source):
        if source is None:
            raise _exc('java.lang.NullPointerException', 'in == null')
        self._in = source
        self._lenient = False
        self._buffer = jvm.array_type('char')(1024)
        self._pos = 0
        self._limit = 0
        self._buffer_start_line = 1
        self._buffer_start_column = 1
        self._stack = [_EMPTY_DOCUMENT]
        self._token = None
        self._name = None
        self._value = None
        self._value_pos = 0
        self._value_length = 0
        self._skipping = False

    def setLenient(self, lenient):
        self._lenient = bool(lenient)

    def isLenient(self):
        return self._lenient

    def beginArray(self):
        self._expect(JsonToken.BEGIN_ARRAY)

    def endArray(self):
        self._expect(JsonToken.END_ARRAY)

    def beginObject(self):
        self._expect(JsonToken.BEGIN_OBJECT)

    def endObject(self):
        self._expect(JsonToken.END_OBJECT)

    def _expect(self, expected):
        self.peek()
        if self._token is not expected:
            raise _exc('java.lang.IllegalStateException', 'Expected %s but was %s' % (expected.toString(), value_string(self.peek())))
        self._advance()

    def hasNext(self):
        self.peek()
        return self._token is not JsonToken.END_OBJECT and self._token is not JsonToken.END_ARRAY

    def peek(self):
        if self._token is not None:
            return self._token
        top = self._stack[-1]
        if top == _EMPTY_DOCUMENT:
            self._stack[-1] = _NONEMPTY_DOCUMENT
            first = self._next_value()
            if not self._lenient and self._token is not JsonToken.BEGIN_ARRAY and self._token is not JsonToken.BEGIN_OBJECT:
                raise java_io.IOException("Expected JSON document to start with '[' or '{' but was " + value_string(self._token))
            return first
        if top == _EMPTY_ARRAY:
            return self._next_in_array(True)
        if top == _NONEMPTY_ARRAY:
            return self._next_in_array(False)
        if top == _EMPTY_OBJECT:
            return self._next_in_object(True)
        if top == _DANGLING_NAME:
            return self._object_value()
        if top == _NONEMPTY_OBJECT:
            return self._next_in_object(False)
        if top == _NONEMPTY_DOCUMENT:
            try:
                token = self._next_value()
                if self._lenient:
                    return token
                raise self._syntax_error('Expected EOF')
            except java_io.EOFException:
                self._token = JsonToken.END_DOCUMENT
                return self._token
        raise _exc('java.lang.IllegalStateException', 'JsonReader is closed')

    def _advance(self):
        self.peek()
        result = self._token
        self._token = None
        self._value = None
        self._name = None
        return result

    def nextName(self):
        self.peek()
        if self._token is not JsonToken.NAME:
            raise _exc('java.lang.IllegalStateException', 'Expected a name but was ' + value_string(self.peek()))
        result = self._name
        self._advance()
        return result

    def nextString(self):
        self.peek()
        if self._token is not JsonToken.STRING and self._token is not JsonToken.NUMBER:
            raise _exc('java.lang.IllegalStateException', 'Expected a string but was ' + value_string(self.peek()))
        result = self._value
        self._advance()
        return result

    def nextBoolean(self):
        self.peek()
        if self._token is not JsonToken.BOOLEAN:
            raise _exc('java.lang.IllegalStateException', 'Expected a boolean but was ' + value_string(self._token))
        result = self._value == _TRUE
        self._advance()
        return result

    def nextNull(self):
        self.peek()
        if self._token is not JsonToken.NULL:
            raise _exc('java.lang.IllegalStateException', 'Expected null but was ' + value_string(self._token))
        self._advance()

    def nextDouble(self):
        self.peek()
        if self._token is not JsonToken.STRING and self._token is not JsonToken.NUMBER:
            raise _exc('java.lang.IllegalStateException', 'Expected a double but was ' + value_string(self._token))
        result = Double.parseDouble(self._value)
        self._advance()
        return result

    def _next_integral(self, kind, bits, parse):
        self.peek()
        if self._token is not JsonToken.STRING and self._token is not JsonToken.NUMBER:
            raise _exc('java.lang.IllegalStateException', 'Expected %s but was %s' % (kind, value_string(self._token)))
        try:
            result = parse(self._value)
        except jvm.require_class('java.lang.NumberFormatException')._python_class:
            as_double = Double.parseDouble(self._value)
            result = Math._to_int(as_double, bits)
            if float(result) != as_double:
                raise _exc('java.lang.NumberFormatException', self._value)
        self._advance()
        return result

    def nextLong(self):
        return self._next_integral('a long', 64, Long.parseLong)

    def nextInt(self):
        return self._next_integral('an int', 32, Integer.parseInt)

    def close(self):
        self._value = None
        self._token = None
        self._stack = [_CLOSED]
        self._in.close()

    def skipValue(self):
        self._skipping = True
        try:
            if not self.hasNext() or self.peek() is JsonToken.END_DOCUMENT:
                raise _exc('java.lang.IllegalStateException', 'No element left to skip')
            count = 0
            while True:
                token = self._advance()
                if token is JsonToken.BEGIN_ARRAY or token is JsonToken.BEGIN_OBJECT:
                    count += 1
                elif token is JsonToken.END_ARRAY or token is JsonToken.END_OBJECT:
                    count -= 1
                if count == 0:
                    break
        finally:
            self._skipping = False

    def _next_in_array(self, first):
        if first:
            self._stack[-1] = _NONEMPTY_ARRAY
        else:
            character = self._next_non_whitespace()
            if character == ']':
                self._stack.pop()
                self._token = JsonToken.END_ARRAY
                return self._token
            if character == ';':
                self._check_lenient()
            elif character != ',':
                raise self._syntax_error('Unterminated array')
        character = self._next_non_whitespace()
        if character == ']' and first:
            self._stack.pop()
            self._token = JsonToken.END_ARRAY
            return self._token
        if character in (']', ';', ','):
            self._check_lenient()
            self._pos -= 1
            self._value = 'null'
            self._token = JsonToken.NULL
            return self._token
        self._pos -= 1
        return self._next_value()

    def _next_in_object(self, first):
        character = self._next_non_whitespace()
        if character == '}':
            self._stack.pop()
            self._token = JsonToken.END_OBJECT
            return self._token
        if first:
            self._pos -= 1
        elif character not in (';', ','):
            raise self._syntax_error('Unterminated object')
        quote = self._next_non_whitespace()
        if quote == "'":
            self._check_lenient()
            self._name = self._next_quoted(quote)
        elif quote == '"':
            self._name = self._next_quoted(quote)
        else:
            self._check_lenient()
            self._pos -= 1
            self._name = self._next_literal(False)
            if not self._name:
                raise self._syntax_error('Expected name')
        self._stack[-1] = _DANGLING_NAME
        self._token = JsonToken.NAME
        return self._token

    def _object_value(self):
        character = self._next_non_whitespace()
        if character == '=':
            self._check_lenient()
            if (self._pos < self._limit or self._fill_buffer(1)) and self._buffer[self._pos] == '>':
                self._pos += 1
        elif character != ':':
            raise self._syntax_error("Expected ':'")
        self._stack[-1] = _NONEMPTY_OBJECT
        return self._next_value()

    def _next_value(self):
        character = self._next_non_whitespace()
        if character == '{':
            self._stack.append(_EMPTY_OBJECT)
            self._token = JsonToken.BEGIN_OBJECT
            return self._token
        if character == '[':
            self._stack.append(_EMPTY_ARRAY)
            self._token = JsonToken.BEGIN_ARRAY
            return self._token
        if character == "'":
            self._check_lenient()
        if character in ("'", '"'):
            self._value = self._next_quoted(character)
            self._token = JsonToken.STRING
            return self._token
        self._pos -= 1
        return self._read_literal()

    def _fill_buffer(self, minimum):
        buffer = self._buffer
        for index in range(self._pos):
            if buffer[index] == '\n':
                self._buffer_start_line += 1
                self._buffer_start_column = 1
            else:
                self._buffer_start_column += 1
        if self._limit != self._pos:
            self._limit -= self._pos
            buffer[0:self._limit] = buffer[self._pos:self._pos + self._limit]
        else:
            self._limit = 0
        self._pos = 0
        while True:
            total = self._in.read(buffer, self._limit, len(buffer) - self._limit)
            if total == -1:
                return False
            self._limit += total
            if self._buffer_start_line == 1 and self._buffer_start_column == 1 and self._limit > 0 and buffer[0] == '\ufeff':
                self._pos += 1
                self._buffer_start_column -= 1
            if self._limit >= minimum:
                return True

    def _line_number(self):
        result = self._buffer_start_line
        for index in range(self._pos):
            if self._buffer[index] == '\n':
                result += 1
        return result

    def _column_number(self):
        result = self._buffer_start_column
        for index in range(self._pos):
            if self._buffer[index] == '\n':
                result = 1
            else:
                result += 1
        return result

    def _next_non_whitespace(self):
        while self._pos < self._limit or self._fill_buffer(1):
            character = self._buffer[self._pos]
            self._pos += 1
            if character in '\t \n\r':
                continue
            if character == '/':
                if self._pos == self._limit and not self._fill_buffer(1):
                    return character
                self._check_lenient()
                following = self._buffer[self._pos]
                if following == '*':
                    self._pos += 1
                    if not self._skip_to('*/'):
                        raise self._syntax_error('Unterminated comment')
                    self._pos += 2
                    continue
                if following == '/':
                    self._pos += 1
                    self._skip_to_end_of_line()
                    continue
                return character
            if character == '#':
                self._check_lenient()
                self._skip_to_end_of_line()
                continue
            return character
        raise java_io.EOFException('End of input')

    def _check_lenient(self):
        if not self._lenient:
            raise self._syntax_error('Use JsonReader.setLenient(true) to accept malformed JSON')

    def _skip_to_end_of_line(self):
        while self._pos < self._limit or self._fill_buffer(1):
            character = self._buffer[self._pos]
            self._pos += 1
            if character in '\r\n':
                break

    def _skip_to(self, target):
        length = len(target)
        while self._pos + length <= self._limit or self._fill_buffer(length):
            if ''.join(self._buffer[self._pos:self._pos + length]) == target:
                return True
            self._pos += 1
        return False

    def _next_quoted(self, quote):
        builder = None
        buffer = self._buffer
        while True:
            start = self._pos
            while self._pos < self._limit:
                character = buffer[self._pos]
                self._pos += 1
                if character == quote:
                    if self._skipping:
                        return 'skipped!'
                    if builder is None:
                        return compose(''.join(buffer[start:self._pos - 1]))
                    builder.append(''.join(buffer[start:self._pos - 1]))
                    return compose(''.join(builder))
                if character == '\\':
                    if builder is None:
                        builder = []
                    builder.append(''.join(buffer[start:self._pos - 1]))
                    builder.append(self._read_escape_character())
                    start = self._pos
            if builder is None:
                builder = []
            builder.append(''.join(buffer[start:self._pos]))
            if not self._fill_buffer(1):
                break
        raise self._syntax_error('Unterminated string')

    def _next_literal(self, assign_offsets_only):
        builder = None
        buffer = self._buffer
        self._value_pos = -1
        self._value_length = 0
        index = 0
        while True:
            stopped = False
            while self._pos + index < self._limit:
                character = buffer[self._pos + index]
                if character in _LITERAL_LENIENT:
                    self._check_lenient()
                    stopped = True
                    break
                if character in _LITERAL_END:
                    stopped = True
                    break
                index += 1
            if stopped:
                break
            if index < len(buffer):
                if self._fill_buffer(index + 1):
                    continue
                buffer[self._limit] = '\x00'
                break
            if builder is None:
                builder = []
            builder.append(''.join(buffer[self._pos:self._pos + index]))
            self._value_length += index
            self._pos += index
            index = 0
            if not self._fill_buffer(1):
                break
        if assign_offsets_only and builder is None:
            self._value_pos = self._pos
            result = None
        elif self._skipping:
            result = 'skipped!'
        elif builder is None:
            result = compose(''.join(buffer[self._pos:self._pos + index]))
        else:
            builder.append(''.join(buffer[self._pos:self._pos + index]))
            result = compose(''.join(builder))
        self._value_length += index
        self._pos += index
        return result

    def toString(self):
        return 'JsonReader near ' + self._snippet()

    def _read_escape_character(self):
        if self._pos == self._limit and not self._fill_buffer(1):
            raise self._syntax_error('Unterminated escape sequence')
        escaped = self._buffer[self._pos]
        self._pos += 1
        if escaped == 'u':
            if self._pos + 4 > self._limit and not self._fill_buffer(4):
                raise self._syntax_error('Unterminated escape sequence')
            digits = ''.join(self._buffer[self._pos:self._pos + 4])
            self._pos += 4
            return chr(Integer.parseInt(digits, 16) & 0xffff)
        return {'t': '\t', 'b': '\b', 'n': '\n', 'r': '\r', 'f': '\f'}.get(escaped, escaped)

    def _read_literal(self):
        self._value = self._next_literal(True)
        if self._value_length == 0:
            raise self._syntax_error('Expected literal value')
        self._token = self._decode_literal()
        if self._token is JsonToken.STRING:
            self._check_lenient()
        return self._token

    def _decode_literal(self):
        if self._value_pos == -1:
            return JsonToken.STRING
        literal = ''.join(self._buffer[self._value_pos:self._value_pos + self._value_length])
        if self._value_length == 4 and literal.lower() == 'null' and literal.isascii():
            self._value = 'null'
            return JsonToken.NULL
        if self._value_length == 4 and literal.lower() == 'true' and literal.isascii():
            self._value = _TRUE
            return JsonToken.BOOLEAN
        if self._value_length == 5 and literal.lower() == 'false' and literal.isascii():
            self._value = _FALSE
            return JsonToken.BOOLEAN
        self._value = compose(literal)
        return self._decode_number(self._value_pos, self._value_length)

    def _decode_number(self, offset, length):
        chars = self._buffer
        index = offset
        character = chars[index]
        if character == '-':
            index += 1
            character = chars[index]
        if character == '0':
            index += 1
            character = chars[index]
        elif '1' <= character <= '9':
            index += 1
            character = chars[index]
            while '0' <= character <= '9':
                index += 1
                character = chars[index]
        else:
            return JsonToken.STRING
        if character == '.':
            index += 1
            character = chars[index]
            while '0' <= character <= '9':
                index += 1
                character = chars[index]
        if character in ('e', 'E'):
            index += 1
            character = chars[index]
            if character in ('+', '-'):
                index += 1
                character = chars[index]
            if '0' <= character <= '9':
                index += 1
                character = chars[index]
                while '0' <= character <= '9':
                    index += 1
                    character = chars[index]
            else:
                return JsonToken.STRING
        return JsonToken.NUMBER if index == offset + length else JsonToken.STRING

    def _syntax_error(self, message):
        return MalformedJsonException('%s at line %d column %d' % (message, self._line_number(), self._column_number()))

    def _snippet(self):
        before = min(self._pos, 20)
        after = min(self._limit - self._pos, 20)
        return compose(''.join(self._buffer[self._pos - before:self._pos]) + ''.join(self._buffer[self._pos:self._pos + after]))


@java_class('android.util.JsonWriter')
class JsonWriter(java_io.Closeable):
    def __init__(self, out):
        if out is None:
            raise _exc('java.lang.NullPointerException', 'out == null')
        self._out = out
        self._stack = [_EMPTY_DOCUMENT]
        self._indent = None
        self._separator = ':'
        self._lenient = False

    def setIndent(self, indent):
        if not indent:
            self._indent = None
            self._separator = ':'
        else:
            self._indent = indent
            self._separator = ': '

    def setLenient(self, lenient):
        self._lenient = bool(lenient)

    def isLenient(self):
        return self._lenient

    def beginArray(self):
        return self._open(_EMPTY_ARRAY, '[')

    def endArray(self):
        return self._close(_EMPTY_ARRAY, _NONEMPTY_ARRAY, ']')

    def beginObject(self):
        return self._open(_EMPTY_OBJECT, '{')

    def endObject(self):
        return self._close(_EMPTY_OBJECT, _NONEMPTY_OBJECT, '}')

    def _open(self, empty, bracket):
        self._before_value(True)
        self._stack.append(empty)
        self._out.write(bracket)
        return self

    def _nesting_problem(self):
        return _exc('java.lang.IllegalStateException', 'Nesting problem: [' + ', '.join(self._stack) + ']')

    def _close(self, empty, nonempty, bracket):
        context = self._stack[-1]
        if context != nonempty and context != empty:
            raise self._nesting_problem()
        self._stack.pop()
        if context == nonempty:
            self._newline()
        self._out.write(bracket)
        return self

    def name(self, name):
        if name is None:
            raise _exc('java.lang.NullPointerException', 'name == null')
        self._before_name()
        self._string(name)
        return self

    def value(self, value):
        if value is None:
            return self.nullValue()
        if isinstance(value, str):
            self._before_value(False)
            self._string(value)
            return self
        if isinstance(value, bool):
            self._before_value(False)
            self._out.write('true' if value else 'false')
            return self
        if isinstance(value, float) and not isinstance(value, _FloatBox):
            value = float(value)
            if not self._lenient and (value != value or value in (float('inf'), float('-inf'))):
                raise _exc('java.lang.IllegalArgumentException', 'Numeric values must be finite, but was ' + double_string(value))
            self._before_value(False)
            self._out.append(double_string(value))
            return self
        if type(value) is int:
            self._before_value(False)
            self._out.write(str(value))
            return self
        text = value.toString()
        if not self._lenient and text in ('-Infinity', 'Infinity', 'NaN'):
            raise _exc('java.lang.IllegalArgumentException', 'Numeric values must be finite, but was ' + text)
        self._before_value(False)
        self._out.append(text)
        return self

    def nullValue(self):
        self._before_value(False)
        self._out.write('null')
        return self

    def flush(self):
        self._out.flush()

    def close(self):
        self._out.close()
        if self._stack[-1] != _NONEMPTY_DOCUMENT:
            raise java_io.IOException('Incomplete document')

    def _string(self, value):
        out = self._out
        out.write('"')
        pending = []
        for character in utf16(value):
            if character in '"\\':
                escaped = '\\' + character
            elif character == '\t':
                escaped = '\\t'
            elif character == '\b':
                escaped = '\\b'
            elif character == '\n':
                escaped = '\\n'
            elif character == '\r':
                escaped = '\\r'
            elif character == '\f':
                escaped = '\\f'
            elif character in '\u2028\u2029' or character <= '\x1f':
                escaped = '\\u%04x' % ord(character)
            else:
                pending.append(character)
                continue
            if pending:
                out.write(compose(''.join(pending)))
                pending = []
            out.write(escaped)
        if pending:
            out.write(compose(''.join(pending)))
        out.write('"')

    def _newline(self):
        if self._indent is None:
            return
        self._out.write('\n')
        for _index in range(1, len(self._stack)):
            self._out.write(self._indent)

    def _before_name(self):
        context = self._stack[-1]
        if context == _NONEMPTY_OBJECT:
            self._out.write(',')
        elif context != _EMPTY_OBJECT:
            raise self._nesting_problem()
        self._newline()
        self._stack[-1] = _DANGLING_NAME

    def _before_value(self, root):
        context = self._stack[-1]
        if context == _EMPTY_DOCUMENT:
            if not self._lenient and not root:
                raise _exc('java.lang.IllegalStateException', 'JSON must start with an array or an object.')
            self._stack[-1] = _NONEMPTY_DOCUMENT
        elif context == _EMPTY_ARRAY:
            self._stack[-1] = _NONEMPTY_ARRAY
            self._newline()
        elif context == _NONEMPTY_ARRAY:
            self._out.append(',')
            self._newline()
        elif context == _DANGLING_NAME:
            self._out.append(self._separator)
            self._stack[-1] = _NONEMPTY_OBJECT
        elif context == _NONEMPTY_DOCUMENT:
            raise _exc('java.lang.IllegalStateException', 'JSON must have only one top-level value.')
        else:
            raise self._nesting_problem()

