import threading
import time

from onegram import jcollections, jvm
from onegram.crypto import asn1, x509
from onegram.emulation import java_security
from onegram.emulation.java_lang_core import Cloneable, Enum, define_enum
from onegram.emulation.java_security import (CertPath, CertPathValidatorException, CRLException, GeneralSecurityException, InvalidAlgorithmParameterException,
                                             PKIXReason, X500Principal, X509Certificate, X509Extension, lookup_service, register_service)
from onegram.emulation.java_util import Date
from onegram.jvm import JavaObject, java_class, java_interface

_BasicReason = CertPathValidatorException.BasicReason
_HANDLED_EXTENSIONS = frozenset(('2.5.29.15', '2.5.29.37', '2.5.29.17', '2.5.29.19', '2.5.29.30', '2.5.29.32', '2.5.29.33', '2.5.29.36', '2.5.29.54'))
_ANY_EXTENDED_KEY_USAGE = '2.5.29.37.0'
_SERVER_AUTH = '1.3.6.1.5.5.7.3.1'
_CLIENT_AUTH = '1.3.6.1.5.5.7.3.2'
_NETSCAPE_SGC = '2.16.840.1.113730.4.1'
_MICROSOFT_SGC = '1.3.6.1.4.1.311.10.3.3'


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _security_exception(name, base):
    return jvm.register(type(name.rsplit('.', 1)[-1], (base,), {'java_name': name, '__module__': __name__}), name)


CertPathBuilderException = _security_exception('java.security.cert.CertPathBuilderException', GeneralSecurityException)
CertStoreException = _security_exception('java.security.cert.CertStoreException', GeneralSecurityException)


def _now_millis():
    return int(time.time() * 1000)


@java_class('java.security.cert.CRLReason')
class CRLReason(Enum):
    pass


define_enum(CRLReason, ('UNSPECIFIED', 'KEY_COMPROMISE', 'CA_COMPROMISE', 'AFFILIATION_CHANGED', 'SUPERSEDED', 'CESSATION_OF_OPERATION',
                        'CERTIFICATE_HOLD', 'UNUSED', 'REMOVE_FROM_CRL', 'PRIVILEGE_WITHDRAWN', 'AA_COMPROMISE'))


@java_class('java.security.cert.CRL')
class CRL(JavaObject):
    def __init__(self, kind='X.509'):
        self._type = kind

    def getType(self):
        return self._type


def _encoded_hash(encoded):
    data = java_security._bytes(encoded)
    value = 0
    for index in range(1, len(data)):
        byte = data[index]
        value = jcollections._int32(value + (byte - 256 if byte > 127 else byte) * index)
    return value


@java_class('java.security.cert.X509CRLEntry')
class X509CRLEntry(X509Extension):
    def equals(self, other):
        return isinstance(other, X509CRLEntry) and java_security.MessageDigest.isEqual(self.getEncoded(), other.getEncoded())

    def hashCode(self):
        return _encoded_hash(self.getEncoded())


@java_class('com.android.org.conscrypt.OpenSSLX509CRLEntry')
class OpenSSLX509CRLEntry(X509CRLEntry):
    def __init__(self, native, issuer):
        self._native = native
        self._issuer = issuer

    def getEncoded(self):
        return java_security._array(self._native.encoded)

    def getSerialNumber(self):
        return java_security._big(self._native.serial)

    def getCertificateIssuer(self):
        issuer = self._native.certificate_issuer()
        return None if issuer is None else X500Principal(issuer)

    def getRevocationDate(self):
        return Date(self._native.revocation_date)

    def hasExtensions(self):
        return bool(self._native.extensions)

    def getRevocationReason(self):
        reason = self._native.reason()
        if reason is None:
            return None
        values = CRLReason.values()
        return values[reason] if 0 <= reason < len(values) else None

    def getExtensionValue(self, identifier):
        value = self._native.extensions.get(str(identifier))
        return None if value is None else java_security._array(asn1.octet_string(value[1]))

    def getCriticalExtensionOIDs(self):
        return _oids(self._native.extensions, True)

    def getNonCriticalExtensionOIDs(self):
        return _oids(self._native.extensions, False)

    def hasUnsupportedCriticalExtension(self):
        return any(critical and key not in ('2.5.29.21', '2.5.29.24', '2.5.29.29') for key, (critical, _value) in self._native.extensions.items())

    def toString(self):
        lines = ['Serial number: %x' % self._native.serial, 'Revocation date: ' + self.getRevocationDate().toString()]
        reason = self.getRevocationReason()
        if reason is not None:
            lines.append('Reason: ' + reason.name())
        return '\n'.join(lines)


def _oids(extensions, critical):
    if not extensions:
        return None
    return jcollections.HashSet(key for key, (flag, _value) in extensions.items() if flag == critical)


@java_class('java.security.cert.X509CRL')
class X509CRL(CRL, X509Extension):
    def __init__(self, *arguments):
        CRL.__init__(self, 'X.509')

    def equals(self, other):
        return isinstance(other, X509CRL) and java_security.MessageDigest.isEqual(self.getEncoded(), other.getEncoded())

    def hashCode(self):
        return _encoded_hash(self.getEncoded())

    def getIssuerX500Principal(self):
        return X500Principal(java_security._bytes(self.getIssuerDN().getEncoded()))

    def getRevokedCertificate(self, certificate):
        if isinstance(certificate, X509Certificate):
            principal = certificate.getIssuerX500Principal()
            if not principal.equals(self.getIssuerX500Principal()):
                return None
            serial = certificate.getSerialNumber()
        else:
            serial = certificate
        revoked = self.getRevokedCertificates()
        if revoked is None:
            return None
        for entry in jcollections._source_items(revoked):
            if entry.getSerialNumber().equals(serial):
                return entry
        return None


@java_class('com.android.org.conscrypt.OpenSSLX509CRL')
class OpenSSLX509CRL(X509CRL):
    def __init__(self, native):
        X509CRL.__init__(self)
        self._native = native

    def getEncoded(self):
        return java_security._array(self._native.encoded)

    def verify(self, key, *provider):
        name, _digest = x509.SIGNATURE_ALGORITHMS.get(self._native.signature_oid, (None, None))
        if name is None:
            raise java_security.NoSuchAlgorithmException('Unknown signature algorithm ' + self._native.signature_oid)
        signature = java_security.Signature.getInstance(name)
        if name == 'RSASSA-PSS':
            signature.setParameter(java_security._pss_from_der(self._native.signature_parameters))
        signature.initVerify(key)
        signature.update(java_security._array(self._native.tbs))
        if not signature.verify(java_security._array(self._native.signature)):
            raise java_security.SignatureException('Signature does not match.')

    def getVersion(self):
        return self._native.version

    def getIssuerDN(self):
        return X500Principal(self._native.issuer)

    def getIssuerX500Principal(self):
        return X500Principal(self._native.issuer)

    def getThisUpdate(self):
        return Date(self._native.this_update)

    def getNextUpdate(self):
        return None if self._native.next_update is None else Date(self._native.next_update)

    def getRevokedCertificates(self):
        if not self._native.revoked:
            return None
        return jcollections.HashSet(OpenSSLX509CRLEntry(entry, self._native.issuer) for entry in self._native.revoked)

    def getRevokedCertificate(self, certificate):
        if isinstance(certificate, X509Certificate):
            if not certificate.getIssuerX500Principal().equals(self.getIssuerX500Principal()):
                return None
            serial = java_security._int(certificate.getSerialNumber())
        else:
            serial = java_security._int(certificate)
        for entry in self._native.revoked:
            if entry.serial == serial:
                return OpenSSLX509CRLEntry(entry, self._native.issuer)
        return None

    def getTBSCertList(self):
        return java_security._array(self._native.tbs)

    def getSignature(self):
        return java_security._array(self._native.signature)

    def getSigAlgName(self):
        return x509.SIGNATURE_ALGORITHMS.get(self._native.signature_oid, (self._native.signature_oid, None))[0]

    def getSigAlgOID(self):
        return self._native.signature_oid

    def getSigAlgParams(self):
        parameters = self._native.signature_parameters
        return java_security._array(parameters) if parameters and parameters != asn1.null() else None

    def isRevoked(self, certificate):
        return isinstance(certificate, X509Certificate) and self.getRevokedCertificate(certificate) is not None

    def getExtensionValue(self, identifier):
        value = self._native.extension(str(identifier))
        return None if value is None else java_security._array(asn1.octet_string(value))

    def getCriticalExtensionOIDs(self):
        return _oids(self._native.extensions, True)

    def getNonCriticalExtensionOIDs(self):
        return _oids(self._native.extensions, False)

    def hasUnsupportedCriticalExtension(self):
        supported = ('2.5.29.20', '2.5.29.27', '2.5.29.28', '2.5.29.35', '2.5.29.46')
        return any(critical and key not in supported for key, (critical, _value) in self._native.extensions.items())

    def toString(self):
        lines = ['X.509 CRL v%d' % self._native.version, 'Signature Algorithm: ' + self.getSigAlgName(), 'Issuer: ' + self._native.issuer.display(),
                 'This Update: ' + self.getThisUpdate().toString()]
        if self._native.next_update is not None:
            lines.append('Next Update: ' + self.getNextUpdate().toString())
        for entry in self._native.revoked:
            lines.append(OpenSSLX509CRLEntry(entry, self._native.issuer).toString())
        return '\n'.join(lines)


def crls_from(data):
    try:
        if b'-----BEGIN' in data:
            return [OpenSSLX509CRL(x509.CRL(der)) for label, der in x509.pem_blocks(data.decode('ascii', 'replace')) if label in ('X509 CRL', 'CRL')]
        crls = []
        offset = 0
        while offset < len(data):
            element, end = asn1.decode_one(data, offset)
            parts = element.children()
            if len(parts) == 2 and parts[0].tag == asn1.OBJECT_IDENTIFIER and parts[0].oid() == '1.2.840.113549.1.7.2':
                for item in parts[1].children()[0].children():
                    if item.is_context(1):
                        crls.extend(OpenSSLX509CRL(x509.CRL(child.encoded)) for child in item.children())
            else:
                crls.append(OpenSSLX509CRL(x509.CRL(element.encoded)))
            offset = end
        return crls
    except (asn1.DecodeError, IndexError, ValueError) as error:
        raise CRLException('Unable to parse CRL: ' + str(error))


@java_interface('java.security.cert.CertSelector')
class CertSelector(Cloneable):
    pass


@java_interface('java.security.cert.CRLSelector')
class CRLSelector(Cloneable):
    pass


def _principal(value):
    if value is None:
        return None
    if isinstance(value, X500Principal):
        return value
    if isinstance(value, str):
        return X500Principal(value)
    return X500Principal(java_security._bytes(value))


def _key_identifier(certificate, identifier):
    value = certificate.getExtensionValue(identifier)
    if value is None:
        return None
    inner = asn1.decode(java_security._bytes(value)).octets()
    element = asn1.decode(inner)
    if identifier == '2.5.29.14':
        return element.octets()
    for child in element.children():
        if child.is_context(0):
            return child.content
    return None


@java_class('java.security.cert.X509CertSelector')
class X509CertSelector(CertSelector):
    def __init__(self):
        self._certificate = None
        self._serial = None
        self._issuer = None
        self._subject = None
        self._subject_key_id = None
        self._authority_key_id = None
        self._valid = None
        self._private_valid = None
        self._key_algorithm = None
        self._public_key = None
        self._key_usage = None
        self._extended_key_usage = None
        self._match_all = True
        self._alternative_names = None
        self._basic_constraints = -1
        self._policy = None
        self._path_to_names = None
        self._name_constraints = None

    def setCertificate(self, certificate):
        self._certificate = certificate

    def getCertificate(self):
        return self._certificate

    def setSerialNumber(self, serial):
        self._serial = serial

    def getSerialNumber(self):
        return self._serial

    def setIssuer(self, issuer):
        self._issuer = _principal(issuer)

    def getIssuer(self):
        return self._issuer

    def getIssuerAsString(self):
        return None if self._issuer is None else self._issuer.getName()

    def getIssuerAsBytes(self):
        return None if self._issuer is None else self._issuer.getEncoded()

    def setSubject(self, subject):
        self._subject = _principal(subject)

    def getSubject(self):
        return self._subject

    def getSubjectAsString(self):
        return None if self._subject is None else self._subject.getName()

    def getSubjectAsBytes(self):
        return None if self._subject is None else self._subject.getEncoded()

    def setSubjectKeyIdentifier(self, value):
        self._subject_key_id = None if value is None else asn1.decode(java_security._bytes(value)).octets()

    def getSubjectKeyIdentifier(self):
        return None if self._subject_key_id is None else java_security._array(asn1.octet_string(self._subject_key_id))

    def setAuthorityKeyIdentifier(self, value):
        if value is None:
            self._authority_key_id = None
            return
        element = asn1.decode(java_security._bytes(value))
        self._authority_key_id = next((child.content for child in element.children() if child.is_context(0)), None)
        self._authority_key_encoded = java_security._bytes(value)

    def getAuthorityKeyIdentifier(self):
        return None if self._authority_key_id is None else java_security._array(self._authority_key_encoded)

    def setCertificateValid(self, date):
        self._valid = None if date is None else Date(date.getTime())

    def getCertificateValid(self):
        return None if self._valid is None else Date(self._valid.getTime())

    def setPrivateKeyValid(self, date):
        self._private_valid = None if date is None else Date(date.getTime())

    def getPrivateKeyValid(self):
        return None if self._private_valid is None else Date(self._private_valid.getTime())

    def setSubjectPublicKeyAlgID(self, identifier):
        self._key_algorithm = None if identifier is None else str(identifier)

    def getSubjectPublicKeyAlgID(self):
        return self._key_algorithm

    def setSubjectPublicKey(self, key):
        if key is not None and not isinstance(key, java_security.Key):
            key = java_security.parse_public(java_security._bytes(key))
        self._public_key = key

    def getSubjectPublicKey(self):
        return self._public_key

    def setKeyUsage(self, usage):
        self._key_usage = None if usage is None else [bool(flag) for flag in usage]

    def getKeyUsage(self):
        return None if self._key_usage is None else jvm.array_type('boolean')(list(self._key_usage))

    def setExtendedKeyUsage(self, usages):
        self._extended_key_usage = None if usages is None or usages.isEmpty() else set(str(value) for value in jcollections._source_items(usages))

    def getExtendedKeyUsage(self):
        return None if self._extended_key_usage is None else jcollections.UnmodifiableSet(jcollections.HashSet(self._extended_key_usage))

    def setMatchAllSubjectAltNames(self, value):
        self._match_all = bool(value)

    def getMatchAllSubjectAltNames(self):
        return self._match_all

    def setSubjectAlternativeNames(self, names):
        if names is None:
            self._alternative_names = None
            return
        self._alternative_names = []
        for entry in jcollections._source_items(names):
            values = list(jcollections._source_items(entry))
            self._alternative_names.append((int(values[0]), values[1] if isinstance(values[1], str) else java_security._bytes(values[1])))

    def addSubjectAlternativeName(self, kind, name):
        if self._alternative_names is None:
            self._alternative_names = []
        self._alternative_names.append((int(kind), name if isinstance(name, str) else java_security._bytes(name)))

    def getSubjectAlternativeNames(self):
        if self._alternative_names is None:
            return None
        return jcollections.HashSet(jcollections.ArrayList([kind, value if isinstance(value, str) else java_security._array(value)])
                                    for kind, value in self._alternative_names)

    def setBasicConstraints(self, value):
        value = int(value)
        if value < -2:
            raise _exc('java.lang.IllegalArgumentException', 'basic constraints less than -2')
        self._basic_constraints = value

    def getBasicConstraints(self):
        return self._basic_constraints

    def setPolicy(self, policies):
        self._policy = None if policies is None else set(str(value) for value in jcollections._source_items(policies))

    def getPolicy(self):
        return None if self._policy is None else jcollections.UnmodifiableSet(jcollections.HashSet(self._policy))

    def setPathToNames(self, names):
        self._path_to_names = None if names is None else list(jcollections._source_items(names))

    def addPathToName(self, kind, name):
        if self._path_to_names is None:
            self._path_to_names = []
        self._path_to_names.append(jcollections.ArrayList([kind, name]))

    def getPathToNames(self):
        return None if self._path_to_names is None else jcollections.HashSet(self._path_to_names)

    def setNameConstraints(self, value):
        self._name_constraints = None if value is None else java_security._bytes(value)

    def getNameConstraints(self):
        return None if self._name_constraints is None else java_security._array(self._name_constraints)

    def match(self, certificate):
        if not isinstance(certificate, X509Certificate):
            return False
        if self._certificate is not None and not self._certificate.equals(certificate):
            return False
        if self._serial is not None and not self._serial.equals(certificate.getSerialNumber()):
            return False
        if self._issuer is not None and not self._issuer.equals(certificate.getIssuerX500Principal()):
            return False
        if self._subject is not None and not self._subject.equals(certificate.getSubjectX500Principal()):
            return False
        if self._subject_key_id is not None and _key_identifier(certificate, '2.5.29.14') != self._subject_key_id:
            return False
        if self._authority_key_id is not None and _key_identifier(certificate, '2.5.29.35') != self._authority_key_id:
            return False
        if self._valid is not None:
            try:
                certificate.checkValidity(self._valid)
            except java_security.CertificateException:
                return False
        if self._key_algorithm is not None:
            native = getattr(certificate, '_native', None)
            if native is None or native.key_oid != self._key_algorithm:
                return False
        if self._public_key is not None and not self._public_key.equals(certificate.getPublicKey()):
            return False
        if self._key_usage is not None:
            usage = certificate.getKeyUsage()
            if usage is not None:
                flags = list(usage)
                for index, required in enumerate(self._key_usage):
                    if required and (index >= len(flags) or not flags[index]):
                        return False
        if self._extended_key_usage is not None:
            usages = certificate.getExtendedKeyUsage()
            if usages is not None:
                present = set(jcollections._source_items(usages))
                if _ANY_EXTENDED_KEY_USAGE not in present and not self._extended_key_usage <= present:
                    return False
        if self._alternative_names is not None:
            names = certificate.getSubjectAlternativeNames()
            present = set()
            if names is not None:
                for entry in jcollections._source_items(names):
                    values = list(jcollections._source_items(entry))
                    present.add((int(values[0]), values[1] if isinstance(values[1], str) else java_security._bytes(values[1])))
            matches = [(kind, value) in present for kind, value in self._alternative_names]
            if (self._match_all and not all(matches)) or (not self._match_all and not any(matches)):
                return False
        if self._basic_constraints != -1:
            constraint = certificate.getBasicConstraints()
            if self._basic_constraints == -2:
                if constraint != -1:
                    return False
            elif constraint < self._basic_constraints:
                return False
        if self._policy is not None:
            policies = _certificate_policies(certificate)
            if policies is None:
                return False
            if self._policy and not (self._policy & policies):
                return False
        return True

    def clone(self):
        copy = X509CertSelector.__new__(X509CertSelector)
        copy.__dict__.update(self.__dict__)
        return copy

    def toString(self):
        lines = ['X509CertSelector: [']
        if self._certificate is not None:
            lines.append('  Certificate: ' + self._certificate.toString())
        if self._serial is not None:
            lines.append('  Serial Number: ' + self._serial.toString())
        if self._issuer is not None:
            lines.append('  Issuer: ' + self.getIssuerAsString())
        if self._subject is not None:
            lines.append('  Subject: ' + self.getSubjectAsString())
        lines.append('  matchAllSubjectAltNames flag: ' + ('true' if self._match_all else 'false'))
        lines.append(']')
        return '\n'.join(lines)


def _certificate_policies(certificate):
    value = certificate.getExtensionValue('2.5.29.32')
    if value is None:
        return None
    inner = asn1.decode(java_security._bytes(value)).octets()
    return set(child.children()[0].oid() for child in asn1.decode(inner).children())


@java_class('java.security.cert.X509CRLSelector')
class X509CRLSelector(CRLSelector):
    def __init__(self):
        self._issuers = None
        self._min = None
        self._max = None
        self._date = None
        self._certificate = None

    def setIssuers(self, issuers):
        self._issuers = None if issuers is None else [_principal(value) for value in jcollections._source_items(issuers)]

    def addIssuer(self, issuer):
        if self._issuers is None:
            self._issuers = []
        self._issuers.append(_principal(issuer))

    def addIssuerName(self, name):
        self.addIssuer(name)

    def getIssuers(self):
        return None if self._issuers is None else jcollections.UnmodifiableList(jcollections.ArrayList(self._issuers))

    def getIssuerNames(self):
        return None if self._issuers is None else jcollections.ArrayList(issuer.getName() for issuer in self._issuers)

    def setMinCRLNumber(self, value):
        self._min = value

    def getMinCRL(self):
        return self._min

    def setMaxCRLNumber(self, value):
        self._max = value

    def getMaxCRL(self):
        return self._max

    def setDateAndTime(self, date):
        self._date = None if date is None else Date(date.getTime())

    def getDateAndTime(self):
        return None if self._date is None else Date(self._date.getTime())

    def setCertificateChecking(self, certificate):
        self._certificate = certificate

    def getCertificateChecking(self):
        return self._certificate

    def match(self, crl):
        if not isinstance(crl, X509CRL):
            return False
        if self._issuers is not None and not any(issuer.equals(crl.getIssuerX500Principal()) for issuer in self._issuers):
            return False
        if self._min is not None or self._max is not None:
            value = crl.getExtensionValue('2.5.29.20')
            if value is None:
                return False
            number = asn1.decode(asn1.decode(java_security._bytes(value)).octets()).integer()
            if self._min is not None and number < java_security._int(self._min):
                return False
            if self._max is not None and number > java_security._int(self._max):
                return False
        if self._date is not None:
            moment = self._date.getTime()
            if crl.getThisUpdate().getTime() > moment:
                return False
            following = crl.getNextUpdate()
            if following is not None and following.getTime() < moment:
                return False
        return True

    def clone(self):
        copy = X509CRLSelector.__new__(X509CRLSelector)
        copy.__dict__.update(self.__dict__)
        return copy


@java_interface('java.security.cert.CertStoreParameters')
class CertStoreParameters(Cloneable):
    pass


@java_class('java.security.cert.CollectionCertStoreParameters')
class CollectionCertStoreParameters(CertStoreParameters):
    def __init__(self, *collection):
        if collection and collection[0] is None:
            raise _exc('java.lang.NullPointerException')
        self._collection = collection[0] if collection else jcollections.UnmodifiableSet(jcollections.HashSet())

    def getCollection(self):
        return self._collection

    def clone(self):
        return CollectionCertStoreParameters(self._collection)

    def toString(self):
        return 'CollectionCertStoreParameters: [\n  collection: %s\n]' % jcollections.jstr(self._collection)


@java_class('java.security.cert.LDAPCertStoreParameters')
class LDAPCertStoreParameters(CertStoreParameters):
    def __init__(self, server='localhost', port=389):
        if server is None:
            raise _exc('java.lang.NullPointerException')
        self._server = server
        self._port = int(port)

    def getServerName(self):
        return self._server

    def getPort(self):
        return self._port

    def clone(self):
        return LDAPCertStoreParameters(self._server, self._port)


class _CollectionStore(object):
    def __init__(self, parameters):
        if not isinstance(parameters, CollectionCertStoreParameters):
            raise InvalidAlgorithmParameterException('parameters must be CollectionCertStoreParameters')
        self.parameters = parameters

    def certificates(self, selector):
        return [item for item in jcollections._source_items(self.parameters.getCollection())
                if isinstance(item, java_security.Certificate) and (selector is None or selector.match(item))]

    def crls(self, selector):
        return [item for item in jcollections._source_items(self.parameters.getCollection())
                if isinstance(item, CRL) and (selector is None or selector.match(item))]


@java_class('java.security.cert.CertStore')
class CertStore(JavaObject):
    def __init__(self, engine, provider, kind, parameters):
        self._engine = engine
        self._provider = provider
        self._type = kind
        self._parameters = parameters

    @staticmethod
    def getInstance(kind, parameters, *provider):
        canonical, factory, owner = lookup_service('CertStore', kind, provider[0] if provider else None)
        return CertStore(factory(parameters), owner, canonical, parameters)

    @staticmethod
    def getDefaultType():
        from onegram.emulation.java_security import Security
        return Security.getProperty('certstore.type') or 'LDAP'

    def getType(self):
        return self._type

    def getProvider(self):
        return self._provider

    def getCertStoreParameters(self):
        return None if self._parameters is None else self._parameters.clone()

    def getCertificates(self, selector):
        return jcollections.ArrayList(self._engine.certificates(selector))

    def getCRLs(self, selector):
        return jcollections.ArrayList(self._engine.crls(selector))


register_service('CertStore', 'Collection', (), _CollectionStore, ('BC',))


@java_class('java.security.cert.TrustAnchor')
class TrustAnchor(JavaObject):
    def __init__(self, *arguments):
        if isinstance(arguments[0], X509Certificate):
            certificate = arguments[0]
            self._certificate = certificate
            self._principal = None
            self._key = None
            constraints = arguments[1] if len(arguments) > 1 else None
        else:
            name = arguments[0]
            key = arguments[1]
            if name is None or key is None:
                raise _exc('java.lang.NullPointerException')
            self._certificate = None
            self._principal = _principal(name)
            if isinstance(name, str) and not name:
                raise _exc('java.lang.IllegalArgumentException', 'Empty name')
            self._key = key
            constraints = arguments[2] if len(arguments) > 2 else None
        self._constraints = None if constraints is None else java_security._bytes(constraints)

    def getTrustedCert(self):
        return self._certificate

    def getCA(self):
        return self._principal

    def getCAName(self):
        return None if self._principal is None else self._principal.getName()

    def getCAPublicKey(self):
        return self._key

    def getNameConstraints(self):
        return None if self._constraints is None else java_security._array(self._constraints)

    def _subject(self):
        return self._certificate.getSubjectX500Principal() if self._certificate is not None else self._principal

    def _public_key(self):
        return self._certificate.getPublicKey() if self._certificate is not None else self._key

    def toString(self):
        if self._certificate is not None:
            return '[\n  Trusted CA cert: %s\n]' % self._certificate.toString()
        return '[\n  Trusted CA Public Key: %s\n  Trusted CA Issuer Name: %s\n]' % (self._key.toString(), self.getCAName())


@java_interface('java.security.cert.CertPathParameters')
class CertPathParameters(Cloneable):
    pass


def _anchors_from_keystore(store):
    anchors = []
    for alias in jcollections._source_items(store.aliases()):
        if store.isCertificateEntry(alias):
            certificate = store.getCertificate(alias)
            if isinstance(certificate, X509Certificate):
                anchors.append(TrustAnchor(certificate, None))
    return anchors


@java_class('java.security.cert.PKIXParameters')
class PKIXParameters(CertPathParameters):
    def __init__(self, source):
        if isinstance(source, java_security.KeyStore):
            anchors = _anchors_from_keystore(source)
            if not anchors:
                raise InvalidAlgorithmParameterException('the KeyStore must contain at least one trusted certificate entry')
            self.setTrustAnchors(jcollections.HashSet(anchors))
        else:
            self.setTrustAnchors(source)
        self._date = None
        self._checkers = []
        self._stores = []
        self._revocation = True
        self._explicit_policy = False
        self._policy_mapping_inhibited = False
        self._any_policy_inhibited = False
        self._qualifiers_rejected = True
        self._initial_policies = set()
        self._provider = None
        self._target = None

    def getTrustAnchors(self):
        return jcollections.UnmodifiableSet(jcollections.HashSet(self._anchors))

    def setTrustAnchors(self, anchors):
        if anchors is None:
            raise _exc('java.lang.NullPointerException', 'the trustAnchors parameters must be non-null')
        values = list(jcollections._source_items(anchors))
        if not values:
            raise InvalidAlgorithmParameterException('the trustAnchors parameter must be non-empty')
        for value in values:
            if not isinstance(value, TrustAnchor):
                raise _exc('java.lang.ClassCastException', 'all elements of set must be of type java.security.cert.TrustAnchor')
        self._anchors = values

    def getInitialPolicies(self):
        return jcollections.UnmodifiableSet(jcollections.HashSet(self._initial_policies))

    def setInitialPolicies(self, policies):
        self._initial_policies = set() if policies is None else set(str(value) for value in jcollections._source_items(policies))

    def setCertStores(self, stores):
        self._stores = [] if stores is None else list(jcollections._source_items(stores))

    def addCertStore(self, store):
        if store is not None:
            self._stores.append(store)

    def getCertStores(self):
        return jcollections.UnmodifiableList(jcollections.ArrayList(self._stores))

    def setRevocationEnabled(self, value):
        self._revocation = bool(value)

    def isRevocationEnabled(self):
        return self._revocation

    def setExplicitPolicyRequired(self, value):
        self._explicit_policy = bool(value)

    def isExplicitPolicyRequired(self):
        return self._explicit_policy

    def setPolicyMappingInhibited(self, value):
        self._policy_mapping_inhibited = bool(value)

    def isPolicyMappingInhibited(self):
        return self._policy_mapping_inhibited

    def setAnyPolicyInhibited(self, value):
        self._any_policy_inhibited = bool(value)

    def isAnyPolicyInhibited(self):
        return self._any_policy_inhibited

    def setPolicyQualifiersRejected(self, value):
        self._qualifiers_rejected = bool(value)

    def getPolicyQualifiersRejected(self):
        return self._qualifiers_rejected

    def getDate(self):
        return None if self._date is None else Date(self._date.getTime())

    def setDate(self, date):
        self._date = None if date is None else Date(date.getTime())

    def setCertPathCheckers(self, checkers):
        self._checkers = [] if checkers is None else [checker.clone() for checker in jcollections._source_items(checkers)]

    def getCertPathCheckers(self):
        return jcollections.ArrayList(checker.clone() for checker in self._checkers)

    def addCertPathChecker(self, checker):
        if checker is not None:
            self._checkers.append(checker.clone())

    def getSigProvider(self):
        return self._provider

    def setSigProvider(self, provider):
        self._provider = provider

    def getTargetCertConstraints(self):
        return None if self._target is None else self._target.clone()

    def setTargetCertConstraints(self, selector):
        self._target = None if selector is None else selector.clone()

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        copy._anchors = list(self._anchors)
        copy._checkers = [checker.clone() for checker in self._checkers]
        copy._stores = list(self._stores)
        return copy

    def toString(self):
        return '[\n  Trust Anchors: %s\n  Initial Policy OIDs: any\n  Validity Date: %s\n  Signature Provider: %s\n  Default Revocation Enabled: %s\n  Explicit Policy Required: %s\n  Policy Mapping Inhibited: %s\n  Any Policy Inhibited: %s\n  Policy Qualifiers Rejected: %s\n  Target Cert Constraints: %s\n  Certification Path Checkers: [%s]\n  CertStores: [%s]\n]' % (
            '[' + ', '.join(anchor.toString() for anchor in self._anchors) + ']', jcollections.jstr(self._date), jcollections.jstr(self._provider),
            _bool(self._revocation), _bool(self._explicit_policy), _bool(self._policy_mapping_inhibited), _bool(self._any_policy_inhibited),
            _bool(self._qualifiers_rejected), jcollections.jstr(self._target), ', '.join(checker.toString() for checker in self._checkers),
            ', '.join(store.toString() for store in self._stores))


def _bool(value):
    return 'true' if value else 'false'


@java_class('java.security.cert.PKIXBuilderParameters')
class PKIXBuilderParameters(PKIXParameters):
    def __init__(self, source, target):
        PKIXParameters.__init__(self, source)
        self.setTargetCertConstraints(target)
        self._max_length = 5

    def setMaxPathLength(self, length):
        length = int(length)
        if length < -1:
            raise InvalidAlgorithmParameterException('the maximum path length parameter can not be less than -1')
        self._max_length = length

    def getMaxPathLength(self):
        return self._max_length


@java_interface('java.security.cert.CertPathChecker')
class CertPathChecker(JavaObject):
    pass


@java_class('java.security.cert.PKIXCertPathChecker')
class PKIXCertPathChecker(CertPathChecker, Cloneable):
    def __init__(self, *arguments):
        pass

    def init(self, forward):
        raise _exc('java.lang.AbstractMethodError', 'java.security.cert.PKIXCertPathChecker.init')

    def isForwardCheckingSupported(self):
        raise _exc('java.lang.AbstractMethodError', 'java.security.cert.PKIXCertPathChecker.isForwardCheckingSupported')

    def getSupportedExtensions(self):
        raise _exc('java.lang.AbstractMethodError', 'java.security.cert.PKIXCertPathChecker.getSupportedExtensions')

    def check(self, certificate, *unresolved):
        if not unresolved:
            return self.check(certificate, jcollections.HashSet())
        raise _exc('java.lang.AbstractMethodError', 'java.security.cert.PKIXCertPathChecker.check')

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        return copy


@java_class('java.security.cert.PKIXRevocationChecker$Option')
class _RevocationOption(Enum):
    pass


define_enum(_RevocationOption, ('ONLY_END_ENTITY', 'PREFER_CRLS', 'NO_FALLBACK', 'SOFT_FAIL'))


@java_class('java.security.cert.PKIXRevocationChecker')
class PKIXRevocationChecker(PKIXCertPathChecker):
    Option = _RevocationOption

    def __init__(self, *arguments):
        self._responder = None
        self._responder_certificate = None
        self._request_extensions = jcollections.ArrayList()
        self._responses = jcollections.HashMap()
        self._options = set()
        self._soft_failures = []
        self._stores = []
        self._date = None

    def setOcspResponder(self, uri):
        self._responder = uri

    def getOcspResponder(self):
        return self._responder

    def setOcspResponderCert(self, certificate):
        self._responder_certificate = certificate

    def getOcspResponderCert(self):
        return self._responder_certificate

    def setOcspExtensions(self, extensions):
        self._request_extensions = jcollections.ArrayList() if extensions is None else jcollections.ArrayList(extensions)

    def getOcspExtensions(self):
        return jcollections.UnmodifiableList(self._request_extensions)

    def setOcspResponses(self, responses):
        self._responses = jcollections.HashMap() if responses is None else jcollections.HashMap(responses)

    def getOcspResponses(self):
        return jcollections.HashMap(self._responses)

    def setOptions(self, options):
        self._options = set() if options is None else set(jcollections._source_items(options))

    def getOptions(self):
        return jcollections.UnmodifiableSet(jcollections.HashSet(self._options))

    def getSoftFailExceptions(self):
        return jcollections.UnmodifiableList(jcollections.ArrayList(self._soft_failures))

    def init(self, forward):
        if forward:
            raise CertPathValidatorException('forward checking not supported')
        self._soft_failures = []

    def isForwardCheckingSupported(self):
        return False

    def getSupportedExtensions(self):
        return None

    def check(self, certificate, *unresolved):
        issuer = getattr(self, '_issuer', None)
        if issuer is None:
            return
        if _RevocationOption.ONLY_END_ENTITY in self._options and certificate.getBasicConstraints() != -1:
            return
        try:
            _check_revocation(certificate, issuer[0], issuer[1], self._stores, self._date)
        except CertPathValidatorException as error:
            if _RevocationOption.SOFT_FAIL in self._options and error.getReason() is _BasicReason.UNDETERMINED_REVOCATION_STATUS:
                self._soft_failures.append(error)
                return
            raise


jvm.register(PKIXRevocationChecker, 'sun.security.provider.certpath.RevocationChecker')


@java_interface('java.security.cert.CertPathValidatorResult')
class CertPathValidatorResult(Cloneable):
    pass


@java_interface('java.security.cert.PolicyNode')
class PolicyNode(JavaObject):
    pass


@java_class('java.security.cert.PolicyQualifierInfo')
class PolicyQualifierInfo(JavaObject):
    def __init__(self, encoded):
        data = java_security._bytes(encoded)
        parts = asn1.decode(data).children()
        self._encoded = data
        self._identifier = parts[0].oid()
        self._qualifier = parts[1].encoded if len(parts) > 1 else None

    def getPolicyQualifierId(self):
        return self._identifier

    def getEncoded(self):
        return java_security._array(self._encoded)

    def getPolicyQualifier(self):
        return None if self._qualifier is None else java_security._array(self._qualifier)

    def toString(self):
        return 'PolicyQualifierInfo: [\n  qualifierID: %s\n  qualifier: %s\n]' % (self._identifier, 'null' if self._qualifier is None else self._qualifier.hex())


@java_class('java.security.cert.PKIXCertPathValidatorResult')
class PKIXCertPathValidatorResult(CertPathValidatorResult):
    def __init__(self, anchor, policy_tree, key):
        if anchor is None:
            raise _exc('java.lang.NullPointerException', 'trustAnchor must be non-null')
        if key is None:
            raise _exc('java.lang.NullPointerException', 'subjectPublicKey must be non-null')
        self._anchor = anchor
        self._policy = policy_tree
        self._key = key

    def getTrustAnchor(self):
        return self._anchor

    def getPolicyTree(self):
        return self._policy

    def getPublicKey(self):
        return self._key

    def clone(self):
        return type(self)(*self._result_arguments())

    def _result_arguments(self):
        return (self._anchor, self._policy, self._key)

    def toString(self):
        return 'PKIXCertPathValidatorResult: [\n  Trust Anchor: %s\n  Policy Tree: %s\n  Subject Public Key: %s\n]' % (
            self._anchor.toString(), jcollections.jstr(self._policy), self._key.toString())


@java_interface('java.security.cert.CertPathBuilderResult')
class CertPathBuilderResult(Cloneable):
    pass


@java_class('java.security.cert.PKIXCertPathBuilderResult')
class PKIXCertPathBuilderResult(PKIXCertPathValidatorResult, CertPathBuilderResult):
    def __init__(self, path, anchor, policy_tree, key):
        PKIXCertPathValidatorResult.__init__(self, anchor, policy_tree, key)
        if path is None:
            raise _exc('java.lang.NullPointerException', 'certPath must be non-null')
        self._path = path

    def getCertPath(self):
        return self._path

    def _result_arguments(self):
        return (self._path, self._anchor, self._policy, self._key)


def _general_names(data):
    names = []
    for element in asn1.decode(data).children():
        names.append(element)
    return names


class _NameConstraints(object):
    def __init__(self, encoded):
        self.permitted = None
        self.excluded = []
        for part in asn1.decode(encoded).children():
            subtrees = [subtree.children()[0] for subtree in part.children()]
            if part.is_context(0):
                self.permitted = subtrees
            elif part.is_context(1):
                self.excluded = subtrees

    def merge(self, other):
        merged = _NameConstraints.__new__(_NameConstraints)
        if self.permitted is None:
            merged.permitted = other.permitted
        elif other.permitted is None:
            merged.permitted = self.permitted
        else:
            merged.permitted = self.permitted + [('and', other.permitted)]
        merged.excluded = self.excluded + other.excluded
        return merged


def _dns_within(name, base):
    name = name.lower().rstrip('.')
    base = base.lower().rstrip('.')
    if not base:
        return True
    if base.startswith('.'):
        return name.endswith(base)
    return name == base or name.endswith('.' + base)


def _email_within(name, base):
    name = name.lower()
    base = base.lower()
    if '@' in base:
        return name == base
    domain = name.rpartition('@')[2]
    if base.startswith('.'):
        return domain.endswith(base)
    return domain == base


def _ip_within(address, base):
    if len(base) not in (8, 32) or len(address) * 2 != len(base):
        return False
    size = len(address)
    network, mask = base[:size], base[size:]
    return all((address[index] & mask[index]) == (network[index] & mask[index]) for index in range(size))


def _dn_within(name, base):
    return len(base.rdns) <= len(name.rdns) and [sorted((oid, value.encoded) for oid, value in rdn) for rdn in name.rdns[:len(base.rdns)]] == \
        [sorted((oid, value.encoded) for oid, value in rdn) for rdn in base.rdns]


def _subtree_match(kind, value, subtree):
    if subtree.number != kind:
        return None
    if kind == 2:
        return _dns_within(value, subtree.content.decode('ascii', 'replace'))
    if kind == 1:
        return _email_within(value, subtree.content.decode('ascii', 'replace'))
    if kind == 7:
        return _ip_within(value, subtree.content)
    if kind == 4:
        return _dn_within(value, x509.Name(subtree.children()[0]))
    return None


def _certificate_names(certificate):
    native = certificate._native
    names = [(4, native.subject)] if native.subject.rdns else []
    for oid, value in (attribute for rdn in native.subject.rdns for attribute in rdn):
        if oid == '1.2.840.113549.1.9.1':
            names.append((1, value.text()))
    alternative = native.extension('2.5.29.17')
    if alternative is not None:
        for element in asn1.decode(alternative).children():
            if element.number in (1, 2):
                names.append((element.number, element.content.decode('ascii', 'replace')))
            elif element.number == 7:
                names.append((7, element.content))
            elif element.number == 4:
                names.append((4, x509.Name(element.children()[0])))
    return names


def _permitted(constraints, kind, value):
    if constraints.permitted is None:
        return True
    relevant = [subtree for subtree in constraints.permitted if not isinstance(subtree, tuple) and subtree.number == kind]
    if relevant and not any(_subtree_match(kind, value, subtree) for subtree in relevant):
        return False
    for subtree in constraints.permitted:
        if isinstance(subtree, tuple):
            nested = _NameConstraints.__new__(_NameConstraints)
            nested.permitted = subtree[1]
            nested.excluded = []
            if not _permitted(nested, kind, value):
                return False
    return True


def _check_name_constraints(constraints, certificate, index, path):
    for kind, value in _certificate_names(certificate):
        if any(_subtree_match(kind, value, subtree) for subtree in constraints.excluded):
            raise CertPathValidatorException('name constraints check failed', None, path, index, PKIXReason.INVALID_NAME)
        if not _permitted(constraints, kind, value):
            raise CertPathValidatorException('name constraints check failed', None, path, index, PKIXReason.INVALID_NAME)


def _self_issued(certificate):
    return certificate.getSubjectX500Principal().equals(certificate.getIssuerX500Principal())


def _crls_for(certificate, issuer_name, stores):
    selector = X509CRLSelector()
    selector.addIssuer(issuer_name)
    found = []
    for store in stores:
        try:
            found.extend(jcollections._source_items(store.getCRLs(selector)))
        except CertStoreException:
            continue
    return found


def _check_revocation(certificate, issuer_name, issuer_key, stores, date):
    moment = date.getTime() if date is not None else _now_millis()
    usable = False
    for crl in _crls_for(certificate, issuer_name, stores):
        try:
            crl.verify(issuer_key)
        except GeneralSecurityException:
            continue
        following = crl.getNextUpdate()
        if crl.getThisUpdate().getTime() > moment or (following is not None and following.getTime() < moment):
            continue
        usable = True
        entry = crl.getRevokedCertificate(certificate)
        if entry is not None and entry.getRevocationDate().getTime() <= moment:
            reason = entry.getRevocationReason() or CRLReason.UNSPECIFIED
            if reason is CRLReason.REMOVE_FROM_CRL:
                continue
            raise CertPathValidatorException('Certificate has been revoked, reason: %s, revocation date: %s, authority: %s, extension OIDs: []' % (
                reason.name(), entry.getRevocationDate().toString(), issuer_name.toString()), None, None, -1, _BasicReason.REVOKED)
    if not usable:
        raise CertPathValidatorException('Could not determine revocation status', None, None, -1, _BasicReason.UNDETERMINED_REVOCATION_STATUS)


def _relocate(error, path, index):
    if error.getCertPath() is path:
        return error
    relocated = CertPathValidatorException(error.getMessage(), error.getCause(), path, index, error.getReason())
    return relocated


def validate(path, anchors, date=None, revocation=False, stores=(), checkers=(), max_length=-1, target=None, initial_constraints=None):
    certificates = list(jcollections._source_items(path.getCertificates()))
    if target is not None and certificates and not target.match(certificates[0]):
        raise CertPathValidatorException('Path does not satisfy target constraints')
    if not certificates:
        raise CertPathValidatorException('Path is empty')
    last = certificates[-1]
    failure = None
    for anchor in anchors:
        subject = anchor._subject()
        if not subject.equals(last.getIssuerX500Principal()):
            if anchor._certificate is None or not anchor._certificate.equals(last):
                continue
        try:
            key = _validate_with_anchor(path, certificates, anchor, date, revocation, stores, checkers, max_length)
            return PKIXCertPathValidatorResult(anchor, None, key)
        except CertPathValidatorException as error:
            failure = error
            if error.getReason() not in (_BasicReason.INVALID_SIGNATURE, PKIXReason.NAME_CHAINING):
                raise
    if failure is not None:
        raise failure
    raise CertPathValidatorException('Path does not chain with any of the trust anchors', None, None, -1, PKIXReason.NO_TRUST_ANCHOR)


def _validate_with_anchor(path, certificates, anchor, date, revocation, stores, checkers, max_length):
    moment = Date(date.getTime()) if date is not None else Date(_now_millis())
    working_key = anchor._public_key()
    working_name = anchor._subject()
    count = len(certificates)
    remaining_length = count if max_length < 0 else max_length
    constraints = None if anchor._constraints is None else _NameConstraints(anchor._constraints)
    for checker in checkers:
        checker.init(False)
        if isinstance(checker, PKIXRevocationChecker):
            checker._stores = list(stores) + list(checker._stores)
            checker._date = date
    for position in range(count):
        index = count - 1 - position
        certificate = certificates[index]
        last = index == 0
        try:
            certificate.verify(working_key)
        except GeneralSecurityException as error:
            raise CertPathValidatorException('signature check failed', error, path, index, _BasicReason.INVALID_SIGNATURE)
        try:
            certificate.checkValidity(moment)
        except java_security.CertificateExpiredException as error:
            raise CertPathValidatorException('validity check failed', error, path, index, _BasicReason.EXPIRED)
        except java_security.CertificateNotYetValidException as error:
            raise CertPathValidatorException('validity check failed', error, path, index, _BasicReason.NOT_YET_VALID)
        if not certificate.getIssuerX500Principal().equals(working_name):
            raise CertPathValidatorException('subject/issuer name chaining check failed', None, path, index, PKIXReason.NAME_CHAINING)
        if constraints is not None and not (_self_issued(certificate) and not last):
            _check_name_constraints(constraints, certificate, index, path)
        if revocation:
            try:
                _check_revocation(certificate, working_name, working_key, stores, date)
            except CertPathValidatorException as error:
                raise _relocate(error, path, index)
        unresolved = {key for key, (critical, _value) in certificate._native.extensions.items() if critical}
        for checker in checkers:
            if isinstance(checker, PKIXRevocationChecker):
                checker._issuer = (working_name, working_key)
            pending = jcollections.HashSet(unresolved)
            try:
                checker.check(certificate, pending)
            except CertPathValidatorException as error:
                raise _relocate(error, path, index)
            unresolved = set(jcollections._source_items(pending))
        unresolved -= _HANDLED_EXTENSIONS
        if unresolved:
            raise CertPathValidatorException('Unrecognized critical extension(s)', None, path, index, PKIXReason.UNRECOGNIZED_CRIT_EXT)
        if not last:
            constraint = certificate.getBasicConstraints()
            if constraint == -1:
                raise CertPathValidatorException('basic constraints check failed: this is not a CA certificate', None, path, index, PKIXReason.NOT_CA_CERT)
            if not _self_issued(certificate):
                if remaining_length <= 0:
                    raise CertPathValidatorException('basic constraints check failed: pathLenConstraint violated - this cert must be the last cert in the certification path',
                                                     None, path, index, PKIXReason.PATH_TOO_LONG)
                remaining_length -= 1
            if constraint < remaining_length:
                remaining_length = constraint
            usage = certificate.getKeyUsage()
            if usage is not None and (len(usage) < 6 or not usage[5]):
                raise CertPathValidatorException('CA key usage check failed: keyCertSign bit is not set', None, path, index, PKIXReason.INVALID_KEY_USAGE)
            encoded = certificate._native.extension('2.5.29.30')
            if encoded is not None:
                current = _NameConstraints(encoded)
                constraints = current if constraints is None else constraints.merge(current)
            working_key = certificate.getPublicKey()
            working_name = certificate.getSubjectX500Principal()
    return certificates[0].getPublicKey()


class _PKIXValidator(object):
    def validate(self, path, parameters):
        if not isinstance(parameters, PKIXParameters):
            raise InvalidAlgorithmParameterException('inappropriate params, must be an instance of PKIXParameters')
        if path.getType() not in ('X.509', 'X509'):
            raise InvalidAlgorithmParameterException('inappropriate CertPath type specified, must be X.509 or X509')
        checkers = parameters._checkers
        revocation = parameters._revocation and not any(isinstance(checker, PKIXRevocationChecker) for checker in checkers)
        max_length = parameters.getMaxPathLength() if isinstance(parameters, PKIXBuilderParameters) else -1
        return validate(path, parameters._anchors, parameters._date, revocation, parameters._stores, checkers, max_length, parameters._target)

    def revocation_checker(self):
        return PKIXRevocationChecker()


@java_class('java.security.cert.CertPathValidator')
class CertPathValidator(JavaObject):
    def __init__(self, engine, provider, algorithm):
        self._engine = engine
        self._provider = provider
        self._algorithm = algorithm

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, factory, owner = lookup_service('CertPathValidator', algorithm, provider[0] if provider else None)
        return CertPathValidator(factory(), owner, canonical)

    @staticmethod
    def getDefaultType():
        from onegram.emulation.java_security import Security
        return Security.getProperty('certpathvalidator.type') or 'PKIX'

    def getAlgorithm(self):
        return self._algorithm

    def getProvider(self):
        return self._provider

    def validate(self, path, parameters):
        return self._engine.validate(path, parameters)

    def getRevocationChecker(self):
        return self._engine.revocation_checker()


class _PKIXBuilder(object):
    def build(self, parameters):
        if not isinstance(parameters, PKIXBuilderParameters):
            raise InvalidAlgorithmParameterException('inappropriate parameter type, must be an instance of PKIXBuilderParameters')
        target = parameters._target
        if not isinstance(target, X509CertSelector):
            raise InvalidAlgorithmParameterException('the targetCertConstraints parameter must be an X509CertSelector')
        pool = []
        for store in parameters._stores:
            pool.extend(item for item in store.getCertificates(None) if isinstance(item, X509Certificate))
        targets = [certificate for certificate in pool if target.match(certificate)]
        if target.getCertificate() is not None and target.getCertificate() not in targets:
            targets.insert(0, target.getCertificate())
        last_error = None
        limit = parameters.getMaxPathLength()
        for leaf in targets:
            for chain in _chains(leaf, pool, parameters._anchors, limit):
                path = CertPath('X.509', chain)
                try:
                    revocation = parameters._revocation and not any(isinstance(checker, PKIXRevocationChecker) for checker in parameters._checkers)
                    result = validate(path, parameters._anchors, parameters._date, revocation, parameters._stores, parameters._checkers, limit)
                except CertPathValidatorException as error:
                    last_error = error
                    continue
                return PKIXCertPathBuilderResult(path, result.getTrustAnchor(), result.getPolicyTree(), result.getPublicKey())
        if last_error is not None:
            raise CertPathBuilderException('unable to find valid certification path to requested target', last_error)
        raise CertPathBuilderException('unable to find valid certification path to requested target')

    def revocation_checker(self):
        return PKIXRevocationChecker()


def _chains(leaf, pool, anchors, limit):
    results = []

    def extend(chain):
        current = chain[-1]
        issuer = current.getIssuerX500Principal()
        if any(anchor._subject().equals(issuer) for anchor in anchors):
            results.append(list(chain))
        if limit != -1 and len(chain) > limit + 1:
            return
        for candidate in pool:
            if candidate in chain or not candidate.getSubjectX500Principal().equals(issuer) or _self_issued(candidate):
                continue
            chain.append(candidate)
            extend(chain)
            chain.pop()

    extend([leaf])
    return results


@java_class('java.security.cert.CertPathBuilder')
class CertPathBuilder(JavaObject):
    def __init__(self, engine, provider, algorithm):
        self._engine = engine
        self._provider = provider
        self._algorithm = algorithm

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, factory, owner = lookup_service('CertPathBuilder', algorithm, provider[0] if provider else None)
        return CertPathBuilder(factory(), owner, canonical)

    @staticmethod
    def getDefaultType():
        from onegram.emulation.java_security import Security
        return Security.getProperty('certpathbuilder.type') or 'PKIX'

    def getAlgorithm(self):
        return self._algorithm

    def getProvider(self):
        return self._provider

    def build(self, parameters):
        return self._engine.build(parameters)

    def getRevocationChecker(self):
        return self._engine.revocation_checker()


register_service('CertPathValidator', 'PKIX', (), _PKIXValidator, ('CertPathProvider',))
register_service('CertPathBuilder', 'PKIX', (), _PKIXBuilder, ('CertPathProvider',))


class TrustedCertificateIndex(object):
    def __init__(self, certificates=()):
        self._lock = threading.Lock()
        self._by_subject = {}
        for certificate in certificates:
            self.add(certificate)

    def add(self, certificate):
        anchor = certificate if isinstance(certificate, TrustAnchor) else TrustAnchor(certificate, None)
        key = anchor._subject().getName('CANONICAL')
        with self._lock:
            self._by_subject.setdefault(key, []).append(anchor)
        return anchor

    def anchors(self):
        with self._lock:
            return [anchor for values in self._by_subject.values() for anchor in values]

    def find_by_subject(self, principal):
        with self._lock:
            return list(self._by_subject.get(principal.getName('CANONICAL'), ()))

    def find_issuers(self, certificate):
        issuers = []
        for anchor in self.find_by_subject(certificate.getIssuerX500Principal()):
            try:
                certificate.verify(anchor._public_key())
            except GeneralSecurityException:
                continue
            issuers.append(anchor)
        return issuers

    def find_exact(self, certificate):
        for anchor in self.find_by_subject(certificate.getSubjectX500Principal()):
            trusted = anchor.getTrustedCert()
            if trusted is not None and trusted.equals(certificate):
                return anchor
            if trusted is None and anchor._public_key().equals(certificate.getPublicKey()):
                return anchor
        return None


def check_extended_key_usage(leaf, client):
    usages = leaf.getExtendedKeyUsage()
    if usages is None:
        return
    values = set(jcollections._source_items(usages))
    wanted = _CLIENT_AUTH if client else _SERVER_AUTH
    if wanted in values or _ANY_EXTENDED_KEY_USAGE in values or (not client and (_NETSCAPE_SGC in values or _MICROSOFT_SGC in values)):
        return
    raise CertPathValidatorException('End-entity certificate does not have a valid extendedKeyUsage.')


_WEAK_SIGNATURES = frozenset(('1.2.840.113549.1.1.2', '1.2.840.113549.1.1.3', '1.2.840.113549.1.1.4', '1.2.840.113549.1.1.5',
                              '1.2.840.10040.4.3', '1.2.840.10045.4.1'))


def check_chain_strength(chain):
    for certificate in chain:
        key = certificate.getPublicKey()
        algorithm = key.getAlgorithm()
        if algorithm == 'RSA' and key.getModulus().bitLength() < 1024:
            raise java_security.CertificateException('RSA modulus is < 1024 bits')
        if algorithm == 'EC' and key.getParams().getCurve().getField().getFieldSize() < 160:
            raise java_security.CertificateException('EC key field size is < 160 bits')
        if certificate.getSigAlgOID() in _WEAK_SIGNATURES:
            raise java_security.CertificateException('Signature uses an insecure hash function: ' + certificate.getSigAlgOID())

