import struct

from onegram.crypto.aes_tables import INVERSE_SBOX, SBOX, T0 as _T0, T1 as _T1, T2 as _T2, T3 as _T3, U0 as _U0, U1 as _U1, U2 as _U2, U3 as _U3

_RCON = (0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36)


def _sub_word(word):
    return (SBOX[word >> 24] << 24) | (SBOX[(word >> 16) & 0xff] << 16) | (SBOX[(word >> 8) & 0xff] << 8) | SBOX[word & 0xff]


class AES(object):
    block_size = 16

    def __init__(self, key):
        key = bytes(key)
        if len(key) not in (16, 24, 32):
            raise ValueError('Invalid AES key length: %d bytes' % len(key))
        words = len(key) // 4
        self.rounds = words + 6
        total = 4 * (self.rounds + 1)
        schedule = list(struct.unpack('>%dI' % words, key))
        for index in range(words, total):
            temp = schedule[index - 1]
            if index % words == 0:
                temp = ((temp << 8) & 0xffffffff) | (temp >> 24)
                temp = _sub_word(temp) ^ (_RCON[index // words - 1] << 24)
            elif words > 6 and index % words == 4:
                temp = _sub_word(temp)
            schedule.append(schedule[index - words] ^ temp)
        self._encrypt_keys = schedule
        decrypt = []
        for round_index in range(self.rounds, -1, -1):
            block = schedule[4 * round_index:4 * round_index + 4]
            if 0 < round_index < self.rounds:
                block = [_U0[SBOX[word >> 24]] ^ _U1[SBOX[(word >> 16) & 0xff]] ^ _U2[SBOX[(word >> 8) & 0xff]] ^ _U3[SBOX[word & 0xff]]
                         for word in block]
            decrypt.extend(block)
        self._decrypt_keys = decrypt

    def encrypt_block(self, block):
        keys = self._encrypt_keys
        s0, s1, s2, s3 = struct.unpack('>4I', block)
        s0 ^= keys[0]
        s1 ^= keys[1]
        s2 ^= keys[2]
        s3 ^= keys[3]
        offset = 4
        for _round in range(self.rounds - 1):
            t0 = _T0[s0 >> 24] ^ _T1[(s1 >> 16) & 0xff] ^ _T2[(s2 >> 8) & 0xff] ^ _T3[s3 & 0xff] ^ keys[offset]
            t1 = _T0[s1 >> 24] ^ _T1[(s2 >> 16) & 0xff] ^ _T2[(s3 >> 8) & 0xff] ^ _T3[s0 & 0xff] ^ keys[offset + 1]
            t2 = _T0[s2 >> 24] ^ _T1[(s3 >> 16) & 0xff] ^ _T2[(s0 >> 8) & 0xff] ^ _T3[s1 & 0xff] ^ keys[offset + 2]
            t3 = _T0[s3 >> 24] ^ _T1[(s0 >> 16) & 0xff] ^ _T2[(s1 >> 8) & 0xff] ^ _T3[s2 & 0xff] ^ keys[offset + 3]
            s0, s1, s2, s3 = t0, t1, t2, t3
            offset += 4
        sbox = SBOX
        r0 = ((sbox[s0 >> 24] << 24) | (sbox[(s1 >> 16) & 0xff] << 16) | (sbox[(s2 >> 8) & 0xff] << 8) | sbox[s3 & 0xff]) ^ keys[offset]
        r1 = ((sbox[s1 >> 24] << 24) | (sbox[(s2 >> 16) & 0xff] << 16) | (sbox[(s3 >> 8) & 0xff] << 8) | sbox[s0 & 0xff]) ^ keys[offset + 1]
        r2 = ((sbox[s2 >> 24] << 24) | (sbox[(s3 >> 16) & 0xff] << 16) | (sbox[(s0 >> 8) & 0xff] << 8) | sbox[s1 & 0xff]) ^ keys[offset + 2]
        r3 = ((sbox[s3 >> 24] << 24) | (sbox[(s0 >> 16) & 0xff] << 16) | (sbox[(s1 >> 8) & 0xff] << 8) | sbox[s2 & 0xff]) ^ keys[offset + 3]
        return struct.pack('>4I', r0, r1, r2, r3)

    def encrypt_blocks(self, data):
        encrypt = self.encrypt_block
        return b''.join(encrypt(data[index:index + 16]) for index in range(0, len(data), 16))

    def decrypt_blocks(self, data):
        decrypt = self.decrypt_block
        return b''.join(decrypt(data[index:index + 16]) for index in range(0, len(data), 16))

    def decrypt_block(self, block):
        keys = self._decrypt_keys
        s0, s1, s2, s3 = struct.unpack('>4I', block)
        s0 ^= keys[0]
        s1 ^= keys[1]
        s2 ^= keys[2]
        s3 ^= keys[3]
        offset = 4
        for _round in range(self.rounds - 1):
            t0 = _U0[s0 >> 24] ^ _U1[(s3 >> 16) & 0xff] ^ _U2[(s2 >> 8) & 0xff] ^ _U3[s1 & 0xff] ^ keys[offset]
            t1 = _U0[s1 >> 24] ^ _U1[(s0 >> 16) & 0xff] ^ _U2[(s3 >> 8) & 0xff] ^ _U3[s2 & 0xff] ^ keys[offset + 1]
            t2 = _U0[s2 >> 24] ^ _U1[(s1 >> 16) & 0xff] ^ _U2[(s0 >> 8) & 0xff] ^ _U3[s3 & 0xff] ^ keys[offset + 2]
            t3 = _U0[s3 >> 24] ^ _U1[(s2 >> 16) & 0xff] ^ _U2[(s1 >> 8) & 0xff] ^ _U3[s0 & 0xff] ^ keys[offset + 3]
            s0, s1, s2, s3 = t0, t1, t2, t3
            offset += 4
        inverse = INVERSE_SBOX
        r0 = ((inverse[s0 >> 24] << 24) | (inverse[(s3 >> 16) & 0xff] << 16) | (inverse[(s2 >> 8) & 0xff] << 8) | inverse[s1 & 0xff]) ^ keys[offset]
        r1 = ((inverse[s1 >> 24] << 24) | (inverse[(s0 >> 16) & 0xff] << 16) | (inverse[(s3 >> 8) & 0xff] << 8) | inverse[s2 & 0xff]) ^ keys[offset + 1]
        r2 = ((inverse[s2 >> 24] << 24) | (inverse[(s1 >> 16) & 0xff] << 16) | (inverse[(s0 >> 8) & 0xff] << 8) | inverse[s3 & 0xff]) ^ keys[offset + 2]
        r3 = ((inverse[s3 >> 24] << 24) | (inverse[(s2 >> 16) & 0xff] << 16) | (inverse[(s1 >> 8) & 0xff] << 8) | inverse[s0 & 0xff]) ^ keys[offset + 3]
        return struct.pack('>4I', r0, r1, r2, r3)
