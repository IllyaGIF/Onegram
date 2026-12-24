import collections
import collections.abc
import email.utils
import ipaddress
import selectors
import socket
import threading
import time

from onegram import jcollections, jthreads, jvm
from onegram.emulation import android_util, java_io, java_lang, java_net, java_nio, javax_net_ssl
from onegram.emulation.java_io import IOException
from onegram.emulation.java_lang_core import AutoCloseable, Boolean, Integer, Long, Runnable, utf16
from onegram.emulation.java_net import InetAddress, InetSocketAddress
from onegram.emulation.java_net_uri import URI, URISyntaxException
from onegram.emulation.java_security import Principal
from onegram.emulation.java_util import ServiceConfigurationError
from onegram.emulation.java_util_collections import ConcurrentHashMap
from onegram.emulation.java_util_concurrent import Executor
from onegram.jcollections import _call, _exc
from onegram.jvm import JavaObject, java_class, java_interface

_TAG = 'com.sun.net.httpserver'
_CR = 13
_LF = 10
_MAX_CHUNK_HEADER_SIZE = 2050
_CHUNK_SIZE = 4096
_HEADER_KEY_SPECIALS = frozenset("!#$%&'*+-.^_`|~")
_LOWER = str.maketrans('ABCDEFGHIJKLMNOPQRSTUVWXYZ', 'abcdefghijklmnopqrstuvwxyz')
_REASONS = {
    100: ' Continue', 200: ' OK', 201: ' Created', 202: ' Accepted', 203: ' Non-Authoritative Information', 204: ' No Content',
    205: ' Reset Content', 206: ' Partial Content', 300: ' Multiple Choices', 301: ' Moved Permanently', 302: ' Temporary Redirect',
    303: ' See Other', 304: ' Not Modified', 305: ' Use Proxy', 400: ' Bad Request', 401: ' Unauthorized', 402: ' Payment Required',
    403: ' Forbidden', 404: ' Not Found', 405: ' Method Not Allowed', 406: ' Not Acceptable', 407: ' Proxy Authentication Required',
    408: ' Request Time-Out', 409: ' Conflict', 410: ' Gone', 411: ' Length Required', 412: ' Precondition Failed',
    413: ' Request Entity Too Large', 414: ' Request-URI Too Large', 415: ' Unsupported Media Type', 500: ' Internal Server Error',
    501: ' Not Implemented', 502: ' Bad Gateway', 503: ' Service Unavailable', 504: ' Gateway Timeout', 505: ' HTTP Version Not Supported',
}
_Status = javax_net_ssl.SSLEngineResult.Status
_Handshake = javax_net_ssl.SSLEngineResult.HandshakeStatus
_PACKET = 'packet'
_APPLICATION = 'application'
_WAKEUP = object()
_LISTENER = object()


def _reason(code):
    return _REASONS.get(code, ' ')


def _warn(message):
    android_util.Log.w(_TAG, message)


def _low_bytes(text):
    return bytes(ord(unit) & 0xff for unit in utf16(text))


def _latin1(text):
    return text.encode('latin-1', 'replace')


def _require(value, message=None):
    if value is None:
        raise _exc('java.lang.NullPointerException', message)
    return value


class _Config(object):
    def __init__(self):
        self.idle_interval = Long.getLong('sun.net.httpserver.idleInterval', 30)
        self.max_idle = Integer.getInteger('sun.net.httpserver.maxIdleConnections', 200)
        self.drain_amount = Long.getLong('sun.net.httpserver.drainAmount', 64 * 1024)
        self.max_request_headers = Integer.getInteger('sun.net.httpserver.maxReqHeaders', 200)
        self.no_delay = Boolean.getBoolean('sun.net.httpserver.nodelay')


def _normalize(key):
    _require(key)
    if not isinstance(key, str):
        raise _exc('java.lang.ClassCastException')
    if '\r' in key or '\n' in key:
        raise _exc('java.lang.IllegalArgumentException', 'illegal character in key')
    if not key:
        return key
    first = key[0]
    if 'a' <= first <= 'z':
        first = chr(ord(first) - 32)
    return first + key[1:].translate(_LOWER)


def _check_value(value):
    _require(value)
    length = len(value)
    index = 0
    while index < length:
        character = value[index]
        if character == '\r':
            if index >= length - 2:
                raise _exc('java.lang.IllegalArgumentException', 'Illegal CR found in header')
            if value[index + 1] != '\n':
                raise _exc('java.lang.IllegalArgumentException', 'Illegal char found after CR in header')
            if value[index + 2] not in ' \t':
                raise _exc('java.lang.IllegalArgumentException', 'No whitespace found after CRLF in header')
            index += 2
        elif character == '\n':
            raise _exc('java.lang.IllegalArgumentException', 'Illegal LF found in header')
        index += 1


def _check_all(values):
    _require(values)
    for value in jcollections._source_items(values):
        _check_value(value)
    return values


def _valid_header_key(token):
    if not token:
        return False
    for character in token:
        if not ('a' <= character <= 'z' or 'A' <= character <= 'Z' or '0' <= character <= '9') and character not in _HEADER_KEY_SPECIALS:
            return False
    return True


@java_class('com.sun.net.httpserver.Headers')
class Headers(jcollections._MapMethods, collections.abc.MutableMapping, JavaObject, metaclass=jcollections.JavaABCMeta):
    def __init__(self, *arguments):
        self._map = jcollections.HashMap()
        if arguments:
            source = _require(arguments[0])
            for key, values in jcollections._map_items(source):
                _require(key)
                self.put(key, jcollections.LinkedList(jcollections._source_items(_check_all(values))))

    @staticmethod
    def of(*arguments):
        if len(arguments) == 1 and jcollections.is_map(arguments[0]):
            return UnmodifiableHeaders(Headers(arguments[0]))
        if len(arguments) == 1 and not isinstance(arguments[0], str):
            arguments = tuple(jcollections._source_items(_require(arguments[0])))
        if not arguments:
            return UnmodifiableHeaders(Headers())
        if len(arguments) % 2:
            raise _exc('java.lang.IllegalArgumentException', 'wrong number, %d, of parameters' % len(arguments))
        headers = Headers()
        for index in range(0, len(arguments), 2):
            headers.add(arguments[index], arguments[index + 1])
        return UnmodifiableHeaders(headers)

    def _modification(self):
        return self._map._modification()

    def _iter_keys(self):
        return self._map._iter_keys()

    def _has(self, key):
        return isinstance(key, str) and self._map._has(_normalize(key))

    def _lookup(self, key):
        return self._map._lookup(_normalize(key))

    def _store(self, key, value):
        self._map._store(_normalize(key), value)

    def _delete(self, key):
        self._map._delete(_normalize(key))

    def __getitem__(self, key):
        value = self.get(key)
        if value is None and not self.containsKey(key):
            raise KeyError(key)
        return value

    def __setitem__(self, key, value):
        self.put(key, value)

    def __delitem__(self, key):
        if not self.containsKey(key):
            raise KeyError(key)
        self.remove(key)

    def __iter__(self):
        return iter(list(self._map._iter_keys()))

    def __len__(self):
        return len(self._map)

    def __contains__(self, key):
        return self.containsKey(key)

    def size(self):
        return self._map.size()

    def isEmpty(self):
        return self._map.isEmpty()

    def containsKey(self, key):
        _require(key)
        return isinstance(key, str) and self._map.containsKey(_normalize(key))

    def containsValue(self, value):
        return self._map.containsValue(value)

    def get(self, key, default=None):
        result = self._map.get(_normalize(key))
        return default if result is None else result

    def getFirst(self, key):
        values = self._map.get(_normalize(key))
        if values is None or values.size() == 0:
            return None
        return values.get(0)

    def put(self, key, value):
        _check_all(value)
        return self._map.put(_normalize(key), value)

    def add(self, key, value):
        _check_value(value)
        normalized = _normalize(key)
        values = self._map.get(normalized)
        if values is None:
            values = jcollections.LinkedList()
            self._map.put(normalized, values)
        values.add(value)

    def set(self, key, value):
        values = jcollections.LinkedList()
        values.add(value)
        self.put(key, values)

    def remove(self, key, *expected):
        if expected:
            return jcollections._MapMethods.remove(self, key, *expected)
        return self._map.remove(_normalize(key))

    def putAll(self, other):
        for key, value in jcollections._map_items(_require(other)):
            self.put(key, value)

    def clear(self):
        self._map.clear()

    def keySet(self):
        return self._map.keySet()

    def values(self):
        return self._map.values()

    def entrySet(self):
        return self._map.entrySet()

    def replaceAll(self, function):
        _require(function)
        for key in list(self._map._iter_keys()):
            value = _call(function, key, self._map._lookup(key), method='apply')
            self._map._store(key, _check_all(value))

    def equals(self, other):
        return self._map.equals(other)

    def hashCode(self):
        return self._map.hashCode()

    def toString(self):
        return type(self).__javaclass__.getSimpleName() + ' { ' + self._map.toString() + ' }'


@java_class('sun.net.httpserver.UnmodifiableHeaders')
class UnmodifiableHeaders(Headers):
    def __init__(self, headers):
        Headers.__init__(self)
        for key in list(headers._iter_keys()):
            self._map.put(key, jcollections.UnmodifiableList(headers._map.get(key)))
        self._view = jcollections.UnmodifiableMap(self._map)

    def _deny(self, *arguments):
        raise _exc('java.lang.UnsupportedOperationException', 'unsupported operation')

    put = add = set = remove = putAll = clear = replaceAll = _store = _delete = _deny
    putIfAbsent = compute = computeIfAbsent = computeIfPresent = merge = replace = _deny

    def keySet(self):
        return self._view.keySet()

    def values(self):
        return self._view.values()

    def entrySet(self):
        return self._view.entrySet()


@java_interface('com.sun.net.httpserver.HttpHandler')
class HttpHandler(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: callable(value) or hasattr(type(value), 'handle'))

    def handle(self, exchange):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.HttpHandler.handle')


def _handle(handler, exchange):
    _call(handler, exchange, method='handle')


class Request(JavaObject):
    def getRequestURI(self):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.Request.getRequestURI')

    def getRequestMethod(self):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.Request.getRequestMethod')

    def getRequestHeaders(self):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.Request.getRequestHeaders')

    def with_(self, name, values):
        _require(name)
        _require(values)
        headers = Headers()
        headers.putAll(self.getRequestHeaders())
        if not headers.containsKey(name):
            headers.put(name, values)
        return _DerivedRequest(self, Headers.of(headers))


class _DerivedRequest(Request):
    def __init__(self, origin, headers):
        self._origin = origin
        self._headers = headers

    def getRequestURI(self):
        return self._origin.getRequestURI()

    def getRequestMethod(self):
        return self._origin.getRequestMethod()

    def getRequestHeaders(self):
        return self._headers


setattr(Request, 'with', Request.with_)
jvm.register(Request, 'com.sun.net.httpserver.Request', True)
jvm.register(_DerivedRequest, 'com.sun.net.httpserver.Request$1')


@java_class('com.sun.net.httpserver.HttpExchange')
class HttpExchange(Request, AutoCloseable):
    def __init__(self, *arguments):
        pass

    def _abstract(self, name):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.HttpExchange.' + name)

    def getRequestHeaders(self):
        self._abstract('getRequestHeaders')

    def getResponseHeaders(self):
        self._abstract('getResponseHeaders')

    def getRequestURI(self):
        self._abstract('getRequestURI')

    def getRequestMethod(self):
        self._abstract('getRequestMethod')

    def getHttpContext(self):
        self._abstract('getHttpContext')

    def close(self):
        self._abstract('close')

    def getRequestBody(self):
        self._abstract('getRequestBody')

    def getResponseBody(self):
        self._abstract('getResponseBody')

    def sendResponseHeaders(self, code, length):
        self._abstract('sendResponseHeaders')

    def getRemoteAddress(self):
        self._abstract('getRemoteAddress')

    def getResponseCode(self):
        self._abstract('getResponseCode')

    def getLocalAddress(self):
        self._abstract('getLocalAddress')

    def getProtocol(self):
        self._abstract('getProtocol')

    def getAttribute(self, name):
        self._abstract('getAttribute')

    def setAttribute(self, name, value):
        self._abstract('setAttribute')

    def setStreams(self, request, response):
        self._abstract('setStreams')

    def getPrincipal(self):
        self._abstract('getPrincipal')

    def __enter__(self):
        return self

    def __exit__(self, *details):
        self.close()
        return False


@java_class('com.sun.net.httpserver.HttpsExchange')
class HttpsExchange(HttpExchange):
    def getSSLSession(self):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.HttpsExchange.getSSLSession')


class _DelegatingMethods(object):
    def __init__(self, exchange):
        self._exchange = exchange

    def getExchange(self):
        return self._exchange

    def getRequestHeaders(self):
        return self._exchange.getRequestHeaders()

    def getRequestMethod(self):
        return self._exchange.getRequestMethod()

    def getRequestURI(self):
        return self._exchange.getRequestURI()

    def getResponseHeaders(self):
        return self._exchange.getResponseHeaders()

    def getHttpContext(self):
        return self._exchange.getHttpContext()

    def close(self):
        self._exchange.close()

    def getRequestBody(self):
        return self._exchange.getRequestBody()

    def getResponseCode(self):
        return self._exchange.getResponseCode()

    def getResponseBody(self):
        return self._exchange.getResponseBody()

    def sendResponseHeaders(self, code, length):
        self._exchange.sendResponseHeaders(code, length)

    def getRemoteAddress(self):
        return self._exchange.getRemoteAddress()

    def getLocalAddress(self):
        return self._exchange.getLocalAddress()

    def getProtocol(self):
        return self._exchange.getProtocol()

    def getAttribute(self, name):
        return self._exchange.getAttribute(name)

    def setAttribute(self, name, value):
        self._exchange.setAttribute(name, value)

    def setStreams(self, request, response):
        self._exchange.setStreams(request, response)

    def getPrincipal(self):
        return self._exchange.getPrincipal()


@java_class('sun.net.httpserver.DelegatingHttpExchange')
class DelegatingHttpExchange(_DelegatingMethods, HttpExchange):
    pass


class _AdaptedExchange(DelegatingHttpExchange):
    def __init__(self, exchange, request):
        DelegatingHttpExchange.__init__(self, exchange)
        self._request = request

    def getRequestURI(self):
        return self._request.getRequestURI()

    def getRequestMethod(self):
        return self._request.getRequestMethod()

    def getRequestHeaders(self):
        return self._request.getRequestHeaders()


jvm.register(_AdaptedExchange, 'com.sun.net.httpserver.Filter$3$1')


@java_class('com.sun.net.httpserver.Filter$Chain')
class _FilterChain(JavaObject):
    def __init__(self, filters, handler):
        self._filters = list(jcollections._source_items(filters))
        self._position = 0
        self._handler = handler

    def doFilter(self, exchange):
        if self._position >= len(self._filters):
            _handle(self._handler, exchange)
            return
        current = self._filters[self._position]
        self._position += 1
        current.doFilter(exchange, self)


@java_class('com.sun.net.httpserver.Filter')
class Filter(JavaObject):
    Chain = _FilterChain

    def __init__(self, *arguments):
        pass

    def doFilter(self, exchange, chain):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.Filter.doFilter')

    def description(self):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.Filter.description')

    @staticmethod
    def beforeHandler(description, operation):
        return _OperationFilter(_require(description), _require(operation), True)

    @staticmethod
    def afterHandler(description, operation):
        return _OperationFilter(_require(description), _require(operation), False)

    @staticmethod
    def adaptRequest(description, operator):
        return _AdaptingFilter(_require(description), _require(operator))


class _OperationFilter(Filter):
    def __init__(self, description, operation, before):
        self._description = description
        self._operation = operation
        self._before = before

    def doFilter(self, exchange, chain):
        if self._before:
            _call(self._operation, exchange, method='accept')
            chain.doFilter(exchange)
        else:
            chain.doFilter(exchange)
            _call(self._operation, exchange, method='accept')

    def description(self):
        return self._description


class _AdaptingFilter(Filter):
    def __init__(self, description, operator):
        self._description = description
        self._operator = operator

    def doFilter(self, exchange, chain):
        request = _call(self._operator, exchange, method='apply')
        chain.doFilter(_AdaptedExchange(exchange, request))

    def description(self):
        return self._description


jvm.register(_OperationFilter, 'com.sun.net.httpserver.Filter$1')
jvm.register(_AdaptingFilter, 'com.sun.net.httpserver.Filter$3')


class _PredicateHandler(HttpHandler):
    def __init__(self, test, handler, fallback):
        self._test = test
        self._handler = handler
        self._fallback = fallback

    def handle(self, exchange):
        if _call(self._test, exchange, method='test'):
            _handle(self._handler, exchange)
        else:
            _handle(self._fallback, exchange)


class _FixedHandler(HttpHandler):
    def __init__(self, code, headers, body):
        self._code = code
        self._headers = headers
        self._body = body

    def handle(self, exchange):
        with exchange:
            exchange.getResponseHeaders().putAll(self._headers)
            if exchange.getRequestMethod() == 'HEAD':
                exchange.getResponseHeaders().set('Content-Length', str(len(self._body)))
                exchange.sendResponseHeaders(self._code, -1)
            elif not self._body:
                exchange.sendResponseHeaders(self._code, -1)
            else:
                exchange.sendResponseHeaders(self._code, len(self._body))
                exchange.getResponseBody().write(java_io._byte_array(self._body))


@java_class('com.sun.net.httpserver.HttpHandlers')
class HttpHandlers(JavaObject):
    def __init__(self, *arguments):
        raise _exc('java.lang.IllegalAccessError', 'com.sun.net.httpserver.HttpHandlers')

    @staticmethod
    def handleOrElse(test, handler, fallback):
        return _PredicateHandler(_require(test), _require(handler), _require(fallback))

    @staticmethod
    def of(code, headers, body):
        code = int(code)
        if code < 100 or code > 999:
            raise _exc('java.lang.IllegalArgumentException', 'statusCode must be 3-digit: %d' % code)
        _require(headers)
        _require(body)
        return _FixedHandler(code, Headers.of(headers), body.encode('utf-8', 'surrogatepass'))


jvm.register(_PredicateHandler, 'com.sun.net.httpserver.HttpHandlers$1')
jvm.register(_FixedHandler, 'com.sun.net.httpserver.HttpHandlers$2')


@java_class('com.sun.net.httpserver.HttpPrincipal')
class HttpPrincipal(Principal):
    def __init__(self, username, realm):
        if username is None or realm is None:
            raise _exc('java.lang.NullPointerException')
        self._username = username
        self._realm = realm

    def equals(self, other):
        return isinstance(other, HttpPrincipal) and self._username == other._username and self._realm == other._realm

    def getName(self):
        return self._username

    def getUsername(self):
        return self._username

    def getRealm(self):
        return self._realm

    def hashCode(self):
        return jcollections.jhash(self._username + self._realm)

    def toString(self):
        return self.getName()


@java_class('com.sun.net.httpserver.Authenticator$Result')
class _AuthenticatorResult(JavaObject):
    def __init__(self, *arguments):
        pass


@java_class('com.sun.net.httpserver.Authenticator$Failure')
class _AuthenticatorFailure(_AuthenticatorResult):
    def __init__(self, code):
        self._code = int(code)

    def getResponseCode(self):
        return self._code


@java_class('com.sun.net.httpserver.Authenticator$Success')
class _AuthenticatorSuccess(_AuthenticatorResult):
    def __init__(self, principal):
        self._principal = principal

    def getPrincipal(self):
        return self._principal


@java_class('com.sun.net.httpserver.Authenticator$Retry')
class _AuthenticatorRetry(_AuthenticatorResult):
    def __init__(self, code):
        self._code = int(code)

    def getResponseCode(self):
        return self._code


@java_class('com.sun.net.httpserver.Authenticator')
class Authenticator(JavaObject):
    Result = _AuthenticatorResult
    Failure = _AuthenticatorFailure
    Success = _AuthenticatorSuccess
    Retry = _AuthenticatorRetry

    def __init__(self, *arguments):
        pass

    def authenticate(self, exchange):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.Authenticator.authenticate')


@java_class('com.sun.net.httpserver.BasicAuthenticator')
class BasicAuthenticator(Authenticator):
    def __init__(self, realm, *charset):
        charset = _require(charset[0]) if charset else java_nio.StandardCharsets.ISO_8859_1
        if '"' in _require(realm):
            raise _exc('java.lang.IllegalArgumentException', 'realm invalid: ' + realm)
        self.realm = realm
        self.charset = charset
        self._utf8 = charset.equals(java_nio.StandardCharsets.UTF_8)

    def getRealm(self):
        return self.realm

    def authenticate(self, exchange):
        authorization = exchange.getRequestHeaders().getFirst('Authorization')
        if authorization is None:
            self._set_auth_header(exchange)
            return _AuthenticatorRetry(401)
        space = authorization.find(' ')
        if space == -1 or authorization[:space] != 'Basic':
            return _AuthenticatorFailure(401)
        decoded = jvm.require_class('java.util.Base64')._python_class.getDecoder().decode(authorization[space + 1:])
        credentials = java_io.read_bytes(decoded, 0, len(decoded)).decode(java_nio.charset_codec(self.charset), 'replace')
        colon = credentials.find(':')
        if colon == -1:
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'begin 0, end -1, length %d' % len(utf16(credentials)))
        username = credentials[:colon]
        if self.checkCredentials(username, credentials[colon + 1:]):
            return _AuthenticatorSuccess(HttpPrincipal(username, self.realm))
        self._set_auth_header(exchange)
        return _AuthenticatorFailure(401)

    def _set_auth_header(self, exchange):
        value = 'Basic realm="' + self.realm + '"' + (', charset="UTF-8"' if self._utf8 else '')
        exchange.getResponseHeaders().set('WWW-Authenticate', value)

    def checkCredentials(self, username, password):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.BasicAuthenticator.checkCredentials')


@java_class('sun.net.httpserver.AuthFilter')
class AuthFilter(Filter):
    def __init__(self, authenticator):
        self._authenticator = authenticator

    def description(self):
        return 'Authentication filter'

    def setAuthenticator(self, authenticator):
        self._authenticator = authenticator

    def consumeInput(self, exchange):
        stream = exchange.getRequestBody()
        buffer = jvm.array_type('byte')(4096)
        while stream.read(buffer) != -1:
            pass
        stream.close()

    def doFilter(self, exchange, chain):
        if self._authenticator is None:
            chain.doFilter(exchange)
            return
        result = self._authenticator.authenticate(exchange)
        if isinstance(result, _AuthenticatorSuccess):
            _ExchangeImpl.of(exchange).principal = result.getPrincipal()
            chain.doFilter(exchange)
        elif isinstance(result, (_AuthenticatorRetry, _AuthenticatorFailure)):
            self.consumeInput(exchange)
            exchange.sendResponseHeaders(result.getResponseCode(), -1)


@java_class('com.sun.net.httpserver.HttpContext')
class HttpContext(JavaObject):
    def __init__(self, *arguments):
        pass

    def _abstract(self, name):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.HttpContext.' + name)

    def getHandler(self):
        self._abstract('getHandler')

    def setHandler(self, handler):
        self._abstract('setHandler')

    def getPath(self):
        self._abstract('getPath')

    def getServer(self):
        self._abstract('getServer')

    def getAttributes(self):
        self._abstract('getAttributes')

    def getFilters(self):
        self._abstract('getFilters')

    def setAuthenticator(self, authenticator):
        self._abstract('setAuthenticator')

    def getAuthenticator(self):
        self._abstract('getAuthenticator')


@java_class('sun.net.httpserver.HttpContextImpl')
class HttpContextImpl(HttpContext):
    def __init__(self, protocol, path, handler, server):
        if path is None or protocol is None or len(path) < 1 or path[0] != '/':
            raise _exc('java.lang.IllegalArgumentException', 'Illegal value for path or protocol')
        self._protocol = protocol.lower()
        self._path = path
        if self._protocol not in ('http', 'https'):
            raise _exc('java.lang.IllegalArgumentException', 'Illegal value for protocol')
        self._handler = handler
        self._server = server
        self._attributes = ConcurrentHashMap()
        self._filters = jcollections.CopyOnWriteArrayList()
        self._authenticator = None
        self._auth_filter = AuthFilter(None)
        self._system_filters = jcollections.CopyOnWriteArrayList([self._auth_filter])

    def getSystemFilters(self):
        return self._system_filters

    def getHandler(self):
        return self._handler

    def setHandler(self, handler):
        if handler is None:
            raise _exc('java.lang.NullPointerException', 'Null handler parameter')
        if self._handler is not None:
            raise _exc('java.lang.IllegalArgumentException', 'handler already set')
        self._handler = handler

    def getPath(self):
        return self._path

    def getServer(self):
        return self._server.wrapper

    def getProtocol(self):
        return self._protocol

    def getAttributes(self):
        return self._attributes

    def getFilters(self):
        return self._filters

    def setAuthenticator(self, authenticator):
        previous = self._authenticator
        self._authenticator = authenticator
        self._auth_filter.setAuthenticator(authenticator)
        return previous

    def getAuthenticator(self):
        return self._authenticator


class _ContextList(object):
    def __init__(self):
        self._contexts = []
        self._lock = threading.RLock()

    def add(self, context):
        with self._lock:
            if self.find(context.getProtocol(), context.getPath(), True) is not None:
                raise _exc('java.lang.IllegalArgumentException', 'cannot add context to list')
            self._contexts.append(context)

    def find(self, protocol, path, exact=False):
        with self._lock:
            protocol = protocol.lower()
            longest = ''
            found = None
            for context in self._contexts:
                if context.getProtocol() != protocol:
                    continue
                prefix = context.getPath()
                if exact and prefix != path:
                    continue
                if not exact and not _require(path).startswith(prefix):
                    continue
                if len(prefix) > len(longest):
                    longest = prefix
                    found = context
            return found

    def remove_path(self, protocol, path):
        with self._lock:
            context = self.find(protocol, path, True)
            if context is None:
                raise _exc('java.lang.IllegalArgumentException', 'cannot remove element from list')
            self._contexts.remove(context)

    def remove(self, context):
        with self._lock:
            for index, candidate in enumerate(self._contexts):
                if candidate is context:
                    del self._contexts[index]
                    return
            raise _exc('java.lang.IllegalArgumentException', 'cannot remove element from list')


@java_class('sun.net.httpserver.StreamClosedException')
class StreamClosedException(IOException):
    java_name = 'sun.net.httpserver.StreamClosedException'


@java_class('sun.net.httpserver.HttpError')
class HttpError(java_lang.RuntimeException):
    java_name = 'sun.net.httpserver.HttpError'


@java_class('sun.net.httpserver.LeftOverInputStream')
class LeftOverInputStream(java_io.FilterInputStream):
    def __init__(self, exchange, source):
        java_io.FilterInputStream.__init__(self, source)
        self._exchange = exchange
        self._server = exchange.server
        self._closed = False
        self._eof = False

    def _read_impl(self, length):
        raise _exc('java.lang.AbstractMethodError', 'sun.net.httpserver.LeftOverInputStream.readImpl')

    def isDataBuffered(self):
        return self._source().buffered() > 0

    def isClosed(self):
        return self._closed

    def isEOF(self):
        return self._eof

    def close(self):
        if self._closed:
            return
        self._closed = True
        if not self._eof:
            self._eof = self.drain(self._server.config.drain_amount)

    def _check(self):
        if self._closed:
            raise IOException('Stream is closed')

    def read(self, *arguments):
        self._check()
        if not arguments:
            data = self._read_impl(1)
            if data is None:
                return -1
            return data[0] if data else 0
        buffer, offset, length = java_io._arguments_buffer(arguments)
        offset, length = java_io._check_range(buffer, offset, length)
        data = self._read_impl(length)
        if data is None:
            return -1
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def _read_chunk(self, size):
        self._check()
        data = self._read_impl(size)
        return b'' if data is None else data

    def skip(self, count):
        self._check()
        count = int(count)
        if count <= 0:
            return 0
        remaining = count
        while remaining > 0:
            data = self._read_impl(min(2048, remaining))
            if data is None:
                break
            remaining -= len(data)
        return count - remaining

    def markSupported(self):
        return False

    def mark(self, limit):
        pass

    def reset(self):
        raise IOException('mark/reset not supported')

    def drain(self, amount):
        amount = int(amount)
        while amount > 0:
            if self._server.finished:
                break
            data = self._read_impl(2048)
            if data is None:
                self._eof = True
                return True
            amount -= len(data)
        return False


@java_class('sun.net.httpserver.FixedLengthInputStream')
class FixedLengthInputStream(LeftOverInputStream):
    def __init__(self, exchange, source, length):
        LeftOverInputStream.__init__(self, exchange, source)
        if length < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Content-Length: %d' % length)
        self._remaining = int(length)

    def _read_impl(self, length):
        self._eof = self._remaining == 0
        if self._eof:
            return None
        length = min(length, self._remaining)
        if length == 0:
            return b''
        data = self._source().receive(length)
        if not data:
            raise IOException('connection closed before all data received')
        self._remaining -= len(data)
        return data

    def available(self):
        if self._eof:
            return 0
        return min(self._source().available(), self._remaining)


@java_class('sun.net.httpserver.ChunkedInputStream')
class ChunkedInputStream(LeftOverInputStream):
    def __init__(self, exchange, source):
        LeftOverInputStream.__init__(self, exchange, source)
        self._remaining = 0
        self._need_header = True

    @staticmethod
    def _numeric(characters):
        value = 0
        for character in characters:
            if '0' <= character <= '9':
                digit = ord(character) - 48
            elif 'a' <= character <= 'f':
                digit = ord(character) - 87
            elif 'A' <= character <= 'F':
                digit = ord(character) - 55
            else:
                raise IOException('invalid chunk length')
            value = value * 16 + digit
        if value > 0x7fffffff:
            raise IOException('invalid chunk length')
        return value

    def _read_chunk_header(self):
        source = self._source()
        carriage = False
        characters = []
        length_done = False
        count = 0
        while True:
            value = source.read_byte()
            if value == -1:
                raise IOException('end of stream reading chunk header')
            character = chr(value)
            count += 1
            if len(characters) == 15 or count > _MAX_CHUNK_HEADER_SIZE:
                raise IOException('invalid chunk header')
            if carriage:
                if value == _LF:
                    return self._numeric(characters)
                carriage = False
                if not length_done:
                    characters.append(character)
            elif value == _CR:
                carriage = True
            elif character == ';':
                length_done = True
            elif not length_done:
                characters.append(character)

    def _consume_crlf(self):
        source = self._source()
        if source.read_byte() != _CR or source.read_byte() != _LF:
            raise IOException('invalid chunk end')

    def _read_impl(self, length):
        if self._eof:
            return None
        if self._need_header:
            self._remaining = self._read_chunk_header()
            if self._remaining == 0:
                self._eof = True
                self._consume_crlf()
                return None
            self._need_header = False
        length = min(length, self._remaining)
        if length == 0:
            return b''
        data = self._source().receive(length)
        if not data:
            raise IOException('connection closed before all data received')
        self._remaining -= len(data)
        if self._remaining == 0:
            self._need_header = True
            self._consume_crlf()
        return data

    def available(self):
        if self._eof or self._closed:
            return 0
        return min(self._source().available(), self._remaining)


class _ResponseStream(java_io.FilterOutputStream):
    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self._write_byte(arguments[0] & 0xff)
            return
        buffer, offset, length = java_io._arguments_buffer(arguments)
        offset, length = java_io._check_range(buffer, offset, length)
        self._write_bytes(java_io.read_bytes(buffer, offset, length))

    def write_python(self, data):
        self._write_bytes(bytes(data))

    def _finish(self):
        stream = self._exchange.uis_orig
        if not stream.isClosed():
            try:
                stream.close()
            except IOException:
                pass
        self._exchange.write_finished()


@java_class('sun.net.httpserver.FixedLengthOutputStream')
class FixedLengthOutputStream(_ResponseStream):
    def __init__(self, exchange, target, length):
        if length < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Content-Length: %d' % length)
        java_io.FilterOutputStream.__init__(self, target)
        self._exchange = exchange
        self._remaining = int(length)
        self._eof = False

    def _accept(self, count):
        if self._closed:
            raise IOException('stream closed')
        self._eof = self._remaining == 0
        if self._eof:
            raise StreamClosedException()
        if count > self._remaining:
            raise IOException('too many bytes to write to stream')

    def _write_byte(self, value):
        self._accept(1)
        self.out.send(bytes((value,)))
        self._remaining -= 1

    def _write_bytes(self, data):
        self._accept(len(data))
        self.out.send(data)
        self._remaining -= len(data)

    def flush(self):
        if self._closed:
            raise IOException('stream is closed')
        self.out.flush()

    def close(self):
        if self._closed:
            return
        self._closed = True
        if self._remaining > 0:
            self._exchange.abort()
            raise IOException('insufficient bytes written to stream')
        self.out.flush()
        self._eof = True
        self._finish()


@java_class('sun.net.httpserver.ChunkedOutputStream')
class ChunkedOutputStream(_ResponseStream):
    def __init__(self, exchange, target):
        java_io.FilterOutputStream.__init__(self, target)
        self._exchange = exchange
        self._buffer = bytearray()

    def _write_chunk(self, data):
        self.out.send(('%x\r\n' % len(data)).encode('ascii') + bytes(data) + b'\r\n')

    def _write_byte(self, value):
        if self._closed:
            raise StreamClosedException()
        self._buffer.append(value)
        if len(self._buffer) == _CHUNK_SIZE:
            self._write_chunk(self._buffer)
            self._buffer = bytearray()

    def _write_bytes(self, data):
        if not data:
            return
        if self._closed:
            raise StreamClosedException()
        self._buffer += data
        while len(self._buffer) >= _CHUNK_SIZE:
            self._write_chunk(self._buffer[:_CHUNK_SIZE])
            del self._buffer[:_CHUNK_SIZE]

    def flush(self):
        if self._closed:
            raise StreamClosedException()
        if self._buffer:
            self._write_chunk(self._buffer)
            self._buffer = bytearray()
        self.out.flush()

    def close(self):
        if self._closed:
            return
        self.flush()
        try:
            self._write_chunk(b'')
            self.out.flush()
            stream = self._exchange.uis_orig
            if not stream.isClosed():
                stream.close()
        except IOException:
            pass
        finally:
            self._closed = True
        self._exchange.write_finished()


@java_class('sun.net.httpserver.UndefLengthOutputStream')
class UndefLengthOutputStream(_ResponseStream):
    def __init__(self, exchange, target):
        java_io.FilterOutputStream.__init__(self, target)
        self._exchange = exchange

    def _write_byte(self, value):
        self._write_bytes(bytes((value,)))

    def _write_bytes(self, data):
        if self._closed:
            raise IOException('stream closed')
        self.out.send(data)

    def flush(self):
        if self._closed:
            raise IOException('stream closed')
        self.out.flush()

    def close(self):
        if self._closed:
            return
        self._closed = True
        self.out.flush()
        self._finish()


@java_class('sun.net.httpserver.PlaceholderOutputStream')
class PlaceholderOutputStream(java_io.OutputStream):
    def __init__(self, wrapped):
        self._wrapped = wrapped

    def setWrappedStream(self, stream):
        self._wrapped = stream

    def isWrapped(self):
        return self._wrapped is not None

    def _check_wrap(self):
        if self._wrapped is None:
            raise IOException('response headers not sent yet')
        return self._wrapped

    def write(self, *arguments):
        self._check_wrap().write(*arguments)

    def write_python(self, data):
        self._check_wrap().write_python(data)

    def flush(self):
        self._check_wrap().flush()

    def close(self):
        self._check_wrap().close()


class _PlainTransport(object):
    def __init__(self, sock):
        self._socket = sock

    def receive(self, size):
        try:
            return self._socket.recv(size)
        except OSError as error:
            raise java_net.socket_error(error, 'recvfrom')

    def send(self, data):
        try:
            self._socket.sendall(data)
        except OSError as error:
            raise java_net.socket_error(error, 'sendto')

    def available(self):
        return 0

    def buffered(self):
        return 0

    def close(self):
        pass


class _SSLStreams(object):
    def __init__(self, server, context, connection):
        address = connection.remote
        self.engine = context.createSSLEngine(address.getHostName(), address.getPort())
        self.engine.setUseClientMode(False)
        self._configure(server.https_config, address)
        self._socket = connection.sock
        self._handshaking = threading.RLock()
        self._size_lock = threading.Lock()
        self._wrap_lock = threading.Lock()
        self._unwrap_lock = threading.Lock()
        self._sizes = {}
        self._closed = False
        self._unwrap_src = self._allocate(_PACKET)
        self._wrap_dst = self._allocate(_PACKET)
        self._u_remaining = 0
        self._input = self._allocate(_APPLICATION)
        self._input_closed = False
        self._input_eof = False
        self._need_data = True
        self._output = self._allocate(_APPLICATION)
        self._output_closed = False

    def _configure(self, configurator, address):
        if configurator is None:
            return
        parameters = _SSLStreamsParameters(configurator, address)
        configurator.configure(parameters)
        ssl_parameters = parameters.getSSLParameters()
        if ssl_parameters is not None:
            self.engine.setSSLParameters(ssl_parameters)
            return
        suites = parameters.getCipherSuites()
        if suites is not None:
            try:
                self.engine.setEnabledCipherSuites(suites)
            except java_lang.IllegalArgumentException:
                pass
        self.engine.setNeedClientAuth(parameters.getNeedClientAuth())
        self.engine.setWantClientAuth(parameters.getWantClientAuth())
        protocols = parameters.getProtocols()
        if protocols is not None:
            try:
                self.engine.setEnabledProtocols(protocols)
            except java_lang.IllegalArgumentException:
                pass

    def _allocate(self, kind, length=-1):
        with self._size_lock:
            size = self._sizes.get(kind, 0)
            if size == 0:
                session = self.engine.getSession()
                size = session.getPacketBufferSize() if kind == _PACKET else session.getApplicationBufferSize()
            size = max(size, length)
            self._sizes[kind] = size
        return java_nio.ByteBuffer.allocate(size)

    def _realloc(self, buffer, flip, kind):
        fresh = self._allocate(kind, 2 * buffer.capacity())
        if flip:
            buffer.flip()
        java_nio.put_bytes(fresh, java_nio.take_bytes(buffer, buffer.remaining()))
        return fresh

    def _read_channel(self, buffer):
        try:
            data = self._socket.recv(buffer.remaining())
        except OSError as error:
            raise java_net.socket_error(error, 'recvfrom')
        if not data:
            return -1
        java_nio.put_bytes(buffer, data)
        return len(data)

    def _write_channel(self, buffer):
        try:
            self._socket.sendall(java_nio.take_bytes(buffer, buffer.remaining()))
        except OSError as error:
            raise java_net.socket_error(error, 'sendto')

    def _wrap_and_send(self, source, ignore_close=False):
        if self._closed and not ignore_close:
            raise IOException('Engine is closed')
        with self._wrap_lock:
            self._wrap_dst.clear()
            while True:
                result = self.engine.wrap(source, self._wrap_dst)
                if result.getStatus() is not _Status.BUFFER_OVERFLOW:
                    break
                self._wrap_dst = self._realloc(self._wrap_dst, True, _PACKET)
            if result.getStatus() is _Status.CLOSED and not ignore_close:
                self._closed = True
                return result
            if result.bytesProduced() > 0:
                self._wrap_dst.flip()
                self._write_channel(self._wrap_dst)
        return result

    def _recv_and_unwrap(self, destination):
        if self._closed:
            raise IOException('Engine is closed')
        if self._u_remaining > 0:
            self._unwrap_src.compact()
            self._unwrap_src.flip()
            need_data = False
        else:
            self._unwrap_src.clear()
            need_data = True
        with self._unwrap_lock:
            while True:
                if need_data:
                    if self._read_channel(self._unwrap_src) == -1:
                        raise IOException('connection closed for reading')
                    self._unwrap_src.flip()
                result = self.engine.unwrap(self._unwrap_src, destination)
                status = result.getStatus()
                if status is _Status.BUFFER_UNDERFLOW:
                    if self._unwrap_src.limit() == self._unwrap_src.capacity():
                        self._unwrap_src = self._realloc(self._unwrap_src, False, _PACKET)
                    else:
                        self._unwrap_src.position(self._unwrap_src.limit())
                        self._unwrap_src.limit(self._unwrap_src.capacity())
                    need_data = True
                elif status is _Status.BUFFER_OVERFLOW:
                    destination = self._realloc(destination, True, _APPLICATION)
                    need_data = False
                elif status is _Status.CLOSED:
                    self._closed = True
                    destination.flip()
                    return result, destination
                else:
                    break
        self._u_remaining = self._unwrap_src.remaining()
        return result, destination

    def _send_data(self, source):
        result = None
        while source.remaining() > 0:
            result = self._wrap_and_send(source)
            if result.getStatus() is _Status.CLOSED:
                self._do_closure()
                return result
            status = result.getHandshakeStatus()
            if status is not _Handshake.FINISHED and status is not _Handshake.NOT_HANDSHAKING:
                self._do_handshake(status)
        return result

    def _recv_data(self, destination):
        result = None
        while destination.position() == 0:
            result, destination = self._recv_and_unwrap(destination)
            if result.getStatus() is _Status.CLOSED:
                self._do_closure()
                return destination
            status = result.getHandshakeStatus()
            if status is not _Handshake.FINISHED and status is not _Handshake.NOT_HANDSHAKING:
                self._do_handshake(status)
        destination.flip()
        return destination

    def _do_closure(self):
        with self._handshaking:
            temporary = self._allocate(_APPLICATION)
            while True:
                temporary.clear()
                temporary.flip()
                result = self._wrap_and_send(temporary, True)
                status = result.getStatus()
                if status is _Status.CLOSED or (status is _Status.OK and result.getHandshakeStatus() is _Handshake.NOT_HANDSHAKING):
                    return

    def _do_handshake(self, status):
        with self._handshaking:
            temporary = self._allocate(_APPLICATION)
            while status is not _Handshake.FINISHED and status is not _Handshake.NOT_HANDSHAKING:
                if status is _Handshake.NEED_TASK:
                    task = self.engine.getDelegatedTask()
                    while task is not None:
                        _call(task, method='run')
                        task = self.engine.getDelegatedTask()
                if status is _Handshake.NEED_TASK or status is _Handshake.NEED_WRAP:
                    temporary.clear()
                    temporary.flip()
                    result = self._wrap_and_send(temporary)
                else:
                    temporary.clear()
                    result, temporary = self._recv_and_unwrap(temporary)
                status = result.getHandshakeStatus()

    def receive(self, size):
        if self._input_closed:
            raise IOException('SSL stream is closed')
        if self._input_eof:
            return b''
        available = 0
        if not self._need_data:
            available = self._input.remaining()
            self._need_data = available == 0
        if self._need_data:
            self._input.clear()
            self._input = self._recv_data(self._input)
            available = self._input.remaining()
            if available == 0:
                self._input_eof = True
                return b''
            self._need_data = False
        return java_nio.take_bytes(self._input, min(size, available))

    def available(self):
        return 0 if self._need_data else self._input.remaining()

    def buffered(self):
        return self.available() + self._u_remaining

    def send(self, data):
        if self._output_closed:
            raise IOException('output stream is closed')
        capacity = self._output.capacity()
        offset = 0
        while offset < len(data):
            piece = data[offset:offset + capacity]
            offset += len(piece)
            self._output.clear()
            java_nio.put_bytes(self._output, piece)
            self._output.flip()
            if self._send_data(self._output).getStatus() is _Status.CLOSED:
                self._output_closed = True
                if offset < len(data):
                    raise IOException('output stream is closed')

    def close(self):
        self._input_eof = True
        self.engine.closeInbound()
        self.engine.closeOutbound()
        self._output_closed = True
        self._output.clear()
        status = _Handshake.NEED_WRAP
        while status is _Handshake.NEED_WRAP:
            status = self._wrap_and_send(self._output).getHandshakeStatus()


class _ConnectionInput(java_io.InputStream):
    def __init__(self, transport):
        self._transport = transport
        self._buffer = bytearray()

    def _fill(self):
        data = self._transport.receive(8192)
        if not data:
            return False
        self._buffer += data
        return True

    def read_byte(self):
        if not self._buffer and not self._fill():
            return -1
        value = self._buffer[0]
        del self._buffer[0]
        return value

    def receive(self, length):
        if length <= 0:
            return b''
        if not self._buffer and not self._fill():
            return b''
        data = bytes(self._buffer[:length])
        del self._buffer[:length]
        return data

    def buffered(self):
        return len(self._buffer) + self._transport.buffered()

    def read(self, *arguments):
        if not arguments:
            return self.read_byte()
        buffer, offset, length = java_io._arguments_buffer(arguments)
        offset, length = java_io._check_range(buffer, offset, length)
        if length == 0:
            return 0
        data = self.receive(length)
        if not data:
            return -1
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def _read_chunk(self, size):
        return self.receive(size)

    def available(self):
        return len(self._buffer) + self._transport.available()


class _ConnectionOutput(java_io.OutputStream):
    def __init__(self, transport):
        self._transport = transport

    def send(self, data):
        if data:
            self._transport.send(bytes(data))

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self.send(bytes((arguments[0] & 0xff,)))
            return
        buffer, offset, length = java_io._arguments_buffer(arguments)
        offset, length = java_io._check_range(buffer, offset, length)
        self.send(java_io.read_bytes(buffer, offset, length))

    def write_python(self, data):
        self.send(data)


def _socket_address(name):
    host = ipaddress.ip_address(name[0].split('%')[0])
    if host.version == 6 and host.ipv4_mapped is not None:
        host = host.ipv4_mapped
    return InetSocketAddress(InetAddress.getByAddress(host.packed), name[1])


class _HttpConnection(object):
    def __init__(self, sock, remote):
        self.sock = sock
        self.remote = remote
        self.local = _socket_address(sock.getsockname())
        self.transport = None
        self.raw_in = None
        self.raw_out = None
        self.engine = None
        self.context = None
        self.exchange = None
        self.closed = False
        self._lock = threading.Lock()

    def attach(self, transport, engine):
        self.transport = transport
        self.raw_in = _ConnectionInput(transport)
        self.raw_out = _ConnectionOutput(transport)
        self.engine = engine

    def close(self):
        with self._lock:
            if self.closed:
                return
            self.closed = True
        try:
            self.sock.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        if self.transport is not None:
            try:
                self.transport.close()
            except IOException:
                pass
        try:
            self.sock.close()
        except OSError:
            pass


class _Request(object):
    def __init__(self, raw_in, raw_out):
        self.input = raw_in
        self.output = raw_out
        self._headers = None
        line = self._read_line()
        while line == '':
            line = self._read_line()
        self.start_line = line

    def _read_line(self):
        characters = []
        carriage = False
        while True:
            value = self.input.read_byte()
            if value == -1:
                return None
            if carriage:
                if value == _LF:
                    return ''.join(characters)
                carriage = False
                characters.append('\r')
                characters.append(chr(value))
            elif value == _CR:
                carriage = True
            else:
                characters.append(chr(value))

    def headers(self, limit):
        if self._headers is not None:
            return self._headers
        headers = Headers()
        self._headers = headers
        read = self.input.read_byte
        characters = []
        first = read()
        if first == _CR or first == _LF:
            following = read()
            if following == _CR or following == _LF:
                return headers
            characters.append(chr(first))
            first = following
        while first != _LF and first != _CR and first >= 0:
            key_end = -1
            in_key = first > 32
            characters.append(chr(first))
            while True:
                value = read()
                if value < 0:
                    first = -1
                    break
                if value == 58:
                    if in_key and characters:
                        key_end = len(characters)
                    in_key = False
                elif value == 9 or value == 32:
                    value = 32
                    in_key = False
                elif value == _CR or value == _LF:
                    first = read()
                    if value == _CR and first == _LF:
                        first = read()
                        if first == _CR:
                            first = read()
                    if first == _LF or first == _CR or first > 32:
                        break
                    value = 32
                characters.append(chr(value))
            length = len(characters)
            while length > 0 and characters[length - 1] <= ' ':
                length -= 1
            if key_end <= 0:
                key = ''
                key_end = 0
            else:
                key = ''.join(characters[:key_end])
                if key_end < length and characters[key_end] == ':':
                    key_end += 1
                while key_end < length and characters[key_end] <= ' ':
                    key_end += 1
            text = '' if key_end >= length else ''.join(characters[key_end:length])
            if headers.size() >= limit:
                raise IOException('Maximum number of request headers (sun.net.httpserver.maxReqHeaders) exceeded, %d.' % limit)
            headers.add(key, text)
            characters = []
        return headers


class _ExchangeImpl(object):
    def __init__(self, method, uri, request, length, connection, server):
        self.request = request
        self.request_headers = Headers.of(request.headers(server.config.max_request_headers))
        self.response_headers = Headers()
        self.method = method
        self.uri = uri
        self.connection = connection
        self.server = server
        self.request_length = length
        self.raw_out = request.output
        self.raw_in = request.input
        self.uis = None
        self.uis_orig = None
        self.uos = None
        self.uos_orig = None
        self.close_connection = False
        self.http10 = False
        self.sent_headers = False
        self.closed = False
        self.rcode = -1
        self.principal = None
        self.attributes = None
        self.response_length = 0
        self._write_done = False
        self._ended = False
        connection.exchange = self
        server.start_exchange()

    @staticmethod
    def of(exchange):
        if isinstance(exchange, (HttpExchangeImpl, HttpsExchangeImpl)):
            return exchange._impl
        if isinstance(exchange, DelegatingHttpExchange):
            return _ExchangeImpl.of(exchange.getExchange())
        raise _exc('java.lang.ClassCastException')

    def end(self):
        with self.server.lock:
            if self._ended:
                return
            self._ended = True
            if self.connection.exchange is self:
                self.connection.exchange = None
        self.server.end_exchange()

    def write_finished(self):
        with self.server.lock:
            if self._write_done:
                return
            self._write_done = True
        self.server.add_event(self)

    def abort(self):
        self.closed = True
        self.server.close_connection(self.connection)

    def get_request_body(self):
        if self.uis is not None:
            return self.uis
        if self.request_length == -1:
            self.uis_orig = ChunkedInputStream(self, self.raw_in)
        else:
            self.uis_orig = FixedLengthInputStream(self, self.raw_in, self.request_length)
        self.uis = self.uis_orig
        return self.uis

    def get_response_body(self):
        if self.uos is None:
            self.uos_orig = PlaceholderOutputStream(None)
            self.uos = self.uos_orig
        return self.uos

    def _placeholder(self):
        self.get_response_body()
        return self.uos_orig

    def _is_head(self):
        return self.method == 'HEAD'

    def send_response_headers(self, code, length):
        if self.sent_headers:
            raise IOException('headers already sent')
        code = int(code)
        length = int(length)
        self.rcode = code
        status = 'HTTP/1.1 %d%s\r\n' % (code, _reason(code))
        placeholder = self._placeholder()
        no_content = False
        no_length_header = False
        self.response_headers.set('Date', email.utils.formatdate(usegmt=True))
        if 100 <= code < 200 or code == 204 or code == 304:
            if length != -1:
                _warn('sendResponseHeaders: rCode = %d: forcing contentLen = -1' % code)
            length = -1
            no_length_header = code != 304
        if self._is_head() or code == 304:
            if length >= 0:
                _warn('sendResponseHeaders: being invoked with a content length for a HEAD request')
            no_content = True
            length = 0
            placeholder.setWrappedStream(FixedLengthOutputStream(self, self.raw_out, length))
        elif length == 0:
            if self.http10:
                placeholder.setWrappedStream(UndefLengthOutputStream(self, self.raw_out))
                self.close_connection = True
            else:
                self.response_headers.set('Transfer-encoding', 'chunked')
                placeholder.setWrappedStream(ChunkedOutputStream(self, self.raw_out))
        else:
            if length == -1:
                no_content = True
                length = 0
            if not no_length_header:
                self.response_headers.set('Content-length', str(length))
            placeholder.setWrappedStream(FixedLengthOutputStream(self, self.raw_out, length))
        if not self.close_connection:
            values = self.response_headers.get('Connection')
            if values is not None and any(str(value).lower() == 'close' for value in jcollections._source_items(values)):
                self.close_connection = True
        data = bytearray(_low_bytes(status))
        for key in list(self.response_headers._iter_keys()):
            for value in jcollections._source_items(self.response_headers.get(key)):
                data += _low_bytes(key) + b': ' + _low_bytes(value) + b'\r\n'
        data += b'\r\n'
        self.raw_out.send(data)
        self.response_length = length
        self.sent_headers = True
        if no_content:
            self.write_finished()
            self.closed = True

    def close(self):
        if self.closed:
            return
        self.closed = True
        try:
            if self.uis_orig is None or self.uos is None or not self.uos_orig.isWrapped():
                self.server.close_connection(self.connection)
                return
            if not self.uis_orig.isClosed():
                self.uis_orig.close()
            self.uos.close()
        except IOException:
            self.server.close_connection(self.connection)

    def get_attribute(self, name):
        if name is None:
            raise _exc('java.lang.NullPointerException', 'null name parameter')
        if self.attributes is None:
            self.attributes = self.connection.context.getAttributes()
        return self.attributes.get(name)

    def set_attribute(self, name, value):
        if name is None:
            raise _exc('java.lang.NullPointerException', 'null name parameter')
        if self.attributes is None:
            self.attributes = self.connection.context.getAttributes()
        if value is not None:
            self.attributes.put(name, value)
        else:
            self.attributes.remove(name)

    def set_streams(self, request, response):
        if request is not None:
            self.uis = request
        if response is not None:
            self.uos = response

    def protocol(self):
        line = self.request.start_line
        return line[line.rfind(' ') + 1:]


class _ExchangeMethods(object):
    def __init__(self, impl):
        self._impl = impl

    def getExchangeImpl(self):
        return self._impl

    def getRequestHeaders(self):
        return self._impl.request_headers

    def getResponseHeaders(self):
        return self._impl.response_headers

    def getRequestURI(self):
        return self._impl.uri

    def getRequestMethod(self):
        return self._impl.method

    def getHttpContext(self):
        return self._impl.connection.context

    def close(self):
        self._impl.close()

    def getRequestBody(self):
        return self._impl.get_request_body()

    def getResponseBody(self):
        return self._impl.get_response_body()

    def sendResponseHeaders(self, code, length):
        self._impl.send_response_headers(code, length)

    def getRemoteAddress(self):
        remote = self._impl.connection.remote
        return InetSocketAddress(remote.getAddress(), remote.getPort())

    def getResponseCode(self):
        return self._impl.rcode

    def getLocalAddress(self):
        local = self._impl.connection.local
        return InetSocketAddress(local.getAddress(), local.getPort())

    def getProtocol(self):
        return self._impl.protocol()

    def getAttribute(self, name):
        return self._impl.get_attribute(name)

    def setAttribute(self, name, value):
        self._impl.set_attribute(name, value)

    def setStreams(self, request, response):
        self._impl.set_streams(request, response)

    def getPrincipal(self):
        return self._impl.principal



@java_class('sun.net.httpserver.HttpExchangeImpl')
class HttpExchangeImpl(_ExchangeMethods, HttpExchange):
    pass


@java_class('sun.net.httpserver.HttpsExchangeImpl')
class HttpsExchangeImpl(_ExchangeMethods, HttpsExchange):
    def getSSLSession(self):
        engine = self._impl.connection.engine
        return None if engine is None else engine.getSession()


@java_class('sun.net.httpserver.ServerImpl$Exchange$LinkHandler')
class _LinkHandler(HttpHandler):
    def __init__(self, chain):
        self._chain = chain

    def handle(self, exchange):
        self._chain.doFilter(exchange)


@java_class('sun.net.httpserver.ServerImpl$DefaultExecutor')
class _DefaultExecutor(Executor):
    def execute(self, command):
        _call(command, method='run')


@java_class('sun.net.httpserver.ServerImpl$Exchange')
class _Exchange(Runnable):
    def __init__(self, server, connection):
        self._server = server
        self._connection = connection

    def _reject(self, code, message):
        self._send_reply(code, False, '<h1>%d%s</h1>%s' % (code, _reason(code), message))
        self._server.close_connection(self._connection)

    def _send_reply(self, code, close_now, text):
        try:
            reply = 'HTTP/1.1 %d%s\r\n' % (code, _reason(code))
            if text:
                reply += 'Content-Length: %d\r\nContent-Type: text/html\r\n' % len(utf16(text))
            else:
                reply += 'Content-Length: 0\r\n'
                text = ''
            if close_now:
                reply += 'Connection: close\r\n'
            self._connection.raw_out.send(_latin1(reply + '\r\n' + text))
            if close_now:
                self._server.close_connection(self._connection)
        except IOException:
            self._server.close_connection(self._connection)

    def run(self):
        server = self._server
        connection = self._connection
        line = None
        try:
            if connection.transport is None:
                if server.https:
                    if server.ssl_context is None:
                        _warn('SSL connection received. No https context created')
                        raise HttpError('No SSL context established')
                    streams = _SSLStreams(server, server.ssl_context, connection)
                    connection.attach(streams, streams.engine)
                else:
                    connection.attach(_PlainTransport(connection.sock), None)
            request = _Request(connection.raw_in, connection.raw_out)
            line = request.start_line
            if line is None:
                server.close_connection(connection)
                return
            space = line.find(' ')
            if space == -1:
                self._reject(400, 'Bad request line')
                return
            method = line[:space]
            start = space + 1
            space = line.find(' ', start)
            if space == -1:
                self._reject(400, 'Bad request line')
                return
            uri = URI(line[start:space])
            version = line[space + 1:]
            headers = request.headers(server.config.max_request_headers)
            for key in list(headers._iter_keys()):
                if not _valid_header_key(key):
                    self._reject(400, 'Header key contains illegal characters')
                    return
            encoding = headers.getFirst('Transfer-encoding')
            length = 0
            if encoding is not None and encoding.lower() == 'chunked':
                length = -1
            else:
                value = headers.getFirst('Content-Length')
                if value is not None:
                    length = Long.parseLong(value)
                    if length < 0:
                        self._reject(400, 'Illegal Content-Length value')
                        return
            context = server.contexts.find(server.protocol, uri.getPath())
            if context is None:
                self._reject(404, 'No context found for request')
                return
            connection.context = context
            if context.getHandler() is None:
                self._reject(500, 'No handler for context')
                return
            exchange = _ExchangeImpl(method, uri, request, length, connection, server)
            connection_header = headers.getFirst('Connection')
            response_headers = exchange.response_headers
            if connection_header is not None and connection_header.lower() == 'close':
                exchange.close_connection = True
            if version.lower() == 'http/1.0':
                exchange.http10 = True
                if connection_header is None:
                    exchange.close_connection = True
                    response_headers.set('Connection', 'close')
                elif connection_header.lower() == 'keep-alive':
                    response_headers.set('Connection', 'keep-alive')
                    response_headers.set('Keep-Alive', 'timeout=%d, max=%d' % (server.config.idle_interval, server.config.max_idle))
            expect = headers.getFirst('Expect')
            if expect is not None and expect.lower() == '100-continue':
                self._send_reply(100, False, None)
            system_chain = _FilterChain(context.getSystemFilters(), context.getHandler())
            user_chain = _FilterChain(context.getFilters(), _LinkHandler(system_chain))
            exchange.get_request_body()
            exchange.get_response_body()
            user_chain.doFilter(HttpsExchangeImpl(exchange) if server.https else HttpExchangeImpl(exchange))
        except IOException as error:
            android_util.Log.v(_TAG, 'ServerImpl.Exchange (1)', error)
            server.close_connection(connection)
        except java_lang.NumberFormatException:
            self._reject(400, 'NumberFormatException thrown')
        except URISyntaxException:
            self._reject(400, 'URISyntaxException thrown')
        except Exception as error:
            android_util.Log.v(_TAG, 'ServerImpl.Exchange (4)', error)
            server.close_connection(connection)


@java_class('sun.net.httpserver.ServerImpl$Dispatcher')
class _Dispatcher(Runnable):
    def __init__(self, server):
        self._server = server

    def run(self):
        self._server.dispatch()


class _ServerImpl(object):
    def __init__(self, wrapper, protocol, address, backlog):
        self.config = _Config()
        self.protocol = protocol
        self.wrapper = wrapper
        self.https = protocol.lower() == 'https'
        self.contexts = _ContextList()
        self.lock = threading.RLock()
        self.state = threading.Condition(self.lock)
        self.listener = None
        self.address = None
        self.bound = False
        self.started = False
        self.finished = False
        self.terminating = False
        self.executor = None
        self.https_config = None
        self.ssl_context = None
        self.exchanges = 0
        self.connections = set()
        self.events = collections.deque()
        self.pending = []
        self.waiting = {}
        self.selector = selectors.DefaultSelector()
        self.wake_reader, self.wake_writer = socket.socketpair()
        self.wake_reader.setblocking(False)
        self.wake_writer.setblocking(False)
        self.selector.register(self.wake_reader, selectors.EVENT_READ, _WAKEUP)
        self.dispatcher = java_lang.Thread(_Dispatcher(self), 'HTTP-Dispatcher')
        if address is not None:
            self._bind(address, backlog)

    def bind(self, address, backlog):
        if self.bound:
            raise java_net.BindException('HttpServer already bound')
        if address is None:
            raise _exc('java.lang.NullPointerException', 'null address')
        self._bind(address, backlog)

    def _bind(self, address, backlog):
        if address.isUnresolved():
            raise java_net.SocketException('Unresolved address')
        backlog = int(backlog) if int(backlog) >= 1 else 50
        host = java_net.bindable(address.getAddress())
        raw = java_io.read_bytes(host.getAddress(), 0, len(host.getAddress()))
        family = socket.AF_INET if len(raw) == 4 else socket.AF_INET6
        target = socket.getaddrinfo(host.getHostAddress(), address.getPort(), family, socket.SOCK_STREAM, 0, socket.AI_NUMERICHOST)[0][4]
        listener = socket.socket(family, socket.SOCK_STREAM)
        try:
            listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            if family == socket.AF_INET6:
                try:
                    listener.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
                except OSError:
                    pass
            listener.bind(target)
            listener.listen(backlog)
            listener.setblocking(False)
        except OSError as error:
            listener.close()
            raise java_net.socket_error(error, 'bind')
        self.listener = listener
        self.address = _socket_address(listener.getsockname())
        self.selector.register(listener, selectors.EVENT_READ, _LISTENER)
        self.bound = True

    def start(self):
        with self.lock:
            if not self.bound or self.started or self.finished:
                raise _exc('java.lang.IllegalStateException', 'server in wrong state')
            if self.executor is None:
                self.executor = _DefaultExecutor()
            self.dispatcher.start()
            self.started = True

    def set_executor(self, executor):
        if self.started:
            raise _exc('java.lang.IllegalStateException', 'server already started')
        self.executor = executor

    def set_https_configurator(self, configurator):
        if configurator is None:
            raise _exc('java.lang.NullPointerException', 'null HttpsConfigurator')
        if self.started:
            raise _exc('java.lang.IllegalStateException', 'server already started')
        self.https_config = configurator
        self.ssl_context = configurator.getSSLContext()

    def create_context(self, path, handler):
        with self.lock:
            context = HttpContextImpl(self.protocol, path, handler, self)
            self.contexts.add(context)
            return context

    def remove_context(self, path):
        if path is None:
            raise _exc('java.lang.NullPointerException', 'null path parameter')
        with self.lock:
            self.contexts.remove_path(self.protocol, path)

    def remove_context_object(self, context):
        if not isinstance(context, HttpContextImpl):
            raise _exc('java.lang.IllegalArgumentException', 'wrong HttpContext type')
        with self.lock:
            self.contexts.remove(context)

    def wake(self):
        try:
            self.wake_writer.send(b'\x00')
        except OSError:
            pass

    def add_event(self, exchange):
        with self.lock:
            self.events.append(exchange)
        self.wake()

    def start_exchange(self):
        with self.lock:
            self.exchanges += 1

    def end_exchange(self):
        with self.state:
            self.exchanges -= 1
            if self.terminating and self.exchanges == 0:
                self.finished = True
            self.state.notify_all()

    def close_connection(self, connection):
        connection.close()
        with self.lock:
            self.connections.discard(connection)
            exchange = connection.exchange
        if exchange is not None:
            exchange.end()

    def _close_listener(self):
        with self.lock:
            listener = self.listener
            self.listener = None
        if listener is None:
            return
        try:
            self.selector.unregister(listener)
        except (KeyError, ValueError, OSError):
            pass
        try:
            listener.close()
        except OSError:
            pass

    def stop(self, delay):
        delay = int(delay)
        if delay < 0:
            raise _exc('java.lang.IllegalArgumentException', 'negative delay parameter')
        with self.lock:
            self.terminating = True
            if self.exchanges == 0:
                self.finished = True
            running = self.started
        if not running:
            self._close_listener()
        self.wake()
        jthreads.wait_on(self.state, float(delay), lambda: self.finished)
        with self.state:
            self.finished = True
            connections = list(self.connections)
            self.connections.clear()
            self.state.notify_all()
        self.wake()
        for connection in connections:
            connection.close()
            exchange = connection.exchange
            if exchange is not None:
                exchange.end()
        if running and self.dispatcher is not java_lang.Thread.currentThread():
            self.dispatcher.join()
        if not running:
            self._release()

    def _release(self):
        self._close_listener()
        try:
            self.selector.close()
        except OSError:
            pass
        for endpoint in (self.wake_reader, self.wake_writer):
            try:
                endpoint.close()
            except OSError:
                pass

    def dispatch(self):
        try:
            while not self.finished:
                try:
                    self._dispatch_once()
                except Exception as error:
                    if self.finished:
                        break
                    android_util.Log.v(_TAG, 'Dispatcher (7)', error)
        finally:
            self._release()

    def _dispatch_once(self):
        while True:
            with self.lock:
                if not self.events:
                    break
                exchange = self.events.popleft()
            self._write_finished(exchange)
        pending, self.pending = self.pending, []
        for connection in pending:
            self._watch(connection, True)
        if self.terminating and self.listener is not None:
            self._close_listener()
        for key, mask in self.selector.select(1.0):
            if key.data is _WAKEUP:
                self._drain_wakeups()
            elif key.data is _LISTENER:
                if not self.terminating:
                    self._accept()
            else:
                connection = key.data
                self.selector.unregister(key.fileobj)
                self.waiting.pop(connection, None)
                self._handle(connection)
        self._expire()

    def _drain_wakeups(self):
        try:
            while self.wake_reader.recv(4096):
                pass
        except (BlockingIOError, InterruptedError):
            pass

    def _watch(self, connection, idle):
        if connection.closed:
            return
        try:
            self.selector.register(connection.sock, selectors.EVENT_READ, connection)
        except (KeyError, ValueError, OSError):
            self.close_connection(connection)
            return
        self.waiting[connection] = (time.monotonic(), idle)

    def _accept(self):
        while True:
            try:
                sock, remote = self.listener.accept()
            except (BlockingIOError, InterruptedError):
                return
            except OSError as error:
                android_util.Log.v(_TAG, 'Dispatcher (2)', java_net.socket_error(error, 'accept'))
                return
            sock.setblocking(True)
            if self.config.no_delay:
                sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            connection = _HttpConnection(sock, _socket_address(remote))
            with self.lock:
                self.connections.add(connection)
            self._watch(connection, False)

    def _idle_count(self):
        return sum(1 for _since, idle in self.waiting.values() if idle)

    def _expire(self):
        limit = self.config.idle_interval
        now = time.monotonic()
        for connection, (since, _idle) in list(self.waiting.items()):
            if now - since >= limit:
                del self.waiting[connection]
                try:
                    self.selector.unregister(connection.sock)
                except (KeyError, ValueError, OSError):
                    pass
                self.close_connection(connection)

    def _handle(self, connection):
        try:
            _call(self.executor, _Exchange(self, connection), method='execute')
        except Exception:
            self.close_connection(connection)

    def _write_finished(self, exchange):
        connection = exchange.connection
        exchange.end()
        if not exchange.uis_orig.isEOF():
            exchange.close_connection = True
        if connection.closed:
            return
        if exchange.close_connection or self._idle_count() >= self.config.max_idle:
            self.close_connection(connection)
        elif exchange.uis_orig.isDataBuffered():
            self._handle(connection)
        else:
            self._watch(connection, True)


@java_class('com.sun.net.httpserver.HttpsConfigurator')
class HttpsConfigurator(JavaObject):
    def __init__(self, context):
        if context is None:
            raise _exc('java.lang.NullPointerException', 'null SSLContext')
        self._context = context

    def getSSLContext(self):
        return self._context

    def configure(self, parameters):
        parameters.setSSLParameters(self.getSSLContext().getDefaultSSLParameters())


@java_class('com.sun.net.httpserver.HttpsParameters')
class HttpsParameters(JavaObject):
    def __init__(self, *arguments):
        self._cipher_suites = None
        self._protocols = None
        self._want_client_auth = False
        self._need_client_auth = False

    def getHttpsConfigurator(self):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.HttpsParameters.getHttpsConfigurator')

    def getClientAddress(self):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.HttpsParameters.getClientAddress')

    def setSSLParameters(self, parameters):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.HttpsParameters.setSSLParameters')

    def getCipherSuites(self):
        return None if self._cipher_suites is None else javax_net_ssl.string_array(self._cipher_suites)

    def setCipherSuites(self, suites):
        self._cipher_suites = None if suites is None else list(suites)

    def getProtocols(self):
        return None if self._protocols is None else javax_net_ssl.string_array(self._protocols)

    def setProtocols(self, protocols):
        self._protocols = None if protocols is None else list(protocols)

    def getWantClientAuth(self):
        return self._want_client_auth

    def setWantClientAuth(self, value):
        self._want_client_auth = bool(value)

    def getNeedClientAuth(self):
        return self._need_client_auth

    def setNeedClientAuth(self, value):
        self._need_client_auth = bool(value)


@java_class('sun.net.httpserver.SSLStreams$Parameters')
class _SSLStreamsParameters(HttpsParameters):
    def __init__(self, configurator, address):
        HttpsParameters.__init__(self)
        self._configurator = configurator
        self._address = address
        self._parameters = None

    def getClientAddress(self):
        return self._address

    def getHttpsConfigurator(self):
        return self._configurator

    def setSSLParameters(self, parameters):
        self._parameters = parameters

    def getSSLParameters(self):
        return self._parameters


@java_class('com.sun.net.httpserver.spi.HttpServerProvider')
class HttpServerProvider(JavaObject):
    _provider = []
    _lock = threading.Lock()

    def __init__(self, *arguments):
        pass

    def createHttpServer(self, address, backlog):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.spi.HttpServerProvider.createHttpServer')

    def createHttpsServer(self, address, backlog):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.spi.HttpServerProvider.createHttpsServer')

    @staticmethod
    def provider():
        with HttpServerProvider._lock:
            if not HttpServerProvider._provider:
                HttpServerProvider._provider.append(_load_provider())
            return HttpServerProvider._provider[0]


def _load_provider():
    from onegram.emulation.java_lang_core import System
    name = System.getProperty('com.sun.net.httpserver.HttpServerProvider')
    if name is None:
        return DefaultHttpServerProvider()
    java = jvm.find_class(name)
    if java is None:
        raise ServiceConfigurationError(None, jvm.ClassNotFoundException(name))
    return java.newInstance()


@java_class('sun.net.httpserver.DefaultHttpServerProvider')
class DefaultHttpServerProvider(HttpServerProvider):
    def createHttpServer(self, address, backlog):
        return HttpServerImpl(address, backlog)

    def createHttpsServer(self, address, backlog):
        return HttpsServerImpl(address, backlog)


@java_class('com.sun.net.httpserver.HttpServer')
class HttpServer(JavaObject):
    def __init__(self, *arguments):
        pass

    @staticmethod
    def create(*arguments):
        if not arguments:
            return HttpServerProvider.provider().createHttpServer(None, 0)
        if len(arguments) == 2:
            return HttpServerProvider.provider().createHttpServer(arguments[0], int(arguments[1]))
        return _create_with_context(HttpServer, *arguments)

    def _abstract(self, name):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.HttpServer.' + name)

    def bind(self, address, backlog):
        self._abstract('bind')

    def start(self):
        self._abstract('start')

    def setExecutor(self, executor):
        self._abstract('setExecutor')

    def getExecutor(self):
        self._abstract('getExecutor')

    def stop(self, delay):
        self._abstract('stop')

    def createContext(self, path, *handler):
        self._abstract('createContext')

    def removeContext(self, context):
        self._abstract('removeContext')

    def getAddress(self):
        self._abstract('getAddress')


def _create_with_context(kind, address, backlog, path, handler, *filters):
    _require(path)
    _require(handler)
    if len(filters) == 1 and not isinstance(filters[0], Filter):
        filters = tuple(jcollections._source_items(_require(filters[0])))
    for item in filters:
        _require(item)
    server = kind.create(address, backlog)
    context = server.createContext(path)
    context.setHandler(handler)
    for item in filters:
        context.getFilters().add(item)
    return server


@java_class('com.sun.net.httpserver.HttpsServer')
class HttpsServer(HttpServer):
    @staticmethod
    def create(*arguments):
        if not arguments:
            return HttpServerProvider.provider().createHttpsServer(None, 0)
        if len(arguments) == 2:
            return HttpServerProvider.provider().createHttpsServer(arguments[0], int(arguments[1]))
        return _create_with_context(HttpsServer, *arguments)

    def setHttpsConfigurator(self, configurator):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.HttpsServer.setHttpsConfigurator')

    def getHttpsConfigurator(self):
        raise _exc('java.lang.AbstractMethodError', 'com.sun.net.httpserver.HttpsServer.getHttpsConfigurator')


class _ServerMethods(object):
    _protocol = 'http'

    def __init__(self, address=None, backlog=0):
        self._server = _ServerImpl(self, self._protocol, address, int(backlog))

    def bind(self, address, backlog):
        self._server.bind(address, int(backlog))

    def start(self):
        self._server.start()

    def setExecutor(self, executor):
        self._server.set_executor(executor)

    def getExecutor(self):
        return self._server.executor

    def stop(self, delay):
        self._server.stop(delay)

    def createContext(self, path, *handler):
        if handler:
            if handler[0] is None or path is None:
                raise _exc('java.lang.NullPointerException', 'null handler, or path parameter')
            return self._server.create_context(path, handler[0])
        if path is None:
            raise _exc('java.lang.NullPointerException', 'null path parameter')
        return self._server.create_context(path, None)

    def removeContext(self, context):
        if context is None or isinstance(context, str):
            self._server.remove_context(context)
        else:
            self._server.remove_context_object(context)

    def getAddress(self):
        return self._server.address


@java_class('sun.net.httpserver.HttpServerImpl')
class HttpServerImpl(_ServerMethods, HttpServer):
    _protocol = 'http'


@java_class('sun.net.httpserver.HttpsServerImpl')
class HttpsServerImpl(_ServerMethods, HttpsServer):
    _protocol = 'https'

    def setHttpsConfigurator(self, configurator):
        self._server.set_https_configurator(configurator)

    def getHttpsConfigurator(self):
        return self._server.https_config
