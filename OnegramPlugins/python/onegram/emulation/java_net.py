import ctypes
import errno
import io
import ipaddress
import os
import select
import socket
import struct
import threading
import time

from onegram import host, jcollections, jvm
from onegram.emulation import android_strictmode, java_io
from onegram.emulation.java_io import IOException, InterruptedIOException, Serializable, read_bytes, store_bytes
from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.emulation.java_net_uri import IDN
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _net_exception(name, base):
    return jvm.register(type(name.rsplit('.', 1)[-1], (base,), {'java_name': name, '__module__': __name__}), name)


SocketException = _net_exception('java.net.SocketException', IOException)
ConnectException = _net_exception('java.net.ConnectException', SocketException)
BindException = _net_exception('java.net.BindException', SocketException)
NoRouteToHostException = _net_exception('java.net.NoRouteToHostException', SocketException)
PortUnreachableException = _net_exception('java.net.PortUnreachableException', SocketException)
SocketTimeoutException = _net_exception('java.net.SocketTimeoutException', InterruptedIOException)
UnknownHostException = _net_exception('java.net.UnknownHostException', IOException)
MalformedURLException = _net_exception('java.net.MalformedURLException', IOException)
ProtocolException = _net_exception('java.net.ProtocolException', IOException)
UnknownServiceException = _net_exception('java.net.UnknownServiceException', IOException)


@java_class('java.net.HttpRetryException')
class HttpRetryException(IOException):
    java_name = 'java.net.HttpRetryException'

    def __init__(self, detail, code, location=None):
        IOException.__init__(self, detail)
        self._code = int(code)
        self._location = location

    def responseCode(self):
        return self._code

    def getReason(self):
        return self.getMessage()

    def getLocation(self):
        return self._location


def _main_thread_check():
    android_strictmode.check_network()


def _os_message(error):
    code = getattr(error, 'errno', None)
    if code is None:
        return str(error)
    name = errno.errorcode.get(code, str(code))
    return '%s (%s)' % (name, os.strerror(code))


def socket_error(error, action=None):
    if isinstance(error, jvm.JavaException):
        return error
    if isinstance(error, (socket.timeout, TimeoutError)):
        return SocketTimeoutException('Read timed out' if action in (None, 'read') else action)
    if isinstance(error, socket.gaierror):
        return UnknownHostException(action or str(error))
    prefix = (action + ' failed: ') if action in ('sendto', 'recvfrom', 'bind', 'listen', 'accept', 'connect', 'socket') else ''
    if isinstance(error, ConnectionRefusedError):
        return ConnectException(prefix + _os_message(error))
    if isinstance(error, ConnectionResetError):
        return SocketException('Connection reset')
    if isinstance(error, BrokenPipeError):
        return SocketException(prefix + 'EPIPE (Broken pipe)' if prefix else 'Broken pipe')
    code = getattr(error, 'errno', None)
    if code == errno.EADDRINUSE:
        return BindException(prefix + _os_message(error))
    if code in (errno.ENETUNREACH, errno.EHOSTUNREACH):
        return NoRouteToHostException(prefix + _os_message(error)) if code == errno.EHOSTUNREACH else ConnectException(prefix + _os_message(error))
    if code == errno.EBADF:
        return SocketException('Socket closed')
    return SocketException(prefix + _os_message(error))


@java_class('java.net.InetAddress')
class InetAddress(Serializable):
    def __init__(self, *arguments):
        raise _exc('java.lang.IllegalAccessError', 'java.net.InetAddress')

    @classmethod
    def _make(cls, address, host=None, original=None):
        if len(address) == 4:
            instance = Inet4Address.__new__(Inet4Address)
        else:
            instance = Inet6Address.__new__(Inet6Address)
            instance._scope = 0
            instance._interface = None
        instance._address = bytes(address)
        instance._host = host
        instance._original = original
        return instance

    @staticmethod
    def _literal(text):
        text = str(text)
        if text.startswith('[') and text.endswith(']'):
            text = text[1:-1]
        scope = None
        if '%' in text:
            text, _, scope = text.partition('%')
        try:
            if ':' in text:
                return ipaddress.IPv6Address(text).packed, scope
            parts = text.split('.')
            if len(parts) == 4 and all(part.isdigit() and len(part) <= 3 for part in parts):
                return ipaddress.IPv4Address(text).packed, None
        except ValueError:
            return None, None
        return None, None

    @staticmethod
    def getByName(host):
        return InetAddress.getAllByName(host)[0]

    @staticmethod
    def getAllByName(host):
        if host is None or not str(host):
            return jvm.array_type(InetAddress)([Inet6Address.LOOPBACK, Inet4Address.LOOPBACK])
        host = str(host)
        bracketed = host.startswith('[')
        if bracketed and (len(host) <= 2 or not host.endswith(']')):
            raise UnknownHostException(host + ': invalid IPv6 address')
        literal, scope = InetAddress._literal(host)
        if literal is not None and (not bracketed or len(literal) == 16):
            address = InetAddress._make(literal)
            if scope is not None and isinstance(address, Inet6Address):
                address._apply_scope(scope)
            return jvm.array_type(InetAddress)([address])
        if bracketed:
            raise UnknownHostException(host + ': invalid IPv6 address')
        _main_thread_check()
        try:
            results = socket.getaddrinfo(IDN.toASCII(host), None, 0, socket.SOCK_STREAM, 0, socket.AI_ADDRCONFIG)
        except socket.gaierror:
            raise UnknownHostException('Unable to resolve host "%s": No address associated with hostname' % host)
        except UnicodeError:
            raise UnknownHostException('Unable to resolve host "%s": No address associated with hostname' % host)
        addresses = []
        seen = set()
        for family, _kind, _protocol, _canonical, sockaddr in results:
            packed = socket.inet_pton(family, sockaddr[0].split('%')[0])
            if packed in seen:
                continue
            seen.add(packed)
            address = InetAddress._make(packed, host)
            if family == socket.AF_INET6 and len(sockaddr) > 3:
                address._scope = sockaddr[3]
            addresses.append(address)
        if not addresses:
            raise UnknownHostException('Unable to resolve host "%s": No address associated with hostname' % host)
        return jvm.array_type(InetAddress)(addresses)

    @staticmethod
    def getByAddress(*arguments):
        host = None
        if len(arguments) == 2:
            host, raw = arguments
        else:
            raw = arguments[0]
        if raw is None:
            raise UnknownHostException('addr is of illegal length')
        data = read_bytes(raw, 0, len(raw))
        if len(data) == 16 and data[:12] == b'\x00' * 10 + b'\xff\xff':
            data = data[12:]
        if len(data) not in (4, 16):
            raise UnknownHostException('addr is of illegal length')
        return InetAddress._make(data, None if host is None else str(host), None if host is None else str(host))

    @staticmethod
    def getLocalHost():
        name = socket.gethostname() or 'localhost'
        try:
            return InetAddress._make(InetAddress.getAllByName(name)[0]._address, name)
        except UnknownHostException:
            return InetAddress._make(b'\x7f\x00\x00\x01', name)

    @staticmethod
    def getLoopbackAddress():
        return Inet6Address.LOOPBACK

    @staticmethod
    def isNumeric(text):
        return InetAddress._literal(text)[0] is not None

    @staticmethod
    def parseNumericAddress(text):
        literal, scope = InetAddress._literal(text)
        if literal is None:
            raise _exc('java.lang.IllegalArgumentException', 'Not a numeric address: ' + str(text))
        return InetAddress._make(literal)

    def getAddress(self):
        return jvm.array_type('byte')([value - 256 if value > 127 else value for value in self._address])

    def getHostAddress(self):
        if len(self._address) == 4:
            return socket.inet_ntop(socket.AF_INET, self._address)
        text = socket.inet_ntop(socket.AF_INET6, self._address)
        if getattr(self, '_scope', 0):
            text += '%' + (self._interface_name() or str(self._scope))
        return text

    def _family(self):
        return socket.AF_INET if len(self._address) == 4 else socket.AF_INET6

    def _sockaddr(self, port):
        if len(self._address) == 4:
            return (self.getHostAddress(), port)
        return (socket.inet_ntop(socket.AF_INET6, self._address), port, 0, getattr(self, '_scope', 0))

    def getHostName(self):
        if self._host is None:
            self._host = self._reverse()
        return self._host

    def getCanonicalHostName(self):
        return self._reverse()

    def _reverse(self):
        _main_thread_check()
        try:
            return socket.gethostbyaddr(self.getHostAddress())[0]
        except (OSError, UnicodeError):
            return self.getHostAddress()

    def isReachable(self, *arguments):
        timeout = int(arguments[-1])
        if timeout < 0:
            raise _exc('java.lang.IllegalArgumentException', 'timeout < 0')
        _main_thread_check()
        probe = socket.socket(self._family(), socket.SOCK_STREAM)
        probe.settimeout(timeout / 1000.0 if timeout else None)
        try:
            probe.connect(self._sockaddr(7))
            return True
        except ConnectionRefusedError:
            return True
        except OSError:
            return False
        finally:
            probe.close()

    def isAnyLocalAddress(self):
        return not any(self._address)

    def isLoopbackAddress(self):
        if len(self._address) == 4:
            return self._address[0] == 127
        return self._address == b'\x00' * 15 + b'\x01'

    def isLinkLocalAddress(self):
        if len(self._address) == 4:
            return self._address[0] == 169 and self._address[1] == 254
        return self._address[0] == 0xfe and (self._address[1] & 0xc0) == 0x80

    def isSiteLocalAddress(self):
        if len(self._address) == 4:
            first, second = self._address[0], self._address[1]
            return first == 10 or (first == 172 and (second & 0xf0) == 16) or (first == 192 and second == 168)
        return self._address[0] == 0xfe and (self._address[1] & 0xc0) == 0xc0

    def isMulticastAddress(self):
        if len(self._address) == 4:
            return (self._address[0] & 0xf0) == 0xe0
        return self._address[0] == 0xff

    def _multicast_scope(self, ipv4_check, ipv6_scope):
        if not self.isMulticastAddress():
            return False
        if len(self._address) == 4:
            return ipv4_check(self._address)
        return (self._address[1] & 0x0f) == ipv6_scope

    def isMCGlobal(self):
        return self._multicast_scope(lambda value: 224 <= value[0] <= 238 and not (value[0] == 224 and value[1] == 0 and value[2] == 0), 0xe)

    def isMCLinkLocal(self):
        return self._multicast_scope(lambda value: value[:3] == b'\xe0\x00\x00', 0x2)

    def isMCNodeLocal(self):
        return self._multicast_scope(lambda value: False, 0x1)

    def isMCOrgLocal(self):
        return self._multicast_scope(lambda value: value[0] == 239 and 192 <= value[1] <= 195, 0x8)

    def isMCSiteLocal(self):
        return self._multicast_scope(lambda value: value[0] == 239 and value[1] == 255, 0x5)

    def equals(self, other):
        return isinstance(other, InetAddress) and other._address == self._address

    def hashCode(self):
        if len(self._address) == 4:
            return jcollections._int32(int.from_bytes(self._address, 'big'))
        total = 0
        for start in range(0, 16, 4):
            component = 0
            for byte in self._address[start:start + 4]:
                component = jcollections._int32((component << 8) + (byte - 256 if byte > 127 else byte))
            total = jcollections._int32(total + component)
        return total

    def toString(self):
        return (self._host or '') + '/' + self.getHostAddress()


@java_class('java.net.Inet4Address')
class Inet4Address(InetAddress):
    pass


@java_class('java.net.Inet6Address')
class Inet6Address(InetAddress):
    @staticmethod
    def getByAddress(host, raw, scope):
        data = read_bytes(raw, 0, len(raw))
        if len(data) != 16:
            raise UnknownHostException('addr is of illegal length')
        address = InetAddress._make(data, None if host is None else str(host))
        if isinstance(scope, int):
            if scope < 0:
                raise UnknownHostException('scope_id is negative')
            address._scope = int(scope)
        elif scope is not None:
            address._scope = scope.getIndex()
            address._interface = scope
        return address

    def _apply_scope(self, scope):
        if scope.isdigit():
            self._scope = int(scope)
        else:
            try:
                self._scope = socket.if_nametoindex(scope)
            except OSError:
                raise UnknownHostException('no such interface ' + scope)

    def _interface_name(self):
        try:
            return socket.if_indextoname(self._scope)
        except OSError:
            return None

    def getScopeId(self):
        return self._scope

    def getScopedInterface(self):
        if self._interface is None and self._scope:
            self._interface = NetworkInterface.getByIndex(self._scope)
        return self._interface

    def isIPv4CompatibleAddress(self):
        return self._address[:12] == b'\x00' * 12 and any(self._address[12:])


Inet4Address.ANY = InetAddress._make(b'\x00\x00\x00\x00', None)
Inet4Address.ALL = InetAddress._make(b'\xff\xff\xff\xff', None)
Inet4Address.LOOPBACK = InetAddress._make(b'\x7f\x00\x00\x01', 'localhost')
Inet6Address.ANY = InetAddress._make(b'\x00' * 16, None)
Inet6Address.LOOPBACK = InetAddress._make(b'\x00' * 15 + b'\x01', 'localhost')


@java_class('java.net.SocketAddress')
class SocketAddress(Serializable):
    pass


@java_class('java.net.InetSocketAddress')
class InetSocketAddress(SocketAddress):
    def __init__(self, *arguments):
        if len(arguments) == 1:
            host, port = None, arguments[0]
        else:
            host, port = arguments
        port = int(port)
        if port < 0 or port > 0xffff:
            raise _exc('java.lang.IllegalArgumentException', 'port out of range:%d' % port)
        self._port = port
        if host is None or isinstance(host, InetAddress):
            self._address = host if host is not None else Inet6Address.ANY
            self._hostname = None
            return
        host = str(host)
        self._hostname = host
        try:
            self._address = InetAddress.getByName(host)
        except UnknownHostException:
            self._address = None

    @staticmethod
    def createUnresolved(host, port):
        if host is None:
            raise _exc('java.lang.IllegalArgumentException', 'hostname can\'t be null')
        port = int(port)
        if port < 0 or port > 0xffff:
            raise _exc('java.lang.IllegalArgumentException', 'port out of range:%d' % port)
        result = InetSocketAddress.__new__(InetSocketAddress)
        result._port = port
        result._hostname = str(host)
        result._address = None
        return result

    def getPort(self):
        return self._port

    def getAddress(self):
        return self._address

    def getHostName(self):
        if self._hostname is not None:
            return self._hostname
        return self._address.getHostName() if self._address is not None else None

    def getHostString(self):
        if self._hostname is not None:
            return self._hostname
        if self._address is not None:
            return self._address._host if self._address._host is not None else self._address.getHostAddress()
        return None

    def isUnresolved(self):
        return self._address is None

    def equals(self, other):
        if not isinstance(other, InetSocketAddress) or other._port != self._port:
            return False
        if self._address is not None:
            return self._address.equals(other._address)
        return other._address is None and other._hostname == self._hostname

    def hashCode(self):
        if self._address is not None:
            return jcollections._int32(self._address.hashCode() + self._port)
        return jcollections._int32(jcollections._string_hash(self._hostname.lower()) + self._port)

    def toString(self):
        if self._address is None:
            return self._hostname + '/<unresolved>:%d' % self._port
        text = self._address.toString()
        if isinstance(self._address, Inet6Address):
            host, _, address = text.partition('/')
            text = host + '/[' + address + ']'
        return text + ':%d' % self._port


def _peer_address(family, text):
    raw = socket.inet_pton(family, text.split('%')[0])
    if len(raw) == 16 and raw[:12] == b'\x00' * 10 + b'\xff\xff':
        raw = raw[12:]
    return InetAddress._make(raw)


_ipv6_state = []


def ipv6_supported():
    if not _ipv6_state:
        try:
            probe = socket.socket(socket.AF_INET6, socket.SOCK_DGRAM)
            probe.close()
            _ipv6_state.append(True)
        except OSError:
            _ipv6_state.append(False)
    return _ipv6_state[0]


def default_family():
    return socket.AF_INET6 if ipv6_supported() else socket.AF_INET


def bindable(address):
    if len(address._address) == 16 and not ipv6_supported() and address.isAnyLocalAddress():
        return Inet4Address.ANY
    return address


def _socket_address(value):
    if isinstance(value, InetSocketAddress):
        return value
    if value is None:
        return None
    raise _exc('java.lang.IllegalArgumentException', 'Unsupported address type')


class _IfAddrs(ctypes.Structure):
    pass


_IfAddrs._fields_ = [('next', ctypes.POINTER(_IfAddrs)), ('name', ctypes.c_char_p), ('flags', ctypes.c_uint), ('addr', ctypes.c_void_p),
                     ('netmask', ctypes.c_void_p), ('destination', ctypes.c_void_p), ('data', ctypes.c_void_p)]
_DARWIN = host.DARWIN
_IFF_UP = 0x1
_IFF_BROADCAST = 0x2
_IFF_LOOPBACK = 0x8
_IFF_POINTOPOINT = 0x10
_IFF_MULTICAST = 0x8000 if _DARWIN else 0x1000


def _sockaddr_family(pointer):
    if not pointer:
        return None
    raw = ctypes.string_at(pointer, 2)
    return raw[1] if _DARWIN else struct.unpack('=H', raw)[0]


def _sockaddr_address(pointer):
    family = _sockaddr_family(pointer)
    if family == socket.AF_INET:
        return ctypes.string_at(pointer + 4, 4), 0
    if family == socket.AF_INET6:
        raw = ctypes.string_at(pointer, 28)
        return raw[8:24], struct.unpack('=I', raw[24:28])[0]
    return None, 0


def _interfaces():
    library = ctypes.CDLL(None, use_errno=True)
    head = ctypes.POINTER(_IfAddrs)()
    if library.getifaddrs(ctypes.byref(head)) != 0:
        raise SocketException(_os_message(OSError(ctypes.get_errno(), os.strerror(ctypes.get_errno()))))
    found = {}
    try:
        current = head
        while current:
            item = current.contents
            name = item.name.decode('utf-8', 'replace')
            record = found.setdefault(name, {'flags': item.flags, 'addresses': []})
            record['flags'] |= item.flags
            address, scope = _sockaddr_address(item.addr)
            if address is not None:
                netmask, _scope = _sockaddr_address(item.netmask)
                broadcast = None
                if len(address) == 4 and item.flags & _IFF_BROADCAST and item.destination:
                    broadcast, _scope = _sockaddr_address(item.destination)
                prefix = bin(int.from_bytes(netmask, 'big')).count('1') if netmask else 0
                record['addresses'].append((address, scope, prefix, broadcast))
            current = item.next
    finally:
        library.freeifaddrs(head)
    return found


@java_class('java.net.InterfaceAddress')
class InterfaceAddress(JavaObject):
    def __init__(self, address, broadcast, prefix):
        self._address = address
        self._broadcast = broadcast
        self._prefix = int(prefix)

    def getAddress(self):
        return self._address

    def getBroadcast(self):
        return self._broadcast

    def getNetworkPrefixLength(self):
        return self._prefix

    def equals(self, other):
        return isinstance(other, InterfaceAddress) and other._address.equals(self._address) and other._prefix == self._prefix and jcollections.jequals(other._broadcast, self._broadcast)

    def hashCode(self):
        return jcollections._int32(self._address.hashCode() + (self._broadcast.hashCode() if self._broadcast is not None else 0) + self._prefix)

    def toString(self):
        return '%s/%d [%s]' % (self._address.toString(), self._prefix, jcollections.jstr(self._broadcast))


@java_class('java.net.NetworkInterface')
class NetworkInterface(JavaObject):
    def __init__(self, name, record):
        self._name = name
        self._flags = record['flags']
        self._records = record['addresses']
        try:
            self._index = socket.if_nametoindex(name)
        except OSError:
            self._index = -1

    @staticmethod
    def getNetworkInterfaces():
        interfaces = [NetworkInterface(name, record) for name, record in _interfaces().items()]
        return jcollections.Enumeration(interfaces)

    @staticmethod
    def networkInterfaces():
        from onegram import jstreams
        return jstreams.Stream(iter([NetworkInterface(name, record) for name, record in _interfaces().items()]))

    @staticmethod
    def getByName(name):
        if name is None:
            raise _exc('java.lang.NullPointerException', 'name == null')
        record = _interfaces().get(str(name))
        return None if record is None else NetworkInterface(str(name), record)

    @staticmethod
    def getByIndex(index):
        if int(index) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Interface index can\'t be negative')
        try:
            name = socket.if_indextoname(int(index))
        except OSError:
            return None
        return NetworkInterface.getByName(name)

    @staticmethod
    def getByInetAddress(address):
        if address is None:
            raise _exc('java.lang.NullPointerException', 'address == null')
        for name, record in _interfaces().items():
            if any(raw == address._address for raw, _scope, _prefix, _broadcast in record['addresses']):
                return NetworkInterface(name, record)
        return None

    def _address_objects(self):
        result = []
        for raw, scope, prefix, broadcast in self._records:
            address = InetAddress._make(raw)
            if isinstance(address, Inet6Address):
                address._scope = scope
                address._interface = self
            result.append((address, prefix, None if broadcast is None else InetAddress._make(broadcast)))
        return result

    def getName(self):
        return self._name

    def getDisplayName(self):
        return self._name

    def getIndex(self):
        return self._index

    def getInetAddresses(self):
        return jcollections.Enumeration([address for address, _prefix, _broadcast in self._address_objects()])

    def inetAddresses(self):
        from onegram import jstreams
        return jstreams.Stream(iter([address for address, _prefix, _broadcast in self._address_objects()]))

    def getInterfaceAddresses(self):
        return jcollections.ArrayList(InterfaceAddress(address, broadcast, prefix) for address, prefix, broadcast in self._address_objects())

    def getSubInterfaces(self):
        return jcollections.Enumeration([])

    def getParent(self):
        return None

    def isUp(self):
        return bool(self._flags & _IFF_UP)

    def isLoopback(self):
        return bool(self._flags & _IFF_LOOPBACK)

    def isPointToPoint(self):
        return bool(self._flags & _IFF_POINTOPOINT)

    def supportsMulticast(self):
        return bool(self._flags & _IFF_MULTICAST)

    def isVirtual(self):
        return False

    def getHardwareAddress(self):
        return None

    def getMTU(self):
        import fcntl
        request = 0xc0206933 if _DARWIN else 0x8921
        probe = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            packed = struct.pack('16si', self._name.encode('utf-8')[:15], 0) + bytes(16)
            result = fcntl.ioctl(probe.fileno(), request, packed)
            return struct.unpack('i', result[16:20])[0]
        except OSError as error:
            raise socket_error(error)
        finally:
            probe.close()

    def equals(self, other):
        return isinstance(other, NetworkInterface) and other._name == self._name

    def hashCode(self):
        return jcollections._string_hash(self._name)

    def toString(self):
        return 'name:%s (%s)' % (self._name, self._name)


@java_class('java.net.Proxy$Type')
class _ProxyType(Enum):
    pass


define_enum(_ProxyType, ('DIRECT', 'HTTP', 'SOCKS'))


@java_class('java.net.Proxy')
class Proxy(JavaObject):
    Type = _ProxyType

    def __init__(self, kind, address):
        if kind is _ProxyType.DIRECT or not isinstance(address, InetSocketAddress):
            raise _exc('java.lang.IllegalArgumentException', 'type ' + kind.name() + ' is not compatible with address ' + jcollections.jstr(address))
        self._type = kind
        self._address = address

    def type(self):
        return self._type

    def address(self):
        return self._address

    def equals(self, other):
        return isinstance(other, Proxy) and other._type is self._type and jcollections.jequals(other._address, self._address)

    def hashCode(self):
        if self._address is None:
            return self._type.hashCode()
        return jcollections._int32(self._type.hashCode() + self._address.hashCode())

    def toString(self):
        if self._type is _ProxyType.DIRECT:
            return 'DIRECT'
        return self._type.name() + ' @ ' + self._address.toString()


Proxy.NO_PROXY = Proxy.__new__(Proxy)
Proxy.NO_PROXY._type = _ProxyType.DIRECT
Proxy.NO_PROXY._address = None


def _property(name):
    from onegram.emulation.java_lang_core import System
    return System.getProperty(name)


@java_class('java.net.ProxySelector')
class ProxySelector(JavaObject):
    _default = [None]

    @staticmethod
    def getDefault():
        if ProxySelector._default[0] is None:
            ProxySelector._default[0] = _DefaultProxySelector()
        return ProxySelector._default[0]

    @staticmethod
    def setDefault(selector):
        ProxySelector._default[0] = selector

    @staticmethod
    def of(address):
        return _FixedProxySelector(address)

    def select(self, uri):
        raise _exc('java.lang.AbstractMethodError', 'java.net.ProxySelector.select')

    def connectFailed(self, uri, address, error):
        raise _exc('java.lang.AbstractMethodError', 'java.net.ProxySelector.connectFailed')


class _DefaultProxySelector(ProxySelector):
    def select(self, uri):
        if uri is None:
            raise _exc('java.lang.IllegalArgumentException', 'uri == null')
        scheme = (uri.getScheme() or '').lower()
        host = uri.getHost() or ''
        for prefix in (('http',) if scheme == 'http' else ('https',) if scheme in ('https', 'wss') else ('ftp',) if scheme == 'ftp' else ()):
            proxy_host = _property(prefix + '.proxyHost')
            if proxy_host and not self._excluded(host, _property(prefix + '.nonProxyHosts') or _property('http.nonProxyHosts')):
                port = int(_property(prefix + '.proxyPort') or (443 if prefix == 'https' else 80))
                return jcollections.ArrayList([Proxy(_ProxyType.HTTP, InetSocketAddress.createUnresolved(proxy_host, port))])
        socks = _property('socksProxyHost')
        if socks:
            port = int(_property('socksProxyPort') or 1080)
            return jcollections.ArrayList([Proxy(_ProxyType.SOCKS, InetSocketAddress.createUnresolved(socks, port))])
        return jcollections.ArrayList([Proxy.NO_PROXY])

    @staticmethod
    def _excluded(host, patterns):
        if not patterns:
            return False
        import fnmatch
        return any(fnmatch.fnmatch(host.lower(), pattern.strip().lower()) for pattern in patterns.split('|') if pattern.strip())

    def connectFailed(self, uri, address, error):
        if uri is None or address is None or error is None:
            raise _exc('java.lang.IllegalArgumentException')


class _FixedProxySelector(ProxySelector):
    def __init__(self, address):
        self._proxy = Proxy(_ProxyType.HTTP, address) if address is not None else Proxy.NO_PROXY

    def select(self, uri):
        return jcollections.ArrayList([self._proxy])

    def connectFailed(self, uri, address, error):
        return None


jvm.register(_DefaultProxySelector, 'sun.net.spi.DefaultProxySelector')
jvm.register(_FixedProxySelector, 'java.net.ProxySelector$StaticProxySelector')


@java_class('java.net.PasswordAuthentication')
class PasswordAuthentication(JavaObject):
    def __init__(self, user, password):
        self._user = user
        self._password = None if password is None else list(password)

    def getUserName(self):
        return self._user

    def getPassword(self):
        return None if self._password is None else jvm.array_type('char')(list(self._password))


@java_class('java.net.Authenticator$RequestorType')
class _RequestorType(Enum):
    pass


define_enum(_RequestorType, ('PROXY', 'SERVER'))


@java_class('java.net.Authenticator')
class Authenticator(JavaObject):
    RequestorType = _RequestorType
    _default = [None]
    _lock = threading.Lock()

    @staticmethod
    def setDefault(authenticator):
        Authenticator._default[0] = authenticator

    @staticmethod
    def getDefault():
        return Authenticator._default[0]

    @staticmethod
    def requestPasswordAuthentication(*arguments):
        values = list(arguments)
        chosen = values.pop(0) if len(values) == 9 else None
        if len(values) == 5:
            values.insert(0, None)
        if len(values) == 6:
            values.extend((None, _RequestorType.SERVER))
        if len(values) != 8:
            raise _exc('java.lang.IllegalArgumentException', 'wrong number of arguments')
        authenticator = chosen if chosen is not None else Authenticator._default[0]
        if authenticator is None:
            return None
        return authenticator.requestPasswordAuthenticationInstance(*values)

    def requestPasswordAuthenticationInstance(self, host, site, port, protocol, prompt, scheme, url, kind):
        with Authenticator._lock:
            self._requesting = (host, site, port, protocol, prompt, scheme, url, kind or _RequestorType.SERVER)
            try:
                return self.getPasswordAuthentication()
            finally:
                self._requesting = None

    def _requested(self, index):
        values = getattr(self, '_requesting', None)
        return None if values is None else values[index]

    def getRequestingHost(self):
        return self._requested(0)

    def getRequestingSite(self):
        return self._requested(1)

    def getRequestingPort(self):
        value = self._requested(2)
        return -1 if value is None else value

    def getRequestingProtocol(self):
        return self._requested(3)

    def getRequestingPrompt(self):
        return self._requested(4)

    def getRequestingScheme(self):
        return self._requested(5)

    def getRequestingURL(self):
        return self._requested(6)

    def getRequestorType(self):
        return self._requested(7)

    def getPasswordAuthentication(self):
        return None


class _SocketRaw(io.RawIOBase):
    def __init__(self, owner):
        self._owner = owner

    def readable(self):
        return True

    def readinto(self, buffer):
        data = self._owner._receive(len(buffer))
        buffer[:len(data)] = data
        return len(data)


class _SocketInputStream(java_io.InputStream):
    def __init__(self, owner):
        self._owner = owner
        self._eof = False

    def read(self, *arguments):
        owner = self._owner
        if owner._closed:
            raise SocketException('Socket closed')
        if not arguments:
            data = owner._receive(1)
            return data[0] if data else -1
        buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
        if offset < 0 or length < 0 or offset + length > len(buffer):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; regionStart=%d; regionLength=%d' % (len(buffer), offset, length))
        if length == 0:
            return 0
        data = owner._receive(length)
        if not data:
            return -1
        store_bytes(buffer, offset, data)
        return len(data)

    def _read_chunk(self, size):
        if self._owner._closed:
            raise SocketException('Socket closed')
        return self._owner._receive(size)

    def available(self):
        return self._owner._available()

    def close(self):
        self._owner.close()


class _SocketOutputStream(java_io.OutputStream):
    def __init__(self, owner):
        self._owner = owner

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self._owner._send(bytes((arguments[0] & 0xff,)))
            return
        buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
        if offset < 0 or length < 0 or offset + length > len(buffer):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; regionStart=%d; regionLength=%d' % (len(buffer), offset, length))
        if length:
            self._owner._send(read_bytes(buffer, offset, length))

    def write_python(self, data):
        if data:
            self._owner._send(bytes(data))

    def flush(self):
        if self._owner._closed:
            raise SocketException('Socket closed')

    def close(self):
        self._owner.close()


_socket_factory = [None]


@java_class('java.net.Socket')
class Socket(java_io.Closeable):
    def __init__(self, *arguments):
        self._init_state()
        if not arguments:
            return
        if len(arguments) == 1 and isinstance(arguments[0], Proxy):
            proxy = arguments[0]
            if proxy._type is _ProxyType.HTTP:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid Proxy')
            self._proxy = proxy
            return
        host, port = arguments[0], int(arguments[1])
        local_address = arguments[2] if len(arguments) > 2 and not isinstance(arguments[2], bool) else None
        local_port = int(arguments[3]) if len(arguments) > 3 else 0
        endpoint = InetSocketAddress(host if isinstance(host, InetAddress) else InetAddress.getByName(host), port)
        if local_address is not None or local_port:
            self.bind(InetSocketAddress(local_address, local_port))
        self.connect(endpoint)

    def _init_state(self):
        self._sock = None
        self._proxy = None
        self._timeout = 0
        self._connected = False
        self._bound = False
        self._closed = False
        self._input_shutdown = False
        self._output_shutdown = False
        self._remote = None
        self._local = None
        self._input = None
        self._output = None
        self._lock = threading.RLock()
        self._options = {}
        self._pending = b''

    def _create(self, family):
        if self._sock is None:
            try:
                self._sock = socket.socket(family, socket.SOCK_STREAM)
            except OSError as error:
                raise socket_error(error, 'socket')
            for option, value in self._options.items():
                self._apply_option(option, value)
        return self._sock

    def _apply_option(self, option, value):
        level, name = option
        self._sock.setsockopt(level, name, value)

    def bind(self, endpoint):
        if self._closed:
            raise SocketException('Socket is closed')
        if self._bound:
            raise SocketException('Already bound')
        endpoint = _socket_address(endpoint)
        if endpoint is not None and endpoint.isUnresolved():
            raise SocketException('Unresolved address')
        address = bindable(endpoint.getAddress() if endpoint is not None else Inet6Address.ANY)
        port = endpoint.getPort() if endpoint is not None else 0
        sock = self._create(address._family())
        try:
            sock.bind(address._sockaddr(port))
        except OSError as error:
            raise socket_error(error, 'bind')
        self._bound = True

    def connect(self, endpoint, timeout=0):
        if endpoint is None:
            raise _exc('java.lang.IllegalArgumentException', 'connect: The address can\'t be null')
        timeout = int(timeout)
        if timeout < 0:
            raise _exc('java.lang.IllegalArgumentException', 'connect: timeout can\'t be negative')
        if self._closed:
            raise SocketException('Socket is closed')
        if self._connected:
            raise SocketException('already connected')
        if not isinstance(endpoint, InetSocketAddress):
            raise _exc('java.lang.IllegalArgumentException', 'Unsupported address type')
        _main_thread_check()
        if self._proxy is not None and self._proxy._type is _ProxyType.SOCKS:
            self._connect_socks(endpoint, timeout)
        else:
            if endpoint.isUnresolved():
                raise UnknownHostException(endpoint.getHostName())
            self._connect_direct(endpoint.getAddress(), endpoint.getPort(), timeout)
        self._remote = endpoint
        self._connected = True
        self._bound = True

    def _connect_direct(self, address, port, timeout):
        sock = self._create(address._family())
        started = time.monotonic()
        sock.settimeout(timeout / 1000.0 if timeout else None)
        try:
            sock.connect(address._sockaddr(port))
        except OSError as error:
            local = self._local_description()
            elapsed = int((time.monotonic() - started) * 1000)
            self._abort()
            detail = 'failed to connect to %s (port %d) from %s (port %d) after %dms' % (address.toString(), port, local[0], local[1], elapsed)
            if isinstance(error, (socket.timeout, TimeoutError)):
                raise SocketTimeoutException(detail)
            failure = socket_error(error)
            if isinstance(failure, (ConnectException, NoRouteToHostException)):
                raise type(failure)(detail + ': isConnected failed: ' + _os_message(error))
            raise failure
        finally:
            if self._sock is not None:
                self._sock.settimeout(None)

    def _local_description(self):
        name = self._sockname()
        if name is None:
            return ('/::' if self._sock is not None and self._sock.family == socket.AF_INET6 else '/0.0.0.0'), 0
        return '/' + name[0], name[1]

    def _connect_socks(self, endpoint, timeout):
        proxy_address = self._proxy.address()
        target = proxy_address if not proxy_address.isUnresolved() else InetSocketAddress(proxy_address.getHostName(), proxy_address.getPort())
        if target.isUnresolved():
            raise UnknownHostException(proxy_address.getHostName())
        self._connect_direct(target.getAddress(), target.getPort(), timeout)
        self._connected = True
        try:
            _socks_handshake(self, endpoint)
        except BaseException:
            self._connected = False
            self._abort()
            raise

    def _abort(self):
        if self._sock is not None:
            try:
                self._sock.close()
            except OSError:
                pass
            self._sock = None

    def _wait_readable(self):
        sock = self._sock
        pending = getattr(sock, 'pending', None)
        if pending is not None and pending():
            return
        if self._timeout:
            ready, _, _ = select.select([sock], [], [], self._timeout / 1000.0)
            if not ready:
                raise SocketTimeoutException('Read timed out')

    def _receive(self, size):
        if self._pending:
            data, self._pending = self._pending[:size], self._pending[size:]
            return data
        if not self._connected:
            raise SocketException('Socket is not connected')
        if self._input_shutdown:
            return b''
        _main_thread_check()
        try:
            self._wait_readable()
            return self._sock.recv(size)
        except jvm.JavaException:
            raise
        except OSError as error:
            if self._closed:
                raise SocketException('Socket closed')
            raise socket_error(error, 'recvfrom')

    def _send(self, data):
        if self._closed:
            raise SocketException('Socket closed')
        if self._output_shutdown:
            raise SocketException('Socket output is shutdown')
        _main_thread_check()
        try:
            self._sock.sendall(data)
        except OSError as error:
            raise socket_error(error, 'sendto')

    def _available(self):
        if self._closed:
            raise SocketException('Socket closed')
        if self._pending:
            return len(self._pending)
        pending = getattr(self._sock, 'pending', None)
        if pending is not None and pending():
            return pending()
        try:
            import fcntl
            import termios
            raw = fcntl.ioctl(self._sock.fileno(), termios.FIONREAD, b'\x00\x00\x00\x00')
            return struct.unpack('i', raw)[0]
        except (ImportError, OSError, AttributeError):
            return 0

    def makefile(self, mode='rb', buffering=None):
        return io.BufferedReader(_SocketRaw(self))

    def getInputStream(self):
        if self._closed:
            raise SocketException('Socket is closed')
        if not self._connected:
            raise SocketException('Socket is not connected')
        if self._input_shutdown:
            raise SocketException('Socket input is shutdown')
        if self._input is None:
            self._input = _SocketInputStream(self)
        return self._input

    def getOutputStream(self):
        if self._closed:
            raise SocketException('Socket is closed')
        if not self._connected:
            raise SocketException('Socket is not connected')
        if self._output_shutdown:
            raise SocketException('Socket output is shutdown')
        if self._output is None:
            self._output = _SocketOutputStream(self)
        return self._output

    def shutdownInput(self):
        if self._closed:
            raise SocketException('Socket is closed')
        if not self._connected:
            raise SocketException('Socket is not connected')
        if self._input_shutdown:
            raise SocketException('Socket input is already shutdown')
        try:
            self._sock.shutdown(socket.SHUT_RD)
        except OSError:
            pass
        self._input_shutdown = True

    def shutdownOutput(self):
        if self._closed:
            raise SocketException('Socket is closed')
        if not self._connected:
            raise SocketException('Socket is not connected')
        if self._output_shutdown:
            raise SocketException('Socket output is already shutdown')
        try:
            self._sock.shutdown(socket.SHUT_WR)
        except OSError as error:
            raise socket_error(error)
        self._output_shutdown = True

    def close(self):
        with self._lock:
            if self._closed:
                return
            self._closed = True
            sock = self._sock
        if sock is not None:
            try:
                sock.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            try:
                sock.close()
            except OSError:
                pass

    def isConnected(self):
        return self._connected

    def isBound(self):
        return self._bound

    def isClosed(self):
        return self._closed

    def isInputShutdown(self):
        return self._input_shutdown

    def isOutputShutdown(self):
        return self._output_shutdown

    def _sockname(self):
        if self._sock is None or self._closed:
            return None
        try:
            return self._sock.getsockname()
        except OSError:
            return None

    def getInetAddress(self):
        if not self._connected or self._remote is None:
            return None
        return self._remote.getAddress()

    def getPort(self):
        return self._remote.getPort() if self._connected and self._remote is not None else 0

    def getLocalAddress(self):
        name = self._sockname()
        if name is None:
            return Inet6Address.ANY
        return InetAddress._make(socket.inet_pton(self._sock.family, name[0].split('%')[0]))

    def getLocalPort(self):
        name = self._sockname()
        if not self._bound or name is None:
            return -1
        return name[1]

    def getRemoteSocketAddress(self):
        return self._remote if self._connected else None

    def getLocalSocketAddress(self):
        if not self._bound:
            return None
        return InetSocketAddress(self.getLocalAddress(), max(self.getLocalPort(), 0))

    def getChannel(self):
        return None

    def _check_open(self):
        if self._closed:
            raise SocketException('Socket is closed')

    def _set_option(self, level, name, value):
        self._check_open()
        self._options[(level, name)] = value
        if self._sock is not None:
            try:
                self._sock.setsockopt(level, name, value)
            except OSError as error:
                raise socket_error(error)

    def _get_option(self, level, name, default=0):
        self._check_open()
        if self._sock is None:
            return self._options.get((level, name), default)
        try:
            return self._sock.getsockopt(level, name)
        except OSError as error:
            raise socket_error(error)

    def setSoTimeout(self, timeout):
        self._check_open()
        timeout = int(timeout)
        if timeout < 0:
            raise _exc('java.lang.IllegalArgumentException', 'timeout can\'t be negative')
        self._timeout = timeout

    def getSoTimeout(self):
        self._check_open()
        return self._timeout

    def setTcpNoDelay(self, value):
        self._set_option(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1 if value else 0)

    def getTcpNoDelay(self):
        return bool(self._get_option(socket.IPPROTO_TCP, socket.TCP_NODELAY))

    def setKeepAlive(self, value):
        self._set_option(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1 if value else 0)

    def getKeepAlive(self):
        return bool(self._get_option(socket.SOL_SOCKET, socket.SO_KEEPALIVE))

    def setReuseAddress(self, value):
        self._set_option(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1 if value else 0)

    def getReuseAddress(self):
        return bool(self._get_option(socket.SOL_SOCKET, socket.SO_REUSEADDR))

    def setOOBInline(self, value):
        self._set_option(socket.SOL_SOCKET, socket.SO_OOBINLINE, 1 if value else 0)

    def getOOBInline(self):
        return bool(self._get_option(socket.SOL_SOCKET, socket.SO_OOBINLINE))

    def setSendBufferSize(self, size):
        if int(size) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'negative send size')
        self._set_option(socket.SOL_SOCKET, socket.SO_SNDBUF, int(size))

    def getSendBufferSize(self):
        return self._get_option(socket.SOL_SOCKET, socket.SO_SNDBUF, 65536)

    def setReceiveBufferSize(self, size):
        if int(size) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'invalid receive size')
        self._set_option(socket.SOL_SOCKET, socket.SO_RCVBUF, int(size))

    def getReceiveBufferSize(self):
        return self._get_option(socket.SOL_SOCKET, socket.SO_RCVBUF, 65536)

    def setSoLinger(self, enabled, linger):
        self._check_open()
        linger = int(linger)
        if enabled and linger < 0:
            raise _exc('java.lang.IllegalArgumentException', 'invalid value for SO_LINGER')
        self._set_option(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1 if enabled else 0, min(linger, 65535) if enabled else 0))

    def getSoLinger(self):
        raw = self._get_option(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 0, 0)) if self._sock is None else self._sock.getsockopt(socket.SOL_SOCKET, socket.SO_LINGER, 8)
        if isinstance(raw, int):
            return -1
        enabled, value = struct.unpack('ii', raw[:8])
        return value if enabled else -1

    def setTrafficClass(self, value):
        value = int(value)
        if value < 0 or value > 255:
            raise _exc('java.lang.IllegalArgumentException', 'tc is not in range 0 -- 255')
        self._set_option(socket.IPPROTO_IP, socket.IP_TOS, value)

    def getTrafficClass(self):
        return self._get_option(socket.IPPROTO_IP, socket.IP_TOS)

    def sendUrgentData(self, value):
        self._check_open()
        try:
            self._sock.send(bytes((int(value) & 0xff,)), socket.MSG_OOB)
        except OSError as error:
            raise socket_error(error, 'sendto')

    def setPerformancePreferences(self, connection, latency, bandwidth):
        return None

    def setOption(self, option, value):
        option.apply(self, value)
        return self

    def getOption(self, option):
        return option.read(self)

    def supportedOptions(self):
        return jcollections.UnmodifiableSet(jcollections.HashSet([option for option in _STANDARD_OPTIONS if option._name not in ('SO_BROADCAST', 'IP_MULTICAST_TTL', 'IP_MULTICAST_LOOP')]))

    @staticmethod
    def setSocketImplFactory(factory):
        if _socket_factory[0] is not None:
            raise SocketException('factory already defined')
        _socket_factory[0] = factory

    def toString(self):
        if self._connected:
            return 'Socket[address=%s,port=%d,localPort=%d]' % (self.getInetAddress().toString(), self.getPort(), self.getLocalPort())
        return 'Socket[unconnected]'


def _recv_upto(owner, count):
    data = b''
    while len(data) < count:
        chunk = owner._receive(count - len(data))
        if not chunk:
            break
        data += chunk
    return data


def _recv_reply(owner, count):
    data = _recv_upto(owner, count)
    if len(data) != count:
        raise SocketException('Reply from SOCKS server has bad length')
    return data


_SOCKS5_ERRORS = {1: 'SOCKS server general failure', 2: 'SOCKS: Connection not allowed by ruleset', 3: 'SOCKS: Network unreachable',
                  4: 'SOCKS: Host unreachable', 5: 'SOCKS: Connection refused', 6: 'SOCKS: TTL expired', 7: 'SOCKS: Command not supported',
                  8: 'SOCKS: address type not supported'}
_SOCKS4_ERRORS = {91: 'SOCKS request rejected', 92: 'SOCKS server couldn\'t reach destination', 93: 'SOCKS authentication failed'}


def _latin1(text):
    return str(text).encode('latin-1', 'replace')


def _socks_authenticate(owner, method):
    if method == 0x00:
        return True
    if method != 0x02:
        return False
    proxy_address = owner._proxy.address()
    server = proxy_address.getHostString()
    authentication = Authenticator.requestPasswordAuthentication(server, InetAddress.getByName(server), proxy_address.getPort(),
                                                                 'SOCKS5', 'SOCKS authentication', None)
    password = None
    if authentication is not None:
        user = authentication.getUserName()
        password = ''.join(authentication.getPassword() or [])
    else:
        user = _property('user.name')
    if user is None:
        return False
    message = b'\x01' + bytes((len(user) & 0xff,)) + _latin1(user)
    message += (bytes((len(password) & 0xff,)) + _latin1(password)) if password is not None else b'\x00'
    owner._send(message)
    status = _recv_upto(owner, 2)
    return len(status) == 2 and status[1] == 0


def _socks_handshake(owner, endpoint):
    owner._send(b'\x05\x02\x00\x02')
    reply = _recv_upto(owner, 2)
    if len(reply) != 2 or reply[0] != 5:
        if endpoint.isUnresolved():
            raise UnknownHostException(endpoint.toString())
        _socks4_handshake(owner, endpoint)
        return
    if reply[1] == 0xff:
        raise SocketException('SOCKS : No acceptable methods')
    if not _socks_authenticate(owner, reply[1]):
        raise SocketException('SOCKS : authentication failed')
    if endpoint.isUnresolved():
        host = _latin1(endpoint.getHostName())
        address = b'\x03' + bytes((len(host) & 0xff,)) + host
    elif isinstance(endpoint.getAddress(), Inet4Address):
        address = b'\x01' + endpoint.getAddress()._address
    else:
        address = b'\x04' + endpoint.getAddress()._address
    owner._send(b'\x05\x01\x00' + address + struct.pack('>H', endpoint.getPort()))
    header = _recv_reply(owner, 4)
    if header[1] != 0:
        message = _SOCKS5_ERRORS.get(header[1])
        if message is not None:
            raise SocketException(message)
        return
    kind = header[3]
    if kind == 1:
        _recv_reply(owner, 6)
    elif kind == 4:
        _recv_reply(owner, 18)
    elif kind == 3:
        length = _recv_reply(owner, 1)[0]
        _recv_reply(owner, length + 2)
    else:
        raise SocketException('Reply from SOCKS server contains wrong code')


def _socks4_handshake(owner, endpoint):
    address = endpoint.getAddress()
    if not isinstance(address, Inet4Address):
        raise SocketException('SOCKS V4 requires IPv4 only addresses')
    user = _property('user.name') or ''
    owner._send(b'\x04\x01' + struct.pack('>H', endpoint.getPort()) + address._address + _latin1(user) + b'\x00')
    reply = _recv_upto(owner, 8)
    if len(reply) != 8:
        raise SocketException('Reply from SOCKS server has bad length: %d' % len(reply))
    if reply[0] not in (0, 4):
        raise SocketException('Reply from SOCKS server has bad version')
    if reply[1] != 90:
        raise SocketException(_SOCKS4_ERRORS.get(reply[1], 'Reply from SOCKS server contains bad status'))


@java_class('java.net.ServerSocket')
class ServerSocket(java_io.Closeable):
    def __init__(self, *arguments):
        self._sock = None
        self._bound = False
        self._closed = False
        self._timeout = 0
        self._options = {(socket.SOL_SOCKET, socket.SO_REUSEADDR): 1}
        if not arguments:
            return
        port = int(arguments[0])
        backlog = int(arguments[1]) if len(arguments) > 1 else 50
        address = arguments[2] if len(arguments) > 2 else None
        if port < 0 or port > 0xffff:
            raise _exc('java.lang.IllegalArgumentException', 'Port value out of range: %d' % port)
        self.bind(InetSocketAddress(address, port), backlog)

    def bind(self, endpoint, backlog=50):
        if self._closed:
            raise SocketException('Socket is closed')
        if self._bound:
            raise SocketException('Already bound')
        endpoint = _socket_address(endpoint) or InetSocketAddress(0)
        if endpoint.isUnresolved():
            raise SocketException('Unresolved address')
        backlog = int(backlog) if int(backlog) > 0 else 50
        address = bindable(endpoint.getAddress())
        try:
            self._sock = socket.socket(address._family(), socket.SOCK_STREAM)
            for (level, name), value in self._options.items():
                self._sock.setsockopt(level, name, value)
            if address._family() == socket.AF_INET6:
                try:
                    self._sock.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
                except OSError:
                    pass
            self._sock.bind(address._sockaddr(endpoint.getPort()))
            self._sock.listen(backlog)
        except OSError as error:
            if self._sock is not None:
                self._sock.close()
                self._sock = None
            raise socket_error(error, 'bind')
        self._bound = True

    def accept(self):
        if self._closed:
            raise SocketException('Socket is closed')
        if not self._bound:
            raise SocketException('Socket is not bound yet')
        client = Socket()
        self.implAccept(client)
        return client

    def implAccept(self, client):
        if self._closed:
            raise SocketException('Socket is closed')
        _main_thread_check()
        try:
            if self._timeout:
                ready, _, _ = select.select([self._sock], [], [], self._timeout / 1000.0)
                if not ready:
                    raise SocketTimeoutException('Poll timed out')
            connection, remote = self._sock.accept()
        except jvm.JavaException:
            raise
        except OSError as error:
            if self._closed:
                raise SocketException('Socket closed')
            raise socket_error(error, 'accept')
        client._sock = connection
        client._connected = True
        client._bound = True
        client._remote = InetSocketAddress(_peer_address(connection.family, remote[0]), remote[1])

    def close(self):
        if self._closed:
            return
        self._closed = True
        if self._sock is not None:
            try:
                self._sock.close()
            except OSError:
                pass

    def isBound(self):
        return self._bound

    def isClosed(self):
        return self._closed

    def getLocalPort(self):
        if not self._bound:
            return -1
        return self._sock.getsockname()[1]

    def getInetAddress(self):
        if not self._bound:
            return None
        name = self._sock.getsockname()
        return InetAddress._make(socket.inet_pton(self._sock.family, name[0].split('%')[0]))

    def getLocalSocketAddress(self):
        if not self._bound:
            return None
        return InetSocketAddress(self.getInetAddress(), self.getLocalPort())

    def setSoTimeout(self, timeout):
        if self._closed:
            raise SocketException('Socket is closed')
        if int(timeout) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'timeout < 0')
        self._timeout = int(timeout)

    def getSoTimeout(self):
        if self._closed:
            raise SocketException('Socket is closed')
        return self._timeout

    def _set(self, level, name, value):
        if self._closed:
            raise SocketException('Socket is closed')
        self._options[(level, name)] = value
        if self._sock is not None:
            self._sock.setsockopt(level, name, value)

    def _get(self, level, name):
        if self._closed:
            raise SocketException('Socket is closed')
        if self._sock is None:
            return self._options.get((level, name), 0)
        return self._sock.getsockopt(level, name)

    def setReuseAddress(self, value):
        self._set(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1 if value else 0)

    def getReuseAddress(self):
        return bool(self._get(socket.SOL_SOCKET, socket.SO_REUSEADDR))

    def setReceiveBufferSize(self, size):
        if int(size) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'negative receive size')
        self._set(socket.SOL_SOCKET, socket.SO_RCVBUF, int(size))

    def getReceiveBufferSize(self):
        return self._get(socket.SOL_SOCKET, socket.SO_RCVBUF)

    def setPerformancePreferences(self, connection, latency, bandwidth):
        return None

    def getChannel(self):
        return None

    def setOption(self, option, value):
        option.apply(self, value)
        return self

    def getOption(self, option):
        return option.read(self)

    def toString(self):
        if not self._bound:
            return 'ServerSocket[unbound]'
        address = self.getInetAddress()
        return 'ServerSocket[addr=%s,localport=%d]' % (address.toString(), self.getLocalPort())


def _dissolve(sock):
    library = ctypes.CDLL(None, use_errno=True)
    unspecified = (bytes((16, 0)) if _DARWIN else struct.pack('=H', 0)) + bytes(14)
    library.connect(sock.fileno(), ctypes.c_char_p(unspecified), len(unspecified))


@java_class('java.net.DatagramPacket')
class DatagramPacket(JavaObject):
    def __init__(self, buffer, *arguments):
        values = list(arguments)
        offset = 0
        if values and isinstance(values[0], int) and len(values) >= 2 and isinstance(values[1], int):
            offset = int(values.pop(0))
        length = int(values.pop(0)) if values else len(buffer)
        self._address = None
        self._port = -1
        if values:
            if isinstance(values[0], InetSocketAddress):
                self.setSocketAddress(values[0])
            else:
                self._address = values[0]
                self._port = int(values[1])
        self.setData(buffer, offset, length)

    def getAddress(self):
        return self._address

    def getPort(self):
        return self._port

    def getData(self):
        return self._buffer

    def getOffset(self):
        return self._offset

    def getLength(self):
        return self._length

    def setData(self, buffer, *arguments):
        if buffer is None:
            raise _exc('java.lang.NullPointerException', 'Null packet buffer')
        offset, length = (int(arguments[0]), int(arguments[1])) if arguments else (0, len(buffer))
        if length < 0 or offset < 0 or length + offset < 0 or length + offset > len(buffer):
            raise _exc('java.lang.IllegalArgumentException', 'illegal length or offset')
        self._buffer = buffer
        self._offset = offset
        self._length = length

    def setAddress(self, address):
        self._address = address

    def setPort(self, port):
        port = int(port)
        if port < 0 or port > 0xffff:
            raise _exc('java.lang.IllegalArgumentException', 'Port out of range:%d' % port)
        self._port = port

    def setSocketAddress(self, address):
        if not isinstance(address, InetSocketAddress):
            raise _exc('java.lang.IllegalArgumentException', 'unsupported address type')
        if address.isUnresolved():
            raise _exc('java.lang.IllegalArgumentException', 'unresolved address')
        self._address = address.getAddress()
        self._port = address.getPort()

    def getSocketAddress(self):
        return InetSocketAddress(self._address, self._port)

    def setLength(self, length):
        length = int(length)
        if length + self._offset > len(self._buffer) or length < 0:
            raise _exc('java.lang.IllegalArgumentException', 'illegal length')
        self._length = length


@java_class('java.net.DatagramSocket')
class DatagramSocket(java_io.Closeable):
    def __init__(self, *arguments):
        self._sock = None
        self._closed = False
        self._bound = False
        self._connected = None
        self._timeout = 0
        self._broadcast = False
        if arguments and arguments[0] is None and len(arguments) == 1:
            return
        if not arguments:
            self.bind(InetSocketAddress(0))
        elif isinstance(arguments[0], InetSocketAddress):
            self.bind(arguments[0])
        else:
            port = int(arguments[0])
            address = arguments[1] if len(arguments) > 1 else None
            self.bind(InetSocketAddress(address, port))

    def _family(self, address):
        return address._family() if address is not None else default_family()

    def _open(self, family):
        if self._sock is None:
            self._sock = socket.socket(family, socket.SOCK_DGRAM)
            if family == socket.AF_INET6:
                try:
                    self._sock.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
                except OSError:
                    pass
        return self._sock

    def bind(self, endpoint):
        if self._closed:
            raise SocketException('Socket is closed')
        if self._bound:
            raise SocketException('already bound')
        endpoint = endpoint or InetSocketAddress(0)
        address = bindable(endpoint.getAddress())
        if self._sock is not None and self._sock.family == socket.AF_INET6 and len(address._address) == 4:
            address = Inet6Address.ANY if address.isAnyLocalAddress() else InetAddress._make(b'\x00' * 10 + b'\xff\xff' + address._address)
        sock = self._open(self._family(address))
        try:
            sock.bind(address._sockaddr(endpoint.getPort()))
        except OSError as error:
            raise socket_error(error, 'bind')
        self._bound = True

    def connect(self, *arguments):
        if len(arguments) == 1:
            address, port = arguments[0].getAddress(), arguments[0].getPort()
        else:
            address, port = arguments[0], int(arguments[1])
        if not self._bound:
            self.bind(InetSocketAddress(0))
        try:
            self._sock.connect(address._sockaddr(port))
        except OSError as error:
            raise socket_error(error, 'connect')
        self._connected = (address, port)

    def disconnect(self):
        if self._connected is not None and self._sock is not None and not self._closed:
            _dissolve(self._sock)
        self._connected = None

    def send(self, packet):
        if self._closed:
            raise SocketException('Socket is closed')
        _main_thread_check()
        data = read_bytes(packet.getData(), packet.getOffset(), packet.getLength())
        address = packet.getAddress()
        if not self._bound:
            self.bind(InetSocketAddress(0))
        try:
            if self._connected is not None:
                if address is not None and (not address.equals(self._connected[0]) or packet.getPort() != self._connected[1]):
                    raise _exc('java.lang.IllegalArgumentException', 'connected address and packet address differ')
                self._sock.send(data)
            else:
                if address is None:
                    raise _exc('java.lang.IllegalArgumentException', 'Address not set')
                target = address
                if self._sock.family == socket.AF_INET6 and len(address._address) == 4:
                    target = InetAddress._make(b'\x00' * 10 + b'\xff\xff' + address._address)
                self._sock.sendto(data, target._sockaddr(packet.getPort()))
        except OSError as error:
            raise socket_error(error, 'sendto')

    def receive(self, packet):
        if self._closed:
            raise SocketException('Socket is closed')
        if not self._bound:
            self.bind(InetSocketAddress(0))
        _main_thread_check()
        try:
            if self._timeout:
                ready, _, _ = select.select([self._sock], [], [], self._timeout / 1000.0)
                if not ready:
                    raise SocketTimeoutException('Poll timed out')
            data, remote = self._sock.recvfrom(len(packet.getData()) - packet.getOffset())
        except jvm.JavaException:
            raise
        except OSError as error:
            if self._closed:
                raise SocketException('Socket closed')
            raise socket_error(error, 'recvfrom')
        limit = len(packet.getData()) - packet.getOffset()
        data = data[:limit]
        store_bytes(packet.getData(), packet.getOffset(), data)
        packet._length = len(data)
        packet._address = _peer_address(self._sock.family, remote[0])
        packet._port = remote[1]

    def close(self):
        if not self._closed:
            self._closed = True
            if self._sock is not None:
                self._sock.close()

    def isClosed(self):
        return self._closed

    def isBound(self):
        return self._bound

    def isConnected(self):
        return self._connected is not None

    def getInetAddress(self):
        return self._connected[0] if self._connected is not None else None

    def getPort(self):
        return self._connected[1] if self._connected is not None else -1

    def getRemoteSocketAddress(self):
        return InetSocketAddress(*self._connected) if self._connected is not None else None

    def getLocalPort(self):
        if self._closed:
            return -1
        if not self._bound:
            return 0
        return self._sock.getsockname()[1]

    def getLocalAddress(self):
        if self._closed or not self._bound:
            return None
        name = self._sock.getsockname()
        return InetAddress._make(socket.inet_pton(self._sock.family, name[0].split('%')[0]))

    def getLocalSocketAddress(self):
        if self._closed or not self._bound:
            return None
        return InetSocketAddress(self.getLocalAddress(), self.getLocalPort())

    def setSoTimeout(self, timeout):
        if int(timeout) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'timeout < 0')
        self._timeout = int(timeout)

    def getSoTimeout(self):
        return self._timeout

    def _option(self, level, name, value=None):
        if self._closed:
            raise SocketException('Socket is closed')
        sock = self._open(default_family())
        try:
            if value is None:
                return sock.getsockopt(level, name)
            sock.setsockopt(level, name, value)
        except OSError as error:
            raise socket_error(error)

    def setBroadcast(self, value):
        self._option(socket.SOL_SOCKET, socket.SO_BROADCAST, 1 if value else 0)

    def getBroadcast(self):
        return bool(self._option(socket.SOL_SOCKET, socket.SO_BROADCAST))

    def setReuseAddress(self, value):
        self._option(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1 if value else 0)

    def getReuseAddress(self):
        return bool(self._option(socket.SOL_SOCKET, socket.SO_REUSEADDR))

    def setSendBufferSize(self, size):
        self._option(socket.SOL_SOCKET, socket.SO_SNDBUF, int(size))

    def getSendBufferSize(self):
        return self._option(socket.SOL_SOCKET, socket.SO_SNDBUF)

    def setReceiveBufferSize(self, size):
        self._option(socket.SOL_SOCKET, socket.SO_RCVBUF, int(size))

    def getReceiveBufferSize(self):
        return self._option(socket.SOL_SOCKET, socket.SO_RCVBUF)

    def setTrafficClass(self, value):
        self._option(socket.IPPROTO_IP, socket.IP_TOS, int(value))

    def getTrafficClass(self):
        return self._option(socket.IPPROTO_IP, socket.IP_TOS)

    def getChannel(self):
        return None

    def setOption(self, option, value):
        option.apply(self, value)
        return self

    def getOption(self, option):
        return option.read(self)


@java_class('java.net.MulticastSocket')
class MulticastSocket(DatagramSocket):
    def __init__(self, *arguments):
        DatagramSocket.__init__(self, None)
        self._open(default_family())
        self._sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        if hasattr(socket, 'SO_REUSEPORT'):
            try:
                self._sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEPORT, 1)
            except OSError:
                pass
        if arguments and isinstance(arguments[0], InetSocketAddress):
            self.bind(arguments[0])
        elif not arguments or arguments[0] is not None:
            self.bind(InetSocketAddress(int(arguments[0]) if arguments else 0))

    def _membership(self, group, interface, join):
        address = group.getAddress() if isinstance(group, InetSocketAddress) else group
        if not address.isMulticastAddress():
            raise SocketException('Not a multicast address')
        index = interface.getIndex() if interface is not None else 0
        try:
            if len(address._address) == 4:
                local = b'\x00\x00\x00\x00'
                if interface is not None:
                    local = next((item._address for item, _prefix, _broadcast in interface._address_objects() if len(item._address) == 4), local)
                request = address._address + local
                self._sock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP if join else socket.IP_DROP_MEMBERSHIP, request)
            else:
                request = address._address + struct.pack('@I', index)
                self._sock.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_JOIN_GROUP if join else socket.IPV6_LEAVE_GROUP, request)
        except OSError as error:
            raise socket_error(error)

    def joinGroup(self, group, *interface):
        self._membership(group, interface[0] if interface else None, True)

    def leaveGroup(self, group, *interface):
        self._membership(group, interface[0] if interface else None, False)

    def setTimeToLive(self, ttl):
        ttl = int(ttl)
        if ttl < 0 or ttl > 255:
            raise _exc('java.lang.IllegalArgumentException', 'ttl out of range')
        self._option(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, ttl)
        self._option(socket.IPPROTO_IPV6, socket.IPV6_MULTICAST_HOPS, ttl)

    def getTimeToLive(self):
        return self._option(socket.IPPROTO_IPV6, socket.IPV6_MULTICAST_HOPS)

    def setLoopbackMode(self, disabled):
        self._option(socket.IPPROTO_IP, socket.IP_MULTICAST_LOOP, 0 if disabled else 1)
        self._option(socket.IPPROTO_IPV6, socket.IPV6_MULTICAST_LOOP, 0 if disabled else 1)

    def getLoopbackMode(self):
        return not self._option(socket.IPPROTO_IPV6, socket.IPV6_MULTICAST_LOOP)

    def setNetworkInterface(self, interface):
        self._option(socket.IPPROTO_IPV6, socket.IPV6_MULTICAST_IF, interface.getIndex())
        self._interface = interface

    def getNetworkInterface(self):
        return getattr(self, '_interface', None)


@java_interface('java.net.SocketOption')
class SocketOption(JavaObject):
    pass


class _StandardOption(SocketOption):
    def __init__(self, name, kind, level, option, converter=None):
        self._name = name
        self._kind = kind
        self._level = level
        self._option = option
        self._converter = converter

    def name(self):
        return self._name

    def type(self):
        return jvm.find_class(self._kind)

    def apply(self, target, value):
        if self._name == 'SO_LINGER' and hasattr(target, 'setSoLinger'):
            target.setSoLinger(int(value) >= 0, max(int(value), 0))
            return
        raw = int(bool(value)) if self._kind == 'java.lang.Boolean' else int(value)
        if hasattr(target, '_set_option'):
            target._set_option(self._level, self._option, raw)
        elif hasattr(target, '_set'):
            target._set(self._level, self._option, raw)
        else:
            target._option(self._level, self._option, raw)

    def read(self, target):
        if self._name == 'SO_LINGER' and hasattr(target, 'getSoLinger'):
            return target.getSoLinger()
        if hasattr(target, '_get_option'):
            value = target._get_option(self._level, self._option)
        elif hasattr(target, '_get'):
            value = target._get(self._level, self._option)
        else:
            value = target._option(self._level, self._option)
        return bool(value) if self._kind == 'java.lang.Boolean' else value

    def toString(self):
        return self._name


jvm.register(_StandardOption, 'java.net.StandardSocketOptions$StdSocketOption')


@java_class('java.net.StandardSocketOptions')
class StandardSocketOptions(JavaObject):
    pass


_STANDARD_OPTIONS = []
for _name, _kind, _level, _option in (('SO_KEEPALIVE', 'java.lang.Boolean', socket.SOL_SOCKET, socket.SO_KEEPALIVE),
                                      ('SO_SNDBUF', 'java.lang.Integer', socket.SOL_SOCKET, socket.SO_SNDBUF),
                                      ('SO_RCVBUF', 'java.lang.Integer', socket.SOL_SOCKET, socket.SO_RCVBUF),
                                      ('SO_REUSEADDR', 'java.lang.Boolean', socket.SOL_SOCKET, socket.SO_REUSEADDR),
                                      ('SO_REUSEPORT', 'java.lang.Boolean', socket.SOL_SOCKET, getattr(socket, 'SO_REUSEPORT', socket.SO_REUSEADDR)),
                                      ('SO_LINGER', 'java.lang.Integer', socket.SOL_SOCKET, socket.SO_LINGER),
                                      ('SO_BROADCAST', 'java.lang.Boolean', socket.SOL_SOCKET, socket.SO_BROADCAST),
                                      ('IP_TOS', 'java.lang.Integer', socket.IPPROTO_IP, socket.IP_TOS),
                                      ('IP_MULTICAST_TTL', 'java.lang.Integer', socket.IPPROTO_IP, socket.IP_MULTICAST_TTL),
                                      ('IP_MULTICAST_LOOP', 'java.lang.Boolean', socket.IPPROTO_IP, socket.IP_MULTICAST_LOOP),
                                      ('TCP_NODELAY', 'java.lang.Boolean', socket.IPPROTO_TCP, socket.TCP_NODELAY)):
    _option_object = _StandardOption(_name, _kind, _level, _option)
    setattr(StandardSocketOptions, _name, _option_object)
    _STANDARD_OPTIONS.append(_option_object)
