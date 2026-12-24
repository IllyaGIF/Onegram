from onegram.crypto import asn1, x509

DATA = '1.2.840.113549.1.7.1'
SIGNED_DATA = '1.2.840.113549.1.7.2'
TIMESTAMP_TOKEN_INFO = '1.2.840.113549.1.9.16.1.4'
CONTENT_TYPE = '1.2.840.113549.1.9.3'
MESSAGE_DIGEST = '1.2.840.113549.1.9.4'
SIGNATURE_TIMESTAMP_TOKEN = '1.2.840.113549.1.9.16.2.14'


def octets(element):
    if element.tag == asn1.OCTET_STRING:
        return element.content
    if element.tag == asn1.OCTET_STRING | 0x20:
        return b''.join(octets(child) for child in element.children())
    raise asn1.DecodeError('expected OCTET STRING, found tag 0x%02x' % element.tag)


def algorithm(element):
    if element.tag != asn1.SEQUENCE:
        raise asn1.DecodeError('expected AlgorithmIdentifier')
    parts = element.children()
    if not parts:
        raise asn1.DecodeError('empty AlgorithmIdentifier')
    return parts[0].oid(), parts[1].encoded if len(parts) > 1 else None


def attributes(element):
    values = {}
    for attribute in element.children():
        parts = attribute.children()
        if len(parts) != 2 or parts[1].tag != asn1.SET:
            raise asn1.DecodeError('invalid PKCS9 attribute')
        identifier = parts[0].oid()
        if identifier in values:
            raise asn1.DecodeError('Duplicate PKCS9 attribute: ' + identifier)
        values[identifier] = parts[1].children()
    return values


class ContentInfo(object):
    def __init__(self, element):
        if element.tag != asn1.SEQUENCE:
            raise asn1.DecodeError('ContentInfo must be a SEQUENCE')
        parts = element.children()
        if not parts:
            raise asn1.DecodeError('empty ContentInfo')
        self.content_type = parts[0].oid()
        self.content = None
        if len(parts) > 1:
            tagged = parts[1]
            if not tagged.is_context(0) or not tagged.constructed:
                raise asn1.DecodeError('ContentInfo content must be [0] EXPLICIT')
            inner = tagged.children()
            if len(inner) != 1:
                raise asn1.DecodeError('ContentInfo content must hold one value')
            self.content = inner[0]

    def data(self):
        if self.content_type not in (DATA, TIMESTAMP_TOKEN_INFO):
            raise asn1.DecodeError('content type is not DATA: ' + self.content_type)
        return None if self.content is None else octets(self.content)


class SignerInfo(object):
    def __init__(self, element):
        parts = element.children()
        if len(parts) < 5:
            raise asn1.DecodeError('SignerInfo is too short')
        self.version = parts[0].integer()
        if parts[1].tag != asn1.SEQUENCE:
            raise asn1.DecodeError('IssuerAndSerialNumber expected')
        identifier = parts[1].children()
        if len(identifier) != 2:
            raise asn1.DecodeError('Invalid length for IssuerAndSerialNumber')
        self.issuer = x509.Name(identifier[0])
        self.serial = identifier[1].integer()
        self.digest_algorithm = algorithm(parts[2])
        index = 3
        self.authenticated = None
        self.authenticated_attributes = {}
        if parts[index].is_context(0):
            self.authenticated = bytes((asn1.SET,)) + parts[index].encoded[1:]
            self.authenticated_attributes = attributes(parts[index])
            index += 1
        self.encryption_algorithm = algorithm(parts[index])
        self.encrypted_digest = parts[index + 1].octets()
        index += 2
        self.unauthenticated_attributes = {}
        if index < len(parts) and parts[index].is_context(1):
            self.unauthenticated_attributes = attributes(parts[index])
            index += 1
        if index != len(parts):
            raise asn1.DecodeError('extra data at the end')

    def attribute(self, identifier):
        values = self.authenticated_attributes.get(identifier)
        return values[0] if values else None


class SignedData(object):
    def __init__(self, data):
        root, _end = asn1.decode_one(data, 0)
        info = ContentInfo(root)
        if info.content_type != SIGNED_DATA:
            raise asn1.DecodeError('content type ' + info.content_type + ' not supported.')
        if info.content is None or info.content.tag != asn1.SEQUENCE:
            raise asn1.DecodeError('SignedData must be a SEQUENCE')
        parts = info.content.children()
        if len(parts) < 4:
            raise asn1.DecodeError('SignedData is too short')
        self.version = parts[0].integer()
        self.digest_algorithms = [algorithm(item) for item in parts[1].children()]
        self.content_info = ContentInfo(parts[2])
        index = 3
        self.certificates = []
        if parts[index].is_context(0):
            self.certificates = [child.encoded for child in parts[index].children()]
            index += 1
        self.crls = []
        if index < len(parts) and parts[index].is_context(1):
            self.crls = [child.encoded for child in parts[index].children()]
            index += 1
        if index != len(parts) - 1 or parts[index].tag != asn1.SET:
            raise asn1.DecodeError('SignerInfos expected')
        self.signers = [SignerInfo(child) for child in parts[index].children()]


class TimestampToken(object):
    def __init__(self, data):
        root = asn1.decode(data)
        if root.tag != asn1.SEQUENCE:
            raise asn1.DecodeError('Bad encoding for timestamp token info')
        parts = root.children()
        if len(parts) < 5:
            raise asn1.DecodeError('Bad encoding for timestamp token info')
        self.version = parts[0].integer()
        self.policy = parts[1].oid()
        imprint = parts[2].children()
        if len(imprint) != 2:
            raise asn1.DecodeError('Bad encoding for message imprint')
        self.hash_algorithm = algorithm(imprint[0])
        self.hashed_message = imprint[1].octets()
        self.serial = parts[3].integer()
        if parts[4].tag != asn1.GENERALIZED_TIME:
            raise asn1.DecodeError('expected GeneralizedTime')
        self.generation_time = parts[4].time()
        self.nonce = None
        for part in parts[5:]:
            if part.tag == asn1.INTEGER:
                self.nonce = part.integer()
