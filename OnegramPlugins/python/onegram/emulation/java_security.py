import base64
import hashlib
import hmac
import os
import random
import struct
import threading
import time

from onegram import jcollections, jvm
from onegram.crypto import asn1, ec, pkcs12, rsa, x509
from onegram.emulation import java_io, java_lang, java_nio
from onegram.emulation.java_io import FilterInputStream, FilterOutputStream, Serializable, read_bytes, store_bytes
from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.emulation.java_math import BigInteger
from onegram.emulation.java_util import Date, Random
from onegram.emulation.java_util_collections import Properties
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _require(value, message=None):
    if value is None:
        raise _exc('java.lang.NullPointerException', message)
    return value


def _bytes(value):
    if value is None:
        return None
    if isinstance(value, (bytes, bytearray)):
        return bytes(value)
    return read_bytes(value, 0, len(value))


def _array(data):
    if data is None:
        return None
    return jvm.array_type('byte')([value - 256 if value > 127 else value for value in data])


def _big(value):
    return BigInteger._of(int(value))


def _int(value):
    if isinstance(value, BigInteger):
        return value._value
    return int(value)


def _password(value):
    if value is None:
        return None
    if isinstance(value, str):
        return value
    return ''.join(value)


def _stream_bytes(stream):
    reader = getattr(stream, 'read_python', None)
    if reader is not None:
        return reader()
    output = bytearray()
    buffer = jvm.array_type('byte')(8192)
    while True:
        count = stream.read(buffer, 0, 8192)
        if count < 0:
            return bytes(output)
        output.extend(read_bytes(buffer, 0, count))


def _range_bytes(arguments):
    if len(arguments) == 1:
        source = arguments[0]
        if isinstance(source, java_nio.ByteBuffer):
            return java_nio.take_bytes(source, source.remaining())
        return _bytes(_require(source))
    buffer, offset, length = arguments
    offset = int(offset)
    length = int(length)
    if buffer is None:
        raise _exc('java.lang.IllegalArgumentException', 'No input buffer given')
    if offset < 0 or length < 0 or offset + length > len(buffer):
        raise _exc('java.lang.IllegalArgumentException', 'Bad arguments')
    return read_bytes(buffer, offset, length)


def _security_exception(name, base):
    namespace = {'java_name': name, '__module__': __name__}
    return jvm.register(type(name.rsplit('.', 1)[-1], (base,), namespace), name)


GeneralSecurityException = _security_exception('java.security.GeneralSecurityException', java_lang.Exception)
NoSuchAlgorithmException = _security_exception('java.security.NoSuchAlgorithmException', GeneralSecurityException)
NoSuchProviderException = _security_exception('java.security.NoSuchProviderException', GeneralSecurityException)
KeyException = _security_exception('java.security.KeyException', GeneralSecurityException)
InvalidKeyException = _security_exception('java.security.InvalidKeyException', KeyException)
KeyManagementException = _security_exception('java.security.KeyManagementException', KeyException)
InvalidAlgorithmParameterException = _security_exception('java.security.InvalidAlgorithmParameterException', GeneralSecurityException)
SignatureException = _security_exception('java.security.SignatureException', GeneralSecurityException)
DigestException = _security_exception('java.security.DigestException', GeneralSecurityException)
KeyStoreException = _security_exception('java.security.KeyStoreException', GeneralSecurityException)
UnrecoverableEntryException = _security_exception('java.security.UnrecoverableEntryException', GeneralSecurityException)
UnrecoverableKeyException = _security_exception('java.security.UnrecoverableKeyException', UnrecoverableEntryException)
InvalidParameterException = _security_exception('java.security.InvalidParameterException', java_lang.IllegalArgumentException)
ProviderException = _security_exception('java.security.ProviderException', java_lang.RuntimeException)
InvalidKeySpecException = _security_exception('java.security.spec.InvalidKeySpecException', GeneralSecurityException)
InvalidParameterSpecException = _security_exception('java.security.spec.InvalidParameterSpecException', GeneralSecurityException)
CertificateException = _security_exception('java.security.cert.CertificateException', GeneralSecurityException)
CertificateEncodingException = _security_exception('java.security.cert.CertificateEncodingException', CertificateException)
CertificateParsingException = _security_exception('java.security.cert.CertificateParsingException', CertificateException)
CertificateExpiredException = _security_exception('java.security.cert.CertificateExpiredException', CertificateException)
CertificateNotYetValidException = _security_exception('java.security.cert.CertificateNotYetValidException', CertificateException)
CRLException = _security_exception('java.security.cert.CRLException', GeneralSecurityException)
DestroyFailedException = _security_exception('javax.security.auth.DestroyFailedException', java_lang.Exception)


@java_interface('java.security.cert.CertPathValidatorException$Reason')
class _Reason(Serializable):
    pass


@java_class('java.security.cert.CertPathValidatorException$BasicReason')
class _BasicReason(Enum, _Reason):
    pass


define_enum(_BasicReason, ('UNSPECIFIED', 'EXPIRED', 'NOT_YET_VALID', 'REVOKED', 'UNDETERMINED_REVOCATION_STATUS', 'INVALID_SIGNATURE',
                           'ALGORITHM_CONSTRAINED'))


@java_class('java.security.cert.PKIXReason')
class PKIXReason(Enum, _Reason):
    pass


define_enum(PKIXReason, ('NAME_CHAINING', 'INVALID_KEY_USAGE', 'INVALID_POLICY', 'NO_TRUST_ANCHOR', 'UNRECOGNIZED_CRIT_EXT', 'NOT_CA_CERT',
                         'PATH_TOO_LONG', 'INVALID_NAME'))


@java_class('java.security.cert.CertPathValidatorException')
class CertPathValidatorException(GeneralSecurityException):
    java_name = 'java.security.cert.CertPathValidatorException'
    Reason = _Reason
    BasicReason = _BasicReason

    def __init__(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], BaseException):
            arguments = (arguments[0].toString(), arguments[0])
        message = arguments[0] if arguments else None
        cause = arguments[1] if len(arguments) > 1 else None
        path = arguments[2] if len(arguments) > 2 else None
        index = int(arguments[3]) if len(arguments) > 3 else -1
        reason = arguments[4] if len(arguments) > 4 else _BasicReason.UNSPECIFIED
        GeneralSecurityException.__init__(self, message, cause)
        if path is None and index != -1:
            raise _exc('java.lang.IllegalArgumentException')
        if index < -1 or (path is not None and index >= path.getCertificates().size()):
            raise _exc('java.lang.IndexOutOfBoundsException')
        if reason is None:
            raise _exc('java.lang.NullPointerException', "reason can't be null")
        self._path = path
        self._index = index
        self._reason = reason

    def getCertPath(self):
        return self._path

    def getIndex(self):
        return self._index

    def getReason(self):
        return self._reason


@java_class('java.security.Provider')
class Provider(Properties):
    def __init__(self, name, version, info):
        Properties.__init__(self)
        self._name = str(name)
        self._version = float(version)
        self._info = str(info)

    def getName(self):
        return self._name

    def getVersion(self):
        return self._version

    def getVersionStr(self):
        return repr(self._version)

    def getInfo(self):
        return self._info

    def getService(self, kind, algorithm):
        entry = _SERVICES.get((str(kind), str(algorithm).upper()))
        if entry is None or self._name not in entry[2]:
            return None
        return _ServiceDescriptor(self, str(kind), entry[0])

    def getServices(self):
        result = jcollections.LinkedHashSet()
        for (kind, _alias), (canonical, _factory, providers) in _SERVICES.items():
            if self._name in providers:
                result.add(_ServiceDescriptor(self, kind, canonical))
        return jcollections.UnmodifiableSet(result)

    def toString(self):
        return self._name + ' version ' + self.getVersionStr()


@java_class('java.security.Provider$Service')
class _ServiceDescriptor(JavaObject):
    def __init__(self, provider, kind, algorithm):
        self._provider = provider
        self._kind = kind
        self._algorithm = algorithm

    def getProvider(self):
        return self._provider

    def getType(self):
        return self._kind

    def getAlgorithm(self):
        return self._algorithm

    def getClassName(self):
        entry = _SERVICES.get((self._kind, self._algorithm.upper()))
        java = getattr(entry[1], '__javaclass__', None) if entry is not None else None
        return java.getName() if java is not None else None

    def equals(self, other):
        return isinstance(other, _ServiceDescriptor) and (other._provider, other._kind, other._algorithm) == (self._provider, self._kind, self._algorithm)

    def hashCode(self):
        return jcollections._string_hash(self._kind + '.' + self._algorithm)

    def toString(self):
        return '%s: %s.%s -> %s' % (self._provider.getName(), self._kind, self._algorithm, self.getClassName())


Provider.Service = _ServiceDescriptor

_OPENSSL = Provider('AndroidOpenSSL', 1.0, "Android's OpenSSL-backed security provider")
_BOUNCY = Provider('BC', 1.68, 'BouncyCastle Security Provider v1.68')
_KEYSTORE_PROVIDER = Provider('AndroidKeyStore', 1.0, 'Android KeyStore security provider')
_CA_PROVIDER = Provider('HarmonyJSSE', 1.0, 'Harmony JSSE Provider')
_NETWORK_POLICY = Provider('AndroidNSSP', 1.0, 'Android Network Security Policy Provider')
_CERT_PATH = Provider('CertPathProvider', 1.0, 'Provider of CertPathBuilder and CertPathVerifier')
_providers_lock = threading.RLock()
_PROVIDERS = [_NETWORK_POLICY, _OPENSSL, _CERT_PATH, _BOUNCY, _CA_PROVIDER, _KEYSTORE_PROVIDER]
_SERVICES = {}
_SECURITY_PROPERTIES = {'keystore.type': 'BKS', 'securerandom.strongAlgorithms': 'SHA1PRNG:AndroidOpenSSL'}


def register_service(kind, canonical, aliases, factory, providers=('AndroidOpenSSL', 'BC')):
    for name in (canonical,) + tuple(aliases):
        _SERVICES[(kind, name.upper())] = (canonical, factory, providers)


def _provider_named(name):
    with _providers_lock:
        for provider in _PROVIDERS:
            if provider.getName() == name:
                return provider
    return None


def lookup_service(kind, algorithm, provider=None, label=None):
    _require(algorithm, 'null algorithm name')
    algorithm = str(algorithm)
    entry = _SERVICES.get((kind, algorithm.upper()))
    label = label or kind
    if provider is not None and not isinstance(provider, Provider):
        name = str(provider)
        if not name:
            raise _exc('java.lang.IllegalArgumentException', 'missing provider')
        provider = _provider_named(name)
        if provider is None:
            raise NoSuchProviderException('no such provider: ' + name)
    if entry is None:
        if provider is not None:
            raise NoSuchAlgorithmException('no such algorithm: %s for provider %s' % (algorithm, provider.getName()))
        raise NoSuchAlgorithmException('%s %s not available' % (algorithm, label))
    canonical, factory, providers = entry
    if provider is None:
        with _providers_lock:
            for candidate in _PROVIDERS:
                if candidate.getName() in providers:
                    provider = candidate
                    break
        if provider is None:
            raise NoSuchAlgorithmException('%s %s not available' % (algorithm, label))
    elif provider.getName() not in providers:
        raise NoSuchAlgorithmException('no such algorithm: %s for provider %s' % (algorithm, provider.getName()))
    return canonical, factory, provider


@java_class('java.security.Security')
class Security(JavaObject):
    @staticmethod
    def getProviders(*arguments):
        with _providers_lock:
            providers = list(_PROVIDERS)
        if arguments:
            selector = arguments[0]
            if isinstance(selector, str):
                kind, _, algorithm = selector.partition('.')
                providers = [provider for provider in providers if provider.getService(kind, algorithm.split(' ')[0]) is not None]
            if not providers:
                return None
        return jvm.array_type(Provider)(providers)

    @staticmethod
    def getProvider(name):
        return _provider_named(str(_require(name)))

    @staticmethod
    def addProvider(provider):
        return Security.insertProviderAt(provider, 0)

    @staticmethod
    def insertProviderAt(provider, position):
        _require(provider)
        with _providers_lock:
            for index, existing in enumerate(_PROVIDERS):
                if existing.getName() == provider.getName():
                    return -1
            position = int(position)
            if position < 1 or position > len(_PROVIDERS):
                position = len(_PROVIDERS) + 1
            _PROVIDERS.insert(position - 1, provider)
            return position

    @staticmethod
    def removeProvider(name):
        with _providers_lock:
            for index, existing in enumerate(_PROVIDERS):
                if existing.getName() == name:
                    del _PROVIDERS[index]
                    return

    @staticmethod
    def getProperty(key):
        return _SECURITY_PROPERTIES.get(str(_require(key)))

    @staticmethod
    def setProperty(key, value):
        _SECURITY_PROPERTIES[str(_require(key))] = str(_require(value))

    @staticmethod
    def getAlgorithms(service):
        result = jcollections.TreeSet()
        if service is None:
            return jcollections.UnmodifiableSet(result)
        for (kind, _alias), (canonical, _factory, _providers) in _SERVICES.items():
            if kind.upper() == str(service).upper():
                result.add(canonical.upper())
        return jcollections.UnmodifiableSet(result)


@java_interface('java.security.Principal')
class Principal(JavaObject):
    def getName(self):
        raise _exc('java.lang.AbstractMethodError', 'java.security.Principal.getName')

    def implies(self, subject):
        if subject is None:
            return False
        return any(jcollections.jequals(self, principal) for principal in jcollections._source_items(subject.getPrincipals()))


@java_interface('java.security.Key')
class Key(Serializable):
    def getAlgorithm(self):
        raise _exc('java.lang.AbstractMethodError', 'java.security.Key.getAlgorithm')

    def getFormat(self):
        raise _exc('java.lang.AbstractMethodError', 'java.security.Key.getFormat')

    def getEncoded(self):
        raise _exc('java.lang.AbstractMethodError', 'java.security.Key.getEncoded')


@java_interface('java.security.PublicKey')
class PublicKey(Key):
    pass


@java_interface('java.security.PrivateKey')
class PrivateKey(Key):
    def destroy(self):
        raise DestroyFailedException()

    def isDestroyed(self):
        return False


@java_interface('java.security.interfaces.RSAKey')
class RSAKey(JavaObject):
    pass


@java_interface('java.security.interfaces.RSAPublicKey')
class RSAPublicKey(PublicKey, RSAKey):
    pass


@java_interface('java.security.interfaces.RSAPrivateKey')
class RSAPrivateKey(PrivateKey, RSAKey):
    pass


@java_interface('java.security.interfaces.RSAPrivateCrtKey')
class RSAPrivateCrtKey(RSAPrivateKey):
    pass


@java_interface('java.security.interfaces.ECKey')
class ECKey(JavaObject):
    pass


@java_interface('java.security.interfaces.ECPublicKey')
class ECPublicKey(PublicKey, ECKey):
    pass


@java_interface('java.security.interfaces.ECPrivateKey')
class ECPrivateKey(PrivateKey, ECKey):
    pass


@java_interface('java.security.spec.KeySpec')
class KeySpec(JavaObject):
    pass


@java_interface('java.security.spec.AlgorithmParameterSpec')
class AlgorithmParameterSpec(JavaObject):
    pass


@java_class('java.security.spec.EncodedKeySpec')
class EncodedKeySpec(KeySpec):
    def __init__(self, encoded, algorithm=None):
        self._encoded = _bytes(_require(encoded))
        if algorithm is not None and not str(algorithm):
            raise _exc('java.lang.IllegalArgumentException', 'invalid algorithm name')
        self._algorithm = None if algorithm is None else str(algorithm)

    def getEncoded(self):
        return _array(self._encoded)

    def getAlgorithm(self):
        return self._algorithm


@java_class('java.security.spec.X509EncodedKeySpec')
class X509EncodedKeySpec(EncodedKeySpec):
    def getFormat(self):
        return 'X.509'


@java_class('java.security.spec.PKCS8EncodedKeySpec')
class PKCS8EncodedKeySpec(EncodedKeySpec):
    def getFormat(self):
        return 'PKCS#8'


@java_class('java.security.spec.RSAPublicKeySpec')
class RSAPublicKeySpec(KeySpec):
    def __init__(self, modulus, exponent, *parameters):
        self._modulus = _require(modulus)
        self._exponent = _require(exponent)
        self._parameters = parameters[0] if parameters else None

    def getModulus(self):
        return self._modulus

    def getPublicExponent(self):
        return self._exponent

    def getParams(self):
        return self._parameters


@java_class('java.security.spec.RSAPrivateKeySpec')
class RSAPrivateKeySpec(KeySpec):
    def __init__(self, modulus, exponent, *parameters):
        self._modulus = _require(modulus)
        self._exponent = _require(exponent)
        self._parameters = parameters[0] if parameters else None

    def getModulus(self):
        return self._modulus

    def getPrivateExponent(self):
        return self._exponent

    def getParams(self):
        return self._parameters


@java_class('java.security.spec.RSAPrivateCrtKeySpec')
class RSAPrivateCrtKeySpec(RSAPrivateKeySpec):
    def __init__(self, modulus, public, private, p, q, dp, dq, coefficient, *parameters):
        RSAPrivateKeySpec.__init__(self, modulus, private, *parameters)
        self._public = _require(public)
        self._p = _require(p)
        self._q = _require(q)
        self._dp = _require(dp)
        self._dq = _require(dq)
        self._coefficient = _require(coefficient)

    def getPublicExponent(self):
        return self._public

    def getPrimeP(self):
        return self._p

    def getPrimeQ(self):
        return self._q

    def getPrimeExponentP(self):
        return self._dp

    def getPrimeExponentQ(self):
        return self._dq

    def getCrtCoefficient(self):
        return self._coefficient


@java_class('java.security.spec.RSAKeyGenParameterSpec')
class RSAKeyGenParameterSpec(AlgorithmParameterSpec):
    F0 = None
    F4 = None

    def __init__(self, size, exponent, *parameters):
        self._size = int(size)
        self._exponent = _require(exponent)
        self._parameters = parameters[0] if parameters else None

    def getKeysize(self):
        return self._size

    def getPublicExponent(self):
        return self._exponent

    def getKeyParams(self):
        return self._parameters


RSAKeyGenParameterSpec.F0 = BigInteger._of(3)
RSAKeyGenParameterSpec.F4 = BigInteger._of(65537)


@java_interface('java.security.spec.ECField')
class ECField(JavaObject):
    pass


@java_class('java.security.spec.ECFieldFp')
class ECFieldFp(ECField):
    def __init__(self, prime):
        if _int(_require(prime)) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'p is not positive')
        self._prime = prime

    def getP(self):
        return self._prime

    def getFieldSize(self):
        return _int(self._prime).bit_length()

    def equals(self, other):
        return isinstance(other, ECFieldFp) and _int(other._prime) == _int(self._prime)

    def hashCode(self):
        return self._prime.hashCode()


@java_class('java.security.spec.EllipticCurve')
class EllipticCurve(JavaObject):
    def __init__(self, field, a, b, seed=None):
        self._field = _require(field)
        self._a = _require(a)
        self._b = _require(b)
        self._seed = None if seed is None else _bytes(seed)

    def getField(self):
        return self._field

    def getA(self):
        return self._a

    def getB(self):
        return self._b

    def getSeed(self):
        return _array(self._seed)

    def equals(self, other):
        return isinstance(other, EllipticCurve) and other._field.equals(self._field) and _int(other._a) == _int(self._a) and _int(other._b) == _int(self._b)

    def hashCode(self):
        return jcollections._int32(self._field.hashCode() << 6) + jcollections._int32(self._a.hashCode() << 4) + jcollections._int32(self._b.hashCode() << 2)


@java_class('java.security.spec.ECPoint')
class ECPoint(JavaObject):
    def __init__(self, x, y):
        self._x = _require(x)
        self._y = _require(y)

    def getAffineX(self):
        return self._x

    def getAffineY(self):
        return self._y

    def equals(self, other):
        if self is other:
            return True
        if self is ECPoint.POINT_INFINITY or other is ECPoint.POINT_INFINITY:
            return False
        return isinstance(other, ECPoint) and _int(other._x) == _int(self._x) and _int(other._y) == _int(self._y)

    def hashCode(self):
        if self is ECPoint.POINT_INFINITY:
            return 0
        return jcollections._int32((self._x.hashCode() << 5) + self._y.hashCode())


ECPoint.POINT_INFINITY = ECPoint.__new__(ECPoint)
ECPoint.POINT_INFINITY._x = None
ECPoint.POINT_INFINITY._y = None


@java_class('java.security.spec.ECParameterSpec')
class ECParameterSpec(AlgorithmParameterSpec):
    def __init__(self, curve, generator, order, cofactor):
        self._curve = _require(curve)
        self._generator = _require(generator)
        if _int(_require(order)) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'n is not positive')
        if int(cofactor) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'h is not positive')
        self._order = order
        self._cofactor = int(cofactor)
        self._native = None

    def getCurve(self):
        return self._curve

    def getGenerator(self):
        return self._generator

    def getOrder(self):
        return self._order

    def getCofactor(self):
        return self._cofactor

    def _native_curve(self):
        if self._native is None:
            field = self._curve.getField()
            self._native = ec.curve_by_parameters(_int(field.getP()), _int(self._curve.getA()), _int(self._curve.getB()),
                                                  _int(self._generator.getAffineX()), _int(self._generator.getAffineY()), _int(self._order))
            if self._native is None:
                raise InvalidAlgorithmParameterException('unsupported elliptic curve parameters')
        return self._native

    def toString(self):
        return self._native.name if self._native is not None else 'ECParameterSpec'


def _parameter_spec(curve):
    spec = _CURVE_SPECS.get(curve.name)
    if spec is None:
        spec = ECParameterSpec(EllipticCurve(ECFieldFp(_big(curve.p)), _big(curve.a % curve.p), _big(curve.b)),
                               ECPoint(_big(curve.gx), _big(curve.gy)), _big(curve.n), curve.h)
        spec._native = curve
        _CURVE_SPECS[curve.name] = spec
    return spec


_CURVE_SPECS = {}


@java_class('java.security.spec.ECGenParameterSpec')
class ECGenParameterSpec(AlgorithmParameterSpec):
    def __init__(self, name):
        self._name = str(_require(name, 'stdName is null'))

    def getName(self):
        return self._name


@java_class('java.security.spec.NamedParameterSpec')
class NamedParameterSpec(AlgorithmParameterSpec):
    def __init__(self, name):
        self._name = str(_require(name))

    def getName(self):
        return self._name


@java_class('java.security.spec.ECPublicKeySpec')
class ECPublicKeySpec(KeySpec):
    def __init__(self, point, parameters):
        if point is ECPoint.POINT_INFINITY:
            raise _exc('java.lang.IllegalArgumentException', 'w is ECPoint.POINT_INFINITY')
        self._point = _require(point)
        self._parameters = _require(parameters)

    def getW(self):
        return self._point

    def getParams(self):
        return self._parameters


@java_class('java.security.spec.ECPrivateKeySpec')
class ECPrivateKeySpec(KeySpec):
    def __init__(self, value, parameters):
        self._value = _require(value)
        self._parameters = _require(parameters)

    def getS(self):
        return self._value

    def getParams(self):
        return self._parameters


@java_class('java.security.spec.MGF1ParameterSpec')
class MGF1ParameterSpec(AlgorithmParameterSpec):
    def __init__(self, digest):
        self._digest = str(_require(digest))

    def getDigestAlgorithm(self):
        return self._digest

    def toString(self):
        return 'MGF1ParameterSpec[hashAlgorithm=' + self._digest + ']'


for _constant, _name in (('SHA1', 'SHA-1'), ('SHA224', 'SHA-224'), ('SHA256', 'SHA-256'), ('SHA384', 'SHA-384'), ('SHA512', 'SHA-512'),
                         ('SHA512_224', 'SHA-512/224'), ('SHA512_256', 'SHA-512/256'), ('SHA3_224', 'SHA3-224'), ('SHA3_256', 'SHA3-256'),
                         ('SHA3_384', 'SHA3-384'), ('SHA3_512', 'SHA3-512')):
    setattr(MGF1ParameterSpec, _constant, MGF1ParameterSpec(_name))


@java_class('java.security.spec.PSSParameterSpec')
class PSSParameterSpec(AlgorithmParameterSpec):
    TRAILER_FIELD_BC = 1

    def __init__(self, *arguments):
        if len(arguments) == 1:
            digest, mgf, mgf_parameters, salt, trailer = 'SHA-1', 'MGF1', MGF1ParameterSpec.SHA1, int(arguments[0]), 1
        else:
            digest, mgf, mgf_parameters, salt, trailer = arguments
        if int(salt) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'negative saltLen value: %d' % int(salt))
        if int(trailer) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'negative trailerField: %d' % int(trailer))
        self._digest = str(_require(digest, 'digest algorithm is null'))
        self._mgf = str(_require(mgf, 'mask generation function algorithm is null'))
        self._mgf_parameters = mgf_parameters
        self._salt = int(salt)
        self._trailer = int(trailer)

    def getDigestAlgorithm(self):
        return self._digest

    def getMGFAlgorithm(self):
        return self._mgf

    def getMGFParameters(self):
        return self._mgf_parameters

    def getSaltLength(self):
        return self._salt

    def getTrailerField(self):
        return self._trailer

    def toString(self):
        return 'MD: %s\nMGF: %s\nSaltLength: %d\nTrailerField: %d\n' % (self._digest, self._mgf_parameters, self._salt, self._trailer)


PSSParameterSpec.DEFAULT = PSSParameterSpec(20)
_HASH_NAMES = {
    'MD5': 'md5', 'SHA-1': 'sha1', 'SHA-224': 'sha224', 'SHA-256': 'sha256', 'SHA-384': 'sha384', 'SHA-512': 'sha512',
    'SHA-512/224': 'sha512_224', 'SHA-512/256': 'sha512_256', 'SHA3-224': 'sha3_224', 'SHA3-256': 'sha3_256',
    'SHA3-384': 'sha3_384', 'SHA3-512': 'sha3_512',
}
_HASH_ALIASES = {
    'MD5': ('1.2.840.113549.2.5',),
    'SHA-1': ('SHA', 'SHA1', '1.3.14.3.2.26'),
    'SHA-224': ('SHA224', '2.16.840.1.101.3.4.2.4'),
    'SHA-256': ('SHA256', '2.16.840.1.101.3.4.2.1'),
    'SHA-384': ('SHA384', '2.16.840.1.101.3.4.2.2'),
    'SHA-512': ('SHA512', '2.16.840.1.101.3.4.2.3'),
    'SHA-512/224': ('SHA512/224', '2.16.840.1.101.3.4.2.5'),
    'SHA-512/256': ('SHA512/256', '2.16.840.1.101.3.4.2.6'),
    'SHA3-224': ('2.16.840.1.101.3.4.2.7',),
    'SHA3-256': ('2.16.840.1.101.3.4.2.8',),
    'SHA3-384': ('2.16.840.1.101.3.4.2.9',),
    'SHA3-512': ('2.16.840.1.101.3.4.2.10',),
}


def hash_name(algorithm):
    text = str(algorithm).upper()
    for canonical, aliases in _HASH_ALIASES.items():
        if text == canonical or text in aliases:
            return _HASH_NAMES[canonical]
    return None


def canonical_hash(algorithm):
    text = str(algorithm).upper()
    for canonical, aliases in _HASH_ALIASES.items():
        if text == canonical or text in aliases:
            return canonical
    return None


class _Spi(JavaObject):
    pass


@java_class('java.security.MessageDigestSpi')
class MessageDigestSpi(_Spi):
    pass


@java_class('java.security.MessageDigest')
class MessageDigest(MessageDigestSpi):
    def __init__(self, algorithm):
        self._algorithm = str(algorithm)
        self._provider = None
        python = hash_name(self._algorithm)
        self._state = hashlib.new(python) if python is not None else None
        self._python = python

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, factory, owner = lookup_service('MessageDigest', algorithm, provider[0] if provider else None)
        digest = MessageDigest(canonical)
        digest._algorithm = str(algorithm)
        digest._provider = owner
        return digest

    def getAlgorithm(self):
        return self._algorithm

    def getProvider(self):
        return self._provider

    def getDigestLength(self):
        return self._state.digest_size

    def _check(self):
        if self._state is None:
            raise _exc('java.lang.UnsupportedOperationException', self._algorithm)

    def update(self, *arguments):
        self._check()
        if len(arguments) == 1 and isinstance(arguments[0], int) and not isinstance(arguments[0], bool):
            self._state.update(bytes((arguments[0] & 0xff,)))
            return
        self._state.update(_range_bytes(arguments))

    def digest(self, *arguments):
        self._check()
        if len(arguments) == 3:
            buffer, offset, length = arguments[0], int(arguments[1]), int(arguments[2])
            if buffer is None:
                raise _exc('java.lang.IllegalArgumentException', 'No output buffer given')
            if offset < 0 or length < 0 or offset + length > len(buffer):
                raise _exc('java.lang.IllegalArgumentException', 'Output buffer too small for specified offset and length')
            size = self._state.digest_size
            if length < size:
                raise DigestException('partial digests not returned')
            store_bytes(buffer, offset, self._state.digest())
            self.reset()
            return size
        if arguments:
            self.update(arguments[0])
        result = self._state.digest()
        self.reset()
        return _array(result)

    def reset(self):
        self._check()
        self._state = hashlib.new(self._python)

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        if self._state is not None:
            copy._state = self._state.copy()
        return copy

    @staticmethod
    def isEqual(left, right):
        if left is right:
            return True
        if left is None or right is None:
            return False
        return hmac.compare_digest(_bytes(left), _bytes(right))

    def toString(self):
        return '%s Message Digest from %s, <initialized>\n' % (self._algorithm, self._provider.getName() if self._provider else 'unknown')


for _canonical, _aliases in _HASH_ALIASES.items():
    register_service('MessageDigest', _canonical, _aliases, MessageDigest)


@java_class('java.security.DigestInputStream')
class DigestInputStream(FilterInputStream):
    def __init__(self, stream, digest):
        FilterInputStream.__init__(self, stream)
        self.digest = digest
        self._on = True

    def read(self, *arguments):
        if not arguments:
            value = self._source().read()
            if self._on and value != -1:
                self.digest.update(value)
            return value
        buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else arguments
        count = self._source().read(buffer, offset, length)
        if self._on and count > 0:
            self.digest.update(buffer, offset, count)
        return count

    def on(self, enabled):
        self._on = bool(enabled)

    def getMessageDigest(self):
        return self.digest

    def setMessageDigest(self, digest):
        self.digest = digest

    def toString(self):
        return '[Digest Input Stream] ' + self.digest.toString()


@java_class('java.security.DigestOutputStream')
class DigestOutputStream(FilterOutputStream):
    def __init__(self, stream, digest):
        FilterOutputStream.__init__(self, stream)
        self.digest = digest
        self._on = True

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            if self._on:
                self.digest.update(arguments[0])
            self.out.write(arguments[0])
            return
        buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else arguments
        if self._on:
            self.digest.update(buffer, offset, length)
        self.out.write(buffer, offset, length)

    def on(self, enabled):
        self._on = bool(enabled)

    def getMessageDigest(self):
        return self.digest

    def setMessageDigest(self, digest):
        self.digest = digest


@java_class('java.security.SecureRandom')
class SecureRandom(Random):
    def __init__(self, *arguments):
        self._algorithm = 'SHA1PRNG'
        self._provider = _OPENSSL
        Random.__init__(self, 0)
        if arguments and arguments[0] is not None and not isinstance(arguments[0], int):
            self.setSeed(arguments[0])

    @staticmethod
    def getInstance(algorithm, *arguments):
        provider = arguments[-1] if arguments and isinstance(arguments[-1], (str, Provider)) else None
        canonical, factory, owner = lookup_service('SecureRandom', algorithm, provider)
        generator = SecureRandom()
        generator._algorithm = canonical
        generator._provider = owner
        return generator

    @staticmethod
    def getInstanceStrong():
        return SecureRandom.getInstance('SHA1PRNG')

    def getAlgorithm(self):
        return self._algorithm

    def getProvider(self):
        return self._provider

    def getParameters(self):
        return None

    def setSeed(self, seed):
        if not isinstance(seed, int) and seed is not None:
            _bytes(seed)

    def next(self, bits):
        bits = int(bits)
        count = (bits + 7) // 8
        value = int.from_bytes(os.urandom(count), 'big') if count else 0
        return jcollections._int32(value >> (count * 8 - bits))

    def nextBytes(self, values, *parameters):
        _require(values)
        store_bytes(values, 0, os.urandom(len(values)))

    def generateSeed(self, count):
        count = int(count)
        if count < 0:
            raise _exc('java.lang.IllegalArgumentException', 'numBytes cannot be negative')
        return _array(os.urandom(count))

    @staticmethod
    def getSeed(count):
        return SecureRandom().generateSeed(count)

    def reseed(self, *parameters):
        pass

    def toString(self):
        return 'SecureRandom: ' + self._algorithm


for _name, _aliases in (('SHA1PRNG', ()), ('NativePRNG', ('NativePRNGBlocking', 'NativePRNGNonBlocking')), ('DRBG', ())):
    register_service('SecureRandom', _name, _aliases, SecureRandom)


def _key_equals(left, right):
    return isinstance(right, Key) and left.getAlgorithm() == right.getAlgorithm() and MessageDigest.isEqual(left.getEncoded(), right.getEncoded())


def _key_hash(key):
    encoded = key.getEncoded()
    return jcollections._string_hash(bytes(_bytes(encoded) or b'').hex()) if encoded is not None else jcollections._int32(id(key))


@java_class('com.android.org.conscrypt.OpenSSLRSAPublicKey')
class OpenSSLRSAPublicKey(RSAPublicKey):
    def __init__(self, native):
        self._native = native

    def getAlgorithm(self):
        return 'RSA'

    def getFormat(self):
        return 'X.509'

    def getEncoded(self):
        return _array(self._native.spki())

    def getModulus(self):
        return _big(self._native.n)

    def getPublicExponent(self):
        return _big(self._native.e)

    def getParams(self):
        return None

    def equals(self, other):
        return _key_equals(self, other)

    def hashCode(self):
        return _key_hash(self)

    def toString(self):
        return 'OpenSSLRSAPublicKey{modulus=%x,publicExponent=%x}' % (self._native.n, self._native.e)


@java_class('com.android.org.conscrypt.OpenSSLRSAPrivateKey')
class OpenSSLRSAPrivateKey(RSAPrivateKey):
    def __init__(self, native):
        self._native = native

    def getAlgorithm(self):
        return 'RSA'

    def getFormat(self):
        return 'PKCS#8'

    def getEncoded(self):
        return _array(self._native.pkcs8())

    def getModulus(self):
        return _big(self._native.n)

    def getPrivateExponent(self):
        return _big(self._native.d)

    def getParams(self):
        return None

    def equals(self, other):
        return _key_equals(self, other)

    def hashCode(self):
        return _key_hash(self)

    def toString(self):
        return 'OpenSSLRSAPrivateKey{modulus=%x}' % self._native.n


@java_class('com.android.org.conscrypt.OpenSSLRSAPrivateCrtKey')
class OpenSSLRSAPrivateCrtKey(OpenSSLRSAPrivateKey, RSAPrivateCrtKey):
    def getPublicExponent(self):
        return _big(self._native.e)

    def getPrimeP(self):
        return _big(self._native.p)

    def getPrimeQ(self):
        return _big(self._native.q)

    def getPrimeExponentP(self):
        return _big(self._native.dp)

    def getPrimeExponentQ(self):
        return _big(self._native.dq)

    def getCrtCoefficient(self):
        return _big(self._native.coefficient)

    def toString(self):
        return 'OpenSSLRSAPrivateCrtKey{modulus=%x,publicExponent=%x}' % (self._native.n, self._native.e)


def _rsa_private(native):
    return OpenSSLRSAPrivateCrtKey(native) if native.crt else OpenSSLRSAPrivateKey(native)


@java_class('com.android.org.conscrypt.OpenSSLECPublicKey')
class OpenSSLECPublicKey(ECPublicKey):
    def __init__(self, native):
        self._native = native

    def getAlgorithm(self):
        return 'EC'

    def getFormat(self):
        return 'X.509'

    def getEncoded(self):
        return _array(self._native.spki())

    def getW(self):
        return ECPoint(_big(self._native.point[0]), _big(self._native.point[1]))

    def getParams(self):
        return _parameter_spec(self._native.curve)

    def equals(self, other):
        return _key_equals(self, other)

    def hashCode(self):
        return _key_hash(self)

    def toString(self):
        return 'OpenSSLECPublicKey{X=%x,Y=%x}' % self._native.point


@java_class('com.android.org.conscrypt.OpenSSLECPrivateKey')
class OpenSSLECPrivateKey(ECPrivateKey):
    def __init__(self, native):
        self._native = native

    def getAlgorithm(self):
        return 'EC'

    def getFormat(self):
        return 'PKCS#8'

    def getEncoded(self):
        return _array(self._native.pkcs8())

    def getS(self):
        return _big(self._native.d)

    def getParams(self):
        return _parameter_spec(self._native.curve)

    def equals(self, other):
        return _key_equals(self, other)

    def hashCode(self):
        return _key_hash(self)

    def toString(self):
        return 'OpenSSLECPrivateKey{params={%s}}' % self._native.curve.name


def parse_public(data, expected=None):
    try:
        parts = asn1.decode(data).children()
        algorithm = parts[0].children()
        identifier = algorithm[0].oid()
        key_bits, _unused = parts[1].bit_string()
        if identifier in (rsa.RSA_OID, rsa.RSA_PSS_OID):
            if expected not in (None, 'RSA'):
                raise InvalidKeySpecException('Unexpected key type')
            return OpenSSLRSAPublicKey(rsa.parse_public_pkcs1(key_bits))
        if identifier == ec.EC_OID:
            if expected not in (None, 'EC'):
                raise InvalidKeySpecException('Unexpected key type')
            curve = _curve_from_parameters(algorithm[1])
            return OpenSSLECPublicKey(ec.PublicKey(curve, curve.decode_point(key_bits)))
        raise InvalidKeySpecException('Unsupported key algorithm ' + identifier)
    except (asn1.DecodeError, ec.CryptoError, IndexError, ValueError) as error:
        raise InvalidKeySpecException(str(error) or 'invalid key encoding')


def _curve_from_parameters(element):
    if element.tag == asn1.OBJECT_IDENTIFIER:
        curve = ec.curve_by_oid(element.oid())
        if curve is None:
            raise InvalidKeySpecException('unsupported curve ' + element.oid())
        return curve
    if element.tag == asn1.SEQUENCE:
        values = element.children()
        field = values[1].children()
        prime = field[1].integer()
        coefficients = values[2].children()
        a = int.from_bytes(coefficients[0].octets(), 'big')
        b = int.from_bytes(coefficients[1].octets(), 'big')
        order = values[4].integer()
        for curve in ec.CURVES:
            if curve.p == prime and curve.a % prime == a and curve.b == b and curve.n == order:
                return curve
    raise InvalidKeySpecException('unsupported curve parameters')


def parse_private(data, expected=None):
    try:
        parts = asn1.decode(data).children()
        algorithm = parts[1].children()
        identifier = algorithm[0].oid()
        content = parts[2].octets()
        if identifier in (rsa.RSA_OID, rsa.RSA_PSS_OID):
            if expected not in (None, 'RSA'):
                raise InvalidKeySpecException('Unexpected key type')
            return _rsa_private(rsa.parse_private_pkcs1(content))
        if identifier == ec.EC_OID:
            if expected not in (None, 'EC'):
                raise InvalidKeySpecException('Unexpected key type')
            inner = asn1.decode(content).children()
            curve = _curve_from_parameters(algorithm[1]) if len(algorithm) > 1 else None
            point = None
            for element in inner[2:]:
                if element.is_context(0) and curve is None:
                    curve = _curve_from_parameters(element.children()[0])
                elif element.is_context(1):
                    bits, _unused = element.children()[0].bit_string()
                    point = bits
            if curve is None:
                raise InvalidKeySpecException('missing curve parameters')
            native = ec.PrivateKey(curve, int.from_bytes(inner[1].octets(), 'big'))
            if point is not None:
                native._point = curve.decode_point(point)
            return OpenSSLECPrivateKey(native)
        raise InvalidKeySpecException('Unsupported key algorithm ' + identifier)
    except (asn1.DecodeError, ec.CryptoError, rsa.CryptoError, IndexError, ValueError) as error:
        raise InvalidKeySpecException(str(error) or 'invalid key encoding')


def native_key(key, private):
    if key is None:
        raise InvalidKeyException('key == null')
    native = getattr(key, '_native', None)
    if native is not None and isinstance(native, (rsa.PublicKey, rsa.PrivateKey, ec.PublicKey, ec.PrivateKey)):
        return native
    if private:
        if isinstance(key, RSAPrivateCrtKey):
            return rsa.PrivateKey(_int(key.getModulus()), _int(key.getPrivateExponent()), _int(key.getPublicExponent()), _int(key.getPrimeP()),
                                  _int(key.getPrimeQ()), _int(key.getPrimeExponentP()), _int(key.getPrimeExponentQ()), _int(key.getCrtCoefficient()))
        if isinstance(key, RSAPrivateKey):
            return rsa.PrivateKey(_int(key.getModulus()), _int(key.getPrivateExponent()))
        if isinstance(key, ECPrivateKey):
            return ec.PrivateKey(key.getParams()._native_curve(), _int(key.getS()))
        encoded = key.getEncoded()
        if encoded is not None and key.getFormat() == 'PKCS#8':
            return parse_private(_bytes(encoded))._native
    else:
        if isinstance(key, RSAPublicKey):
            return rsa.PublicKey(_int(key.getModulus()), _int(key.getPublicExponent()))
        if isinstance(key, ECPublicKey):
            point = key.getW()
            return ec.PublicKey(key.getParams()._native_curve(), (_int(point.getAffineX()), _int(point.getAffineY())))
        encoded = key.getEncoded()
        if encoded is not None and key.getFormat() == 'X.509':
            return parse_public(_bytes(encoded))._native
    raise InvalidKeyException('Unsupported key: ' + type(key).__name__)


@java_class('java.security.KeyFactory')
class KeyFactory(JavaObject):
    def __init__(self, algorithm, provider):
        self._algorithm = algorithm
        self._provider = provider

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, factory, owner = lookup_service('KeyFactory', algorithm, provider[0] if provider else None)
        result = KeyFactory(canonical, owner)
        result._requested = str(algorithm)
        return result

    def getAlgorithm(self):
        return getattr(self, '_requested', self._algorithm)

    def getProvider(self):
        return self._provider

    def generatePublic(self, spec):
        if spec is None:
            raise InvalidKeySpecException('keySpec == null')
        if isinstance(spec, X509EncodedKeySpec):
            return parse_public(_bytes(spec.getEncoded()), self._algorithm)
        if self._algorithm == 'RSA' and isinstance(spec, RSAPublicKeySpec):
            return OpenSSLRSAPublicKey(rsa.PublicKey(_int(spec.getModulus()), _int(spec.getPublicExponent())))
        if self._algorithm == 'EC' and isinstance(spec, ECPublicKeySpec):
            curve = spec.getParams()._native_curve()
            point = (_int(spec.getW().getAffineX()), _int(spec.getW().getAffineY()))
            if not curve.contains(*point):
                raise InvalidKeySpecException('Point is not on the curve')
            return OpenSSLECPublicKey(ec.PublicKey(curve, point))
        raise InvalidKeySpecException('Must use %s spec; was %s' % ('RSAPublicKeySpec or X509EncodedKeySpec' if self._algorithm == 'RSA' else 'ECPublicKeySpec or X509EncodedKeySpec', type(spec).__javaclass__.getName()))

    def generatePrivate(self, spec):
        if spec is None:
            raise InvalidKeySpecException('keySpec == null')
        if isinstance(spec, PKCS8EncodedKeySpec):
            return parse_private(_bytes(spec.getEncoded()), self._algorithm)
        if self._algorithm == 'RSA' and isinstance(spec, RSAPrivateCrtKeySpec):
            return OpenSSLRSAPrivateCrtKey(rsa.PrivateKey(_int(spec.getModulus()), _int(spec.getPrivateExponent()), _int(spec.getPublicExponent()),
                                                          _int(spec.getPrimeP()), _int(spec.getPrimeQ()), _int(spec.getPrimeExponentP()),
                                                          _int(spec.getPrimeExponentQ()), _int(spec.getCrtCoefficient())))
        if self._algorithm == 'RSA' and isinstance(spec, RSAPrivateKeySpec):
            return OpenSSLRSAPrivateKey(rsa.PrivateKey(_int(spec.getModulus()), _int(spec.getPrivateExponent())))
        if self._algorithm == 'EC' and isinstance(spec, ECPrivateKeySpec):
            return OpenSSLECPrivateKey(ec.PrivateKey(spec.getParams()._native_curve(), _int(spec.getS())))
        raise InvalidKeySpecException('Must use %s spec; was %s' % ('RSAPrivateKeySpec or PKCS8EncodedKeySpec' if self._algorithm == 'RSA' else 'ECPrivateKeySpec or PKCS8EncodedKeySpec', type(spec).__javaclass__.getName()))

    def getKeySpec(self, key, spec_class):
        if key is None:
            raise InvalidKeySpecException('key == null')
        if spec_class is None:
            raise InvalidKeySpecException('keySpec == null')
        target = spec_class._python_class if isinstance(spec_class, jvm.JavaClass) else spec_class
        private = isinstance(key, PrivateKey)
        native = native_key(key, private)
        if issubclass(target, X509EncodedKeySpec):
            if private:
                raise InvalidKeySpecException('Must be public key')
            return X509EncodedKeySpec(_array(native.spki()))
        if issubclass(target, PKCS8EncodedKeySpec):
            if not private:
                raise InvalidKeySpecException('Must be private key')
            return PKCS8EncodedKeySpec(_array(native.pkcs8()))
        if issubclass(target, RSAPublicKeySpec) and isinstance(native, rsa.PublicKey):
            return RSAPublicKeySpec(_big(native.n), _big(native.e))
        if issubclass(target, RSAPrivateCrtKeySpec) and isinstance(native, rsa.PrivateKey) and native.crt:
            return RSAPrivateCrtKeySpec(_big(native.n), _big(native.e), _big(native.d), _big(native.p), _big(native.q), _big(native.dp),
                                        _big(native.dq), _big(native.coefficient))
        if issubclass(target, RSAPrivateKeySpec) and isinstance(native, rsa.PrivateKey):
            return RSAPrivateKeySpec(_big(native.n), _big(native.d))
        if issubclass(target, ECPublicKeySpec) and isinstance(native, ec.PublicKey):
            return ECPublicKeySpec(ECPoint(_big(native.point[0]), _big(native.point[1])), _parameter_spec(native.curve))
        if issubclass(target, ECPrivateKeySpec) and isinstance(native, ec.PrivateKey):
            return ECPrivateKeySpec(_big(native.d), _parameter_spec(native.curve))
        raise InvalidKeySpecException('Unsupported key spec: ' + jcollections.jstr(spec_class))

    def translateKey(self, key):
        if key is None:
            raise InvalidKeyException('key == null')
        if isinstance(key, PrivateKey):
            return _wrap_private(native_key(key, True))
        return _wrap_public(native_key(key, False))


def _wrap_public(native):
    return OpenSSLRSAPublicKey(native) if isinstance(native, rsa.PublicKey) else OpenSSLECPublicKey(native)


def _wrap_private(native):
    return _rsa_private(native) if isinstance(native, rsa.PrivateKey) else OpenSSLECPrivateKey(native)


register_service('KeyFactory', 'RSA', ('1.2.840.113549.1.1.1',), KeyFactory)
register_service('KeyFactory', 'EC', ('1.2.840.10045.2.1', 'ECDSA', 'ECDH'), KeyFactory)


@java_class('java.security.KeyPair')
class KeyPair(Serializable):
    def __init__(self, public, private):
        self._public = public
        self._private = private

    def getPublic(self):
        return self._public

    def getPrivate(self):
        return self._private


@java_class('java.security.KeyPairGeneratorSpi')
class KeyPairGeneratorSpi(_Spi):
    pass


def _python_random(source):
    if source is None or isinstance(source, SecureRandom):
        return random.SystemRandom()
    generator = random.Random()
    seed = jvm.array_type('byte')(16)
    source.nextBytes(seed)
    generator.seed(_bytes(seed))
    return generator


@java_class('java.security.KeyPairGenerator')
class KeyPairGenerator(KeyPairGeneratorSpi):
    def __init__(self, algorithm):
        self._algorithm = str(algorithm)
        self._provider = None
        self._size = 2048 if self._algorithm.upper() == 'RSA' else 256
        self._exponent = 65537
        self._curve = None
        self._random = None
        self._spec = None

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, factory, owner = lookup_service('KeyPairGenerator', algorithm, provider[0] if provider else None)
        if owner is _KEYSTORE_PROVIDER:
            from onegram.emulation import javax_crypto
            return javax_crypto.keystore_pair_generator(canonical, owner)
        generator = KeyPairGenerator(canonical)
        generator._requested = str(algorithm)
        generator._provider = owner
        return generator

    def getAlgorithm(self):
        return getattr(self, '_requested', self._algorithm)

    def getProvider(self):
        return self._provider

    def initialize(self, value, *random_source):
        self._random = random_source[0] if random_source else None
        if isinstance(value, int) and not isinstance(value, bool):
            size = int(value)
            if self._algorithm == 'RSA':
                if size < 512 or size > 16384:
                    raise InvalidParameterException('RSA key size must be between 512 and 16384 bits')
                self._size = size
            else:
                curve = ec.curve_by_size(size)
                if curve is None:
                    raise InvalidParameterException('unknown key size %d' % size)
                self._curve = curve
            return
        if isinstance(value, RSAKeyGenParameterSpec) and self._algorithm == 'RSA':
            self._size = value.getKeysize()
            self._exponent = _int(value.getPublicExponent())
            return
        if self._algorithm == 'EC':
            if isinstance(value, ECGenParameterSpec):
                curve = ec.curve_by_name(value.getName())
                if curve is None:
                    raise InvalidAlgorithmParameterException('unknown curve name: ' + value.getName())
                self._curve = curve
                return
            if isinstance(value, ECParameterSpec):
                self._curve = value._native_curve()
                return
        raise InvalidAlgorithmParameterException('parameter object not a %s' % ('RSAKeyGenParameterSpec' if self._algorithm == 'RSA' else 'ECParameterSpec or ECGenParameterSpec'))

    def generateKeyPair(self):
        generator = _python_random(self._random)
        if self._algorithm == 'RSA':
            native = rsa.generate(self._size, self._exponent, generator.getrandbits)
            return KeyPair(OpenSSLRSAPublicKey(native.public()), OpenSSLRSAPrivateCrtKey(native))
        curve = self._curve or ec.curve_by_name('secp256r1')
        native = ec.generate(curve, generator)
        return KeyPair(OpenSSLECPublicKey(native.public()), OpenSSLECPrivateKey(native))

    genKeyPair = generateKeyPair


register_service('KeyPairGenerator', 'RSA', ('1.2.840.113549.1.1.1',), KeyPairGenerator, ('AndroidOpenSSL', 'BC', 'AndroidKeyStore'))
register_service('KeyPairGenerator', 'EC', ('1.2.840.10045.2.1', 'ECDSA', 'ECDH'), KeyPairGenerator, ('AndroidOpenSSL', 'BC', 'AndroidKeyStore'))


_SIGNATURES = {}


def _signature_algorithm(name, digest, kind, pss=False):
    _SIGNATURES[name.upper()] = (name, digest, kind, pss)


for _digest in ('MD5', 'SHA1', 'SHA224', 'SHA256', 'SHA384', 'SHA512'):
    _signature_algorithm(_digest + 'withRSA', canonical_hash(_digest), 'RSA')
    if _digest != 'MD5':
        _signature_algorithm(_digest + 'withECDSA', canonical_hash(_digest), 'EC')
        _signature_algorithm(_digest + 'withRSA/PSS', canonical_hash(_digest), 'RSA', True)
_signature_algorithm('NONEwithRSA', None, 'RSA')
_signature_algorithm('NONEwithECDSA', None, 'EC')
_signature_algorithm('RSASSA-PSS', None, 'RSA', True)
_SIGNATURE_ALIASES = {'ECDSA': 'SHA1withECDSA', 'SHA1WITHECDSA': 'SHA1withECDSA', '1.2.840.113549.1.1.5': 'SHA1withRSA',
                      '1.2.840.113549.1.1.11': 'SHA256withRSA', '1.2.840.113549.1.1.12': 'SHA384withRSA',
                      '1.2.840.113549.1.1.13': 'SHA512withRSA', '1.2.840.113549.1.1.4': 'MD5withRSA', '1.2.840.113549.1.1.14': 'SHA224withRSA',
                      '1.2.840.10045.4.1': 'SHA1withECDSA', '1.2.840.10045.4.3.2': 'SHA256withECDSA', '1.2.840.10045.4.3.3': 'SHA384withECDSA',
                      '1.2.840.10045.4.3.4': 'SHA512withECDSA', '1.2.840.10045.4.3.1': 'SHA224withECDSA', '1.2.840.113549.1.1.10': 'RSASSA-PSS'}


@java_class('java.security.SignatureSpi')
class SignatureSpi(_Spi):
    pass


@java_class('java.security.Signature')
class Signature(SignatureSpi):
    UNINITIALIZED = 0
    SIGN = 2
    VERIFY = 3

    def __init__(self, algorithm):
        self._algorithm = str(algorithm)
        self._provider = None
        entry = _SIGNATURES.get(self._algorithm.upper())
        if entry is None:
            entry = _SIGNATURES[_SIGNATURE_ALIASES.get(self._algorithm.upper(), 'SHA256withRSA').upper()]
        self._name, self._digest, self._kind, self._pss = entry
        self._pss_parameters = None
        if self._pss and self._digest is not None:
            self._pss_parameters = PSSParameterSpec(self._digest, 'MGF1', MGF1ParameterSpec(self._digest), hashlib.new(_HASH_NAMES[self._digest]).digest_size, 1)
        self.state = Signature.UNINITIALIZED
        self._key = None
        self._buffer = None

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, factory, owner = lookup_service('Signature', algorithm, provider[0] if provider else None)
        signature = Signature(canonical)
        signature._algorithm = str(algorithm)
        signature._provider = owner
        return signature

    def getAlgorithm(self):
        return self._algorithm

    def getProvider(self):
        return self._provider

    def _reset_data(self):
        self._buffer = bytearray() if self._digest is None else hashlib.new(_HASH_NAMES[self._digest])

    def initSign(self, key, *random_source):
        if not isinstance(key, PrivateKey):
            raise InvalidKeyException('Unsupported key type: ' + jcollections.jstr(key))
        keystore = getattr(key, '_keystore_entry', None)
        if keystore is not None:
            from onegram.emulation import javax_crypto
            javax_crypto.check_keystore_usage(keystore, 'sign', None, None, None)
        native = native_key(key, True)
        self._check_key(native)
        self._key = native
        self.state = Signature.SIGN
        self._reset_data()

    def initVerify(self, value):
        if value is not None and hasattr(value, 'getPublicKey') and not isinstance(value, PublicKey):
            certificate = value
            usage = certificate.getKeyUsage() if hasattr(certificate, 'getKeyUsage') else None
            if usage is not None and not usage[0]:
                raise InvalidKeyException('Wrong key usage')
            value = certificate.getPublicKey()
        if not isinstance(value, PublicKey):
            raise InvalidKeyException('Unsupported key type: ' + jcollections.jstr(value))
        native = native_key(value, False)
        self._check_key(native)
        self._key = native
        self.state = Signature.VERIFY
        self._reset_data()

    def _check_key(self, native):
        expected = (rsa.PublicKey, rsa.PrivateKey) if self._kind == 'RSA' else (ec.PublicKey, ec.PrivateKey)
        if not isinstance(native, expected):
            raise InvalidKeyException('Wrong key type for ' + self._name)

    def update(self, *arguments):
        if self.state == Signature.UNINITIALIZED:
            raise SignatureException('object not initialized for signature or verification')
        if len(arguments) == 1 and isinstance(arguments[0], int) and not isinstance(arguments[0], bool):
            data = bytes((arguments[0] & 0xff,))
        else:
            data = _range_bytes(arguments)
        if isinstance(self._buffer, bytearray):
            self._buffer.extend(data)
        else:
            self._buffer.update(data)

    def _message(self):
        message = bytes(self._buffer) if isinstance(self._buffer, bytearray) else self._buffer.digest()
        self._reset_data()
        return message

    def _pss_values(self):
        parameters = self._pss_parameters
        if parameters is None:
            raise SignatureException('Parameters required for RSASSA-PSS signatures')
        return _HASH_NAMES[canonical_hash(parameters.getDigestAlgorithm())], _HASH_NAMES[canonical_hash(parameters.getMGFParameters().getDigestAlgorithm())], parameters.getSaltLength()

    def sign(self, *arguments):
        if self.state != Signature.SIGN:
            raise SignatureException('object not initialized for signing')
        message = self._message()
        try:
            if self._kind == 'RSA':
                if self._pss:
                    digest, mgf, salt = self._pss_values()
                    if self._digest is None:
                        message = hashlib.new(digest, message).digest()
                    signature = rsa.pss_sign(self._key, message, digest, mgf, salt)
                else:
                    signature = rsa.pkcs1_sign(self._key, _HASH_NAMES[self._digest] if self._digest else None, message)
            else:
                r, s = ec.sign(self._key, message)
                signature = ec.encode_signature(r, s)
        except (rsa.CryptoError, ec.CryptoError) as error:
            raise SignatureException(str(error))
        if arguments:
            buffer, offset, length = arguments[0], int(arguments[1]), int(arguments[2])
            if len(signature) > length:
                raise SignatureException('partial signatures not returned')
            store_bytes(buffer, offset, signature)
            return len(signature)
        return _array(signature)

    def verify(self, *arguments):
        if self.state != Signature.VERIFY:
            raise SignatureException('object not initialized for verification')
        signature = _range_bytes(arguments)
        message = self._message()
        if self._kind == 'RSA':
            if self._pss:
                digest, mgf, salt = self._pss_values()
                if self._digest is None:
                    message = hashlib.new(digest, message).digest()
                return rsa.pss_check(self._key, message, signature, digest, mgf, salt)
            return rsa.pkcs1_verify(self._key, _HASH_NAMES[self._digest] if self._digest else None, message, signature)
        try:
            r, s = ec.decode_signature(signature)
        except (asn1.DecodeError, ec.CryptoError, IndexError):
            raise SignatureException('Could not verify signature')
        return ec.verify(self._key, message, r, s)

    def setParameter(self, *arguments):
        if len(arguments) == 2:
            raise _exc('java.lang.UnsupportedOperationException')
        spec = arguments[0]
        if not self._pss:
            raise InvalidAlgorithmParameterException('No parameter accepted')
        if not isinstance(spec, PSSParameterSpec):
            raise InvalidAlgorithmParameterException('Unsupported parameter: ' + jcollections.jstr(spec) + '. Only PSSParameterSpec supported')
        if self._digest is not None and canonical_hash(spec.getDigestAlgorithm()) != self._digest:
            raise InvalidAlgorithmParameterException('Unsupported digest algorithm: ' + spec.getDigestAlgorithm())
        self._pss_parameters = spec

    def getParameters(self):
        if self._pss_parameters is None:
            return None
        parameters = AlgorithmParameters.getInstance('PSS')
        parameters.init(self._pss_parameters)
        return parameters

    def toString(self):
        state = {Signature.UNINITIALIZED: '<not initialized>', Signature.SIGN: '<initialized for signing>', Signature.VERIFY: '<initialized for verifying>'}[self.state]
        return 'Signature object: ' + self._algorithm + state


for _key, (_name, _digest, _kind, _pss) in list(_SIGNATURES.items()):
    register_service('Signature', _name, tuple(alias for alias, target in _SIGNATURE_ALIASES.items() if target == _name), Signature)


@java_class('java.security.AlgorithmParametersSpi')
class AlgorithmParametersSpi(_Spi):
    pass


@java_class('java.security.AlgorithmParameters')
class AlgorithmParameters(AlgorithmParametersSpi):
    def __init__(self, algorithm, provider=None):
        self._algorithm = str(algorithm)
        self._provider = provider
        self._spec = None

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, factory, owner = lookup_service('AlgorithmParameters', algorithm, provider[0] if provider else None)
        parameters = AlgorithmParameters(canonical, owner)
        parameters._requested = str(algorithm)
        return parameters

    def getAlgorithm(self):
        return getattr(self, '_requested', self._algorithm)

    def getProvider(self):
        return self._provider

    def init(self, value, *format_name):
        if self._spec is not None:
            raise InvalidParameterSpecException('already initialized')
        if isinstance(value, AlgorithmParameterSpec) or hasattr(value, 'getIV') or hasattr(value, 'getTLen'):
            self._spec = value
            return
        from onegram.emulation import javax_crypto
        self._spec = javax_crypto.decode_parameters(self._algorithm, _bytes(value))

    def getParameterSpec(self, spec_class):
        if self._spec is None:
            raise InvalidParameterSpecException('not initialized')
        target = spec_class._python_class if isinstance(spec_class, jvm.JavaClass) else spec_class
        if not isinstance(self._spec, target):
            from onegram.emulation import javax_crypto
            converted = javax_crypto.convert_parameters(self._spec, target)
            if converted is None:
                raise InvalidParameterSpecException('Inappropriate parameter specification')
            return converted
        return self._spec

    def getEncoded(self, *format_name):
        if self._spec is None:
            raise java_io.IOException('not initialized')
        from onegram.emulation import javax_crypto
        return _array(javax_crypto.encode_parameters(self._algorithm, self._spec))

    def toString(self):
        return '' if self._spec is None else jcollections.jstr(self._spec)


for _name, _aliases in (('AES', ()), ('GCM', ()), ('OAEP', ()), ('PSS', ('RSASSA-PSS',)), ('EC', ()), ('DES', ()), ('DESede', ('TripleDES',)),
                        ('ChaCha20', ())):
    register_service('AlgorithmParameters', _name, _aliases, AlgorithmParameters)


@java_class('javax.security.auth.x500.X500Principal')
class X500Principal(Principal, Serializable):
    RFC1779 = 'RFC1779'
    RFC2253 = 'RFC2253'
    CANONICAL = 'CANONICAL'

    def __init__(self, value, *keywords):
        if isinstance(value, str):
            self._name = x509.Name(asn1.decode(_encode_dn(value)))
        elif isinstance(value, x509.Name):
            self._name = value
        elif hasattr(value, 'read'):
            self._name = x509.Name(asn1.decode(_stream_bytes(value)))
        else:
            self._name = x509.Name(asn1.decode(_bytes(_require(value))))

    def getName(self, *arguments):
        kind = str(arguments[0]).upper() if arguments else 'RFC2253'
        if kind == 'RFC2253':
            return self._name.rfc2253()
        if kind == 'RFC1779':
            return self._name.rfc1779()
        if kind == 'CANONICAL':
            return self._name.canonical()
        raise _exc('java.lang.IllegalArgumentException', 'invalid format specified')

    def getEncoded(self):
        return _array(self._name.encoded)

    def equals(self, other):
        return isinstance(other, X500Principal) and other._name.canonical() == self._name.canonical()

    def hashCode(self):
        return jcollections._string_hash(self._name.canonical())

    def toString(self):
        return self._name.display()


_DN_KEYWORDS = {value: key for key, value in x509.ATTRIBUTE_NAMES.items()}
_DN_KEYWORDS.update({'E': '1.2.840.113549.1.9.1', 'S': '2.5.4.8'})


def _split_dn(text):
    parts = []
    current = []
    escaped = False
    quoted = False
    for character in text:
        if escaped:
            current.append(character)
            escaped = False
        elif character == '\\':
            current.append(character)
            escaped = True
        elif character == '"':
            quoted = not quoted
            current.append(character)
        elif character in ',;' and not quoted:
            parts.append(''.join(current))
            current = []
        else:
            current.append(character)
    if current or parts:
        parts.append(''.join(current))
    return [part.strip() for part in parts if part.strip()]


def _unescape(value):
    value = value.strip()
    if len(value) >= 2 and value[0] == '"' and value[-1] == '"':
        value = value[1:-1]
    output = []
    index = 0
    while index < len(value):
        character = value[index]
        if character == '\\' and index + 1 < len(value):
            following = value[index + 1:index + 3]
            if len(following) == 2 and all(c in '0123456789abcdefABCDEF' for c in following):
                output.append(chr(int(following, 16)))
                index += 3
                continue
            output.append(value[index + 1])
            index += 2
            continue
        output.append(character)
        index += 1
    return ''.join(output)


def _encode_dn(text):
    rdns = []
    for part in _split_dn(text):
        attributes = []
        for item in part.split('+'):
            if '=' not in item:
                raise _exc('java.lang.IllegalArgumentException', 'improperly specified input name: ' + text)
            keyword, _, value = item.partition('=')
            keyword = keyword.strip()
            if keyword.upper().startswith('OID.'):
                keyword = keyword[4:]
            identifier = _DN_KEYWORDS.get(keyword.upper(), keyword if keyword.replace('.', '').isdigit() else None)
            if identifier is None:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid keyword "%s"' % keyword)
            value = value.strip()
            if value.startswith('#'):
                encoded_value = bytes.fromhex(value[1:])
            else:
                plain = _unescape(value)
                if identifier in ('2.5.4.6', '2.5.4.5') or (identifier == '1.2.840.113549.1.9.1'):
                    encoded_value = asn1.tlv(asn1.IA5_STRING if identifier == '1.2.840.113549.1.9.1' else asn1.PRINTABLE_STRING, plain.encode('ascii', 'replace'))
                else:
                    encoded_value = asn1.utf8(plain)
            attributes.append(asn1.sequence(asn1.oid(identifier), encoded_value))
        rdns.append(asn1.set_of(*attributes))
    return asn1.sequence(*reversed(rdns))


@java_class('java.security.cert.Certificate')
class Certificate(Serializable):
    def __init__(self, kind='X.509'):
        self._type = kind

    def getType(self):
        return self._type

    def equals(self, other):
        return isinstance(other, Certificate) and MessageDigest.isEqual(self.getEncoded(), other.getEncoded())

    def hashCode(self):
        return _key_hash(self)


@java_interface('java.security.cert.X509Extension')
class X509Extension(JavaObject):
    pass


@java_class('java.security.cert.X509Certificate')
class X509Certificate(Certificate, X509Extension):
    def __init__(self, *arguments):
        Certificate.__init__(self, 'X.509')


@java_class('com.android.org.conscrypt.OpenSSLX509Certificate')
class OpenSSLX509Certificate(X509Certificate):
    def __init__(self, native):
        X509Certificate.__init__(self)
        self._native = native
        self._key = None

    def getEncoded(self):
        return _array(self._native.encoded)

    def getVersion(self):
        return self._native.version

    def getSerialNumber(self):
        return _big(self._native.serial)

    def getIssuerDN(self):
        return X500Principal(self._native.issuer)

    def getSubjectDN(self):
        return X500Principal(self._native.subject)

    def getIssuerX500Principal(self):
        return X500Principal(self._native.issuer)

    def getSubjectX500Principal(self):
        return X500Principal(self._native.subject)

    def getNotBefore(self):
        return Date(self._native.not_before)

    def getNotAfter(self):
        return Date(self._native.not_after)

    def checkValidity(self, *date):
        moment = date[0].getTime() if date else int(time.time() * 1000)
        if moment < self._native.not_before:
            raise CertificateNotYetValidException('Certificate not valid until %s (compared to %s)' % (self.getNotBefore().toString(), Date(moment).toString()))
        if moment > self._native.not_after:
            raise CertificateExpiredException('Certificate expired at %s (compared to %s)' % (self.getNotAfter().toString(), Date(moment).toString()))

    def getTBSCertificate(self):
        return _array(self._native.tbs)

    def getSignature(self):
        return _array(self._native.signature)

    def getSigAlgName(self):
        return x509.SIGNATURE_ALGORITHMS.get(self._native.signature_oid, (self._native.signature_oid, None))[0]

    def getSigAlgOID(self):
        return self._native.signature_oid

    def getSigAlgParams(self):
        return _array(self._native.signature_parameters) if self._native.signature_parameters and self._native.signature_parameters != asn1.null() else None

    def getIssuerUniqueID(self):
        return _bits(self._native.issuer_unique_id)

    def getSubjectUniqueID(self):
        return _bits(self._native.subject_unique_id)

    def getKeyUsage(self):
        flags = self._native.key_usage()
        return None if flags is None else jvm.array_type('boolean')(flags)

    def getExtendedKeyUsage(self):
        values = self._native.extended_key_usage()
        return None if values is None else jcollections.UnmodifiableList(jcollections.ArrayList(values))

    def getBasicConstraints(self):
        return self._native.basic_constraints()

    def _names(self, identifier):
        names = self._native.subject_alternative_names(identifier)
        if names is None:
            return None
        result = jcollections.ArrayList()
        for kind, value in names:
            entry = jcollections.ArrayList([kind, value if isinstance(value, str) else _array(value)])
            result.add(jcollections.UnmodifiableList(entry))
        return jcollections.UnmodifiableList(result)

    def getSubjectAlternativeNames(self):
        return self._names('2.5.29.17')

    def getIssuerAlternativeNames(self):
        return self._names('2.5.29.18')

    def getPublicKey(self):
        if self._key is None:
            self._key = parse_public(self._native.public_key_info)
        return self._key

    def getExtensionValue(self, identifier):
        value = self._native.extension(str(identifier))
        return None if value is None else _array(asn1.octet_string(value))

    def getCriticalExtensionOIDs(self):
        return jcollections.HashSet(key for key, (critical, _value) in self._native.extensions.items() if critical) if self._native.extensions else None

    def getNonCriticalExtensionOIDs(self):
        return jcollections.HashSet(key for key, (critical, _value) in self._native.extensions.items() if not critical) if self._native.extensions else None

    def hasUnsupportedCriticalExtension(self):
        supported = ('2.5.29.15', '2.5.29.19', '2.5.29.17', '2.5.29.37', '2.5.29.32', '2.5.29.30', '2.5.29.36', '2.5.29.54', '2.5.29.18')
        return any(critical and key not in supported for key, (critical, _value) in self._native.extensions.items())

    def verify(self, key, *provider):
        name, digest = x509.SIGNATURE_ALGORITHMS.get(self._native.signature_oid, (None, None))
        if name is None:
            raise NoSuchAlgorithmException('Unknown signature algorithm ' + self._native.signature_oid)
        signature = Signature.getInstance(name)
        if name == 'RSASSA-PSS':
            signature.setParameter(_pss_from_der(self._native.signature_parameters))
        signature.initVerify(key)
        signature.update(_array(self._native.tbs))
        if not signature.verify(_array(self._native.signature)):
            raise SignatureException('Signature does not match.')

    def toString(self):
        native = self._native
        return ('[\n  Version: V%d\n  Subject: %s\n  Signature Algorithm: %s, OID = %s\n\n  Key:  %s\n  Validity: [From: %s,\n               To: %s]\n  Issuer: %s\n  SerialNumber: [    %x]\n]' %
                (native.version, native.subject.display(), self.getSigAlgName(), native.signature_oid, self.getPublicKey().toString(),
                 self.getNotBefore().toString(), self.getNotAfter().toString(), native.issuer.display(), native.serial))


def _bits(data):
    if data is None:
        return None
    flags = []
    for byte in data:
        for shift in range(7, -1, -1):
            flags.append(bool(byte >> shift & 1))
    return jvm.array_type('boolean')(flags)


def _pss_from_der(encoded):
    digest = 'SHA-1'
    mgf_digest = 'SHA-1'
    salt = 20
    if encoded:
        for element in asn1.decode(encoded).children():
            if element.is_context(0):
                digest = canonical_hash(element.children()[0].children()[0].oid()) or digest
            elif element.is_context(1):
                mgf = element.children()[0].children()
                mgf_digest = canonical_hash(mgf[1].children()[0].oid()) or mgf_digest
            elif element.is_context(2):
                salt = element.children()[0].integer()
    return PSSParameterSpec(digest, 'MGF1', MGF1ParameterSpec(mgf_digest), salt, 1)


def certificate_from_der(data):
    try:
        return OpenSSLX509Certificate(x509.Certificate(data))
    except (asn1.DecodeError, IndexError, ValueError) as error:
        raise CertificateException('Unable to parse certificate: ' + str(error))


def _certificates_from(data):
    if b'-----BEGIN' in data:
        blocks = x509.pem_blocks(data.decode('ascii', 'replace'))
        return [certificate_from_der(der) for label, der in blocks if label in ('CERTIFICATE', 'X509 CERTIFICATE', 'TRUSTED CERTIFICATE', 'PKCS7')]
    certificates = []
    offset = 0
    try:
        while offset < len(data):
            element, end = asn1.decode_one(data, offset)
            parts = element.children()
            if len(parts) == 2 and parts[0].tag == asn1.OBJECT_IDENTIFIER and parts[0].oid() == '1.2.840.113549.1.7.2':
                signed = parts[1].children()[0].children()
                for item in signed:
                    if item.is_context(0):
                        certificates.extend(certificate_from_der(child.encoded) for child in item.children())
            else:
                certificates.append(certificate_from_der(element.encoded))
            offset = end
    except (asn1.DecodeError, IndexError, ValueError) as error:
        raise CertificateException('Unable to parse certificate: ' + str(error))
    return certificates


@java_class('java.security.cert.CertificateFactory')
class CertificateFactory(JavaObject):
    def __init__(self, kind, provider):
        self._type = kind
        self._provider = provider

    @staticmethod
    def getInstance(kind, *provider):
        canonical, factory, owner = lookup_service('CertificateFactory', kind, provider[0] if provider else None)
        return CertificateFactory(canonical, owner)

    def getType(self):
        return self._type

    def getProvider(self):
        return self._provider

    def generateCertificate(self, stream):
        if stream is None:
            raise CertificateException('inStream == null')
        data = _stream_bytes(stream)
        certificates = _certificates_from(data)
        if not certificates:
            raise CertificateException('Unable to parse certificate')
        return certificates[0]

    def generateCertificates(self, stream):
        if stream is None:
            raise CertificateException('inStream == null')
        return jcollections.ArrayList(_certificates_from(_stream_bytes(stream)))

    def generateCertPath(self, value, *encoding):
        if value is None:
            raise _exc('java.lang.NullPointerException')
        if not isinstance(value, java_io.InputStream):
            return CertPath(self._type, list(jcollections._source_items(value)))
        kind = str(encoding[0]) if encoding else 'PkiPath'
        data = _stream_bytes(value)
        if kind == 'PkiPath':
            try:
                certificates = [certificate_from_der(child.encoded) for child in asn1.decode(data).children()]
            except (asn1.DecodeError, IndexError, ValueError) as error:
                raise CertificateException('Unable to parse certificate path: ' + str(error))
            certificates.reverse()
        elif kind == 'PKCS7':
            certificates = _certificates_from(data)
        else:
            raise CertificateException('Invalid encoding: ' + kind)
        return CertPath(self._type, certificates)

    def getCertPathEncodings(self):
        return jcollections.ArrayList(['PkiPath', 'PKCS7']).iterator()

    def generateCRL(self, stream):
        from onegram.emulation import java_security_cert
        if stream is None:
            raise CRLException('inStream == null')
        crls = java_security_cert.crls_from(_stream_bytes(stream))
        if not crls:
            raise CRLException('Unable to parse CRL')
        return crls[0]

    def generateCRLs(self, stream):
        from onegram.emulation import java_security_cert
        if stream is None:
            raise CRLException('inStream == null')
        return jcollections.ArrayList(java_security_cert.crls_from(_stream_bytes(stream)))


register_service('CertificateFactory', 'X.509', ('X509',), CertificateFactory)


@java_class('java.security.cert.CertPath')
class CertPath(Serializable):
    def __init__(self, kind, certificates):
        self._type = kind
        self._certificates = jcollections.UnmodifiableList(jcollections.ArrayList(certificates))

    def getType(self):
        return self._type

    def getCertificates(self):
        return self._certificates

    def getEncoded(self, *encoding):
        kind = str(encoding[0]) if encoding else 'PkiPath'
        encoded = [_bytes(certificate.getEncoded()) for certificate in jcollections._source_items(self._certificates)]
        if kind == 'PkiPath':
            return _array(asn1.sequence(*reversed(encoded)))
        if kind == 'PKCS7':
            signed = asn1.sequence(asn1.integer(1), asn1.set_of(), asn1.sequence(asn1.oid('1.2.840.113549.1.7.1')),
                                   asn1.implicit(0, b''.join(encoded), True), asn1.set_of())
            return _array(asn1.sequence(asn1.oid('1.2.840.113549.1.7.2'), asn1.explicit(0, signed)))
        raise CertificateEncodingException('Invalid encoding: ' + kind)

    def getEncodings(self):
        return jcollections.ArrayList(['PkiPath', 'PKCS7']).iterator()

    def toString(self):
        lines = ['%s Cert Path: length = %d.' % (self._type, self._certificates.size()), '[', '=========================================================Certificate Chain']
        for index, certificate in enumerate(jcollections._source_items(self._certificates)):
            lines.append('==========================================================Certificate %d start.' % (index + 1))
            lines.append(certificate.toString())
            lines.append('==========================================================Certificate %d end.' % (index + 1))
            lines.append('')
        lines.append('=========================================================]')
        return '\n'.join(lines)

    def equals(self, other):
        return isinstance(other, CertPath) and other._type == self._type and other._certificates.equals(self._certificates)

    def hashCode(self):
        return jcollections._int32(31 * jcollections._string_hash(self._type) + self._certificates.hashCode())


@java_interface('java.security.KeyStore$Entry')
class _Entry(JavaObject):
    def getAttributes(self):
        return jcollections.UnmodifiableSet(jcollections.HashSet())


@java_interface('java.security.KeyStore$ProtectionParameter')
class _ProtectionParameter(JavaObject):
    pass


@java_interface('java.security.KeyStore$LoadStoreParameter')
class _LoadStoreParameter(JavaObject):
    def getProtectionParameter(self):
        return None


@java_class('java.security.KeyStore$PasswordProtection')
class _PasswordProtection(_ProtectionParameter):
    def __init__(self, password, *algorithm):
        self._password = None if password is None else list(password)
        self._algorithm = algorithm[0] if algorithm else None
        self._parameters = algorithm[1] if len(algorithm) > 1 else None
        self._destroyed = False

    def getPassword(self):
        if self._destroyed:
            raise _exc('java.lang.IllegalStateException', 'password has been cleared')
        return None if self._password is None else jvm.array_type('char')(self._password)

    def getProtectionAlgorithm(self):
        return self._algorithm

    def getProtectionParameters(self):
        return self._parameters

    def destroy(self):
        self._destroyed = True
        self._password = None

    def isDestroyed(self):
        return self._destroyed


@java_class('java.security.KeyStore$PrivateKeyEntry')
class _PrivateKeyEntry(_Entry):
    def __init__(self, key, chain, *attributes):
        if key is None:
            raise _exc('java.lang.NullPointerException', 'invalid null input')
        if chain is None or len(chain) == 0:
            raise _exc('java.lang.IllegalArgumentException', 'invalid zero-length input chain')
        self._key = key
        self._chain = list(chain)
        self._attributes = attributes[0] if attributes else None

    def getPrivateKey(self):
        return self._key

    def getCertificateChain(self):
        return jvm.array_type(Certificate)(list(self._chain))

    def getCertificate(self):
        return self._chain[0]

    def toString(self):
        return 'Private key entry and certificate chain with %d elements:\r\n' % len(self._chain) + '\r\n'.join(certificate.toString() for certificate in self._chain)


@java_class('java.security.KeyStore$SecretKeyEntry')
class _SecretKeyEntry(_Entry):
    def __init__(self, key, *attributes):
        if key is None:
            raise _exc('java.lang.NullPointerException', 'invalid null input')
        self._key = key

    def getSecretKey(self):
        return self._key

    def toString(self):
        return 'Secret key entry with algorithm ' + self._key.getAlgorithm()


@java_class('java.security.KeyStore$TrustedCertificateEntry')
class _TrustedCertificateEntry(_Entry):
    def __init__(self, certificate, *attributes):
        if certificate is None:
            raise _exc('java.lang.NullPointerException', 'invalid null input')
        self._certificate = certificate

    def getTrustedCertificate(self):
        return self._certificate

    def toString(self):
        return 'Trusted certificate entry:\r\n' + self._certificate.toString()


class _StoreEntry(object):
    __slots__ = ('kind', 'value', 'chain', 'created', 'sealed')

    def __init__(self, kind, value, chain=None, created=None, sealed=None):
        self.kind = kind
        self.value = value
        self.chain = chain
        self.created = created if created is not None else int(time.time() * 1000)
        self.sealed = sealed


class _MemoryStore(object):
    name = 'PKCS12'

    def __init__(self, kind):
        self.kind = kind
        self.entries = {}
        self.order = []

    def put(self, alias, entry, protection=None):
        if alias not in self.entries:
            self.order.append(alias)
        self.entries[alias] = entry

    def remove(self, alias):
        if alias in self.entries:
            del self.entries[alias]
            self.order.remove(alias)

    def aliases(self):
        return list(self.order)

    def load(self, data, password):
        self.entries = {}
        self.order = []
        if data is None:
            return
        if self.kind == 'BKS':
            _load_bks(self, data, password)
        else:
            _load_pkcs12(self, data, password)

    def store(self, password):
        if self.kind == 'BKS':
            return _store_bks(self, password)
        return _store_pkcs12(self, password)

    def key(self, alias, password):
        entry = self.entries.get(alias)
        if entry is None or entry.kind not in ('private', 'secret'):
            return None
        if entry.sealed is not None:
            return _unseal_bks(entry.sealed, password)
        return entry.value


def _load_pkcs12(store, data, password):
    from onegram.emulation import javax_crypto
    try:
        keys, certificates, secrets = pkcs12.load(data, password)
    except pkcs12.Pkcs12Error as error:
        raise java_io.IOException(str(error))
    except (asn1.DecodeError, IndexError, ValueError) as error:
        raise java_io.IOException('Could not parse PKCS12 key store: ' + str(error))
    parsed = [(certificate_from_der(der), attributes) for der, attributes in certificates]
    used = set()
    for der, attributes in keys:
        key = parse_private(der)
        chain = [certificate for certificate, certificate_attributes in parsed if attributes.get('id') is not None and certificate_attributes.get('id') == attributes.get('id')]
        if not chain:
            public = key._native.public() if hasattr(key._native, 'public') else None
            if public is not None:
                encoded = public.spki()
                chain = [certificate for certificate, _attributes in parsed if _bytes(certificate.getPublicKey().getEncoded()) == encoded]
        used.update(id(certificate) for certificate in chain)
        alias = attributes.get('alias') or (attributes.get('id') or b'').hex() or str(len(store.order))
        store.put(alias, _StoreEntry('private', key, chain))
    for certificate, attributes in parsed:
        if id(certificate) in used:
            continue
        alias = attributes.get('alias') or certificate.getSubjectX500Principal().getName().lower()
        store.put(alias, _StoreEntry('certificate', certificate))
    for identifier, encoded, attributes in secrets:
        alias = attributes.get('alias') or str(len(store.order))
        store.put(alias, _StoreEntry('secret', javax_crypto.secret_from_bag(identifier, encoded)))


def _store_pkcs12(store, password):
    salt = os.urandom(20)
    iterations = 10000
    bags = []
    certificate_bags = []
    for alias in store.order:
        entry = store.entries[alias]
        local_id = hashlib.sha1(alias.encode('utf-8')).digest()
        attributes = asn1.set_of(asn1.sequence(asn1.oid(pkcs12.FRIENDLY_NAME), asn1.set_of(asn1.tlv(asn1.BMP_STRING, alias.encode('utf-16-be')))),
                                 asn1.sequence(asn1.oid(pkcs12.LOCAL_KEY_ID), asn1.set_of(asn1.octet_string(local_id))))
        if entry.kind == 'private':
            key_der = native_key(entry.value, True).pkcs8()
            shrouded = _pbes2_encrypt(key_der, password)
            bags.append(asn1.sequence(asn1.oid(pkcs12.SHROUDED_KEY_BAG), asn1.explicit(0, shrouded), attributes))
            for index, certificate in enumerate(entry.chain or []):
                certificate_attributes = attributes if index == 0 else asn1.set_of(
                    asn1.sequence(asn1.oid(pkcs12.FRIENDLY_NAME), asn1.set_of(asn1.tlv(asn1.BMP_STRING, certificate.getSubjectX500Principal().getName().encode('utf-16-be')))))
                certificate_bags.append(_certificate_bag(certificate, certificate_attributes))
        elif entry.kind == 'certificate':
            trusted = asn1.set_of(asn1.sequence(asn1.oid(pkcs12.FRIENDLY_NAME), asn1.set_of(asn1.tlv(asn1.BMP_STRING, alias.encode('utf-16-be')))))
            certificate_bags.append(_certificate_bag(entry.value, trusted))
    contents = []
    if bags:
        contents.append(asn1.sequence(asn1.oid(pkcs12.DATA), asn1.explicit(0, asn1.octet_string(asn1.sequence(*bags)))))
    if certificate_bags:
        encrypted = _pbes2_encrypt(asn1.sequence(*certificate_bags), password, raw=True)
        contents.append(asn1.sequence(asn1.oid(pkcs12.ENCRYPTED_DATA), asn1.explicit(0, asn1.sequence(asn1.integer(0), encrypted))))
    auth_data = asn1.sequence(*contents)
    mac_key = pkcs12.kdf(pkcs12.bmp_password(password or ''), salt, 3, iterations, 32, 'sha256')
    mac = hmac.new(mac_key, auth_data, 'sha256').digest()
    mac_data = asn1.sequence(asn1.sequence(asn1.algorithm('2.16.840.1.101.3.4.2.1', asn1.null()), asn1.octet_string(mac)), asn1.octet_string(salt), asn1.integer(iterations))
    return asn1.sequence(asn1.integer(3), asn1.sequence(asn1.oid(pkcs12.DATA), asn1.explicit(0, asn1.octet_string(auth_data))), mac_data)


def _certificate_bag(certificate, attributes):
    value = asn1.sequence(asn1.oid(pkcs12.X509_CERTIFICATE), asn1.explicit(0, asn1.octet_string(_bytes(certificate.getEncoded()))))
    return asn1.sequence(asn1.oid(pkcs12.CERT_BAG), asn1.explicit(0, value), attributes)


def _pbes2_encrypt(data, password, raw=False):
    from onegram.crypto import modes
    from onegram.crypto.aes import AES
    salt = os.urandom(16)
    iv = os.urandom(16)
    iterations = 10000
    key = hashlib.pbkdf2_hmac('sha256', (password or '').encode('utf-8'), salt, iterations, 32)
    ciphertext = modes.CBC(AES(key), iv).encrypt(modes.pkcs7_pad(data, 16))
    algorithm = asn1.sequence(asn1.oid(pkcs12.PBES2), asn1.sequence(
        asn1.sequence(asn1.oid(pkcs12.PBKDF2), asn1.sequence(asn1.octet_string(salt), asn1.integer(iterations), asn1.algorithm('1.2.840.113549.2.9', asn1.null()))),
        asn1.sequence(asn1.oid('2.16.840.1.101.3.4.1.42'), asn1.octet_string(iv))))
    if raw:
        return asn1.sequence(asn1.oid(pkcs12.DATA), algorithm, asn1.implicit(0, ciphertext))
    return asn1.sequence(algorithm, asn1.octet_string(ciphertext))


class _Reader(object):
    def __init__(self, data):
        self.data = data
        self.offset = 0

    def take(self, count):
        if self.offset + count > len(self.data):
            raise java_io.EOFException()
        chunk = self.data[self.offset:self.offset + count]
        self.offset += count
        return chunk

    def byte(self):
        return self.take(1)[0]

    def integer(self):
        return struct.unpack('>i', self.take(4))[0]

    def long(self):
        return struct.unpack('>q', self.take(8))[0]

    def text(self):
        length = struct.unpack('>H', self.take(2))[0]
        return java_io.decode_modified_utf8(self.take(length))

    def blob(self):
        return self.take(self.integer())


def _bks_certificate(reader):
    kind = reader.text()
    encoded = reader.blob()
    if kind != 'X.509':
        raise java_io.IOException('Unsupported certificate type: ' + kind)
    return certificate_from_der(encoded)


def _bks_key(reader):
    from onegram.emulation import javax_crypto
    kind = reader.byte()
    key_format = reader.text()
    algorithm = reader.text()
    encoded = reader.blob()
    if key_format == 'RAW':
        return javax_crypto.SecretKeySpec(_array(encoded), algorithm)
    if kind == 0:
        return KeyFactory.getInstance(algorithm).generatePrivate(PKCS8EncodedKeySpec(_array(encoded)))
    if kind == 1:
        return KeyFactory.getInstance(algorithm).generatePublic(X509EncodedKeySpec(_array(encoded)))
    if kind == 2:
        return javax_crypto.SecretKeySpec(_array(encoded), algorithm)
    raise java_io.IOException('Key type %d not recognised!' % kind)


def _load_bks(store, data, password):
    reader = _Reader(data)
    version = reader.integer()
    if version not in (0, 1, 2):
        raise java_io.IOException('Wrong version of key store.')
    salt_length = reader.integer()
    if salt_length <= 0:
        raise java_io.IOException('Invalid salt detected')
    salt = reader.take(salt_length)
    iterations = reader.integer()
    body_start = reader.offset
    entries = []
    while True:
        kind = reader.byte()
        if kind == 0:
            break
        alias = reader.text()
        created = reader.long()
        chain = [_bks_certificate(reader) for _index in range(reader.integer())]
        if kind == 1:
            entries.append((alias, _StoreEntry('certificate', _bks_certificate(reader), None, created)))
        elif kind == 2:
            key = _bks_key(reader)
            entries.append((alias, _StoreEntry('private' if isinstance(key, PrivateKey) else 'secret', key, chain, created)))
        elif kind in (3, 4):
            blob = reader.blob()
            entries.append((alias, _StoreEntry('private' if chain else 'secret', None, chain, created, blob if kind == 4 else None)))
        else:
            raise java_io.IOException('Unknown object type in store.')
    body = data[body_start:reader.offset]
    stored_mac = reader.take(20)
    if password:
        size = 20 if version == 2 else 2
        mac_key = pkcs12.kdf(pkcs12.bmp_password(password), salt, 3, iterations, size)
        if not hmac.compare_digest(hmac.new(mac_key, body, 'sha1').digest(), stored_mac):
            raise java_io.IOException('KeyStore integrity check failed.')
    for alias, entry in entries:
        store.put(alias, entry)


def _unseal_bks(blob, password):
    from onegram.crypto import modes
    from onegram.crypto.des import TripleDES
    reader = _Reader(blob)
    salt = reader.take(reader.integer())
    iterations = reader.integer()
    secret = pkcs12.bmp_password(password)
    key = pkcs12.kdf(secret, salt, 1, iterations, 24)
    iv = pkcs12.kdf(secret, salt, 2, iterations, 8)
    try:
        plain = modes.pkcs7_unpad(modes.CBC(TripleDES(key), iv).decrypt(blob[reader.offset:]), 8)
    except (modes.PaddingError, ValueError):
        raise UnrecoverableKeyException('no match')
    return _bks_key(_Reader(plain))


def _modified_utf(text):
    encoded = java_io.encode_modified_utf8(text)
    return struct.pack('>H', len(encoded)) + encoded


def _bks_key_bytes(key):
    if isinstance(key, PrivateKey):
        kind = 0
    elif isinstance(key, PublicKey):
        kind = 1
    else:
        kind = 2
    encoded = _bytes(key.getEncoded())
    return bytes((kind,)) + _modified_utf(key.getFormat()) + _modified_utf(key.getAlgorithm()) + struct.pack('>i', len(encoded)) + encoded


def _bks_certificate_bytes(certificate):
    encoded = _bytes(certificate.getEncoded())
    return _modified_utf('X.509') + struct.pack('>i', len(encoded)) + encoded


def _store_bks(store, password):
    from onegram.crypto import modes
    from onegram.crypto.des import TripleDES
    salt = os.urandom(20)
    iterations = 1024 + (os.urandom(1)[0] & 0x3ff)
    body = bytearray()
    for alias in store.order:
        entry = store.entries[alias]
        chain = entry.chain or []
        header = _modified_utf(alias) + struct.pack('>q', entry.created) + struct.pack('>i', len(chain)) + b''.join(_bks_certificate_bytes(item) for item in chain)
        if entry.kind == 'certificate':
            body.extend(b'\x01' + header + _bks_certificate_bytes(entry.value))
        elif entry.sealed is not None:
            body.extend(b'\x04' + header + struct.pack('>i', len(entry.sealed)) + entry.sealed)
        else:
            key_salt = os.urandom(20)
            key_iterations = 1024 + (os.urandom(1)[0] & 0x3ff)
            secret = pkcs12.bmp_password(password or '')
            key = pkcs12.kdf(secret, key_salt, 1, key_iterations, 24)
            iv = pkcs12.kdf(secret, key_salt, 2, key_iterations, 8)
            sealed = struct.pack('>i', len(key_salt)) + key_salt + struct.pack('>i', key_iterations)
            sealed += modes.CBC(TripleDES(key), iv).encrypt(modes.pkcs7_pad(_bks_key_bytes(entry.value), 8))
            body.extend(b'\x04' + header + struct.pack('>i', len(sealed)) + sealed)
    body.extend(b'\x00')
    mac_key = pkcs12.kdf(pkcs12.bmp_password(password or ''), salt, 3, iterations, 20)
    mac = hmac.new(mac_key, bytes(body), 'sha1').digest()
    return struct.pack('>i', 2) + struct.pack('>i', len(salt)) + salt + struct.pack('>i', iterations) + bytes(body) + mac


class _SystemStore(object):
    name = 'AndroidCAStore'

    def __init__(self, kind):
        self.kind = kind
        self.entries = {}
        self.order = []

    def load(self, data, password):
        self.entries = {}
        self.order = []
        for certificate in system_certificates():
            subject = hashlib.md5(_bytes(certificate.getSubjectX500Principal().getEncoded())).digest()
            alias = 'system:%08x.0' % struct.unpack('<I', subject[:4])[0]
            while alias in self.entries:
                prefix, _, number = alias.rpartition('.')
                alias = '%s.%d' % (prefix, int(number) + 1)
            self.entries[alias] = _StoreEntry('certificate', certificate)
            self.order.append(alias)

    def put(self, alias, entry, protection=None):
        raise KeyStoreException('Cannot modify the system certificate store')

    def remove(self, alias):
        raise KeyStoreException('Cannot modify the system certificate store')

    def aliases(self):
        return list(self.order)

    def store(self, password):
        raise _exc('java.lang.UnsupportedOperationException')

    def key(self, alias, password):
        return None


_system_lock = threading.Lock()
_system_certificates = []


def system_certificates():
    with _system_lock:
        if not _system_certificates:
            from onegram.emulation import android_ca_data
            _system_certificates.extend(certificate_from_der(base64.b64decode(value)) for value in android_ca_data.CERTIFICATES)
        return list(_system_certificates)


@java_class('java.security.KeyStoreSpi')
class KeyStoreSpi(_Spi):
    pass


@java_class('java.security.KeyStore')
class KeyStore(JavaObject):
    Entry = _Entry
    ProtectionParameter = _ProtectionParameter
    LoadStoreParameter = _LoadStoreParameter
    PasswordProtection = _PasswordProtection
    PrivateKeyEntry = _PrivateKeyEntry
    SecretKeyEntry = _SecretKeyEntry
    TrustedCertificateEntry = _TrustedCertificateEntry

    def __init__(self, store, kind, provider):
        self._store = store
        self._type = kind
        self._provider = provider
        self._loaded = False

    @staticmethod
    def getInstance(kind, *provider):
        canonical, factory, owner = lookup_service('KeyStore', kind, provider[0] if provider else None)
        return KeyStore(factory(canonical), str(kind), owner)

    @staticmethod
    def getDefaultType():
        return Security.getProperty('keystore.type') or 'BKS'

    def getType(self):
        return self._type

    def getProvider(self):
        return self._provider

    def _check(self):
        if not self._loaded:
            raise KeyStoreException('Uninitialized keystore')

    def load(self, *arguments):
        if len(arguments) == 1:
            parameter = arguments[0]
            protection = parameter.getProtectionParameter() if parameter is not None else None
            password = _password(protection.getPassword()) if isinstance(protection, _PasswordProtection) else None
            self._store.load(None, password)
        else:
            stream, password = arguments
            self._store.load(None if stream is None else _stream_bytes(stream), _password(password))
        self._loaded = True

    def store(self, *arguments):
        self._check()
        if len(arguments) == 1:
            raise _exc('java.lang.UnsupportedOperationException')
        stream, password = arguments
        data = self._store.store(_password(password))
        stream.write(_array(data))
        stream.flush()

    def aliases(self):
        self._check()
        return jcollections.Enumeration(self._store.aliases())

    def containsAlias(self, alias):
        self._check()
        return str(alias) in self._store.entries

    def size(self):
        self._check()
        return len(self._store.entries)

    def deleteEntry(self, alias):
        self._check()
        self._store.remove(str(alias))

    def isKeyEntry(self, alias):
        self._check()
        entry = self._store.entries.get(str(alias))
        return entry is not None and entry.kind in ('private', 'secret')

    def isCertificateEntry(self, alias):
        self._check()
        entry = self._store.entries.get(str(alias))
        return entry is not None and entry.kind == 'certificate'

    def getCertificate(self, alias):
        self._check()
        entry = self._store.entries.get(str(alias))
        if entry is None:
            return None
        if entry.kind == 'certificate':
            return entry.value
        return entry.chain[0] if entry.chain else None

    def getCertificateChain(self, alias):
        self._check()
        entry = self._store.entries.get(str(alias))
        if entry is None or not entry.chain:
            return None
        return jvm.array_type(Certificate)(list(entry.chain))

    def getCertificateAlias(self, certificate):
        self._check()
        for alias in self._store.aliases():
            entry = self._store.entries[alias]
            candidate = entry.value if entry.kind == 'certificate' else (entry.chain[0] if entry.chain else None)
            if candidate is not None and candidate.equals(certificate):
                return alias
        return None

    def getCreationDate(self, alias):
        self._check()
        entry = self._store.entries.get(str(alias))
        return None if entry is None else Date(entry.created)

    def getKey(self, alias, password):
        self._check()
        return self._store.key(str(alias), _password(password))

    def setKeyEntry(self, alias, key, *arguments):
        self._check()
        if len(arguments) == 1:
            raise KeyStoreException('Encoded keys are not supported')
        password, chain = arguments
        chain = list(chain) if chain is not None else []
        if isinstance(key, PrivateKey):
            if not chain:
                raise _exc('java.lang.IllegalArgumentException', 'Private key must be accompanied by certificate chain')
            self._store.put(str(alias), _StoreEntry('private', key, chain))
        else:
            self._store.put(str(alias), _StoreEntry('secret', key, chain))

    def setCertificateEntry(self, alias, certificate):
        self._check()
        existing = self._store.entries.get(str(alias))
        if existing is not None and existing.kind != 'certificate':
            raise KeyStoreException('Cannot overwrite own certificate')
        self._store.put(str(alias), _StoreEntry('certificate', _require(certificate)))

    def getEntry(self, alias, protection):
        self._check()
        entry = self._store.entries.get(str(alias))
        if entry is None:
            return None
        if entry.kind == 'certificate':
            if protection is not None:
                raise _exc('java.lang.UnsupportedOperationException', 'trusted certificate entries are not password-protected')
            return _TrustedCertificateEntry(entry.value)
        password = _password(protection.getPassword()) if isinstance(protection, _PasswordProtection) else None
        key = self._store.key(str(alias), password)
        if entry.kind == 'private':
            return _PrivateKeyEntry(key, entry.chain)
        return _SecretKeyEntry(key)

    def setEntry(self, alias, entry, protection):
        self._check()
        if isinstance(entry, _TrustedCertificateEntry):
            self.setCertificateEntry(alias, entry.getTrustedCertificate())
        elif isinstance(entry, _PrivateKeyEntry):
            self._store.put(str(alias), _StoreEntry('private', entry.getPrivateKey(), list(entry.getCertificateChain())), protection)
        elif isinstance(entry, _SecretKeyEntry):
            self._store.put(str(alias), _StoreEntry('secret', entry.getSecretKey()), protection)
        else:
            raise KeyStoreException('unsupported entry type')

    def entryInstanceOf(self, alias, entry_class):
        self._check()
        entry = self._store.entries.get(str(alias))
        if entry is None:
            return False
        target = entry_class._python_class if isinstance(entry_class, jvm.JavaClass) else entry_class
        kinds = {'certificate': _TrustedCertificateEntry, 'private': _PrivateKeyEntry, 'secret': _SecretKeyEntry}
        return issubclass(kinds[entry.kind], target)


register_service('KeyStore', 'PKCS12', ('PKCS#12',), _MemoryStore)
register_service('KeyStore', 'BKS', ('BouncyCastle',), _MemoryStore, ('BC',))
register_service('KeyStore', 'AndroidCAStore', (), _SystemStore, ('HarmonyJSSE',))


@java_class('java.security.AccessController')
class AccessController(JavaObject):
    @staticmethod
    def doPrivileged(action, *context):
        try:
            return jcollections._call(action, method='run')
        except (java_lang.RuntimeException, java_lang.Error):
            raise
        except jvm.JavaException as error:
            if isinstance(action, PrivilegedExceptionAction):
                raise PrivilegedActionException(error)
            raise

    @staticmethod
    def getContext():
        from onegram.emulation import java_security_legacy
        return java_security_legacy.AccessControlContext()

    @staticmethod
    def checkPermission(permission):
        return None


@java_interface('java.security.PrivilegedAction')
class PrivilegedAction(JavaObject):
    pass


@java_interface('java.security.PrivilegedExceptionAction')
class PrivilegedExceptionAction(JavaObject):
    pass


@java_class('java.security.PrivilegedActionException')
class PrivilegedActionException(java_lang.Exception):
    java_name = 'java.security.PrivilegedActionException'

    def getException(self):
        return self.getCause()

