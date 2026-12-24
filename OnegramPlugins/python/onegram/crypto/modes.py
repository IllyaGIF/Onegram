import hmac


def xor(left, right):
    length = min(len(left), len(right))
    return (int.from_bytes(left[:length], 'big') ^ int.from_bytes(right[:length], 'big')).to_bytes(length, 'big')


class PaddingError(ValueError):
    pass


def pkcs7_pad(data, block_size):
    count = block_size - len(data) % block_size
    return bytes(data) + bytes((count,)) * count


def pkcs7_unpad(data, block_size):
    if not data or len(data) % block_size:
        raise PaddingError('bad length')
    count = data[-1]
    if count < 1 or count > block_size or data[-count:] != bytes((count,)) * count:
        raise PaddingError('bad padding')
    return data[:-count]


def iso10126_unpad(data, block_size):
    if not data or len(data) % block_size:
        raise PaddingError('bad length')
    count = data[-1]
    if count < 1 or count > block_size:
        raise PaddingError('bad padding')
    return data[:-count]


class ECB(object):
    stream = False

    def __init__(self, cipher):
        self.cipher = cipher
        self.block_size = cipher.block_size

    def encrypt(self, data):
        return self.cipher.encrypt_blocks(data)

    def decrypt(self, data):
        return self.cipher.decrypt_blocks(data)


class CBC(object):
    stream = False

    def __init__(self, cipher, iv):
        self.cipher = cipher
        self.block_size = cipher.block_size
        if len(iv) != self.block_size:
            raise ValueError('IV must be %d bytes long' % self.block_size)
        self.vector = bytes(iv)

    def encrypt(self, data):
        size = self.block_size
        output = []
        vector = self.vector
        encrypt = self.cipher.encrypt_block
        for index in range(0, len(data), size):
            vector = encrypt(xor(data[index:index + size], vector))
            output.append(vector)
        self.vector = vector
        return b''.join(output)

    def decrypt(self, data):
        if not data:
            return b''
        size = self.block_size
        plain = self.cipher.decrypt_blocks(data)
        previous = self.vector + data[:-size]
        self.vector = data[-size:]
        return xor(plain, previous)


class CTR(object):
    stream = True

    def __init__(self, cipher, iv):
        self.cipher = cipher
        self.block_size = cipher.block_size
        if len(iv) != self.block_size:
            raise ValueError('IV must be %d bytes long' % self.block_size)
        self.counter = int.from_bytes(iv, 'big')
        self.modulus = 1 << (8 * self.block_size)
        self.pending = b''

    def _keystream(self, length):
        stream = self.pending
        if len(stream) < length:
            size = self.block_size
            count = (length - len(stream) + size - 1) // size
            blocks = bytearray()
            counter = self.counter
            for _index in range(count):
                blocks.extend(counter.to_bytes(size, 'big'))
                counter = (counter + 1) % self.modulus
            self.counter = counter
            stream += self.cipher.encrypt_blocks(bytes(blocks))
        self.pending = stream[length:]
        return stream[:length]

    def process(self, data):
        return xor(data, self._keystream(len(data)))

    encrypt = decrypt = process


class OFB(object):
    stream = True

    def __init__(self, cipher, iv):
        self.cipher = cipher
        self.block_size = cipher.block_size
        if len(iv) != self.block_size:
            raise ValueError('IV must be %d bytes long' % self.block_size)
        self.vector = bytes(iv)
        self.pending = b''

    def process(self, data):
        stream = self.pending
        while len(stream) < len(data):
            self.vector = self.cipher.encrypt_block(self.vector)
            stream += self.vector
        self.pending = stream[len(data):]
        return xor(data, stream[:len(data)])

    encrypt = decrypt = process


class CFB(object):
    stream = True

    def __init__(self, cipher, iv, segment_bits=None):
        self.cipher = cipher
        self.block_size = cipher.block_size
        if len(iv) != self.block_size:
            raise ValueError('IV must be %d bytes long' % self.block_size)
        self.register = bytes(iv)
        self.segment = (segment_bits or 8 * self.block_size) // 8
        self.keystream = b''
        self.offset = self.segment

    def _transform(self, data, encrypting):
        if self.segment == self.block_size:
            output = bytearray()
            for value in data:
                if self.offset >= self.segment:
                    self.keystream = self.cipher.encrypt_block(self.register)
                    self.register = b''
                    self.offset = 0
                result = value ^ self.keystream[self.offset]
                self.register += bytes((result if encrypting else value,))
                self.offset += 1
                output.append(result)
            return bytes(output)
        output = bytearray()
        segment = self.segment
        for start in range(0, len(data), segment):
            chunk = data[start:start + segment]
            stream = self.cipher.encrypt_block(self.register)[:len(chunk)]
            result = xor(chunk, stream)
            feedback = result if encrypting else chunk
            self.register = (self.register + feedback)[len(feedback):]
            output.extend(result)
        return bytes(output)

    def encrypt(self, data):
        return self._transform(data, True)

    def decrypt(self, data):
        return self._transform(data, False)


_R = 0xe1 << 120


def _times_x(value):
    return (value >> 1) ^ _R if value & 1 else value >> 1


def _reduction_table():
    table = []
    for remainder in range(16):
        value = remainder
        for _step in range(4):
            value = _times_x(value)
        table.append(value)
    return tuple(table)


_LAST4 = _reduction_table()


class GHash(object):
    def __init__(self, key):
        hash_key = int.from_bytes(key, 'big')
        table = [0] * 16
        table[8] = hash_key
        table[4] = _times_x(table[8])
        table[2] = _times_x(table[4])
        table[1] = _times_x(table[2])
        for index in range(16):
            value = 0
            for bit in (8, 4, 2, 1):
                if index & bit:
                    value ^= table[bit]
            table[index] = value
        self.table = tuple(table)
        self.state = 0

    def _multiply(self, value):
        table = self.table
        last = _LAST4
        result = 0
        for shift in range(0, 128, 4):
            result = (result >> 4) ^ last[result & 0xf] ^ table[(value >> shift) & 0xf]
        return result

    def update(self, data):
        for index in range(0, len(data), 16):
            block = data[index:index + 16]
            if len(block) < 16:
                block = block + bytes(16 - len(block))
            self.state = self._multiply(self.state ^ int.from_bytes(block, 'big'))

    def digest(self):
        return self.state.to_bytes(16, 'big')


class GCM(object):
    def __init__(self, cipher, iv, tag_length=16):
        if cipher.block_size != 16:
            raise ValueError('GCM requires a 128-bit block cipher')
        if not iv:
            raise ValueError('IV must not be empty')
        self.cipher = cipher
        self.tag_length = tag_length
        self.hash_key = cipher.encrypt_block(bytes(16))
        if len(iv) == 12:
            self.initial = bytes(iv) + b'\x00\x00\x00\x01'
        else:
            ghash = GHash(self.hash_key)
            ghash.update(bytes(iv))
            ghash.update(bytes(8) + (8 * len(iv)).to_bytes(8, 'big'))
            self.initial = ghash.digest()

    def _counter_stream(self, data):
        if not data:
            return b''
        prefix = self.initial[:12]
        counter = int.from_bytes(self.initial[12:], 'big')
        blocks = bytearray()
        for _index in range((len(data) + 15) // 16):
            counter = (counter + 1) & 0xffffffff
            blocks.extend(prefix + counter.to_bytes(4, 'big'))
        return xor(data, self.cipher.encrypt_blocks(bytes(blocks)))

    def _tag(self, aad, ciphertext):
        ghash = GHash(self.hash_key)
        ghash.update(aad)
        ghash.update(ciphertext)
        ghash.update((8 * len(aad)).to_bytes(8, 'big') + (8 * len(ciphertext)).to_bytes(8, 'big'))
        return xor(self.cipher.encrypt_block(self.initial), ghash.digest())[:self.tag_length]

    def encrypt(self, plaintext, aad=b''):
        ciphertext = self._counter_stream(plaintext)
        return ciphertext + self._tag(aad, ciphertext)

    def decrypt(self, data, aad=b''):
        if len(data) < self.tag_length:
            raise PaddingError('ciphertext too short')
        ciphertext, tag = data[:-self.tag_length], data[-self.tag_length:]
        if not hmac.compare_digest(self._tag(aad, ciphertext), tag):
            raise PaddingError('mac check in GCM failed')
        return self._counter_stream(ciphertext)
