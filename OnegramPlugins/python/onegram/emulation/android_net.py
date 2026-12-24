import re

from onegram import jcollections, jvm
from onegram.emulation import java_lang
from onegram.emulation.android_os import Parcelable
from onegram.emulation.java_lang_core import Comparable, String, _parse_integer, compose, utf16
from onegram.emulation.java_util_abstract import AbstractList
from onegram.emulation.java_util_collections import Collections, RandomAccess
from onegram.jcollections import _exc, jhash, jstr
from onegram.jvm import JavaObject, java_class

_NOT_CACHED = object()
_NULL_TYPE_ID = 0
_STRING_TYPE_ID = 1
_OPAQUE_TYPE_ID = 2
_HIERARCHICAL_TYPE_ID = 3
_NOT_CALCULATED = -2
_NOT_FOUND = -1
_NOT_HIERARCHICAL = "This isn't a hierarchical URI."
_LOG = 'Uri'
_HEX_DIGITS = '0123456789ABCDEF'
_UNRESERVED = frozenset('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-!.~\'()*')
_INVALID_INPUT_CHARACTER = '\ufffd'
_MASKED_SCHEMES = ('tel', 'sip', 'sms', 'smsto', 'mailto', 'nfc')


def _abstract(name):
    return _exc('java.lang.AbstractMethodError', 'android.net.Uri.' + name)


def _encode(text, allow):
    if text is None:
        return None
    units = utf16(text)
    allowed = _UNRESERVED if allow is None else _UNRESERVED.union(utf16(allow))
    length = len(units)
    output = []
    current = 0
    while current < length:
        following = current
        while following < length and units[following] in allowed:
            following += 1
        if following == length:
            if current == 0:
                return text
            output.append(units[current:])
            return compose(''.join(output))
        if following > current:
            output.append(units[current:following])
        current = following
        following = current + 1
        while following < length and units[following] not in allowed:
            following += 1
        for octet in compose(units[current:following]).encode('utf-8', 'replace'):
            output.append('%' + _HEX_DIGITS[octet >> 4] + _HEX_DIGITS[octet & 0xf])
        current = following
    return compose(''.join(output)) if output else text


def _hex_value(character):
    if '0' <= character <= '9':
        return ord(character) - 48
    if 'a' <= character <= 'f':
        return ord(character) - 87
    if 'A' <= character <= 'F':
        return ord(character) - 55
    return -1


def _codec_decode(text, convert_plus):
    units = utf16(text)
    length = len(units)
    output = []
    pending = bytearray()

    def flush():
        if pending:
            output.append(bytes(pending).decode('utf-8', 'replace'))
            pending.clear()

    index = 0
    while index < length:
        character = units[index]
        index += 1
        if character == '+':
            flush()
            output.append(' ' if convert_plus else '+')
        elif character == '%':
            value = 0
            for _ in range(2):
                if index >= length:
                    flush()
                    output.append(_INVALID_INPUT_CHARACTER)
                    return compose(''.join(output))
                character = units[index]
                index += 1
                digit = _hex_value(character)
                if digit < 0:
                    flush()
                    output.append(_INVALID_INPUT_CHARACTER)
                    break
                value = (value * 0x10 + digit) & 0xff
            pending.append(value)
        else:
            flush()
            output.append(character)
    flush()
    return compose(''.join(output))


def _decode(text):
    if text is None:
        return None
    return _codec_decode(text, False)


@java_class('android.net.Uri')
class Uri(Comparable, Parcelable):
    EMPTY = None
    CREATOR = None

    def isHierarchical(self):
        raise _abstract('isHierarchical')

    def isOpaque(self):
        return not self.isHierarchical()

    def isRelative(self):
        raise _abstract('isRelative')

    def isAbsolute(self):
        return not self.isRelative()

    def getScheme(self):
        raise _abstract('getScheme')

    def getSchemeSpecificPart(self):
        raise _abstract('getSchemeSpecificPart')

    def getEncodedSchemeSpecificPart(self):
        raise _abstract('getEncodedSchemeSpecificPart')

    def getAuthority(self):
        raise _abstract('getAuthority')

    def getEncodedAuthority(self):
        raise _abstract('getEncodedAuthority')

    def getUserInfo(self):
        raise _abstract('getUserInfo')

    def getEncodedUserInfo(self):
        raise _abstract('getEncodedUserInfo')

    def getHost(self):
        raise _abstract('getHost')

    def getPort(self):
        raise _abstract('getPort')

    def getPath(self):
        raise _abstract('getPath')

    def getEncodedPath(self):
        raise _abstract('getEncodedPath')

    def getQuery(self):
        raise _abstract('getQuery')

    def getEncodedQuery(self):
        raise _abstract('getEncodedQuery')

    def getFragment(self):
        raise _abstract('getFragment')

    def getEncodedFragment(self):
        raise _abstract('getEncodedFragment')

    def getPathSegments(self):
        raise _abstract('getPathSegments')

    def getLastPathSegment(self):
        raise _abstract('getLastPathSegment')

    def buildUpon(self):
        raise _abstract('buildUpon')

    def toString(self):
        raise _abstract('toString')

    def equals(self, other):
        if not isinstance(other, Uri):
            return False
        return self.toString() == other.toString()

    def hashCode(self):
        return jhash(self.toString())

    def compareTo(self, other):
        if other is None:
            raise _exc('java.lang.NullPointerException')
        return String.compareTo(self.toString(), other.toString())

    def toSafeString(self):
        scheme = self.getScheme()
        ssp = self.getSchemeSpecificPart()
        if scheme is not None and any(String.equalsIgnoreCase(scheme, name) for name in _MASKED_SCHEMES):
            output = [scheme, ':']
            if ssp is not None:
                output.extend(character if character in '-@.' else 'x' for character in utf16(ssp))
            return ''.join(output)
        output = []
        if scheme is not None:
            output.append(scheme)
            output.append(':')
        host = self.getHost()
        port = self.getPort()
        path = self.getPath()
        authority = self.getAuthority()
        if authority is not None:
            output.append('//')
        if host is not None:
            output.append(host)
        if port != -1:
            output.append(':%d' % port)
        if authority is not None or path is not None:
            output.append('/...')
        return ''.join(output)

    def getQueryParameterNames(self):
        if self.isOpaque():
            raise _exc('java.lang.UnsupportedOperationException', _NOT_HIERARCHICAL)
        query = self.getEncodedQuery()
        if query is None:
            return Collections.emptySet()
        names = jcollections.LinkedHashSet()
        length = len(query)
        start = 0
        while True:
            following = query.find('&', start)
            end = length if following == -1 else following
            separator = query.find('=', start)
            if separator > end or separator == -1:
                separator = end
            names.add(_decode(query[start:separator]))
            start = end + 1
            if start >= length:
                return Collections.unmodifiableSet(names)

    def getQueryParameters(self, key):
        if self.isOpaque():
            raise _exc('java.lang.UnsupportedOperationException', _NOT_HIERARCHICAL)
        if key is None:
            raise _exc('java.lang.NullPointerException', 'key')
        query = self.getEncodedQuery()
        if query is None:
            return Collections.emptyList()
        from onegram.emulation.java_net_uri import URLEncoder
        encoded_key = URLEncoder.encode(key, 'UTF-8')
        values = jcollections.ArrayList()
        length = len(query)
        start = 0
        while True:
            ampersand = query.find('&', start)
            end = ampersand if ampersand != -1 else length
            separator = query.find('=', start)
            if separator > end or separator == -1:
                separator = end
            if separator - start == len(encoded_key) and query.startswith(encoded_key, start):
                values.add('' if separator == end else _decode(query[separator + 1:end]))
            if ampersand == -1:
                return Collections.unmodifiableList(values)
            start = ampersand + 1

    def getQueryParameter(self, key):
        if self.isOpaque():
            raise _exc('java.lang.UnsupportedOperationException', _NOT_HIERARCHICAL)
        if key is None:
            raise _exc('java.lang.NullPointerException', 'key')
        query = self.getEncodedQuery()
        if query is None:
            return None
        encoded_key = _encode(key, None)
        length = len(query)
        start = 0
        while True:
            ampersand = query.find('&', start)
            end = ampersand if ampersand != -1 else length
            separator = query.find('=', start)
            if separator > end or separator == -1:
                separator = end
            if separator - start == len(encoded_key) and query.startswith(encoded_key, start):
                if separator == end:
                    return ''
                return _codec_decode(query[separator + 1:end], True)
            if ampersand == -1:
                return None
            start = ampersand + 1

    def getBooleanQueryParameter(self, key, defaultValue):
        flag = self.getQueryParameter(key)
        if flag is None:
            return defaultValue
        flag = flag.lower()
        return flag != 'false' and flag != '0'

    def normalizeScheme(self):
        scheme = self.getScheme()
        if scheme is None:
            return self
        lower = scheme.lower()
        if scheme == lower:
            return self
        return self.buildUpon().scheme(lower).build()

    def describeContents(self):
        return 0

    @staticmethod
    def _write_uri(out, uri):
        if uri is None:
            out.writeInt(_NULL_TYPE_ID)
        else:
            uri.writeToParcel(out, 0)

    @staticmethod
    def parse(uriString):
        return _StringUri(uriString)

    @staticmethod
    def fromFile(file):
        if file is None:
            raise _exc('java.lang.NullPointerException', 'file')
        path = _PathPart._from_decoded(file.getAbsolutePath())
        return _HierarchicalUri('file', _Part.EMPTY, path, _Part.NULL, _Part.NULL)

    @staticmethod
    def fromParts(scheme, ssp, fragment):
        if scheme is None:
            raise _exc('java.lang.NullPointerException', 'scheme')
        if ssp is None:
            raise _exc('java.lang.NullPointerException', 'ssp')
        return _OpaqueUri(scheme, _Part._from_decoded(ssp), _Part._from_decoded(fragment))

    @staticmethod
    def withAppendedPath(baseUri, pathSegment):
        builder = baseUri.buildUpon()
        builder = builder.appendEncodedPath(pathSegment)
        return builder.build()

    @staticmethod
    def encode(s, allow=None):
        return _encode(s, allow)

    @staticmethod
    def decode(s):
        return _decode(s)


@java_class('android.net.Uri$AbstractHierarchicalUri')
class _AbstractHierarchicalUri(Uri):
    def __init__(self):
        self._user_info = None
        self._host = _NOT_CACHED
        self._port = _NOT_CALCULATED

    def getLastPathSegment(self):
        segments = self.getPathSegments()
        size = segments.size()
        if size == 0:
            return None
        return segments.get(size - 1)

    def _user_info_part(self):
        if self._user_info is None:
            self._user_info = _Part._from_encoded(self._parse_user_info())
        return self._user_info

    def getEncodedUserInfo(self):
        return self._user_info_part()._get_encoded()

    def _parse_user_info(self):
        authority = self.getEncodedAuthority()
        if authority is None:
            return None
        end = authority.rfind('@')
        return None if end == _NOT_FOUND else authority[:end]

    def getUserInfo(self):
        return self._user_info_part()._get_decoded()

    def getHost(self):
        if self._host is _NOT_CACHED:
            self._host = self._parse_host()
        return self._host

    def _parse_host(self):
        authority = self.getEncodedAuthority()
        if authority is None:
            return None
        user_info_separator = authority.rfind('@')
        port_separator = _find_port_separator(authority)
        if port_separator == _NOT_FOUND:
            return _decode(authority[user_info_separator + 1:])
        return _decode(authority[user_info_separator + 1:port_separator])

    def getPort(self):
        if self._port == _NOT_CALCULATED:
            self._port = self._parse_port()
        return self._port

    def _parse_port(self):
        authority = self.getEncodedAuthority()
        port_separator = _find_port_separator(authority)
        if port_separator == _NOT_FOUND:
            return -1
        port = _decode(authority[port_separator + 1:])
        try:
            return _parse_integer(port, 10, 32)
        except java_lang.NumberFormatException as error:
            from onegram.emulation.android_util import Log
            Log.w(_LOG, 'Error parsing port string.', error)
            return -1


def _find_port_separator(authority):
    if authority is None:
        return _NOT_FOUND
    index = len(authority) - 1
    while index >= 0:
        character = authority[index]
        if character == ':':
            return index
        if character < '0' or character > '9':
            return _NOT_FOUND
        index -= 1
    return _NOT_FOUND


@java_class('android.net.Uri$StringUri')
class _StringUri(_AbstractHierarchicalUri):
    def __init__(self, uri_string):
        if uri_string is None:
            raise _exc('java.lang.NullPointerException', 'uriString')
        _AbstractHierarchicalUri.__init__(self)
        self._uri_string = uri_string
        self._cached_ssi = _NOT_CALCULATED
        self._cached_fsi = _NOT_CALCULATED
        self._scheme = _NOT_CACHED
        self._ssp = None
        self._authority = None
        self._path = None
        self._query = None
        self._fragment = None

    def writeToParcel(self, parcel, flags):
        parcel.writeInt(_STRING_TYPE_ID)
        parcel.writeString8(self._uri_string)

    def _find_scheme_separator(self):
        if self._cached_ssi == _NOT_CALCULATED:
            self._cached_ssi = self._uri_string.find(':')
        return self._cached_ssi

    def _find_fragment_separator(self):
        if self._cached_fsi == _NOT_CALCULATED:
            self._cached_fsi = self._uri_string.find('#', max(self._find_scheme_separator(), 0))
        return self._cached_fsi

    def isHierarchical(self):
        ssi = self._find_scheme_separator()
        if ssi == _NOT_FOUND:
            return True
        if len(self._uri_string) == ssi + 1:
            return False
        return self._uri_string[ssi + 1] == '/'

    def isRelative(self):
        return self._find_scheme_separator() == _NOT_FOUND

    def getScheme(self):
        if self._scheme is _NOT_CACHED:
            self._scheme = self._parse_scheme()
        return self._scheme

    def _parse_scheme(self):
        ssi = self._find_scheme_separator()
        return None if ssi == _NOT_FOUND else self._uri_string[:ssi]

    def _ssp_part(self):
        if self._ssp is None:
            self._ssp = _Part._from_encoded(self._parse_ssp())
        return self._ssp

    def getEncodedSchemeSpecificPart(self):
        return self._ssp_part()._get_encoded()

    def getSchemeSpecificPart(self):
        return self._ssp_part()._get_decoded()

    def _parse_ssp(self):
        ssi = self._find_scheme_separator()
        fsi = self._find_fragment_separator()
        if fsi == _NOT_FOUND:
            return self._uri_string[ssi + 1:]
        return self._uri_string[ssi + 1:fsi]

    def _authority_part(self):
        if self._authority is None:
            self._authority = _Part._from_encoded(_parse_authority(self._uri_string, self._find_scheme_separator()))
        return self._authority

    def getEncodedAuthority(self):
        return self._authority_part()._get_encoded()

    def getAuthority(self):
        return self._authority_part()._get_decoded()

    def _path_part(self):
        if self._path is None:
            self._path = _PathPart._from_encoded(self._parse_path())
        return self._path

    def getPath(self):
        return self._path_part()._get_decoded()

    def getEncodedPath(self):
        return self._path_part()._get_encoded()

    def getPathSegments(self):
        return self._path_part()._get_path_segments()

    def _parse_path(self):
        text = self._uri_string
        ssi = self._find_scheme_separator()
        if ssi > -1 and (ssi + 1 == len(text) or text[ssi + 1] != '/'):
            return None
        return _parse_path(text, ssi)

    def _query_part(self):
        if self._query is None:
            self._query = _Part._from_encoded(self._parse_query())
        return self._query

    def getEncodedQuery(self):
        return self._query_part()._get_encoded()

    def _parse_query(self):
        qsi = self._uri_string.find('?', max(self._find_scheme_separator(), 0))
        if qsi == _NOT_FOUND:
            return None
        fsi = self._find_fragment_separator()
        if fsi == _NOT_FOUND:
            return self._uri_string[qsi + 1:]
        if fsi < qsi:
            return None
        return self._uri_string[qsi + 1:fsi]

    def getQuery(self):
        return self._query_part()._get_decoded()

    def _fragment_part(self):
        if self._fragment is None:
            self._fragment = _Part._from_encoded(self._parse_fragment())
        return self._fragment

    def getEncodedFragment(self):
        return self._fragment_part()._get_encoded()

    def _parse_fragment(self):
        fsi = self._find_fragment_separator()
        return None if fsi == _NOT_FOUND else self._uri_string[fsi + 1:]

    def getFragment(self):
        return self._fragment_part()._get_decoded()

    def toString(self):
        return self._uri_string

    def buildUpon(self):
        builder = UriBuilder().scheme(self.getScheme())
        if self.isHierarchical():
            builder._set_authority(self._authority_part())
            builder._set_path(self._path_part())
            builder._set_query(self._query_part())
        else:
            builder._set_opaque_part(self._ssp_part())
        return builder._set_fragment(self._fragment_part())


def _parse_authority(text, ssi):
    length = len(text)
    if length > ssi + 2 and text[ssi + 1] == '/' and text[ssi + 2] == '/':
        end = ssi + 3
        while end < length and text[end] not in '/\\?#':
            end += 1
        return text[ssi + 3:end]
    return None


def _parse_path(text, ssi):
    length = len(text)
    if length > ssi + 2 and text[ssi + 1] == '/' and text[ssi + 2] == '/':
        start = ssi + 3
        while start < length:
            character = text[start]
            if character == '?' or character == '#':
                return ''
            if character == '/' or character == '\\':
                break
            start += 1
    else:
        start = ssi + 1
    end = start
    while end < length and text[end] not in '?#':
        end += 1
    return text[start:end]


@java_class('android.net.Uri$OpaqueUri')
class _OpaqueUri(Uri):
    def __init__(self, scheme, ssp, fragment):
        self._scheme = scheme
        self._ssp = ssp
        self._fragment = _Part.NULL if fragment is None else fragment
        self._cached_string = _NOT_CACHED

    def isHierarchical(self):
        return False

    @staticmethod
    def _read_from(parcel):
        string_uri = _StringUri(parcel.readString8())
        return _OpaqueUri(string_uri._parse_scheme(), string_uri._ssp_part(), string_uri._fragment_part())

    def writeToParcel(self, parcel, flags):
        parcel.writeInt(_OPAQUE_TYPE_ID)
        parcel.writeString8(self.toString())

    def isRelative(self):
        return self._scheme is None

    def getScheme(self):
        return self._scheme

    def getEncodedSchemeSpecificPart(self):
        return self._ssp._get_encoded()

    def getSchemeSpecificPart(self):
        return self._ssp._get_decoded()

    def getAuthority(self):
        return None

    def getEncodedAuthority(self):
        return None

    def getPath(self):
        return None

    def getEncodedPath(self):
        return None

    def getQuery(self):
        return None

    def getEncodedQuery(self):
        return None

    def getFragment(self):
        return self._fragment._get_decoded()

    def getEncodedFragment(self):
        return self._fragment._get_encoded()

    def getPathSegments(self):
        return Collections.emptyList()

    def getLastPathSegment(self):
        return None

    def getUserInfo(self):
        return None

    def getEncodedUserInfo(self):
        return None

    def getHost(self):
        return None

    def getPort(self):
        return -1

    def toString(self):
        if self._cached_string is _NOT_CACHED:
            output = [jstr(self._scheme), ':', jstr(self.getEncodedSchemeSpecificPart())]
            if not self._fragment._is_empty():
                output.append('#')
                output.append(jstr(self._fragment._get_encoded()))
            self._cached_string = ''.join(output)
        return self._cached_string

    def buildUpon(self):
        builder = UriBuilder().scheme(self._scheme)
        builder._set_opaque_part(self._ssp)
        return builder._set_fragment(self._fragment)


@java_class('android.net.Uri$PathSegments')
class _PathSegments(AbstractList, RandomAccess):
    def __init__(self, segments, size, capacity):
        self._segments = segments
        self._size = size
        self._capacity = capacity

    def get(self, index):
        index = int(index)
        if index >= self._size:
            raise _exc('java.lang.IndexOutOfBoundsException')
        if self._segments is None:
            raise _exc('java.lang.NullPointerException')
        if index < 0:
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; index=%d' % (self._capacity, index))
        return self._segments[index]

    def size(self):
        return self._size


_PathSegments.EMPTY = _PathSegments(None, 0, 0)


@java_class('android.net.Uri$AbstractPart')
class _AbstractPart(JavaObject):
    def __init__(self, encoded, decoded):
        if encoded is not _NOT_CACHED:
            self._encoded = encoded
            self._decoded = _NOT_CACHED
        elif decoded is not _NOT_CACHED:
            self._encoded = _NOT_CACHED
            self._decoded = decoded
        else:
            raise _exc('java.lang.IllegalArgumentException', 'Neither encoded nor decoded')

    def _get_decoded(self):
        if self._decoded is _NOT_CACHED:
            self._decoded = _decode(self._encoded)
        return self._decoded


@java_class('android.net.Uri$Part')
class _Part(_AbstractPart):
    def _is_empty(self):
        return False

    def _get_encoded(self):
        if self._encoded is _NOT_CACHED:
            self._encoded = _encode(self._decoded, None)
        return self._encoded

    @staticmethod
    def _non_null(part):
        return _Part.NULL if part is None else part

    @staticmethod
    def _from_encoded(encoded):
        return _Part._from(encoded, _NOT_CACHED)

    @staticmethod
    def _from_decoded(decoded):
        return _Part._from(_NOT_CACHED, decoded)

    @staticmethod
    def _from(encoded, decoded):
        if encoded is None:
            return _Part.NULL
        if encoded == '':
            return _Part.EMPTY
        if decoded is None:
            return _Part.NULL
        if decoded == '':
            return _Part.EMPTY
        return _Part(encoded, decoded)


@java_class('android.net.Uri$Part$EmptyPart')
class _EmptyPart(_Part):
    def __init__(self, value):
        _Part.__init__(self, value, value)
        if value is not None and value != '':
            raise _exc('java.lang.IllegalArgumentException', 'Expected empty value, got: ' + value)

    def _is_empty(self):
        return True


_Part.NULL = _EmptyPart(None)
_Part.EMPTY = _EmptyPart('')


@java_class('android.net.Uri$PathPart')
class _PathPart(_AbstractPart):
    def __init__(self, encoded, decoded):
        _AbstractPart.__init__(self, encoded, decoded)
        self._path_segments = None

    def _get_encoded(self):
        if self._encoded is _NOT_CACHED:
            self._encoded = _encode(self._decoded, '/')
        return self._encoded

    def _get_path_segments(self):
        if self._path_segments is not None:
            return self._path_segments
        path = self._get_encoded()
        if path is None:
            self._path_segments = _PathSegments.EMPTY
            return self._path_segments
        segments = []
        capacity = 0
        previous = 0
        current = path.find('/', previous)
        while current > -1:
            if previous < current:
                capacity = _grown_capacity(capacity, len(segments))
                segments.append(_decode(path[previous:current]))
            previous = current + 1
            current = path.find('/', previous)
        if previous < len(path):
            capacity = _grown_capacity(capacity, len(segments))
            segments.append(_decode(path[previous:]))
        self._path_segments = _PathSegments(segments, len(segments), capacity) if segments else _PathSegments.EMPTY
        return self._path_segments

    @staticmethod
    def _append_encoded_segment(old_part, segment):
        if old_part is None:
            return _PathPart._from_encoded('/' + jstr(segment))
        old_path = old_part._get_encoded()
        if old_path is None:
            old_path = ''
        if not old_path:
            new_path = '/' + jstr(segment)
        elif old_path[-1] == '/':
            new_path = old_path + jstr(segment)
        else:
            new_path = old_path + '/' + jstr(segment)
        return _PathPart._from_encoded(new_path)

    @staticmethod
    def _append_decoded_segment(old_part, decoded):
        return _PathPart._append_encoded_segment(old_part, _encode(decoded, None))

    @staticmethod
    def _from_encoded(encoded):
        return _PathPart._from(encoded, _NOT_CACHED)

    @staticmethod
    def _from_decoded(decoded):
        return _PathPart._from(_NOT_CACHED, decoded)

    @staticmethod
    def _from(encoded, decoded):
        if encoded is None:
            return _PathPart.NULL
        if encoded == '':
            return _PathPart.EMPTY
        return _PathPart(encoded, decoded)

    @staticmethod
    def _make_absolute(old_part):
        encoded_cached = old_part._encoded is not _NOT_CACHED
        old_path = old_part._encoded if encoded_cached else old_part._decoded
        if old_path is None or old_path == '' or old_path.startswith('/'):
            return old_part
        new_encoded = '/' + old_part._encoded if encoded_cached else _NOT_CACHED
        new_decoded = '/' + old_part._decoded if old_part._decoded is not _NOT_CACHED else _NOT_CACHED
        return _PathPart(new_encoded, new_decoded)


def _grown_capacity(capacity, size):
    if capacity == 0:
        return 4
    if size + 1 == capacity:
        return capacity * 2
    return capacity


_PathPart.NULL = _PathPart(None, None)
_PathPart.EMPTY = _PathPart('', '')


@java_class('android.net.Uri$HierarchicalUri')
class _HierarchicalUri(_AbstractHierarchicalUri):
    def __init__(self, scheme, authority, path, query, fragment):
        _AbstractHierarchicalUri.__init__(self)
        self._scheme = scheme
        self._authority = _Part._non_null(authority)
        self._path = _PathPart.NULL if path is None else path
        self._query = _Part._non_null(query)
        self._fragment = _Part._non_null(fragment)
        self._ssp = None
        self._uri_string = _NOT_CACHED

    def isHierarchical(self):
        return True

    @staticmethod
    def _read_from(parcel):
        string_uri = _StringUri(parcel.readString8())
        return _HierarchicalUri(string_uri.getScheme(), string_uri._authority_part(), string_uri._path_part(), string_uri._query_part(),
                                string_uri._fragment_part())

    def writeToParcel(self, parcel, flags):
        parcel.writeInt(_HIERARCHICAL_TYPE_ID)
        parcel.writeString8(self.toString())

    def isRelative(self):
        return self._scheme is None

    def getScheme(self):
        return self._scheme

    def _ssp_part(self):
        if self._ssp is None:
            self._ssp = _Part._from_encoded(self._make_scheme_specific_part())
        return self._ssp

    def getEncodedSchemeSpecificPart(self):
        return self._ssp_part()._get_encoded()

    def getSchemeSpecificPart(self):
        return self._ssp_part()._get_decoded()

    def _make_scheme_specific_part(self):
        output = []
        self._append_ssp_to(output)
        return ''.join(output)

    def _append_ssp_to(self, output):
        encoded_authority = self._authority._get_encoded()
        if encoded_authority is not None:
            output.append('//')
            output.append(encoded_authority)
        encoded_path = self._path._get_encoded()
        if encoded_path is not None:
            output.append(encoded_path)
        if not self._query._is_empty():
            output.append('?')
            output.append(jstr(self._query._get_encoded()))

    def getAuthority(self):
        return self._authority._get_decoded()

    def getEncodedAuthority(self):
        return self._authority._get_encoded()

    def getEncodedPath(self):
        return self._path._get_encoded()

    def getPath(self):
        return self._path._get_decoded()

    def getQuery(self):
        return self._query._get_decoded()

    def getEncodedQuery(self):
        return self._query._get_encoded()

    def getFragment(self):
        return self._fragment._get_decoded()

    def getEncodedFragment(self):
        return self._fragment._get_encoded()

    def getPathSegments(self):
        return self._path._get_path_segments()

    def toString(self):
        if self._uri_string is _NOT_CACHED:
            self._uri_string = self._make_uri_string()
        return self._uri_string

    def _make_uri_string(self):
        output = []
        if self._scheme is not None:
            output.append(self._scheme)
            output.append(':')
        self._append_ssp_to(output)
        if not self._fragment._is_empty():
            output.append('#')
            output.append(jstr(self._fragment._get_encoded()))
        return ''.join(output)

    def buildUpon(self):
        builder = UriBuilder().scheme(self._scheme)
        builder._set_authority(self._authority)
        builder._set_path(self._path)
        builder._set_query(self._query)
        return builder._set_fragment(self._fragment)


class _UriCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        kind = source.readInt()
        if kind == _NULL_TYPE_ID:
            return None
        if kind == _STRING_TYPE_ID:
            return _StringUri(source.readString8())
        if kind == _OPAQUE_TYPE_ID:
            return _OpaqueUri._read_from(source)
        if kind == _HIERARCHICAL_TYPE_ID:
            return _HierarchicalUri._read_from(source)
        raise _exc('java.lang.IllegalArgumentException', 'Unknown URI type: ' + str(kind))

    def newArray(self, size):
        return jvm.array_type(Uri)(int(size))


Uri.CREATOR = jvm.register(_UriCreator, 'android.net.Uri$1')()
Uri.writeToParcel = jvm.StaticOrInstance(Uri._write_uri, Parcelable.__dict__['writeToParcel'], (2,))
Uri.EMPTY = _HierarchicalUri(None, _Part.NULL, _PathPart.EMPTY, _Part.NULL, _Part.NULL)


@java_class('android.net.Uri$Builder')
class UriBuilder(JavaObject):
    def __init__(self):
        self._scheme = None
        self._opaque_part = None
        self._authority = None
        self._path = None
        self._query = None
        self._fragment = None

    def scheme(self, scheme):
        self._scheme = None if scheme is None else scheme.replace('://', '')
        return self

    def _set_opaque_part(self, part):
        self._opaque_part = part
        return self

    def opaquePart(self, opaquePart):
        return self._set_opaque_part(_Part._from_decoded(opaquePart))

    def encodedOpaquePart(self, opaquePart):
        return self._set_opaque_part(_Part._from_encoded(opaquePart))

    def _set_authority(self, part):
        self._opaque_part = None
        self._authority = part
        return self

    def authority(self, authority):
        return self._set_authority(_Part._from_decoded(authority))

    def encodedAuthority(self, authority):
        return self._set_authority(_Part._from_encoded(authority))

    def _set_path(self, part):
        self._opaque_part = None
        self._path = part
        return self

    def path(self, path):
        return self._set_path(_PathPart._from_decoded(path))

    def encodedPath(self, path):
        return self._set_path(_PathPart._from_encoded(path))

    def appendPath(self, newSegment):
        return self._set_path(_PathPart._append_decoded_segment(self._path, newSegment))

    def appendEncodedPath(self, newSegment):
        return self._set_path(_PathPart._append_encoded_segment(self._path, newSegment))

    def _set_query(self, part):
        self._opaque_part = None
        self._query = part
        return self

    def query(self, query):
        return self._set_query(_Part._from_decoded(query))

    def encodedQuery(self, query):
        return self._set_query(_Part._from_encoded(query))

    def _set_fragment(self, part):
        self._fragment = part
        return self

    def fragment(self, fragment):
        return self._set_fragment(_Part._from_decoded(fragment))

    def encodedFragment(self, fragment):
        return self._set_fragment(_Part._from_encoded(fragment))

    def appendQueryParameter(self, key, value):
        self._opaque_part = None
        parameter = jstr(_encode(key, None)) + '=' + jstr(_encode(value, None))
        if self._query is None:
            self._query = _Part._from_encoded(parameter)
            return self
        old_query = self._query._get_encoded()
        if old_query is None or old_query == '':
            self._query = _Part._from_encoded(parameter)
        else:
            self._query = _Part._from_encoded(old_query + '&' + parameter)
        return self

    def clearQuery(self):
        return self._set_query(None)

    def build(self):
        if self._opaque_part is not None:
            if self._scheme is None:
                raise _exc('java.lang.UnsupportedOperationException', 'An opaque URI must have a scheme.')
            return _OpaqueUri(self._scheme, self._opaque_part, self._fragment)
        path = self._path
        if path is None or path is _PathPart.NULL:
            path = _PathPart.EMPTY
        elif self._has_scheme_or_authority():
            path = _PathPart._make_absolute(path)
        return _HierarchicalUri(self._scheme, self._authority, path, self._query, self._fragment)

    def _has_scheme_or_authority(self):
        return self._scheme is not None or (self._authority is not None and self._authority is not _Part.NULL)

    def toString(self):
        return self.build().toString()


Uri.Builder = UriBuilder


@java_class('android.net.ParseException')
class ParseException(java_lang.RuntimeException):
    java_name = 'android.net.ParseException'

    def __init__(self, response):
        java_lang.RuntimeException.__init__(self, response)
        self.response = response


_GOOD_IRI_CHAR = 'a-zA-Z0-9\u00a0-\ud7ff\uf900-\ufdcf\ufdf0-\uffef'
_ADDRESS_PATTERN = re.compile(
    r"(?:(http|https|file)\:\/\/)?"
    r"(?:([-A-Za-z0-9$_.+!*'(),;?&=]+(?:\:[-A-Za-z0-9$_.+!*'(),;?&=]+)?)@)?"
    r"([" + _GOOD_IRI_CHAR + r"%_-][" + _GOOD_IRI_CHAR + r"%_\.-]*|\[[0-9a-fA-F:\.]+\])?"
    r"(?:\:([0-9]*))?"
    r"(\/?[^#]*)?"
    r"[^\n\r\u0085\u2028\u2029]*",
    re.ASCII | re.IGNORECASE)


@java_class('android.net.WebAddress')
class WebAddress(JavaObject):
    def __init__(self, address):
        if address is None:
            raise _exc('java.lang.NullPointerException')
        self._scheme = ''
        self._host = ''
        self._port = -1
        self._path = '/'
        self._auth_info = ''
        match = _ADDRESS_PATTERN.fullmatch(address)
        if match is None:
            raise ParseException('Bad address')
        scheme, auth_info, host, port, path = match.groups()
        if scheme is not None:
            self._scheme = scheme.lower()
        if auth_info is not None:
            self._auth_info = auth_info
        if host is not None:
            self._host = host
        if port:
            try:
                self._port = _parse_integer(port, 10, 32)
            except java_lang.NumberFormatException:
                raise ParseException('Bad port')
        if path:
            self._path = path if path[0] == '/' else '/' + path
        if self._port == 443 and self._scheme == '':
            self._scheme = 'https'
        elif self._port == -1:
            self._port = 443 if self._scheme == 'https' else 80
        if self._scheme == '':
            self._scheme = 'http'

    def toString(self):
        port = ''
        if (self._port != 443 and self._scheme == 'https') or (self._port != 80 and self._scheme == 'http'):
            port = ':%d' % self._port
        auth_info = self._auth_info + '@' if self._auth_info else ''
        return self._scheme + '://' + auth_info + self._host + port + self._path

    def setScheme(self, scheme):
        self._scheme = scheme

    def getScheme(self):
        return self._scheme

    def setHost(self, host):
        self._host = host

    def getHost(self):
        return self._host

    def setPort(self, port):
        self._port = int(port)

    def getPort(self):
        return self._port

    def setPath(self, path):
        self._path = path

    def getPath(self):
        return self._path

    def setAuthInfo(self, authInfo):
        self._auth_info = authInfo

    def getAuthInfo(self):
        return self._auth_info


@java_class('android.net.ConnectivityManager')
class ConnectivityManager(JavaObject):
    TYPE_MOBILE = 0
    TYPE_WIFI = 1

    def getActiveNetworkInfo(self):
        return NetworkInfo()

    def getActiveNetwork(self):
        from onegram.emulation import telegram_core
        return Network() if telegram_core.network_available() else None

    def getNetworkCapabilities(self, network):
        from onegram.emulation import telegram_core
        if not isinstance(network, Network) or not telegram_core.network_available():
            return None
        return NetworkCapabilities()

    def isActiveNetworkMetered(self):
        return False


@java_class('android.net.Network')
class Network(JavaObject):
    pass


@java_class('android.net.NetworkCapabilities')
class NetworkCapabilities(JavaObject):
    TRANSPORT_CELLULAR = 0
    TRANSPORT_WIFI = 1
    TRANSPORT_BLUETOOTH = 2
    TRANSPORT_ETHERNET = 3
    TRANSPORT_VPN = 4
    NET_CAPABILITY_INTERNET = 12

    def hasTransport(self, transport):
        from onegram.emulation import telegram_core
        from onegram.native import native_views
        return int(transport) == self.TRANSPORT_WIFI and telegram_core.network_available() and native_views.wifi_connected()

    def hasCapability(self, capability):
        from onegram.emulation import telegram_core
        return int(capability) == self.NET_CAPABILITY_INTERNET and telegram_core.network_available()


@java_class('android.net.NetworkInfo')
class NetworkInfo(JavaObject):
    def isConnected(self):
        from onegram.emulation import telegram_core
        return telegram_core.network_available()

    def isConnectedOrConnecting(self):
        return self.isConnected()

    def isAvailable(self):
        return self.isConnected()

    def getType(self):
        return ConnectivityManager.TYPE_WIFI
