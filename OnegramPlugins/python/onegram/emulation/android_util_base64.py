from onegram import jvm
from onegram.emulation import java_io
from onegram.jcollections import _exc
from onegram.jvm import JavaObject, java_class

DEFAULT = 0
NO_PADDING = 1
NO_WRAP = 2
CRLF = 4
URL_SAFE = 8
NO_CLOSE = 16

_SKIP = -1
_EQUALS = -2
_LINE_GROUPS = 19
_ENCODE = b'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
_ENCODE_WEBSAFE = b'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'


def _decode_table(alphabet):
    table = [_SKIP] * 256
    for index, code in enumerate(alphabet):
        table[code] = index
    table[ord('=')] = _EQUALS
    return tuple(table)


_DECODE = _decode_table(_ENCODE)
_DECODE_WEBSAFE = _decode_table(_ENCODE_WEBSAFE)


def _java_bytes(data):
    return jvm.array_type('byte')([value - 256 if value > 127 else value for value in data])


def _input_bytes(data, offset, length):
    if data is None:
        raise _exc('java.lang.NullPointerException')
    size = len(data)
    if length > 0 and (offset < 0 or offset + length > size):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; index=%d' % (size, offset if offset < 0 or offset >= size else size))
    if length <= 0:
        return b''
    return java_io.read_bytes(data, offset, length)


class _Decoder(object):
    def __init__(self, flags, output):
        self.output = output
        self.op = 0
        self._alphabet = _DECODE if (flags & URL_SAFE) == 0 else _DECODE_WEBSAFE
        self._state = 0
        self._value = 0

    @staticmethod
    def maxOutputSize(length):
        return length * 3 // 4 + 10

    def process(self, data, finish):
        if self._state == 6:
            return False
        alphabet = self._alphabet
        output = self.output
        state = self._state
        value = self._value
        position = 0
        limit = len(data)
        op = 0
        while position < limit:
            if state == 0:
                while position + 4 <= limit:
                    value = ((alphabet[data[position]] << 18) | (alphabet[data[position + 1]] << 12)
                             | (alphabet[data[position + 2]] << 6) | alphabet[data[position + 3]])
                    if value < 0:
                        break
                    output[op + 2] = value & 0xff
                    output[op + 1] = (value >> 8) & 0xff
                    output[op] = (value >> 16) & 0xff
                    op += 3
                    position += 4
                if position >= limit:
                    break
            digit = alphabet[data[position]]
            position += 1
            if state == 0:
                if digit >= 0:
                    value = digit
                    state += 1
                elif digit != _SKIP:
                    self._state = 6
                    return False
            elif state == 1:
                if digit >= 0:
                    value = (value << 6) | digit
                    state += 1
                elif digit != _SKIP:
                    self._state = 6
                    return False
            elif state == 2:
                if digit >= 0:
                    value = (value << 6) | digit
                    state += 1
                elif digit == _EQUALS:
                    output[op] = (value >> 4) & 0xff
                    op += 1
                    state = 4
                elif digit != _SKIP:
                    self._state = 6
                    return False
            elif state == 3:
                if digit >= 0:
                    value = (value << 6) | digit
                    output[op + 2] = value & 0xff
                    output[op + 1] = (value >> 8) & 0xff
                    output[op] = (value >> 16) & 0xff
                    op += 3
                    state = 0
                elif digit == _EQUALS:
                    output[op + 1] = (value >> 2) & 0xff
                    output[op] = (value >> 10) & 0xff
                    op += 2
                    state = 5
                elif digit != _SKIP:
                    self._state = 6
                    return False
            elif state == 4:
                if digit == _EQUALS:
                    state += 1
                elif digit != _SKIP:
                    self._state = 6
                    return False
            elif state == 5:
                if digit != _SKIP:
                    self._state = 6
                    return False
        if not finish:
            self._state = state
            self._value = value
            self.op = op
            return True
        if state == 1 or state == 4:
            self._state = 6
            return False
        if state == 2:
            output[op] = (value >> 4) & 0xff
            op += 1
        elif state == 3:
            output[op] = (value >> 10) & 0xff
            output[op + 1] = (value >> 2) & 0xff
            op += 2
        self._state = state
        self.op = op
        return True


class _Encoder(object):
    def __init__(self, flags, output):
        self.output = output
        self.op = 0
        self.do_padding = (flags & NO_PADDING) == 0
        self.do_newline = (flags & NO_WRAP) == 0
        self.do_cr = (flags & CRLF) != 0
        self._alphabet = _ENCODE if (flags & URL_SAFE) == 0 else _ENCODE_WEBSAFE
        self._tail = bytearray(2)
        self._tail_length = 0
        self._count = _LINE_GROUPS if self.do_newline else -1

    @staticmethod
    def maxOutputSize(length):
        return length * 8 // 5 + 10

    def _newline(self, output, op):
        if self.do_cr:
            output[op] = 0x0d
            op += 1
        output[op] = 0x0a
        return op + 1

    def process(self, data, finish):
        alphabet = self._alphabet
        output = self.output
        op = 0
        count = self._count
        position = 0
        limit = len(data)
        value = -1
        if self._tail_length == 1:
            if position + 2 <= limit:
                value = (self._tail[0] << 16) | (data[position] << 8) | data[position + 1]
                position += 2
                self._tail_length = 0
        elif self._tail_length == 2:
            if position + 1 <= limit:
                value = (self._tail[0] << 16) | (self._tail[1] << 8) | data[position]
                position += 1
                self._tail_length = 0
        if value != -1:
            output[op:op + 4] = bytes((alphabet[(value >> 18) & 0x3f], alphabet[(value >> 12) & 0x3f], alphabet[(value >> 6) & 0x3f], alphabet[value & 0x3f]))
            op += 4
            count -= 1
            if count == 0:
                op = self._newline(output, op)
                count = _LINE_GROUPS
        while position + 3 <= limit:
            value = (data[position] << 16) | (data[position + 1] << 8) | data[position + 2]
            output[op:op + 4] = bytes((alphabet[(value >> 18) & 0x3f], alphabet[(value >> 12) & 0x3f], alphabet[(value >> 6) & 0x3f], alphabet[value & 0x3f]))
            position += 3
            op += 4
            count -= 1
            if count == 0:
                op = self._newline(output, op)
                count = _LINE_GROUPS
        if finish:
            if position - self._tail_length == limit - 1:
                taken = 0
                if self._tail_length > 0:
                    source = self._tail[taken]
                    taken += 1
                else:
                    source = data[position]
                    position += 1
                value = source << 4
                self._tail_length -= taken
                output[op] = alphabet[(value >> 6) & 0x3f]
                output[op + 1] = alphabet[value & 0x3f]
                op += 2
                if self.do_padding:
                    output[op:op + 2] = b'=='
                    op += 2
                if self.do_newline:
                    op = self._newline(output, op)
            elif position - self._tail_length == limit - 2:
                taken = 0
                if self._tail_length > 1:
                    first = self._tail[taken]
                    taken += 1
                else:
                    first = data[position]
                    position += 1
                if self._tail_length > 0:
                    second = self._tail[taken]
                    taken += 1
                else:
                    second = data[position]
                    position += 1
                value = (first << 10) | (second << 2)
                self._tail_length -= taken
                output[op] = alphabet[(value >> 12) & 0x3f]
                output[op + 1] = alphabet[(value >> 6) & 0x3f]
                output[op + 2] = alphabet[value & 0x3f]
                op += 3
                if self.do_padding:
                    output[op] = 0x3d
                    op += 1
                if self.do_newline:
                    op = self._newline(output, op)
            elif self.do_newline and op > 0 and count != _LINE_GROUPS:
                op = self._newline(output, op)
        elif position == limit - 1:
            self._tail[self._tail_length] = data[position]
            self._tail_length += 1
        elif position == limit - 2:
            self._tail[self._tail_length] = data[position]
            self._tail[self._tail_length + 1] = data[position + 1]
            self._tail_length += 2
        self.op = op
        self._count = count
        return True


def _decode(data, flags):
    decoder = _Decoder(flags, bytearray(len(data) * 3 // 4))
    if not decoder.process(data, True):
        raise _exc('java.lang.IllegalArgumentException', 'bad base-64')
    return bytes(decoder.output[:decoder.op])


def _encode(data, flags):
    encoder = _Encoder(flags, None)
    length = len(data)
    output_length = length // 3 * 4
    if encoder.do_padding:
        if length % 3 > 0:
            output_length += 4
    elif length % 3 == 1:
        output_length += 2
    elif length % 3 == 2:
        output_length += 3
    if encoder.do_newline and length > 0:
        output_length += ((length - 1) // (3 * _LINE_GROUPS) + 1) * (2 if encoder.do_cr else 1)
    encoder.output = bytearray(output_length)
    encoder.process(data, True)
    return bytes(encoder.output)


def _arguments(arguments):
    if len(arguments) == 2:
        data = arguments[0]
        if isinstance(data, str):
            return data.encode('utf-8', 'replace'), int(arguments[1])
        if data is None:
            raise _exc('java.lang.NullPointerException')
        return java_io.read_bytes(data, 0, len(data)), int(arguments[1])
    data, offset, length, flags = arguments
    return _input_bytes(data, int(offset), int(length)), int(flags)


@java_class('android.util.Base64')
class Base64(JavaObject):
    DEFAULT = DEFAULT
    NO_PADDING = NO_PADDING
    NO_WRAP = NO_WRAP
    CRLF = CRLF
    URL_SAFE = URL_SAFE
    NO_CLOSE = NO_CLOSE

    @staticmethod
    def decode(*arguments):
        data, flags = _arguments(arguments)
        return _java_bytes(_decode(data, flags))

    @staticmethod
    def encode(*arguments):
        data, flags = _arguments(arguments)
        return _java_bytes(_encode(data, flags))

    @staticmethod
    def encodeToString(*arguments):
        data, flags = _arguments(arguments)
        return _encode(data, flags).decode('ascii')


@java_class('android.util.Base64DataException')
class Base64DataException(java_io.IOException):
    java_name = 'android.util.Base64DataException'


_BUFFER_SIZE = 2048


@java_class('android.util.Base64InputStream')
class Base64InputStream(java_io.FilterInputStream):
    def __init__(self, stream, flags, encode=False):
        java_io.FilterInputStream.__init__(self, stream)
        self._eof = False
        self._input = jvm.array_type('byte')(_BUFFER_SIZE)
        self._coder = _Encoder(int(flags), None) if encode else _Decoder(int(flags), None)
        self._coder.output = bytearray(self._coder.maxOutputSize(_BUFFER_SIZE))
        self._output_start = 0
        self._output_end = 0

    def markSupported(self):
        return False

    def mark(self, limit):
        raise _exc('java.lang.UnsupportedOperationException')

    def reset(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def close(self):
        self._source().close()
        self._input = None

    def available(self):
        return self._output_end - self._output_start

    def skip(self, count):
        if self._output_start >= self._output_end:
            self._refill()
        if self._output_start >= self._output_end:
            return 0
        skipped = min(int(count), self._output_end - self._output_start)
        self._output_start += skipped
        return skipped

    def read(self, *arguments):
        if self._output_start >= self._output_end:
            self._refill()
        if self._output_start >= self._output_end:
            return -1
        if not arguments:
            value = self._coder.output[self._output_start]
            self._output_start += 1
            return value
        buffer = arguments[0]
        offset, length = (int(arguments[1]), int(arguments[2])) if len(arguments) == 3 else (0, len(buffer))
        count = min(length, self._output_end - self._output_start)
        if offset < 0 or count < 0 or offset + count > len(buffer):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'src.length=%d srcPos=%d dst.length=%d dstPos=%d length=%d' % (
                len(self._coder.output), self._output_start, len(buffer), offset, count))
        java_io.store_bytes(buffer, offset, bytes(self._coder.output[self._output_start:self._output_start + count]))
        self._output_start += count
        return count

    def _refill(self):
        if self._eof:
            return
        count = self._source().read(self._input)
        if count == -1:
            self._eof = True
            success = self._coder.process(b'', True)
        else:
            success = self._coder.process(java_io.read_bytes(self._input, 0, count), False)
        if not success:
            raise Base64DataException('bad base-64')
        self._output_end = self._coder.op
        self._output_start = 0


@java_class('android.util.Base64OutputStream')
class Base64OutputStream(java_io.FilterOutputStream):
    def __init__(self, stream, flags, encode=True):
        java_io.FilterOutputStream.__init__(self, stream)
        self._flags = int(flags)
        self._coder = _Encoder(self._flags, None) if encode else _Decoder(self._flags, None)
        self._buffer = None
        self._position = 0

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            if self._buffer is None:
                self._buffer = bytearray(1024)
            if self._position >= len(self._buffer):
                self._internal_write(bytes(self._buffer[:self._position]), False)
                self._position = 0
            self._buffer[self._position] = arguments[0] & 0xff
            self._position += 1
            return
        buffer = arguments[0]
        offset, length = (int(arguments[1]), int(arguments[2])) if len(arguments) == 3 else (0, len(buffer))
        if length <= 0:
            return
        self._flush_buffer()
        self._internal_write(_input_bytes(buffer, offset, length), False)

    def _flush_buffer(self):
        if self._position > 0:
            self._internal_write(bytes(self._buffer[:self._position]), False)
            self._position = 0

    def close(self):
        thrown = None
        try:
            self._flush_buffer()
            self._internal_write(b'', True)
        except java_io.IOException as error:
            thrown = error
        try:
            if (self._flags & NO_CLOSE) == 0:
                self.out.close()
            else:
                self.out.flush()
        except java_io.IOException as error:
            if thrown is None:
                thrown = error
            else:
                thrown.addSuppressed(error)
        if thrown is not None:
            raise thrown

    def _internal_write(self, data, finish):
        needed = self._coder.maxOutputSize(len(data))
        if self._coder.output is None or len(self._coder.output) < needed:
            self._coder.output = bytearray(needed)
        if not self._coder.process(data, finish):
            raise Base64DataException('bad base-64')
        self.out.write(_java_bytes(self._coder.output[:self._coder.op]), 0, self._coder.op)
