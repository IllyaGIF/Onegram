import base64
import hashlib
import select
import threading
import time
import zlib

from onegram import jcollections, jvm
from onegram.emulation import java_io, java_net, java_net_url, javax_net_ssl, okhttp_url
from onegram.emulation.java_io import IOException
from onegram.emulation.java_net import InetAddress, InetSocketAddress, Proxy, ProtocolException, Socket
from onegram.emulation.java_net_url import HttpURLConnection, URLStreamHandler, http_date
from onegram.emulation.javax_net_ssl import HttpsURLConnection, SSLPeerUnverifiedException
from onegram.jvm import java_class

MAX_FOLLOW_UPS = 20
SELECTED_PROTOCOL = 'X-Android-Selected-Protocol'
RESPONSE_SOURCE = 'X-Android-Response-Source'
SENT_MILLIS = 'X-Android-Sent-Millis'
RECEIVED_MILLIS = 'X-Android-Received-Millis'
METHODS = ('OPTIONS', 'GET', 'HEAD', 'POST', 'PUT', 'DELETE', 'TRACE', 'PATCH')
_PROTOCOLS = ('http/1.0', 'http/1.1', 'spdy/3.1', 'h2')
_SEGMENT = 8192
_KEEP_ALIVE_SECONDS = 300
_MAX_IDLE = 5
_DISCARD_SECONDS = 0.1
_MAX_HEADER_LINE = 16 * 1024
_MAX_HEADER_BYTES = 64 * 1024
_MAX_HEADER_FIELDS = 128
_MAX_INTERIM_RESPONSES = 8
_HEADER_DEADLINE_SECONDS = 15.0


def _exc(name, message=None):
    return jcollections._exc(name, message)


def requires_request_body(method):
    return method in ('POST', 'PUT', 'PATCH', 'PROPPATCH', 'REPORT')


def permits_request_body(method):
    return requires_request_body(method) or method in ('OPTIONS', 'DELETE', 'PROPFIND', 'MKCOL', 'LOCK')


def redirects_to_get(method):
    return method != 'PROPFIND'


def _check_header(name, value):
    if name is None:
        raise _exc('java.lang.IllegalArgumentException', 'name == null')
    if not name:
        raise _exc('java.lang.IllegalArgumentException', 'name is empty')
    for index, character in enumerate(name):
        if character <= '\x1f' or character >= '\x7f':
            raise _exc('java.lang.IllegalArgumentException', 'Unexpected char %#04x at %d in header name: %s' % (ord(character), index, name))
    if value is None:
        raise _exc('java.lang.IllegalArgumentException', 'value == null')
    for index, character in enumerate(value):
        if (character <= '\x1f' and character != '\t') or character >= '\x7f':
            raise _exc('java.lang.IllegalArgumentException', 'Unexpected char %#04x at %d in header value: %s' % (ord(character), index, value))


class Headers(object):
    def __init__(self, pairs=None):
        self.pairs = list(pairs or [])

    def copy(self):
        return Headers(self.pairs)

    def get(self, name):
        if name is None:
            return None
        lowered = name.lower()
        for key, value in reversed(self.pairs):
            if key.lower() == lowered:
                return value
        return None

    def values(self, name):
        lowered = name.lower()
        return [value for key, value in self.pairs if key.lower() == lowered]

    def add(self, name, value):
        _check_header(name, value)
        self.pairs.append((name, value.strip()))

    def add_lenient_line(self, line):
        index = line.find(':', 1)
        if index != -1:
            self.pairs.append((line[:index], line[index + 1:].strip()))
        elif line.startswith(':'):
            self.pairs.append(('', line[1:].strip()))
        else:
            self.pairs.append(('', line.strip()))

    def set(self, name, value):
        _check_header(name, value)
        self.remove_all(name)
        self.pairs.append((name, value.strip()))

    def remove_all(self, name):
        lowered = name.lower()
        self.pairs = [(key, value) for key, value in self.pairs if key.lower() != lowered]

    def name(self, index):
        return self.pairs[index][0] if 0 <= index < len(self.pairs) else None

    def value(self, index):
        return self.pairs[index][1] if 0 <= index < len(self.pairs) else None

    def multimap(self, null_value=None):
        from onegram.emulation.java_util_collections import _Comparator
        result = jcollections.TreeMap(_Comparator(_field_name_compare))
        for key, value in self.pairs:
            existing = result.get(key)
            values = jcollections.ArrayList(jcollections._source_items(existing)) if existing is not None else jcollections.ArrayList()
            values.add(value)
            result.put(key, jcollections.UnmodifiableList(values))
        if null_value is not None:
            result.put(None, jcollections.UnmodifiableList(jcollections.ArrayList([null_value])))
        return jcollections.UnmodifiableMap(result)

    def encode(self, request_line):
        lines = [request_line]
        lines.extend('%s: %s' % (key, value) for key, value in self.pairs)
        return ('\r\n'.join(lines) + '\r\n\r\n').encode('utf-8')


def _field_name_compare(left, right):
    if left is right:
        return 0
    if left is None:
        return -1
    if right is None:
        return 1
    from onegram.emulation.java_lang_core import String
    return String.compareToIgnoreCase(left, right)


def _status_line(line):
    if line.startswith('HTTP/1.'):
        if len(line) < 9 or line[8] != ' ':
            raise ProtocolException('Unexpected status line: ' + line)
        minor = ord(line[7]) - 48
        start = 9
        if minor == 0:
            protocol = 'http/1.0'
        elif minor == 1:
            protocol = 'http/1.1'
        else:
            raise ProtocolException('Unexpected status line: ' + line)
    elif line.startswith('ICY '):
        protocol = 'http/1.0'
        start = 4
    else:
        raise ProtocolException('Unexpected status line: ' + line)
    if len(line) < start + 3:
        raise ProtocolException('Unexpected status line: ' + line)
    digits = line[start:start + 3]
    if not digits.isdigit() or not digits.isascii():
        raise ProtocolException('Unexpected status line: ' + line)
    code = int(digits)
    message = ''
    if len(line) > start + 3:
        if line[start + 3] != ' ':
            raise ProtocolException('Unexpected status line: ' + line)
        message = line[start + 4:]
    return protocol, code, message


def status_text(protocol, code, message):
    return '%s %d%s' % ('HTTP/1.0' if protocol == 'http/1.0' else 'HTTP/1.1', code, (' ' + message) if message is not None else '')


class Route(object):
    def __init__(self, url, proxy, address, ssl_factory, verifier):
        self.url = url
        self.proxy = proxy
        self.address = address
        self.ssl_factory = ssl_factory
        self.verifier = verifier

    def key(self):
        proxy = self.proxy
        proxy_key = 'DIRECT' if proxy.type() is Proxy.Type.DIRECT else (proxy.type().name(), proxy.address().getHostString(), proxy.address().getPort())
        return (self.url.scheme, self.url.host, self.url.port, proxy_key, id(self.ssl_factory) if self.url.is_https() else None,
                id(self.verifier) if self.url.is_https() else None)


class Connection(object):
    def __init__(self, socket_object, route, protocol='http/1.1', handshake=None):
        self.socket = socket_object
        self.route = route
        self.protocol = protocol
        self.handshake = handshake
        self.buffer = bytearray()
        self.input = socket_object.getInputStream()
        self.output = socket_object.getOutputStream()
        self.idle_since = time.monotonic()
        self.reusable = True
        self.reused = False
        self.closed = False

    def fill(self, size=_SEGMENT):
        chunk = java_io._chunk(self.input, size)
        while chunk is None:
            chunk = java_io._chunk(self.input, size)
        if chunk:
            self.buffer += chunk
        return len(chunk)

    def read_line(self, deadline=None):
        while True:
            if deadline is not None:
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    raise java_net.SocketTimeoutException('HTTP response headers timed out')
            index = self.buffer.find(b'\n')
            if index != -1:
                if index > _MAX_HEADER_LINE:
                    raise ProtocolException('HTTP header line exceeds the size limit')
                line = bytes(self.buffer[:index])
                del self.buffer[:index + 1]
                if line.endswith(b'\r'):
                    line = line[:-1]
                return line.decode('utf-8', 'replace')
            if len(self.buffer) > _MAX_HEADER_LINE:
                raise ProtocolException('HTTP header line exceeds the size limit')
            if deadline is not None:
                self.set_timeout(max(1, int(remaining * 1000)))
            if not self.fill():
                raise java_io.EOFException('\\n not found: size=%d content=%s…' % (len(self.buffer), bytes(self.buffer[:32]).hex()))

    def read(self, size):
        if not self.buffer:
            if not self.fill(max(size, _SEGMENT) if size < _SEGMENT else size):
                return b''
        data = bytes(self.buffer[:size])
        del self.buffer[:size]
        return data

    def write(self, data):
        if data:
            self.output.write(java_io._byte_array(data), 0, len(data))

    def flush(self):
        self.output.flush()

    def set_timeout(self, milliseconds):
        self.socket.setSoTimeout(milliseconds)

    def healthy(self):
        if self.closed or self.socket.isClosed() or not self.reusable:
            return False
        if self.buffer:
            return False
        raw = getattr(self.socket, '_raw', self.socket)
        native = getattr(raw, '_sock', None)
        if native is None:
            return True
        try:
            readable, _, _ = select.select([native], [], [], 0)
        except (OSError, ValueError):
            return False
        return not readable

    def close(self):
        if self.closed:
            return
        self.closed = True
        try:
            self.socket.close()
        except IOException:
            pass


class ConnectionPool(object):
    def __init__(self):
        self._lock = threading.Lock()
        self._idle = {}

    def take(self, key):
        with self._lock:
            entries = self._idle.get(key)
            while entries:
                connection = entries.pop()
                if time.monotonic() - connection.idle_since > _KEEP_ALIVE_SECONDS:
                    connection.close()
                    continue
                if connection.healthy():
                    connection.reused = True
                    return connection
                connection.close()
        return None

    def put(self, connection):
        if not connection.reusable or connection.closed:
            connection.close()
            return
        connection.idle_since = time.monotonic()
        evicted = []
        with self._lock:
            entries = self._idle.setdefault(connection.route.key(), [])
            entries.append(connection)
            total = sum(len(values) for values in self._idle.values())
            while total > _MAX_IDLE:
                oldest_key = min(self._idle, key=lambda key: self._idle[key][0].idle_since if self._idle[key] else float('inf'))
                if not self._idle[oldest_key]:
                    del self._idle[oldest_key]
                    continue
                evicted.append(self._idle[oldest_key].pop(0))
                total -= 1
            for key in [key for key, values in self._idle.items() if not values]:
                del self._idle[key]
        for connection in evicted:
            connection.close()

    def evict_all(self):
        with self._lock:
            connections = [connection for values in self._idle.values() for connection in values]
            self._idle.clear()
        for connection in connections:
            connection.close()


POOL = ConnectionPool()


class _Exchange(object):
    def __init__(self, connection, owner):
        self.connection = connection
        self.owner = owner
        self.released = False
        self.head_sent = False
        self.response_received = False
        self.lock = threading.Lock()

    def finish(self, reusable):
        with self.lock:
            if self.released:
                return
            self.released = True
        connection = self.connection
        if reusable and connection.reusable and not connection.closed:
            POOL.put(connection)
        else:
            connection.close()


class _BodyStream(java_io.InputStream):
    def __init__(self, exchange):
        self._exchange = exchange
        self._closed = False
        self._done = False

    def _pull(self, size):
        raise NotImplementedError

    def _end(self, reusable):
        self._done = True
        self._exchange.finish(reusable)

    def _read_chunk(self, size):
        if self._closed:
            raise IOException('closed')
        if self._done:
            return b''
        try:
            return self._pull(max(1, int(size)))
        except IOException:
            self._end(False)
            raise

    def read(self, *arguments):
        if not arguments:
            data = self._read_chunk(1)
            return data[0] if data else -1
        buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
        if offset < 0 or length < 0 or offset + length > len(buffer):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; regionStart=%d; regionLength=%d' % (len(buffer), offset, length))
        if length == 0:
            return 0
        data = self._read_chunk(length)
        if not data:
            return -1
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def available(self):
        if self._closed:
            raise IOException('closed')
        return 0 if self._done else min(len(self._exchange.connection.buffer), self._remaining_hint())

    def _remaining_hint(self):
        return 0x7fffffff

    def close(self):
        if self._closed:
            return
        self._closed = True
        if self._done:
            return
        self._discard()

    def _discard(self):
        connection = self._exchange.connection
        deadline = time.monotonic() + _DISCARD_SECONDS
        previous = connection.socket.getSoTimeout()
        try:
            connection.set_timeout(max(1, int(_DISCARD_SECONDS * 1000)))
            while not self._done and time.monotonic() < deadline:
                if not self._pull(_SEGMENT):
                    break
        except IOException:
            pass
        finally:
            try:
                connection.set_timeout(previous)
            except IOException:
                pass
        if not self._done:
            self._end(False)


class FixedLengthBody(_BodyStream):
    def __init__(self, exchange, length):
        _BodyStream.__init__(self, exchange)
        self._remaining = length
        if length == 0:
            self._end(True)

    def _remaining_hint(self):
        return self._remaining

    def _pull(self, size):
        if self._remaining == 0:
            self._end(True)
            return b''
        data = self._exchange.connection.read(min(size, self._remaining))
        if not data:
            self._end(False)
            raise ProtocolException('unexpected end of stream')
        self._remaining -= len(data)
        if self._remaining == 0:
            self._end(True)
        return data


class ChunkedBody(_BodyStream):
    def __init__(self, exchange, engine):
        _BodyStream.__init__(self, exchange)
        self._remaining = -1
        self._engine = engine

    def _read_size(self):
        connection = self._exchange.connection
        if self._remaining != -1:
            connection.read_line()
        line = connection.read_line()
        digits = 0
        while digits < len(line) and line[digits] in '0123456789abcdefABCDEF':
            digits += 1
        if digits == 0:
            raise ProtocolException('Expected leading [0-9a-fA-F] character but was %#x' % (ord(line[0]) if line else 0))
        if digits > 16:
            raise ProtocolException('HTTP chunk size exceeds the limit')
        size = int(line[:digits], 16)
        if size > 0x7fffffffffffffff:
            raise ProtocolException('HTTP chunk size exceeds the limit')
        extensions = line[digits:].strip()
        if size < 0 or (extensions and not extensions.startswith(';')):
            raise ProtocolException('expected chunk size and optional extensions but was "%d%s"' % (size, extensions))
        self._remaining = size
        if size == 0:
            trailers = Headers()
            count = 0
            total = 0
            while True:
                header = connection.read_line()
                total += len(header) + 2
                if total > _MAX_HEADER_BYTES:
                    raise ProtocolException('HTTP trailers exceed the size limit')
                if not header:
                    break
                count += 1
                if count > _MAX_HEADER_FIELDS:
                    raise ProtocolException('HTTP trailers exceed the field limit')
                trailers.add_lenient_line(header)
            self._engine._receive_headers(trailers)
            self._end(True)

    def _pull(self, size):
        if self._remaining == 0 or self._remaining == -1:
            self._read_size()
            if self._done:
                return b''
        data = self._exchange.connection.read(min(size, self._remaining))
        if not data:
            self._end(False)
            raise ProtocolException('unexpected end of stream')
        self._remaining -= len(data)
        return data


class UnknownLengthBody(_BodyStream):
    def _pull(self, size):
        data = self._exchange.connection.read(size)
        if not data:
            self._end(False)
        return data


class GzipBody(java_io.InputStream):
    def __init__(self, source):
        self._source = source
        self._decoder = zlib.decompressobj(16 + zlib.MAX_WBITS)
        self._pending = b''
        self._compressed = b''
        self._finished = False
        self._closed = False

    def _read_chunk(self, size):
        if self._closed:
            raise IOException('closed')
        while not self._pending and not self._finished:
            if self._compressed:
                data = self._compressed
                self._compressed = b''
            else:
                data = self._source._read_chunk(_SEGMENT)
            if not data:
                tail = self._decoder.flush()
                if not self._decoder.eof:
                    raise java_io.EOFException()
                self._pending += tail
                self._finished = True
                break
            try:
                self._pending += self._decoder.decompress(data, _SEGMENT)
                self._compressed = self._decoder.unconsumed_tail
            except zlib.error as error:
                raise IOException(str(error))
            if self._decoder.eof:
                self._finished = True
                self._source.close()
        data = self._pending[:size]
        self._pending = self._pending[size:]
        return data

    def read(self, *arguments):
        if not arguments:
            data = self._read_chunk(1)
            return data[0] if data else -1
        buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
        if offset < 0 or length < 0 or offset + length > len(buffer):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; regionStart=%d; regionLength=%d' % (len(buffer), offset, length))
        if length == 0:
            return 0
        data = self._read_chunk(length)
        if not data:
            return -1
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def available(self):
        return len(self._pending)

    def close(self):
        if not self._closed:
            self._closed = True
            self._source.close()


class CacheTee(java_io.InputStream):
    def __init__(self, source, request):
        self._source = source
        self._request = request
        self._body = request.getBody()
        self._failed = False

    def _read_chunk(self, size):
        try:
            data = self._source._read_chunk(size)
        except IOException:
            self._abort()
            raise
        if self._body is not None and not self._failed:
            try:
                if data:
                    self._body.write(java_io._byte_array(data), 0, len(data))
                else:
                    self._body.close()
                    self._body = None
            except IOException:
                self._abort()
        return data

    def _abort(self):
        if not self._failed:
            self._failed = True
            try:
                self._request.abort()
            except IOException:
                pass

    def read(self, *arguments):
        if not arguments:
            data = self._read_chunk(1)
            return data[0] if data else -1
        buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
        if length == 0:
            return 0
        data = self._read_chunk(length)
        if not data:
            return -1
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def available(self):
        return self._source.available()

    def close(self):
        if self._body is not None:
            self._abort()
        self._source.close()


class RetryableSink(java_io.OutputStream):
    def __init__(self, limit=-1):
        self.limit = limit
        self.content = bytearray()
        self.closed = False

    def write(self, *arguments):
        if self.closed:
            raise _exc('java.lang.IllegalStateException', 'closed')
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
            data = java_io.read_bytes(buffer, offset, length)
        if self.limit != -1 and len(self.content) > self.limit - len(data):
            raise ProtocolException('exceeded content-length limit of %d bytes' % self.limit)
        self.content += data

    def write_python(self, data):
        self.write(java_io._byte_array(data), 0, len(data))

    def flush(self):
        return None

    def close(self):
        if self.closed:
            return
        self.closed = True
        if self.limit != -1 and len(self.content) < self.limit:
            raise ProtocolException('content-length promised %d bytes, but received %d' % (self.limit, len(self.content)))


class FixedLengthSink(java_io.OutputStream):
    def __init__(self, connection, length):
        self._connection = connection
        self._remaining = length
        self._buffer = bytearray()
        self.closed = False

    def write(self, *arguments):
        if self.closed:
            raise _exc('java.lang.IllegalStateException', 'closed')
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
            data = java_io.read_bytes(buffer, offset, length)
        if len(data) > self._remaining:
            raise ProtocolException('expected %d bytes but received %d' % (self._remaining, len(data)))
        self._remaining -= len(data)
        self._buffer += data
        if len(self._buffer) >= _SEGMENT:
            self._emit()

    def _emit(self):
        if self._buffer:
            self._connection.write(bytes(self._buffer))
            self._buffer.clear()

    def flush(self):
        if self.closed:
            return
        self._emit()
        self._connection.flush()

    def close(self):
        if self.closed:
            return
        self.closed = True
        self._emit()
        self._connection.flush()
        if self._remaining > 0:
            raise ProtocolException('unexpected end of stream')


class ChunkedSink(java_io.OutputStream):
    def __init__(self, connection):
        self._connection = connection
        self._buffer = bytearray()
        self.closed = False

    def write(self, *arguments):
        if self.closed:
            raise _exc('java.lang.IllegalStateException', 'closed')
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
            data = java_io.read_bytes(buffer, offset, length)
        self._buffer += data
        while len(self._buffer) >= _SEGMENT:
            self._chunk(bytes(self._buffer[:_SEGMENT]))
            del self._buffer[:_SEGMENT]

    def _chunk(self, data):
        if data:
            self._connection.write(b'%x\r\n' % len(data) + data + b'\r\n')

    def flush(self):
        if self.closed:
            return
        self._chunk(bytes(self._buffer))
        self._buffer.clear()
        self._connection.flush()

    def close(self):
        if self.closed:
            return
        self.closed = True
        self._chunk(bytes(self._buffer))
        self._buffer.clear()
        self._connection.write(b'0\r\n\r\n')
        self._connection.flush()


class Response(object):
    def __init__(self, protocol, code, message, headers, body, handshake, source, network_code=None):
        self.protocol = protocol
        self.code = code
        self.message = message
        self.headers = headers
        self.body = body
        self.handshake = handshake
        self.source = source
        self.network_code = network_code

    def source_header(self):
        if self.source == 'CACHE':
            return 'CACHE %d' % self.code
        if self.source == 'CONDITIONAL_CACHE':
            return 'CONDITIONAL_CACHE %d' % self.network_code
        return 'NETWORK %d' % self.code


def _challenges(headers, name):
    result = []
    for value in headers.values(name):
        position = 0
        while position < len(value):
            start = position
            position = _skip_until(value, position, ' ')
            scheme = value[start:position].strip()
            position = _skip_whitespace(value, position)
            if value[position:position + 7].lower() != 'realm="':
                break
            position += 7
            start = position
            position = _skip_until(value, position, '"')
            realm = value[start:position]
            position += 1
            position = _skip_until(value, position, ',')
            position += 1
            position = _skip_whitespace(value, position)
            result.append((scheme, realm))
    return result


def _skip_until(text, position, characters):
    while position < len(text) and text[position] not in characters:
        position += 1
    return position


def _skip_whitespace(text, position):
    while position < len(text) and text[position] in ' \t':
        position += 1
    return position


def basic_credentials(user, password):
    raw = ('%s:%s' % (user, password)).encode('latin-1', 'replace')
    return 'Basic ' + base64.b64encode(raw).decode('ascii')


def _java_url(url):
    return java_net_url.URL(str(url))


def _java_uri(url):
    from onegram.emulation.java_net_uri import URI
    return URI(str(url))


def certificate_pin(certificate):
    return 'sha1/' + base64.b64encode(hashlib.sha1(bytes(value & 0xff for value in certificate.getPublicKey().getEncoded())).digest()).decode('ascii')


def _authenticate(response_code, headers, proxy, url):
    for scheme, realm in _challenges(headers, 'Proxy-Authenticate' if response_code == 407 else 'WWW-Authenticate'):
        if scheme.lower() != 'basic':
            continue
        if response_code == 407:
            address = proxy.address()
            authentication = java_net.Authenticator.requestPasswordAuthentication(address.getHostName(), _connect_address(proxy, url), address.getPort(),
                                                                                 url.scheme, realm, scheme, _java_url(url),
                                                                                 java_net.Authenticator.RequestorType.PROXY)
        else:
            authentication = java_net.Authenticator.requestPasswordAuthentication(url.host, _connect_address(proxy, url), url.port, url.scheme, realm,
                                                                                 scheme, _java_url(url), java_net.Authenticator.RequestorType.SERVER)
        if authentication is None:
            continue
        password = ''.join(authentication.getPassword() or [])
        return ('Proxy-Authorization' if response_code == 407 else 'Authorization'), basic_credentials(authentication.getUserName(), password)
    return None


def _connect_address(proxy, url):
    if proxy is not None and proxy.type() is not Proxy.Type.DIRECT:
        return proxy.address().getAddress()
    return InetAddress.getByName(url.host)


def _user_agent():
    from onegram.emulation.java_lang_core import System
    agent = System.getProperty('http.agent')
    if agent is None:
        return 'okhttp/2.7.5'
    return ''.join(character if ' ' <= character <= '~' else '?' for character in agent)


def _recoverable(error):
    if isinstance(error, (ProtocolException, java_io.InterruptedIOException)):
        return False
    if isinstance(error, javax_net_ssl.SSLHandshakeException):
        from onegram.emulation.java_security import CertificateException
        if isinstance(error.getCause(), CertificateException):
            return False
    if isinstance(error, SSLPeerUnverifiedException):
        return False
    return isinstance(error, IOException)


class _Failure(Exception):
    def __init__(self, error, route_failure):
        Exception.__init__(self, str(error))
        self.error = error
        self.route_failure = route_failure


@java_class('com.android.okhttp.internal.huc.HttpURLConnectionImpl')
class HttpURLConnectionImpl(HttpURLConnection):
    def __init__(self, url, proxy=None):
        HttpURLConnection.__init__(self, url)
        self._request_headers = Headers()
        self._proxy = proxy
        self._route = None
        self._handshake = None
        self._failure = None
        self._response = None
        self._request = None
        self._request_body = None
        self._exchange = None
        self._follow_ups = 0
        self._transparent_gzip = False
        self._response_headers = None
        self._fixed_length = -1
        self._sent_millis = -1
        self._cache_response = None
        self._prepared = False
        self._lock = threading.RLock()

    def _ssl_socket_factory(self):
        return None

    def _hostname_verifier(self):
        return None

    def connect(self):
        with self._lock:
            self._prepare()
            while not self._execute(False):
                pass

    def disconnect(self):
        with self._lock:
            exchange = self._exchange
        if exchange is not None:
            exchange.connection.reusable = False
            exchange.finish(False)

    def _prepare(self):
        if self._failure is not None:
            raise self._failure
        if self._prepared:
            return
        self.connected = True
        try:
            if self.doOutput:
                if self.method == 'GET':
                    self.method = 'POST'
                elif not permits_request_body(self.method):
                    raise ProtocolException(self.method + ' does not support writing')
            self._request = self._build_request(self.method, self.url.toString(), self._request_headers)
        except IOException as error:
            self._failure = error
            raise
        self._prepared = True

    def _build_request(self, method, text, user_headers):
        result, url = okhttp_url.HttpUrl.parse(text)
        if result == okhttp_url.INVALID_HOST:
            raise java_net.UnknownHostException('Invalid host: ' + text)
        if result != okhttp_url.SUCCESS:
            raise java_net.MalformedURLException('Invalid URL: %s for %s' % (result, text))
        headers = user_headers.copy()
        buffered = False
        if permits_request_body(method):
            if self._fixed_length != -1:
                headers.set('Content-Length', str(self._fixed_length))
            elif self.chunkLength > 0:
                headers.set('Transfer-Encoding', 'chunked')
            else:
                buffered = True
            if headers.get('Content-Type') is None:
                headers.set('Content-Type', 'application/x-www-form-urlencoded')
        if headers.get('User-Agent') is None:
            headers.set('User-Agent', _user_agent())
        return {'method': method, 'url': url, 'headers': headers, 'buffered': buffered}

    def _network_headers(self, request):
        headers = request['headers'].copy()
        url = request['url']
        if headers.get('Host') is None:
            headers.set('Host', url.host_header())
        if headers.get('Connection') is None:
            headers.set('Connection', 'Keep-Alive')
        self._transparent_gzip = False
        if headers.get('Accept-Encoding') is None:
            self._transparent_gzip = True
            headers.set('Accept-Encoding', 'gzip')
        handler = java_net_cookie_handler()
        if handler is not None:
            cookies = handler.get(_java_uri(url), headers.multimap())
            for entry in jcollections._source_items(cookies.entrySet()):
                key = entry.getKey()
                values = list(jcollections._source_items(entry.getValue()))
                if key is not None and key.lower() in ('cookie', 'cookie2') and values:
                    headers.add(key, values[0] if len(values) == 1 else '; '.join(values))
        if headers.get('User-Agent') is None:
            headers.set('User-Agent', 'okhttp/2.7.5')
        return headers

    def _routes(self, url):
        if self._proxy is not None:
            proxies = [self._proxy]
        else:
            proxies = java_net_url.select_proxies(_java_uri(url))
        routes = []
        factory = self._ssl_socket_factory()
        verifier = self._hostname_verifier()
        for proxy in proxies:
            if proxy.type() is Proxy.Type.DIRECT:
                for address in InetAddress.getAllByName(url.host):
                    routes.append(Route(url, proxy, InetSocketAddress(address, url.port), factory, verifier))
            elif proxy.type() is Proxy.Type.SOCKS:
                routes.append(Route(url, proxy, InetSocketAddress.createUnresolved(url.host, url.port), factory, verifier))
            else:
                address = proxy.address()
                host = address.getHostString()
                for resolved in InetAddress.getAllByName(host):
                    routes.append(Route(url, proxy, InetSocketAddress(resolved, address.getPort()), factory, verifier))
        return routes

    def _open_connection(self, url):
        last = None
        routes = self._routes(url)
        if routes:
            pooled = POOL.take(routes[0].key())
            if pooled is not None:
                pooled.set_timeout(self._read_timeout)
                return pooled
        for route in routes:
            try:
                return self._connect_route(route)
            except IOException as error:
                last = error
                if not _recoverable(error):
                    raise
        if last is None:
            raise java_net.UnknownHostException(url.host)
        raise last

    def _connect_route(self, route):
        proxy = route.proxy
        if proxy.type() is Proxy.Type.SOCKS:
            raw = Socket(proxy)
        else:
            raw = javax_net_ssl.SocketFactory.getDefault().createSocket()
        raw.setSoTimeout(self._read_timeout)
        try:
            raw.connect(route.address, self._connect_timeout)
        except java_net.ConnectException:
            raw.close()
            raise java_net.ConnectException('Failed to connect to ' + route.address.toString())
        except IOException:
            raw.close()
            raise
        if not route.url.is_https():
            return Connection(raw, route)
        try:
            if proxy.type() is Proxy.Type.HTTP:
                self._tunnel(raw, route)
            factory = route.ssl_factory
            secure = factory.createSocket(raw, route.url.host, route.url.port, True)
            if hasattr(secure, 'setUseSessionTickets'):
                secure.setUseSessionTickets(True)
            if hasattr(secure, 'setHostname'):
                secure.setHostname(route.url.host)
            secure.startHandshake()
            session = secure.getSession()
            if not route.verifier.verify(route.url.host, session):
                certificate = session.getPeerCertificates()[0]
                names = javax_net_ssl.OkHostnameVerifier.allSubjectAltNames(certificate)
                raise SSLPeerUnverifiedException('Hostname %s not verified:\n    certificate: %s\n    DN: %s\n    subjectAltNames: %s' % (
                    route.url.host, certificate_pin(certificate), certificate.getSubjectDN().getName(), names.toString()))
        except BaseException:
            raw.close()
            raise
        return Connection(secure, route, handshake=session)

    def _tunnel(self, raw, route):
        url = route.url
        headers = Headers()
        headers.set('Host', url.host_header(True))
        headers.set('Proxy-Connection', 'Keep-Alive')
        agent = self._request['headers'].get('User-Agent') if self._request is not None else None
        if agent is not None:
            headers.set('User-Agent', agent)
        connection = Connection(raw, route)
        while True:
            connection.write(headers.encode('CONNECT %s HTTP/1.1' % url.host_header(True)))
            connection.flush()
            protocol, code, message, response_headers = self._read_headers(connection)
            length = _content_length(response_headers)
            remaining = 0 if length == -1 else length
            while remaining > 0:
                data = connection.read(min(remaining, _SEGMENT))
                if not data:
                    break
                remaining -= len(data)
            if code == 200:
                if connection.buffer:
                    raise IOException('TLS tunnel buffered too many bytes!')
                return
            if code == 407:
                credentials = _authenticate(code, response_headers, route.proxy, url)
                if credentials is not None:
                    headers.set(credentials[0], credentials[1])
                    continue
                raise IOException('Failed to authenticate with proxy')
            raise IOException('Unexpected response code for CONNECT: %d' % code)

    def _read_headers(self, connection):
        interim = 0
        deadline = time.monotonic() + _HEADER_DEADLINE_SECONDS
        try:
            while True:
                status_line = connection.read_line(deadline)
                protocol, code, message = _status_line(status_line)
                headers = Headers()
                size = len(status_line) + 2
                count = 0
                while True:
                    line = connection.read_line(deadline)
                    size += len(line) + 2
                    if size > _MAX_HEADER_BYTES:
                        raise ProtocolException('HTTP headers exceed the size limit')
                    if not line:
                        break
                    count += 1
                    if count > _MAX_HEADER_FIELDS:
                        raise ProtocolException('HTTP headers exceed the field limit')
                    headers.add_lenient_line(line)
                if code != 100:
                    return protocol, code, message, headers
                interim += 1
                if interim > _MAX_INTERIM_RESPONSES:
                    raise ProtocolException('Too many HTTP interim responses')
        finally:
            if self is not None:
                connection.set_timeout(self._read_timeout)

    def _execute(self, read_response):
        request = self._request
        if not request['url'].is_https():
            policy = javax_net_ssl.NetworkSecurityPolicy.getInstance()
            if not policy.isCleartextTrafficPermitted(request['url'].host):
                failure = IOException('Cleartext HTTP traffic to %s not permitted' % request['url'].host)
                self._failure = failure
                raise failure
        try:
            self._send_request()
            if read_response:
                self._read_response()
            return True
        except IOException as error:
            exchange = self._exchange
            reused = exchange is not None and exchange.connection.reused and not exchange.response_received
            retryable_body = self._request_body is None or isinstance(self._request_body, RetryableSink)
            if exchange is not None:
                exchange.connection.reusable = False
                exchange.finish(False)
                self._exchange = None
            if reused and retryable_body and _recoverable(error):
                return False
            self._failure = error
            raise

    def _cached(self, request, headers):
        if not self.useCaches:
            return None
        cache = java_net_url.ResponseCache.getDefault()
        if cache is None:
            return None
        found = cache.get(_java_uri(request['url']), request['method'], headers.multimap())
        if found is None:
            return None
        values = found.getHeaders()
        if values is None:
            return None
        status = None
        cached_headers = Headers()
        for entry in jcollections._source_items(values.entrySet()):
            key = entry.getKey()
            for value in jcollections._source_items(entry.getValue()):
                if key is None:
                    status = value
                else:
                    cached_headers.pairs.append((key, value))
        if status is None:
            return None
        protocol, code, message = _status_line(status)
        body = found.getBody()
        handshake = _CachedHandshake(found) if isinstance(found, java_net_url.SecureCacheResponse) else None
        return Response(protocol, code, message, cached_headers, body, handshake, 'CACHE')

    def _send_request(self):
        if self._exchange is not None or self._response is not None:
            return
        request = self._request
        headers = self._network_headers(request)
        cached = self._cached(request, headers)
        if cached is not None:
            self._cache_response = cached
            return
        connection = self._open_connection(request['url'])
        self._route = connection.route
        self._handshake = connection.handshake
        self._exchange = _Exchange(connection, self)
        self._network_request_headers = headers
        method = request['method']
        length = _content_length(headers)
        if not permits_request_body(method):
            self._write_head(request, headers)
            connection.flush()
        elif self._request_body is None:
            if request['buffered']:
                if length != -1:
                    self._write_head(request, headers)
                    self._request_body = RetryableSink(length)
                else:
                    self._request_body = RetryableSink()
            else:
                self._write_head(request, headers)
                if (headers.get('Transfer-Encoding') or '').lower() == 'chunked':
                    self._request_body = ChunkedSink(connection)
                else:
                    self._request_body = FixedLengthSink(connection, length)
        elif length != -1:
            self._write_head(request, headers)

    def _write_head(self, request, headers, extra=None):
        exchange = self._exchange
        url = request['url']
        proxy = exchange.connection.route.proxy
        target = str(url).split('#', 1)[0] if (not url.is_https() and proxy.type() is Proxy.Type.HTTP) else url.request_path()
        final = headers.copy()
        if extra is not None:
            for key, value in extra:
                final.set(key, value)
        self._sent_millis = int(time.time() * 1000)
        exchange.connection.write(final.encode('%s %s HTTP/1.1' % (request['method'], target)))
        exchange.head_sent = True

    def _read_response(self):
        if self._response is not None:
            return
        if self._cache_response is not None:
            self._response = self._cache_response
            return
        request = self._request
        exchange = self._exchange
        connection = exchange.connection
        body = self._request_body
        if isinstance(body, RetryableSink):
            if not body.closed:
                body.close()
            if not exchange.head_sent:
                self._write_head(request, self._network_request_headers, [('Content-Length', str(len(body.content)))])
            connection.write(bytes(body.content))
        else:
            if not exchange.head_sent:
                self._write_head(request, self._network_request_headers)
            if body is not None and not body.closed:
                body.close()
        connection.flush()
        protocol, code, message, headers = self._read_headers(connection)
        exchange.response_received = True
        headers.set(SENT_MILLIS, str(self._sent_millis))
        headers.set(RECEIVED_MILLIS, str(int(time.time() * 1000)))
        if (self._network_request_headers.get('Connection') or '').lower() == 'close' or (headers.get('Connection') or '').lower() == 'close':
            connection.reusable = False
        if protocol == 'http/1.0' and (headers.get('Connection') or '').lower() != 'keep-alive':
            connection.reusable = False
        self._receive_headers(headers)
        response = Response(protocol, code, message, headers, None, connection.handshake, 'NETWORK')
        self._response = response
        stream = self._open_body(request['method'], code, headers)
        if not isinstance(stream, _EmptyBody):
            if self.useCaches:
                stream = self._cache_write(request, code, stream)
            if self._transparent_gzip and (headers.get('Content-Encoding') or '').lower() == 'gzip':
                stream = GzipBody(stream)
                headers.remove_all('Content-Encoding')
                headers.remove_all('Content-Length')
        response.body = stream

    def _cache_write(self, request, code, stream):
        cache = java_net_url.ResponseCache.getDefault()
        if cache is None or request['method'] != 'GET' or code not in (200, 203, 204, 300, 301, 404, 405, 410, 414, 501, 308):
            return stream
        cache_request = cache.put(_java_uri(request['url']), self)
        if cache_request is None:
            return stream
        return CacheTee(stream, cache_request)

    def _open_body(self, method, code, headers):
        exchange = self._exchange
        length = _content_length(headers)
        chunked = (headers.get('Transfer-Encoding') or '').lower() == 'chunked'
        if method == 'HEAD':
            has_body = False
        elif (code < 100 or code >= 200) and code not in (204, 304):
            has_body = True
        else:
            has_body = length != -1 or chunked
        if not has_body:
            exchange.finish(True)
            return _EmptyBody()
        if chunked:
            return ChunkedBody(exchange, self)
        if length != -1:
            return FixedLengthBody(exchange, length)
        exchange.connection.reusable = False
        return UnknownLengthBody(exchange)

    def _receive_headers(self, headers):
        handler = java_net_cookie_handler()
        if handler is not None:
            handler.put(_java_uri(self._request['url']), headers.multimap())

    def _follow_up(self):
        response = self._response
        code = response.code
        request = self._request
        method = request['method']
        proxy = self._route.proxy if self._route is not None else (self._proxy or Proxy.NO_PROXY)
        if code in (401, 407):
            if code == 407 and proxy.type() is not Proxy.Type.HTTP:
                raise ProtocolException('Received HTTP_PROXY_AUTH (407) code while not using proxy')
            credentials = _authenticate(code, response.headers, proxy, request['url'])
            if credentials is None:
                return None
            headers = request['headers'].copy()
            headers.set(credentials[0], credentials[1])
            return {'method': method, 'url': request['url'], 'headers': headers, 'buffered': request['buffered']}
        if code in (307, 308) and method not in ('GET', 'HEAD'):
            return None
        if code not in (300, 301, 302, 303, 307, 308):
            return None
        if not self.instanceFollowRedirects:
            return None
        location = response.headers.get('Location')
        if location is None:
            return None
        url = request['url'].resolve(location)
        if url is None:
            return None
        if url.scheme != request['url'].scheme:
            return None
        headers = request['headers'].copy()
        new_method = method
        buffered = request['buffered']
        if permits_request_body(method):
            new_method = 'GET' if redirects_to_get(method) else method
            headers.remove_all('Transfer-Encoding')
            headers.remove_all('Content-Length')
            headers.remove_all('Content-Type')
            buffered = False
        if not request['url'].same_origin(url):
            headers.remove_all('Authorization')
        return {'method': new_method, 'url': url, 'headers': headers, 'buffered': buffered}

    def _get_response(self):
        with self._lock:
            self._prepare()
            if self._response is not None:
                return self._response
            while True:
                if not self._execute(True):
                    continue
                follow_up = self._follow_up()
                if follow_up is None:
                    return self._response
                self._follow_ups += 1
                if self._follow_ups > MAX_FOLLOW_UPS:
                    failure = ProtocolException('Too many follow-up requests: %d' % self._follow_ups)
                    self._failure = failure
                    raise failure
                body = self._request_body
                if follow_up['method'] != self._request['method']:
                    body = None
                if body is not None and not isinstance(body, RetryableSink):
                    failure = java_net.HttpRetryException('Cannot retry streamed HTTP body', self._response.code)
                    self._failure = failure
                    raise failure
                previous = self._response
                if previous.body is not None:
                    previous.body.close()
                if self._exchange is not None:
                    self._exchange = None
                self.url = _java_url(follow_up['url'])
                self._request_headers = follow_up['headers'].copy()
                self._request = follow_up
                self._request['buffered'] = isinstance(body, RetryableSink)
                self._request_body = body
                self._response = None
                self._response_headers = None
                self._cache_response = None

    def _headers(self):
        if self._response_headers is None:
            response = self._get_response()
            headers = response.headers.copy()
            headers.pairs.append((SELECTED_PROTOCOL, response.protocol))
            headers.pairs.append((RESPONSE_SOURCE, response.source_header()))
            self._response_headers = headers
        return self._response_headers

    def getInputStream(self):
        if not self.doInput:
            raise ProtocolException('This protocol does not support input')
        response = self._get_response()
        if response.code >= 400:
            raise java_io.FileNotFoundException(self.url.toString())
        return response.body

    def getOutputStream(self):
        self.connect()
        body = self._request_body
        if body is None:
            raise ProtocolException('method does not support a request body: ' + self.method)
        if self._response is not None:
            raise ProtocolException('cannot write request body after response has been read')
        return body

    def getErrorStream(self):
        try:
            response = self._get_response()
        except IOException:
            return None
        if response.code >= 400 and not isinstance(response.body, _EmptyBody) and response.body is not None:
            return response.body
        return None

    def getHeaderField(self, key):
        try:
            if isinstance(key, int) and not isinstance(key, bool):
                return self._headers().value(int(key))
            if key is None:
                response = self._get_response()
                return status_text(response.protocol, response.code, response.message)
            return self._headers().get(key)
        except IOException:
            return None

    def getHeaderFieldKey(self, index):
        try:
            return self._headers().name(int(index))
        except IOException:
            return None

    def getHeaderFields(self):
        try:
            response = self._get_response()
            return self._headers().multimap(status_text(response.protocol, response.code, response.message))
        except IOException:
            return jcollections.UnmodifiableMap(jcollections.HashMap())

    def getRequestProperties(self):
        if self.connected:
            raise _exc('java.lang.IllegalStateException', 'Cannot access request header fields after connection is set')
        return self._request_headers.multimap()

    def getRequestProperty(self, field):
        if field is None:
            return None
        return self._request_headers.get(field)

    def setRequestProperty(self, field, value):
        if self.connected:
            raise _exc('java.lang.IllegalStateException', 'Cannot set request property after connection is made')
        if field is None:
            raise _exc('java.lang.NullPointerException', 'field == null')
        if value is None:
            from onegram.emulation import android_util
            android_util.Log.w('okhttp', 'Ignoring header %s because its value was null.' % field)
            return
        if field in ('X-Android-Transports', 'X-Android-Protocols'):
            self._set_protocols(value, False)
        else:
            self._request_headers.set(field, value)

    def addRequestProperty(self, field, value):
        if self.connected:
            raise _exc('java.lang.IllegalStateException', 'Cannot add request property after connection is made')
        if field is None:
            raise _exc('java.lang.NullPointerException', 'field == null')
        if value is None:
            from onegram.emulation import android_util
            android_util.Log.w('okhttp', 'Ignoring header %s because its value was null.' % field)
            return
        if field in ('X-Android-Transports', 'X-Android-Protocols'):
            self._set_protocols(value, True)
        else:
            self._request_headers.add(field, value)

    def _set_protocols(self, value, append):
        protocols = [item.strip() for item in value.split(',') if item.strip()]
        for protocol in protocols:
            if protocol not in _PROTOCOLS:
                raise _exc('java.lang.IllegalStateException', 'Unexpected protocol: ' + protocol)
        if not append and 'http/1.1' not in protocols:
            raise _exc('java.lang.IllegalArgumentException', 'protocols doesn\'t contain http/1.1: ' + jcollections.jstr(protocols))

    def setIfModifiedSince(self, value):
        HttpURLConnection.setIfModifiedSince(self, value)
        if self.ifModifiedSince != 0:
            self._request_headers.set('If-Modified-Since', http_date(self.ifModifiedSince))
        else:
            self._request_headers.remove_all('If-Modified-Since')

    def setRequestMethod(self, method):
        if method not in METHODS:
            raise ProtocolException('Expected one of [%s] but was %s' % (', '.join(METHODS), jcollections.jstr(method)))
        self.method = method

    def setFixedLengthStreamingMode(self, length):
        if self.connected:
            raise _exc('java.lang.IllegalStateException', 'Already connected')
        if self.chunkLength > 0:
            raise _exc('java.lang.IllegalStateException', 'Already in chunked mode')
        if int(length) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'contentLength < 0')
        self._fixed_length = int(length)
        self.fixedContentLength = min(int(length), 0x7fffffff)
        self.fixedContentLengthLong = int(length)

    def setChunkedStreamingMode(self, length):
        if self.connected:
            raise _exc('java.lang.IllegalStateException', 'Already connected')
        if self._fixed_length != -1:
            raise _exc('java.lang.IllegalStateException', 'Already in fixed-length mode')
        self.chunkLength = 1024 if int(length) <= 0 else int(length)

    def getResponseCode(self):
        return self._get_response().code

    def getResponseMessage(self):
        return self._get_response().message

    def usingProxy(self):
        proxy = self._route.proxy if self._route is not None else self._proxy
        return proxy is not None and proxy.type() is not Proxy.Type.DIRECT

    def getPermission(self):
        url = self.url
        host = url.getHost()
        port = url.getPort() if url.getPort() != -1 else url.getDefaultPort()
        if self.usingProxy():
            address = self._proxy.address() if self._proxy is not None else self._route.proxy.address()
            host = address.getHostName()
            port = address.getPort()
        from onegram.emulation import java_security_legacy
        return java_security_legacy.SocketPermission('%s:%d' % (host, port), 'connect, resolve')



class _EmptyBody(java_io.InputStream):
    def read(self, *arguments):
        if arguments and len(arguments) == 3 and int(arguments[2]) == 0:
            return 0
        return -1

    def _read_chunk(self, size):
        return b''

    def available(self):
        return 0

    def close(self):
        return None


class _CachedHandshake(object):
    def __init__(self, response):
        self._response = response

    def getCipherSuite(self):
        return self._response.getCipherSuite()

    def getPeerCertificates(self):
        chain = self._response.getServerCertificateChain()
        return jvm.array_type('java.security.cert.Certificate')(list(jcollections._source_items(chain)))

    def getLocalCertificates(self):
        chain = self._response.getLocalCertificateChain()
        return None if chain is None else jvm.array_type('java.security.cert.Certificate')(list(jcollections._source_items(chain)))

    def getPeerPrincipal(self):
        return self._response.getPeerPrincipal()

    def getLocalPrincipal(self):
        return self._response.getLocalPrincipal()


def _content_length(headers):
    value = headers.get('Content-Length')
    if value is None:
        return -1
    try:
        return int(value)
    except ValueError:
        return -1


def java_net_cookie_handler():
    from onegram.emulation import java_net_cookie
    return java_net_cookie.CookieHandler.getDefault()


@java_class('com.android.okhttp.internal.huc.HttpsURLConnectionImpl')
class HttpsURLConnectionImpl(HttpsURLConnection, HttpURLConnectionImpl):
    def __init__(self, url, proxy=None):
        HttpURLConnectionImpl.__init__(self, url, proxy)
        self.hostnameVerifier = HttpsURLConnection.getDefaultHostnameVerifier()
        self.sslSocketFactory = HttpsURLConnection.getDefaultSSLSocketFactory()

    def _ssl_socket_factory(self):
        return self.sslSocketFactory

    def _hostname_verifier(self):
        return self.hostnameVerifier

    def _session(self):
        if self._response is not None and self._response.handshake is not None:
            return self._response.handshake
        if self._handshake is None:
            raise _exc('java.lang.IllegalStateException', 'Connection has not yet been established')
        return self._handshake

    def getCipherSuite(self):
        session = self._session()
        return session.getCipherSuite()

    def getLocalCertificates(self):
        certificates = self._session().getLocalCertificates()
        return certificates if certificates is not None and len(certificates) else None

    def getServerCertificates(self):
        try:
            certificates = self._session().getPeerCertificates()
        except SSLPeerUnverifiedException:
            return None
        return certificates if len(certificates) else None

    def getPeerPrincipal(self):
        return self._session().getPeerPrincipal()

    def getLocalPrincipal(self):
        session = self._session()
        return session.getLocalPrincipal()

    def setHostnameVerifier(self, verifier):
        HttpsURLConnection.setHostnameVerifier(self, verifier)

    def setSSLSocketFactory(self, factory):
        if factory is None:
            raise _exc('java.lang.IllegalArgumentException', 'sslSocketFactory == null')
        self.sslSocketFactory = factory


@java_class('com.android.okhttp.HttpHandler')
class HttpHandler(URLStreamHandler):
    def getDefaultPort(self):
        return 80

    def openConnection(self, url, *proxy):
        if proxy and proxy[0] is None:
            raise _exc('java.lang.IllegalArgumentException', 'proxy == null')
        return HttpURLConnectionImpl(url, proxy[0] if proxy else None)


@java_class('com.android.okhttp.HttpsHandler')
class HttpsHandler(HttpHandler):
    def getDefaultPort(self):
        return 443

    def openConnection(self, url, *proxy):
        if proxy and proxy[0] is None:
            raise _exc('java.lang.IllegalArgumentException', 'proxy == null')
        return HttpsURLConnectionImpl(url, proxy[0] if proxy else None)
