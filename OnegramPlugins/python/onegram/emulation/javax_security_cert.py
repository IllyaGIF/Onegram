from onegram import jcollections, jvm
from onegram.emulation import java_io, java_lang, java_security
from onegram.jvm import JavaObject, java_class


def _exception(name, base):
    return jvm.register(type(name.rsplit('.', 1)[-1], (base,), {'java_name': name, '__module__': __name__}), name)


CertificateException = _exception('javax.security.cert.CertificateException', java_lang.Exception)
CertificateEncodingException = _exception('javax.security.cert.CertificateEncodingException', CertificateException)
CertificateExpiredException = _exception('javax.security.cert.CertificateExpiredException', CertificateException)
CertificateNotYetValidException = _exception('javax.security.cert.CertificateNotYetValidException', CertificateException)
CertificateParsingException = _exception('javax.security.cert.CertificateParsingException', CertificateException)


@java_class('javax.security.cert.Certificate')
class Certificate(JavaObject):
    def __init__(self, *arguments):
        pass

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, Certificate):
            return False
        try:
            return java_security._bytes(self.getEncoded()) == java_security._bytes(other.getEncoded())
        except CertificateException:
            return False

    def hashCode(self):
        try:
            encoded = java_security._bytes(self.getEncoded())
        except CertificateException:
            return 0
        value = 0
        for index in range(1, len(encoded)):
            byte = encoded[index]
            value = jcollections._int32(value + (byte - 256 if byte > 127 else byte) * index)
        return value


@java_class('javax.security.cert.X509Certificate')
class X509Certificate(Certificate):
    @staticmethod
    def getInstance(source):
        if source is None:
            raise CertificateException('Could not parse certificate: java.lang.NullPointerException')
        data = source.read_python() if isinstance(source, java_io.InputStream) else java_security._bytes(source)
        try:
            return _WrappedCertificate(java_security.certificate_from_der(data) if b'-----BEGIN' not in data else
                                       java_security.CertificateFactory.getInstance('X.509').generateCertificate(java_io.ByteArrayInputStream(data)))
        except java_security.CertificateException as error:
            raise CertificateException(error.getMessage())


@java_class('com.android.org.conscrypt.X509CertificateWrapper')
class _WrappedCertificate(X509Certificate):
    def __init__(self, certificate):
        self._certificate = certificate

    def getEncoded(self):
        try:
            return self._certificate.getEncoded()
        except java_security.CertificateEncodingException as error:
            raise CertificateEncodingException(error.getMessage())

    def verify(self, key, *provider):
        try:
            self._certificate.verify(key, *provider)
        except java_security.CertificateException as error:
            raise CertificateException(error.getMessage())

    def toString(self):
        return self._certificate.toString()

    def getPublicKey(self):
        return self._certificate.getPublicKey()

    def checkValidity(self, *date):
        try:
            self._certificate.checkValidity(*date)
        except java_security.CertificateNotYetValidException as error:
            raise CertificateNotYetValidException(error.getMessage())
        except java_security.CertificateExpiredException as error:
            raise CertificateExpiredException(error.getMessage())

    def getVersion(self):
        return self._certificate.getVersion() - 1

    def getSerialNumber(self):
        return self._certificate.getSerialNumber()

    def getIssuerDN(self):
        return self._certificate.getIssuerDN()

    def getSubjectDN(self):
        return self._certificate.getSubjectDN()

    def getNotBefore(self):
        return self._certificate.getNotBefore()

    def getNotAfter(self):
        return self._certificate.getNotAfter()

    def getSigAlgName(self):
        return self._certificate.getSigAlgName()

    def getSigAlgOID(self):
        return self._certificate.getSigAlgOID()

    def getSigAlgParams(self):
        return self._certificate.getSigAlgParams()


def wrap_chain(certificates):
    return jvm.array_type(X509Certificate)([_WrappedCertificate(certificate) for certificate in certificates])
