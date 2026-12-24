import collections
import os
import ssl
import tempfile
import threading
import time

from onegram import jcollections, jvm, paths
from onegram.emulation import java_io, java_net, java_nio, java_security, javax_net_ssl
from onegram.emulation.java_net import SocketException, SocketTimeoutException
from onegram.emulation.javax_net_ssl import (DEFAULT_CIPHER_SUITES, SCSV_RENEGOTIATION, SUPPORTED_CIPHER_SUITES, SUPPORTED_PROTOCOLS, TLS13_CIPHER_SUITES,
                                             CIPHER_SUITES, OPENSSL_TO_JAVA, ExtendedSSLSession, HandshakeCompletedEvent, RootTrustManager,
                                             SSLEngine, SSLEngineResult, SSLException, SSLHandshakeException, SSLPeerUnverifiedException,
                                             SSLProtocolException, SSLServerSocket, SSLSessionBindingEvent, SSLSessionBindingListener, SSLSessionContext,
                                             SSLServerSocketFactory, SSLSocket, SSLSocketFactory, TrustManagerImpl, X509ExtendedTrustManager,
                                             check_cipher_suites, check_protocols, string_array)
from onegram.jvm import java_class

PACKET_BUFFER_SIZE = 16709
APPLICATION_BUFFER_SIZE = 16384
_RECORD_OVERHEAD = 325
_VERSIONS = {'TLSv1': ssl.TLSVersion.TLSv1, 'TLSv1.1': ssl.TLSVersion.TLSv1_1, 'TLSv1.2': ssl.TLSVersion.TLSv1_2, 'TLSv1.3': ssl.TLSVersion.TLSv1_3}
_DISABLE = {'TLSv1': ssl.OP_NO_TLSv1, 'TLSv1.1': ssl.OP_NO_TLSv1_1, 'TLSv1.2': ssl.OP_NO_TLSv1_2, 'TLSv1.3': ssl.OP_NO_TLSv1_3}


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _now():
    return int(time.time() * 1000)


class Parameters(object):
    def __init__(self, spi, client=True):
        self.spi = spi
        self.protocols = list(spi.protocols)
        self.cipher_suites = list(TLS13_CIPHER_SUITES) + list(DEFAULT_CIPHER_SUITES) + [SCSV_RENEGOTIATION]
        self.client = client
        self.need_client_auth = False
        self.want_client_auth = False
        self.session_creation = True
        self.session_tickets = False
        self.hostname = None
        self.application_protocols = []
        self.identification = None
        self.server_names = None
        self.matchers = None
        self.cipher_order = False

    def copy(self):
        clone = Parameters.__new__(Parameters)
        clone.__dict__.update(self.__dict__)
        clone.protocols = list(self.protocols)
        clone.cipher_suites = list(self.cipher_suites)
        clone.application_protocols = list(self.application_protocols)
        return clone

    def ssl_parameters(self):
        parameters = javax_net_ssl.SSLParameters(self.cipher_suites, self.protocols)
        if self.need_client_auth:
            parameters.setNeedClientAuth(True)
        elif self.want_client_auth:
            parameters.setWantClientAuth(True)
        parameters.setEndpointIdentificationAlgorithm(self.identification)
        parameters.setUseCipherSuitesOrder(self.cipher_order)
        if self.server_names is not None:
            parameters.setServerNames(jcollections.ArrayList(self.server_names))
        elif self.hostname is not None and self.client and _valid_sni(self.hostname):
            parameters.setServerNames(jcollections.ArrayList([javax_net_ssl.SNIHostName(self.hostname)]))
        if self.matchers is not None:
            parameters.setSNIMatchers(jcollections.ArrayList(self.matchers))
        parameters.setApplicationProtocols(self.application_protocols)
        return parameters

    def apply(self, parameters):
        suites = parameters.getCipherSuites()
        if suites is not None:
            self.cipher_suites = check_cipher_suites(suites)
        protocols = parameters.getProtocols()
        if protocols is not None:
            self.protocols = check_protocols(protocols)
        if parameters.getNeedClientAuth():
            self.need_client_auth, self.want_client_auth = True, False
        elif parameters.getWantClientAuth():
            self.need_client_auth, self.want_client_auth = False, True
        else:
            self.need_client_auth = self.want_client_auth = False
        self.identification = parameters.getEndpointIdentificationAlgorithm()
        self.cipher_order = parameters.getUseCipherSuitesOrder()
        names = parameters.getServerNames()
        if names is not None:
            self.server_names = list(jcollections._source_items(names))
            for name in self.server_names:
                if isinstance(name, javax_net_ssl.SNIHostName):
                    self.hostname = name.getAsciiName()
        matchers = parameters.getSNIMatchers()
        self.matchers = None if matchers is None else list(jcollections._source_items(matchers))
        self.application_protocols = [str(value) for value in parameters.getApplicationProtocols()]


def _valid_sni(host):
    if not host or '.' not in host or java_net.InetAddress.isNumeric(host):
        return False
    return not host.endswith('.')


def _openssl_trust(manager):
    if type(manager) is TrustManagerImpl:
        return manager
    if type(manager) is RootTrustManager and type(manager.delegate()) is TrustManagerImpl:
        return manager.delegate()
    return None


def _pem(label, data):
    import base64
    body = base64.encodebytes(data).decode('ascii').replace('\n', '')
    lines = [body[index:index + 64] for index in range(0, len(body), 64)]
    return '-----BEGIN %s-----\n%s\n-----END %s-----\n' % (label, '\n'.join(lines), label)


def _load_identity(context, chain, key):
    native = java_security.native_key(key, True)
    directory = paths.get('cache')
    os.makedirs(directory, exist_ok=True)
    handle, target = tempfile.mkstemp(prefix='tls', suffix='.pem', dir=directory)
    try:
        with os.fdopen(handle, 'w') as output:
            output.write(_pem('PRIVATE KEY', native.pkcs8()))
            for certificate in chain:
                output.write(_pem('CERTIFICATE', java_security._bytes(certificate.getEncoded())))
        context.load_cert_chain(target)
    finally:
        try:
            os.remove(target)
        except OSError:
            pass


class NativeConfiguration(object):
    def __init__(self, context, openssl_trust, client):
        self.context = context
        self.openssl_trust = openssl_trust
        self.client = client


def native_context(spi, parameters, owner):
    trust = spi.trust_manager
    openssl_trust = _openssl_trust(trust)
    alias = None
    aliases = ()
    manager = spi.key_manager
    if parameters.client:
        if manager is not None:
            alias = manager.chooseClientAlias(string_array(('RSA', 'EC')), None, owner) if not isinstance(owner, SSLEngine) else \
                manager.chooseEngineClientAlias(string_array(('RSA', 'EC')), None, owner)
        aliases = (alias,) if alias is not None else ()
    elif manager is not None:
        found = []
        for kind in ('RSA', 'EC'):
            chosen = manager.chooseServerAlias(kind, None, owner) if not isinstance(owner, SSLEngine) else manager.chooseEngineServerAlias(kind, None, owner)
            if chosen is not None and chosen not in found:
                found.append(chosen)
        aliases = tuple(found)
    key = (parameters.client, tuple(parameters.protocols), tuple(parameters.cipher_suites), parameters.need_client_auth, parameters.want_client_auth,
           parameters.session_tickets, tuple(parameters.application_protocols), id(openssl_trust) if openssl_trust is not None else None, aliases,
           parameters.cipher_order)
    with spi.lock:
        cached = spi.native_cache.get(key)
        if cached is not None:
            return cached
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT if parameters.client else ssl.PROTOCOL_TLS_SERVER)
    context.check_hostname = False
    enabled = [protocol for protocol in SUPPORTED_PROTOCOLS if protocol in parameters.protocols]
    tls13 = [suite for suite in parameters.cipher_suites if suite in TLS13_CIPHER_SUITES]
    legacy = [CIPHER_SUITES[suite] for suite in parameters.cipher_suites if suite in CIPHER_SUITES]
    if not tls13 and 'TLSv1.3' in enabled:
        enabled.remove('TLSv1.3')
    if not legacy:
        enabled = [protocol for protocol in enabled if protocol == 'TLSv1.3']
    if not enabled:
        raise SSLHandshakeException('No enabled protocols; SSLv3 is no longer supported and was filtered from the list')
    context.minimum_version = _VERSIONS[enabled[0]]
    context.maximum_version = _VERSIONS[enabled[-1]]
    for protocol in SUPPORTED_PROTOCOLS:
        if protocol not in enabled and _VERSIONS[enabled[0]] < _VERSIONS[protocol] < _VERSIONS[enabled[-1]]:
            context.options |= _DISABLE[protocol]
    security = '@SECLEVEL=0:' if ('TLSv1' in enabled or 'TLSv1.1' in enabled) else ''
    if legacy:
        context.set_ciphers(security + ':'.join(legacy))
    if parameters.cipher_order and not parameters.client:
        context.options |= ssl.OP_CIPHER_SERVER_PREFERENCE
    if not parameters.session_tickets:
        context.options |= ssl.OP_NO_TICKET
    if parameters.application_protocols:
        context.set_alpn_protocols(list(parameters.application_protocols))
    if not parameters.client:
        context.sni_callback = _record_server_name
    if parameters.client:
        if openssl_trust is not None:
            context.verify_mode = ssl.CERT_REQUIRED
            context.verify_flags |= ssl.VERIFY_X509_PARTIAL_CHAIN
            context.load_verify_locations(cadata=openssl_trust.anchors_cadata())
        else:
            context.verify_mode = ssl.CERT_NONE
    else:
        if parameters.need_client_auth or parameters.want_client_auth:
            context.verify_mode = ssl.CERT_REQUIRED if parameters.need_client_auth else ssl.CERT_OPTIONAL
            context.verify_flags |= ssl.VERIFY_X509_PARTIAL_CHAIN
            if openssl_trust is not None:
                context.load_verify_locations(cadata=openssl_trust.anchors_cadata())
            else:
                issuers = [java_security._bytes(certificate.getEncoded()) for certificate in (trust.getAcceptedIssuers() or [])]
                if issuers:
                    context.load_verify_locations(cadata=b''.join(issuers))
        else:
            context.verify_mode = ssl.CERT_NONE
    for chosen in aliases:
        chain = manager.getCertificateChain(chosen)
        private = manager.getPrivateKey(chosen)
        if chain is not None and private is not None and len(chain):
            _load_identity(context, list(chain), private)
    configuration = NativeConfiguration(context, openssl_trust, parameters.client)
    with spi.lock:
        spi.native_cache[key] = configuration
    return configuration


def _record_server_name(native_object, name, context):
    native_object.requested_server_name = name
    matchers = getattr(native_object, 'sni_matchers', None)
    if name is None or not matchers:
        return None
    host = javax_net_ssl.SNIHostName(name)
    if any(matcher.getType() == 0 and matcher.matches(host) for matcher in matchers):
        return None
    return ssl.ALERT_DESCRIPTION_UNRECOGNIZED_NAME


def _ssl_reason(error):
    reason = getattr(error, 'reason', None)
    library = getattr(error, 'library', None)
    if reason:
        return '%s:%s' % (library or 'SSL routines', reason)
    return str(error)


def handshake_failure(error, handle):
    if isinstance(error, ssl.SSLCertVerificationError):
        code = getattr(error, 'verify_code', 0)
        if code in (9, 10):
            cause = java_security.CertificateExpiredException(error.verify_message) if code == 10 else java_security.CertificateNotYetValidException(error.verify_message)
            validation = java_security.CertPathValidatorException('timestamp check failed', cause)
        else:
            validation = java_security.CertPathValidatorException('Trust anchor for certification path not found.')
        certificate_error = java_security.CertificateException(validation)
        failure = SSLHandshakeException(certificate_error.getMessage())
        failure.initCause(certificate_error)
        return failure
    if isinstance(error, (ssl.SSLEOFError, ConnectionResetError, BrokenPipeError)):
        return SSLHandshakeException('Connection closed by peer')
    protocol = SSLProtocolException('SSL handshake aborted: ssl=0x%x: Failure in SSL library, usually a protocol error\n%s' % (handle, _ssl_reason(error)))
    failure = SSLHandshakeException('Handshake failed')
    failure.initCause(protocol)
    return failure


def certificate_failure(error):
    failure = SSLHandshakeException(error.getMessage() if error.getMessage() is not None else error.toString())
    failure.initCause(error)
    return failure


def auth_type(suite, protocol):
    if protocol == 'TLSv1.3' or suite in TLS13_CIPHER_SUITES:
        return 'GENERIC'
    name = suite[4:] if suite.startswith('TLS_') else suite
    return name.split('_WITH_', 1)[0]


def chain_certificates(native_object):
    inner = getattr(native_object, '_sslobj', native_object)
    getter = getattr(inner, 'get_unverified_chain', None)
    if getter is not None:
        chain = getter() or []
        return [java_security.certificate_from_der(certificate.public_bytes(ssl._ssl.ENCODING_DER)) for certificate in chain]
    leaf = native_object.getpeercert(True)
    return [java_security.certificate_from_der(leaf)] if leaf else []


def verify_peer(owner, native_object, parameters, trust, session):
    chain = chain_certificates(native_object)
    session._peer_certificates = chain
    configuration_trust = _openssl_trust(trust)
    host = parameters.hostname or session.getPeerHost()
    if parameters.client:
        if not chain:
            raise SSLHandshakeException('Server did not send a certificate')
        if configuration_trust is not None:
            from onegram.emulation import java_security_cert
            try:
                java_security_cert.check_extended_key_usage(chain[0], False)
                java_security_cert.check_chain_strength(chain[1:] if len(chain) > 1 else chain)
            except java_security.CertPathValidatorException as error:
                raise certificate_failure(java_security.CertificateException(error))
            except java_security.CertificateException as error:
                raise certificate_failure(error)
            identification = parameters.identification
            if identification is not None and identification.upper() == 'HTTPS' and host is not None:
                if not javax_net_ssl.OkHostnameVerifier.INSTANCE.verify(host, chain[0]):
                    raise certificate_failure(java_security.CertificateException('No subjectAltNames on the certificate match'))
            return
        array = jvm.array_type('java.security.cert.X509Certificate')(chain)
        kind = auth_type(session.getCipherSuite(), session.getProtocol())
        owner._handshake_session = session
        try:
            if isinstance(trust, X509ExtendedTrustManager):
                trust.checkServerTrusted(array, kind, owner)
            else:
                trust.checkServerTrusted(array, kind)
        except java_security.CertificateException as error:
            raise certificate_failure(error)
        except jvm.require_class('java.lang.RuntimeException')._python_class as error:
            raise certificate_failure(error)
        return
    if chain and configuration_trust is None:
        array = jvm.array_type('java.security.cert.X509Certificate')(chain)
        kind = chain[0].getPublicKey().getAlgorithm()
        owner._handshake_session = session
        try:
            if isinstance(trust, X509ExtendedTrustManager):
                trust.checkClientTrusted(array, kind, owner)
            else:
                trust.checkClientTrusted(array, kind)
        except java_security.CertificateException as error:
            raise certificate_failure(error)


@java_class('com.android.org.conscrypt.SSLNullSession')
class NullSession(ExtendedSSLSession):
    def __init__(self):
        self._creation = _now()

    def getApplicationBufferSize(self):
        return APPLICATION_BUFFER_SIZE

    def getCipherSuite(self):
        return 'SSL_NULL_WITH_NULL_NULL'

    def getCreationTime(self):
        return self._creation

    def getId(self):
        return jvm.array_type('byte')([])

    def getLastAccessedTime(self):
        return self._creation

    def getLocalCertificates(self):
        return None

    def getLocalPrincipal(self):
        return None

    def getPacketBufferSize(self):
        return PACKET_BUFFER_SIZE

    def getPeerCertificateChain(self):
        raise SSLPeerUnverifiedException('No peer certificate')

    def getPeerCertificates(self):
        raise SSLPeerUnverifiedException('No peer certificate')

    def getPeerHost(self):
        return None

    def getPeerPort(self):
        return -1

    def getPeerPrincipal(self):
        raise SSLPeerUnverifiedException('No peer certificate')

    def getProtocol(self):
        return 'NONE'

    def getSessionContext(self):
        return None

    def getValue(self, name):
        raise _exc('java.lang.UnsupportedOperationException', 'All calls to this method should be intercepted by ExternalSession.')

    def getValueNames(self):
        raise _exc('java.lang.UnsupportedOperationException', 'All calls to this method should be intercepted by ExternalSession.')

    def invalidate(self):
        return None

    def isValid(self):
        return False

    def putValue(self, name, value):
        raise _exc('java.lang.UnsupportedOperationException', 'All calls to this method should be intercepted by ExternalSession.')

    def removeValue(self, name):
        raise _exc('java.lang.UnsupportedOperationException', 'All calls to this method should be intercepted by ExternalSession.')

    def getRequestedServerNames(self):
        return jcollections.UnmodifiableList(jcollections.ArrayList())

    def getStatusResponses(self):
        return jcollections.UnmodifiableList(jcollections.ArrayList())


@java_class('com.android.org.conscrypt.ActiveSession')
class ActiveSession(ExtendedSSLSession):
    def __init__(self, context, host, port, protocol, suite, native_session=None):
        self._context = context
        self._host = host
        self._port = port
        self._protocol = protocol
        self._suite = suite
        self._native = native_session
        self._creation = int(native_session.time * 1000) if native_session is not None and native_session.time else _now()
        self._accessed = self._creation
        self._identifier = bytes(native_session.id) if native_session is not None else b''
        self._peer_certificates = []
        self._local_certificates = None
        self._values = collections.OrderedDict()
        self._valid = True
        self._requested = []
        self._application_protocol = None

    def _touch(self):
        self._accessed = _now()

    def getApplicationBufferSize(self):
        return APPLICATION_BUFFER_SIZE

    def getPacketBufferSize(self):
        return PACKET_BUFFER_SIZE

    def getCipherSuite(self):
        return self._suite

    def getProtocol(self):
        return self._protocol

    def getCreationTime(self):
        return self._creation

    def getLastAccessedTime(self):
        return self._accessed

    def getId(self):
        return java_security._array(self._identifier)

    def getPeerHost(self):
        return self._host

    def getPeerPort(self):
        return self._port

    def _check_peer(self):
        if not self._peer_certificates:
            raise SSLPeerUnverifiedException('No peer certificates')

    def getPeerCertificates(self):
        self._check_peer()
        return jvm.array_type('java.security.cert.Certificate')(list(self._peer_certificates))

    def getPeerCertificateChain(self):
        self._check_peer()
        from onegram.emulation import javax_security_cert
        return javax_security_cert.wrap_chain(self._peer_certificates)

    def getPeerPrincipal(self):
        self._check_peer()
        return self._peer_certificates[0].getSubjectX500Principal()

    def getLocalCertificates(self):
        if not self._local_certificates:
            return None
        return jvm.array_type('java.security.cert.Certificate')(list(self._local_certificates))

    def getLocalPrincipal(self):
        if not self._local_certificates:
            return None
        return self._local_certificates[0].getSubjectX500Principal()

    def getSessionContext(self):
        return self._context

    def invalidate(self):
        self._valid = False
        if self._context is not None:
            self._context._remove(self)

    def isValid(self):
        if not self._valid:
            return False
        timeout = self._context.getSessionTimeout() if self._context is not None else 0
        return timeout == 0 or _now() - self._creation < timeout * 1000

    def putValue(self, name, value):
        if name is None or value is None:
            raise _exc('java.lang.IllegalArgumentException', 'name == null || value == null')
        previous = self._values.get(name)
        self._values[name] = value
        if isinstance(value, SSLSessionBindingListener):
            value.valueBound(SSLSessionBindingEvent(self, name))
        if isinstance(previous, SSLSessionBindingListener) and previous is not value:
            previous.valueUnbound(SSLSessionBindingEvent(self, name))

    def getValue(self, name):
        if name is None:
            raise _exc('java.lang.IllegalArgumentException', 'name == null')
        return self._values.get(name)

    def removeValue(self, name):
        if name is None:
            raise _exc('java.lang.IllegalArgumentException', 'name == null')
        previous = self._values.pop(name, None)
        if isinstance(previous, SSLSessionBindingListener):
            previous.valueUnbound(SSLSessionBindingEvent(self, name))

    def getValueNames(self):
        return string_array(self._values.keys())

    def getRequestedServerNames(self):
        return jcollections.UnmodifiableList(jcollections.ArrayList(self._requested))

    def getStatusResponses(self):
        return jcollections.UnmodifiableList(jcollections.ArrayList())

    def toString(self):
        return 'Session(%d|%s)' % (self._creation, self._suite)


@java_class('com.android.org.conscrypt.AbstractSessionContext')
class AbstractSessionContext(SSLSessionContext):
    def __init__(self, size):
        self._size = size
        self._timeout = 28800
        self._sessions = collections.OrderedDict()
        self._lock = threading.Lock()

    def _trim(self):
        while self._size > 0 and len(self._sessions) > self._size:
            self._sessions.popitem(last=False)

    def _store(self, key, session):
        with self._lock:
            self._sessions.pop(key, None)
            self._sessions[key] = session
            self._trim()

    def _remove(self, session):
        with self._lock:
            for key, value in list(self._sessions.items()):
                if value is session:
                    del self._sessions[key]

    def _valid_sessions(self):
        with self._lock:
            sessions = list(self._sessions.items())
        alive = []
        for key, session in sessions:
            if session.isValid():
                alive.append((key, session))
            else:
                self._remove(session)
        return alive

    def getIds(self):
        return jcollections.Enumeration([session.getId() for _key, session in self._valid_sessions()])

    def getSession(self, identifier):
        if identifier is None:
            raise _exc('java.lang.NullPointerException', 'sessionId')
        wanted = java_security._bytes(identifier)
        for _key, session in self._valid_sessions():
            if session._identifier == wanted:
                return session
        return None

    def getSessionCacheSize(self):
        return self._size

    def setSessionCacheSize(self, size):
        if int(size) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'size < 0')
        self._size = int(size)
        with self._lock:
            self._trim()

    def getSessionTimeout(self):
        return self._timeout

    def setSessionTimeout(self, seconds):
        if int(seconds) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'seconds < 0')
        self._timeout = int(seconds)
        self._valid_sessions()


@java_class('com.android.org.conscrypt.ClientSessionContext')
class ClientSessionContext(AbstractSessionContext):
    def __init__(self):
        AbstractSessionContext.__init__(self, 10)

    def lookup(self, host, port):
        if host is None:
            return None
        with self._lock:
            session = self._sessions.get((host.lower(), port))
        if session is None or not session.isValid():
            return None
        return session

    def remember(self, session):
        if session.getPeerHost() is not None and session._native is not None:
            self._store((session.getPeerHost().lower(), session.getPeerPort()), session)


@java_class('com.android.org.conscrypt.ServerSessionContext')
class ServerSessionContext(AbstractSessionContext):
    def __init__(self):
        AbstractSessionContext.__init__(self, 100)

    def remember(self, session):
        if session._identifier:
            self._store(session._identifier, session)


class _Transport(object):
    def __init__(self, socket_object):
        self._socket = socket_object
        native = type(socket_object).getInputStream is java_net.Socket.getInputStream and type(socket_object).getOutputStream is java_net.Socket.getOutputStream
        self._native = native and isinstance(socket_object, java_net.Socket)
        self._buffer = None

    def receive(self, size):
        if self._native:
            return self._socket._receive(size)
        stream = self._socket.getInputStream()
        if self._buffer is None or len(self._buffer) < size:
            self._buffer = jvm.array_type('byte')(size)
        count = stream.read(self._buffer, 0, size)
        if count < 0:
            return b''
        return java_io.read_bytes(self._buffer, 0, count)

    def send(self, data):
        if self._native:
            self._socket._send(data)
            return
        stream = self._socket.getOutputStream()
        stream.write(java_io._byte_array(data), 0, len(data))
        stream.flush()


class Channel(object):
    def __init__(self, configuration, server_side, hostname, transport):
        self.incoming = ssl.MemoryBIO()
        self.outgoing = ssl.MemoryBIO()
        self.object = configuration.context.wrap_bio(self.incoming, self.outgoing, server_side=server_side,
                                                     server_hostname=hostname if not server_side and _valid_sni(hostname) else None)
        self.transport = transport
        self.object_lock = threading.RLock()
        self.send_lock = threading.Lock()
        self.read_lock = threading.Lock()
        self.inbound_closed = False

    def flush(self):
        with self.send_lock:
            with self.object_lock:
                data = self.outgoing.read()
            if data:
                self.transport.send(data)

    def fill(self):
        data = self.transport.receive(PACKET_BUFFER_SIZE)
        with self.object_lock:
            if data:
                self.incoming.write(data)
            else:
                self.incoming.write_eof()
        return bool(data)

    def handshake(self):
        while True:
            try:
                with self.object_lock:
                    self.object.do_handshake()
                self.flush()
                return
            except ssl.SSLWantReadError:
                self.flush()
                if not self.fill():
                    with self.object_lock:
                        try:
                            self.object.do_handshake()
                        except ssl.SSLWantReadError:
                            raise ssl.SSLEOFError('EOF occurred in violation of protocol')

    def read(self, size):
        with self.read_lock:
            while True:
                try:
                    with self.object_lock:
                        return self.object.read(size)
                except ssl.SSLWantReadError:
                    pass
                except ssl.SSLZeroReturnError:
                    self.inbound_closed = True
                    return b''
                except ssl.SSLEOFError:
                    self.inbound_closed = True
                    return b''
                self.flush()
                if not self.fill():
                    with self.object_lock:
                        try:
                            data = self.object.read(size)
                        except (ssl.SSLWantReadError, ssl.SSLZeroReturnError, ssl.SSLEOFError):
                            self.inbound_closed = True
                            return b''
                    return data

    def write(self, data):
        view = memoryview(data)
        while view:
            with self.object_lock:
                written = self.object.write(view)
            view = view[written:]
            self.flush()

    def pending(self):
        with self.object_lock:
            return self.object.pending()

    def shutdown(self):
        with self.object_lock:
            try:
                self.object.unwrap()
            except (ssl.SSLWantReadError, ssl.SSLError, ValueError):
                pass
        self.flush()


class _SSLInputStream(java_io.InputStream):
    def __init__(self, owner):
        self._owner = owner

    def read(self, *arguments):
        if not arguments:
            data = self._owner._read_data(1)
            return data[0] if data else -1
        buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
        if offset < 0 or length < 0 or offset + length > len(buffer):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; regionStart=%d; regionLength=%d' % (len(buffer), offset, length))
        if length == 0:
            return 0
        data = self._owner._read_data(length)
        if not data:
            return -1
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def _read_chunk(self, size):
        return self._owner._read_data(size)

    def available(self):
        return self._owner._available()

    def close(self):
        self._owner.close()


class _SSLOutputStream(java_io.OutputStream):
    def __init__(self, owner):
        self._owner = owner

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self._owner._write_data(bytes((arguments[0] & 0xff,)))
            return
        buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
        if offset < 0 or length < 0 or offset + length > len(buffer):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; regionStart=%d; regionLength=%d' % (len(buffer), offset, length))
        if length:
            self._owner._write_data(java_io.read_bytes(buffer, offset, length))

    def write_python(self, data):
        if data:
            self._owner._write_data(bytes(data))

    def flush(self):
        if self._owner.isClosed():
            raise SocketException('Socket is closed')

    def close(self):
        self._owner.close()


_NEW = 0
_HANDSHAKING = 1
_READY = 2
_CLOSED = 3


@java_class('com.android.org.conscrypt.OpenSSLSocketImpl')
class OpenSSLSocketImpl(SSLSocket):
    def __init__(self, spi, raw, host=None, port=-1, auto_close=True, parameters=None, wrapped=False):
        self._init_state()
        self._spi = spi
        self._parameters = parameters.copy() if parameters is not None else Parameters(spi)
        self._raw = raw
        self._wrapped = wrapped
        self._auto_close = auto_close
        self._peer_host = host
        self._peer_port = port
        self._state = _NEW
        self._handshake_lock = threading.RLock()
        self._channel = None
        self._session = None
        self._handshake_session = None
        self._handshake_alpn = None
        self._listeners = []
        self._input = None
        self._output = None
        if host is not None and self._parameters.client and self._parameters.hostname is None:
            self._parameters.hostname = host

    def _transport(self):
        return _Transport(self._raw)

    def connect(self, endpoint, timeout=0):
        self._raw.connect(endpoint, timeout)
        if self._peer_host is None and isinstance(endpoint, java_net.InetSocketAddress):
            self._peer_host = endpoint.getHostString()
            self._peer_port = endpoint.getPort()
            if self._parameters.client and self._parameters.hostname is None:
                self._parameters.hostname = self._peer_host

    def bind(self, endpoint):
        self._raw.bind(endpoint)

    def getInetAddress(self):
        return self._raw.getInetAddress()

    def getPort(self):
        return self._raw.getPort()

    def getLocalAddress(self):
        return self._raw.getLocalAddress()

    def getLocalPort(self):
        return self._raw.getLocalPort()

    def getRemoteSocketAddress(self):
        return self._raw.getRemoteSocketAddress()

    def getLocalSocketAddress(self):
        return self._raw.getLocalSocketAddress()

    def isConnected(self):
        return self._raw.isConnected()

    def isBound(self):
        return self._raw.isBound()

    def isClosed(self):
        return self._state == _CLOSED

    def isInputShutdown(self):
        return self._raw.isInputShutdown()

    def isOutputShutdown(self):
        return self._raw.isOutputShutdown()

    def setSoTimeout(self, timeout):
        self._raw.setSoTimeout(timeout)

    def getSoTimeout(self):
        return self._raw.getSoTimeout()

    def setTcpNoDelay(self, value):
        self._raw.setTcpNoDelay(value)

    def getTcpNoDelay(self):
        return self._raw.getTcpNoDelay()

    def setKeepAlive(self, value):
        self._raw.setKeepAlive(value)

    def getKeepAlive(self):
        return self._raw.getKeepAlive()

    def setSendBufferSize(self, size):
        self._raw.setSendBufferSize(size)

    def getSendBufferSize(self):
        return self._raw.getSendBufferSize()

    def setReceiveBufferSize(self, size):
        self._raw.setReceiveBufferSize(size)

    def getReceiveBufferSize(self):
        return self._raw.getReceiveBufferSize()

    def setSoLinger(self, enabled, linger):
        self._raw.setSoLinger(enabled, linger)

    def getSoLinger(self):
        return self._raw.getSoLinger()

    def setReuseAddress(self, value):
        self._raw.setReuseAddress(value)

    def getReuseAddress(self):
        return self._raw.getReuseAddress()

    def setTrafficClass(self, value):
        self._raw.setTrafficClass(value)

    def getTrafficClass(self):
        return self._raw.getTrafficClass()

    def setOOBInline(self, value):
        raise SocketException('Method setOOBInline() is not supported.')

    def sendUrgentData(self, value):
        raise SocketException('Method sendUrgentData() is not supported.')

    def shutdownInput(self):
        raise _exc('java.lang.UnsupportedOperationException', 'Method shutdownInput() is not supported.')

    def shutdownOutput(self):
        raise _exc('java.lang.UnsupportedOperationException', 'Method shutdownOutput() is not supported.')

    def getChannel(self):
        return None

    def getSupportedCipherSuites(self):
        return string_array(SUPPORTED_CIPHER_SUITES)

    def getEnabledCipherSuites(self):
        return string_array(self._parameters.cipher_suites)

    def setEnabledCipherSuites(self, suites):
        self._parameters.cipher_suites = check_cipher_suites(suites)

    def getSupportedProtocols(self):
        return string_array(SUPPORTED_PROTOCOLS)

    def getEnabledProtocols(self):
        return string_array(self._parameters.protocols)

    def setEnabledProtocols(self, protocols):
        self._parameters.protocols = check_protocols(protocols)

    def setUseClientMode(self, mode):
        if self._state != _NEW:
            raise _exc('java.lang.IllegalArgumentException', 'Could not change the mode after the initial handshake has begun.')
        self._parameters.client = bool(mode)

    def getUseClientMode(self):
        return self._parameters.client

    def setNeedClientAuth(self, value):
        self._parameters.need_client_auth = bool(value)
        self._parameters.want_client_auth = False

    def getNeedClientAuth(self):
        return self._parameters.need_client_auth

    def setWantClientAuth(self, value):
        self._parameters.want_client_auth = bool(value)
        self._parameters.need_client_auth = False

    def getWantClientAuth(self):
        return self._parameters.want_client_auth

    def setEnableSessionCreation(self, value):
        self._parameters.session_creation = bool(value)

    def getEnableSessionCreation(self):
        return self._parameters.session_creation

    def setUseSessionTickets(self, value):
        self._parameters.session_tickets = bool(value)

    def setHostname(self, hostname):
        self._parameters.hostname = hostname
        if hostname is not None:
            self._peer_host = hostname

    def getHostname(self):
        return self._parameters.hostname

    def getHostnameOrIP(self):
        if self._parameters.hostname is not None:
            return self._parameters.hostname
        address = self._raw.getInetAddress()
        return None if address is None else address.getHostAddress()

    def setChannelIdEnabled(self, enabled):
        return None

    def setChannelIdPrivateKey(self, key):
        return None

    def getChannelId(self):
        raise _exc('java.lang.IllegalStateException', 'Channel ID is only available after handshake completes')

    def setAlpnProtocols(self, protocols):
        if protocols is None:
            self._parameters.application_protocols = []
            return
        if isinstance(protocols, list) and protocols and isinstance(protocols[0], str):
            self._parameters.application_protocols = [str(value) for value in protocols]
            return
        data = java_security._bytes(protocols)
        values = []
        index = 0
        while index < len(data):
            length = data[index]
            values.append(data[index + 1:index + 1 + length].decode('ascii'))
            index += 1 + length
        self._parameters.application_protocols = values

    def setApplicationProtocols(self, protocols):
        self._parameters.application_protocols = [str(value) for value in protocols]

    def getApplicationProtocols(self):
        return string_array(self._parameters.application_protocols)

    def getAlpnSelectedProtocol(self):
        protocol = self.getApplicationProtocol()
        return None if not protocol else java_security._array(protocol.encode('ascii'))

    def getApplicationProtocol(self):
        if self._state != _READY or self._channel is None:
            return None
        with self._channel.object_lock:
            return self._channel.object.selected_alpn_protocol() or ''

    def getHandshakeApplicationProtocol(self):
        if self._handshake_session is None:
            return None
        return self._handshake_alpn or ''

    def getSSLParameters(self):
        return self._parameters.ssl_parameters()

    def setSSLParameters(self, parameters):
        self._parameters.apply(parameters)

    def _set_option(self, level, name, value):
        self._raw._set_option(level, name, value)

    def _get_option(self, level, name, default=0):
        return self._raw._get_option(level, name, default)

    def addHandshakeCompletedListener(self, listener):
        if listener is None:
            raise _exc('java.lang.IllegalArgumentException', 'Provided listener is null')
        self._listeners.append(listener)

    def removeHandshakeCompletedListener(self, listener):
        if listener is None:
            raise _exc('java.lang.IllegalArgumentException', 'Provided listener is null')
        if listener not in self._listeners:
            raise _exc('java.lang.IllegalArgumentException', 'Provided listener is not registered')
        self._listeners.remove(listener)

    def getSession(self):
        if self._state != _READY:
            try:
                self.startHandshake()
            except java_io.IOException:
                return NullSession()
        return self._session if self._session is not None else NullSession()

    def getHandshakeSession(self):
        return self._handshake_session

    def startHandshake(self):
        with self._handshake_lock:
            if self._state == _READY:
                return
            if self._state == _CLOSED:
                raise SocketException('Socket is closed')
            if not self._raw.isConnected():
                raise SocketException('Socket is not connected')
            self._state = _HANDSHAKING
            try:
                self._handshake()
            except BaseException:
                self._state = _NEW
                self._abort()
                raise
            self._state = _READY
        for listener in list(self._listeners):
            listener.handshakeCompleted(HandshakeCompletedEvent(self, self._session))

    def _handshake(self):
        parameters = self._parameters
        configuration = native_context(self._spi, parameters, self)
        server = not parameters.client
        channel = Channel(configuration, server, parameters.hostname, self._transport())
        contexts = self._spi.server_sessions if server else self._spi.client_sessions
        host = parameters.hostname or self._peer_host
        if host is None:
            address = self._raw.getInetAddress()
            host = None if address is None else address.getHostAddress()
        port = self._peer_port if self._peer_port != -1 else self._raw.getPort()
        if not server:
            cached = contexts.lookup(host, port)
            if cached is not None and cached._native is not None:
                try:
                    channel.object.session = cached._native
                except (ValueError, ssl.SSLError):
                    pass
            elif not parameters.session_creation:
                raise SSLHandshakeException('SSL Session may not be created')
        channel.object.sni_matchers = parameters.matchers
        try:
            channel.handshake()
        except SocketTimeoutException:
            raise SocketTimeoutException('SSL handshake timed out')
        except ssl.SSLError as error:
            raise handshake_failure(error, id(channel.object))
        except (ConnectionResetError, BrokenPipeError) as error:
            raise handshake_failure(error, id(channel.object))
        with channel.object_lock:
            cipher = channel.object.cipher()
            protocol = channel.object.version()
            native_session = channel.object.session
        suite = OPENSSL_TO_JAVA.get(cipher[0], cipher[0]) if cipher else 'SSL_NULL_WITH_NULL_NULL'
        session = ActiveSession(contexts, host, port, protocol, suite, native_session)
        local = self._local_chain(configuration)
        session._local_certificates = local
        self._handshake_alpn = channel.object.selected_alpn_protocol()
        try:
            verify_peer(self, channel.object, parameters, self._spi.trust_manager, session)
        except BaseException:
            channel.shutdown()
            raise
        finally:
            self._handshake_session = None
            self._handshake_alpn = None
        requested = getattr(channel.object, 'requested_server_name', None)
        if server and requested:
            session._requested = [javax_net_ssl.SNIHostName(requested)]
        session._application_protocol = channel.object.selected_alpn_protocol()
        self._channel = channel
        self._session = session
        contexts.remember(session)

    def _local_chain(self, configuration):
        manager = self._spi.key_manager
        if manager is None:
            return None
        if self._parameters.client:
            alias = manager.chooseClientAlias(string_array(('RSA', 'EC')), None, self)
        else:
            alias = manager.chooseServerAlias('RSA', None, self) or manager.chooseServerAlias('EC', None, self)
        if alias is None:
            return None
        chain = manager.getCertificateChain(alias)
        return None if chain is None else list(chain)

    def _ensure_ready(self):
        if self._state == _CLOSED:
            raise SocketException('Socket is closed')
        if self._state != _READY:
            self.startHandshake()

    def _read_data(self, size):
        self._ensure_ready()
        try:
            return self._channel.read(min(size, APPLICATION_BUFFER_SIZE))
        except ssl.SSLError as error:
            if self._state == _CLOSED:
                raise SocketException('Socket closed')
            raise SSLException('Read error: ssl=0x%x: %s' % (id(self._channel.object), _ssl_reason(error)))

    def _write_data(self, data):
        self._ensure_ready()
        try:
            self._channel.write(data)
        except ssl.SSLError as error:
            if self._state == _CLOSED:
                raise SocketException('Socket closed')
            raise SSLException('Write error: ssl=0x%x: %s' % (id(self._channel.object), _ssl_reason(error)))

    def _available(self):
        if self._state != _READY:
            return 0
        return self._channel.pending()

    def getInputStream(self):
        if self._state == _CLOSED:
            raise SocketException('Socket is closed')
        if not self._raw.isConnected():
            raise SocketException('Socket is not connected')
        if self._input is None:
            self._input = _SSLInputStream(self)
        return self._input

    def getOutputStream(self):
        if self._state == _CLOSED:
            raise SocketException('Socket is closed')
        if not self._raw.isConnected():
            raise SocketException('Socket is not connected')
        if self._output is None:
            self._output = _SSLOutputStream(self)
        return self._output

    def _abort(self):
        if not self._wrapped or self._auto_close:
            try:
                self._raw.close()
            except java_io.IOException:
                pass

    def close(self):
        with self._handshake_lock:
            if self._state == _CLOSED:
                return
            ready = self._state == _READY
            self._state = _CLOSED
        if ready and self._channel is not None:
            try:
                self._channel.shutdown()
            except (java_io.IOException, OSError):
                pass
        if not self._wrapped or self._auto_close:
            self._raw.close()

    def toString(self):
        return 'SSL socket over ' + self._raw.toString()


@java_class('com.android.org.conscrypt.Java8FileDescriptorSocket')
class Java8FileDescriptorSocket(OpenSSLSocketImpl):
    pass


@java_class('com.android.org.conscrypt.Java8EngineSocket')
class Java8EngineSocket(OpenSSLSocketImpl):
    pass


def wrap_socket(spi, raw, host, port, auto_close, parameters=None, wrapped=True):
    native = isinstance(raw, java_net.Socket) and type(raw).getInputStream is java_net.Socket.getInputStream
    kind = Java8FileDescriptorSocket if native else Java8EngineSocket
    return kind(spi, raw, host, port, auto_close, parameters, wrapped)


@java_class('com.android.org.conscrypt.OpenSSLSocketFactoryImpl')
class OpenSSLSocketFactoryImpl(SSLSocketFactory):
    def __init__(self, spi):
        self._spi = spi
        self._use_engine = False

    def getDefaultCipherSuites(self):
        return string_array(list(TLS13_CIPHER_SUITES) + list(DEFAULT_CIPHER_SUITES) + [SCSV_RENEGOTIATION])

    def getSupportedCipherSuites(self):
        return string_array(SUPPORTED_CIPHER_SUITES)

    def setUseEngineSocket(self, value):
        self._use_engine = bool(value)

    def createSocket(self, *arguments):
        if not arguments:
            return Java8FileDescriptorSocket(self._spi, java_net.Socket(), wrapped=False)
        if isinstance(arguments[0], java_net.Socket):
            if len(arguments) == 3:
                raise _exc('java.lang.UnsupportedOperationException')
            raw, host, port, auto_close = arguments
            if not raw.isConnected():
                raise SocketException('Socket is not connected.')
            return wrap_socket(self._spi, raw, host, int(port), bool(auto_close))
        host = arguments[0]
        port = int(arguments[1])
        raw = java_net.Socket(*arguments)
        name = host if isinstance(host, str) else host.getHostName() if host._host is not None else None
        return Java8FileDescriptorSocket(self._spi, raw, name, port, True, wrapped=False)


@java_class('com.android.org.conscrypt.OpenSSLServerSocketImpl')
class OpenSSLServerSocketImpl(SSLServerSocket):
    def __init__(self, spi, *arguments):
        self._spi = spi
        self._parameters = Parameters(spi, client=False)
        java_net.ServerSocket.__init__(self, *arguments)

    def getSupportedCipherSuites(self):
        return string_array(SUPPORTED_CIPHER_SUITES)

    def getEnabledCipherSuites(self):
        return string_array(self._parameters.cipher_suites)

    def setEnabledCipherSuites(self, suites):
        self._parameters.cipher_suites = check_cipher_suites(suites)

    def getSupportedProtocols(self):
        return string_array(SUPPORTED_PROTOCOLS)

    def getEnabledProtocols(self):
        return string_array(self._parameters.protocols)

    def setEnabledProtocols(self, protocols):
        self._parameters.protocols = check_protocols(protocols)

    def setNeedClientAuth(self, value):
        self._parameters.need_client_auth = bool(value)
        self._parameters.want_client_auth = False

    def getNeedClientAuth(self):
        return self._parameters.need_client_auth

    def setWantClientAuth(self, value):
        self._parameters.want_client_auth = bool(value)
        self._parameters.need_client_auth = False

    def getWantClientAuth(self):
        return self._parameters.want_client_auth

    def setUseClientMode(self, mode):
        self._parameters.client = bool(mode)

    def getUseClientMode(self):
        return self._parameters.client

    def setEnableSessionCreation(self, value):
        self._parameters.session_creation = bool(value)

    def getEnableSessionCreation(self):
        return self._parameters.session_creation

    def setUseSessionTickets(self, value):
        self._parameters.session_tickets = bool(value)

    def getSSLParameters(self):
        return self._parameters.ssl_parameters()

    def setSSLParameters(self, parameters):
        self._parameters.apply(parameters)

    def accept(self):
        raw = java_net.Socket()
        self.implAccept(raw)
        return Java8FileDescriptorSocket(self._spi, raw, None, -1, True, self._parameters, wrapped=False)


@java_class('com.android.org.conscrypt.OpenSSLServerSocketFactoryImpl')
class OpenSSLServerSocketFactoryImpl(SSLServerSocketFactory):
    def __init__(self, spi):
        self._spi = spi

    def getDefaultCipherSuites(self):
        return string_array(list(TLS13_CIPHER_SUITES) + list(DEFAULT_CIPHER_SUITES) + [SCSV_RENEGOTIATION])

    def getSupportedCipherSuites(self):
        return string_array(SUPPORTED_CIPHER_SUITES)

    def createServerSocket(self, *arguments):
        return OpenSSLServerSocketImpl(self._spi, *arguments)


_Status = SSLEngineResult.Status
_HandshakeStatus = SSLEngineResult.HandshakeStatus


def _records(data):
    records = []
    index = 0
    while index + 5 <= len(data):
        length = (data[index + 3] << 8) | data[index + 4]
        records.append(data[index:index + 5 + length])
        index += 5 + length
    if index < len(data):
        records.append(data[index:])
    return records


@java_class('com.android.org.conscrypt.ConscryptEngine')
class ConscryptEngine(SSLEngine):
    def __init__(self, spi, *arguments):
        SSLEngine.__init__(self, *arguments)
        self._spi = spi
        self._parameters = Parameters(spi)
        if self._peer_host is not None:
            self._parameters.hostname = self._peer_host
        self._channel = None
        self._state = _NEW
        self._pending = b''
        self._session = None
        self._handshake_session = None
        self._outbound_closed = False
        self._inbound_closed = False
        self._finished_reported = False

    def _begin(self):
        if self._channel is not None:
            return
        configuration = native_context(self._spi, self._parameters, self)
        self._configuration = configuration
        incoming = ssl.MemoryBIO()
        outgoing = ssl.MemoryBIO()
        server = not self._parameters.client
        hostname = self._parameters.hostname
        native = configuration.context.wrap_bio(incoming, outgoing, server_side=server, server_hostname=hostname if not server and _valid_sni(hostname) else None)
        self._channel = (native, incoming, outgoing)
        self._state = _HANDSHAKING
        if not server:
            cached = self._spi.client_sessions.lookup(self._peer_host, self._peer_port)
            if cached is not None and cached._native is not None:
                try:
                    native.session = cached._native
                except (ValueError, ssl.SSLError):
                    pass

    def beginHandshake(self):
        if self._outbound_closed or self._inbound_closed:
            raise SSLException('Engine has already been closed')
        self._begin()
        self._step_handshake()

    def _collect(self):
        native, incoming, outgoing = self._channel
        data = outgoing.read()
        if data:
            self._pending += data

    def _step_handshake(self):
        native, incoming, outgoing = self._channel
        try:
            native.do_handshake()
        except ssl.SSLWantReadError:
            self._collect()
            return False
        except ssl.SSLError as error:
            self._collect()
            self._state = _CLOSED
            raise handshake_failure(error, id(native))
        self._collect()
        self._complete()
        return True

    def _complete(self):
        native, incoming, outgoing = self._channel
        cipher = native.cipher()
        suite = OPENSSL_TO_JAVA.get(cipher[0], cipher[0]) if cipher else 'SSL_NULL_WITH_NULL_NULL'
        contexts = self._spi.client_sessions if self._parameters.client else self._spi.server_sessions
        session = ActiveSession(contexts, self._peer_host, self._peer_port, native.version(), suite, native.session)
        try:
            verify_peer(self, native, self._parameters, self._spi.trust_manager, session)
        finally:
            self._handshake_session = None
        self._session = session
        contexts.remember(session)
        self._state = _READY

    def getHandshakeSession(self):
        return self._handshake_session

    def getSession(self):
        return self._session if self._session is not None else NullSession()

    def _handshake_status(self):
        if self._state == _HANDSHAKING:
            return _HandshakeStatus.NEED_WRAP if self._pending else _HandshakeStatus.NEED_UNWRAP
        if self._pending:
            return _HandshakeStatus.NEED_WRAP
        return _HandshakeStatus.NOT_HANDSHAKING

    def getHandshakeStatus(self):
        return self._handshake_status()

    def getDelegatedTask(self):
        return None

    def _drain_to(self, destination):
        produced = 0
        records = _records(self._pending)
        consumed = 0
        for record in records:
            if destination.remaining() < len(record):
                break
            java_nio.put_bytes(destination, record)
            produced += len(record)
            consumed += len(record)
        self._pending = self._pending[consumed:]
        return produced

    def _result(self, status, consumed, produced, handshake=None):
        return SSLEngineResult(status, handshake or self._handshake_status(), consumed, produced)

    def wrap(self, sources, *rest):
        if len(rest) == 1:
            return SSLEngine.wrap(self, sources, *rest)
        offset, length, destination = int(rest[0]), int(rest[1]), rest[2]
        if destination is None:
            raise _exc('java.lang.IllegalArgumentException', 'dst == null')
        if destination.isReadOnly():
            raise _exc('java.nio.ReadOnlyBufferException')
        sources = list(sources)[offset:offset + length]
        if self._pending:
            if destination.remaining() < len(_records(self._pending)[0]):
                return self._result(_Status.BUFFER_OVERFLOW, 0, 0)
            produced = self._drain_to(destination)
            finished = None
            if self._state == _READY and not self._finished_reported and not self._pending:
                self._finished_reported = True
                finished = _HandshakeStatus.FINISHED
            return self._result(_Status.CLOSED if self._outbound_closed and not self._pending else _Status.OK, 0, produced, finished)
        if self._outbound_closed:
            return self._result(_Status.CLOSED, 0, 0)
        self._begin()
        if self._state == _HANDSHAKING:
            finished = self._step_handshake()
            if destination.remaining() < (len(_records(self._pending)[0]) if self._pending else 0):
                return self._result(_Status.BUFFER_OVERFLOW, 0, 0)
            produced = self._drain_to(destination)
            if finished and not self._pending:
                self._finished_reported = True
                return self._result(_Status.OK, 0, produced, _HandshakeStatus.FINISHED)
            return self._result(_Status.OK, 0, produced)
        available = sum(source.remaining() for source in sources)
        if available == 0:
            return self._result(_Status.OK, 0, 0)
        chunk = min(available, APPLICATION_BUFFER_SIZE)
        if destination.remaining() < chunk + _RECORD_OVERHEAD:
            return self._result(_Status.BUFFER_OVERFLOW, 0, 0)
        data = bytearray()
        for source in sources:
            if len(data) >= chunk:
                break
            data += java_nio.take_bytes(source, chunk - len(data))
        native = self._channel[0]
        try:
            native.write(bytes(data))
        except ssl.SSLError as error:
            raise SSLException('Write error: ssl=0x%x: %s' % (id(native), _ssl_reason(error)))
        self._collect()
        produced = self._drain_to(destination)
        return self._result(_Status.OK, len(data), produced)

    def unwrap(self, source, *rest):
        if len(rest) == 1:
            return SSLEngine.unwrap(self, source, *rest)
        destinations, offset, length = rest[0], int(rest[1]), int(rest[2])
        destinations = list(destinations)[offset:offset + length]
        if self._inbound_closed:
            return self._result(_Status.CLOSED, 0, 0)
        self._begin()
        remaining = source.remaining()
        if remaining < 5:
            return self._result(_Status.BUFFER_UNDERFLOW, 0, 0)
        header = java_nio.remaining_bytes(source)[:5]
        record_length = 5 + ((header[3] << 8) | header[4])
        if remaining < record_length:
            return self._result(_Status.BUFFER_UNDERFLOW, 0, 0)
        capacity = sum(destination.remaining() for destination in destinations)
        if self._state == _READY and capacity < min(record_length, APPLICATION_BUFFER_SIZE) - _RECORD_OVERHEAD:
            return self._result(_Status.BUFFER_OVERFLOW, 0, 0)
        record = java_nio.take_bytes(source, record_length)
        native, incoming, outgoing = self._channel
        incoming.write(record)
        if self._state == _HANDSHAKING:
            finished = self._step_handshake()
            if finished:
                produced = self._read_plain(destinations)
                if not self._pending:
                    self._finished_reported = True
                    return self._result(_Status.OK, record_length, produced, _HandshakeStatus.FINISHED)
                return self._result(_Status.OK, record_length, produced)
            return self._result(_Status.OK, record_length, 0)
        produced = self._read_plain(destinations)
        if self._inbound_closed:
            return self._result(_Status.CLOSED, record_length, produced)
        return self._result(_Status.OK, record_length, produced)

    def _read_plain(self, destinations):
        native = self._channel[0]
        produced = 0
        for destination in destinations:
            while destination.remaining() > 0:
                try:
                    data = native.read(destination.remaining())
                except ssl.SSLWantReadError:
                    self._collect()
                    return produced
                except ssl.SSLZeroReturnError:
                    self._inbound_closed = True
                    self._collect()
                    return produced
                except ssl.SSLError as error:
                    raise SSLException('Read error: ssl=0x%x: %s' % (id(native), _ssl_reason(error)))
                if not data:
                    return produced
                java_nio.put_bytes(destination, data)
                produced += len(data)
        self._collect()
        return produced

    def closeOutbound(self):
        if self._outbound_closed:
            return
        self._outbound_closed = True
        if self._channel is not None and self._state == _READY:
            native = self._channel[0]
            try:
                native.unwrap()
            except (ssl.SSLWantReadError, ssl.SSLError, ValueError):
                pass
            self._collect()

    def isOutboundDone(self):
        return self._outbound_closed and not self._pending

    def closeInbound(self):
        self._inbound_closed = True

    def isInboundDone(self):
        return self._inbound_closed

    def getSupportedCipherSuites(self):
        return string_array(SUPPORTED_CIPHER_SUITES)

    def getEnabledCipherSuites(self):
        return string_array(self._parameters.cipher_suites)

    def setEnabledCipherSuites(self, suites):
        self._parameters.cipher_suites = check_cipher_suites(suites)

    def getSupportedProtocols(self):
        return string_array(SUPPORTED_PROTOCOLS)

    def getEnabledProtocols(self):
        return string_array(self._parameters.protocols)

    def setEnabledProtocols(self, protocols):
        self._parameters.protocols = check_protocols(protocols)

    def setUseClientMode(self, mode):
        if self._state != _NEW:
            raise _exc('java.lang.IllegalArgumentException', 'Can not change mode after handshake: state == %d' % self._state)
        self._parameters.client = bool(mode)

    def getUseClientMode(self):
        return self._parameters.client

    def setNeedClientAuth(self, value):
        self._parameters.need_client_auth = bool(value)
        self._parameters.want_client_auth = False

    def getNeedClientAuth(self):
        return self._parameters.need_client_auth

    def setWantClientAuth(self, value):
        self._parameters.want_client_auth = bool(value)
        self._parameters.need_client_auth = False

    def getWantClientAuth(self):
        return self._parameters.want_client_auth

    def setEnableSessionCreation(self, value):
        self._parameters.session_creation = bool(value)

    def getEnableSessionCreation(self):
        return self._parameters.session_creation

    def getSSLParameters(self):
        return self._parameters.ssl_parameters()

    def setSSLParameters(self, parameters):
        self._parameters.apply(parameters)

    def getApplicationProtocol(self):
        if self._state != _READY or self._channel is None:
            return None
        return self._channel[0].selected_alpn_protocol() or ''

    def getHandshakeApplicationProtocol(self):
        if self._handshake_session is None:
            return None
        return self._channel[0].selected_alpn_protocol() or ''
