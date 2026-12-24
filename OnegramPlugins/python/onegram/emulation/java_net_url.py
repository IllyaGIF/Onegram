import os
import threading
import time

from onegram import jcollections, jvm, paths
from onegram.emulation import android_mime_data, java_io, java_net
from onegram.emulation.java_io import IOException
from onegram.emulation.java_lang_core import String
from onegram.emulation.java_net import InetAddress, MalformedURLException, Proxy, ProxySelector, UnknownServiceException
from onegram.jvm import JavaObject, java_class, java_interface

_WEEKDAYS = ('Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun')
_MONTHS = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec')


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _last_index(text, character, start=None):
    if start is None:
        return text.rfind(character)
    if start < 0:
        return -1
    return text.rfind(character, 0, start + 1)


def _parse_int(text):
    return jvm.require_class('java.lang.Integer')._python_class.parseInt(text)


def http_date(milliseconds):
    moment = time.gmtime(milliseconds / 1000.0)
    return '%s, %02d %s %04d %02d:%02d:%02d GMT' % (_WEEKDAYS[moment.tm_wday], moment.tm_mday, _MONTHS[moment.tm_mon - 1], moment.tm_year,
                                                    moment.tm_hour, moment.tm_min, moment.tm_sec)


def parse_util_decode(text):
    if not text or '%' not in text:
        return text
    output = []
    index = 0
    length = len(text)
    while index < length:
        if text[index] != '%':
            output.append(text[index])
            index += 1
            continue
        data = bytearray()
        while index < length and text[index] == '%':
            if index + 3 > length:
                raise _exc('java.lang.StringIndexOutOfBoundsException', 'index=%d length=%d' % (index + 2, length))
            try:
                data.append(int(text[index + 1:index + 3], 16))
            except ValueError:
                raise _exc('java.lang.IllegalArgumentException')
            index += 3
        try:
            output.append(data.decode('utf-8'))
        except UnicodeDecodeError:
            raise _exc('java.lang.IllegalArgumentException', 'Error decoding percent encoded characters')
    return ''.join(output)


_ENCODED_IN_PATH = frozenset('=;?/# <>%"{}|\\^[]`' + ''.join(chr(code) for code in range(32)) + '\x7f')


def parse_util_encode_path(path):
    output = []
    for character in path:
        code = ord(character)
        if character == '/':
            output.append('/')
        elif code <= 0x7f:
            if ('a' <= character <= 'z') or ('A' <= character <= 'Z') or ('0' <= character <= '9'):
                output.append(character)
            elif character in _ENCODED_IN_PATH:
                output.append('%%%02x' % code)
            else:
                output.append(character)
        else:
            for byte in character.encode('utf-8', 'surrogatepass'):
                output.append('%%%02x' % byte)
    return ''.join(output)


def _valid_protocol(protocol):
    if not protocol or not protocol[0].isascii() or not protocol[0].isalpha():
        return False
    return all(character.isascii() and (character.isalnum() or character in '.+-') for character in protocol)


def _ipv6_literal(text):
    literal, _scope = InetAddress._literal(text)
    return literal is not None and len(literal) == 16 and ':' in text


@java_interface('java.net.URLStreamHandlerFactory')
class URLStreamHandlerFactory(JavaObject):
    pass


@java_class('java.net.URLStreamHandler')
class URLStreamHandler(JavaObject):
    def __init__(self, *arguments):
        pass

    def openConnection(self, url, *proxy):
        if proxy:
            raise _exc('java.lang.UnsupportedOperationException', 'Method not implemented.')
        raise _exc('java.lang.AbstractMethodError', type(self).__name__ + '.openConnection')

    def parseURL(self, url, spec, start, limit):
        start = int(start)
        limit = int(limit)
        protocol = url.getProtocol()
        authority = url.getAuthority()
        user_info = url.getUserInfo()
        host = url.getHost()
        port = url.getPort()
        path = url.getPath()
        query = url.getQuery()
        ref = url.getRef()
        relative = False
        query_only = False
        if start < limit:
            query_start = spec.find('?')
            query_only = query_start == start
            if query_start != -1 and query_start < limit:
                query = spec[query_start + 1:limit]
                if limit > query_start:
                    limit = query_start
                spec = spec[:query_start]
        index = 0
        unc = start <= limit - 4 and spec[start:start + 4] == '////'
        if not unc and start <= limit - 2 and spec[start:start + 2] == '//':
            start += 2
            index = start
            while index < limit and spec[index] not in '/\\?#':
                index += 1
            host = authority = spec[start:index]
            at = authority.find('@')
            if at != -1:
                if at != authority.rfind('@'):
                    user_info = None
                    host = None
                else:
                    user_info = authority[:at]
                    host = authority[at + 1:]
            else:
                user_info = None
            if host is not None:
                if host and host[0] == '[':
                    close = host.find(']')
                    if close > 2:
                        whole = host
                        host = whole[:close + 1]
                        if not _ipv6_literal(host[1:close]):
                            raise _exc('java.lang.IllegalArgumentException', 'Invalid host: ' + host)
                        port = -1
                        if len(whole) > close + 1:
                            if whole[close + 1] == ':':
                                close += 1
                                if len(whole) > close + 1:
                                    port = _parse_int(whole[close + 1:])
                            else:
                                raise _exc('java.lang.IllegalArgumentException', 'Invalid authority field: ' + authority)
                    else:
                        raise _exc('java.lang.IllegalArgumentException', 'Invalid authority field: ' + authority)
                else:
                    colon = host.find(':')
                    port = -1
                    if colon >= 0:
                        if len(host) > colon + 1:
                            first = host[colon + 1]
                            if '0' <= first <= '9':
                                port = _parse_int(host[colon + 1:])
                            else:
                                raise _exc('java.lang.IllegalArgumentException', 'invalid port: ' + host[colon + 1:])
                        host = host[:colon]
            else:
                host = ''
            if port < -1:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid port number :%d' % port)
            start = index
            if authority:
                path = ''
        if host is None:
            host = ''
        if start < limit:
            if spec[start] == '/':
                path = spec[start:limit]
            elif path:
                relative = True
                slash = path.rfind('/')
                separator = '/' if slash == -1 and authority is not None else ''
                path = path[:slash + 1] + separator + spec[start:limit]
            else:
                path = ('/' if authority is not None else '') + spec[start:limit]
        elif query_only and path is not None:
            slash = path.rfind('/')
            if slash < 0:
                slash = 0
            path = path[:slash] + '/'
        if path is None:
            path = ''
        if relative:
            path = _remove_dots(path)
        self.setURL(url, protocol, host, port, authority, user_info, path, query, ref)

    def getDefaultPort(self):
        return -1

    def equals(self, *arguments):
        if len(arguments) != 2:
            return JavaObject.equals(self, *arguments)
        first, second = arguments
        return jcollections.jequals(first.getRef(), second.getRef()) and self.sameFile(first, second)

    def hashCode(self, *arguments):
        if not arguments:
            return JavaObject.hashCode(self)
        url = arguments[0]
        value = 0
        if url.getProtocol() is not None:
            value += String.hashCode(url.getProtocol())
        if url.getHost() is not None:
            value += String.hashCode(url.getHost().lower())
        if url.getFile() is not None:
            value += String.hashCode(url.getFile())
        value += self.getDefaultPort() if url.getPort() == -1 else url.getPort()
        if url.getRef() is not None:
            value += String.hashCode(url.getRef())
        return jcollections._int32(value)

    def sameFile(self, first, second):
        left = first.getProtocol()
        right = second.getProtocol()
        if not (left is right or (left is not None and right is not None and left.lower() == right.lower())):
            return False
        if not jcollections.jequals(first.getFile(), second.getFile()):
            return False
        left_port = first.getPort() if first.getPort() != -1 else first._handler.getDefaultPort()
        right_port = second.getPort() if second.getPort() != -1 else second._handler.getDefaultPort()
        return left_port == right_port and self.hostsEqual(first, second)

    def getHostAddress(self, url):
        if url._host_address is not None:
            return url._host_address
        host = url.getHost()
        if not host:
            return None
        try:
            url._host_address = InetAddress.getByName(host)
        except java_net.UnknownHostException:
            return None
        return url._host_address

    def hostsEqual(self, first, second):
        if first.getHost() is not None and second.getHost() is not None:
            return first.getHost().lower() == second.getHost().lower()
        return first.getHost() is None and second.getHost() is None

    def toExternalForm(self, url):
        parts = [url.getProtocol(), ':']
        if url.getAuthority():
            parts.append('//')
            parts.append(url.getAuthority())
        if url.getPath() is not None:
            parts.append(url.getPath())
        if url.getQuery() is not None:
            parts.append('?')
            parts.append(url.getQuery())
        if url.getRef() is not None:
            parts.append('#')
            parts.append(url.getRef())
        return ''.join(parts)

    def setURL(self, url, protocol, host, port, *rest):
        if url._handler is not self:
            raise _exc('java.lang.SecurityException', 'handler for url different from this handler')
        if len(rest) == 5:
            authority, user_info, path, query, ref = rest
        else:
            file, ref = rest
            authority = None
            user_info = None
            if host:
                authority = host if port == -1 else '%s:%d' % (host, port)
                at = host.rfind('@')
                if at != -1:
                    user_info = host[:at]
                    host = host[at + 1:]
            path = None
            query = None
            if file is not None:
                question = file.rfind('?')
                if question != -1:
                    query = file[question + 1:]
                    path = file[:question]
                else:
                    path = file
        url._set(protocol, host, int(port), authority, user_info, path, query, ref)


def _remove_dots(path):
    while True:
        index = path.find('/./')
        if index < 0:
            break
        path = path[:index] + path[index + 2:]
    index = 0
    while True:
        index = path.find('/../', index)
        if index < 0:
            break
        limit = _last_index(path, '/', index - 1) if index > 0 else -1
        if index > 0 and limit >= 0 and path.find('/../', limit) != 0:
            path = path[:limit] + path[index + 3:]
            index = 0
        else:
            index += 3
    while path.endswith('/..'):
        index = path.find('/..')
        limit = _last_index(path, '/', index - 1)
        if limit >= 0:
            path = path[:limit + 1]
        else:
            break
    if path.startswith('./') and len(path) > 2:
        path = path[2:]
    if path.endswith('/.'):
        path = path[:-1]
    return path


_handlers = {}
_handlers_lock = threading.Lock()
_factory = [None]


def _builtin_handler(protocol):
    if protocol == 'file':
        return _FileHandler()
    if protocol == 'jar':
        return _JarHandler()
    if protocol == 'ftp':
        return _FtpHandler()
    if protocol in ('http', 'https'):
        from onegram.emulation import java_net_http
        return java_net_http.HttpHandler() if protocol == 'http' else java_net_http.HttpsHandler()
    return None


def _handler(protocol):
    with _handlers_lock:
        handler = _handlers.get(protocol)
    if handler is not None:
        return handler
    factory = _factory[0]
    if factory is not None:
        handler = factory.createURLStreamHandler(protocol)
    if handler is None:
        from onegram.emulation.java_lang_core import System
        packages = System.getProperty('java.protocol.handler.pkgs')
        for package in (packages or '').split('|'):
            package = package.strip()
            if not package:
                continue
            found = jvm.find_class(package + '.' + protocol + '.Handler')
            if found is not None:
                try:
                    handler = found.newInstance()
                    break
                except jvm.JavaException:
                    handler = None
    if handler is None:
        handler = _builtin_handler(protocol)
    if handler is not None:
        with _handlers_lock:
            handler = _handlers.setdefault(protocol, handler)
    return handler


@java_class('java.net.URL')
class URL(java_io.Serializable):
    def __init__(self, *arguments):
        self._init_fields()
        if len(arguments) == 1:
            self._parse(None, arguments[0], None)
        elif len(arguments) == 2:
            self._parse(arguments[0], arguments[1], None)
        elif len(arguments) == 3 and not isinstance(arguments[2], str):
            self._parse(arguments[0], arguments[1], arguments[2])
        else:
            self._from_parts(*arguments)

    def _init_fields(self):
        self._protocol = None
        self._host = None
        self._port = -1
        self._file = None
        self._query = None
        self._authority = None
        self._path = None
        self._user_info = None
        self._ref = None
        self._host_address = None
        self._handler = None
        self._hash = -1

    def _from_parts(self, protocol, host, *rest):
        if len(rest) == 1:
            port, file, handler = -1, rest[0], None
        else:
            port, file = int(rest[0]), rest[1]
            handler = rest[2] if len(rest) > 2 else None
        if protocol is None:
            raise _exc('java.lang.NullPointerException')
        protocol = protocol.lower()
        self._protocol = protocol
        if host is not None:
            if ':' in host and not host.startswith('['):
                host = '[' + host + ']'
            self._host = host
            if port < -1:
                raise MalformedURLException('Invalid port number :%d' % port)
            self._port = port
            self._authority = host if port == -1 else '%s:%d' % (host, port)
        hash_index = file.find('#')
        self._ref = None if hash_index < 0 else file[hash_index + 1:]
        file = file if hash_index < 0 else file[:hash_index]
        question = file.rfind('?')
        if question != -1:
            self._query = file[question + 1:]
            path = file[:question]
        else:
            path = file
        if path and path[0] != '/' and host:
            path = '/' + path
        self._path = path
        self._file = path if self._query is None else path + '?' + self._query
        if handler is None:
            handler = _handler(protocol)
            if handler is None:
                raise MalformedURLException('unknown protocol: ' + protocol)
        self._handler = handler

    def _parse(self, context, spec, handler):
        original = spec
        if spec is None:
            raise MalformedURLException('null')
        spec = str(spec)
        try:
            limit = len(spec)
            while limit > 0 and spec[limit - 1] <= ' ':
                limit -= 1
            start = 0
            while start < limit and spec[start] <= ' ':
                start += 1
            if spec[start:start + 4].lower() == 'url:':
                start += 4
            reference_only = start < len(spec) and spec[start] == '#'
            new_protocol = None
            if not reference_only:
                index = start
                while index < limit and spec[index] != '/':
                    if spec[index] == ':':
                        candidate = spec[start:index].lower()
                        if _valid_protocol(candidate):
                            new_protocol = candidate
                            start = index + 1
                        break
                    index += 1
            relative = False
            self._protocol = new_protocol
            if context is not None and (new_protocol is None or new_protocol.lower() == context._protocol.lower()):
                if handler is None:
                    handler = context._handler
                if context._path is not None and context._path.startswith('/'):
                    new_protocol = None
                if new_protocol is None:
                    self._protocol = context._protocol
                    self._authority = context._authority
                    self._user_info = context._user_info
                    self._host = context._host
                    self._port = context._port
                    self._file = context._file
                    self._path = context._path
                    relative = True
            if self._protocol is None:
                raise MalformedURLException('no protocol: ' + original)
            if handler is None:
                handler = _handler(self._protocol)
                if handler is None:
                    raise MalformedURLException('unknown protocol: ' + self._protocol)
            self._handler = handler
            index = spec.find('#', start)
            if index >= 0:
                self._ref = spec[index + 1:limit]
                limit = index
            if relative and start == limit:
                self._query = context._query
                if self._ref is None:
                    self._ref = context._ref
            handler.parseURL(self, spec, start, limit)
        except MalformedURLException:
            raise
        except jvm.JavaException as error:
            failure = MalformedURLException(error.getMessage())
            failure.initCause(error)
            raise failure

    def _set(self, protocol, host, port, authority, user_info, path, query, ref):
        self._protocol = protocol
        self._host = host
        self._port = port
        self._file = path if query is None else path + '?' + query
        self._user_info = user_info
        self._path = path
        self._ref = ref
        self._host_address = None
        self._hash = -1
        self._query = query
        self._authority = authority

    @staticmethod
    def setURLStreamHandlerFactory(factory):
        with _handlers_lock:
            if _factory[0] is not None:
                raise _exc('java.lang.Error', 'factory already defined')
            _handlers.clear()
            _factory[0] = factory

    def getQuery(self):
        return self._query

    def getPath(self):
        return self._path

    def getUserInfo(self):
        return self._user_info

    def getAuthority(self):
        return self._authority

    def getPort(self):
        return self._port

    def getDefaultPort(self):
        return self._handler.getDefaultPort()

    def getProtocol(self):
        return self._protocol

    def getHost(self):
        return self._host

    def getFile(self):
        return self._file

    def getRef(self):
        return self._ref

    def equals(self, other):
        return isinstance(other, URL) and bool(self._handler.equals(self, other))

    def hashCode(self):
        if self._hash == -1:
            self._hash = self._handler.hashCode(self)
        return self._hash

    def sameFile(self, other):
        return self._handler.sameFile(self, other)

    def toString(self):
        return self.toExternalForm()

    def toExternalForm(self):
        return self._handler.toExternalForm(self)

    def toURI(self):
        from onegram.emulation.java_net_uri import URI
        return URI(self.toString())

    def openConnection(self, *proxy):
        if not proxy:
            return self._handler.openConnection(self)
        if proxy[0] is None:
            raise _exc('java.lang.IllegalArgumentException', 'proxy can not be null')
        return self._handler.openConnection(self, proxy[0])

    def openStream(self):
        return self.openConnection().getInputStream()

    def getContent(self, *classes):
        return self.openConnection().getContent(*classes)

    def __repr__(self):
        return 'URL(%r)' % self.toString()


@java_interface('java.net.FileNameMap')
class FileNameMap(JavaObject):
    pass


class _DefaultFileNameMap(FileNameMap):
    def getContentTypeFor(self, filename):
        if filename.endswith('/'):
            return android_mime_data.EXTENSION_TO_MIME.get('html')
        end = filename.rfind('#')
        if end < 0:
            end = len(filename)
        first = filename.rfind('.') + 1
        extension = ''
        if first > filename.rfind('/'):
            extension = filename[first:end]
        return android_mime_data.EXTENSION_TO_MIME.get(extension.lower()) if extension else None


jvm.register(_DefaultFileNameMap, 'java.net.URLConnection$DefaultFileNameMap')


@java_class('java.net.ContentHandler')
class ContentHandler(JavaObject):
    def getContent(self, connection, *classes):
        if not classes:
            raise _exc('java.lang.AbstractMethodError', 'java.net.ContentHandler.getContent')
        content = self.getContent(connection)
        for klass in jcollections._source_items(classes[0]):
            if klass.isInstance(content):
                return content
        return None


class _UnknownContentHandler(ContentHandler):
    def getContent(self, connection, *classes):
        if classes:
            return ContentHandler.getContent(self, connection, *classes)
        return connection.getInputStream()


jvm.register(_UnknownContentHandler, 'sun.net.www.content.UnknownContentHandler')


@java_interface('java.net.ContentHandlerFactory')
class ContentHandlerFactory(JavaObject):
    pass


_file_name_map = [None]
_content_factory = [None]
_content_handlers = {}
_defaults = {'interaction': False, 'caches': True}


def _strict_int(value, default):
    if value is None:
        return default
    try:
        return int(_parse_int(value))
    except jvm.JavaException:
        return default


def _strict_long(value, default):
    if value is None:
        return default
    try:
        return int(jvm.require_class('java.lang.Long')._python_class.parseLong(value))
    except jvm.JavaException:
        return default


@java_class('java.net.URLConnection')
class URLConnection(JavaObject):
    def __init__(self, url):
        self.url = url
        self.doInput = True
        self.doOutput = False
        self.allowUserInteraction = _defaults['interaction']
        self.useCaches = _defaults['caches']
        self.ifModifiedSince = 0
        self.connected = False
        self._connect_timeout = 0
        self._read_timeout = 0
        self._requests = None

    @staticmethod
    def getFileNameMap():
        if _file_name_map[0] is None:
            _file_name_map[0] = _DefaultFileNameMap()
        return _file_name_map[0]

    @staticmethod
    def setFileNameMap(value):
        _file_name_map[0] = value

    def connect(self):
        raise _exc('java.lang.AbstractMethodError', type(self).__name__ + '.connect')

    def setConnectTimeout(self, timeout):
        if int(timeout) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'timeout can not be negative')
        self._connect_timeout = int(timeout)

    def getConnectTimeout(self):
        return self._connect_timeout

    def setReadTimeout(self, timeout):
        if int(timeout) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'timeout can not be negative')
        self._read_timeout = int(timeout)

    def getReadTimeout(self):
        return self._read_timeout

    def getURL(self):
        return self.url

    def getContentLength(self):
        value = self.getContentLengthLong()
        return -1 if value > 0x7fffffff else value

    def getContentLengthLong(self):
        return self.getHeaderFieldLong('content-length', -1)

    def getContentType(self):
        return self.getHeaderField('content-type')

    def getContentEncoding(self):
        return self.getHeaderField('content-encoding')

    def getExpiration(self):
        return self.getHeaderFieldDate('expires', 0)

    def getDate(self):
        return self.getHeaderFieldDate('date', 0)

    def getLastModified(self):
        return self.getHeaderFieldDate('last-modified', 0)

    def getHeaderField(self, key):
        return None

    def getHeaderFields(self):
        return jcollections.UnmodifiableMap(jcollections.HashMap())

    def getHeaderFieldInt(self, name, default):
        return _strict_int(self.getHeaderField(name), int(default))

    def getHeaderFieldLong(self, name, default):
        return _strict_long(self.getHeaderField(name), int(default))

    def getHeaderFieldDate(self, name, default):
        value = self.getHeaderField(name)
        if value is None:
            return int(default)
        from onegram.emulation.java_util import Date
        try:
            return Date.parse(value)
        except jvm.JavaException:
            return int(default)

    def getHeaderFieldKey(self, index):
        return None

    def getContent(self, *classes):
        self.getInputStream()
        handler = self._content_handler()
        return handler.getContent(self, *classes)

    def _content_handler(self):
        content_type = _strip_offending(self.getContentType())
        factory = _content_factory[0]
        handler = _content_handlers.get(content_type)
        if handler is not None:
            return handler
        if factory is not None:
            handler = factory.createContentHandler(content_type)
        if handler is None:
            from onegram.emulation.java_lang_core import System
            packages = System.getProperty('java.content.handler.pkgs')
            name = _type_to_package(content_type)
            for package in (packages or '').split('|'):
                found = jvm.find_class(package.strip() + '.' + name) if package.strip() else None
                if found is not None:
                    handler = found.newInstance()
                    break
        if handler is None:
            handler = _UnknownContentHandler()
        _content_handlers[content_type] = handler
        return handler

    def getPermission(self):
        from onegram.emulation import java_security_legacy
        return java_security_legacy.AllPermission()

    def getInputStream(self):
        raise UnknownServiceException('protocol doesn\'t support input')

    def getOutputStream(self):
        raise UnknownServiceException('protocol doesn\'t support output')

    def toString(self):
        return type(self).__javaclass__.getName() + ':' + jcollections.jstr(self.url)

    def _check_unconnected(self):
        if self.connected:
            raise _exc('java.lang.IllegalStateException', 'Already connected')

    def setDoInput(self, value):
        self._check_unconnected()
        self.doInput = bool(value)

    def getDoInput(self):
        return self.doInput

    def setDoOutput(self, value):
        self._check_unconnected()
        self.doOutput = bool(value)

    def getDoOutput(self):
        return self.doOutput

    def setAllowUserInteraction(self, value):
        self._check_unconnected()
        self.allowUserInteraction = bool(value)

    def getAllowUserInteraction(self):
        return self.allowUserInteraction

    @staticmethod
    def setDefaultAllowUserInteraction(value):
        _defaults['interaction'] = bool(value)

    @staticmethod
    def getDefaultAllowUserInteraction():
        return _defaults['interaction']

    def setUseCaches(self, value):
        self._check_unconnected()
        self.useCaches = bool(value)

    def getUseCaches(self):
        return self.useCaches

    def setIfModifiedSince(self, value):
        self._check_unconnected()
        self.ifModifiedSince = int(value)

    def getIfModifiedSince(self):
        return self.ifModifiedSince

    def getDefaultUseCaches(self):
        return _defaults['caches']

    def setDefaultUseCaches(self, value):
        _defaults['caches'] = bool(value)

    def setRequestProperty(self, key, value):
        self._check_unconnected()
        if key is None:
            raise _exc('java.lang.NullPointerException', 'key is null')
        if self._requests is None:
            self._requests = MessageHeader()
        self._requests.set(key, value)

    def addRequestProperty(self, key, value):
        self._check_unconnected()
        if key is None:
            raise _exc('java.lang.NullPointerException', 'key is null')
        if self._requests is None:
            self._requests = MessageHeader()
        self._requests.add(key, value)

    def getRequestProperty(self, key):
        self._check_unconnected()
        return None if self._requests is None else self._requests.find_value(key)

    def getRequestProperties(self):
        self._check_unconnected()
        if self._requests is None:
            return jcollections.UnmodifiableMap(jcollections.HashMap())
        return self._requests.headers()

    @staticmethod
    def setDefaultRequestProperty(key, value):
        return None

    @staticmethod
    def getDefaultRequestProperty(key):
        return None

    @staticmethod
    def setContentHandlerFactory(factory):
        if _content_factory[0] is not None:
            raise _exc('java.lang.Error', 'factory already defined')
        _content_factory[0] = factory

    @staticmethod
    def guessContentTypeFromName(name):
        return URLConnection.getFileNameMap().getContentTypeFor(name)

    @staticmethod
    def guessContentTypeFromStream(stream):
        if not stream.markSupported():
            return None
        stream.mark(16)
        values = [stream.read() for _ in range(16)]
        stream.reset()
        return _guess_from_bytes(values, stream)


def _strip_offending(content_type):
    if content_type is None:
        return 'content/unknown'
    semicolon = content_type.find(';')
    if semicolon > 0:
        content_type = content_type[:semicolon]
    return content_type.strip()


def _type_to_package(content_type):
    content_type = content_type.lower()
    return ''.join(character if character.isalnum() or character == '.' else ('.' if character == '/' else '_') for character in content_type)


def _guess_from_bytes(values, stream):
    c = [None] + values
    if c[1] == 0xCA and c[2] == 0xFE and c[3] == 0xBA and c[4] == 0xBE:
        return 'application/java-vm'
    if c[1] == 0xAC and c[2] == 0xED:
        return 'application/x-java-serialized-object'
    letters = ''.join(chr(value) if 0 <= value < 128 else '\x00' for value in values)
    if c[1] == ord('<'):
        if c[2] == ord('!') or letters[1:5] in ('html', 'head', 'body', 'HTML', 'HEAD', 'BODY'):
            return 'text/html'
        if letters[1:6] == '?xml ':
            return 'application/xml'
    if c[1] == 0xef and c[2] == 0xbb and c[3] == 0xbf and letters[3:6] == '<?x':
        return 'application/xml'
    if c[1] == 0xfe and c[2] == 0xff and values[2:8] == [0, ord('<'), 0, ord('?'), 0, ord('x')]:
        return 'application/xml'
    if c[1] == 0xff and c[2] == 0xfe and values[2:8] == [ord('<'), 0, ord('?'), 0, ord('x'), 0]:
        return 'application/xml'
    if values[:4] == [0, 0, 0xfe, 0xff] and values[4:16] == [0, 0, 0, ord('<'), 0, 0, 0, ord('?'), 0, 0, 0, ord('x')]:
        return 'application/xml'
    if values[:4] == [0xff, 0xfe, 0, 0] and values[4:16] == [ord('<'), 0, 0, 0, ord('?'), 0, 0, 0, ord('x'), 0, 0, 0]:
        return 'application/xml'
    if letters[:4] == 'GIF8':
        return 'image/gif'
    if letters[:4] == '#def':
        return 'image/x-bitmap'
    if letters[:6] == '! XPM2':
        return 'image/x-pixmap'
    if values[:8] == [137, 80, 78, 71, 13, 10, 26, 10]:
        return 'image/png'
    if values[:3] == [0xFF, 0xD8, 0xFF]:
        if c[4] in (0xE0, 0xEE):
            return 'image/jpeg'
        if c[4] == 0xE1 and letters[6:10] == 'Exif' and c[11] == 0:
            return 'image/jpeg'
    if values[:4] in ([0x49, 0x49, 0x2a, 0x00], [0x4d, 0x4d, 0x00, 0x2a]):
        return 'image/tiff'
    if values[:8] == [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1] and _check_fpx(stream):
        return 'image/vnd.fpx'
    if values[:4] in ([0x2E, 0x73, 0x6E, 0x64], [0x64, 0x6E, 0x73, 0x2E]):
        return 'audio/basic'
    if letters[:4] == 'RIFF':
        return 'audio/x-wav'
    return None


def _skip_forward(stream, count):
    skipped = 0
    while skipped != count:
        each = stream.skip(count - skipped)
        if each <= 0:
            if stream.read() == -1:
                return skipped
            skipped += 1
        skipped += max(each, 0)
    return skipped


def _read_unsigned(stream, count):
    buffer = jvm.array_type('byte')(count)
    if stream.read(buffer, 0, count) < count:
        return None
    return [value & 0xff for value in buffer]


def _check_fpx(stream):
    stream.mark(0x100)
    position = _skip_forward(stream, 0x1C)
    if position < 0x1C:
        stream.reset()
        return False
    values = _read_unsigned(stream, 2)
    if values is None:
        stream.reset()
        return False
    order = values[0]
    position += 2
    values = _read_unsigned(stream, 2)
    if values is None:
        stream.reset()
        return False
    shift = values[0] + (values[1] << 8) if order == 0xFE else (values[0] << 8) + values[1]
    position += 2
    wanted = 0x30 - position
    if _skip_forward(stream, wanted) < wanted:
        stream.reset()
        return False
    values = _read_unsigned(stream, 4)
    if values is None:
        stream.reset()
        return False
    if order == 0xFE:
        start = values[0] + (values[1] << 8) + (values[2] << 16) + (values[3] << 24)
    else:
        start = (values[0] << 24) + (values[1] << 16) + (values[2] << 8) + values[3]
    start = jcollections._int32(start)
    stream.reset()
    wanted = 0x200 + jcollections._int32(1 << (shift & 31)) * start + 0x50
    if wanted < 0:
        return False
    stream.mark(jcollections._int32(wanted + 0x30))
    if _skip_forward(stream, wanted) < wanted:
        stream.reset()
        return False
    c = _read_unsigned(stream, 16)
    stream.reset()
    if c is None:
        return False
    tail = c[8:] == [0x85, 0x53, 0x00, 0xAA, 0x00, 0xA1, 0xF9, 0x5B]
    if order == 0xFE and c[0] == 0x00 and c[2:8] == [0x61, 0x56, 0x54, 0xC1, 0xCE, 0x11] and tail:
        return True
    return c[3] == 0x00 and c[1] == 0x61 and c[0] == 0x56 and c[5] == 0x54 and c[4] == 0xC1 and c[7] == 0xCE and c[6] == 0x11 and tail


class MessageHeader(object):
    def __init__(self):
        self.keys = []
        self.values = []

    def find_value(self, key):
        for index in range(len(self.keys) - 1, -1, -1):
            name = self.keys[index]
            if key is None:
                if name is None:
                    return self.values[index]
            elif name is not None and name.lower() == key.lower():
                return self.values[index]
        return None

    def key(self, index):
        return self.keys[index] if 0 <= index < len(self.keys) else None

    def value(self, index):
        return self.values[index] if 0 <= index < len(self.values) else None

    def add(self, key, value):
        self.keys.append(key)
        self.values.append(value)

    def prepend(self, key, value):
        self.keys.insert(0, key)
        self.values.insert(0, value)

    def set(self, key, value):
        for index in range(len(self.keys) - 1, -1, -1):
            name = self.keys[index]
            if (key is None and name is None) or (key is not None and name is not None and key.lower() == name.lower()):
                self.values[index] = value
                return
        self.add(key, value)

    def headers(self):
        result = jcollections.HashMap()
        for index in range(len(self.keys) - 1, -1, -1):
            values = result.get(self.keys[index])
            if values is None:
                values = jcollections.ArrayList()
                result.put(self.keys[index], values)
            values.add(self.values[index])
        for key in list(jcollections._source_items(result.keySet())):
            result.put(key, jcollections.UnmodifiableList(result.get(key)))
        return jcollections.UnmodifiableMap(result)


_HTTP_METHODS = ('GET', 'POST', 'HEAD', 'OPTIONS', 'PUT', 'DELETE', 'TRACE')
_follow_redirects = [True]


@java_class('java.net.HttpURLConnection')
class HttpURLConnection(URLConnection):
    HTTP_OK = 200
    HTTP_CREATED = 201
    HTTP_ACCEPTED = 202
    HTTP_NOT_AUTHORITATIVE = 203
    HTTP_NO_CONTENT = 204
    HTTP_RESET = 205
    HTTP_PARTIAL = 206
    HTTP_MULT_CHOICE = 300
    HTTP_MOVED_PERM = 301
    HTTP_MOVED_TEMP = 302
    HTTP_SEE_OTHER = 303
    HTTP_NOT_MODIFIED = 304
    HTTP_USE_PROXY = 305
    HTTP_BAD_REQUEST = 400
    HTTP_UNAUTHORIZED = 401
    HTTP_PAYMENT_REQUIRED = 402
    HTTP_FORBIDDEN = 403
    HTTP_NOT_FOUND = 404
    HTTP_BAD_METHOD = 405
    HTTP_NOT_ACCEPTABLE = 406
    HTTP_PROXY_AUTH = 407
    HTTP_CLIENT_TIMEOUT = 408
    HTTP_CONFLICT = 409
    HTTP_GONE = 410
    HTTP_LENGTH_REQUIRED = 411
    HTTP_PRECON_FAILED = 412
    HTTP_ENTITY_TOO_LARGE = 413
    HTTP_REQ_TOO_LONG = 414
    HTTP_UNSUPPORTED_TYPE = 415
    HTTP_SERVER_ERROR = 500
    HTTP_INTERNAL_ERROR = 500
    HTTP_NOT_IMPLEMENTED = 501
    HTTP_BAD_GATEWAY = 502
    HTTP_UNAVAILABLE = 503
    HTTP_GATEWAY_TIMEOUT = 504
    HTTP_VERSION = 505

    def __init__(self, url):
        URLConnection.__init__(self, url)
        self.method = 'GET'
        self.chunkLength = -1
        self.fixedContentLength = -1
        self.fixedContentLengthLong = -1
        self.responseCode = -1
        self.responseMessage = None
        self.instanceFollowRedirects = _follow_redirects[0]

    def getHeaderFieldKey(self, index):
        return None

    def setFixedLengthStreamingMode(self, length):
        if self.connected:
            raise _exc('java.lang.IllegalStateException', 'Already connected')
        if self.chunkLength != -1:
            raise _exc('java.lang.IllegalStateException', 'Chunked encoding streaming mode set')
        if int(length) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'invalid content length')
        self.fixedContentLength = int(length)
        self.fixedContentLengthLong = int(length)

    def setChunkedStreamingMode(self, length):
        if self.connected:
            raise _exc('java.lang.IllegalStateException', "Can't set streaming mode: already connected")
        if self.fixedContentLength != -1 or self.fixedContentLengthLong != -1:
            raise _exc('java.lang.IllegalStateException', 'Fixed length streaming mode set')
        self.chunkLength = 4096 if int(length) <= 0 else int(length)

    def getHeaderField(self, key):
        return None

    @staticmethod
    def setFollowRedirects(value):
        _follow_redirects[0] = bool(value)

    @staticmethod
    def getFollowRedirects():
        return _follow_redirects[0]

    def setInstanceFollowRedirects(self, value):
        self.instanceFollowRedirects = bool(value)

    def getInstanceFollowRedirects(self):
        return self.instanceFollowRedirects

    def setRequestMethod(self, method):
        if self.connected:
            raise java_net.ProtocolException("Can't reset method: already connected")
        if method in _HTTP_METHODS:
            self.method = method
            return
        raise java_net.ProtocolException('Invalid HTTP method: ' + jcollections.jstr(method))

    def getRequestMethod(self):
        return self.method

    def getResponseCode(self):
        if self.responseCode != -1:
            return self.responseCode
        failure = None
        try:
            self.getInputStream()
        except jvm.JavaException as error:
            failure = error
        line = self.getHeaderField(0)
        if line is None:
            if failure is not None:
                raise failure
            return -1
        if line.startswith('HTTP/1.'):
            code_position = line.find(' ')
            if code_position > 0:
                phrase_position = line.find(' ', code_position + 1)
                if 0 < phrase_position < len(line):
                    self.responseMessage = line[phrase_position + 1:]
                if phrase_position < 0:
                    phrase_position = len(line)
                try:
                    self.responseCode = _parse_int(line[code_position + 1:phrase_position])
                    return self.responseCode
                except jvm.JavaException:
                    pass
        return -1

    def getResponseMessage(self):
        self.getResponseCode()
        return self.responseMessage

    def getHeaderFieldDate(self, name, default):
        value = self.getHeaderField(name)
        if value is None:
            return int(default)
        if 'GMT' not in value:
            value += ' GMT'
        from onegram.emulation.java_util import Date
        try:
            return Date.parse(value)
        except jvm.JavaException:
            return int(default)

    def disconnect(self):
        raise _exc('java.lang.AbstractMethodError', 'java.net.HttpURLConnection.disconnect')

    def usingProxy(self):
        raise _exc('java.lang.AbstractMethodError', 'java.net.HttpURLConnection.usingProxy')

    def getPermission(self):
        from onegram.emulation import java_security_legacy
        port = self.url.getPort()
        port = self.url.getDefaultPort() if port < 0 else port
        return java_security_legacy.SocketPermission('%s:%d' % (self.url.getHost(), port), 'connect')

    def getErrorStream(self):
        return None


class _PropertiesConnection(URLConnection):
    def __init__(self, url):
        URLConnection.__init__(self, url)
        self._properties = MessageHeader()
        self._content_type = None

    def _initialize_headers(self):
        return None

    def getHeaderField(self, key):
        if isinstance(key, int):
            self._initialize_headers()
            return self._properties.value(key)
        self._initialize_headers()
        return self._properties.find_value(key)

    def getHeaderFieldKey(self, index):
        self._initialize_headers()
        return self._properties.key(int(index))

    def getHeaderFields(self):
        self._initialize_headers()
        return self._properties.headers()

    def setRequestProperty(self, key, value):
        if self.connected:
            raise _exc('java.lang.IllegalAccessError', 'Already connected')
        URLConnection.setRequestProperty(self, key, value)

    def getContentType(self):
        if self._content_type is None:
            self._content_type = self.getHeaderField('content-type')
        if self._content_type is None:
            guessed = None
            try:
                guessed = URLConnection.guessContentTypeFromStream(self.getInputStream())
            except IOException:
                guessed = None
            encoding = self._properties.find_value('content-encoding')
            if guessed is None:
                guessed = self._properties.find_value('content-type')
                if guessed is None:
                    guessed = 'text/html' if self.url.getFile().endswith('/') else URLConnection.guessContentTypeFromName(self.url.getFile())
            if guessed is None or (encoding is not None and encoding.lower() not in ('7bit', '8bit', 'binary')):
                guessed = 'content/unknown'
            self._content_type = guessed
        return self._content_type

    def getContentLength(self):
        try:
            self.getInputStream()
        except IOException:
            return -1
        value = self._properties.find_value('content-length')
        return _strict_int(value, -1)


class _FileHandler(URLStreamHandler):
    def parseURL(self, url, spec, start, limit):
        URLStreamHandler.parseURL(self, url, spec.replace(os.sep, '/'), start, limit)

    def openConnection(self, url, *proxy):
        host = url.getHost()
        if not host or host == '~' or host.lower() == 'localhost':
            from onegram.emulation.java_io import File
            return FileURLConnection(url, File(parse_util_decode(url.getPath())))
        try:
            redirected = URL('ftp', host, url.getFile() + ('' if url.getRef() is None else '#' + url.getRef()))
            connection = redirected.openConnection(*proxy)
        except IOException:
            connection = None
        if connection is None:
            raise IOException('Unable to connect to: ' + url.toExternalForm())
        return connection

    def hostsEqual(self, first, second):
        left = first.getHost()
        right = second.getHost()
        if left and left.lower() == 'localhost' and not right:
            return True
        if right and right.lower() == 'localhost' and not left:
            return True
        return URLStreamHandler.hostsEqual(self, first, second)


jvm.register(_FileHandler, 'sun.net.www.protocol.file.Handler')


@java_class('sun.net.www.protocol.file.FileURLConnection')
class FileURLConnection(_PropertiesConnection):
    def __init__(self, url, file):
        _PropertiesConnection.__init__(self, url)
        self._file_object = file
        self._stream = None
        self._files = None
        self._directory = False
        self._initialized = False
        self._exists = False
        self._length = 0
        self._modified = 0

    def connect(self):
        if self.connected:
            return
        filename = self._file_object.toString()
        self._directory = self._file_object.isDirectory()
        if self._directory:
            names = self._file_object.list()
            if names is None:
                raise java_io.FileNotFoundException(filename + ' exists, but is not accessible')
            self._files = [str(name) for name in names]
        else:
            self._stream = java_io.BufferedInputStream(java_io.FileInputStream(filename))
        self.connected = True

    def _initialize_headers(self):
        try:
            self.connect()
            self._exists = self._file_object.exists()
        except IOException:
            pass
        if not self._initialized or not self._exists:
            self._length = self._file_object.length()
            self._modified = self._file_object.lastModified()
            self._properties = MessageHeader()
            if not self._directory:
                content_type = URLConnection.getFileNameMap().getContentTypeFor(self._file_object.toString())
                if content_type is not None:
                    self._properties.add('content-type', content_type)
                self._properties.add('content-length', str(self._length))
                if self._modified:
                    self._properties.add('last-modified', http_date(self._modified))
            else:
                self._properties.add('content-type', 'text/plain')
            self._initialized = True

    def getContentLength(self):
        self._initialize_headers()
        return -1 if self._length > 0x7fffffff else self._length

    def getContentLengthLong(self):
        self._initialize_headers()
        return self._length

    def getLastModified(self):
        self._initialize_headers()
        return self._modified

    def getInputStream(self):
        self.connect()
        if self._stream is None:
            if self._directory:
                if self._files is None:
                    raise java_io.FileNotFoundException(self._file_object.toString())
                from onegram.emulation import java_text_collator
                ordered = sorted(self._files, key=java_text_collator.sort_key())
                text = ''.join(name + '\n' for name in ordered)
                self._stream = java_io.ByteArrayInputStream(text.encode('utf-8'))
            else:
                raise java_io.FileNotFoundException(self._file_object.toString())
        return self._stream

    def getPermission(self):
        from onegram.emulation import java_security_legacy
        return java_security_legacy.FilePermission(self._file_object.getPath(), 'read')


def _index_of_bang_slash(spec):
    index = len(spec)
    while True:
        index = _last_index(spec, '!', index)
        if index == -1:
            return -1
        if index != len(spec) - 1 and spec[index + 1] == '/':
            return index + 1
        index -= 1


def _canonize(file):
    while True:
        index = file.find('/../')
        if index < 0:
            break
        limit = _last_index(file, '/', index - 1)
        file = file[:limit] + file[index + 3:] if limit >= 0 else file[index + 3:]
    while True:
        index = file.find('/./')
        if index < 0:
            break
        file = file[:index] + file[index + 2:]
    while file.endswith('/..'):
        index = file.find('/..')
        limit = _last_index(file, '/', index - 1)
        file = file[:limit + 1] if limit >= 0 else file[:index]
    if file.endswith('/.'):
        file = file[:-1]
    return file


class _JarHandler(URLStreamHandler):
    def openConnection(self, url, *proxy):
        return JarURLConnectionImpl(url, self)

    def parseURL(self, url, spec, start, limit):
        start = int(start)
        limit = int(limit)
        file = None
        ref = None
        reference = spec.find('#', limit)
        reference_only = reference == start
        if reference > -1:
            ref = spec[reference + 1:]
            if reference_only:
                file = url.getFile()
        absolute = len(spec) >= 4 and spec[:4].lower() == 'jar:'
        spec = spec[start:limit]
        if absolute:
            index = _index_of_bang_slash(spec)
            if index == -1:
                raise _exc('java.lang.NullPointerException', 'no !/ in spec')
            try:
                URL(spec[:index - 1])
            except MalformedURLException as error:
                raise _exc('java.lang.NullPointerException', 'invalid url: %s (%s)' % (spec, error.toString()))
            file = spec
        elif not reference_only:
            context = url.getFile()
            if spec.startswith('/'):
                bang = _index_of_bang_slash(context)
                if bang == -1:
                    raise _exc('java.lang.NullPointerException', 'malformed context url:%s: no !/' % url.toString())
                context = context[:bang]
            if not context.endswith('/') and not spec.startswith('/'):
                slash = context.rfind('/')
                if slash == -1:
                    raise _exc('java.lang.NullPointerException', 'malformed context url:' + url.toString())
                context = context[:slash + 1]
            file = context + spec
            bang = _index_of_bang_slash(file)
            file = file[:bang] + _canonize(file[bang:])
        self.setURL(url, 'jar', '', -1, file, ref)

    def sameFile(self, first, second):
        if first.getProtocol() != 'jar' or second.getProtocol() != 'jar':
            return False
        left = first.getFile()
        right = second.getFile()
        left_separator = left.find('!/')
        right_separator = right.find('!/')
        if left_separator == -1 or right_separator == -1:
            return URLStreamHandler.sameFile(self, first, second)
        if left[left_separator + 2:] != right[right_separator + 2:]:
            return False
        try:
            left_url = URL(left[:left_separator])
            right_url = URL(right[:right_separator])
        except MalformedURLException:
            return URLStreamHandler.sameFile(self, first, second)
        return URLStreamHandler.sameFile(self, left_url, right_url)

    def hashCode(self, *arguments):
        if not arguments:
            return JavaObject.hashCode(self)
        url = arguments[0]
        value = String.hashCode(url.getProtocol()) if url.getProtocol() is not None else 0
        file = url.getFile()
        separator = file.find('!/')
        if separator == -1:
            return jcollections._int32(value + String.hashCode(file))
        outer = file[:separator]
        try:
            value += URL(outer).hashCode()
        except MalformedURLException:
            value += String.hashCode(outer)
        return jcollections._int32(value + String.hashCode(file[separator + 2:]))


jvm.register(_JarHandler, 'sun.net.www.protocol.jar.Handler')


@java_class('java.net.JarURLConnection')
class JarURLConnection(URLConnection):
    def __init__(self, url):
        URLConnection.__init__(self, url)
        spec = url.getFile()
        separator = spec.find('!/')
        if separator == -1:
            raise MalformedURLException('no !/ found in url spec:' + spec)
        self._jar_file_url = URL(spec[:separator])
        separator += 2
        self._entry_name = parse_util_decode(spec[separator:]) if separator != len(spec) else None
        self.jarFileURLConnection = None

    def getJarFileURL(self):
        return self._jar_file_url

    def getEntryName(self):
        return self._entry_name

    def getJarFile(self):
        raise _exc('java.lang.AbstractMethodError', 'java.net.JarURLConnection.getJarFile')

    def getManifest(self):
        return self.getJarFile().getManifest()

    def getJarEntry(self):
        return None if self._entry_name is None else self.getJarFile().getJarEntry(self._entry_name)

    def getAttributes(self):
        entry = self.getJarEntry()
        return None if entry is None else entry.getAttributes()

    def getMainAttributes(self):
        manifest = self.getManifest()
        return None if manifest is None else manifest.getMainAttributes()

    def getCertificates(self):
        entry = self.getJarEntry()
        return None if entry is None else entry.getCertificates()


_jar_cache = {}
_jar_cache_lock = threading.Lock()


def _open_jar(url, use_caches):
    from onegram.emulation.java_util_jar import JarFile
    key = url.toExternalForm()
    if use_caches:
        with _jar_cache_lock:
            cached = _jar_cache.get(key)
        if cached is not None and not cached._closed:
            return cached
    if url.getProtocol() == 'file' and (not url.getHost() or url.getHost().lower() == 'localhost'):
        jar = JarFile(parse_util_decode(url.getFile()))
    else:
        connection = url.openConnection()
        stream = connection.getInputStream()
        directory = paths.get('cache')
        os.makedirs(directory, exist_ok=True)
        import tempfile
        handle, target = tempfile.mkstemp(prefix='jar_cache', suffix='.tmp', dir=directory)
        try:
            with os.fdopen(handle, 'wb') as output:
                while True:
                    chunk = java_io._chunk(stream, 65536)
                    if chunk is None:
                        continue
                    if not chunk:
                        break
                    output.write(chunk)
        finally:
            stream.close()
        from onegram.emulation import java_zip
        jar = JarFile(target, True, java_zip.ZipFile.OPEN_READ | java_zip.ZipFile.OPEN_DELETE)
    if use_caches:
        with _jar_cache_lock:
            jar = _jar_cache.setdefault(key, jar)
    return jar


class _JarEntryStream(java_io.FilterInputStream):
    def __init__(self, stream, connection):
        java_io.FilterInputStream.__init__(self, stream)
        self._connection = connection

    def close(self):
        try:
            java_io.FilterInputStream.close(self)
        finally:
            if not self._connection.getUseCaches():
                self._connection._jar.close()


@java_class('sun.net.www.protocol.jar.JarURLConnection')
class JarURLConnectionImpl(JarURLConnection):
    def __init__(self, url, handler):
        JarURLConnection.__init__(self, url)
        self.jarFileURLConnection = self.getJarFileURL().openConnection()
        self._jar = None
        self._entry = None
        self._content_type = None

    def getJarFile(self):
        self.connect()
        return self._jar

    def getJarEntry(self):
        self.connect()
        return self._entry

    def connect(self):
        if self.connected:
            return
        self._jar = _open_jar(self.getJarFileURL(), self.getUseCaches())
        if self._entry_name is not None:
            self._entry = self._jar.getEntry(self._entry_name)
            if self._entry is None:
                try:
                    if not self.getUseCaches():
                        self._jar.close()
                except IOException:
                    pass
                raise java_io.FileNotFoundException('JAR entry %s not found in %s' % (self._entry_name, self._jar.getName()))
        self.connected = True

    def getInputStream(self):
        self.connect()
        if self._entry_name is None:
            raise IOException('no entry name specified')
        if self._entry is None:
            raise java_io.FileNotFoundException('JAR entry %s not found in %s' % (self._entry_name, self._jar.getName()))
        return _JarEntryStream(self._jar.getInputStream(self._entry), self)

    def getContentLength(self):
        value = self.getContentLengthLong()
        return -1 if value > 0x7fffffff else value

    def getContentLengthLong(self):
        try:
            self.connect()
            if self._entry is None:
                return self.jarFileURLConnection.getContentLengthLong()
            return self._entry.getSize()
        except IOException:
            return -1

    def getContent(self, *classes):
        self.connect()
        if self._entry_name is None:
            return self._jar
        return JarURLConnection.getContent(self, *classes)

    def getContentType(self):
        if self._content_type is None:
            if self._entry_name is None:
                self._content_type = 'x-java/jar'
            else:
                try:
                    self.connect()
                    stream = self._jar.getInputStream(self._entry)
                    self._content_type = URLConnection.guessContentTypeFromStream(java_io.BufferedInputStream(stream))
                    stream.close()
                except IOException:
                    self._content_type = None
            if self._content_type is None:
                self._content_type = URLConnection.guessContentTypeFromName(self._entry_name)
            if self._content_type is None:
                self._content_type = 'content/unknown'
        return self._content_type

    def getHeaderField(self, key):
        return self.jarFileURLConnection.getHeaderField(key)

    def setRequestProperty(self, key, value):
        self.jarFileURLConnection.setRequestProperty(key, value)

    def getRequestProperty(self, key):
        return self.jarFileURLConnection.getRequestProperty(key)

    def addRequestProperty(self, key, value):
        self.jarFileURLConnection.addRequestProperty(key, value)

    def getRequestProperties(self):
        return self.jarFileURLConnection.getRequestProperties()

    def setAllowUserInteraction(self, value):
        self.jarFileURLConnection.setAllowUserInteraction(value)

    def getAllowUserInteraction(self):
        return self.jarFileURLConnection.getAllowUserInteraction()

    def setUseCaches(self, value):
        self.jarFileURLConnection.setUseCaches(value)

    def getUseCaches(self):
        return self.jarFileURLConnection.getUseCaches()

    def setIfModifiedSince(self, value):
        self.jarFileURLConnection.setIfModifiedSince(value)

    def setDefaultUseCaches(self, value):
        self.jarFileURLConnection.setDefaultUseCaches(value)

    def getDefaultUseCaches(self):
        return self.jarFileURLConnection.getDefaultUseCaches()


class _FtpHandler(URLStreamHandler):
    def getDefaultPort(self):
        return 21

    def openConnection(self, url, *proxy):
        from onegram.emulation import java_net_ftp
        return java_net_ftp.FtpURLConnection(url, proxy[0] if proxy else None)

    def equals(self, *arguments):
        if len(arguments) != 2:
            return JavaObject.equals(self, *arguments)
        first, second = arguments
        return URLStreamHandler.equals(self, first, second) and jcollections.jequals(first.getUserInfo(), second.getUserInfo())


jvm.register(_FtpHandler, 'sun.net.www.protocol.ftp.Handler')


@java_class('java.net.ResponseCache')
class ResponseCache(JavaObject):
    _default = [None]

    @staticmethod
    def getDefault():
        return ResponseCache._default[0]

    @staticmethod
    def setDefault(cache):
        ResponseCache._default[0] = cache

    def get(self, uri, method, headers):
        raise _exc('java.lang.AbstractMethodError', 'java.net.ResponseCache.get')

    def put(self, uri, connection):
        raise _exc('java.lang.AbstractMethodError', 'java.net.ResponseCache.put')


@java_class('java.net.CacheRequest')
class CacheRequest(JavaObject):
    def getBody(self):
        raise _exc('java.lang.AbstractMethodError', 'java.net.CacheRequest.getBody')

    def abort(self):
        raise _exc('java.lang.AbstractMethodError', 'java.net.CacheRequest.abort')


@java_class('java.net.CacheResponse')
class CacheResponse(JavaObject):
    def getHeaders(self):
        raise _exc('java.lang.AbstractMethodError', 'java.net.CacheResponse.getHeaders')

    def getBody(self):
        raise _exc('java.lang.AbstractMethodError', 'java.net.CacheResponse.getBody')


@java_class('java.net.SecureCacheResponse')
class SecureCacheResponse(CacheResponse):
    def getCipherSuite(self):
        raise _exc('java.lang.AbstractMethodError', 'java.net.SecureCacheResponse.getCipherSuite')

    def getLocalCertificateChain(self):
        raise _exc('java.lang.AbstractMethodError', 'java.net.SecureCacheResponse.getLocalCertificateChain')

    def getServerCertificateChain(self):
        raise _exc('java.lang.AbstractMethodError', 'java.net.SecureCacheResponse.getServerCertificateChain')

    def getPeerPrincipal(self):
        chain = self.getServerCertificateChain()
        return chain.get(0).getSubjectX500Principal()

    def getLocalPrincipal(self):
        chain = self.getLocalCertificateChain()
        return None if chain is None else chain.get(0).getSubjectX500Principal()


def select_proxies(uri):
    selector = ProxySelector.getDefault()
    if selector is None:
        return [Proxy.NO_PROXY]
    proxies = list(jcollections._source_items(selector.select(uri)))
    return proxies or [Proxy.NO_PROXY]
