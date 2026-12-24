import random

from onegram.crypto import asn1

EC_OID = '1.2.840.10045.2.1'


class CryptoError(ValueError):
    pass


class Curve(object):
    def __init__(self, name, aliases, oid, p, a, b, gx, gy, n, h=1):
        self.name = name
        self.aliases = aliases
        self.oid = oid
        self.p = p
        self.a = a
        self.b = b
        self.gx = gx
        self.gy = gy
        self.n = n
        self.h = h
        self.size = (p.bit_length() + 7) // 8
        self._a_minus_3 = a % p == p - 3

    def contains(self, x, y):
        return 0 <= x < self.p and 0 <= y < self.p and (y * y - x * x * x - self.a * x - self.b) % self.p == 0

    def _double(self, point):
        x, y, z = point
        if not y or not z:
            return (0, 1, 0)
        p = self.p
        ysq = y * y % p
        s = 4 * x * ysq % p
        zz = z * z % p
        if self._a_minus_3:
            m = 3 * (x - zz) * (x + zz) % p
        else:
            m = (3 * x * x + self.a * zz * zz) % p
        nx = (m * m - 2 * s) % p
        ny = (m * (s - nx) - 8 * ysq * ysq) % p
        nz = 2 * y * z % p
        return (nx, ny, nz)

    def _add(self, left, right):
        if not left[2]:
            return right
        if not right[2]:
            return left
        p = self.p
        x1, y1, z1 = left
        x2, y2, z2 = right
        z1z1 = z1 * z1 % p
        z2z2 = z2 * z2 % p
        u1 = x1 * z2z2 % p
        u2 = x2 * z1z1 % p
        s1 = y1 * z2 * z2z2 % p
        s2 = y2 * z1 * z1z1 % p
        if u1 == u2:
            if s1 != s2:
                return (0, 1, 0)
            return self._double(left)
        h = (u2 - u1) % p
        r = (s2 - s1) % p
        hh = h * h % p
        hhh = h * hh % p
        v = u1 * hh % p
        nx = (r * r - hhh - 2 * v) % p
        ny = (r * (v - nx) - s1 * hhh) % p
        nz = h * z1 * z2 % p
        return (nx, ny, nz)

    def _add_affine(self, left, x2, y2):
        if not left[2]:
            return (x2, y2, 1)
        p = self.p
        x1, y1, z1 = left
        z1z1 = z1 * z1 % p
        u2 = x2 * z1z1 % p
        s2 = y2 * z1 * z1z1 % p
        if x1 == u2:
            if y1 != s2:
                return (0, 1, 0)
            return self._double(left)
        h = (u2 - x1) % p
        r = (s2 - y1) % p
        hh = h * h % p
        hhh = h * hh % p
        v = x1 * hh % p
        nx = (r * r - hhh - 2 * v) % p
        ny = (r * (v - nx) - y1 * hhh) % p
        nz = h * z1 % p
        return (nx, ny, nz)

    def multiply_add(self, first, second, point):
        first %= self.n
        second %= self.n
        generator = (self.gx, self.gy)
        both = self.add_points(generator, point)
        result = (0, 1, 0)
        for bit in range(max(first.bit_length(), second.bit_length()) - 1, -1, -1):
            result = self._double(result)
            selected = ((first >> bit) & 1, (second >> bit) & 1)
            if selected == (1, 1):
                addend = both
            elif selected == (1, 0):
                addend = generator
            elif selected == (0, 1):
                addend = point
            else:
                continue
            if addend is not None:
                result = self._add_affine(result, addend[0], addend[1])
        return self._affine(result)

    def _affine(self, point):
        x, y, z = point
        if not z:
            return None
        p = self.p
        inverse = pow(z, -1, p)
        inverse2 = inverse * inverse % p
        return (x * inverse2 % p, y * inverse2 * inverse % p)

    def multiply(self, scalar, point=None):
        if point is None:
            point = (self.gx, self.gy)
        scalar %= self.n
        if not scalar:
            return None
        result = (0, 1, 0)
        addend = (point[0], point[1], 1)
        while scalar:
            if scalar & 1:
                result = self._add(result, addend)
            addend = self._double(addend)
            scalar >>= 1
        return self._affine(result)

    def add_points(self, left, right):
        if left is None:
            return right
        if right is None:
            return left
        return self._affine(self._add((left[0], left[1], 1), (right[0], right[1], 1)))

    def encode_point(self, point, compressed=False):
        x, y = point
        if compressed:
            return bytes((2 | (y & 1),)) + x.to_bytes(self.size, 'big')
        return b'\x04' + x.to_bytes(self.size, 'big') + y.to_bytes(self.size, 'big')

    def decode_point(self, data):
        if not data:
            raise CryptoError('empty point encoding')
        if data[0] == 4 and len(data) == 1 + 2 * self.size:
            x = int.from_bytes(data[1:1 + self.size], 'big')
            y = int.from_bytes(data[1 + self.size:], 'big')
        elif data[0] in (2, 3) and len(data) == 1 + self.size:
            x = int.from_bytes(data[1:], 'big')
            right = (x * x * x + self.a * x + self.b) % self.p
            y = pow(right, (self.p + 1) // 4, self.p) if self.p % 4 == 3 else _sqrt_mod(right, self.p)
            if y is None or y * y % self.p != right:
                raise CryptoError('invalid compressed point')
            if (y & 1) != (data[0] & 1):
                y = self.p - y
        else:
            raise CryptoError('unsupported point encoding')
        if not self.contains(x, y):
            raise CryptoError('point is not on the curve')
        return (x, y)


def _sqrt_mod(value, prime):
    if value == 0:
        return 0
    if pow(value, (prime - 1) // 2, prime) != 1:
        return None
    q = prime - 1
    s = 0
    while q % 2 == 0:
        q //= 2
        s += 1
    z = 2
    while pow(z, (prime - 1) // 2, prime) != prime - 1:
        z += 1
    m, c, t, r = s, pow(z, q, prime), pow(value, q, prime), pow(value, (q + 1) // 2, prime)
    while t != 1:
        i = 1
        t2 = t * t % prime
        while t2 != 1:
            t2 = t2 * t2 % prime
            i += 1
        b = pow(c, 1 << (m - i - 1), prime)
        m, c, t, r = i, b * b % prime, t * b * b % prime, r * b % prime
    return r


CURVES = (
    Curve('secp256r1', ('prime256v1', 'P-256', 'NIST P-256'), '1.2.840.10045.3.1.7',
          0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff,
          0xffffffff00000001000000000000000000000000fffffffffffffffffffffffc,
          0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b,
          0x6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296,
          0x4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5,
          0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551),
    Curve('secp384r1', ('P-384', 'NIST P-384'), '1.3.132.0.34',
          0xfffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000ffffffff,
          0xfffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000fffffffc,
          0xb3312fa7e23ee7e4988e056be3f82d19181d9c6efe8141120314088f5013875ac656398d8a2ed19d2a85c8edd3ec2aef,
          0xaa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741e082542a385502f25dbf55296c3a545e3872760ab7,
          0x3617de4a96262c6f5d9e98bf9292dc29f8f41dbd289a147ce9da3113b5f0b8c00a60b1ce1d7e819d7a431d7c90ea0e5f,
          0xffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973),
    Curve('secp521r1', ('P-521', 'NIST P-521'), '1.3.132.0.35',
          (1 << 521) - 1,
          (1 << 521) - 4,
          0x0051953eb9618e1c9a1f929a21a0b68540eea2da725b99b315f3b8b489918ef109e156193951ec7e937b1652c0bd3bb1bf073573df883d2c34f1ef451fd46b503f00,
          0x00c6858e06b70404e9cd9e3ecb662395b4429c648139053fb521f828af606b4d3dbaa14b5e77efe75928fe1dc127a2ffa8de3348b3c1856a429bf97e7e31c2e5bd66,
          0x011839296a789a3bc0045c8a5fb42c7d1bd998f54449579b446817afbd17273e662c97ee72995ef42640c550b9013fad0761353c7086a272c24088be94769fd16650,
          0x01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e91386409),
    Curve('secp256k1', (), '1.3.132.0.10',
          0xfffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f,
          0,
          7,
          0x79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798,
          0x483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8,
          0xfffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141),
    Curve('secp224r1', ('P-224', 'NIST P-224'), '1.3.132.0.33',
          0xffffffffffffffffffffffffffffffff000000000000000000000001,
          0xfffffffffffffffffffffffffffffffefffffffffffffffffffffffe,
          0xb4050a850c04b3abf54132565044b0b7d7bfd8ba270b39432355ffb4,
          0xb70e0cbd6bb4bf7f321390b94a03c1d356c21122343280d6115c1d21,
          0xbd376388b5f723fb4c22dfe6cd4375a05a07476444d5819985007e34,
          0xffffffffffffffffffffffffffff16a2e0b8f03e13dd29455c5c2a3d),
)


def curve_by_name(name):
    key = str(name).lower()
    for curve in CURVES:
        if curve.name == key or key in (alias.lower() for alias in curve.aliases):
            return curve
    return None


def curve_by_oid(identifier):
    for curve in CURVES:
        if curve.oid == identifier:
            return curve
    return None


def curve_by_parameters(p, a, b, gx, gy, n):
    for curve in CURVES:
        if (curve.p, curve.a % curve.p, curve.b, curve.gx, curve.gy, curve.n) == (p, a % p, b, gx, gy, n):
            return curve
    return None


def curve_by_size(bits):
    for curve in CURVES:
        if curve.p.bit_length() == bits and not curve.name.endswith('k1'):
            return curve
    return None


class PublicKey(object):
    def __init__(self, curve, point):
        self.curve = curve
        self.point = point

    def spki(self):
        return asn1.sequence(asn1.algorithm(EC_OID, asn1.oid(self.curve.oid)), asn1.bit_string(self.curve.encode_point(self.point)))


class PrivateKey(object):
    def __init__(self, curve, scalar, point=None):
        self.curve = curve
        self.d = int(scalar)
        self._point = point

    @property
    def point(self):
        if self._point is None:
            self._point = self.curve.multiply(self.d)
        return self._point

    def public(self):
        return PublicKey(self.curve, self.point)

    def pkcs8(self):
        inner = asn1.sequence(asn1.integer(1), asn1.octet_string(self.d.to_bytes(self.curve.size, 'big')),
                              asn1.explicit(1, asn1.bit_string(self.curve.encode_point(self.point))))
        return asn1.sequence(asn1.integer(0), asn1.algorithm(EC_OID, asn1.oid(self.curve.oid)), asn1.octet_string(inner))


def generate(curve, generator=None):
    generator = generator or random.SystemRandom()
    scalar = generator.randrange(1, curve.n)
    return PrivateKey(curve, scalar)


def _truncate(curve, digest):
    value = int.from_bytes(digest, 'big')
    excess = len(digest) * 8 - curve.n.bit_length()
    if excess > 0:
        value >>= excess
    return value


def sign(key, digest, generator=None):
    curve = key.curve
    generator = generator or random.SystemRandom()
    value = _truncate(curve, digest)
    while True:
        nonce = generator.randrange(1, curve.n)
        point = curve.multiply(nonce)
        r = point[0] % curve.n
        if not r:
            continue
        s = pow(nonce, -1, curve.n) * (value + r * key.d) % curve.n
        if s:
            return r, s


def verify(key, digest, r, s):
    curve = key.curve
    if not (0 < r < curve.n and 0 < s < curve.n):
        return False
    value = _truncate(curve, digest)
    inverse = pow(s, -1, curve.n)
    point = curve.multiply_add(value * inverse % curve.n, r * inverse % curve.n, key.point)
    return point is not None and point[0] % curve.n == r


def encode_signature(r, s):
    return asn1.sequence(asn1.integer(r), asn1.integer(s))


def decode_signature(data):
    parts = asn1.decode(data).children()
    if len(parts) != 2:
        raise CryptoError('invalid signature encoding')
    return parts[0].integer(), parts[1].integer()


def agree(private, public):
    if private.curve is not public.curve:
        raise CryptoError('keys are on different curves')
    point = private.curve.multiply(private.d, public.point)
    if point is None:
        raise CryptoError('shared secret is the point at infinity')
    return point[0].to_bytes(private.curve.size, 'big')

