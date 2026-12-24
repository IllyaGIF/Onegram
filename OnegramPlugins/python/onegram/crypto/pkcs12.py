import hashlib
import hmac

from onegram.crypto import asn1, modes
from onegram.crypto.aes import AES
from onegram.crypto.des import DES, TripleDES

DATA = '1.2.840.113549.1.7.1'
ENCRYPTED_DATA = '1.2.840.113549.1.7.6'
KEY_BAG = '1.2.840.113549.1.12.10.1.1'
SHROUDED_KEY_BAG = '1.2.840.113549.1.12.10.1.2'
CERT_BAG = '1.2.840.113549.1.12.10.1.3'
SECRET_BAG = '1.2.840.113549.1.12.10.1.5'
X509_CERTIFICATE = '1.2.840.113549.1.9.22.1'
FRIENDLY_NAME = '1.2.840.113549.1.9.20'
LOCAL_KEY_ID = '1.2.840.113549.1.9.21'
PBES2 = '1.2.840.113549.1.5.13'
PBKDF2 = '1.2.840.113549.1.5.12'
PBE_SHA_3DES = '1.2.840.113549.1.12.1.3'
PBE_SHA_2DES = '1.2.840.113549.1.12.1.4'
PBE_SHA_RC2_128 = '1.2.840.113549.1.12.1.5'
PBE_SHA_RC2_40 = '1.2.840.113549.1.12.1.6'
PBE_MD5_DES = '1.2.840.113549.1.5.3'
PBE_SHA1_DES = '1.2.840.113549.1.5.10'
DIGESTS = {
    '1.3.14.3.2.26': 'sha1',
    '2.16.840.1.101.3.4.2.4': 'sha224',
    '2.16.840.1.101.3.4.2.1': 'sha256',
    '2.16.840.1.101.3.4.2.2': 'sha384',
    '2.16.840.1.101.3.4.2.3': 'sha512',
    '1.2.840.113549.2.5': 'md5',
}
HMACS = {
    '1.2.840.113549.2.7': 'sha1',
    '1.2.840.113549.2.8': 'sha224',
    '1.2.840.113549.2.9': 'sha256',
    '1.2.840.113549.2.10': 'sha384',
    '1.2.840.113549.2.11': 'sha512',
}
CIPHERS = {
    '2.16.840.1.101.3.4.1.2': (AES, 16),
    '2.16.840.1.101.3.4.1.22': (AES, 24),
    '2.16.840.1.101.3.4.1.42': (AES, 32),
    '1.2.840.113549.3.7': (TripleDES, 24),
    '1.3.14.3.2.7': (DES, 8),
}


class Pkcs12Error(ValueError):
    pass


_PITABLE = bytes.fromhex(
    'd978f9c419ddb5ed28e9fd794aa0d89dc67e37832b76538e624c6488448bfba2179a59f587b34f1361456d8d09817d32'
    'bd8f40eb86b77b0bf09521225c6b4e8254d66593ce60b21c7356c014a78cf1dc1275ca1f3bbee4d1423dd430a33cb626'
    '6fbf0eda4669075727f21d9bbc944303f811c7f690ef3ee706c3d52fc8661ed708e8eade8052eef784aa72ac354d6a2a'
    '961ad2715a1549744b9fd05e0418a4ecc2e0416e0f51cbcc2491af50a1f47039997c3a8523b8b47afc02365b25559731'
    '2d5dfa98e38a92ae05df2910676cbac9d300e6cfe19ea82c6316013f58e289a90d38341bab33ffb0bb480c5fb9b1cd2e'
    'c5f3db47e5a59c770aa62068fe7fc1ad'
)


class RC2(object):
    block_size = 8

    def __init__(self, key, effective_bits=None):
        key = bytearray(key)
        if effective_bits is None:
            effective_bits = 8 * len(key)
        length = len(key)
        expanded = bytearray(128)
        expanded[:length] = key
        table = _PITABLE
        for index in range(length, 128):
            expanded[index] = table[(expanded[index - 1] + expanded[index - length]) & 0xff]
        bytes_needed = (effective_bits + 7) // 8
        mask = 0xff >> (8 * bytes_needed - effective_bits)
        position = 128 - bytes_needed
        expanded[position] = table[expanded[position] & mask]
        for index in range(position - 1, -1, -1):
            expanded[index] = table[expanded[index + 1] ^ expanded[index + bytes_needed]]
        self.keys = [expanded[2 * index] | (expanded[2 * index + 1] << 8) for index in range(64)]

    @staticmethod
    def _rotate_left(value, count):
        return ((value << count) | (value >> (16 - count))) & 0xffff

    @staticmethod
    def _rotate_right(value, count):
        return ((value >> count) | (value << (16 - count))) & 0xffff

    def encrypt_block(self, block):
        r = [block[0] | (block[1] << 8), block[2] | (block[3] << 8), block[4] | (block[5] << 8), block[6] | (block[7] << 8)]
        keys = self.keys
        index = 0
        for round_index in range(16):
            for word in range(4):
                r[word] = (r[word] + keys[index] + (r[(word - 1) % 4] & r[(word - 2) % 4]) + (~r[(word - 1) % 4] & r[(word - 3) % 4])) & 0xffff
                r[word] = self._rotate_left(r[word], (1, 2, 3, 5)[word])
                index += 1
            if round_index in (4, 10):
                for word in range(4):
                    r[word] = (r[word] + keys[r[(word - 1) % 4] & 63]) & 0xffff
        return bytes(value for word in r for value in (word & 0xff, word >> 8))

    def decrypt_block(self, block):
        r = [block[0] | (block[1] << 8), block[2] | (block[3] << 8), block[4] | (block[5] << 8), block[6] | (block[7] << 8)]
        keys = self.keys
        index = 63
        for round_index in range(15, -1, -1):
            for word in range(3, -1, -1):
                r[word] = self._rotate_right(r[word], (1, 2, 3, 5)[word])
                r[word] = (r[word] - keys[index] - (r[(word - 1) % 4] & r[(word - 2) % 4]) - (~r[(word - 1) % 4] & r[(word - 3) % 4])) & 0xffff
                index -= 1
            if round_index in (5, 11):
                for word in range(3, -1, -1):
                    r[word] = (r[word] - keys[r[(word - 1) % 4] & 63]) & 0xffff
        return bytes(value for word in r for value in (word & 0xff, word >> 8))

    def encrypt_blocks(self, data):
        return b''.join(self.encrypt_block(data[index:index + 8]) for index in range(0, len(data), 8))

    def decrypt_blocks(self, data):
        return b''.join(self.decrypt_block(data[index:index + 8]) for index in range(0, len(data), 8))


def bmp_password(password):
    if password is None:
        return b''
    return password.encode('utf-16-be') + b'\x00\x00'


def kdf(password, salt, identifier, iterations, length, digest='sha1'):
    block_size = hashlib.new(digest).block_size
    diversifier = bytes((identifier,)) * block_size

    def fill(data):
        if not data:
            return b''
        count = block_size * ((len(data) + block_size - 1) // block_size)
        return (data * (count // len(data) + 1))[:count]
    material = fill(salt) + fill(password)
    output = bytearray()
    while True:
        value = hashlib.new(digest, diversifier + material).digest()
        for _round in range(iterations - 1):
            value = hashlib.new(digest, value).digest()
        output.extend(value)
        if len(output) >= length:
            return bytes(output[:length])
        adder = int.from_bytes(fill(value), 'big') + 1
        modulus = 1 << (8 * block_size)
        updated = bytearray()
        for index in range(0, len(material), block_size):
            chunk = (int.from_bytes(material[index:index + block_size], 'big') + adder) % modulus
            updated.extend(chunk.to_bytes(block_size, 'big'))
        material = bytes(updated)


def _decrypt_cbc(cipher, iv, data):
    plain = modes.CBC(cipher, iv).decrypt(data)
    try:
        return modes.pkcs7_unpad(plain, cipher.block_size)
    except modes.PaddingError:
        raise Pkcs12Error('pad block corrupted')


def _encrypt_cbc(cipher, iv, data):
    return modes.CBC(cipher, iv).encrypt(modes.pkcs7_pad(data, cipher.block_size))


def pbes2_key(parameters, password_text):
    parts = parameters.children()
    derivation = parts[0].children()
    if derivation[0].oid() != PBKDF2:
        raise Pkcs12Error('unsupported key derivation ' + derivation[0].oid())
    kdf_parameters = derivation[1].children()
    salt = kdf_parameters[0].octets()
    iterations = kdf_parameters[1].integer()
    prf = 'sha1'
    key_length = None
    for element in kdf_parameters[2:]:
        if element.tag == asn1.INTEGER:
            key_length = element.integer()
        elif element.tag == asn1.SEQUENCE:
            prf = HMACS.get(element.children()[0].oid(), None)
            if prf is None:
                raise Pkcs12Error('unsupported PRF')
    scheme = parts[1].children()
    cipher_oid = scheme[0].oid()
    if cipher_oid not in CIPHERS:
        raise Pkcs12Error('unsupported cipher ' + cipher_oid)
    factory, default_length = CIPHERS[cipher_oid]
    iv = scheme[1].octets()
    secret = (password_text or '').encode('utf-8')
    key = hashlib.pbkdf2_hmac(prf, secret, salt, iterations, key_length or default_length)
    return factory(key), iv


def decrypt(algorithm, data, password_text):
    parts = algorithm.children()
    identifier = parts[0].oid()
    if identifier == PBES2:
        cipher, iv = pbes2_key(parts[1], password_text)
        return _decrypt_cbc(cipher, iv, data)
    parameters = parts[1].children()
    salt = parameters[0].octets()
    iterations = parameters[1].integer()
    if identifier in (PBE_MD5_DES, PBE_SHA1_DES):
        digest = 'md5' if identifier == PBE_MD5_DES else 'sha1'
        material = (password_text or '').encode('utf-8') + salt
        for _round in range(iterations):
            material = hashlib.new(digest, material).digest()
        return _decrypt_cbc(DES(material[:8]), material[8:16], data)
    password = bmp_password(password_text)
    if identifier in (PBE_SHA_3DES, PBE_SHA_2DES):
        key = kdf(password, salt, 1, iterations, 24 if identifier == PBE_SHA_3DES else 16)
        iv = kdf(password, salt, 2, iterations, 8)
        return _decrypt_cbc(TripleDES(key), iv, data)
    if identifier in (PBE_SHA_RC2_128, PBE_SHA_RC2_40):
        size = 16 if identifier == PBE_SHA_RC2_128 else 5
        key = kdf(password, salt, 1, iterations, size)
        iv = kdf(password, salt, 2, iterations, 8)
        return _decrypt_cbc(RC2(key, 8 * size), iv, data)
    raise Pkcs12Error('unsupported encryption algorithm ' + identifier)


def _content_data(info, password_text):
    parts = info.children()
    kind = parts[0].oid()
    if kind == DATA:
        return parts[1].children()[0].octets()
    if kind == ENCRYPTED_DATA:
        encrypted = parts[1].children()[0].children()
        content = encrypted[1].children()
        algorithm = content[1]
        payload = content[2]
        if payload.constructed:
            data = b''.join(child.content for child in payload.children())
        else:
            data = payload.content
        return decrypt(algorithm, data, password_text)
    raise Pkcs12Error('unsupported content type ' + kind)


def _attributes(bag_parts):
    names = {}
    if len(bag_parts) > 2:
        for attribute in bag_parts[2].children():
            values = attribute.children()
            identifier = values[0].oid()
            items = values[1].children()
            if not items:
                continue
            if identifier == FRIENDLY_NAME:
                names['alias'] = items[0].text()
            elif identifier == LOCAL_KEY_ID:
                names['id'] = items[0].octets()
    return names


def verify_mac(pfx_parts, auth_data, password_text):
    if len(pfx_parts) < 3:
        return
    mac = pfx_parts[2].children()
    digest_info = mac[0].children()
    digest_name = DIGESTS.get(digest_info[0].children()[0].oid())
    if digest_name is None:
        raise Pkcs12Error('unsupported MAC digest')
    expected = digest_info[1].octets()
    salt = mac[1].octets()
    iterations = mac[2].integer() if len(mac) > 2 else 1
    size = hashlib.new(digest_name).digest_size
    for candidate in ((password_text,) if password_text else (password_text, '')):
        key = kdf(bmp_password(candidate) if candidate is not None else b'', salt, 3, iterations, size, digest_name)
        if hmac.compare_digest(hmac.new(key, auth_data, digest_name).digest(), expected):
            return
    raise Pkcs12Error('PKCS12 key store mac invalid - wrong password or corrupted file.')


def load(data, password_text):
    pfx = asn1.decode(data).children()
    auth_safe = pfx[1].children()
    if auth_safe[0].oid() != DATA:
        raise Pkcs12Error('unsupported authenticated safe')
    auth_data = auth_safe[1].children()[0].octets()
    if password_text is not None:
        verify_mac(pfx, auth_data, password_text)
    keys = []
    certificates = []
    secrets = []
    for info in asn1.decode(auth_data).children():
        for bag in asn1.decode(_content_data(info, password_text)).children():
            parts = bag.children()
            kind = parts[0].oid()
            value = parts[1].children()[0]
            attributes = _attributes(parts)
            if kind == KEY_BAG:
                keys.append((value.encoded, attributes))
            elif kind == SHROUDED_KEY_BAG:
                pieces = value.children()
                keys.append((decrypt(pieces[0], pieces[1].octets(), password_text), attributes))
            elif kind == CERT_BAG:
                pieces = value.children()
                if pieces[0].oid() == X509_CERTIFICATE:
                    certificates.append((pieces[1].children()[0].octets(), attributes))
            elif kind == SECRET_BAG:
                pieces = value.children()
                secrets.append((pieces[0].oid(), pieces[1].children()[0].encoded, attributes))
    return keys, certificates, secrets
