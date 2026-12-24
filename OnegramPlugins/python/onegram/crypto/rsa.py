import hashlib
import hmac
import math
import os
import random

from onegram.crypto import asn1

RSA_OID = '1.2.840.113549.1.1.1'
RSA_PSS_OID = '1.2.840.113549.1.1.10'

DIGEST_INFO = {
    'md5': bytes.fromhex('3020300c06082a864886f70d020505000410'),
    'sha1': bytes.fromhex('3021300906052b0e03021a05000414'),
    'sha224': bytes.fromhex('302d300d06096086480165030402040500041c'),
    'sha256': bytes.fromhex('3031300d060960864801650304020105000420'),
    'sha384': bytes.fromhex('3041300d060960864801650304020205000430'),
    'sha512': bytes.fromhex('3051300d060960864801650304020305000440'),
    'sha512_224': bytes.fromhex('302d300d06096086480165030402050500041c'),
    'sha512_256': bytes.fromhex('3031300d060960864801650304020605000420'),
}


class CryptoError(ValueError):
    pass


def _length(modulus):
    return (modulus.bit_length() + 7) // 8


def _is_probable_prime(value, rounds=40):
    if value < 2:
        return False
    for prime in (2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97):
        if value % prime == 0:
            return value == prime
    odd = value - 1
    shift = 0
    while odd % 2 == 0:
        odd //= 2
        shift += 1
    generator = random.SystemRandom()
    for _round in range(rounds):
        witness = generator.randrange(2, value - 1)
        current = pow(witness, odd, value)
        if current in (1, value - 1):
            continue
        for _step in range(shift - 1):
            current = current * current % value
            if current == value - 1:
                break
        else:
            return False
    return True


def _prime(bits, exponent, randbits):
    while True:
        candidate = randbits(bits) | (3 << (bits - 2)) | 1
        if math.gcd(candidate - 1, exponent) == 1 and _is_probable_prime(candidate):
            return candidate


class PublicKey(object):
    def __init__(self, modulus, exponent):
        self.n = int(modulus)
        self.e = int(exponent)

    @property
    def size(self):
        return _length(self.n)

    def encrypt_raw(self, value):
        if not 0 <= value < self.n:
            raise CryptoError('input too large for RSA cipher')
        return pow(value, self.e, self.n)

    def pkcs1(self):
        return asn1.sequence(asn1.integer(self.n), asn1.integer(self.e))

    def spki(self):
        return asn1.sequence(asn1.algorithm(RSA_OID, asn1.null()), asn1.bit_string(self.pkcs1()))


class PrivateKey(object):
    def __init__(self, modulus, private_exponent, public_exponent=0, p=0, q=0, dp=0, dq=0, coefficient=0):
        self.n = int(modulus)
        self.d = int(private_exponent)
        self.e = int(public_exponent)
        self.p = int(p)
        self.q = int(q)
        self.dp = int(dp)
        self.dq = int(dq)
        self.coefficient = int(coefficient)

    @property
    def size(self):
        return _length(self.n)

    @property
    def crt(self):
        return bool(self.p and self.q and self.dp and self.dq and self.coefficient)

    def decrypt_raw(self, value):
        if not 0 <= value < self.n:
            raise CryptoError('input too large for RSA cipher')
        if self.crt:
            first = pow(value, self.dp, self.p)
            second = pow(value, self.dq, self.q)
            return second + self.q * ((first - second) * self.coefficient % self.p)
        return pow(value, self.d, self.n)

    def public(self):
        return PublicKey(self.n, self.e)

    def pkcs1(self):
        return asn1.sequence(asn1.integer(0), asn1.integer(self.n), asn1.integer(self.e), asn1.integer(self.d), asn1.integer(self.p),
                             asn1.integer(self.q), asn1.integer(self.dp), asn1.integer(self.dq), asn1.integer(self.coefficient))

    def pkcs8(self):
        return asn1.sequence(asn1.integer(0), asn1.algorithm(RSA_OID, asn1.null()), asn1.octet_string(self.pkcs1()))


def generate(bits, exponent=65537, randbits=None):
    if randbits is None:
        generator = random.SystemRandom()
        randbits = generator.getrandbits
    while True:
        p = _prime((bits + 1) // 2, exponent, randbits)
        q = _prime(bits // 2, exponent, randbits)
        if p == q:
            continue
        if p < q:
            p, q = q, p
        modulus = p * q
        if modulus.bit_length() != bits:
            continue
        phi = (p - 1) * (q - 1) // math.gcd(p - 1, q - 1)
        private = pow(exponent, -1, phi)
        return PrivateKey(modulus, private, exponent, p, q, private % (p - 1), private % (q - 1), pow(q, -1, p))


def parse_public_pkcs1(data):
    sequence = asn1.decode(data).children()
    return PublicKey(sequence[0].integer(), sequence[1].integer())


def parse_private_pkcs1(data):
    values = [element.integer() for element in asn1.decode(data).children()[:9]]
    if len(values) < 9:
        raise CryptoError('truncated RSA private key')
    return PrivateKey(values[1], values[3], values[2], values[4], values[5], values[6], values[7], values[8])


def i2osp(value, length):
    if value >= 1 << (8 * length):
        raise CryptoError('integer too large')
    return value.to_bytes(length, 'big')


def mgf1(seed, length, digest):
    output = bytearray()
    counter = 0
    while len(output) < length:
        output.extend(hashlib.new(digest, seed + counter.to_bytes(4, 'big')).digest())
        counter += 1
    return bytes(output[:length])


def _xor(left, right):
    return bytes(a ^ b for a, b in zip(left, right))


def pkcs1_encrypt_pad(message, length, block_type=2):
    if len(message) > length - 11:
        raise CryptoError('too much data for RSA block')
    padding_length = length - 3 - len(message)
    if block_type == 1:
        padding = b'\xff' * padding_length
    else:
        padding = bytearray()
        while len(padding) < padding_length:
            padding.extend(value for value in os.urandom(padding_length - len(padding)) if value)
        padding = bytes(padding)
    return b'\x00' + bytes((block_type,)) + padding + b'\x00' + message


def pkcs1_unpad(block, block_type=2):
    if len(block) < 11 or block[0] != 0 or block[1] != block_type:
        raise CryptoError('decryption error')
    separator = block.find(b'\x00', 2)
    if separator < 10:
        raise CryptoError('decryption error')
    if block_type == 1 and block[2:separator] != b'\xff' * (separator - 2):
        raise CryptoError('decryption error')
    return block[separator + 1:]


def oaep_pad(message, length, digest='sha1', mgf_digest='sha1', label=b''):
    hash_length = hashlib.new(digest).digest_size
    if len(message) > length - 2 * hash_length - 2:
        raise CryptoError('too much data for RSA block')
    label_hash = hashlib.new(digest, label).digest()
    data_block = label_hash + bytes(length - len(message) - 2 * hash_length - 2) + b'\x01' + message
    seed = os.urandom(hash_length)
    masked_block = _xor(data_block, mgf1(seed, length - hash_length - 1, mgf_digest))
    masked_seed = _xor(seed, mgf1(masked_block, hash_length, mgf_digest))
    return b'\x00' + masked_seed + masked_block


def oaep_unpad(block, length, digest='sha1', mgf_digest='sha1', label=b''):
    hash_length = hashlib.new(digest).digest_size
    if length < 2 * hash_length + 2 or len(block) != length or block[0] != 0:
        raise CryptoError('decryption error')
    masked_seed = block[1:1 + hash_length]
    masked_block = block[1 + hash_length:]
    seed = _xor(masked_seed, mgf1(masked_block, hash_length, mgf_digest))
    data_block = _xor(masked_block, mgf1(seed, length - hash_length - 1, mgf_digest))
    if not hmac.compare_digest(data_block[:hash_length], hashlib.new(digest, label).digest()):
        raise CryptoError('decryption error')
    rest = data_block[hash_length:].lstrip(b'\x00')
    if not rest or rest[0] != 1:
        raise CryptoError('decryption error')
    return rest[1:]


def pkcs1_sign(key, digest_name, message_hash):
    prefix = DIGEST_INFO.get(digest_name, b'') if digest_name else b''
    block = pkcs1_encrypt_pad(prefix + message_hash, key.size, 1)
    return i2osp(key.decrypt_raw(int.from_bytes(block, 'big')), key.size)


def pkcs1_verify(key, digest_name, message_hash, signature):
    if len(signature) != key.size:
        return False
    value = int.from_bytes(signature, 'big')
    if value >= key.n:
        return False
    block = i2osp(key.encrypt_raw(value), key.size)
    try:
        recovered = pkcs1_unpad(block, 1)
    except CryptoError:
        return False
    prefix = DIGEST_INFO.get(digest_name, b'') if digest_name else b''
    return hmac.compare_digest(recovered, prefix + message_hash)


def pss_encode(message_hash, bits, digest, mgf_digest, salt_length):
    hash_length = len(message_hash)
    length = (bits + 7) // 8
    if length < hash_length + salt_length + 2:
        raise CryptoError('encoding error')
    salt = os.urandom(salt_length)
    digest_prime = hashlib.new(digest, bytes(8) + message_hash + salt).digest()
    data_block = bytes(length - salt_length - hash_length - 2) + b'\x01' + salt
    masked = bytearray(_xor(data_block, mgf1(digest_prime, length - hash_length - 1, mgf_digest)))
    masked[0] &= 0xff >> (8 * length - bits)
    return bytes(masked) + digest_prime + b'\xbc'


def pss_verify(message_hash, encoded, bits, digest, mgf_digest, salt_length):
    hash_length = len(message_hash)
    length = (bits + 7) // 8
    if len(encoded) != length or length < hash_length + salt_length + 2 or encoded[-1] != 0xbc:
        return False
    masked = encoded[:length - hash_length - 1]
    digest_prime = encoded[length - hash_length - 1:-1]
    if masked[0] & ~(0xff >> (8 * length - bits)) & 0xff:
        return False
    data_block = bytearray(_xor(masked, mgf1(digest_prime, length - hash_length - 1, mgf_digest)))
    data_block[0] &= 0xff >> (8 * length - bits)
    padding = length - hash_length - salt_length - 2
    if any(data_block[:padding]) or data_block[padding] != 1:
        return False
    salt = bytes(data_block[len(data_block) - salt_length:]) if salt_length else b''
    return hmac.compare_digest(hashlib.new(digest, bytes(8) + message_hash + salt).digest(), digest_prime)


def pss_sign(key, message_hash, digest, mgf_digest, salt_length):
    bits = key.n.bit_length() - 1
    encoded = pss_encode(message_hash, bits, digest, mgf_digest, salt_length)
    return i2osp(key.decrypt_raw(int.from_bytes(encoded, 'big')), key.size)


def pss_check(key, message_hash, signature, digest, mgf_digest, salt_length):
    if len(signature) != key.size:
        return False
    value = int.from_bytes(signature, 'big')
    if value >= key.n:
        return False
    bits = key.n.bit_length() - 1
    encoded = key.encrypt_raw(value)
    length = (bits + 7) // 8
    if encoded >> (8 * length):
        return False
    return pss_verify(message_hash, encoded.to_bytes(length, 'big'), bits, digest, mgf_digest, salt_length)
