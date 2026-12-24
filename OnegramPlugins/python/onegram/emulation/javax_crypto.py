import base64
import hashlib
import hmac
import json
import os
import threading
import time

from onegram import jcollections, jvm
from onegram.crypto import asn1, chacha, ec, modes, rsa
from onegram.crypto.aes import AES
from onegram.crypto.des import DES, TripleDES
from onegram.emulation import java_io, java_nio, java_security, native_keychain
from onegram.emulation.java_io import FilterInputStream, FilterOutputStream, read_bytes, store_bytes
from onegram.emulation.java_security import (AlgorithmParameterSpec, AlgorithmParameters, GeneralSecurityException, InvalidAlgorithmParameterException,
                                             InvalidKeyException, Key, KeySpec, PrivateKey, PublicKey, _array, _big, _bytes, _range_bytes, _require,
                                             lookup_service, register_service)
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _crypto_exception(name, base):
    return jvm.register(type(name.rsplit('.', 1)[-1], (base,), {'java_name': name, '__module__': __name__}), name)


NoSuchPaddingException = _crypto_exception('javax.crypto.NoSuchPaddingException', GeneralSecurityException)
IllegalBlockSizeException = _crypto_exception('javax.crypto.IllegalBlockSizeException', GeneralSecurityException)
BadPaddingException = _crypto_exception('javax.crypto.BadPaddingException', GeneralSecurityException)
AEADBadTagException = _crypto_exception('javax.crypto.AEADBadTagException', BadPaddingException)
ShortBufferException = _crypto_exception('javax.crypto.ShortBufferException', GeneralSecurityException)
ExemptionMechanismException = _crypto_exception('javax.crypto.ExemptionMechanismException', GeneralSecurityException)
KeyPermanentlyInvalidatedException = _crypto_exception('android.security.keystore.KeyPermanentlyInvalidatedException', InvalidKeyException)
UserNotAuthenticatedException = _crypto_exception('android.security.keystore.UserNotAuthenticatedException', InvalidKeyException)
StrongBoxUnavailableException = _crypto_exception('android.security.keystore.StrongBoxUnavailableException', java_security.ProviderException)
KeyExpiredException = _crypto_exception('android.security.keystore.KeyExpiredException', InvalidKeyException)
KeyNotYetValidException = _crypto_exception('android.security.keystore.KeyNotYetValidException', InvalidKeyException)

_BAD_DECRYPT = 'error:1e000065:Cipher functions:OPENSSL_internal:BAD_DECRYPT'
_NOT_MULTIPLE = 'error:1e00006a:Cipher functions:OPENSSL_internal:DATA_NOT_MULTIPLE_OF_BLOCK_LENGTH'


@java_interface('javax.security.auth.Destroyable')
class Destroyable(JavaObject):
    def destroy(self):
        raise java_security.DestroyFailedException()

    def isDestroyed(self):
        return False


@java_interface('javax.crypto.SecretKey')
class SecretKey(Key, Destroyable):
    pass


def _signed_hash(key, algorithm):
    value = 0
    for index in range(1, len(key)):
        byte = key[index] - 256 if key[index] > 127 else key[index]
        value = jcollections._int32(value + byte * index)
    name = 'desede' if algorithm.lower() == 'tripledes' else algorithm.lower()
    return jcollections._int32(value ^ jcollections._string_hash(name))


@java_class('javax.crypto.spec.SecretKeySpec')
class SecretKeySpec(KeySpec, SecretKey):
    def __init__(self, key, *arguments):
        if key is None or not arguments or arguments[-1] is None:
            raise _exc('java.lang.IllegalArgumentException', 'Missing argument')
        data = _bytes(key)
        if len(arguments) == 3:
            offset, length = int(arguments[0]), int(arguments[1])
            if offset < 0 or length < 0:
                raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'offset/len are negative')
            if len(data) - offset < length:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid offset/length combination')
            data = data[offset:offset + length]
        if not data:
            raise _exc('java.lang.IllegalArgumentException', 'Empty key')
        self._key = data
        self._algorithm = str(arguments[-1])

    def getAlgorithm(self):
        return self._algorithm

    def getFormat(self):
        return 'RAW'

    def getEncoded(self):
        return _array(self._key)

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, SecretKey):
            return False
        algorithm = other.getAlgorithm()
        if algorithm is None:
            return False
        same = algorithm.lower() == self._algorithm.lower() or (algorithm.lower() in ('desede', 'tripledes') and self._algorithm.lower() in ('desede', 'tripledes'))
        encoded = other.getEncoded()
        return same and encoded is not None and hmac.compare_digest(_bytes(encoded), self._key)

    def hashCode(self):
        return _signed_hash(self._key, self._algorithm)


@java_class('javax.crypto.spec.IvParameterSpec')
class IvParameterSpec(AlgorithmParameterSpec):
    def __init__(self, iv, *arguments):
        if iv is None:
            raise _exc('java.lang.IllegalArgumentException', 'IV missing')
        data = _bytes(iv)
        if arguments:
            offset, length = int(arguments[0]), int(arguments[1])
            if len(data) - offset < length:
                raise _exc('java.lang.IllegalArgumentException', 'IV buffer too short for given offset/length combination')
            if length < 0:
                raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'len is negative')
            data = data[offset:offset + length]
        self._iv = data

    def getIV(self):
        return _array(self._iv)


@java_class('javax.crypto.spec.GCMParameterSpec')
class GCMParameterSpec(AlgorithmParameterSpec):
    def __init__(self, length, iv, *arguments):
        length = int(length)
        if length < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Length argument is negative')
        if iv is None:
            raise _exc('java.lang.IllegalArgumentException', 'src array is null')
        data = _bytes(iv)
        if arguments:
            offset, size = int(arguments[0]), int(arguments[1])
            if offset < 0 or size < 0 or offset + size > len(data):
                raise _exc('java.lang.IllegalArgumentException', 'Invalid buffer arguments')
            data = data[offset:offset + size]
        self._length = length
        self._iv = data

    def getTLen(self):
        return self._length

    def getIV(self):
        return _array(self._iv)


@java_class('javax.crypto.spec.ChaCha20ParameterSpec')
class ChaCha20ParameterSpec(AlgorithmParameterSpec):
    def __init__(self, nonce, counter):
        data = _bytes(_require(nonce, 'Nonce must be non-null'))
        if len(data) != 12:
            raise _exc('java.lang.IllegalArgumentException', 'Nonce must be 12-bytes in length')
        self._nonce = data
        self._counter = int(counter)

    def getNonce(self):
        return _array(self._nonce)

    def getCounter(self):
        return self._counter


@java_class('javax.crypto.spec.PSource')
class PSource(JavaObject):
    def __init__(self, algorithm):
        self._algorithm = str(_require(algorithm, 'pSource algorithm is null'))

    def getAlgorithm(self):
        return self._algorithm


@java_class('javax.crypto.spec.PSource$PSpecified')
class _PSpecified(PSource):
    def __init__(self, value):
        PSource.__init__(self, 'PSpecified')
        self._value = _bytes(_require(value, 'pSource is null'))

    def getValue(self):
        return _array(self._value)


PSource.PSpecified = _PSpecified
_PSpecified.DEFAULT = _PSpecified(b'')


@java_class('javax.crypto.spec.OAEPParameterSpec')
class OAEPParameterSpec(AlgorithmParameterSpec):
    def __init__(self, digest, mgf, mgf_parameters, source):
        self._digest = str(_require(digest, 'digest algorithm is null'))
        self._mgf = str(_require(mgf, 'mask generation function algorithm is null'))
        self._mgf_parameters = mgf_parameters
        self._source = _require(source, 'source of the encoding input is null')

    def getDigestAlgorithm(self):
        return self._digest

    def getMGFAlgorithm(self):
        return self._mgf

    def getMGFParameters(self):
        return self._mgf_parameters

    def getPSource(self):
        return self._source


OAEPParameterSpec.DEFAULT = OAEPParameterSpec('SHA-1', 'MGF1', java_security.MGF1ParameterSpec.SHA1, _PSpecified.DEFAULT)


@java_class('javax.crypto.spec.PBEKeySpec')
class PBEKeySpec(KeySpec):
    def __init__(self, password, *arguments):
        self._password = list(password) if password is not None else []
        self._salt = None
        self._iterations = 0
        self._length = 0
        if arguments:
            salt = arguments[0]
            if salt is None:
                raise _exc('java.lang.NullPointerException', 'the salt parameter must be non-null')
            if len(salt) == 0:
                raise _exc('java.lang.IllegalArgumentException', 'the salt parameter must be non-empty')
            if int(arguments[1]) <= 0:
                raise _exc('java.lang.IllegalArgumentException', 'invalid iterationCount value')
            self._salt = _bytes(salt)
            self._iterations = int(arguments[1])
            if len(arguments) > 2:
                if int(arguments[2]) <= 0:
                    raise _exc('java.lang.IllegalArgumentException', 'invalid keyLength value')
                self._length = int(arguments[2])

    def getPassword(self):
        if self._password is None:
            raise _exc('java.lang.IllegalStateException', 'password has been cleared')
        return jvm.array_type('char')(list(self._password))

    def clearPassword(self):
        self._password = None

    def getSalt(self):
        return _array(self._salt) if self._salt is not None else None

    def getIterationCount(self):
        return self._iterations

    def getKeyLength(self):
        return self._length


@java_class('javax.crypto.spec.PBEParameterSpec')
class PBEParameterSpec(AlgorithmParameterSpec):
    def __init__(self, salt, iterations, *parameters):
        self._salt = _bytes(salt)
        self._iterations = int(iterations)
        self._parameters = parameters[0] if parameters else None

    def getSalt(self):
        return _array(self._salt)

    def getIterationCount(self):
        return self._iterations

    def getParameterSpec(self):
        return self._parameters


_WEAK_DES = tuple(bytes.fromhex(value) for value in (
    '0101010101010101', 'fefefefefefefefe', '1f1f1f1f0e0e0e0e', 'e0e0e0e0f1f1f1f1', '01fe01fe01fe01fe', 'fe01fe01fe01fe01',
    '1fe01fe00ef10ef1', 'e01fe01ff10ef10e', '01e001e001f101f1', 'e001e001f101f101', '1ffe1ffe0efe0efe', 'fe1ffe1ffe0efe0e',
    '011f011f010e010e', '1f011f010e010e01', 'e0fee0fef1fef1fe', 'fee0fee0fef1fef1'))


def _parity_ok(data):
    return all(bin(value).count('1') % 2 == 1 for value in data)


@java_class('javax.crypto.spec.DESKeySpec')
class DESKeySpec(KeySpec):
    DES_KEY_LEN = 8

    def __init__(self, key, offset=0):
        data = _bytes(_require(key))
        if len(data) - int(offset) < 8:
            raise InvalidKeyException('Wrong key size')
        self._key = data[int(offset):int(offset) + 8]

    def getKey(self):
        return _array(self._key)

    @staticmethod
    def isParityAdjusted(key, offset):
        data = _bytes(_require(key))
        if len(data) - int(offset) < 8:
            raise InvalidKeyException('Wrong key size')
        return _parity_ok(data[int(offset):int(offset) + 8])

    @staticmethod
    def isWeak(key, offset):
        data = _bytes(_require(key))
        if len(data) - int(offset) < 8:
            raise InvalidKeyException('Wrong key size')
        return data[int(offset):int(offset) + 8] in _WEAK_DES


@java_class('javax.crypto.spec.DESedeKeySpec')
class DESedeKeySpec(KeySpec):
    DES_EDE_KEY_LEN = 24

    def __init__(self, key, offset=0):
        data = _bytes(_require(key))
        if len(data) - int(offset) < 24:
            raise InvalidKeyException('Wrong key size')
        self._key = data[int(offset):int(offset) + 24]

    def getKey(self):
        return _array(self._key)

    @staticmethod
    def isParityAdjusted(key, offset):
        data = _bytes(_require(key))
        if len(data) - int(offset) < 24:
            raise InvalidKeyException('Wrong key size')
        return _parity_ok(data[int(offset):int(offset) + 24])


def _with_parity(data):
    output = bytearray()
    for value in data:
        value &= 0xfe
        output.append(value | (0 if bin(value).count('1') % 2 else 1))
    return bytes(output)


class _RC4(object):
    def __init__(self, key):
        state = list(range(256))
        index = 0
        for position in range(256):
            index = (index + state[position] + key[position % len(key)]) & 0xff
            state[position], state[index] = state[index], state[position]
        self.state = state
        self.i = 0
        self.j = 0

    def process(self, data):
        state = self.state
        i, j = self.i, self.j
        output = bytearray(len(data))
        for position, value in enumerate(data):
            i = (i + 1) & 0xff
            j = (j + state[i]) & 0xff
            state[i], state[j] = state[j], state[i]
            output[position] = value ^ state[(state[i] + state[j]) & 0xff]
        self.i, self.j = i, j
        return bytes(output)


_BLOCK_CIPHERS = {'AES': (AES, 16), 'DESEDE': (TripleDES, 8), 'DES': (DES, 8)}
_BLOCK_MODES = ('ECB', 'CBC', 'CTR', 'GCM', 'CFB', 'CFB8', 'CFB128', 'OFB', 'GCM-SIV', 'NONE')


def _parse_transformation(transformation):
    if transformation is None:
        raise NoSuchPaddingException('No transformation given')
    parts = str(transformation).split('/')
    if len(parts) not in (1, 3) or not all(parts):
        raise java_security.NoSuchAlgorithmException('Invalid transformation format:' + str(transformation))
    algorithm = parts[0].upper()
    size = None
    if algorithm.startswith('AES_') and algorithm[4:].isdigit():
        size = int(algorithm[4:]) // 8
        algorithm = 'AES'
    if algorithm == 'TRIPLEDES':
        algorithm = 'DESEDE'
    if algorithm in ('ARC4', 'RC4', 'ARCFOUR'):
        algorithm = 'ARC4'
    defaults = {'AES': ('ECB', 'PKCS5PADDING'), 'DESEDE': ('ECB', 'PKCS5PADDING'), 'DES': ('ECB', 'PKCS5PADDING'), 'RSA': ('ECB', 'NOPADDING'),
                'ARC4': ('NONE', 'NOPADDING'), 'CHACHA20': ('NONE', 'NOPADDING')}
    if algorithm not in defaults:
        raise java_security.NoSuchAlgorithmException('Cannot find any provider supporting ' + str(transformation))
    mode, padding = (parts[1].upper(), parts[2].upper()) if len(parts) == 3 else defaults[algorithm]
    if padding == 'PKCS7PADDING':
        padding = 'PKCS5PADDING'
    if algorithm in _BLOCK_CIPHERS:
        if mode not in ('ECB', 'CBC', 'CTR', 'GCM', 'CFB', 'CFB8', 'CFB128', 'OFB'):
            raise java_security.NoSuchAlgorithmException('Cannot find any provider supporting ' + str(transformation))
        if algorithm != 'AES' and mode in ('CTR', 'GCM'):
            raise java_security.NoSuchAlgorithmException('Cannot find any provider supporting ' + str(transformation))
        if mode in ('CTR', 'GCM', 'CFB', 'CFB8', 'CFB128', 'OFB') and padding != 'NOPADDING':
            raise NoSuchPaddingException('Unsupported padding ' + parts[2] if len(parts) == 3 else padding)
        if padding not in ('NOPADDING', 'PKCS5PADDING', 'ISO10126PADDING'):
            raise NoSuchPaddingException('Unsupported padding ' + padding)
    elif algorithm == 'RSA':
        if mode not in ('ECB', 'NONE'):
            raise java_security.NoSuchAlgorithmException('Cannot find any provider supporting ' + str(transformation))
        if padding not in ('NOPADDING', 'PKCS1PADDING', 'OAEPPADDING') and not (padding.startswith('OAEPWITH') and padding.endswith('ANDMGF1PADDING')):
            raise NoSuchPaddingException('Unsupported padding ' + padding)
    elif algorithm == 'CHACHA20':
        if (mode, padding) not in (('NONE', 'NOPADDING'), ('POLY1305', 'NOPADDING')):
            raise java_security.NoSuchAlgorithmException('Cannot find any provider supporting ' + str(transformation))
    elif algorithm == 'ARC4':
        if (mode, padding) != ('NONE', 'NOPADDING') and (mode, padding) != ('ECB', 'NOPADDING'):
            raise java_security.NoSuchAlgorithmException('Cannot find any provider supporting ' + str(transformation))
    return algorithm, mode, padding, size


@java_class('javax.crypto.CipherSpi')
class CipherSpi(JavaObject):
    pass


@java_class('javax.crypto.Cipher')
class Cipher(JavaObject):
    ENCRYPT_MODE = 1
    DECRYPT_MODE = 2
    WRAP_MODE = 3
    UNWRAP_MODE = 4
    PUBLIC_KEY = 1
    PRIVATE_KEY = 2
    SECRET_KEY = 3

    def __init__(self, transformation, provider=None):
        self._transformation = str(transformation)
        self._algorithm, self._mode, self._padding, self._key_size = _parse_transformation(transformation)
        self._provider = provider
        self._opmode = 0
        self._engine = None
        self._iv = None
        self._tag_length = 16
        self._oaep = None
        self._key = None
        self._native = None
        self._spent = False

    @staticmethod
    def getInstance(transformation, *provider):
        algorithm = _parse_transformation(transformation)[0]
        _canonical, _factory, owner = lookup_service('Cipher', algorithm, provider[0] if provider else None)
        return Cipher(transformation, owner)

    @staticmethod
    def getMaxAllowedKeyLength(transformation):
        _parse_transformation(transformation)
        return 2147483647

    @staticmethod
    def getMaxAllowedParameterSpec(transformation):
        return None

    def getAlgorithm(self):
        return self._transformation

    def getProvider(self):
        return self._provider

    def getExemptionMechanism(self):
        return None

    def getBlockSize(self):
        if self._algorithm in _BLOCK_CIPHERS:
            return _BLOCK_CIPHERS[self._algorithm][1]
        return 0

    def getIV(self):
        return _array(self._iv) if self._iv is not None else None

    def _require_initialized(self):
        if not self._opmode:
            raise _exc('java.lang.IllegalStateException', 'Cipher not initialized')

    def _random_iv(self, size, source):
        if source is not None:
            buffer = jvm.array_type('byte')(size)
            source.nextBytes(buffer)
            return _bytes(buffer)
        return os.urandom(size)

    def init(self, opmode, key, *arguments):
        opmode = int(opmode)
        if opmode not in (1, 2, 3, 4):
            raise _exc('java.security.InvalidParameterException', 'Invalid operation mode')
        parameters = None
        source = None
        for argument in arguments:
            if isinstance(argument, java_security.SecureRandom) or (hasattr(argument, 'nextBytes') and not isinstance(argument, AlgorithmParameterSpec)):
                source = argument
            elif argument is not None:
                parameters = argument
        if isinstance(parameters, AlgorithmParameters):
            parameters = self._spec_from(parameters)
        if key is not None and hasattr(key, 'getPublicKey') and not isinstance(key, Key):
            certificate = key
            usage = certificate.getKeyUsage() if hasattr(certificate, 'getKeyUsage') else None
            if usage is not None and opmode in (1, 3) and not (usage[2] or usage[3]):
                raise InvalidKeyException('Wrong key usage')
            key = certificate.getPublicKey()
        if key is None:
            raise InvalidKeyException('key == null')
        self._spent = False
        if self._algorithm == 'RSA':
            self._init_rsa(opmode, key, parameters)
        else:
            self._init_symmetric(opmode, key, parameters, source)
        self._opmode = opmode
        self._key = key

    def _spec_from(self, parameters):
        for target in (GCMParameterSpec, IvParameterSpec, OAEPParameterSpec, ChaCha20ParameterSpec):
            try:
                return parameters.getParameterSpec(target)
            except java_security.InvalidParameterSpecException:
                continue
        raise InvalidAlgorithmParameterException('Unsupported parameters')

    def _key_bytes(self, key):
        keystore = getattr(key, '_keystore_entry', None)
        if keystore is not None:
            return keystore_material(key)
        if not isinstance(key, SecretKey) and not (isinstance(key, Key) and key.getFormat() == 'RAW'):
            raise InvalidKeyException('Unsupported key: ' + jcollections.jstr(key))
        encoded = key.getEncoded()
        if encoded is None:
            raise InvalidKeyException('key.getEncoded() == null')
        return _bytes(encoded)

    def _init_symmetric(self, opmode, key, parameters, source):
        material = self._key_bytes(key)
        encrypting = opmode in (1, 3)
        keystore = getattr(key, '_keystore_entry', None)
        if keystore is not None:
            check_keystore_usage(keystore, 'encrypt' if encrypting else 'decrypt', self._mode, self._padding, parameters)
        if self._algorithm == 'ARC4':
            self._engine = _StreamEngine(_RC4(material).process)
            self._iv = None
            return
        if self._algorithm == 'CHACHA20':
            if len(material) != 32:
                raise InvalidKeyException('Unsupported key size: %d bytes' % len(material))
            nonce = None
            counter = 0
            if isinstance(parameters, ChaCha20ParameterSpec):
                if self._mode == 'POLY1305':
                    raise InvalidAlgorithmParameterException('ChaCha20-Poly1305 requires IvParameterSpec')
                nonce = _bytes(parameters.getNonce())
                counter = parameters.getCounter()
            elif isinstance(parameters, IvParameterSpec):
                nonce = _bytes(parameters.getIV())
            elif parameters is not None:
                raise InvalidAlgorithmParameterException('Unsupported parameter: ' + jcollections.jstr(parameters))
            if nonce is None:
                if not encrypting:
                    raise InvalidAlgorithmParameterException('IV must be specified when decrypting')
                nonce = self._random_iv(12, source)
            if len(nonce) != 12:
                raise InvalidAlgorithmParameterException('Nonce must be 12 bytes')
            self._iv = nonce
            self._material = material
            self._counter = counter
            if self._mode == 'POLY1305':
                self._engine = _AeadEngine(chacha.ChaCha20Poly1305(material, nonce), encrypting)
            else:
                self._engine = _StreamEngine(chacha.ChaCha20(material, nonce, counter).process)
            return
        factory, block_size = _BLOCK_CIPHERS[self._algorithm]
        if self._algorithm == 'AES' and len(material) not in (16, 24, 32):
            raise InvalidKeyException('Unsupported key size: %d bytes' % len(material))
        if self._key_size is not None and len(material) != self._key_size:
            raise InvalidKeyException('Unsupported key size: %d bytes (must be %d)' % (len(material), self._key_size))
        if self._algorithm == 'DESEDE' and len(material) not in (16, 24):
            raise InvalidKeyException('Invalid key length: %d bytes' % len(material))
        if self._algorithm == 'DES' and len(material) < 8:
            raise InvalidKeyException('Invalid key length: %d bytes' % len(material))
        cipher = factory(material)
        if self._mode == 'ECB':
            if parameters is not None and not isinstance(parameters, IvParameterSpec):
                raise InvalidAlgorithmParameterException('ECB mode cannot use IV')
            self._iv = None
            self._engine = _BlockEngine(modes.ECB(cipher), encrypting, self._padding)
            return
        if self._mode == 'GCM':
            if parameters is None:
                if not encrypting:
                    raise InvalidAlgorithmParameterException('IV must be specified when decrypting')
                iv = self._random_iv(12, source)
                tag = 128
            elif isinstance(parameters, GCMParameterSpec):
                iv = _bytes(parameters.getIV())
                tag = parameters.getTLen()
            elif isinstance(parameters, IvParameterSpec):
                iv = _bytes(parameters.getIV())
                tag = 128
            else:
                raise InvalidAlgorithmParameterException('Unsupported parameter: ' + jcollections.jstr(parameters))
            if tag not in (96, 104, 112, 120, 128, 64, 32):
                raise InvalidAlgorithmParameterException('Unsupported MAC length: %d' % tag)
            if not iv:
                raise InvalidAlgorithmParameterException('IV must not be empty')
            self._iv = iv
            self._tag_length = tag // 8
            self._engine = _AeadEngine(modes.GCM(cipher, iv, tag // 8), encrypting)
            return
        if parameters is None:
            if not encrypting:
                raise InvalidAlgorithmParameterException('IV must be specified in %s mode' % self._mode)
            iv = self._random_iv(block_size, source)
        elif isinstance(parameters, IvParameterSpec):
            iv = _bytes(parameters.getIV())
        else:
            raise InvalidAlgorithmParameterException('Unsupported parameter: ' + jcollections.jstr(parameters))
        if len(iv) != block_size:
            raise InvalidAlgorithmParameterException('expected IV length of %d but was %d' % (block_size, len(iv)))
        self._iv = iv
        self._cipher_core = cipher
        self._encrypting = encrypting
        if self._mode == 'CBC':
            self._engine = _BlockEngine(modes.CBC(cipher, iv), encrypting, self._padding)
        else:
            self._engine = self._stream_mode(cipher, iv, encrypting)

    def _stream_mode(self, cipher, iv, encrypting):
        if self._mode == 'CTR':
            return _StreamEngine(modes.CTR(cipher, iv).process)
        if self._mode == 'OFB':
            return _StreamEngine(modes.OFB(cipher, iv).process)
        feedback = modes.CFB(cipher, iv, 8 if self._mode == 'CFB8' else None)
        return _StreamEngine(feedback.encrypt if encrypting else feedback.decrypt)

    def _init_rsa(self, opmode, key, parameters):
        private = isinstance(key, PrivateKey)
        if not private and not isinstance(key, PublicKey):
            raise InvalidKeyException('Unsupported key type: ' + jcollections.jstr(key))
        keystore = getattr(key, '_keystore_entry', None)
        if keystore is not None:
            check_keystore_usage(keystore, 'decrypt' if opmode in (2, 4) else 'encrypt', 'ECB', self._padding, parameters)
        native = java_security.native_key(key, private)
        if not isinstance(native, (rsa.PublicKey, rsa.PrivateKey)):
            raise InvalidKeyException('Unsupported key algorithm: ' + key.getAlgorithm())
        self._native = native
        self._iv = None
        if self._padding.startswith('OAEP'):
            if self._padding == 'OAEPPADDING':
                spec = parameters if isinstance(parameters, OAEPParameterSpec) else OAEPParameterSpec.DEFAULT
            else:
                digest = self._padding[8:-14]
                canonical = java_security.canonical_hash(digest)
                if canonical is None:
                    raise NoSuchPaddingException('Unsupported OAEP digest ' + digest)
                if isinstance(parameters, OAEPParameterSpec):
                    spec = parameters
                else:
                    spec = OAEPParameterSpec(canonical, 'MGF1', java_security.MGF1ParameterSpec(canonical), _PSpecified.DEFAULT)
            if parameters is not None and not isinstance(parameters, OAEPParameterSpec):
                raise InvalidAlgorithmParameterException('Only OAEPParameterSpec accepted in OAEP mode')
            digest = java_security.hash_name(spec.getDigestAlgorithm())
            mgf = java_security.hash_name(spec.getMGFParameters().getDigestAlgorithm()) if spec.getMGFParameters() is not None else 'sha1'
            if digest is None or mgf is None:
                raise InvalidAlgorithmParameterException('Unsupported OAEP digest')
            source = spec.getPSource()
            label = _bytes(source.getValue()) if isinstance(source, _PSpecified) else b''
            self._oaep = (digest, mgf, label)
        elif parameters is not None:
            raise InvalidAlgorithmParameterException('unknown param type: ' + type(parameters).__javaclass__.getName())
        self._engine = _RsaEngine(self)

    def getParameters(self):
        if self._algorithm == 'RSA':
            if self._oaep is None:
                return None
            parameters = AlgorithmParameters.getInstance('OAEP')
            parameters.init(OAEPParameterSpec(*_oaep_spec_arguments(self._oaep)))
            return parameters
        if self._iv is None:
            return None
        if self._mode == 'GCM':
            parameters = AlgorithmParameters.getInstance('GCM')
            parameters.init(GCMParameterSpec(self._tag_length * 8, _array(self._iv)))
            return parameters
        parameters = AlgorithmParameters.getInstance('ChaCha20' if self._algorithm == 'CHACHA20' else ('DESede' if self._algorithm == 'DESEDE' else self._algorithm))
        parameters.init(IvParameterSpec(_array(self._iv)))
        return parameters

    def getOutputSize(self, length):
        self._require_initialized()
        length = int(length)
        if length < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Input size must be equal to or greater than zero')
        return self._engine.output_size(length)

    def _check_spent(self):
        if self._spent:
            raise _exc('java.lang.IllegalStateException', 'Cipher must be reinitialized before reuse when encrypting with AEAD modes')

    def update(self, *arguments):
        self._require_initialized()
        self._check_spent()
        if self._opmode in (3, 4):
            raise _exc('java.lang.IllegalStateException', 'Cipher not initialized for encryption/decryption')
        if len(arguments) == 2 and isinstance(arguments[0], java_nio.ByteBuffer):
            data = java_nio.take_bytes(arguments[0], arguments[0].remaining())
            return _put_output(arguments[1], self._engine.update(data))
        if len(arguments) >= 4:
            data = _range_bytes(arguments[:3])
            result = self._engine_output(self._engine.update(data), arguments[3], int(arguments[4]) if len(arguments) > 4 else 0)
            return result
        data = _range_bytes(arguments)
        if not data:
            return None
        return _array(self._engine.update(data))

    def _engine_output(self, data, buffer, offset):
        if buffer is None:
            raise _exc('java.lang.IllegalArgumentException', 'Null output buffer')
        if len(buffer) - offset < len(data):
            raise ShortBufferException('output buffer too small during update: %d < %d' % (len(buffer) - offset, len(data)))
        store_bytes(buffer, offset, data)
        return len(data)

    def updateAAD(self, *arguments):
        self._require_initialized()
        if not isinstance(self._engine, _AeadEngine):
            raise _exc('java.lang.IllegalStateException', 'AAD only supported in AEAD mode')
        self._engine.aad.extend(_range_bytes(arguments))

    def doFinal(self, *arguments):
        self._require_initialized()
        self._check_spent()
        if self._opmode in (3, 4):
            raise _exc('java.lang.IllegalStateException', 'Cipher not initialized for encryption/decryption')
        if len(arguments) == 2 and isinstance(arguments[0], java_nio.ByteBuffer):
            data = java_nio.take_bytes(arguments[0], arguments[0].remaining())
            return _put_output(arguments[1], self._finish(data))
        if len(arguments) == 2:
            return self._engine_output(self._finish(b''), arguments[0], int(arguments[1]))
        if len(arguments) >= 4:
            data = _range_bytes(arguments[:3])
            output = self._finish(data)
            return self._engine_output(output, arguments[3], int(arguments[4]) if len(arguments) > 4 else 0)
        data = _range_bytes(arguments) if arguments else b''
        return _array(self._finish(data))

    def _finish(self, data):
        engine = self._engine
        try:
            output = engine.update(data) + engine.final()
        finally:
            self._restart()
        return output

    def _restart(self):
        engine = self._engine
        if isinstance(engine, _AeadEngine):
            if engine.encrypting:
                self._spent = True
            engine.reset()
        elif isinstance(engine, _BlockEngine):
            engine.reset(self._iv)
        elif isinstance(engine, _RsaEngine):
            engine.reset()
        elif self._algorithm == 'ARC4':
            self._engine = _StreamEngine(_RC4(self._key_bytes(self._key)).process)
        elif self._algorithm == 'CHACHA20':
            self._engine = _StreamEngine(chacha.ChaCha20(self._material, self._iv, self._counter).process)
        else:
            self._engine = self._stream_mode(self._cipher_core, self._iv, self._encrypting)

    def wrap(self, key):
        self._require_initialized()
        if self._opmode != 3:
            raise _exc('java.lang.IllegalStateException', 'Cipher not initialized for wrapping keys')
        encoded = key.getEncoded() if key is not None else None
        if encoded is None:
            raise InvalidKeyException('Cannot wrap key, null encoding.')
        engine = self._engine
        try:
            return _array(engine.update(_bytes(encoded)) + engine.final())
        finally:
            self._restart()

    def unwrap(self, wrapped, algorithm, kind):
        self._require_initialized()
        if self._opmode != 4:
            raise _exc('java.lang.IllegalStateException', 'Cipher not initialized for unwrapping keys')
        engine = self._engine
        try:
            encoded = engine.update(_bytes(wrapped)) + engine.final()
        finally:
            self._restart()
        kind = int(kind)
        if kind == Cipher.SECRET_KEY:
            return SecretKeySpec(_array(encoded), algorithm)
        factory = java_security.KeyFactory.getInstance(algorithm)
        if kind == Cipher.PUBLIC_KEY:
            return factory.generatePublic(java_security.X509EncodedKeySpec(_array(encoded)))
        if kind == Cipher.PRIVATE_KEY:
            return factory.generatePrivate(java_security.PKCS8EncodedKeySpec(_array(encoded)))
        raise InvalidKeyException('Unknown key type %d' % kind)

    def toString(self):
        return 'Cipher.' + self._transformation + ', mode: ' + {0: 'not initialized', 1: 'encryption', 2: 'decryption', 3: 'key wrapping', 4: 'key unwrapping'}[self._opmode] + ', algorithm from: ' + (self._provider.getName() if self._provider else '(no provider)')


def _oaep_spec_arguments(oaep):
    digest, mgf, label = oaep
    names = {value: key for key, value in java_security._HASH_NAMES.items()}
    return names[digest], 'MGF1', java_security.MGF1ParameterSpec(names[mgf]), _PSpecified(_array(label))


def _put_output(buffer, data):
    if buffer is None:
        raise _exc('java.lang.IllegalArgumentException', 'Output buffer is null')
    if buffer.remaining() < len(data):
        raise ShortBufferException('output buffer too small')
    java_nio.put_bytes(buffer, data)
    return len(data)


class _BlockEngine(object):
    def __init__(self, mode, encrypting, padding):
        self.mode = mode
        self.encrypting = encrypting
        self.padding = padding
        self.block = mode.block_size
        self.buffer = b''
        self._initial = getattr(mode, 'vector', None)

    def reset(self, iv):
        self.buffer = b''
        if iv is not None:
            self.mode.vector = bytes(iv)

    def output_size(self, length):
        total = len(self.buffer) + length
        if self.encrypting and self.padding != 'NOPADDING':
            return (total // self.block + 1) * self.block
        return total - total % self.block if not self.encrypting and self.padding == 'NOPADDING' else total

    def update(self, data):
        self.buffer += data
        size = len(self.buffer)
        if not self.encrypting and self.padding != 'NOPADDING':
            ready = size - self.block if size % self.block == 0 else size - size % self.block
            ready = max(ready, 0)
        else:
            ready = size - size % self.block
        if ready <= 0:
            return b''
        chunk, self.buffer = self.buffer[:ready], self.buffer[ready:]
        return self.mode.encrypt(chunk) if self.encrypting else self.mode.decrypt(chunk)

    def final(self):
        data, self.buffer = self.buffer, b''
        if self.encrypting:
            if self.padding == 'PKCS5PADDING':
                return self.mode.encrypt(modes.pkcs7_pad(data, self.block))
            if self.padding == 'ISO10126PADDING':
                count = self.block - len(data) % self.block
                return self.mode.encrypt(data + os.urandom(count - 1) + bytes((count,)))
            if len(data) % self.block:
                raise IllegalBlockSizeException(_NOT_MULTIPLE)
            return self.mode.encrypt(data)
        if len(data) % self.block:
            raise IllegalBlockSizeException(_NOT_MULTIPLE)
        plain = self.mode.decrypt(data)
        if self.padding == 'NOPADDING':
            return plain
        try:
            if self.padding == 'ISO10126PADDING':
                return modes.iso10126_unpad(plain, self.block)
            return modes.pkcs7_unpad(plain, self.block)
        except modes.PaddingError:
            raise BadPaddingException(_BAD_DECRYPT)


class _StreamEngine(object):
    def __init__(self, transform):
        self.transform = transform

    def output_size(self, length):
        return length

    def update(self, data):
        return self.transform(data)

    def final(self):
        return b''


class _AeadEngine(object):
    def __init__(self, cipher, encrypting):
        self.cipher = cipher
        self.encrypting = encrypting
        self.aad = bytearray()
        self.buffer = bytearray()

    def reset(self):
        self.aad = bytearray()
        self.buffer = bytearray()

    def output_size(self, length):
        total = len(self.buffer) + length
        tag = self.cipher.tag_length
        return total + tag if self.encrypting else max(total - tag, 0)

    def update(self, data):
        self.buffer.extend(data)
        return b''

    def final(self):
        data = bytes(self.buffer)
        aad = bytes(self.aad)
        self.reset()
        if self.encrypting:
            return self.cipher.encrypt(data, aad)
        try:
            return self.cipher.decrypt(data, aad)
        except modes.PaddingError:
            raise AEADBadTagException(_BAD_DECRYPT)


class _RsaEngine(object):
    def __init__(self, owner):
        self.owner = owner
        self.buffer = bytearray()

    def reset(self):
        self.buffer = bytearray()

    def output_size(self, length):
        return self.owner._native.size

    def update(self, data):
        self.buffer.extend(data)
        size = self.owner._native.size
        if len(self.buffer) > size:
            raise IllegalBlockSizeException('input must be under %d bytes' % (size + 1))
        return b''

    def final(self):
        owner = self.owner
        native = owner._native
        data = bytes(self.buffer)
        self.reset()
        size = native.size
        private = isinstance(native, rsa.PrivateKey)
        encrypting = owner._opmode in (1, 3)
        try:
            if encrypting:
                if owner._padding == 'NOPADDING':
                    if len(data) > size:
                        raise IllegalBlockSizeException('input must be under %d bytes' % (size + 1))
                    block = data.rjust(size, b'\x00')
                elif owner._padding == 'PKCS1PADDING':
                    block = rsa.pkcs1_encrypt_pad(data, size, 1 if private else 2)
                else:
                    digest, mgf, label = owner._oaep
                    block = rsa.oaep_pad(data, size, digest, mgf, label)
                value = int.from_bytes(block, 'big')
                result = native.decrypt_raw(value) if private else native.encrypt_raw(value)
                return rsa.i2osp(result, size)
            if len(data) > size:
                raise IllegalBlockSizeException('input must be under %d bytes' % (size + 1))
            value = int.from_bytes(data, 'big')
            if value >= native.n:
                raise BadPaddingException('error:04000073:RSA routines:OPENSSL_internal:DATA_TOO_LARGE_FOR_MODULUS')
            block = rsa.i2osp(native.decrypt_raw(value) if private else native.encrypt_raw(value), size)
            if owner._padding == 'NOPADDING':
                return block
            if owner._padding == 'PKCS1PADDING':
                return rsa.pkcs1_unpad(block, 2 if private else 1)
            digest, mgf, label = owner._oaep
            return rsa.oaep_unpad(block, size, digest, mgf, label)
        except rsa.CryptoError as error:
            if encrypting:
                raise IllegalBlockSizeException(str(error))
            raise BadPaddingException('error:04000072:RSA routines:OPENSSL_internal:PADDING_CHECK_FAILED' if 'decryption' in str(error) else str(error))


for _name, _aliases in (('AES', ('AES_128', 'AES_256', '2.16.840.1.101.3.4.1')), ('DESEDE', ('TRIPLEDES', 'DESede')), ('DES', ()),
                        ('RSA', ()), ('ARC4', ('RC4', 'ARCFOUR')), ('CHACHA20', ('ChaCha20',))):
    register_service('Cipher', _name, _aliases, Cipher, ('AndroidOpenSSL', 'BC', 'AndroidKeyStore'))


_MACS = {'HMACMD5': ('HmacMD5', 'md5'), 'HMACSHA1': ('HmacSHA1', 'sha1'), 'HMACSHA224': ('HmacSHA224', 'sha224'),
         'HMACSHA256': ('HmacSHA256', 'sha256'), 'HMACSHA384': ('HmacSHA384', 'sha384'), 'HMACSHA512': ('HmacSHA512', 'sha512'),
         'HMACSHA512/224': ('HmacSHA512/224', 'sha512_224'), 'HMACSHA512/256': ('HmacSHA512/256', 'sha512_256'),
         'HMACSHA3-224': ('HmacSHA3-224', 'sha3_224'), 'HMACSHA3-256': ('HmacSHA3-256', 'sha3_256'),
         'HMACSHA3-384': ('HmacSHA3-384', 'sha3_384'), 'HMACSHA3-512': ('HmacSHA3-512', 'sha3_512')}
_MAC_ALIASES = {'HMACMD5': ('1.3.6.1.5.5.8.1.1',), 'HMACSHA1': ('1.2.840.113549.2.7', 'HMAC-SHA1'), 'HMACSHA224': ('1.2.840.113549.2.8',),
                'HMACSHA256': ('1.2.840.113549.2.9', 'HMAC-SHA256'), 'HMACSHA384': ('1.2.840.113549.2.10',), 'HMACSHA512': ('1.2.840.113549.2.11',)}


@java_class('javax.crypto.MacSpi')
class MacSpi(JavaObject):
    pass


@java_class('javax.crypto.Mac')
class Mac(JavaObject):
    def __init__(self, algorithm, provider=None):
        self._algorithm = str(algorithm)
        self._name, self._digest = _MACS[self._algorithm.upper()] if self._algorithm.upper() in _MACS else _MACS[_mac_canonical(self._algorithm)]
        self._provider = provider
        self._state = None
        self._template = None

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, _factory, owner = lookup_service('Mac', algorithm, provider[0] if provider else None)
        mac = Mac(canonical, owner)
        mac._algorithm = str(algorithm)
        return mac

    def getAlgorithm(self):
        return self._algorithm

    def getProvider(self):
        return self._provider

    def getMacLength(self):
        return hashlib.new(self._digest).digest_size

    def init(self, key, *parameters):
        if key is None:
            raise InvalidKeyException('key == null')
        if parameters and parameters[0] is not None:
            raise InvalidAlgorithmParameterException('HMAC does not use parameters')
        keystore = getattr(key, '_keystore_entry', None)
        if keystore is not None:
            check_keystore_usage(keystore, 'sign', None, None, None)
            material = keystore_material(key)
        else:
            encoded = key.getEncoded()
            if encoded is None:
                raise InvalidKeyException('key.getEncoded() == null')
            material = _bytes(encoded)
        self._template = hmac.new(material, b'', self._digest)
        self._state = self._template.copy()

    def _check(self):
        if self._state is None:
            raise _exc('java.lang.IllegalStateException', 'MAC not initialized')

    def update(self, *arguments):
        self._check()
        if len(arguments) == 1 and isinstance(arguments[0], int) and not isinstance(arguments[0], bool):
            self._state.update(bytes((arguments[0] & 0xff,)))
            return
        self._state.update(_range_bytes(arguments))

    def doFinal(self, *arguments):
        self._check()
        if len(arguments) == 2:
            buffer, offset = arguments[0], int(arguments[1])
            size = self.getMacLength()
            if buffer is None or offset < 0 or len(buffer) - offset < size:
                raise ShortBufferException('Cannot store MAC in output buffer')
            store_bytes(buffer, offset, self._state.digest())
            self.reset()
            return None
        if arguments:
            self.update(arguments[0])
        result = self._state.digest()
        self.reset()
        return _array(result)

    def reset(self):
        if self._template is not None:
            self._state = self._template.copy()

    def clone(self):
        copy = Mac(self._name, self._provider)
        copy._algorithm = self._algorithm
        if self._template is not None:
            copy._template = self._template.copy()
            copy._state = self._state.copy()
        return copy


def _mac_canonical(algorithm):
    text = str(algorithm).upper()
    for key, aliases in _MAC_ALIASES.items():
        if text in (alias.upper() for alias in aliases):
            return key
    return text


for _key, (_name, _digest) in _MACS.items():
    register_service('Mac', _name, _MAC_ALIASES.get(_key, ()), Mac, ('AndroidOpenSSL', 'BC', 'AndroidKeyStore'))


_KEY_SIZES = {'AES': (128, (128, 192, 256)), 'DESEDE': (168, (112, 168)), 'DES': (56, (56, 64)), 'CHACHA20': (256, (256,)), 'ARC4': (128, None)}


@java_class('javax.crypto.KeyGeneratorSpi')
class KeyGeneratorSpi(JavaObject):
    pass


@java_class('javax.crypto.KeyGenerator')
class KeyGenerator(JavaObject):
    def __init__(self, algorithm, provider=None):
        self._algorithm = str(algorithm)
        self._provider = provider
        upper = self._algorithm.upper()
        if upper in _MACS:
            self._size = 8 * hashlib.new(_MACS[upper][1]).digest_size
        else:
            self._size = _KEY_SIZES[upper][0]
        self._random = None
        self._spec = None

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, _factory, owner = lookup_service('KeyGenerator', algorithm, provider[0] if provider else None)
        generator = KeyGenerator(canonical, owner)
        generator._requested = str(algorithm)
        return generator

    def getAlgorithm(self):
        return getattr(self, '_requested', self._algorithm)

    def getProvider(self):
        return self._provider

    def init(self, *arguments):
        value = arguments[0]
        self._random = arguments[1] if len(arguments) > 1 else None
        if isinstance(value, int) and not isinstance(value, bool):
            size = int(value)
            allowed = _KEY_SIZES.get(self._algorithm.upper(), (None, None))[1]
            if allowed is not None and size not in allowed:
                raise java_security.InvalidParameterException('Invalid key size ' + str(size))
            if size <= 0:
                raise java_security.InvalidParameterException('Invalid key size ' + str(size))
            self._size = size
            return
        if isinstance(value, KeyGenParameterSpec):
            if self._provider is None or self._provider.getName() != 'AndroidKeyStore':
                raise InvalidAlgorithmParameterException('KeyGenParameterSpec requires the AndroidKeyStore provider')
            self._spec = value
            if value.getKeySize() > 0:
                self._size = value.getKeySize()
            return
        if isinstance(value, AlgorithmParameterSpec):
            raise InvalidAlgorithmParameterException(self._algorithm + ' key generation does not take any parameters')
        self._random = value

    def generateKey(self):
        count = (self._size + 7) // 8
        upper = self._algorithm.upper()
        if upper == 'DESEDE':
            count = 24
        if upper == 'DES':
            count = 8
        if self._random is not None and not isinstance(self._random, java_security.SecureRandom):
            buffer = jvm.array_type('byte')(count)
            self._random.nextBytes(buffer)
            material = _bytes(buffer)
        else:
            material = os.urandom(count)
        if upper in ('DES', 'DESEDE'):
            material = _with_parity(material)
        if self._spec is not None or (self._provider is not None and self._provider.getName() == 'AndroidKeyStore'):
            if self._spec is None:
                raise _exc('java.lang.IllegalStateException', 'Not initialized')
            return keystore_store_secret(self._spec, self._algorithm, material)
        return SecretKeySpec(_array(material), self._algorithm if upper != 'DESEDE' else 'DESede')


for _name in ('AES', 'DESede', 'DES', 'ChaCha20', 'ARC4') + tuple(name for name, _digest in _MACS.values()):
    register_service('KeyGenerator', _name, ('TripleDES',) if _name == 'DESede' else (), KeyGenerator, ('AndroidOpenSSL', 'BC', 'AndroidKeyStore'))


_PBKDF2 = {'PBKDF2WITHHMACSHA1': ('PBKDF2WithHmacSHA1', 'sha1'), 'PBKDF2WITHHMACSHA224': ('PBKDF2WithHmacSHA224', 'sha224'),
           'PBKDF2WITHHMACSHA256': ('PBKDF2WithHmacSHA256', 'sha256'), 'PBKDF2WITHHMACSHA384': ('PBKDF2WithHmacSHA384', 'sha384'),
           'PBKDF2WITHHMACSHA512': ('PBKDF2WithHmacSHA512', 'sha512'), 'PBKDF2WITHHMACSHA1AND8BIT': ('PBKDF2WithHmacSHA1And8bit', 'sha1')}


@java_interface('javax.crypto.interfaces.PBEKey')
class PBEKey(SecretKey):
    pass


@java_class('com.android.org.bouncycastle.jcajce.provider.symmetric.util.BCPBEKey')
class _PBEKey(PBEKey):
    def __init__(self, algorithm, material, password, salt, iterations):
        self._algorithm = algorithm
        self._material = material
        self._password = password
        self._salt = salt
        self._iterations = iterations

    def getAlgorithm(self):
        return self._algorithm

    def getFormat(self):
        return 'RAW'

    def getEncoded(self):
        return _array(self._material)

    def getPassword(self):
        return jvm.array_type('char')(list(self._password))

    def getSalt(self):
        return _array(self._salt)

    def getIterationCount(self):
        return self._iterations

    def equals(self, other):
        return isinstance(other, SecretKey) and other.getAlgorithm() == self._algorithm and hmac.compare_digest(_bytes(other.getEncoded()) or b'', self._material)

    def hashCode(self):
        return _signed_hash(self._material, self._algorithm)


@java_class('javax.crypto.SecretKeyFactorySpi')
class SecretKeyFactorySpi(JavaObject):
    pass


@java_class('javax.crypto.SecretKeyFactory')
class SecretKeyFactory(JavaObject):
    def __init__(self, algorithm, provider):
        self._algorithm = str(algorithm)
        self._provider = provider

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, _factory, owner = lookup_service('SecretKeyFactory', algorithm, provider[0] if provider else None)
        factory = SecretKeyFactory(canonical, owner)
        factory._requested = str(algorithm)
        return factory

    def getAlgorithm(self):
        return getattr(self, '_requested', self._algorithm)

    def getProvider(self):
        return self._provider

    def generateSecret(self, spec):
        if spec is None:
            raise java_security.InvalidKeySpecException('Null KeySpec')
        upper = self._algorithm.upper()
        if upper in _PBKDF2:
            if not isinstance(spec, PBEKeySpec):
                raise java_security.InvalidKeySpecException('Invalid KeySpec')
            name, digest = _PBKDF2[upper]
            if spec.getSalt() is None:
                raise java_security.InvalidKeySpecException('Salt must be specified')
            length = spec.getKeyLength()
            if length <= 0:
                raise java_security.InvalidKeySpecException('Key length must be specified')
            password = ''.join(spec.getPassword())
            secret = password.encode('latin-1', 'replace') if upper.endswith('8BIT') else password.encode('utf-8')
            material = hashlib.pbkdf2_hmac(digest, secret, _bytes(spec.getSalt()), spec.getIterationCount(), (length + 7) // 8)
            return _PBEKey(name, material, password, _bytes(spec.getSalt()), spec.getIterationCount())
        if upper == 'DESEDE':
            if isinstance(spec, DESedeKeySpec):
                return SecretKeySpec(spec.getKey(), 'DESede')
            if isinstance(spec, SecretKeySpec):
                return SecretKeySpec(spec.getEncoded(), 'DESede')
        if upper == 'DES':
            if isinstance(spec, DESKeySpec):
                return SecretKeySpec(spec.getKey(), 'DES')
            if isinstance(spec, SecretKeySpec):
                return SecretKeySpec(spec.getEncoded(), 'DES')
        if upper in ('AES',) and isinstance(spec, SecretKeySpec):
            return SecretKeySpec(spec.getEncoded(), 'AES')
        raise java_security.InvalidKeySpecException('Unsupported key spec: ' + type(spec).__javaclass__.getName())

    def getKeySpec(self, key, spec_class):
        target = spec_class._python_class if isinstance(spec_class, jvm.JavaClass) else spec_class
        if getattr(key, '_keystore_entry', None) is not None and issubclass(target, KeyInfo):
            return KeyInfo(key._keystore_entry)
        if issubclass(target, SecretKeySpec):
            return SecretKeySpec(key.getEncoded(), key.getAlgorithm())
        if issubclass(target, DESedeKeySpec):
            return DESedeKeySpec(key.getEncoded())
        if issubclass(target, DESKeySpec):
            return DESKeySpec(key.getEncoded())
        if issubclass(target, PBEKeySpec) and isinstance(key, _PBEKey):
            return PBEKeySpec(key.getPassword(), key.getSalt(), key.getIterationCount(), 8 * len(key._material))
        raise java_security.InvalidKeySpecException('Unsupported key spec')

    def translateKey(self, key):
        if key is None:
            raise InvalidKeyException('key == null')
        return SecretKeySpec(key.getEncoded(), key.getAlgorithm())


for _key, (_name, _digest) in _PBKDF2.items():
    register_service('SecretKeyFactory', _name, (), SecretKeyFactory)
for _name in ('AES', 'DESede', 'DES', 'HmacSHA256'):
    register_service('SecretKeyFactory', _name, ('TripleDES',) if _name == 'DESede' else (), SecretKeyFactory, ('AndroidOpenSSL', 'BC', 'AndroidKeyStore'))


@java_class('javax.crypto.KeyAgreementSpi')
class KeyAgreementSpi(JavaObject):
    pass


@java_class('javax.crypto.KeyAgreement')
class KeyAgreement(JavaObject):
    def __init__(self, algorithm, provider):
        self._algorithm = str(algorithm)
        self._provider = provider
        self._private = None
        self._secret = None

    @staticmethod
    def getInstance(algorithm, *provider):
        canonical, _factory, owner = lookup_service('KeyAgreement', algorithm, provider[0] if provider else None)
        agreement = KeyAgreement(canonical, owner)
        agreement._requested = str(algorithm)
        return agreement

    def getAlgorithm(self):
        return getattr(self, '_requested', self._algorithm)

    def getProvider(self):
        return self._provider

    def init(self, key, *arguments):
        if not isinstance(key, PrivateKey):
            raise InvalidKeyException('Not a private key: ' + jcollections.jstr(key))
        native = java_security.native_key(key, True)
        if not isinstance(native, ec.PrivateKey):
            raise InvalidKeyException('Not an EC private key')
        self._private = native
        self._secret = None

    def doPhase(self, key, last):
        if self._private is None:
            raise _exc('java.lang.IllegalStateException', 'Not initialized')
        if not last:
            raise _exc('java.lang.IllegalStateException', 'ECDH only has one phase')
        if not isinstance(key, PublicKey):
            raise InvalidKeyException('Not a public key: ' + jcollections.jstr(key))
        native = java_security.native_key(key, False)
        if not isinstance(native, ec.PublicKey):
            raise InvalidKeyException('Not an EC public key')
        try:
            self._secret = ec.agree(self._private, native)
        except ec.CryptoError as error:
            raise InvalidKeyException(str(error))
        return None

    def generateSecret(self, *arguments):
        if self._secret is None:
            raise _exc('java.lang.IllegalStateException', 'Key agreement not completed')
        secret, self._secret = self._secret, None
        if not arguments:
            return _array(secret)
        if isinstance(arguments[0], str):
            return SecretKeySpec(_array(secret), arguments[0])
        buffer, offset = arguments[0], int(arguments[1])
        if len(buffer) - offset < len(secret):
            raise ShortBufferException('Needed: %d, available: %d' % (len(secret), len(buffer) - offset))
        store_bytes(buffer, offset, secret)
        return len(secret)


register_service('KeyAgreement', 'ECDH', ('1.2.840.10045.2.1',), KeyAgreement)


@java_class('javax.crypto.CipherInputStream')
class CipherInputStream(FilterInputStream):
    def __init__(self, stream, cipher=None):
        FilterInputStream.__init__(self, stream)
        self._cipher = cipher
        self._pending = b''
        self._done = False
        self._closed = False

    def _fill(self):
        while not self._pending and not self._done:
            source = self._source()
            buffer = jvm.array_type('byte')(8192)
            count = source.read(buffer, 0, 8192)
            if count < 0:
                self._done = True
                if self._cipher is not None:
                    try:
                        output = self._cipher.doFinal()
                    except (IllegalBlockSizeException, BadPaddingException) as error:
                        raise java_io.IOException(error)
                    self._pending = _bytes(output) if output is not None else b''
                return
            chunk = read_bytes(buffer, 0, count)
            if self._cipher is None:
                self._pending = chunk
            else:
                output = self._cipher.update(_array(chunk))
                self._pending = _bytes(output) if output is not None else b''

    def read(self, *arguments):
        if self._closed:
            raise java_io.IOException('Stream closed')
        self._fill()
        if not arguments:
            if not self._pending:
                return -1
            value = self._pending[0]
            self._pending = self._pending[1:]
            return value
        buffer, offset, length = (arguments[0], 0, len(arguments[0])) if len(arguments) == 1 else (arguments[0], int(arguments[1]), int(arguments[2]))
        if length == 0:
            return 0
        if not self._pending:
            return -1
        chunk, self._pending = self._pending[:length], self._pending[length:]
        store_bytes(buffer, offset, chunk)
        return len(chunk)

    def skip(self, count):
        self._fill()
        count = min(int(count), len(self._pending))
        if count <= 0:
            return 0
        self._pending = self._pending[count:]
        return count

    def available(self):
        return len(self._pending)

    def markSupported(self):
        return False

    def close(self):
        if self._closed:
            return
        self._closed = True
        self._source().close()
        if not self._done and self._cipher is not None:
            try:
                self._cipher.doFinal()
            except (IllegalBlockSizeException, BadPaddingException):
                pass


@java_class('javax.crypto.CipherOutputStream')
class CipherOutputStream(FilterOutputStream):
    def __init__(self, stream, cipher=None):
        FilterOutputStream.__init__(self, stream)
        self._cipher = cipher

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            data = _range_bytes(arguments if len(arguments) == 3 else (arguments[0],))
        output = self._cipher.update(_array(data)) if self._cipher is not None else _array(data)
        if output is not None and len(output):
            self.out.write(output)

    def flush(self):
        self.out.flush()

    def close(self):
        if self._closed:
            return
        self._closed = True
        try:
            if self._cipher is not None:
                output = self._cipher.doFinal()
                if output is not None and len(output):
                    self.out.write(output)
        except (IllegalBlockSizeException, BadPaddingException) as error:
            raise java_io.IOException(error)
        finally:
            try:
                self.out.flush()
            finally:
                self.out.close()


def decode_parameters(algorithm, data):
    upper = algorithm.upper()
    element = asn1.decode(data)
    if upper == 'GCM':
        parts = element.children()
        return GCMParameterSpec(8 * (parts[1].integer() if len(parts) > 1 else 12), _array(parts[0].octets()))
    if upper in ('AES', 'DES', 'DESEDE', 'CHACHA20'):
        return IvParameterSpec(_array(element.octets()))
    if upper == 'OAEP':
        digest, mgf_digest, label = 'SHA-1', 'SHA-1', b''
        for part in element.children():
            if part.is_context(0):
                digest = java_security.canonical_hash(part.children()[0].children()[0].oid()) or digest
            elif part.is_context(1):
                mgf_digest = java_security.canonical_hash(part.children()[0].children()[1].children()[0].oid()) or mgf_digest
            elif part.is_context(2):
                label = part.children()[0].children()[1].octets()
        return OAEPParameterSpec(digest, 'MGF1', java_security.MGF1ParameterSpec(mgf_digest), _PSpecified(_array(label)))
    if upper == 'PSS':
        return java_security._pss_from_der(data)
    raise java_security.InvalidParameterSpecException('Unsupported encoding for ' + algorithm)


_DIGEST_OIDS = {'SHA-1': '1.3.14.3.2.26', 'SHA-224': '2.16.840.1.101.3.4.2.4', 'SHA-256': '2.16.840.1.101.3.4.2.1', 'SHA-384': '2.16.840.1.101.3.4.2.2',
                'SHA-512': '2.16.840.1.101.3.4.2.3'}


def encode_parameters(algorithm, spec):
    upper = algorithm.upper()
    if isinstance(spec, GCMParameterSpec):
        return asn1.sequence(asn1.octet_string(_bytes(spec.getIV())), asn1.integer(spec.getTLen() // 8))
    if isinstance(spec, IvParameterSpec):
        return asn1.octet_string(_bytes(spec.getIV()))
    if isinstance(spec, OAEPParameterSpec):
        digest = java_security.canonical_hash(spec.getDigestAlgorithm())
        mgf = java_security.canonical_hash(spec.getMGFParameters().getDigestAlgorithm())
        label = _bytes(spec.getPSource().getValue())
        return asn1.sequence(asn1.explicit(0, asn1.algorithm(_DIGEST_OIDS[digest], asn1.null())),
                             asn1.explicit(1, asn1.algorithm('1.2.840.113549.1.1.8', asn1.algorithm(_DIGEST_OIDS[mgf], asn1.null()))),
                             asn1.explicit(2, asn1.algorithm('1.2.840.113549.1.1.9', asn1.octet_string(label))))
    if isinstance(spec, java_security.PSSParameterSpec):
        digest = java_security.canonical_hash(spec.getDigestAlgorithm())
        mgf = java_security.canonical_hash(spec.getMGFParameters().getDigestAlgorithm())
        return asn1.sequence(asn1.explicit(0, asn1.algorithm(_DIGEST_OIDS[digest], asn1.null())),
                             asn1.explicit(1, asn1.algorithm('1.2.840.113549.1.1.8', asn1.algorithm(_DIGEST_OIDS[mgf], asn1.null()))),
                             asn1.explicit(2, asn1.integer(spec.getSaltLength())))
    raise java_io.IOException('Unsupported parameters for ' + upper)


def convert_parameters(spec, target):
    if issubclass(target, IvParameterSpec) and isinstance(spec, GCMParameterSpec):
        return IvParameterSpec(spec.getIV())
    return None


def secret_from_bag(identifier, encoded):
    element = asn1.decode(encoded)
    if element.tag == asn1.OCTET_STRING:
        return SecretKeySpec(_array(element.octets()), 'AES')
    return SecretKeySpec(_array(element.content), 'AES')


class KeyProperties(JavaObject):
    PURPOSE_ENCRYPT = 1
    PURPOSE_DECRYPT = 2
    PURPOSE_SIGN = 4
    PURPOSE_VERIFY = 8
    PURPOSE_WRAP_KEY = 32
    PURPOSE_AGREE_KEY = 64
    PURPOSE_ATTEST_KEY = 128
    KEY_ALGORITHM_RSA = 'RSA'
    KEY_ALGORITHM_EC = 'EC'
    KEY_ALGORITHM_XDH = 'XDH'
    KEY_ALGORITHM_AES = 'AES'
    KEY_ALGORITHM_3DES = 'DESede'
    KEY_ALGORITHM_HMAC_SHA1 = 'HmacSHA1'
    KEY_ALGORITHM_HMAC_SHA224 = 'HmacSHA224'
    KEY_ALGORITHM_HMAC_SHA256 = 'HmacSHA256'
    KEY_ALGORITHM_HMAC_SHA384 = 'HmacSHA384'
    KEY_ALGORITHM_HMAC_SHA512 = 'HmacSHA512'
    BLOCK_MODE_ECB = 'ECB'
    BLOCK_MODE_CBC = 'CBC'
    BLOCK_MODE_CTR = 'CTR'
    BLOCK_MODE_GCM = 'GCM'
    ENCRYPTION_PADDING_NONE = 'NoPadding'
    ENCRYPTION_PADDING_PKCS7 = 'PKCS7Padding'
    ENCRYPTION_PADDING_RSA_PKCS1 = 'PKCS1Padding'
    ENCRYPTION_PADDING_RSA_OAEP = 'OAEPPadding'
    SIGNATURE_PADDING_RSA_PKCS1 = 'PKCS1'
    SIGNATURE_PADDING_RSA_PSS = 'PSS'
    DIGEST_NONE = 'NONE'
    DIGEST_MD5 = 'MD5'
    DIGEST_SHA1 = 'SHA-1'
    DIGEST_SHA224 = 'SHA-224'
    DIGEST_SHA256 = 'SHA-256'
    DIGEST_SHA384 = 'SHA-384'
    DIGEST_SHA512 = 'SHA-512'
    ORIGIN_GENERATED = 1
    ORIGIN_IMPORTED = 2
    ORIGIN_UNKNOWN = 4
    ORIGIN_SECURELY_IMPORTED = 8
    AUTH_BIOMETRIC_STRONG = 2
    AUTH_DEVICE_CREDENTIAL = 1
    SECURITY_LEVEL_UNKNOWN = -2
    SECURITY_LEVEL_UNKNOWN_SECURE = -1
    SECURITY_LEVEL_SOFTWARE = 0
    SECURITY_LEVEL_TRUSTED_ENVIRONMENT = 1
    SECURITY_LEVEL_STRONGBOX = 2
    UNRESTRICTED_USAGE_COUNT = -1


jvm.register(KeyProperties, 'android.security.keystore.KeyProperties')


class _KeySpecBase(AlgorithmParameterSpec):
    def _init_spec(self, values):
        self._values = dict(values)

    def _get(self, name, default=None):
        return self._values.get(name, default)

    def _strings(self, name):
        return jvm.array_type('java.lang.String')(list(self._values.get(name, ())))


_DEFAULT_NOT_AFTER = 2461449600000


class _SpecBuilder(JavaObject):
    _fields = ()

    def _init_builder(self, values):
        self._values = values

    def _set(self, name, value):
        self._values[name] = value
        return self

    def setBlockModes(self, *values):
        return self._set('block_modes', tuple(str(value) for value in _flatten(values)))

    def setEncryptionPaddings(self, *values):
        return self._set('encryption_paddings', tuple(str(value) for value in _flatten(values)))

    def setSignaturePaddings(self, *values):
        return self._set('signature_paddings', tuple(str(value) for value in _flatten(values)))

    def setDigests(self, *values):
        return self._set('digests', tuple(str(value) for value in _flatten(values)))

    def setRandomizedEncryptionRequired(self, value):
        return self._set('randomized', bool(value))

    def setUserAuthenticationRequired(self, value):
        return self._set('user_auth', bool(value))

    def setUserAuthenticationValidityDurationSeconds(self, value):
        return self._set('auth_validity', int(value))

    def setUserAuthenticationParameters(self, timeout, kinds):
        self._set('auth_validity', int(timeout))
        return self._set('auth_types', int(kinds))

    def setUserAuthenticationValidWhileOnBody(self, value):
        return self._set('on_body', bool(value))

    def setInvalidatedByBiometricEnrollment(self, value):
        return self._set('invalidated_by_enrollment', bool(value))

    def setUserConfirmationRequired(self, value):
        return self._set('confirmation', bool(value))

    def setUserPresenceRequired(self, value):
        return self._set('presence', bool(value))

    def setUnlockedDeviceRequired(self, value):
        return self._set('unlocked', bool(value))

    def setIsStrongBoxBacked(self, value):
        return self._set('strongbox', bool(value))

    def setKeyValidityStart(self, value):
        return self._set('valid_start', None if value is None else value.getTime())

    def setKeyValidityEnd(self, value):
        self._set('valid_origination_end', None if value is None else value.getTime())
        return self._set('valid_consumption_end', None if value is None else value.getTime())

    def setKeyValidityForOriginationEnd(self, value):
        return self._set('valid_origination_end', None if value is None else value.getTime())

    def setKeyValidityForConsumptionEnd(self, value):
        return self._set('valid_consumption_end', None if value is None else value.getTime())

    def setMaxUsageCount(self, value):
        return self._set('max_usage', int(value))


def _flatten(values):
    result = []
    for value in values:
        if isinstance(value, (list, tuple)) or (getattr(type(value), '__javaclass__', None) is not None and type(value).__javaclass__.isArray()):
            result.extend(value)
        else:
            result.append(value)
    return result


def _date_value(milliseconds):
    from onegram.emulation.java_util import Date
    return None if milliseconds is None else Date(milliseconds)


class _SpecGetters(object):
    def getKeystoreAlias(self):
        return self._get('alias')

    def getPurposes(self):
        return self._get('purposes', 0)

    def getKeySize(self):
        return self._get('size', -1)

    def getAlgorithmParameterSpec(self):
        return self._get('parameters')

    def getBlockModes(self):
        return self._strings('block_modes')

    def getEncryptionPaddings(self):
        return self._strings('encryption_paddings')

    def getSignaturePaddings(self):
        return self._strings('signature_paddings')

    def getDigests(self):
        if 'digests' not in self._values:
            raise _exc('java.lang.IllegalStateException', 'Digests not specified')
        return self._strings('digests')

    def isDigestsSpecified(self):
        return 'digests' in self._values

    def isRandomizedEncryptionRequired(self):
        return self._get('randomized', True)

    def isUserAuthenticationRequired(self):
        return self._get('user_auth', False)

    def getUserAuthenticationValidityDurationSeconds(self):
        return self._get('auth_validity', 0)

    def getUserAuthenticationType(self):
        return self._get('auth_types', 2)

    def isInvalidatedByBiometricEnrollment(self):
        return self._get('invalidated_by_enrollment', True)

    def isUserConfirmationRequired(self):
        return self._get('confirmation', False)

    def isUserPresenceRequired(self):
        return self._get('presence', False)

    def isUnlockedDeviceRequired(self):
        return self._get('unlocked', False)

    def isStrongBoxBacked(self):
        return self._get('strongbox', False)

    def getKeyValidityStart(self):
        return _date_value(self._get('valid_start'))

    def getKeyValidityForOriginationEnd(self):
        return _date_value(self._get('valid_origination_end'))

    def getKeyValidityForConsumptionEnd(self):
        return _date_value(self._get('valid_consumption_end'))

    def getMaxUsageCount(self):
        return self._get('max_usage', -1)

    def getCertificateSubject(self):
        return self._get('subject') or java_security.X500Principal('CN=fake')

    def getCertificateSerialNumber(self):
        return self._get('serial') or _big(1)

    def getCertificateNotBefore(self):
        return _date_value(self._get('not_before', 0))

    def getCertificateNotAfter(self):
        return _date_value(self._get('not_after', _DEFAULT_NOT_AFTER))

    def getAttestationChallenge(self):
        challenge = self._get('challenge')
        return None if challenge is None else _array(challenge)

    def isDevicePropertiesAttestationIncluded(self):
        return False


@java_class('android.security.keystore.KeyGenParameterSpec')
class KeyGenParameterSpec(_SpecGetters, _KeySpecBase):
    def __init__(self, values):
        self._init_spec(values)


@java_class('android.security.keystore.KeyGenParameterSpec$Builder')
class _KeyGenBuilder(_SpecBuilder):
    def __init__(self, alias, purposes):
        if alias is None:
            raise _exc('java.lang.NullPointerException', 'keystoreAlias == null')
        if not str(alias):
            raise _exc('java.lang.IllegalArgumentException', 'keystoreAlias must not be empty')
        self._init_builder({'alias': str(alias), 'purposes': int(purposes)})

    def setKeySize(self, value):
        if int(value) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'keySize < 0')
        return self._set('size', int(value))

    def setAlgorithmParameterSpec(self, value):
        return self._set('parameters', _require(value, 'spec == null'))

    def setCertificateSubject(self, value):
        return self._set('subject', _require(value, 'subject == null'))

    def setCertificateSerialNumber(self, value):
        return self._set('serial', _require(value, 'serialNumber == null'))

    def setCertificateNotBefore(self, value):
        return self._set('not_before', _require(value, 'date == null').getTime())

    def setCertificateNotAfter(self, value):
        return self._set('not_after', _require(value, 'date == null').getTime())

    def setAttestationChallenge(self, value):
        return self._set('challenge', _bytes(value))

    def setDevicePropertiesAttestationIncluded(self, value):
        return self

    def setAttestKeyAlias(self, value):
        return self

    def build(self):
        return KeyGenParameterSpec(self._values)


KeyGenParameterSpec.Builder = _KeyGenBuilder


@java_class('android.security.keystore.KeyProtection')
class KeyProtection(_SpecGetters, _KeySpecBase, java_security._ProtectionParameter):
    def __init__(self, values):
        self._init_spec(values)


@java_class('android.security.keystore.KeyProtection$Builder')
class _KeyProtectionBuilder(_SpecBuilder):
    def __init__(self, purposes):
        self._init_builder({'purposes': int(purposes)})

    def build(self):
        return KeyProtection(self._values)


KeyProtection.Builder = _KeyProtectionBuilder


@java_class('android.security.keystore.KeyInfo')
class KeyInfo(KeySpec):
    def __init__(self, entry):
        self._entry = entry

    def _spec(self):
        return self._entry['spec']

    def getKeystoreAlias(self):
        return self._entry['alias']

    def isInsideSecureHardware(self):
        return False

    def getSecurityLevel(self):
        return KeyProperties.SECURITY_LEVEL_SOFTWARE

    def getOrigin(self):
        return self._entry.get('origin', KeyProperties.ORIGIN_GENERATED)

    def getKeySize(self):
        return self._entry['size']

    def getPurposes(self):
        return self._spec().get('purposes', 0)

    def getBlockModes(self):
        return jvm.array_type('java.lang.String')(list(self._spec().get('block_modes', ())))

    def getEncryptionPaddings(self):
        return jvm.array_type('java.lang.String')(list(self._spec().get('encryption_paddings', ())))

    def getSignaturePaddings(self):
        return jvm.array_type('java.lang.String')(list(self._spec().get('signature_paddings', ())))

    def getDigests(self):
        return jvm.array_type('java.lang.String')(list(self._spec().get('digests', ())))

    def isUserAuthenticationRequired(self):
        return self._spec().get('user_auth', False)

    def getUserAuthenticationValidityDurationSeconds(self):
        return self._spec().get('auth_validity', 0)

    def getUserAuthenticationType(self):
        return self._spec().get('auth_types', 2)

    def isUserAuthenticationRequirementEnforcedBySecureHardware(self):
        return False

    def isUserAuthenticationValidWhileOnBody(self):
        return False

    def isInvalidatedByBiometricEnrollment(self):
        return self._spec().get('invalidated_by_enrollment', True)

    def isTrustedUserPresenceRequired(self):
        return self._spec().get('presence', False)

    def isUserConfirmationRequired(self):
        return self._spec().get('confirmation', False)

    def getKeyValidityStart(self):
        return _date_value(self._spec().get('valid_start'))

    def getKeyValidityForOriginationEnd(self):
        return _date_value(self._spec().get('valid_origination_end'))

    def getKeyValidityForConsumptionEnd(self):
        return _date_value(self._spec().get('valid_consumption_end'))

    def getRemainingUsageCount(self):
        return self._spec().get('max_usage', -1)


_keystore_lock = threading.RLock()


def _spec_values(spec):
    values = {}
    for key, value in spec._values.items():
        if key in ('subject', 'serial', 'parameters'):
            continue
        values[key] = list(value) if isinstance(value, tuple) else (value.hex() if isinstance(value, bytes) else value)
    return values


def _save_entry(entry):
    stored = dict(entry)
    stored['material'] = base64.b64encode(entry['material']).decode('ascii')
    stored['chain'] = [base64.b64encode(item).decode('ascii') for item in entry.get('chain', ())]
    native_keychain.write(entry['alias'], json.dumps(stored).encode('utf-8'))


def _load_entry(alias):
    raw = native_keychain.read(alias)
    if raw is None:
        return None
    stored = json.loads(bytes(raw).decode('utf-8'))
    stored['material'] = base64.b64decode(stored['material'])
    stored['chain'] = [base64.b64decode(item) for item in stored.get('chain', ())]
    return stored


@java_class('android.security.keystore.AndroidKeyStoreSecretKey')
class AndroidKeyStoreSecretKey(SecretKey):
    def __init__(self, entry):
        self._keystore_entry = entry

    def getAlgorithm(self):
        return self._keystore_entry['algorithm']

    def getFormat(self):
        return None

    def getEncoded(self):
        return None

    def equals(self, other):
        return isinstance(other, AndroidKeyStoreSecretKey) and other._keystore_entry['alias'] == self._keystore_entry['alias']

    def hashCode(self):
        return jcollections._string_hash(self._keystore_entry['alias'])

    def toString(self):
        return 'android.security.keystore.AndroidKeyStoreSecretKey@%x' % (self.hashCode() & 0xffffffff)


class _KeystorePrivateBase(PrivateKey):
    def __init__(self, entry):
        self._keystore_entry = entry
        self._native = java_security.parse_private(entry['material'])._native

    def getFormat(self):
        return None

    def getEncoded(self):
        return None

    def getParams(self):
        return java_security._parameter_spec(self._native.curve) if isinstance(self._native, ec.PrivateKey) else None

    def equals(self, other):
        return isinstance(other, _KeystorePrivateBase) and other._keystore_entry['alias'] == self._keystore_entry['alias']

    def hashCode(self):
        return jcollections._string_hash(self._keystore_entry['alias'])


@java_class('android.security.keystore2.AndroidKeyStoreRSAPrivateKey')
class AndroidKeyStoreRSAPrivateKey(_KeystorePrivateBase, java_security.RSAKey):
    def getAlgorithm(self):
        return 'RSA'

    def getModulus(self):
        return _big(self._native.n)


@java_class('android.security.keystore2.AndroidKeyStoreECPrivateKey')
class AndroidKeyStoreECPrivateKey(_KeystorePrivateBase, java_security.ECKey):
    def getAlgorithm(self):
        return 'EC'


def keystore_material(key):
    entry = key._keystore_entry
    _check_validity(entry, True)
    return entry['material']


def _check_validity(entry, consuming):
    spec = entry['spec']
    now = int(time.time() * 1000)
    if spec.get('valid_start') is not None and now < spec['valid_start']:
        raise KeyNotYetValidException('Key not yet valid')
    end = spec.get('valid_consumption_end' if consuming else 'valid_origination_end')
    if end is not None and now > end:
        raise KeyExpiredException('Key expired')
    if spec.get('user_auth'):
        raise UserNotAuthenticatedException('User not authenticated')


def check_keystore_usage(entry, operation, mode, padding, parameters):
    spec = entry['spec']
    purposes = spec.get('purposes', 0)
    required = {'encrypt': 1, 'decrypt': 2, 'sign': 4, 'verify': 8}[operation]
    if operation == 'encrypt' and entry['type'] == 'private':
        required = 1
    if not purposes & required and not (operation == 'sign' and purposes & 4):
        raise InvalidKeyException('Incompatible purpose')
    _check_validity(entry, operation in ('decrypt', 'verify'))
    if mode is not None and entry['algorithm'] in ('AES', 'DESede'):
        allowed = [value.upper() for value in spec.get('block_modes', ())]
        if mode.upper() not in allowed:
            raise InvalidKeyException('Incompatible block mode')
        paddings = [value.upper().replace('PKCS7PADDING', 'PKCS5PADDING') for value in spec.get('encryption_paddings', ())]
        if padding is not None and padding.upper() not in paddings:
            raise InvalidKeyException('Incompatible padding mode')
        if operation == 'encrypt' and spec.get('randomized', True) and parameters is not None and mode.upper() != 'ECB':
            raise InvalidAlgorithmParameterException('Caller-provided IV not permitted')
        if operation == 'encrypt' and spec.get('randomized', True) and mode.upper() == 'ECB':
            raise InvalidKeyException('Randomized encryption (IND-CPA) required but may be violated by block mode: ECB')


def keystore_store_secret(spec, algorithm, material):
    alias = spec.getKeystoreAlias()
    entry = {'alias': alias, 'type': 'secret', 'algorithm': 'DESede' if algorithm.upper() == 'DESEDE' else algorithm, 'material': material,
             'size': 8 * len(material), 'spec': _spec_values(spec), 'created': int(time.time() * 1000), 'origin': KeyProperties.ORIGIN_GENERATED}
    with _keystore_lock:
        _save_entry(entry)
    return AndroidKeyStoreSecretKey(entry)


def _self_signed(native_private, spec):
    from onegram.crypto import x509
    subject = spec.getCertificateSubject()
    serial = java_security._int(spec.getCertificateSerialNumber())
    not_before = spec._get('not_before', 0)
    not_after = spec._get('not_after', _DEFAULT_NOT_AFTER)
    public = native_private.public()
    if isinstance(native_private, rsa.PrivateKey):
        algorithm = asn1.algorithm('1.2.840.113549.1.1.11', asn1.null())
    else:
        algorithm = asn1.algorithm('1.2.840.10045.4.3.2')
    name = bytes(subject._name.encoded)
    tbs = asn1.sequence(asn1.explicit(0, asn1.integer(2)), asn1.integer(serial), algorithm, name,
                        asn1.sequence(asn1.utc_time(not_before), asn1.utc_time(not_after)), name, public.spki())
    digest = hashlib.sha256(tbs).digest()
    if isinstance(native_private, rsa.PrivateKey):
        signature = rsa.pkcs1_sign(native_private, 'sha256', digest)
    else:
        signature = ec.encode_signature(*ec.sign(native_private, digest))
    encoded = asn1.sequence(tbs, algorithm, asn1.bit_string(signature))
    x509.Certificate(encoded)
    return encoded


class _KeystorePairGenerator(java_security.KeyPairGenerator):
    def initialize(self, value, *random_source):
        if not isinstance(value, KeyGenParameterSpec):
            raise InvalidAlgorithmParameterException('Unsupported params class: %s. Supported: KeyGenParameterSpec' % type(value).__javaclass__.getName())
        self._spec = value
        if value.getKeySize() > 0:
            java_security.KeyPairGenerator.initialize(self, value.getKeySize())
        parameters = value.getAlgorithmParameterSpec()
        if parameters is not None:
            java_security.KeyPairGenerator.initialize(self, parameters)

    def generateKeyPair(self):
        if self._spec is None:
            raise _exc('java.lang.IllegalStateException', 'Not initialized')
        pair = java_security.KeyPairGenerator.generateKeyPair(self)
        native = pair.getPrivate()._native
        entry = {'alias': self._spec.getKeystoreAlias(), 'type': 'private', 'algorithm': self._algorithm, 'material': native.pkcs8(),
                 'size': native.n.bit_length() if isinstance(native, rsa.PrivateKey) else native.curve.p.bit_length(),
                 'spec': _spec_values(self._spec), 'created': int(time.time() * 1000), 'origin': KeyProperties.ORIGIN_GENERATED,
                 'chain': [_self_signed(native, self._spec)]}
        with _keystore_lock:
            _save_entry(entry)
        return java_security.KeyPair(pair.getPublic(), _keystore_private(entry))

    genKeyPair = generateKeyPair


def _keystore_private(entry):
    return AndroidKeyStoreRSAPrivateKey(entry) if entry['algorithm'] == 'RSA' else AndroidKeyStoreECPrivateKey(entry)


def keystore_pair_generator(algorithm, provider):
    generator = _KeystorePairGenerator(algorithm)
    generator._provider = provider
    return generator


class _AndroidKeyStore(object):
    name = 'AndroidKeyStore'

    def __init__(self, kind):
        self.kind = kind
        self.entries = _KeystoreEntries()

    def load(self, data, password):
        if data is not None:
            raise _exc('java.lang.IllegalArgumentException', 'InputStream not supported')

    def store(self, password):
        raise _exc('java.lang.UnsupportedOperationException', 'Can only store into AndroidKeyStore via setEntry')

    def aliases(self):
        return native_keychain.aliases()

    def remove(self, alias):
        with _keystore_lock:
            native_keychain.delete(alias)

    def put(self, alias, store_entry, protection=None):
        value = store_entry.value
        if store_entry.kind == 'certificate':
            entry = {'alias': alias, 'type': 'certificate', 'algorithm': '', 'material': b'', 'size': 0, 'spec': {},
                     'created': store_entry.created, 'chain': [_bytes(value.getEncoded())]}
        else:
            if protection is not None and not isinstance(protection, KeyProtection):
                raise java_security.KeyStoreException('Unsupported protection parameter class: ' + type(protection).__javaclass__.getName())
            spec = _spec_values(protection) if protection is not None else {'purposes': 15}
            if getattr(value, '_keystore_entry', None) is not None:
                raise java_security.KeyStoreException('Cannot import a key that is already in AndroidKeyStore')
            encoded = value.getEncoded()
            if encoded is None:
                raise java_security.KeyStoreException('Key must be exportable to be imported')
            kind = 'private' if isinstance(value, PrivateKey) else 'secret'
            material = _bytes(java_security.native_key(value, True).pkcs8()) if kind == 'private' else _bytes(encoded)
            entry = {'alias': alias, 'type': kind, 'algorithm': value.getAlgorithm(), 'material': material, 'size': 8 * len(material) if kind == 'secret' else 0,
                     'spec': spec, 'created': store_entry.created, 'origin': KeyProperties.ORIGIN_IMPORTED,
                     'chain': [_bytes(item.getEncoded()) for item in (store_entry.chain or [])]}
        with _keystore_lock:
            _save_entry(entry)

    def key(self, alias, password):
        entry = _load_entry(alias)
        if entry is None or entry['type'] == 'certificate':
            return None
        if entry['type'] == 'secret':
            return AndroidKeyStoreSecretKey(entry)
        return _keystore_private(entry)


class _KeystoreEntries(object):
    def get(self, alias, default=None):
        entry = _load_entry(alias)
        if entry is None:
            return default
        chain = [java_security.certificate_from_der(item) for item in entry.get('chain', ())]
        if entry['type'] == 'certificate':
            return java_security._StoreEntry('certificate', chain[0], None, entry['created'])
        key = AndroidKeyStoreSecretKey(entry) if entry['type'] == 'secret' else _keystore_private(entry)
        return java_security._StoreEntry('private' if entry['type'] == 'private' else 'secret', key, chain, entry['created'])

    def __contains__(self, alias):
        return _load_entry(alias) is not None

    def __getitem__(self, alias):
        value = self.get(alias)
        if value is None:
            raise KeyError(alias)
        return value

    def __len__(self):
        return len(native_keychain.aliases())


register_service('KeyStore', 'AndroidKeyStore', (), _AndroidKeyStore, ('AndroidKeyStore',))
