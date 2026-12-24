import ipaddress

from onegram.emulation.java_net_uri import IDN

USERNAME_ENCODE_SET = ' "\':;<=>@[]^`{}|/\\?#'
PASSWORD_ENCODE_SET = ' "\':;<=>@[]^`{}|/\\?#'
PATH_SEGMENT_ENCODE_SET = ' "<>^`{}|/\\?#'
QUERY_ENCODE_SET = ' "\'<>#'
QUERY_COMPONENT_ENCODE_SET = ' "\'<>#&='
FRAGMENT_ENCODE_SET = ''
_HEX = '0123456789ABCDEF'
_WHITESPACE = '\t\n\f\r '

SUCCESS = 'SUCCESS'
MISSING_SCHEME = 'MISSING_SCHEME'
UNSUPPORTED_SCHEME = 'UNSUPPORTED_SCHEME'
INVALID_PORT = 'INVALID_PORT'
INVALID_HOST = 'INVALID_HOST'


def default_port(scheme):
    if scheme == 'http':
        return 80
    if scheme == 'https':
        return 443
    return -1


def _code_points(text, start, end):
    index = start
    while index < end:
        code = ord(text[index])
        if 0xd800 <= code <= 0xdbff and index + 1 < end and 0xdc00 <= ord(text[index + 1]) <= 0xdfff:
            yield index, 0x10000 + ((code - 0xd800) << 10) + (ord(text[index + 1]) - 0xdc00), 2
            index += 2
        else:
            yield index, code, 1
            index += 1


def canonicalize(text, start, end, encode_set, already_encoded, query):
    output = []
    for index, code, width in _code_points(text, start, end):
        character = text[index:index + width]
        if already_encoded and character in '\t\n\f\r':
            continue
        if query and character == '+':
            output.append('+' if already_encoded else '%2B')
        elif code < 0x20 or code >= 0x7f or (code < 0x10000 and character in encode_set) or (character == '%' and not already_encoded):
            for byte in chr(code).encode('utf-8', 'surrogatepass'):
                output.append('%' + _HEX[byte >> 4] + _HEX[byte & 0xf])
        else:
            output.append(character)
    return ''.join(output)


def percent_decode(text, start, end, plus_is_space):
    data = bytearray()
    index = start
    while index < end:
        code = ord(text[index])
        width = 2 if 0xd800 <= code <= 0xdbff and index + 1 < end and 0xdc00 <= ord(text[index + 1]) <= 0xdfff else 1
        character = text[index:index + width]
        if character == '%' and index + 2 < end:
            high = _hex_value(text, index + 1)
            low = _hex_value(text, index + 2)
            if high is not None and low is not None:
                data.append((high << 4) + low)
                index += 3
                continue
        elif character == '+' and plus_is_space:
            data.append(0x20)
            index += 1
            continue
        data += character.encode('utf-16-le', 'surrogatepass').decode('utf-16-le', 'surrogatepass').encode('utf-8', 'surrogatepass')
        index += width
    return data.decode('utf-8', 'replace')


def _hex_value(text, index):
    if index >= len(text):
        return None
    value = text[index]
    if '0' <= value <= '9':
        return ord(value) - 48
    if 'a' <= value <= 'f':
        return ord(value) - 87
    if 'A' <= value <= 'F':
        return ord(value) - 55
    return None


def _delimiter_offset(text, start, end, delimiters):
    for index in range(start, end):
        if text[index] in delimiters:
            return index
    return end


def _skip_leading(text, start, end):
    for index in range(start, end):
        if text[index] not in _WHITESPACE:
            return index
    return end


def _skip_trailing(text, start, end):
    for index in range(end - 1, start - 1, -1):
        if text[index] not in _WHITESPACE:
            return index + 1
    return start


def _scheme_delimiter(text, start, end):
    if end - start < 2:
        return -1
    first = text[start]
    if not (('a' <= first <= 'z') or ('A' <= first <= 'Z')):
        return -1
    for index in range(start + 1, end):
        character = text[index]
        if ('a' <= character <= 'z') or ('A' <= character <= 'Z') or ('0' <= character <= '9') or character in '+-.':
            continue
        if character == ':':
            return index
        return -1
    return -1


def _slash_count(text, start, end):
    count = 0
    while start < end and text[start] in '\\/':
        count += 1
        start += 1
    return count


def _port_colon(text, start, end):
    index = start
    while index < end:
        character = text[index]
        if character == '[':
            index += 1
            while index < end and text[index] != ']':
                index += 1
        elif character == ':':
            return index
        index += 1
    return end


def _canonicalize_host(text, start, end):
    decoded = percent_decode(text, start, end, False)
    if decoded.startswith('[') and decoded.endswith(']'):
        try:
            address = ipaddress.IPv6Address(decoded[1:-1])
        except ValueError:
            return None
        if '%' in decoded:
            return None
        return address.compressed
    return _domain_to_ascii(decoded)


def _domain_to_ascii(text):
    try:
        result = IDN.toASCII(text).lower()
    except Exception:
        return None
    if not result:
        return None
    for character in result:
        if character <= '\x1f' or character >= '\x7f' or character in ' #%/:?@[\\]':
            return None
    return result


def _parse_port(text, start, end):
    value = canonicalize(text, start, end, '', False, False)
    digits = value[1:] if value[:1] in '+-' and len(value) > 1 else value
    if not digits or not all('0' <= character <= '9' for character in digits):
        return -1
    number = int(value)
    if number > 0x7fffffff or number < -0x80000000:
        return -1
    return number if 0 < number <= 65535 else -1


def _is_dot(segment):
    return segment == '.' or segment.lower() == '%2e'


def _is_dot_dot(segment):
    lowered = segment.lower()
    return segment == '..' or lowered in ('%2e.', '.%2e', '%2e%2e')


class HttpUrl(object):
    def __init__(self, scheme, username, password, host, port, segments, query, fragment):
        self.scheme = scheme
        self.encoded_username = username
        self.encoded_password = password
        self.host = host
        self.port = port
        self.segments = segments
        self.encoded_query = query
        self.encoded_fragment = fragment

    @staticmethod
    def parse(text, base=None):
        builder = _Builder()
        result = builder.parse(base, text)
        return (result, builder.build()) if result == SUCCESS else (result, None)

    def is_https(self):
        return self.scheme == 'https'

    def encoded_path(self):
        return '/' + '/'.join(self.segments)

    def request_path(self):
        path = self.encoded_path()
        return path if self.encoded_query is None else path + '?' + self.encoded_query

    def host_header(self, include_default=False):
        host = '[' + self.host + ']' if ':' in self.host else self.host
        if include_default or self.port != default_port(self.scheme):
            return '%s:%d' % (host, self.port)
        return host

    def resolve(self, link):
        result, url = HttpUrl.parse(link, self)
        return url if result == SUCCESS else None

    def username(self):
        return percent_decode(self.encoded_username, 0, len(self.encoded_username), False)

    def password(self):
        return percent_decode(self.encoded_password, 0, len(self.encoded_password), False)

    def same_origin(self, other):
        return other is not None and self.scheme == other.scheme and self.host == other.host and self.port == other.port

    def __str__(self):
        parts = [self.scheme, '://']
        if self.encoded_username or self.encoded_password:
            parts.append(self.encoded_username)
            if self.encoded_password:
                parts.append(':')
                parts.append(self.encoded_password)
            parts.append('@')
        parts.append('[' + self.host + ']' if ':' in self.host else self.host)
        if self.port != default_port(self.scheme):
            parts.append(':%d' % self.port)
        parts.append(self.encoded_path())
        if self.encoded_query is not None:
            parts.append('?')
            parts.append(self.encoded_query)
        if self.encoded_fragment is not None:
            parts.append('#')
            parts.append(self.encoded_fragment)
        return ''.join(parts)


class _Builder(object):
    def __init__(self):
        self.scheme = None
        self.username = ''
        self.password = ''
        self.host = None
        self.port = -1
        self.segments = ['']
        self.query = None
        self.fragment = None

    def build(self):
        return HttpUrl(self.scheme, self.username, self.password, self.host, self.port if self.port != -1 else default_port(self.scheme),
                       list(self.segments), self.query, self.fragment)

    def parse(self, base, text):
        position = _skip_leading(text, 0, len(text))
        limit = _skip_trailing(text, position, len(text))
        delimiter = _scheme_delimiter(text, position, limit)
        if delimiter != -1:
            if text[position:position + 6].lower() == 'https:':
                self.scheme = 'https'
                position += 6
            elif text[position:position + 5].lower() == 'http:':
                self.scheme = 'http'
                position += 5
            else:
                return UNSUPPORTED_SCHEME
        elif base is not None:
            self.scheme = base.scheme
        else:
            return MISSING_SCHEME
        has_username = False
        has_password = False
        slashes = _slash_count(text, position, limit)
        if slashes >= 2 or base is None or base.scheme != self.scheme:
            position += slashes
            while True:
                component = _delimiter_offset(text, position, limit, '@/\\?#')
                character = text[component] if component != limit else None
                if character == '@':
                    if not has_password:
                        colon = _delimiter_offset(text, position, component, ':')
                        username = canonicalize(text, position, colon, USERNAME_ENCODE_SET, True, False)
                        self.username = self.username + '%40' + username if has_username else username
                        if colon != component:
                            has_password = True
                            self.password = canonicalize(text, colon + 1, component, PASSWORD_ENCODE_SET, True, False)
                        has_username = True
                    else:
                        self.password = self.password + '%40' + canonicalize(text, position, component, PASSWORD_ENCODE_SET, True, False)
                    position = component + 1
                    continue
                colon = _port_colon(text, position, component)
                if colon + 1 < component:
                    self.host = _canonicalize_host(text, position, colon)
                    self.port = _parse_port(text, colon + 1, component)
                    if self.port == -1:
                        return INVALID_PORT
                else:
                    self.host = _canonicalize_host(text, position, colon)
                    self.port = default_port(self.scheme)
                if self.host is None:
                    return INVALID_HOST
                position = component
                break
        else:
            self.username = base.encoded_username
            self.password = base.encoded_password
            self.host = base.host
            self.port = base.port
            self.segments = list(base.segments)
            if position == limit or text[position] == '#':
                self.query = base.encoded_query
        path_end = _delimiter_offset(text, position, limit, '?#')
        self._resolve_path(text, position, path_end)
        position = path_end
        if position < limit and text[position] == '?':
            query_end = _delimiter_offset(text, position, limit, '#')
            self.query = canonicalize(text, position + 1, query_end, QUERY_ENCODE_SET, True, True)
            position = query_end
        if position < limit and text[position] == '#':
            self.fragment = canonicalize(text, position + 1, limit, FRAGMENT_ENCODE_SET, True, False)
        return SUCCESS

    def _resolve_path(self, text, start, end):
        if start == end:
            return
        if text[start] in '/\\':
            self.segments = ['']
            start += 1
        else:
            self.segments[-1] = ''
        index = start
        while index < end:
            segment_end = _delimiter_offset(text, index, end, '/\\')
            trailing = segment_end < end
            self._push(text, index, segment_end, trailing)
            index = segment_end + 1 if trailing else segment_end

    def _push(self, text, start, end, trailing):
        segment = canonicalize(text, start, end, PATH_SEGMENT_ENCODE_SET, True, False)
        if _is_dot(segment):
            return
        if _is_dot_dot(segment):
            self._pop()
            return
        if not self.segments[-1]:
            self.segments[-1] = segment
        else:
            self.segments.append(segment)
        if trailing:
            self.segments.append('')

    def _pop(self):
        removed = self.segments.pop()
        if not removed and self.segments:
            self.segments[-1] = ''
        else:
            self.segments.append('')
