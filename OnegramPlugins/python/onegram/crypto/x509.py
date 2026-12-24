import base64
import ipaddress

from onegram.crypto import asn1

ATTRIBUTE_NAMES = {
    '2.5.4.3': 'CN',
    '2.5.4.4': 'SURNAME',
    '2.5.4.5': 'SERIALNUMBER',
    '2.5.4.6': 'C',
    '2.5.4.7': 'L',
    '2.5.4.8': 'ST',
    '2.5.4.9': 'STREET',
    '2.5.4.10': 'O',
    '2.5.4.11': 'OU',
    '2.5.4.12': 'T',
    '2.5.4.42': 'GIVENNAME',
    '2.5.4.43': 'INITIALS',
    '2.5.4.44': 'GENERATION',
    '2.5.4.46': 'DNQUALIFIER',
    '0.9.2342.19200300.100.1.1': 'UID',
    '0.9.2342.19200300.100.1.25': 'DC',
    '1.2.840.113549.1.9.1': 'EMAILADDRESS',
}
RFC2253_KEYWORDS = ('CN', 'C', 'L', 'ST', 'O', 'OU', 'STREET', 'DC', 'UID')
RFC1779_KEYWORDS = ('CN', 'C', 'L', 'ST', 'O', 'OU', 'STREET')
SIGNATURE_ALGORITHMS = {
    '1.2.840.113549.1.1.2': ('MD2withRSA', None),
    '1.2.840.113549.1.1.4': ('MD5withRSA', 'md5'),
    '1.2.840.113549.1.1.5': ('SHA1withRSA', 'sha1'),
    '1.2.840.113549.1.1.14': ('SHA224withRSA', 'sha224'),
    '1.2.840.113549.1.1.11': ('SHA256withRSA', 'sha256'),
    '1.2.840.113549.1.1.12': ('SHA384withRSA', 'sha384'),
    '1.2.840.113549.1.1.13': ('SHA512withRSA', 'sha512'),
    '1.2.840.113549.1.1.10': ('RSASSA-PSS', None),
    '1.2.840.10045.4.1': ('SHA1withECDSA', 'sha1'),
    '1.2.840.10045.4.3.1': ('SHA224withECDSA', 'sha224'),
    '1.2.840.10045.4.3.2': ('SHA256withECDSA', 'sha256'),
    '1.2.840.10045.4.3.3': ('SHA384withECDSA', 'sha384'),
    '1.2.840.10045.4.3.4': ('SHA512withECDSA', 'sha512'),
    '1.2.840.10040.4.3': ('SHA1withDSA', 'sha1'),
    '1.3.101.112': ('Ed25519', None),
}


class Name(object):
    def __init__(self, element):
        self.encoded = element.encoded
        self.rdns = []
        for rdn in element.children():
            attributes = []
            for attribute in rdn.children():
                parts = attribute.children()
                attributes.append((parts[0].oid(), parts[1]))
            self.rdns.append(attributes)

    def _value_text(self, value, hex_unknown):
        if value.tag in asn1.STRING_TAGS:
            return value.text(), True
        if hex_unknown:
            return '#' + value.encoded.hex(), False
        return value.text(), True

    @staticmethod
    def _escape_2253(text):
        output = []
        for index, character in enumerate(text):
            if character in ',+"\\<>;' or (index == 0 and character in '# ') or (index == len(text) - 1 and character == ' '):
                output.append('\\' + character)
            else:
                output.append(character)
        return ''.join(output)

    @staticmethod
    def _quote_1779(text):
        if text and (any(character in ',+=\n<>#;"\\' for character in text) or text != text.strip()):
            return '"' + text.replace('\\', '\\\\').replace('"', '\\"') + '"'
        return text

    def rfc2253(self):
        parts = []
        for rdn in reversed(self.rdns):
            items = []
            for identifier, value in rdn:
                keyword = ATTRIBUTE_NAMES.get(identifier)
                if keyword in RFC2253_KEYWORDS:
                    text, plain = self._value_text(value, True)
                    items.append(keyword + '=' + (self._escape_2253(text) if plain else text))
                else:
                    items.append(identifier + '=#' + value.encoded.hex())
            parts.append('+'.join(items))
        return ','.join(parts)

    def rfc1779(self):
        parts = []
        for rdn in reversed(self.rdns):
            items = []
            for identifier, value in rdn:
                keyword = ATTRIBUTE_NAMES.get(identifier)
                text, plain = self._value_text(value, True)
                rendered = self._quote_1779(text) if plain else text
                if keyword in RFC1779_KEYWORDS:
                    items.append(keyword + '=' + rendered)
                else:
                    items.append('OID.' + identifier + '=' + rendered)
            parts.append(' + '.join(items))
        return ', '.join(parts)

    def display(self):
        parts = []
        for rdn in reversed(self.rdns):
            items = []
            for identifier, value in rdn:
                keyword = ATTRIBUTE_NAMES.get(identifier, 'OID.' + identifier)
                text, plain = self._value_text(value, True)
                items.append(keyword + '=' + (self._quote_1779(text) if plain else text))
            parts.append(' + '.join(items))
        return ', '.join(parts)

    def canonical(self):
        parts = []
        for rdn in reversed(self.rdns):
            items = []
            for identifier, value in sorted(rdn, key=lambda item: item[0]):
                keyword = ATTRIBUTE_NAMES.get(identifier)
                if keyword in RFC2253_KEYWORDS and value.tag in asn1.STRING_TAGS:
                    text = ' '.join(value.text().split()).lower()
                    items.append(keyword.lower() + '=' + self._escape_2253(text))
                else:
                    items.append(identifier + '=#' + value.encoded.hex())
            parts.append('+'.join(items))
        return ','.join(parts)

    def attribute(self, identifier):
        for rdn in reversed(self.rdns):
            for oid, value in rdn:
                if oid == identifier:
                    return value.text()
        return None


class Certificate(object):
    def __init__(self, data):
        self.encoded = bytes(data)
        root = asn1.decode(self.encoded)
        certificate = root.children()
        if len(certificate) != 3:
            raise asn1.DecodeError('certificate must have three parts')
        self.tbs = certificate[0].encoded
        algorithm = certificate[1].children()
        self.signature_oid = algorithm[0].oid()
        self.signature_parameters = algorithm[1].encoded if len(algorithm) > 1 else None
        self.signature, _unused = certificate[2].bit_string()
        fields = certificate[0].children()
        index = 0
        self.version = 1
        if fields[0].is_context(0):
            self.version = fields[0].children()[0].integer() + 1
            index = 1
        self.serial = fields[index].integer()
        self.issuer = Name(fields[index + 2])
        validity = fields[index + 3].children()
        self.not_before = validity[0].time()
        self.not_after = validity[1].time()
        self.subject = Name(fields[index + 4])
        self.public_key_info = fields[index + 5].encoded
        key_parts = fields[index + 5].children()
        key_algorithm = key_parts[0].children()
        self.key_oid = key_algorithm[0].oid()
        self.key_parameters = key_algorithm[1] if len(key_algorithm) > 1 else None
        self.key_bits, _unused = key_parts[1].bit_string()
        self.issuer_unique_id = None
        self.subject_unique_id = None
        self.extensions = {}
        self.extension_order = []
        for field in fields[index + 6:]:
            if field.is_context(1):
                self.issuer_unique_id = field.content[1:]
            elif field.is_context(2):
                self.subject_unique_id = field.content[1:]
            elif field.is_context(3):
                for extension in field.children()[0].children():
                    parts = extension.children()
                    identifier = parts[0].oid()
                    critical = False
                    value = parts[-1].octets()
                    if len(parts) == 3:
                        critical = parts[1].boolean()
                    self.extensions[identifier] = (critical, value)
                    self.extension_order.append(identifier)

    def extension(self, identifier):
        entry = self.extensions.get(identifier)
        return None if entry is None else entry[1]

    def basic_constraints(self):
        value = self.extension('2.5.29.19')
        if value is None:
            return -1
        parts = asn1.decode(value).children()
        if not parts or parts[0].tag != asn1.BOOLEAN or not parts[0].boolean():
            return -1
        if len(parts) > 1:
            return parts[1].integer()
        return 2147483647

    def key_usage(self):
        value = self.extension('2.5.29.15')
        if value is None:
            return None
        bits, unused = asn1.decode(value).bit_string()
        flags = []
        for byte in bits:
            for shift in range(7, -1, -1):
                flags.append(bool(byte >> shift & 1))
        if unused:
            flags = flags[:len(flags) - unused]
        while len(flags) < 9:
            flags.append(False)
        return flags

    def extended_key_usage(self):
        value = self.extension('2.5.29.37')
        if value is None:
            return None
        return [element.oid() for element in asn1.decode(value).children()]

    def subject_alternative_names(self, identifier='2.5.29.17'):
        value = self.extension(identifier)
        if value is None:
            return None
        names = []
        for element in asn1.decode(value).children():
            kind = element.number
            if kind in (1, 2, 6):
                names.append((kind, element.content.decode('ascii', 'replace')))
            elif kind == 7:
                raw = element.content
                if len(raw) == 4:
                    names.append((kind, '.'.join(str(part) for part in raw)))
                elif len(raw) == 16:
                    names.append((kind, ipaddress.IPv6Address(raw).compressed))
                else:
                    names.append((kind, raw.hex()))
            elif kind == 8:
                names.append((kind, asn1.decode_oid(element.content)))
            elif kind == 4:
                names.append((kind, Name(element.children()[0]).rfc2253()))
            else:
                names.append((kind, element.encoded))
        return names


def _extensions(element):
    extensions = {}
    order = []
    for extension in element.children():
        parts = extension.children()
        identifier = parts[0].oid()
        critical = parts[1].boolean() if len(parts) == 3 else False
        extensions[identifier] = (critical, parts[-1].octets())
        order.append(identifier)
    return extensions, order


class RevokedEntry(object):
    def __init__(self, element):
        parts = element.children()
        self.encoded = element.encoded
        self.serial = parts[0].integer()
        self.revocation_date = parts[1].time()
        self.extensions, self.extension_order = _extensions(parts[2]) if len(parts) > 2 else ({}, [])

    def reason(self):
        value = self.extensions.get('2.5.29.21')
        if value is None:
            return None
        return int.from_bytes(asn1.decode(value[1]).content, 'big')

    def certificate_issuer(self):
        value = self.extensions.get('2.5.29.29')
        if value is None:
            return None
        for element in asn1.decode(value[1]).children():
            if element.number == 4:
                return Name(element.children()[0])
        return None


class CRL(object):
    def __init__(self, data):
        self.encoded = bytes(data)
        parts = asn1.decode(self.encoded).children()
        if len(parts) != 3:
            raise asn1.DecodeError('CRL must have three parts')
        self.tbs = parts[0].encoded
        algorithm = parts[1].children()
        self.signature_oid = algorithm[0].oid()
        self.signature_parameters = algorithm[1].encoded if len(algorithm) > 1 else None
        self.signature, _unused = parts[2].bit_string()
        fields = parts[0].children()
        index = 0
        self.version = 1
        if fields[0].tag == asn1.INTEGER:
            self.version = fields[0].integer() + 1
            index = 1
        index += 1
        self.issuer = Name(fields[index])
        index += 1
        self.this_update = fields[index].time()
        index += 1
        self.next_update = None
        if index < len(fields) and fields[index].tag in (asn1.UTC_TIME, asn1.GENERALIZED_TIME):
            self.next_update = fields[index].time()
            index += 1
        self.revoked = []
        if index < len(fields) and fields[index].tag == asn1.SEQUENCE:
            self.revoked = [RevokedEntry(entry) for entry in fields[index].children()]
            index += 1
        self.extensions = {}
        self.extension_order = []
        if index < len(fields) and fields[index].is_context(0):
            self.extensions, self.extension_order = _extensions(fields[index].children()[0])

    def extension(self, identifier):
        entry = self.extensions.get(identifier)
        return None if entry is None else entry[1]


def pem_blocks(text, label=None):
    blocks = []
    lines = text.splitlines()
    current = None
    current_label = None
    for line in lines:
        line = line.strip()
        if line.startswith('-----BEGIN ') and line.endswith('-----'):
            current_label = line[11:-5]
            current = []
        elif line.startswith('-----END ') and current is not None:
            if label is None or current_label == label:
                blocks.append((current_label, base64.b64decode(''.join(current))))
            current = None
        elif current is not None and ':' not in line:
            current.append(line)
    return blocks
