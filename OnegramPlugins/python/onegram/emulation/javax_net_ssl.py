import re
import threading

from onegram import jcollections, jvm
from onegram.emulation import java_net, java_security
from onegram.emulation.java_io import IOException
from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.emulation.java_net_url import HttpURLConnection
from onegram.emulation.java_security import KeyManagementException, lookup_service, register_service
from onegram.emulation.java_util import EventListener, EventObject
from onegram.jvm import JavaObject, java_class, java_interface

SUPPORTED_PROTOCOLS = ('TLSv1', 'TLSv1.1', 'TLSv1.2', 'TLSv1.3')
DEFAULT_PROTOCOLS = ('TLSv1.2', 'TLSv1.3')
TLS13_CIPHER_SUITES = ('TLS_AES_128_GCM_SHA256', 'TLS_AES_256_GCM_SHA384', 'TLS_CHACHA20_POLY1305_SHA256')
CIPHER_SUITES = {
    'TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA': 'ECDHE-ECDSA-AES128-SHA',
    'TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA': 'ECDHE-ECDSA-AES256-SHA',
    'TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA': 'ECDHE-RSA-AES128-SHA',
    'TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA': 'ECDHE-RSA-AES256-SHA',
    'TLS_ECDHE_PSK_WITH_AES_128_CBC_SHA': 'ECDHE-PSK-AES128-CBC-SHA',
    'TLS_ECDHE_PSK_WITH_AES_256_CBC_SHA': 'ECDHE-PSK-AES256-CBC-SHA',
    'TLS_RSA_WITH_AES_128_CBC_SHA': 'AES128-SHA',
    'TLS_RSA_WITH_AES_256_CBC_SHA': 'AES256-SHA',
    'TLS_PSK_WITH_AES_128_CBC_SHA': 'PSK-AES128-CBC-SHA',
    'TLS_PSK_WITH_AES_256_CBC_SHA': 'PSK-AES256-CBC-SHA',
    'TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256': 'ECDHE-ECDSA-AES128-GCM-SHA256',
    'TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384': 'ECDHE-ECDSA-AES256-GCM-SHA384',
    'TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256': 'ECDHE-RSA-AES128-GCM-SHA256',
    'TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384': 'ECDHE-RSA-AES256-GCM-SHA384',
    'TLS_RSA_WITH_AES_128_GCM_SHA256': 'AES128-GCM-SHA256',
    'TLS_RSA_WITH_AES_256_GCM_SHA384': 'AES256-GCM-SHA384',
    'TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256': 'ECDHE-ECDSA-CHACHA20-POLY1305',
    'TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256': 'ECDHE-RSA-CHACHA20-POLY1305',
    'TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256': 'ECDHE-PSK-CHACHA20-POLY1305',
}
OPENSSL_TO_JAVA = {value: key for key, value in CIPHER_SUITES.items()}
OPENSSL_TO_JAVA.update({name: name for name in TLS13_CIPHER_SUITES})
SCSV_RENEGOTIATION = 'TLS_EMPTY_RENEGOTIATION_INFO_SCSV'
SCSV_FALLBACK = 'TLS_FALLBACK_SCSV'
DEFAULT_CIPHER_SUITES = (
    'TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256', 'TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384', 'TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256',
    'TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256', 'TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384', 'TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256',
    'TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA', 'TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA', 'TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA',
    'TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA', 'TLS_RSA_WITH_AES_128_GCM_SHA256', 'TLS_RSA_WITH_AES_256_GCM_SHA384', 'TLS_RSA_WITH_AES_128_CBC_SHA',
    'TLS_RSA_WITH_AES_256_CBC_SHA')
SUPPORTED_CIPHER_SUITES = TLS13_CIPHER_SUITES + tuple(CIPHER_SUITES) + (SCSV_RENEGOTIATION, SCSV_FALLBACK)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _ssl_exception(name, base):
    return jvm.register(type(name.rsplit('.', 1)[-1], (base,), {'java_name': name, '__module__': __name__}), name)


SSLException = _ssl_exception('javax.net.ssl.SSLException', IOException)
SSLHandshakeException = _ssl_exception('javax.net.ssl.SSLHandshakeException', SSLException)
SSLPeerUnverifiedException = _ssl_exception('javax.net.ssl.SSLPeerUnverifiedException', SSLException)
SSLProtocolException = _ssl_exception('javax.net.ssl.SSLProtocolException', SSLException)
SSLKeyException = _ssl_exception('javax.net.ssl.SSLKeyException', SSLException)


def string_array(values):
    return jvm.array_type('java.lang.String')(list(values))


def check_protocols(protocols):
    if protocols is None:
        raise _exc('java.lang.IllegalArgumentException', 'protocols == null')
    values = []
    for index, protocol in enumerate(protocols):
        if protocol is None:
            raise _exc('java.lang.IllegalArgumentException', 'protocols[%d] == null' % index)
        protocol = str(protocol)
        if protocol == 'SSLv3':
            continue
        if protocol not in SUPPORTED_PROTOCOLS:
            raise _exc('java.lang.IllegalArgumentException', 'protocol %s is not supported' % protocol)
        values.append(protocol)
    return values


def check_cipher_suites(suites):
    if suites is None:
        raise _exc('java.lang.IllegalArgumentException', 'cipherSuites == null')
    values = []
    for index, suite in enumerate(suites):
        if suite is None:
            raise _exc('java.lang.IllegalArgumentException', 'cipherSuites[%d] == null' % index)
        suite = str(suite)
        if suite not in SUPPORTED_CIPHER_SUITES:
            raise _exc('java.lang.IllegalArgumentException', 'cipherSuite %s is not supported.' % suite)
        values.append(suite)
    return values


@java_class('javax.net.SocketFactory')
class SocketFactory(JavaObject):
    _default = [None]

    def __init__(self, *arguments):
        pass

    @staticmethod
    def getDefault():
        if SocketFactory._default[0] is None:
            SocketFactory._default[0] = DefaultSocketFactory()
        return SocketFactory._default[0]

    def createSocket(self, *arguments):
        if not arguments:
            raise java_net.SocketException('Unconnected sockets not implemented')
        raise _exc('java.lang.AbstractMethodError', 'javax.net.SocketFactory.createSocket')


@java_class('javax.net.DefaultSocketFactory')
class DefaultSocketFactory(SocketFactory):
    def createSocket(self, *arguments):
        return java_net.Socket(*arguments)


@java_class('javax.net.ServerSocketFactory')
class ServerSocketFactory(JavaObject):
    _default = [None]

    def __init__(self, *arguments):
        pass

    @staticmethod
    def getDefault():
        if ServerSocketFactory._default[0] is None:
            ServerSocketFactory._default[0] = DefaultServerSocketFactory()
        return ServerSocketFactory._default[0]

    def createServerSocket(self, *arguments):
        if not arguments:
            raise java_net.SocketException('Unbound server sockets not implemented')
        raise _exc('java.lang.AbstractMethodError', 'javax.net.ServerSocketFactory.createServerSocket')


@java_class('javax.net.DefaultServerSocketFactory')
class DefaultServerSocketFactory(ServerSocketFactory):
    def createServerSocket(self, *arguments):
        return java_net.ServerSocket(*arguments)


@java_interface('javax.net.ssl.TrustManager')
class TrustManager(JavaObject):
    pass


@java_interface('javax.net.ssl.X509TrustManager')
class X509TrustManager(TrustManager):
    pass


@java_class('javax.net.ssl.X509ExtendedTrustManager')
class X509ExtendedTrustManager(X509TrustManager):
    def __init__(self, *arguments):
        pass


@java_interface('javax.net.ssl.KeyManager')
class KeyManager(JavaObject):
    pass


@java_interface('javax.net.ssl.X509KeyManager')
class X509KeyManager(KeyManager):
    pass


@java_class('javax.net.ssl.X509ExtendedKeyManager')
class X509ExtendedKeyManager(X509KeyManager):
    def __init__(self, *arguments):
        pass

    def chooseEngineClientAlias(self, key_types, issuers, engine):
        return None

    def chooseEngineServerAlias(self, key_type, issuers, engine):
        return None


@java_interface('javax.net.ssl.ManagerFactoryParameters')
class ManagerFactoryParameters(JavaObject):
    pass


@java_class('javax.net.ssl.CertPathTrustManagerParameters')
class CertPathTrustManagerParameters(ManagerFactoryParameters):
    def __init__(self, parameters):
        self._parameters = parameters.clone()

    def getParameters(self):
        return self._parameters.clone()


@java_class('javax.net.ssl.KeyStoreBuilderParameters')
class KeyStoreBuilderParameters(ManagerFactoryParameters):
    def __init__(self, builders):
        values = list(jcollections._source_items(builders)) if hasattr(builders, 'iterator') else [builders]
        if not values:
            raise _exc('java.lang.IllegalArgumentException')
        self._builders = values

    def getParameters(self):
        return jcollections.UnmodifiableList(jcollections.ArrayList(self._builders))


@java_interface('javax.net.ssl.HostnameVerifier')
class HostnameVerifier(JavaObject):
    pass


_VERIFY_AS_IP = re.compile(r'([0-9a-fA-F]*:[0-9a-fA-F:.]*)|([\d.]+)')


@java_class('com.android.okhttp.internal.tls.OkHostnameVerifier')
class OkHostnameVerifier(HostnameVerifier):
    INSTANCE = None

    def verify(self, host, value):
        if isinstance(value, java_security.X509Certificate):
            return self._verify_certificate(host, value)
        try:
            certificates = value.getPeerCertificates()
            return self._verify_certificate(host, certificates[0])
        except SSLException:
            return False

    def _verify_certificate(self, host, certificate):
        if _VERIFY_AS_IP.fullmatch(host or ''):
            return any(name.lower() == host.lower() for name in _alt_names(certificate, 7))
        host = host.lower()
        return any(verify_hostname(host, name) for name in _alt_names(certificate, 2))

    @staticmethod
    def allSubjectAltNames(certificate):
        return jcollections.ArrayList(_alt_names(certificate, 7) + _alt_names(certificate, 2))


OkHostnameVerifier.INSTANCE = OkHostnameVerifier()


def _alt_names(certificate, kind):
    try:
        names = certificate.getSubjectAlternativeNames()
    except java_security.CertificateParsingException:
        return []
    if names is None:
        return []
    result = []
    for entry in jcollections._source_items(names):
        values = list(jcollections._source_items(entry))
        if len(values) >= 2 and values[0] == kind and isinstance(values[1], str):
            result.append(values[1])
    return result


def verify_hostname(host, pattern):
    if not host or host.startswith('.') or host.endswith('..'):
        return False
    if not pattern or pattern.startswith('.') or pattern.endswith('..'):
        return False
    if not host.endswith('.'):
        host += '.'
    if not pattern.endswith('.'):
        pattern += '.'
    pattern = pattern.lower()
    if '*' not in pattern:
        return host == pattern
    if not pattern.startswith('*.') or '*' in pattern[1:]:
        return False
    if len(host) < len(pattern):
        return False
    if pattern == '*.':
        return False
    suffix = pattern[1:]
    if not host.endswith(suffix):
        return False
    start = len(host) - len(suffix)
    return not (start > 0 and host.rfind('.', 0, start) != -1)


@java_class('javax.net.ssl.SNIServerName')
class SNIServerName(JavaObject):
    def __init__(self, kind, encoded):
        kind = int(kind)
        if kind < 0 or kind > 255:
            raise _exc('java.lang.IllegalArgumentException', 'Server name type cannot be less than zero or greater than 255')
        if encoded is None:
            raise _exc('java.lang.NullPointerException', 'Server name encoded value cannot be null')
        self._kind = kind
        self._encoded = java_security._bytes(encoded)

    def getType(self):
        return self._kind

    def getEncoded(self):
        return java_security._array(self._encoded)

    def equals(self, other):
        return isinstance(other, SNIServerName) and type(other) is type(self) and other._kind == self._kind and other._encoded == self._encoded

    def hashCode(self):
        value = 17
        value = jcollections._int32(31 * value + self._kind)
        array_hash = 1
        for byte in self._encoded:
            array_hash = jcollections._int32(31 * array_hash + (byte - 256 if byte > 127 else byte))
        return jcollections._int32(31 * value + array_hash)

    def toString(self):
        if self._kind == 0:
            return 'type=host_name (0), value=' + ':'.join('%02X' % byte for byte in self._encoded)
        return 'type=(%d), value=%s' % (self._kind, ':'.join('%02X' % byte for byte in self._encoded))


@java_class('javax.net.ssl.StandardConstants')
class StandardConstants(JavaObject):
    SNI_HOST_NAME = 0


@java_class('javax.net.ssl.SNIMatcher')
class SNIMatcher(JavaObject):
    def __init__(self, kind):
        kind = int(kind)
        if kind < 0 or kind > 255:
            raise _exc('java.lang.IllegalArgumentException', 'Server name type cannot be less than zero or greater than 255')
        self._kind = kind

    def getType(self):
        return self._kind


class _HostNameMatcher(SNIMatcher):
    def __init__(self, regex):
        SNIMatcher.__init__(self, 0)
        self._pattern = re.compile(regex, re.IGNORECASE)

    def matches(self, name):
        if name is None:
            raise _exc('java.lang.NullPointerException', 'The SNIServerName argument cannot be null')
        if not isinstance(name, SNIHostName):
            if name.getType() != 0:
                raise _exc('java.lang.IllegalArgumentException', 'The server name type is not host_name')
            name = SNIHostName(name.getEncoded())
        text = name.getAsciiName()
        if self._pattern.fullmatch(text):
            return True
        from onegram.emulation.java_net_uri import IDN
        return bool(self._pattern.fullmatch(IDN.toUnicode(text)))


jvm.register(_HostNameMatcher, 'javax.net.ssl.SNIHostName$SNIHostNameMatcher')


@java_class('javax.net.ssl.SNIHostName')
class SNIHostName(SNIServerName):
    def __init__(self, value):
        from onegram.emulation.java_net_uri import IDN
        if value is None:
            raise _exc('java.lang.NullPointerException', 'Server name value of host_name cannot be null')
        if isinstance(value, str):
            ascii_name = IDN.toASCII(value, IDN.USE_STD3_ASCII_RULES)
        else:
            raw = java_security._bytes(value)
            try:
                ascii_name = IDN.toASCII(raw.decode('utf-8'), IDN.USE_STD3_ASCII_RULES)
            except UnicodeDecodeError:
                raise _exc('java.lang.IllegalArgumentException', 'The encoded server name value is invalid')
        if not ascii_name:
            raise _exc('java.lang.IllegalArgumentException', 'Server name value of host_name cannot be empty')
        if ascii_name.endswith('.'):
            raise _exc('java.lang.IllegalArgumentException', 'Server name value of host_name cannot have the trailing dot')
        SNIServerName.__init__(self, 0, ascii_name.encode('ascii'))
        self._ascii = ascii_name

    def getAsciiName(self):
        return self._ascii

    def equals(self, other):
        return isinstance(other, SNIHostName) and other._ascii.lower() == self._ascii.lower()

    def hashCode(self):
        return jcollections._int32(527 + jcollections._string_hash(self._ascii.upper()))

    def toString(self):
        return 'type=host_name (0), value=' + self._ascii

    @staticmethod
    def createSNIMatcher(regex):
        if regex is None:
            raise _exc('java.lang.NullPointerException', 'The regular expression cannot be null')
        return _HostNameMatcher(regex)


@java_class('javax.net.ssl.SSLParameters')
class SSLParameters(JavaObject):
    def __init__(self, suites=None, protocols=None):
        self._suites = None if suites is None else [str(value) for value in suites]
        self._protocols = None if protocols is None else [str(value) for value in protocols]
        self._need = False
        self._want = False
        self._identification = None
        self._server_names = None
        self._matchers = None
        self._order = False
        self._application = []
        self._constraints = None
        self._maximum_packet = 0

    def getCipherSuites(self):
        return None if self._suites is None else string_array(self._suites)

    def setCipherSuites(self, suites):
        self._suites = None if suites is None else [str(value) for value in suites]

    def getProtocols(self):
        return None if self._protocols is None else string_array(self._protocols)

    def setProtocols(self, protocols):
        self._protocols = None if protocols is None else [str(value) for value in protocols]

    def getWantClientAuth(self):
        return self._want

    def setWantClientAuth(self, value):
        self._want = bool(value)
        self._need = False

    def getNeedClientAuth(self):
        return self._need

    def setNeedClientAuth(self, value):
        self._need = bool(value)
        self._want = False

    def getAlgorithmConstraints(self):
        return self._constraints

    def setAlgorithmConstraints(self, constraints):
        self._constraints = constraints

    def getEndpointIdentificationAlgorithm(self):
        return self._identification

    def setEndpointIdentificationAlgorithm(self, algorithm):
        self._identification = algorithm

    def setServerNames(self, names):
        if names is None:
            self._server_names = None
            return
        values = list(jcollections._source_items(names))
        kinds = set()
        for value in values:
            if value.getType() in kinds:
                raise _exc('java.lang.IllegalArgumentException', 'Duplicated server name of type %d' % value.getType())
            kinds.add(value.getType())
        self._server_names = values

    def getServerNames(self):
        return None if self._server_names is None else jcollections.UnmodifiableList(jcollections.ArrayList(self._server_names))

    def setSNIMatchers(self, matchers):
        if matchers is None:
            self._matchers = None
            return
        values = list(jcollections._source_items(matchers))
        kinds = set()
        for value in values:
            if value.getType() in kinds:
                raise _exc('java.lang.IllegalArgumentException', 'Duplicated server name of type %d' % value.getType())
            kinds.add(value.getType())
        self._matchers = values

    def getSNIMatchers(self):
        return None if self._matchers is None else jcollections.UnmodifiableList(jcollections.ArrayList(self._matchers))

    def setUseCipherSuitesOrder(self, value):
        self._order = bool(value)

    def getUseCipherSuitesOrder(self):
        return self._order

    def getApplicationProtocols(self):
        return string_array(self._application)

    def setApplicationProtocols(self, protocols):
        if protocols is None:
            raise _exc('java.lang.IllegalArgumentException', 'protocols was null')
        values = []
        for protocol in protocols:
            if protocol is None or not str(protocol):
                raise _exc('java.lang.IllegalArgumentException', 'An element of protocols was null/empty')
            values.append(str(protocol))
        self._application = values

    def getMaximumPacketSize(self):
        return self._maximum_packet

    def setMaximumPacketSize(self, size):
        if int(size) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'The maximum packet size cannot be negative')
        self._maximum_packet = int(size)


@java_interface('javax.net.ssl.SSLSession')
class SSLSession(JavaObject):
    pass


@java_class('javax.net.ssl.ExtendedSSLSession')
class ExtendedSSLSession(SSLSession):
    def getRequestedServerNames(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def getStatusResponses(self):
        raise _exc('java.lang.UnsupportedOperationException')


@java_interface('javax.net.ssl.SSLSessionContext')
class SSLSessionContext(JavaObject):
    pass


@java_interface('javax.net.ssl.SSLSessionBindingListener')
class SSLSessionBindingListener(EventListener):
    pass


@java_class('javax.net.ssl.SSLSessionBindingEvent')
class SSLSessionBindingEvent(EventObject):
    def __init__(self, session, name):
        EventObject.__init__(self, session)
        self._name = name

    def getName(self):
        return self._name

    def getSession(self):
        return self.getSource()


@java_interface('javax.net.ssl.HandshakeCompletedListener')
class HandshakeCompletedListener(EventListener):
    pass


@java_class('javax.net.ssl.HandshakeCompletedEvent')
class HandshakeCompletedEvent(EventObject):
    def __init__(self, socket, session):
        EventObject.__init__(self, socket)
        self._session = session

    def getSession(self):
        return self._session

    def getCipherSuite(self):
        return self._session.getCipherSuite()

    def getLocalCertificates(self):
        return self._session.getLocalCertificates()

    def getPeerCertificates(self):
        return self._session.getPeerCertificates()

    def getPeerCertificateChain(self):
        return self._session.getPeerCertificateChain()

    def getPeerPrincipal(self):
        return self._session.getPeerPrincipal()

    def getLocalPrincipal(self):
        return self._session.getLocalPrincipal()

    def getSocket(self):
        return self.getSource()


@java_class('javax.net.ssl.SSLSocket')
class SSLSocket(java_net.Socket):
    def __init__(self, *arguments):
        java_net.Socket.__init__(self, *arguments)

    def getHandshakeSession(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def getSSLParameters(self):
        parameters = SSLParameters(self.getEnabledCipherSuites(), self.getEnabledProtocols())
        if self.getNeedClientAuth():
            parameters.setNeedClientAuth(True)
        elif self.getWantClientAuth():
            parameters.setWantClientAuth(True)
        return parameters

    def setSSLParameters(self, parameters):
        suites = parameters.getCipherSuites()
        if suites is not None:
            self.setEnabledCipherSuites(suites)
        protocols = parameters.getProtocols()
        if protocols is not None:
            self.setEnabledProtocols(protocols)
        if parameters.getNeedClientAuth():
            self.setNeedClientAuth(True)
        elif parameters.getWantClientAuth():
            self.setWantClientAuth(True)
        else:
            self.setWantClientAuth(False)

    def getApplicationProtocol(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def getHandshakeApplicationProtocol(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def setHandshakeApplicationProtocolSelector(self, selector):
        raise _exc('java.lang.UnsupportedOperationException')

    def getHandshakeApplicationProtocolSelector(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def toString(self):
        return '[SSL: ' + java_net.Socket.toString(self) + ']'


@java_class('javax.net.ssl.SSLServerSocket')
class SSLServerSocket(java_net.ServerSocket):
    def __init__(self, *arguments):
        java_net.ServerSocket.__init__(self, *arguments)

    def getSSLParameters(self):
        parameters = SSLParameters(self.getEnabledCipherSuites(), self.getEnabledProtocols())
        if self.getNeedClientAuth():
            parameters.setNeedClientAuth(True)
        elif self.getWantClientAuth():
            parameters.setWantClientAuth(True)
        return parameters

    def setSSLParameters(self, parameters):
        suites = parameters.getCipherSuites()
        if suites is not None:
            self.setEnabledCipherSuites(suites)
        protocols = parameters.getProtocols()
        if protocols is not None:
            self.setEnabledProtocols(protocols)
        if parameters.getNeedClientAuth():
            self.setNeedClientAuth(True)
        elif parameters.getWantClientAuth():
            self.setWantClientAuth(True)
        else:
            self.setWantClientAuth(False)

    def toString(self):
        return '[SSL: ' + java_net.ServerSocket.toString(self) + ']'


@java_class('javax.net.ssl.SSLSocketFactory')
class SSLSocketFactory(SocketFactory):
    _default = [None]

    @staticmethod
    def getDefault():
        with _defaults_lock:
            if SSLSocketFactory._default[0] is None:
                try:
                    SSLSocketFactory._default[0] = SSLContext.getDefault().getSocketFactory()
                except java_security.GeneralSecurityException as error:
                    SSLSocketFactory._default[0] = _DefaultSSLSocketFactory(error)
            return SSLSocketFactory._default[0]

    def createSocket(self, *arguments):
        if len(arguments) == 3 and isinstance(arguments[0], java_net.Socket):
            raise _exc('java.lang.UnsupportedOperationException')
        return SocketFactory.createSocket(self, *arguments)


@java_class('javax.net.ssl.DefaultSSLSocketFactory')
class _DefaultSSLSocketFactory(SSLSocketFactory):
    def __init__(self, error):
        self._error = error

    def _fail(self, *arguments):
        raise java_net.SocketException(self._error.toString())

    createSocket = _fail

    def getDefaultCipherSuites(self):
        return string_array(())

    def getSupportedCipherSuites(self):
        return string_array(())


@java_class('javax.net.ssl.SSLServerSocketFactory')
class SSLServerSocketFactory(ServerSocketFactory):
    _default = [None]

    @staticmethod
    def getDefault():
        with _defaults_lock:
            if SSLServerSocketFactory._default[0] is None:
                SSLServerSocketFactory._default[0] = SSLContext.getDefault().getServerSocketFactory()
            return SSLServerSocketFactory._default[0]


_defaults_lock = threading.RLock()


@java_class('javax.net.ssl.SSLContextSpi')
class SSLContextSpi(JavaObject):
    def __init__(self, *arguments):
        pass


@java_class('javax.net.ssl.SSLContext')
class SSLContext(JavaObject):
    _default = [None]

    def __init__(self, spi, provider, protocol):
        self._spi = spi
        self._provider = provider
        self._protocol = protocol

    @staticmethod
    def getDefault():
        with _defaults_lock:
            if SSLContext._default[0] is None:
                SSLContext._default[0] = SSLContext.getInstance('Default')
            return SSLContext._default[0]

    @staticmethod
    def setDefault(context):
        if context is None:
            raise _exc('java.lang.NullPointerException')
        with _defaults_lock:
            SSLContext._default[0] = context
            SSLSocketFactory._default[0] = None
            SSLServerSocketFactory._default[0] = None
            HttpsURLConnection._default_factory[0] = None

    @staticmethod
    def getInstance(protocol, *provider):
        canonical, factory, owner = lookup_service('SSLContext', protocol, provider[0] if provider else None)
        return SSLContext(factory(canonical), owner, str(protocol))

    def getProtocol(self):
        return self._protocol

    def getProvider(self):
        return self._provider

    def init(self, key_managers, trust_managers, random):
        self._spi.engineInit(key_managers, trust_managers, random)

    def getSocketFactory(self):
        return self._spi.engineGetSocketFactory()

    def getServerSocketFactory(self):
        return self._spi.engineGetServerSocketFactory()

    def createSSLEngine(self, *arguments):
        return self._spi.engineCreateSSLEngine(*arguments)

    def getServerSessionContext(self):
        return self._spi.engineGetServerSessionContext()

    def getClientSessionContext(self):
        return self._spi.engineGetClientSessionContext()

    def getDefaultSSLParameters(self):
        return self._spi.engineGetDefaultSSLParameters()

    def getSupportedSSLParameters(self):
        return self._spi.engineGetSupportedSSLParameters()


@java_class('javax.net.ssl.TrustManagerFactorySpi')
class TrustManagerFactorySpi(JavaObject):
    def __init__(self, *arguments):
        pass


@java_class('javax.net.ssl.TrustManagerFactory')
class TrustManagerFactory(JavaObject):
    def __init__(self, spi, provider, algorithm):
        self._spi = spi
        self._provider = provider
        self._algorithm = algorithm

    @staticmethod
    def getDefaultAlgorithm():
        from onegram.emulation.java_security import Security
        return Security.getProperty('ssl.TrustManagerFactory.algorithm') or 'PKIX'

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, factory, owner = lookup_service('TrustManagerFactory', algorithm, provider[0] if provider else None)
        return TrustManagerFactory(factory(owner.getName()), owner, str(algorithm))

    def getAlgorithm(self):
        return self._algorithm

    def getProvider(self):
        return self._provider

    def init(self, source):
        self._spi.engineInit(source)

    def getTrustManagers(self):
        return self._spi.engineGetTrustManagers()


@java_class('javax.net.ssl.KeyManagerFactorySpi')
class KeyManagerFactorySpi(JavaObject):
    def __init__(self, *arguments):
        pass


@java_class('javax.net.ssl.KeyManagerFactory')
class KeyManagerFactory(JavaObject):
    def __init__(self, spi, provider, algorithm):
        self._spi = spi
        self._provider = provider
        self._algorithm = algorithm

    @staticmethod
    def getDefaultAlgorithm():
        from onegram.emulation.java_security import Security
        return Security.getProperty('ssl.KeyManagerFactory.algorithm') or 'PKIX'

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, factory, owner = lookup_service('KeyManagerFactory', algorithm, provider[0] if provider else None)
        return KeyManagerFactory(factory(), owner, str(algorithm))

    def getAlgorithm(self):
        return self._algorithm

    def getProvider(self):
        return self._provider

    def init(self, source, *password):
        self._spi.engineInit(source, *password)

    def getKeyManagers(self):
        return self._spi.engineGetKeyManagers()


def _system_index():
    from onegram.emulation import java_security_cert
    with _index_lock:
        if _system_index_cache[0] is None:
            _system_index_cache[0] = java_security_cert.TrustedCertificateIndex(java_security.system_certificates())
        return _system_index_cache[0]


_index_lock = threading.Lock()
_system_index_cache = [None]


@java_class('com.android.org.conscrypt.TrustManagerImpl')
class TrustManagerImpl(X509ExtendedTrustManager):
    def __init__(self, store=None):
        from onegram.emulation import java_security_cert
        if store is None:
            self._index = _system_index()
            self._system = True
        else:
            certificates = []
            for alias in jcollections._source_items(store.aliases()):
                if store.isCertificateEntry(alias):
                    certificate = store.getCertificate(alias)
                    if isinstance(certificate, java_security.X509Certificate):
                        certificates.append(certificate)
            self._index = java_security_cert.TrustedCertificateIndex(certificates)
            self._system = False
        self._accepted = None
        self._cadata = None

    def anchors_cadata(self):
        if self._cadata is None:
            self._cadata = b''.join(java_security._bytes(anchor.getTrustedCert().getEncoded()) for anchor in self._index.anchors()
                                    if anchor.getTrustedCert() is not None)
        return self._cadata

    def getAcceptedIssuers(self):
        if self._accepted is None:
            self._accepted = [anchor.getTrustedCert() for anchor in self._index.anchors() if anchor.getTrustedCert() is not None]
        return jvm.array_type('java.security.cert.X509Certificate')(list(self._accepted))

    def _check(self, chain, auth_type, client, host=None):
        from onegram.emulation import java_security_cert
        if chain is None or len(chain) == 0:
            raise _exc('java.lang.IllegalArgumentException', 'null or zero-length certificate chain')
        if auth_type is None or not str(auth_type):
            raise _exc('java.lang.IllegalArgumentException', 'null or zero-length authentication type')
        certificates = list(chain)
        trusted = self.trusted_chain(certificates)
        if trusted is None:
            error = java_security.CertPathValidatorException('Trust anchor for certification path not found.')
            raise java_security.CertificateException(error)
        path_certificates, anchor = trusted
        if anchor.getTrustedCert() is not None and anchor.getTrustedCert().equals(path_certificates[0]):
            return [path_certificates[0]]
        try:
            java_security_cert.validate(java_security.CertPath('X.509', path_certificates), [anchor])
            java_security_cert.check_extended_key_usage(path_certificates[0], client)
        except java_security.CertPathValidatorException as error:
            raise java_security.CertificateException(error)
        java_security_cert.check_chain_strength(path_certificates)
        return path_certificates + ([anchor.getTrustedCert()] if anchor.getTrustedCert() is not None and anchor.getTrustedCert() not in path_certificates else [])

    def trusted_chain(self, certificates):
        path = [certificates[0]]
        exact = self._index.find_exact(path[0])
        if exact is not None:
            return path, exact
        pool = certificates[1:]
        for _step in range(len(certificates)):
            current = path[-1]
            issuers = self._index.find_issuers(current)
            if issuers:
                return path, issuers[0]
            following = None
            for candidate in pool:
                if candidate in path or not candidate.getSubjectX500Principal().equals(current.getIssuerX500Principal()):
                    continue
                try:
                    current.verify(candidate.getPublicKey())
                except java_security.GeneralSecurityException:
                    continue
                following = candidate
                break
            if following is None:
                return None
            exact = self._index.find_exact(following)
            if exact is not None:
                return path, exact
            path.append(following)
        return None

    def checkClientTrusted(self, chain, auth_type, *context):
        self._check(chain, auth_type, True)

    def checkServerTrusted(self, chain, auth_type, *context):
        host = None
        if context:
            value = context[0]
            if isinstance(value, str):
                result = self._check(chain, auth_type, False, value)
                return jcollections.ArrayList(result)
            host = _context_host(value)
            identification = _context_identification(value)
            self._check(chain, auth_type, False, host)
            if identification is not None and identification.upper() == 'HTTPS' and host is not None:
                if not OkHostnameVerifier.INSTANCE.verify(host, list(chain)[0]):
                    raise java_security.CertificateException('No subjectAltNames on the certificate match')
            return None
        self._check(chain, auth_type, False)
        return None

    def isUserAddedCertificate(self, certificate):
        return False

    def getTrustedChainForServer(self, chain, auth_type, context):
        return jcollections.ArrayList(self._check(chain, auth_type, False, _context_host(context)))


def _context_host(context):
    if context is None:
        return None
    session = context.getHandshakeSession() if hasattr(context, 'getHandshakeSession') else None
    if session is not None:
        return session.getPeerHost()
    return getattr(context, '_peer_host', None)


def _context_identification(context):
    if context is None:
        return None
    parameters = context.getSSLParameters() if hasattr(context, 'getSSLParameters') else None
    return None if parameters is None else parameters.getEndpointIdentificationAlgorithm()


@java_class('android.security.net.config.RootTrustManager')
class RootTrustManager(X509ExtendedTrustManager):
    def __init__(self, delegate):
        self._delegate = delegate

    def delegate(self):
        return self._delegate

    def checkClientTrusted(self, chain, auth_type, *context):
        self._delegate.checkClientTrusted(chain, auth_type, *context)

    def checkServerTrusted(self, chain, auth_type, *context):
        return self._delegate.checkServerTrusted(chain, auth_type, *context)

    def getAcceptedIssuers(self):
        return self._delegate.getAcceptedIssuers()

    def isUserAddedCertificate(self, certificate):
        return False

    def isSameTrustConfiguration(self, first, second):
        return True


class _TrustManagerFactorySpi(TrustManagerFactorySpi):
    def __init__(self, provider):
        self._provider = provider
        self._managers = None

    def engineInit(self, source):
        if isinstance(source, ManagerFactoryParameters):
            raise java_security.InvalidAlgorithmParameterException('ManagerFactoryParameters not supported')
        if source is not None and not isinstance(source, java_security.KeyStore):
            raise java_security.KeyStoreException('unsupported source')
        manager = TrustManagerImpl(source)
        if self._provider == 'AndroidNSSP':
            manager = RootTrustManager(manager)
        self._managers = [manager]

    def engineGetTrustManagers(self):
        if self._managers is None:
            raise _exc('java.lang.IllegalStateException', 'TrustManagerFactory is not initialized')
        return jvm.array_type(TrustManager)(list(self._managers))


jvm.register(_TrustManagerFactorySpi, 'com.android.org.conscrypt.TrustManagerFactoryImpl')
register_service('TrustManagerFactory', 'PKIX', ('X509', 'X.509'), _TrustManagerFactorySpi, ('AndroidNSSP', 'AndroidOpenSSL'))


@java_class('com.android.org.conscrypt.KeyManagerImpl')
class KeyManagerImpl(X509ExtendedKeyManager):
    def __init__(self, store, password):
        self._entries = {}
        if store is None:
            return
        protection = java_security.KeyStore.PasswordProtection(password)
        for alias in jcollections._source_items(store.aliases()):
            try:
                if store.entryInstanceOf(alias, java_security.KeyStore.PrivateKeyEntry):
                    self._entries[alias] = store.getEntry(alias, protection)
            except (java_security.UnrecoverableEntryException, java_security.KeyStoreException, java_security.NoSuchAlgorithmException):
                continue

    def _aliases(self, key_types, issuers):
        if key_types is None:
            return []
        wanted = [str(kind) for kind in key_types if kind is not None]
        accepted = None if issuers is None or len(issuers) == 0 else list(issuers)
        found = []
        for alias, entry in self._entries.items():
            chain = list(entry.getCertificateChain())
            key = entry.getPrivateKey()
            algorithm = key.getAlgorithm()
            signature = chain[0].getSigAlgName().upper() if chain and isinstance(chain[0], java_security.X509Certificate) else ''
            matched = False
            for kind in wanted:
                base, _, signer = kind.partition('_')
                if base != algorithm:
                    continue
                if signer and not signature.endswith('WITH' + ('ECDSA' if signer == 'EC' else signer)):
                    continue
                matched = True
                break
            if not matched:
                continue
            if accepted is not None and not any(isinstance(certificate, java_security.X509Certificate) and any(
                    certificate.getIssuerX500Principal().equals(issuer) for issuer in accepted) for certificate in chain):
                continue
            found.append(alias)
        return found

    def chooseClientAlias(self, key_types, issuers, socket):
        found = self._aliases(key_types, issuers)
        return found[0] if found else None

    def chooseServerAlias(self, key_type, issuers, socket):
        if key_type is None:
            raise _exc('java.lang.IllegalArgumentException', 'keyType == null')
        found = self._aliases([key_type], issuers)
        return found[0] if found else None

    def chooseEngineClientAlias(self, key_types, issuers, engine):
        return self.chooseClientAlias(key_types, issuers, None)

    def chooseEngineServerAlias(self, key_type, issuers, engine):
        return self.chooseServerAlias(key_type, issuers, None)

    def getClientAliases(self, key_type, issuers):
        found = self._aliases([key_type], issuers)
        return string_array(found) if found else None

    def getServerAliases(self, key_type, issuers):
        if key_type is None:
            raise _exc('java.lang.IllegalArgumentException', 'keyType == null')
        found = self._aliases([key_type], issuers)
        return string_array(found) if found else None

    def getCertificateChain(self, alias):
        entry = self._entries.get(alias)
        if entry is None:
            return None
        return jvm.array_type('java.security.cert.X509Certificate')(list(entry.getCertificateChain()))

    def getPrivateKey(self, alias):
        entry = self._entries.get(alias)
        return None if entry is None else entry.getPrivateKey()


class _KeyManagerFactorySpi(KeyManagerFactorySpi):
    def __init__(self):
        self._store = None
        self._password = None
        self._initialized = False

    def engineInit(self, source, *password):
        if isinstance(source, ManagerFactoryParameters):
            raise java_security.InvalidAlgorithmParameterException('ManagerFactoryParameters not supported')
        if source is not None and not password:
            raise _exc('java.lang.NullPointerException', 'password == null')
        self._store = source
        self._password = password[0] if password else None
        self._initialized = True

    def engineGetKeyManagers(self):
        if not self._initialized:
            raise _exc('java.lang.IllegalStateException', 'KeyManagerFactory is not initialized')
        return jvm.array_type(KeyManager)([KeyManagerImpl(self._store, self._password)])


jvm.register(_KeyManagerFactorySpi, 'com.android.org.conscrypt.KeyManagerFactoryImpl')
register_service('KeyManagerFactory', 'PKIX', ('X509', 'X.509'), _KeyManagerFactorySpi, ('AndroidOpenSSL',))


def default_trust_manager():
    factory = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm())
    factory.init(None)
    return next(manager for manager in factory.getTrustManagers() if isinstance(manager, X509TrustManager))


def default_key_manager():
    factory = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm())
    factory.init(None, None)
    return next(manager for manager in factory.getKeyManagers() if isinstance(manager, X509KeyManager))


_PROTOCOL_RANKS = {'TLSv1': 1, 'TLSv1.1': 2, 'TLSv1.2': 3, 'TLSv1.3': 4}


def context_protocols(name):
    name = str(name)
    upper = name.upper()
    if upper in ('DEFAULT', 'TLS', 'SSL', 'TLSV1.3'):
        return list(DEFAULT_PROTOCOLS)
    canonical = {'TLSV1': 'TLSv1', 'TLSV1.1': 'TLSv1.1', 'TLSV1.2': 'TLSv1.2'}[upper]
    allowed = [protocol for protocol in SUPPORTED_PROTOCOLS if _PROTOCOL_RANKS[protocol] <= _PROTOCOL_RANKS[canonical]]
    enabled = [protocol for protocol in DEFAULT_PROTOCOLS if protocol in allowed]
    return enabled or allowed


class _ContextSpi(SSLContextSpi):
    def __init__(self, protocol):
        self.protocol = protocol
        self.protocols = context_protocols(protocol)
        self.key_manager = None
        self.trust_manager = None
        self.initialized = False
        self.default = protocol.upper() == 'DEFAULT'
        from onegram.emulation import conscrypt
        self.client_sessions = conscrypt.ClientSessionContext()
        self.server_sessions = conscrypt.ServerSessionContext()
        self.native_cache = {}
        self.lock = threading.Lock()
        if self.default:
            self._initialize(None, None)

    def engineInit(self, key_managers, trust_managers, random):
        if self.default:
            raise KeyManagementException('Default SSLContext is initialized automatically')
        self._initialize(key_managers, trust_managers)

    def _initialize(self, key_managers, trust_managers):
        key_manager = None
        if key_managers is not None:
            key_manager = next((manager for manager in key_managers if isinstance(manager, X509KeyManager)), None)
        trust_manager = None
        if trust_managers is not None:
            trust_manager = next((manager for manager in trust_managers if isinstance(manager, X509TrustManager)), None)
            if trust_manager is None and len(trust_managers):
                raise KeyManagementException('No X509TrustManager in ' + jcollections.jstr(list(trust_managers)))
        self.key_manager = key_manager if key_manager is not None else default_key_manager()
        self.trust_manager = trust_manager if trust_manager is not None else default_trust_manager()
        with self.lock:
            self.native_cache.clear()
        self.initialized = True

    def _check(self):
        if not self.initialized:
            raise _exc('java.lang.IllegalStateException', 'SSLContext is not initialized.')

    def engineGetSocketFactory(self):
        self._check()
        from onegram.emulation import conscrypt
        return conscrypt.OpenSSLSocketFactoryImpl(self)

    def engineGetServerSocketFactory(self):
        self._check()
        from onegram.emulation import conscrypt
        return conscrypt.OpenSSLServerSocketFactoryImpl(self)

    def engineCreateSSLEngine(self, *arguments):
        self._check()
        from onegram.emulation import conscrypt
        return conscrypt.ConscryptEngine(self, *arguments)

    def engineGetServerSessionContext(self):
        return self.server_sessions

    def engineGetClientSessionContext(self):
        return self.client_sessions

    def engineGetDefaultSSLParameters(self):
        return SSLParameters(list(TLS13_CIPHER_SUITES) + list(DEFAULT_CIPHER_SUITES) + [SCSV_RENEGOTIATION], self.protocols)

    def engineGetSupportedSSLParameters(self):
        return SSLParameters(list(SUPPORTED_CIPHER_SUITES), list(SUPPORTED_PROTOCOLS))


jvm.register(_ContextSpi, 'com.android.org.conscrypt.OpenSSLContextImpl')
register_service('SSLContext', 'Default', (), _ContextSpi, ('AndroidOpenSSL',))
register_service('SSLContext', 'TLS', ('SSL',), _ContextSpi, ('AndroidOpenSSL',))
register_service('SSLContext', 'TLSv1', (), _ContextSpi, ('AndroidOpenSSL',))
register_service('SSLContext', 'TLSv1.1', (), _ContextSpi, ('AndroidOpenSSL',))
register_service('SSLContext', 'TLSv1.2', (), _ContextSpi, ('AndroidOpenSSL',))
register_service('SSLContext', 'TLSv1.3', (), _ContextSpi, ('AndroidOpenSSL',))


@java_class('javax.net.ssl.HttpsURLConnection')
class HttpsURLConnection(HttpURLConnection):
    _default_verifier = [None]
    _default_factory = [None]

    def __init__(self, url):
        HttpURLConnection.__init__(self, url)
        self.hostnameVerifier = HttpsURLConnection.getDefaultHostnameVerifier()
        self.sslSocketFactory = HttpsURLConnection.getDefaultSSLSocketFactory()

    def getCipherSuite(self):
        raise _exc('java.lang.AbstractMethodError', 'javax.net.ssl.HttpsURLConnection.getCipherSuite')

    def getLocalCertificates(self):
        raise _exc('java.lang.AbstractMethodError', 'javax.net.ssl.HttpsURLConnection.getLocalCertificates')

    def getServerCertificates(self):
        raise _exc('java.lang.AbstractMethodError', 'javax.net.ssl.HttpsURLConnection.getServerCertificates')

    def getPeerPrincipal(self):
        certificates = self.getServerCertificates()
        return certificates[0].getSubjectX500Principal()

    def getLocalPrincipal(self):
        certificates = self.getLocalCertificates()
        return None if certificates is None else certificates[0].getSubjectX500Principal()

    def setHostnameVerifier(self, verifier):
        if verifier is None:
            raise _exc('java.lang.IllegalArgumentException', 'no HostnameVerifier specified')
        self.hostnameVerifier = verifier

    def getHostnameVerifier(self):
        return self.hostnameVerifier

    def setSSLSocketFactory(self, factory):
        if factory is None:
            raise _exc('java.lang.IllegalArgumentException', 'no SSLSocketFactory specified')
        self.sslSocketFactory = factory

    def getSSLSocketFactory(self):
        return self.sslSocketFactory

    @staticmethod
    def getDefaultHostnameVerifier():
        if HttpsURLConnection._default_verifier[0] is None:
            HttpsURLConnection._default_verifier[0] = OkHostnameVerifier.INSTANCE
        return HttpsURLConnection._default_verifier[0]

    @staticmethod
    def setDefaultHostnameVerifier(verifier):
        if verifier is None:
            raise _exc('java.lang.IllegalArgumentException', 'no default HostnameVerifier specified')
        HttpsURLConnection._default_verifier[0] = verifier

    @staticmethod
    def getDefaultSSLSocketFactory():
        with _defaults_lock:
            if HttpsURLConnection._default_factory[0] is None:
                HttpsURLConnection._default_factory[0] = SSLSocketFactory.getDefault()
            return HttpsURLConnection._default_factory[0]

    @staticmethod
    def setDefaultSSLSocketFactory(factory):
        if factory is None:
            raise _exc('java.lang.IllegalArgumentException', 'no default SSLSocketFactory specified')
        HttpsURLConnection._default_factory[0] = factory


@java_class('android.security.NetworkSecurityPolicy')
class NetworkSecurityPolicy(JavaObject):
    _instance = [None]

    @staticmethod
    def getInstance():
        if NetworkSecurityPolicy._instance[0] is None:
            NetworkSecurityPolicy._instance[0] = NetworkSecurityPolicy()
        return NetworkSecurityPolicy._instance[0]

    def isCleartextTrafficPermitted(self, *host):
        return True

    def isCertificateTransparencyVerificationRequired(self, host):
        return False


@java_class('javax.net.ssl.SSLEngine')
class SSLEngine(JavaObject):
    def __init__(self, *arguments):
        self._peer_host = arguments[0] if arguments else None
        self._peer_port = int(arguments[1]) if len(arguments) > 1 else -1

    def getPeerHost(self):
        return self._peer_host

    def getPeerPort(self):
        return self._peer_port

    def getHandshakeSession(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def getApplicationProtocol(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def getHandshakeApplicationProtocol(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def wrap(self, source, *rest):
        if len(rest) == 1:
            sources = source if isinstance(source, list) else [source]
            return self.wrap(sources, 0, len(sources), rest[0])
        raise _exc('java.lang.AbstractMethodError', 'javax.net.ssl.SSLEngine.wrap')

    def unwrap(self, source, *rest):
        if len(rest) == 1:
            destinations = rest[0] if isinstance(rest[0], list) else [rest[0]]
            return self.unwrap(source, destinations, 0, len(destinations))
        raise _exc('java.lang.AbstractMethodError', 'javax.net.ssl.SSLEngine.unwrap')

    def getSSLParameters(self):
        parameters = SSLParameters(self.getEnabledCipherSuites(), self.getEnabledProtocols())
        if self.getNeedClientAuth():
            parameters.setNeedClientAuth(True)
        elif self.getWantClientAuth():
            parameters.setWantClientAuth(True)
        return parameters

    def setSSLParameters(self, parameters):
        suites = parameters.getCipherSuites()
        if suites is not None:
            self.setEnabledCipherSuites(suites)
        protocols = parameters.getProtocols()
        if protocols is not None:
            self.setEnabledProtocols(protocols)
        if parameters.getNeedClientAuth():
            self.setNeedClientAuth(True)
        elif parameters.getWantClientAuth():
            self.setWantClientAuth(True)
        else:
            self.setWantClientAuth(False)


@java_class('javax.net.ssl.SSLEngineResult$Status')
class _EngineStatus(Enum):
    pass


define_enum(_EngineStatus, ('BUFFER_UNDERFLOW', 'BUFFER_OVERFLOW', 'OK', 'CLOSED'))


@java_class('javax.net.ssl.SSLEngineResult$HandshakeStatus')
class _HandshakeStatus(Enum):
    pass


define_enum(_HandshakeStatus, ('NOT_HANDSHAKING', 'FINISHED', 'NEED_TASK', 'NEED_WRAP', 'NEED_UNWRAP', 'NEED_UNWRAP_AGAIN'))


@java_class('javax.net.ssl.SSLEngineResult')
class SSLEngineResult(JavaObject):
    Status = _EngineStatus
    HandshakeStatus = _HandshakeStatus

    def __init__(self, status, handshake_status, consumed, produced, *sequence):
        if status is None or handshake_status is None or int(consumed) < 0 or int(produced) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid Parameter(s)')
        self._status = status
        self._handshake = handshake_status
        self._consumed = int(consumed)
        self._produced = int(produced)

    def getStatus(self):
        return self._status

    def getHandshakeStatus(self):
        return self._handshake

    def bytesConsumed(self):
        return self._consumed

    def bytesProduced(self):
        return self._produced

    def toString(self):
        return 'Status = %s HandshakeStatus = %s\nbytesConsumed = %d bytesProduced = %d' % (self._status.name(), self._handshake.name(), self._consumed, self._produced)

