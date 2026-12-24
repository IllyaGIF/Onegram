import ipaddress
import unicodedata

from onegram import jcollections, jvm
from onegram.emulation import java_lang
from onegram.emulation.java_io import Serializable
from onegram.emulation.java_lang_core import Comparable, _parse_integer
from onegram.jvm import JavaObject, java_class

_DIGIT = frozenset('0123456789')
_UPALPHA = frozenset('ABCDEFGHIJKLMNOPQRSTUVWXYZ')
_LOWALPHA = frozenset('abcdefghijklmnopqrstuvwxyz')
_ALPHA = _UPALPHA | _LOWALPHA
_ALPHANUM = _ALPHA | _DIGIT
_HEX = _DIGIT | frozenset('abcdefABCDEF')
_MARK = frozenset("-_.!~*'()")
_UNRESERVED = _ALPHANUM | _MARK
_RESERVED = frozenset(';/?:@&=+$,[]')
_URIC = _RESERVED | _UNRESERVED
_PCHAR = _UNRESERVED | frozenset(':@&=+$,')
_PATH = _PCHAR | frozenset(';/')
_DASH = frozenset('-')
_DOT = frozenset('.')
_USERINFO = _UNRESERVED | frozenset(';:&=+$,')
_REG_NAME = _UNRESERVED | frozenset('$,;:@&=+')
_SERVER = _USERINFO | _ALPHANUM | _DASH | frozenset('.:@[]')
_SERVER_PERCENT = _SERVER | frozenset('%')
_SCOPE_ID = _ALPHANUM | frozenset('_.')
_SCHEME = _ALPHA | _DIGIT | frozenset('+-.')


@java_class('java.net.URISyntaxException')
class URISyntaxException(java_lang.Exception):
    java_name = 'java.net.URISyntaxException'

    def __init__(self, text, reason, index=-1):
        if text is None or reason is None:
            raise jcollections._exc('java.lang.NullPointerException')
        if int(index) < -1:
            raise jcollections._exc('java.lang.IllegalArgumentException')
        self._input = str(text)
        self._reason = str(reason)
        self._index = int(index)
        java_lang.Exception.__init__(self, self._render())

    def _render(self):
        text = self._reason
        if self._index > -1:
            text += ' at index %d' % self._index
        return text + ': ' + self._input

    def getInput(self):
        return self._input

    def getReason(self):
        return self._reason

    def getIndex(self):
        return self._index

    def getMessage(self):
        return self._render()


def _escape(octet):
    return '%%%02X' % octet


def _quote(text, allowed, escaped):
    output = None
    for index, character in enumerate(text):
        code = ord(character)
        if code < 0x80:
            if character not in allowed:
                if output is None:
                    output = [text[:index]]
                output.append(_escape(code))
            elif output is not None:
                output.append(character)
        elif escaped and (unicodedata.category(character) in ('Zs', 'Zl', 'Zp') or unicodedata.category(character) == 'Cc'):
            if output is None:
                output = [text[:index]]
            output.extend(_escape(octet) for octet in character.encode('utf-8', 'surrogatepass'))
        elif output is not None:
            output.append(character)
    return text if output is None else ''.join(output)


def _encode_non_ascii(text):
    if all(ord(character) < 0x80 for character in text):
        return text
    normalized = unicodedata.normalize('NFC', text)
    output = []
    for character in normalized:
        if ord(character) >= 0x80:
            output.extend(_escape(octet) for octet in character.encode('utf-8', 'surrogatepass'))
        else:
            output.append(character)
    return ''.join(output)


def decode(text, ignore_brackets=False):
    if text is None or '%' not in text:
        return text
    output = []
    index = 0
    inside = False
    length = len(text)
    while index < length:
        character = text[index]
        if character == '[':
            inside = True
        elif inside and character == ']':
            inside = False
        if character != '%' or (inside and ignore_brackets):
            output.append(character)
            index += 1
            continue
        data = bytearray()
        while index + 3 <= length and text[index] == '%' and text[index + 1] in _HEX and text[index + 2] in _HEX:
            data.append(int(text[index + 1:index + 3], 16))
            index += 3
        if not data:
            output.append(character)
            index += 1
            continue
        output.append(data.decode('utf-8', 'replace'))
    return ''.join(output)


def _equal(left, right):
    if left is right:
        return True
    if left is None or right is None:
        return False
    if len(left) != len(right):
        return False
    if '%' not in left:
        return left == right
    index = 0
    while index < len(left):
        a = left[index]
        b = right[index]
        if a != '%':
            if a != b:
                return False
            index += 1
            continue
        if b != '%':
            return False
        if left[index + 1:index + 3].upper() != right[index + 1:index + 3].upper():
            return False
        index += 3
    return True


def _equal_ignoring_case(left, right):
    if left is right:
        return True
    if left is None or right is None:
        return False
    return len(left) == len(right) and left.lower() == right.lower()


def _hash(value, text):
    if text is None:
        return value
    if '%' not in text:
        return jcollections._int32(value * 127 + jcollections._string_hash(text))
    result = 0
    index = 0
    while index < len(text):
        character = text[index]
        result = jcollections._int32(31 * result + ord(character))
        if character == '%':
            for position in range(index + 1, index + 3):
                result = jcollections._int32(31 * result + ord(text[position].upper()))
            index += 2
        index += 1
    return jcollections._int32(value * 127 + result)


def _hash_ignoring_case(value, text):
    if text is None:
        return value
    for character in text:
        value = jcollections._int32(31 * value + ord(character.lower() if 'A' <= character <= 'Z' else character))
    return value


def _compare(left, right):
    if left is right:
        return 0
    if left is None:
        return -1
    if right is None:
        return 1
    return _string_compare(left, right)


def _string_compare(left, right):
    for a, b in zip(left, right):
        if a != b:
            return ord(a) - ord(b)
    return len(left) - len(right)


def _compare_ignoring_case(left, right):
    if left is right:
        return 0
    if left is None:
        return -1
    if right is None:
        return 1
    for a, b in zip(left, right):
        a = a.lower() if 'A' <= a <= 'Z' else a
        b = b.lower() if 'A' <= b <= 'Z' else b
        if a != b:
            return ord(a) - ord(b)
    return len(left) - len(right)


class _Parser(object):
    def __init__(self, uri, text):
        self.uri = uri
        self.text = text
        self.require_server = False

    def fail(self, reason, position=-1):
        raise URISyntaxException(self.text, reason, position)

    def expected(self, what, position):
        self.fail('Expected ' + what, position)

    def at(self, position, end, character):
        return position < end and self.text[position] == character

    def scan_until(self, start, end, error, stop):
        position = start
        while position < end:
            character = self.text[position]
            if character in error:
                return -1
            if character in stop:
                break
            position += 1
        return position

    def scan_char(self, start, end, character):
        if start < end and self.text[start] == character:
            return start + 1
        return start

    def scan_escape(self, start, end, first):
        if first == '%':
            if start + 3 <= end and self.text[start + 1] in _HEX and self.text[start + 2] in _HEX:
                return start + 3
            self.fail('Malformed escape pair', start)
        elif ord(first) > 128 and unicodedata.category(first) not in ('Zs', 'Zl', 'Zp') and unicodedata.category(first) != 'Cc':
            return start + 1
        return start

    def scan(self, start, end, allowed, escaped):
        position = start
        while position < end:
            character = self.text[position]
            if character in allowed:
                position += 1
                continue
            if escaped:
                after = self.scan_escape(position, end, character)
                if after > position:
                    position = after
                    continue
            break
        return position

    def check(self, start, end, allowed, escaped, what):
        position = self.scan(start, end, allowed, escaped)
        if position < end:
            self.fail('Illegal character in ' + what, position)

    def parse(self, require_server):
        self.require_server = require_server
        text = self.text
        length = len(text)
        position = self.scan_until(0, length, '/?#', ':')
        if position >= 0 and self.at(position, length, ':'):
            if position == 0:
                self.expected('scheme name', 0)
            if text[0] not in _ALPHA:
                self.fail('Illegal character in scheme name', 0)
            self.check(1, position, _SCHEME, False, 'scheme name')
            self.uri._scheme = text[:position]
            position += 1
            if self.at(position, length, '/'):
                position = self.parse_hierarchical(position, length)
            else:
                end = self.scan_until(position, length, '', '#')
                if end <= position:
                    self.expected('scheme-specific part', position)
                self.check(position, end, _URIC, True, 'opaque part')
                self.uri._ssp = text[position:end]
                position = end
        else:
            position = self.parse_hierarchical(0, length)
        if self.at(position, length, '#'):
            self.check(position + 1, length, _URIC, True, 'fragment')
            self.uri._fragment = text[position + 1:]
            position = length
        if position < length:
            self.fail('end of URI', position)

    def parse_hierarchical(self, start, end):
        text = self.text
        position = start
        if self.at(position, end, '/') and self.at(position + 1, end, '/'):
            position += 2
            stop = self.scan_until(position, end, '', '/?#')
            if stop > position:
                position = self.parse_authority(position, stop)
            elif stop >= end:
                self.expected('authority', position)
        stop = self.scan_until(position, end, '', '?#')
        self.check(position, stop, _PATH, True, 'path')
        self.uri._path = text[position:stop]
        position = stop
        if self.at(position, end, '?'):
            position += 1
            stop = self.scan_until(position, end, '', '#')
            self.check(position, stop, _URIC, True, 'query')
            self.uri._query = text[position:stop]
            position = stop
        return position

    def parse_authority(self, start, end):
        text = self.text
        uri = self.uri
        if self.scan_until(start, end, '', ']') > start:
            server_chars = self.scan(start, end, _SERVER_PERCENT, True) == end
        else:
            server_chars = self.scan(start, end, _SERVER, True) == end
        registry_chars = self.scan(start, end, _REG_NAME, True) == end
        if registry_chars and not server_chars:
            uri._authority = text[start:end]
            return end
        failure = None
        position = start
        if server_chars:
            try:
                position = self.parse_server(start, end)
                if position < end:
                    self.expected('end of authority', position)
                uri._authority = text[start:end]
            except URISyntaxException as error:
                uri._user_info = None
                uri._host = None
                uri._port = -1
                if self.require_server:
                    raise
                failure = error
                position = start
        if position < end:
            if registry_chars:
                uri._authority = text[start:end]
            elif failure is not None:
                raise failure
            else:
                self.fail('Illegal character in authority', position)
        return end

    def parse_server(self, start, end):
        text = self.text
        uri = self.uri
        position = start
        stop = self.scan_until(position, end, '/?#', '@')
        if stop >= position and self.at(stop, end, '@'):
            self.check(position, stop, _USERINFO, True, 'user info')
            uri._user_info = text[position:stop]
            position = stop + 1
        if self.at(position, end, '['):
            position += 1
            stop = self.scan_until(position, end, '/?#', ']')
            if stop > position and self.at(stop, end, ']'):
                scope = self.scan_until(position, stop, '', '%')
                if scope < stop:
                    self.parse_ipv6(position, scope)
                    if scope + 1 == stop:
                        self.fail('scope id expected')
                    self.check(scope + 1, stop, _SCOPE_ID, False, 'scope id')
                else:
                    self.parse_ipv6(position, stop)
                uri._host = text[position - 1:stop + 1]
                position = stop + 1
            else:
                self.expected('closing bracket for IPv6 address', stop)
        else:
            stop = self.parse_ipv4(position, end)
            if stop <= position:
                stop = self.parse_hostname(position, end)
            position = stop
        if self.at(position, end, ':'):
            position += 1
            stop = self.scan_until(position, end, '', '/')
            if stop > position:
                self.check(position, stop, _DIGIT, False, 'port number')
                try:
                    port = int(text[position:stop])
                    if port > 2147483647:
                        raise ValueError(port)
                    uri._port = port
                except ValueError:
                    self.fail('Malformed port number', position)
                position = stop
        if position < end:
            self.expected('port number', position)
        return position

    def scan_byte(self, start, end):
        position = self.scan(start, end, _DIGIT, False)
        if position <= start:
            return position
        if int(self.text[start:position]) > 255:
            return start
        return position

    def scan_ipv4(self, start, end, strict):
        position = start
        limit = self.scan(start, end, _DIGIT | _DOT, False)
        if limit <= position or (strict and limit != end):
            return -1
        stop = position
        while True:
            stop = self.scan_byte(position, limit)
            if stop <= position:
                break
            position = stop
            stop = self.scan_char(position, limit, '.')
            if stop <= position:
                break
            position = stop
            stop = self.scan_byte(position, limit)
            if stop <= position:
                break
            position = stop
            stop = self.scan_char(position, limit, '.')
            if stop <= position:
                break
            position = stop
            stop = self.scan_byte(position, limit)
            if stop <= position:
                break
            position = stop
            stop = self.scan_char(position, limit, '.')
            if stop <= position:
                break
            position = stop
            stop = self.scan_byte(position, limit)
            if stop <= position:
                break
            position = stop
            if stop < limit:
                break
            return stop
        self.fail('Malformed IPv4 address', stop)

    def parse_ipv4(self, start, end):
        try:
            position = self.scan_ipv4(start, end, False)
        except URISyntaxException:
            return -1
        if start < position < end and self.text[position] != ':':
            position = -1
        if position > start:
            self.uri._host = self.text[start:position]
        return position

    def parse_hostname(self, start, end):
        text = self.text
        position = start
        last = -1
        while True:
            stop = self.scan(position, end, _ALPHANUM, False)
            if stop <= position:
                break
            last = position
            position = stop
            stop = self.scan(position, end, _ALPHANUM | _DASH, False)
            if stop > position:
                if text[stop - 1] == '-':
                    self.fail('Illegal character in hostname', stop - 1)
                position = stop
            stop = self.scan_char(position, end, '.')
            if stop <= position:
                break
            position = stop
            if position >= end:
                break
        if position < end and not self.at(position, end, ':'):
            self.fail('Illegal character in hostname', position)
        if last < 0:
            self.expected('hostname', start)
        if last > start and text[last] not in _ALPHA:
            self.fail('Illegal character in hostname', last)
        self.uri._host = text[start:position]
        return position

    def parse_ipv6(self, start, end):
        text = self.text[start:end]
        try:
            ipaddress.IPv6Address(text)
        except ValueError:
            self.fail('Malformed IPv6 address', start)


def _normalize_path(path):
    if not path:
        return path
    absolute = path.startswith('/')
    segments = [segment for segment in path.split('/') if segment]
    trailing = path.endswith('/')
    output = []
    for index, segment in enumerate(segments):
        last = index == len(segments) - 1
        if segment == '.':
            if last:
                trailing = True
            continue
        if segment == '..':
            if output and output[-1] != '..':
                output.pop()
                if last:
                    trailing = True
                continue
            output.append(segment)
            continue
        output.append(segment)
    result = ('/' if absolute else '') + '/'.join(output)
    if trailing and output:
        result += '/'
    if not absolute and output and ':' in output[0]:
        result = './' + result
    return result


@java_class('java.net.URI')
class URI(Comparable, Serializable):
    def __init__(self, *arguments):
        self._scheme = None
        self._fragment = None
        self._authority = None
        self._user_info = None
        self._host = None
        self._port = -1
        self._path = None
        self._query = None
        self._ssp = None
        self._string = None
        if len(arguments) == 1:
            text = arguments[0]
            if text is None:
                raise jcollections._exc('java.lang.NullPointerException')
            text = str(text)
            _Parser(self, text).parse(False)
            self._string = text
            return
        if len(arguments) == 3:
            scheme, ssp, fragment = arguments
            text = self._compose(scheme, ssp, None, None, None, -1, None, None, fragment)
            _Parser(self, text).parse(False)
            self._string = text
            return
        if len(arguments) == 4:
            scheme, host, path, fragment = arguments
            arguments = (scheme, None, host, -1, path, None, fragment)
        if len(arguments) == 5:
            scheme, authority, path, query, fragment = arguments
            text = self._compose(scheme, None, authority, None, None, -1, path, query, fragment)
            self._check_path(text, scheme, path)
            _Parser(self, text).parse(False)
            self._string = text
            return
        scheme, user_info, host, port, path, query, fragment = arguments
        text = self._compose(scheme, None, None, user_info, host, int(port), path, query, fragment)
        self._check_path(text, scheme, path)
        _Parser(self, text).parse(True)
        self._string = text

    @staticmethod
    def _check_path(text, scheme, path):
        if scheme is not None and path and not path.startswith('/'):
            raise URISyntaxException(text, 'Relative path in absolute URI')

    @staticmethod
    def _compose(scheme, opaque, authority, user_info, host, port, path, query, fragment):
        output = []
        if scheme is not None:
            output.append(scheme + ':')
        if opaque is not None:
            if opaque.startswith('//['):
                end = opaque.find(']')
                if end != -1 and ':' in opaque:
                    output.append(opaque[:end + 1])
                    output.append(_quote(opaque[end + 1:], _URIC, True))
            else:
                output.append(_quote(opaque, _URIC, True))
        else:
            if host is not None:
                output.append('//')
                if user_info is not None:
                    output.append(_quote(user_info, _USERINFO, True) + '@')
                brackets = ':' in host and not host.startswith('[') and not host.endswith(']')
                output.append('[' + host + ']' if brackets else host)
                if port != -1:
                    output.append(':%d' % port)
            elif authority is not None:
                output.append('//')
                if authority.startswith('['):
                    end = authority.find(']')
                    keep = ''
                    rest = authority
                    if end != -1 and ':' in authority:
                        keep, rest = authority[:end + 1], authority[end + 1:]
                    output.append(keep + _quote(rest, _REG_NAME | _SERVER, True))
                else:
                    output.append(_quote(authority, _REG_NAME | _SERVER, True))
            if path is not None:
                output.append(_quote(path, _PATH, True))
            if query is not None:
                output.append('?' + _quote(query, _URIC, True))
        if fragment is not None:
            output.append('#' + _quote(fragment, _URIC, True))
        return ''.join(output)

    @classmethod
    def _blank(cls):
        uri = cls.__new__(cls)
        uri._scheme = None
        uri._fragment = None
        uri._authority = None
        uri._user_info = None
        uri._host = None
        uri._port = -1
        uri._path = None
        uri._query = None
        uri._ssp = None
        uri._string = None
        return uri

    @staticmethod
    def create(text):
        try:
            return URI(text)
        except URISyntaxException as error:
            raise jcollections._exc('java.lang.IllegalArgumentException', error)

    def parseServerAuthority(self):
        if self._host is not None or self._authority is None:
            return self
        uri = URI._blank()
        _Parser(uri, self.toString()).parse(True)
        return uri

    def normalize(self):
        if self.isOpaque() or not self._path:
            return self
        normalized = _normalize_path(self._path)
        if normalized == self._path:
            return self
        uri = self._copy()
        uri._path = normalized
        uri._string = None
        uri._ssp = None
        return uri

    def _copy(self):
        uri = URI._blank()
        uri.__dict__.update(self.__dict__)
        return uri

    def resolve(self, child):
        if isinstance(child, str):
            child = URI.create(child)
        if child is None:
            raise jcollections._exc('java.lang.NullPointerException')
        if child.isOpaque() or self.isOpaque():
            return child
        if child._scheme is None and child._authority is None and child._path == '' and child._fragment is not None and child._query is None:
            if self._fragment is not None and child._fragment == self._fragment:
                return self
            uri = URI._blank()
            uri._scheme = self._scheme
            uri._authority = self._authority
            uri._user_info = self._user_info
            uri._host = self._host
            uri._port = self._port
            uri._path = self._path
            uri._fragment = child._fragment
            uri._query = self._query
            return uri
        if child._scheme is not None:
            return child
        uri = URI._blank()
        uri._scheme = self._scheme
        uri._query = child._query
        uri._fragment = child._fragment
        if child._authority is None:
            uri._authority = self._authority
            uri._host = self._host
            uri._user_info = self._user_info
            uri._port = self._port
            path = child._path or ''
            if path.startswith('/'):
                uri._path = child._path
            else:
                uri._path = URI._resolve_path(self._path or '', path, self.isAbsolute())
        else:
            uri._authority = child._authority
            uri._host = child._host
            uri._user_info = child._user_info
            uri._port = child._port
            uri._path = child._path
        return uri

    @staticmethod
    def _resolve_path(base, child, absolute):
        index = base.rfind('/')
        if not child:
            path = base[:index + 1] if index >= 0 else ''
        elif index >= 0 or not absolute:
            path = base[:index + 1] + child
        else:
            path = '/' + child
        return _normalize_path(path)

    def relativize(self, child):
        if child is None:
            raise jcollections._exc('java.lang.NullPointerException')
        if child.isOpaque() or self.isOpaque():
            return child
        if not _equal_ignoring_case(self._scheme, child._scheme) or not _equal(self._authority, child._authority):
            return child
        base = _normalize_path(self._path)
        target = _normalize_path(child._path)
        if base != target:
            if not base.endswith('/'):
                base += '/'
            if not target.startswith(base):
                return child
        uri = URI._blank()
        uri._path = target[len(base):]
        uri._query = child._query
        uri._fragment = child._fragment
        return uri

    def toURL(self):
        if not self.isAbsolute():
            raise jcollections._exc('java.lang.IllegalArgumentException', 'URI is not absolute')
        return jvm.require_class('java.net.URL')._python_class(self.toString())

    def getScheme(self):
        return self._scheme

    def isAbsolute(self):
        return self._scheme is not None

    def isOpaque(self):
        return self._path is None

    def getRawSchemeSpecificPart(self):
        if self._ssp is not None:
            return self._ssp
        if self._string is not None:
            start = len(self._scheme) + 1 if self._scheme is not None else 0
            end = len(self._string) - (len(self._fragment) + 1 if self._fragment is not None else 0)
            part = self._string[start:end]
        else:
            output = []
            if self._host is not None:
                output.append('//')
                if self._user_info is not None:
                    output.append(self._user_info + '@')
                output.append(self._host)
                if self._port != -1:
                    output.append(':%d' % self._port)
            elif self._authority is not None:
                output.append('//' + self._authority)
            if self._path is not None:
                output.append(self._path)
            if self._query is not None:
                output.append('?' + self._query)
            part = ''.join(output)
        self._ssp = part
        return part

    def getSchemeSpecificPart(self):
        return decode(self.getRawSchemeSpecificPart())

    def getRawAuthority(self):
        return self._authority

    def getAuthority(self):
        return decode(self._authority, True)

    def getRawUserInfo(self):
        return self._user_info

    def getUserInfo(self):
        return decode(self._user_info)

    def getHost(self):
        return self._host

    def getPort(self):
        return self._port

    def getRawPath(self):
        return self._path

    def getPath(self):
        return decode(self._path)

    def getRawQuery(self):
        return self._query

    def getQuery(self):
        return decode(self._query, False)

    def getRawFragment(self):
        return self._fragment

    def getFragment(self):
        return decode(self._fragment)

    def equals(self, other):
        if other is self:
            return True
        if not isinstance(other, URI):
            return False
        if self.isOpaque() != other.isOpaque():
            return False
        if not _equal_ignoring_case(self._scheme, other._scheme):
            return False
        if not _equal(self._fragment, other._fragment):
            return False
        if self.isOpaque():
            return _equal(self.getRawSchemeSpecificPart(), other.getRawSchemeSpecificPart())
        if not _equal(self._path, other._path) or not _equal(self._query, other._query):
            return False
        if self._authority == other._authority:
            return True
        if self._host is not None:
            return _equal(self._user_info, other._user_info) and _equal_ignoring_case(self._host, other._host) and self._port == other._port
        if self._authority is not None:
            return _equal(self._authority, other._authority)
        return self._authority == other._authority

    def hashCode(self):
        value = _hash_ignoring_case(0, self._scheme)
        value = _hash(value, self._fragment)
        if self.isOpaque():
            value = _hash(value, self.getRawSchemeSpecificPart())
        else:
            value = _hash(value, self._path)
            value = _hash(value, self._query)
            if self._host is not None:
                value = _hash(value, self._user_info)
                value = _hash_ignoring_case(value, self._host)
                value = jcollections._int32(value + 1949 * self._port)
            else:
                value = _hash(value, self._authority)
        return value

    def compareTo(self, other):
        result = _compare_ignoring_case(self._scheme, other._scheme)
        if result:
            return result
        if self.isOpaque():
            if other.isOpaque():
                result = _compare(self.getRawSchemeSpecificPart(), other.getRawSchemeSpecificPart())
                if result:
                    return result
                return _compare(self._fragment, other._fragment)
            return 1
        if other.isOpaque():
            return -1
        if self._host is not None and other._host is not None:
            result = _compare(self._user_info, other._user_info)
            if result:
                return result
            result = _compare_ignoring_case(self._host, other._host)
            if result:
                return result
            result = self._port - other._port
            if result:
                return result
        else:
            result = _compare(self._authority, other._authority)
            if result:
                return result
        result = _compare(self._path, other._path)
        if result:
            return result
        result = _compare(self._query, other._query)
        if result:
            return result
        return _compare(self._fragment, other._fragment)

    def toString(self):
        if self._string is None:
            output = []
            if self._scheme is not None:
                output.append(self._scheme + ':')
            if self.isOpaque():
                output.append(self._ssp)
            else:
                if self._host is not None:
                    output.append('//')
                    if self._user_info is not None:
                        output.append(self._user_info + '@')
                    brackets = ':' in self._host and not self._host.startswith('[') and not self._host.endswith(']')
                    output.append('[' + self._host + ']' if brackets else self._host)
                    if self._port != -1:
                        output.append(':%d' % self._port)
                elif self._authority is not None:
                    output.append('//' + self._authority)
                if self._path is not None:
                    output.append(self._path)
                if self._query is not None:
                    output.append('?' + self._query)
            if self._fragment is not None:
                output.append('#' + self._fragment)
            self._string = ''.join(output)
        return self._string

    def toASCIIString(self):
        return _encode_non_ascii(self.toString())

    def __repr__(self):
        return self.toString()


_URL_SAFE = frozenset('abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.*')


def _charset_name(value):
    from onegram.emulation import java_nio
    if value is None:
        raise jcollections._exc('java.lang.NullPointerException', 'charsetName')
    if isinstance(value, java_nio.Charset):
        return value.codec()
    name = str(value)
    try:
        return java_nio.Charset.forName(name).codec()
    except jvm.JavaException:
        raise jvm.require_class('java.io.UnsupportedEncodingException')._python_class(name)


@java_class('java.net.URLEncoder')
class URLEncoder(JavaObject):
    def __init__(self):
        raise jcollections._exc('java.lang.IllegalAccessError', 'java.net.URLEncoder')

    @staticmethod
    def encode(text, *charset):
        if text is None:
            raise jcollections._exc('java.lang.NullPointerException')
        codec = _charset_name(charset[0]) if charset else 'utf-8'
        output = []
        pending = []

        def flush():
            if pending:
                output.extend('%%%02X' % octet for octet in ''.join(pending).encode(codec, 'replace'))
                del pending[:]
        for character in str(text):
            if character in _URL_SAFE or character == ' ':
                flush()
                output.append('+' if character == ' ' else character)
            else:
                pending.append(character)
        flush()
        return ''.join(output)


@java_class('java.net.URLDecoder')
class URLDecoder(JavaObject):
    def __init__(self):
        raise jcollections._exc('java.lang.IllegalAccessError', 'java.net.URLDecoder')

    @staticmethod
    def decode(text, *charset):
        if text is None:
            raise jcollections._exc('java.lang.NullPointerException')
        codec = _charset_name(charset[0]) if charset else 'utf-8'
        text = str(text)
        output = []
        index = 0
        length = len(text)
        while index < length:
            character = text[index]
            if character == '+':
                output.append(' ')
                index += 1
                continue
            if character != '%':
                output.append(character)
                index += 1
                continue
            data = bytearray()
            while index + 2 < length and character == '%':
                try:
                    value = _parse_integer(text[index + 1:index + 3], 16, 32)
                except jvm.require_class('java.lang.NumberFormatException')._python_class as error:
                    raise jcollections._exc('java.lang.IllegalArgumentException', 'URLDecoder: Illegal hex characters in escape (%) pattern - ' + error.getMessage())
                if value < 0:
                    raise jcollections._exc('java.lang.IllegalArgumentException', 'URLDecoder: Illegal hex characters in escape (%) pattern - negative value')
                data.append(value & 0xff)
                index += 3
                if index < length:
                    character = text[index]
            if index < length and character == '%':
                raise jcollections._exc('java.lang.IllegalArgumentException', 'URLDecoder: Incomplete trailing escape (%) pattern')
            output.append(bytes(data).decode(codec, 'replace'))
        return ''.join(output)


@java_class('java.net.IDN')
class IDN(JavaObject):
    ALLOW_UNASSIGNED = 1
    USE_STD3_ASCII_RULES = 2

    @staticmethod
    def toASCII(text, flags=0):
        labels = []
        for label in str(text).replace('。', '.').replace('．', '.').replace('｡', '.').split('.'):
            if not label:
                labels.append(label)
                continue
            if all(ord(character) < 0x80 for character in label):
                ascii_label = label
            else:
                try:
                    ascii_label = label.encode('idna').decode('ascii')
                except UnicodeError as error:
                    raise jcollections._exc('java.lang.IllegalArgumentException', 'The input does not conform to the STD 3 ASCII rules' if flags & 2 else str(error))
            if flags & 2 and (not all(character.isalnum() or character == '-' for character in ascii_label) or ascii_label.startswith('-') or ascii_label.endswith('-')):
                raise jcollections._exc('java.lang.IllegalArgumentException', 'The input does not conform to the STD 3 ASCII rules')
            if len(ascii_label) > 63:
                raise jcollections._exc('java.lang.IllegalArgumentException', 'The label in the input is too long')
            labels.append(ascii_label)
        return '.'.join(labels)

    @staticmethod
    def toUnicode(text, flags=0):
        labels = []
        for label in str(text).split('.'):
            if label.lower().startswith('xn--'):
                try:
                    labels.append(label.encode('ascii').decode('idna'))
                    continue
                except UnicodeError:
                    pass
            labels.append(label)
        return '.'.join(labels)
