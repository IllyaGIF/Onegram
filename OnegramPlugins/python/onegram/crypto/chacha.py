import hmac
import struct

from onegram.crypto.modes import PaddingError, xor

_MASK = 0xffffffff
_CONSTANTS = (0x61707865, 0x3320646e, 0x79622d32, 0x6b206574)


def _rotate(value, count):
    return ((value << count) & _MASK) | (value >> (32 - count))


def _quarter(state, a, b, c, d):
    state[a] = (state[a] + state[b]) & _MASK
    state[d] = _rotate(state[d] ^ state[a], 16)
    state[c] = (state[c] + state[d]) & _MASK
    state[b] = _rotate(state[b] ^ state[c], 12)
    state[a] = (state[a] + state[b]) & _MASK
    state[d] = _rotate(state[d] ^ state[a], 8)
    state[c] = (state[c] + state[d]) & _MASK
    state[b] = _rotate(state[b] ^ state[c], 7)


def block(key, counter, nonce):
    initial = list(_CONSTANTS) + list(struct.unpack('<8I', key)) + [counter & _MASK] + list(struct.unpack('<3I', nonce))
    state = list(initial)
    for _round in range(10):
        _quarter(state, 0, 4, 8, 12)
        _quarter(state, 1, 5, 9, 13)
        _quarter(state, 2, 6, 10, 14)
        _quarter(state, 3, 7, 11, 15)
        _quarter(state, 0, 5, 10, 15)
        _quarter(state, 1, 6, 11, 12)
        _quarter(state, 2, 7, 8, 13)
        _quarter(state, 3, 4, 9, 14)
    return struct.pack('<16I', *((value + start) & _MASK for value, start in zip(state, initial)))


class ChaCha20(object):
    def __init__(self, key, nonce, counter=0):
        if len(key) != 32:
            raise ValueError('ChaCha20 key must be 32 bytes')
        if len(nonce) != 12:
            raise ValueError('ChaCha20 nonce must be 12 bytes')
        self.key = bytes(key)
        self.nonce = bytes(nonce)
        self.counter = counter
        self.pending = b''

    def process(self, data):
        stream = self.pending
        chunks = [stream]
        total = len(stream)
        while total < len(data):
            produced = block(self.key, self.counter, self.nonce)
            self.counter = (self.counter + 1) & _MASK
            chunks.append(produced)
            total += 64
        stream = b''.join(chunks)
        self.pending = stream[len(data):]
        return xor(data, stream[:len(data)])


def poly1305(key, message):
    r = int.from_bytes(key[:16], 'little') & 0x0ffffffc0ffffffc0ffffffc0fffffff
    s = int.from_bytes(key[16:32], 'little')
    prime = (1 << 130) - 5
    accumulator = 0
    for index in range(0, len(message), 16):
        chunk = message[index:index + 16]
        accumulator = (accumulator + int.from_bytes(chunk + b'\x01', 'little')) * r % prime
    return ((accumulator + s) & ((1 << 128) - 1)).to_bytes(16, 'little')


def _pad16(data):
    return bytes((16 - len(data) % 16) % 16)


class ChaCha20Poly1305(object):
    tag_length = 16

    def __init__(self, key, nonce):
        if len(key) != 32:
            raise ValueError('ChaCha20 key must be 32 bytes')
        if len(nonce) != 12:
            raise ValueError('ChaCha20 nonce must be 12 bytes')
        self.key = bytes(key)
        self.nonce = bytes(nonce)

    def _tag(self, aad, ciphertext):
        one_time = block(self.key, 0, self.nonce)[:32]
        data = aad + _pad16(aad) + ciphertext + _pad16(ciphertext) + struct.pack('<QQ', len(aad), len(ciphertext))
        return poly1305(one_time, data)

    def encrypt(self, plaintext, aad=b''):
        ciphertext = ChaCha20(self.key, self.nonce, 1).process(plaintext)
        return ciphertext + self._tag(aad, ciphertext)

    def decrypt(self, data, aad=b''):
        if len(data) < 16:
            raise PaddingError('ciphertext too short')
        ciphertext, tag = data[:-16], data[-16:]
        if not hmac.compare_digest(self._tag(aad, ciphertext), tag):
            raise PaddingError('mac check failed')
        return ChaCha20(self.key, self.nonce, 1).process(ciphertext)
