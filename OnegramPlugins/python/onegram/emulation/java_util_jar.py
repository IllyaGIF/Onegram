import base64
import hashlib
import hmac
import re
import string
import threading

from onegram import jcollections, jvm
from onegram.crypto import asn1, pkcs7, x509
from onegram.emulation import java_io, java_security, java_security_legacy, java_zip
from onegram.emulation.java_lang_core import Cloneable, String
from onegram.emulation.java_util import Date
from onegram.emulation.java_util_collections import Map
from onegram.jvm import JavaObject, java_class

MANIFEST_NAME = 'META-INF/MANIFEST.MF'
_INDEX_NAME = 'META-INF/INDEX.LIST'
_MAIN_ATTRIBUTES = 'Manifest-Main-Attributes'
_ATTRIBUTES_DIGEST = '-DIGEST-MANIFEST-MAIN-ATTRIBUTES'
_SIGNATURE_SUFFIXES = ('.SF', '.DSA', '.RSA', '.EC')
_KEY_ALGORITHMS = {'1.2.840.113549.1.1.1': 'RSA', '1.2.840.10040.4.1': 'DSA', '1.2.840.10045.2.1': 'EC', '1.3.101.112': 'Ed25519', '1.3.101.113': 'Ed448'}
_BASE64 = frozenset((string.ascii_letters + string.digits + '+/').encode('ascii'))
_LINE_BREAK = re.compile(rb'\r\n?|\n')
_ASCII_UPPER = str.maketrans(string.ascii_lowercase, string.ascii_uppercase)
_JAR_MAGIC = 0xCAFE
_LINE_LIMIT = 512
_SecurityException = jvm.require_class('java.lang.SecurityException')._python_class
_RuntimeException = jvm.require_class('java.lang.RuntimeException')._python_class
_IllegalArgumentException = jvm.require_class('java.lang.IllegalArgumentException')._python_class


def _exc(name, message=None):
    return jcollections._exc(name, message)


JarException = jvm.register(type('JarException', (java_zip.ZipException,), {'java_name': 'java.util.jar.JarException', '__module__': __name__}),
                            'java.util.jar.JarException')


def _valid_name(name):
    if not name or len(name) > 70:
        return False
    return all(('a' <= character <= 'z') or ('A' <= character <= 'Z') or ('0' <= character <= '9') or character in '_-' for character in name)


@java_class('java.util.jar.Attributes$Name')
class _Name(JavaObject):
    def __init__(self, name):
        if name is None:
            raise _exc('java.lang.NullPointerException', 'name')
        name = str(name)
        if not _valid_name(name):
            raise _exc('java.lang.IllegalArgumentException', name)
        self._name = name
        self._hash = String.hashCode(name.lower())

    def equals(self, other):
        return isinstance(other, _Name) and other._name.lower() == self._name.lower()

    def hashCode(self):
        return self._hash

    def toString(self):
        return self._name


for _constant, _text in (('MANIFEST_VERSION', 'Manifest-Version'), ('SIGNATURE_VERSION', 'Signature-Version'), ('CONTENT_TYPE', 'Content-Type'),
                         ('CLASS_PATH', 'Class-Path'), ('MAIN_CLASS', 'Main-Class'), ('SEALED', 'Sealed'), ('EXTENSION_LIST', 'Extension-List'),
                         ('EXTENSION_NAME', 'Extension-Name'), ('EXTENSION_INSTALLATION', 'Extension-Installation'),
                         ('IMPLEMENTATION_TITLE', 'Implementation-Title'), ('IMPLEMENTATION_VERSION', 'Implementation-Version'),
                         ('IMPLEMENTATION_VENDOR', 'Implementation-Vendor'), ('IMPLEMENTATION_VENDOR_ID', 'Implementation-Vendor-Id'),
                         ('IMPLEMENTATION_URL', 'Implementation-URL'), ('SPECIFICATION_TITLE', 'Specification-Title'),
                         ('SPECIFICATION_VERSION', 'Specification-Version'), ('SPECIFICATION_VENDOR', 'Specification-Vendor')):
    setattr(_Name, _constant, _Name(_text))


class _LineReader(object):
    def __init__(self, data):
        self._data = data
        self._position = 0

    def read_line(self):
        data = self._data
        if self._position >= len(data):
            return None
        end = data.find(b'\n', self._position, self._position + _LINE_LIMIT)
        if end == -1:
            if len(data) - self._position < _LINE_LIMIT:
                self._position = len(data)
                return None
            line = data[self._position:self._position + _LINE_LIMIT]
            self._position += _LINE_LIMIT
            return line
        line = data[self._position:end + 1]
        self._position = end + 1
        return line

    def peek(self):
        return self._data[self._position] if self._position < len(self._data) else -1


def _trim_line(line, error):
    if not line.endswith(b'\n'):
        raise java_io.IOException(error)
    line = line[:-1]
    if line.endswith(b'\r'):
        line = line[:-1]
    return line


def _make72safe(line):
    length = len(line)
    if length > 72:
        index = 70
        while index < length - 2:
            line = line[:index] + '\r\n ' + line[index:]
            index += 72
            length += 3
    return line


def _type_name(value):
    from onegram.dex import runtime
    return runtime.type_name(value)


def _latin(value):
    return '' if value is None else value.encode('utf-8').decode('latin-1')


@java_class('java.util.jar.Attributes')
class Attributes(Map, Cloneable):
    Name = _Name

    def __init__(self, source=None):
        self.map = jcollections.LinkedHashMap()
        if isinstance(source, Attributes):
            self.map.putAll(source.map)

    @staticmethod
    def _key(name):
        if not isinstance(name, _Name):
            raise _exc('java.lang.ClassCastException', '%s cannot be cast to java.util.jar.Attributes$Name' % _type_name(name))
        return name

    def get(self, name):
        return self.map.get(name)

    def getValue(self, name):
        return self.map.get(name if isinstance(name, _Name) else _Name(name))

    def put(self, name, value):
        if value is not None and not isinstance(value, str):
            raise _exc('java.lang.ClassCastException', '%s cannot be cast to java.lang.String' % _type_name(value))
        return self.map.put(self._key(name), value)

    def putValue(self, name, value):
        return self.put(_Name(name), value)

    def remove(self, *arguments):
        if len(arguments) == 2:
            return Map.remove(self, *arguments)
        return self.map.remove(arguments[0])

    def containsValue(self, value):
        return self.map.containsValue(value)

    def containsKey(self, name):
        return self.map.containsKey(name)

    def putAll(self, source):
        if not isinstance(source, Attributes):
            raise _exc('java.lang.ClassCastException')
        for entry in jcollections._source_items(source.entrySet()):
            self.put(entry.getKey(), entry.getValue())

    def clear(self):
        self.map.clear()

    def size(self):
        return self.map.size()

    def isEmpty(self):
        return self.map.isEmpty()

    def keySet(self):
        return self.map.keySet()

    def values(self):
        return self.map.values()

    def entrySet(self):
        return self.map.entrySet()

    def equals(self, other):
        return self is other or self.map.equals(other)

    def hashCode(self):
        return self.map.hashCode()

    def clone(self):
        return Attributes(self)

    def toString(self):
        return self.map.toString()

    def __len__(self):
        return self.map.size()

    def __iter__(self):
        return iter(list(jcollections._source_items(self.map.keySet())))

    def __contains__(self, key):
        return self.map.containsKey(key)

    def _read(self, reader):
        name = None
        lastline = None
        while True:
            line = reader.read_line()
            if line is None:
                return
            continued = False
            line = _trim_line(line, 'line too long')
            if not line:
                return
            if line[:1] == b' ':
                if name is None:
                    raise java_io.IOException('misplaced continuation line')
                continued = True
                buffer = lastline + line[1:]
                if reader.peek() == 0x20:
                    lastline = buffer
                    continue
                value = buffer.decode('utf-8', 'replace')
                lastline = None
            else:
                colon = line.find(b':')
                if colon < 0 or line[colon + 1:colon + 2] != b' ':
                    raise java_io.IOException('invalid header field')
                name = line[:colon].decode('latin-1')
                if reader.peek() == 0x20:
                    lastline = line[colon + 2:]
                    continue
                value = line[colon + 2:].decode('utf-8', 'replace')
            try:
                previous = self.putValue(name, value)
            except _IllegalArgumentException:
                raise java_io.IOException('invalid header field name: ' + name)
            if previous is not None and not continued:
                from onegram.emulation import android_util
                android_util.Log.w('java.util.jar', 'Duplicate name in Manifest: %s.\nEnsure that the manifest does not have duplicate entries, and\n'
                                   'that blank lines separate individual sections in both your\nmanifest and in the META-INF/MANIFEST.MF entry in the jar file.' % name)

    def _lines(self, main):
        lines = []
        version_name = None
        version = None
        if main:
            version_name = 'Manifest-Version'
            version = self.getValue(version_name)
            if version is None:
                version_name = 'Signature-Version'
                version = self.getValue(version_name)
            if version is not None:
                lines.append('%s: %s\r\n' % (version_name, version))
        for entry in jcollections._source_items(self.entrySet()):
            name = entry.getKey().toString()
            if main and (version is None or name.lower() == version_name.lower()):
                continue
            lines.append(_make72safe('%s: %s\r\n' % (name, _latin(entry.getValue()))))
        lines.append('\r\n')
        return ''.join(lines)


@java_class('java.util.jar.Manifest')
class Manifest(Cloneable):
    def __init__(self, source=None):
        self._attributes = Attributes()
        self._entries = jcollections.LinkedHashMap()
        if isinstance(source, Manifest):
            self._attributes.putAll(source._attributes)
            for entry in jcollections._source_items(source._entries.entrySet()):
                self._entries.put(entry.getKey(), Attributes(entry.getValue()))
        elif source is not None:
            self.read(source)

    def getMainAttributes(self):
        return self._attributes

    def getEntries(self):
        return self._entries

    def getAttributes(self, name):
        return self._entries.get(name)

    def clear(self):
        self._attributes.clear()
        self._entries.clear()

    def read(self, stream):
        reader = _LineReader(java_io.InputStream.read_python(stream))
        self._attributes._read(reader)
        name = None
        lastline = None
        skip_empty = True
        while True:
            line = reader.read_line()
            if line is None:
                return
            line = _trim_line(line, 'manifest line too long')
            if not line and skip_empty:
                continue
            skip_empty = False
            if name is None:
                name = _parse_name(line)
                if name is None:
                    raise java_io.IOException('invalid manifest format')
                if reader.peek() == 0x20:
                    lastline = line[6:]
                    continue
                name = name.decode('utf-8', 'replace')
            else:
                buffer = lastline + line[1:]
                if reader.peek() == 0x20:
                    lastline = buffer
                    continue
                name = buffer.decode('utf-8', 'replace')
                lastline = None
            attributes = self.getAttributes(name)
            if attributes is None:
                attributes = Attributes()
                self._entries.put(name, attributes)
            attributes._read(reader)
            name = None
            skip_empty = True

    def _encode(self):
        parts = [self._attributes._lines(True)]
        for entry in jcollections._source_items(self._entries.entrySet()):
            parts.append(_make72safe('Name: %s\r\n' % _latin(entry.getKey())))
            parts.append(entry.getValue()._lines(False))
        return ''.join(parts).encode('latin-1')

    def write(self, stream):
        data = self._encode()
        stream.write(java_io._byte_array(data), 0, len(data))
        stream.flush()

    def equals(self, other):
        return isinstance(other, Manifest) and self._attributes.equals(other._attributes) and self._entries.equals(other._entries)

    def hashCode(self):
        return jcollections._int32(self._attributes.hashCode() + self._entries.hashCode())

    def clone(self):
        return Manifest(self)


def _parse_name(line):
    if len(line) >= 6 and line[:4].lower() == b'name' and line[4:6] == b': ':
        return line[6:]
    return None


def _signer_certificates(signers):
    if signers is None:
        return None
    certificates = []
    for signer in signers:
        certificates.extend(jcollections._source_items(signer.getSignerCertPath().getCertificates()))
    return certificates


def _mime_decode(text):
    symbols = bytearray()
    padded = False
    for value in text.encode('latin-1', 'replace'):
        if value == 0x3d:
            padded = True
            break
        if value in _BASE64:
            symbols.append(value)
    if len(symbols) % 4 == 1:
        raise _IllegalArgumentException('Input byte array has wrong 4-byte ending unit' if padded else 'Last unit does not have enough valid bits')
    return base64.b64decode(bytes(symbols) + b'=' * (-len(symbols) % 4))


def _hash(algorithm):
    name = java_security.hash_name(algorithm)
    return None if name is None else hashlib.new(name)


def _required_hash(algorithm):
    state = _hash(algorithm)
    if state is None:
        raise java_security.NoSuchAlgorithmException('%s MessageDigest not available' % algorithm)
    return state


def _is_block_or_sf(name):
    return name.endswith(_SIGNATURE_SUFFIXES)


def _digest_attributes(attributes, suffix):
    for entry in jcollections._source_items(attributes.entrySet()):
        key = entry.getKey().toString()
        if key.upper().endswith(suffix):
            yield key[:len(key) - len(suffix)], entry.getValue()


def _algorithm_name(identifier):
    return java_security.canonical_hash(identifier) or _KEY_ALGORITHMS.get(identifier) or x509.SIGNATURE_ALGORITHMS.get(identifier, (identifier,))[0]


def _key_algorithm(signature_algorithm):
    upper = signature_algorithm.upper()
    position = upper.find('WITH')
    if position <= 0:
        return None
    end = upper.find('AND', position + 4)
    key = upper[position + 4:end] if end > 0 else upper[position + 4:]
    return 'EC' if key == 'ECDSA' else key


def _signature_algorithm(digest, key):
    return digest.replace('-', '') + 'with' + ('ECDSA' if key.upper() == 'EC' else key)


class _PKCS7(object):
    def __init__(self, data):
        try:
            self._signed = pkcs7.SignedData(data)
        except (asn1.DecodeError, IndexError, ValueError) as error:
            raise java_io.IOException(str(error)) from error
        self._certificates = []
        for encoded in self._signed.certificates:
            try:
                self._certificates.append(java_security.certificate_from_der(encoded))
            except java_security.CertificateException as error:
                raise java_io.IOException(error.getMessage()) from error

    def content_data(self):
        try:
            return self._signed.content_info.data()
        except (asn1.DecodeError, IndexError) as error:
            raise java_io.IOException(str(error)) from error

    def certificate(self, info):
        for certificate in self._certificates:
            if certificate._native.serial == info.serial and certificate._native.issuer.canonical() == info.issuer.canonical():
                return certificate
        return None

    def certificate_chain(self, info):
        leaf = self.certificate(info)
        if leaf is None:
            return None
        chain = [leaf]
        pool = list(self._certificates)
        if leaf._native.subject.canonical() == leaf._native.issuer.canonical():
            return chain
        issuer = leaf._native.issuer.canonical()
        start = 0
        while True:
            match = False
            for index in range(start, len(pool)):
                candidate = pool[index]
                if issuer == candidate._native.subject.canonical():
                    chain.append(candidate)
                    if candidate._native.subject.canonical() == candidate._native.issuer.canonical():
                        start = len(pool)
                    else:
                        issuer = candidate._native.issuer.canonical()
                        pool[start], pool[index] = pool[index], pool[start]
                        start += 1
                    match = True
                    break
            if not match:
                return chain

    def verify(self, data):
        verified = [info for info in self._signed.signers if self._verify_signer(info, data) is not None]
        return verified or None

    def _verify_signer(self, info, data):
        try:
            content = self._signed.content_info
            if data is None:
                data = self.content_data()
            digest_name = _algorithm_name(info.digest_algorithm[0])
            if info.authenticated is None:
                signed = data
            else:
                content_type = info.attribute(pkcs7.CONTENT_TYPE)
                if content_type is None or content_type.oid() != content.content_type:
                    return None
                expected = info.attribute(pkcs7.MESSAGE_DIGEST)
                if expected is None:
                    return None
                state = _required_hash(digest_name)
                state.update(data)
                if not hmac.compare_digest(state.digest(), expected.octets()):
                    return None
                signed = info.authenticated
            encryption = _algorithm_name(info.encryption_algorithm[0])
            encryption = _key_algorithm(encryption) or encryption
            algorithm = _signature_algorithm(digest_name, encryption)
            certificate = self.certificate(info)
            if certificate is None:
                return None
            key = certificate.getPublicKey()
            if certificate.hasUnsupportedCriticalExtension():
                raise java_security.SignatureException('Certificate has unsupported critical extension(s)')
            usage = certificate.getKeyUsage()
            if usage is not None and not usage[0] and not usage[1]:
                raise java_security.SignatureException('Key usage restricted: cannot be used for digital signatures')
            signature = java_security.Signature.getInstance(algorithm)
            try:
                signature.initVerify(key)
            except java_security.InvalidKeyException as error:
                raise java_security.SignatureException('InvalidKey: ' + jcollections.jstr(error.getMessage())) from error
            signature.update(signed)
            return info if signature.verify(info.encrypted_digest) else None
        except (java_io.IOException, asn1.DecodeError) as error:
            raise java_security.SignatureException('IO error verifying signer info', error) from error

    def code_signers(self, infos):
        factory = java_security.CertificateFactory.getInstance('X509')
        return [java_security_legacy.CodeSigner(factory.generateCertPath(jcollections.ArrayList(self.certificate_chain(info))), self._timestamp(info))
                for info in infos]

    def _timestamp(self, info):
        tokens = info.unauthenticated_attributes.get(pkcs7.SIGNATURE_TIMESTAMP_TOKEN)
        if not tokens:
            return None
        token = _PKCS7(tokens[0].encoded)
        encoded = token.content_data()
        authorities = token.verify(encoded)
        if authorities is None:
            raise java_security.SignatureException('Unable to verify timestamp')
        path = java_security.CertificateFactory.getInstance('X.509').generateCertPath(jcollections.ArrayList(token.certificate_chain(authorities[0])))
        try:
            details = pkcs7.TimestampToken(encoded)
        except (asn1.DecodeError, IndexError, ValueError) as error:
            raise java_io.IOException(str(error)) from error
        date = Date(details.generation_time)
        state = _required_hash(_algorithm_name(details.hash_algorithm[0]))
        state.update(info.encrypted_digest)
        if state.digest() != details.hashed_message:
            raise java_security.SignatureException('Signature timestamp (#%d) generated on %s is inapplicable' % (details.serial, date.toString()))
        return java_security_legacy.Timestamp(date, path)


class _ManifestDigester(object):
    def __init__(self, raw):
        self._raw = raw
        self._entries = {}
        position = self._find_section(0)
        if position is None:
            return
        self._entries[_MAIN_ATTRIBUTES] = (0, position[1] + 1, position[2])
        start = position[2]
        while True:
            position = self._find_section(start)
            if position is None:
                return
            first_line_end, section_end, next_start = position
            length = first_line_end - start + 1
            section_length = section_end - start + 1
            if length > 6 and raw[start:start + 4].lower() == b'name' and raw[start + 4:start + 6] == b': ':
                name = self._section_name(start, length, section_length)
                if name is None:
                    return
                self._entries[name] = (start, section_length, next_start - start)
            start = next_start

    def _find_section(self, offset):
        raw = self._raw
        last = offset
        index = offset
        first_line_end = -1
        while True:
            match = _LINE_BREAK.search(raw, index)
            if match is None:
                return None
            terminator = match.end() - 1
            if first_line_end == -1:
                first_line_end = match.start() - 1 if match.start() else terminator - 1
            if match.start() == index or terminator == len(raw) - 1:
                return first_line_end, terminator if terminator == len(raw) - 1 else last, match.end()
            last = terminator
            index = match.end()

    def _section_name(self, start, length, section_length):
        raw = self._raw
        parts = [raw[start + 6:start + length]]
        index = start + length
        if index - start < section_length:
            index += 2 if raw[index] == 0x0d else 1
        while index - start < section_length:
            value = raw[index]
            index += 1
            if value != 0x20:
                break
            wrap_start = index
            while index - start < section_length:
                index += 1
                if raw[index - 1] == 0x0a:
                    break
            if raw[index - 1] != 0x0a:
                return None
            end = index - 2 if raw[index - 2] == 0x0d else index - 1
            parts.append(raw[wrap_start:end])
        return ''.join(part.decode('utf-8', 'replace') for part in parts)

    def section(self, name):
        return self._entries.get(name)

    def digest(self, state, section, workaround=False):
        offset, length, with_blank = section
        state.update(self._raw[offset:offset + (length if workaround else with_blank)])
        return state.digest()

    def manifest_digest(self, state):
        state.update(self._raw)
        return state.digest()


class _SignatureFileVerifier(object):
    def __init__(self, signer_cache, digester, name, raw):
        self._block = _PKCS7(raw)
        self._signature_file = self._block.content_data()
        self._name = name[:name.rfind('.')].upper()
        self._digester = digester
        self._cache = signer_cache
        self._workaround = False

    def needs_signature_file_bytes(self):
        return self._signature_file is None

    def needs_signature_file(self, name):
        return self._name.lower() == name.lower()

    def set_signature_file(self, data):
        self._signature_file = data

    def process(self, signers):
        signature_file = Manifest(java_io.ByteArrayInputStream(self._signature_file))
        version = signature_file.getMainAttributes().getValue(_Name.SIGNATURE_VERSION)
        if version is None or version.lower() != '1.0':
            return
        infos = self._block.verify(self._signature_file)
        if infos is None:
            raise _SecurityException('cannot verify signature block file ' + self._name)
        new_signers = self._block.code_signers(infos)
        manifest_signed = self._verify_manifest_hash(signature_file)
        if not manifest_signed and not self._verify_main_attributes(signature_file):
            raise _SecurityException('Invalid signature file digest for Manifest main attributes')
        for entry in list(jcollections._source_items(signature_file.getEntries().entrySet())):
            name = entry.getKey()
            if manifest_signed or self._verify_section(entry.getValue(), name):
                if name.startswith('./'):
                    name = name[2:]
                if name.startswith('/'):
                    name = name[1:]
                self._update_signers(new_signers, signers, name)
        self._update_signers(new_signers, signers, MANIFEST_NAME)

    def _verify_manifest_hash(self, signature_file):
        signed = False
        for algorithm, value in _digest_attributes(signature_file.getMainAttributes(), '-DIGEST-MANIFEST'):
            state = _hash(algorithm)
            if state is not None and hmac.compare_digest(self._digester.manifest_digest(state), _mime_decode(value)):
                signed = True
        return signed

    def _verify_main_attributes(self, signature_file):
        for algorithm, value in _digest_attributes(signature_file.getMainAttributes(), _ATTRIBUTES_DIGEST):
            state = _hash(algorithm)
            if state is not None:
                section = self._digester.section(_MAIN_ATTRIBUTES)
                if section is None or not hmac.compare_digest(self._digester.digest(state, section), _mime_decode(value)):
                    return False
        return True

    def _verify_section(self, attributes, name):
        section = self._digester.section(name)
        if section is None:
            raise _SecurityException('no manifest section for signature file entry ' + name)
        verified = False
        for algorithm, value in _digest_attributes(attributes, '-DIGEST'):
            if _hash(algorithm) is None:
                continue
            expected = _mime_decode(value)
            matched = hmac.compare_digest(self._digester.digest(_hash(algorithm), section, self._workaround), expected)
            if not matched and not self._workaround and hmac.compare_digest(self._digester.digest(_hash(algorithm), section, True), expected):
                self._workaround = True
                matched = True
            if not matched:
                raise _SecurityException('invalid %s signature file digest for %s' % (algorithm, name))
            verified = True
        return verified

    @staticmethod
    def _contains(signers, signer):
        return any(candidate.equals(signer) for candidate in signers)

    @classmethod
    def _subset(cls, subset, signers):
        return subset is signers or all(cls._contains(signers, signer) for signer in subset)

    @classmethod
    def _matches(cls, signers, old_signers, new_signers):
        if old_signers is None and signers is new_signers:
            return True
        if old_signers is not None and not cls._subset(old_signers, signers):
            return False
        if not cls._subset(new_signers, signers):
            return False
        return all((old_signers is not None and cls._contains(old_signers, signer)) or cls._contains(new_signers, signer) for signer in signers)

    def _update_signers(self, new_signers, signers, name):
        old_signers = signers.get(name)
        for cached in reversed(self._cache):
            if self._matches(cached, old_signers, new_signers):
                signers[name] = cached
                return
        cached = new_signers if old_signers is None else old_signers + new_signers
        self._cache.append(cached)
        signers[name] = cached


class _ManifestEntryVerifier(object):
    def __init__(self, manifest):
        self._manifest = manifest
        self._digests = []
        self._name = None
        self.entry = None
        self._skip = True
        self._signers = None

    def set_entry(self, name, entry):
        self._digests = []
        self._name = name
        self.entry = entry
        self._skip = True
        self._signers = None
        if self._manifest is None or name is None:
            return
        self._skip = False
        attributes = self._manifest.getAttributes(name)
        if attributes is None:
            attributes = self._manifest.getAttributes('./' + name)
            if attributes is None:
                attributes = self._manifest.getAttributes('/' + name)
                if attributes is None:
                    return
        for algorithm, value in _digest_attributes(attributes, '-DIGEST'):
            state = _hash(algorithm)
            if state is not None:
                self._digests.append((algorithm, state, _mime_decode(value)))

    def update(self, data):
        if not self._skip:
            for _algorithm, state, _expected in self._digests:
                state.update(data)

    def verify(self, verified_signers, signature_file_signers):
        if self._skip:
            return None
        if not self._digests:
            raise _SecurityException('digest missing for ' + self._name)
        if self._signers is not None:
            return self._signers
        for index, (algorithm, state, expected) in enumerate(self._digests):
            computed = state.digest()
            self._digests[index] = (algorithm, hashlib.new(state.name), expected)
            if not hmac.compare_digest(computed, expected):
                raise _SecurityException('%s digest error for %s' % (algorithm, self._name))
        self._signers = signature_file_signers.pop(self._name, None)
        if self._signers is not None:
            verified_signers[self._name] = self._signers
        return self._signers


class _JarVerifier(object):
    def __init__(self, manifest_bytes):
        self._manifest_bytes = manifest_bytes
        self._verified_signers = {}
        self._signature_file_signers = {}
        self._signature_files = {}
        self._pending = []
        self._signer_cache = None
        self._parsing_block = False
        self._parsing_meta = True
        self._any_to_verify = True
        self._block = bytearray()
        self._digester = None

    def begin_entry(self, entry, verifier):
        if entry is None:
            return
        name = entry.getName()
        if self._parsing_meta:
            upper = name.upper()
            if upper.startswith('META-INF/') or upper.startswith('/META-INF/'):
                if entry.isDirectory():
                    verifier.set_entry(None, entry)
                    return
                if upper == MANIFEST_NAME or upper == _INDEX_NAME:
                    return
                if _is_block_or_sf(upper):
                    self._parsing_block = True
                    self._block = bytearray()
                    verifier.set_entry(None, entry)
                    return
            self.done_with_meta()
        if entry.isDirectory():
            verifier.set_entry(None, entry)
            return
        if name.startswith('./'):
            name = name[2:]
        if name.startswith('/'):
            name = name[1:]
        if name != MANIFEST_NAME and (name in self._signature_file_signers or name in self._verified_signers):
            verifier.set_entry(name, entry)
            return
        verifier.set_entry(None, entry)

    def update(self, data, verifier):
        if data is None:
            self._process_entry(verifier)
        elif self._parsing_block:
            self._block.extend(data)
        else:
            verifier.update(data)

    def _process_entry(self, verifier):
        if not self._parsing_block:
            entry = verifier.entry
            if entry is not None and entry._signers is None:
                entry._signers = verifier.verify(self._verified_signers, self._signature_file_signers)
                entry._certificates = _signer_certificates(entry._signers)
            return
        self._parsing_block = False
        try:
            upper = verifier.entry.getName().upper()
            if upper.endswith('.SF'):
                key = upper[:-3]
                data = bytes(self._block)
                self._signature_files[key] = data
                for pending in self._pending:
                    if pending.needs_signature_file(key):
                        pending.set_signature_file(data)
                        pending.process(self._signature_file_signers)
                return
            key = upper[:upper.rfind('.')]
            if self._signer_cache is None:
                self._signer_cache = []
            if self._digester is None:
                self._digester = _ManifestDigester(self._manifest_bytes)
                self._manifest_bytes = None
            signature_verifier = _SignatureFileVerifier(self._signer_cache, self._digester, upper, bytes(self._block))
            if signature_verifier.needs_signature_file_bytes():
                data = self._signature_files.get(key)
                if data is None:
                    self._pending.append(signature_verifier)
                    return
                signature_verifier.set_signature_file(data)
            signature_verifier.process(self._signature_file_signers)
        except (java_io.IOException, java_security.CertificateException, java_security.NoSuchAlgorithmException, java_security.SignatureException):
            return

    def code_signers(self, name):
        return self._verified_signers.get(name)

    def nothing_to_verify(self):
        return not self._any_to_verify

    def done_with_meta(self):
        self._parsing_meta = False
        self._any_to_verify = bool(self._signature_file_signers)
        self._block = None
        self._signature_files = None
        self._pending = None
        self._signer_cache = None
        self._digester = None
        signers = self._signature_file_signers.pop(MANIFEST_NAME, None)
        if signers is not None:
            self._verified_signers[MANIFEST_NAME] = signers


@java_class('java.util.jar.JarVerifier$VerifierStream')
class _VerifierStream(java_io.InputStream):
    def __init__(self, manifest, entry, stream, verifier):
        if stream is None:
            raise _exc('java.lang.NullPointerException', 'is == null')
        self._stream = stream
        self._verifier = verifier
        self._entry_verifier = _ManifestEntryVerifier(manifest)
        verifier.begin_entry(entry, self._entry_verifier)
        self._left = entry.getSize()
        if self._left == 0:
            verifier.update(None, self._entry_verifier)

    def _check(self):
        if self._stream is None:
            raise java_io.IOException('stream closed')

    def _consumed(self, count, data):
        self._verifier.update(None if count == -1 else data, self._entry_verifier)
        self._left -= count
        if self._left == 0:
            self._verifier.update(None, self._entry_verifier)

    def read(self, *arguments):
        self._check()
        if not arguments:
            if self._left <= 0:
                return -1
            value = self._stream.read()
            self._verifier.update(None if value == -1 else bytes((value & 0xff,)), self._entry_verifier)
            self._left -= 1
            if self._left == 0:
                self._verifier.update(None, self._entry_verifier)
            return value
        buffer, offset, length = java_io._arguments_buffer(arguments)
        if self._left <= 0:
            return -1
        count = self._stream.read(buffer, offset, min(int(length), self._left))
        self._consumed(count, java_io.read_bytes(buffer, int(offset), count) if count > 0 else b'')
        return count

    def _read_chunk(self, size):
        self._check()
        if self._left <= 0:
            return b''
        data = java_io._chunk(self._stream, min(size, self._left))
        if data is not None:
            self._consumed(len(data) if data else -1, data)
        return data

    def available(self):
        self._check()
        return self._stream.available()

    def close(self):
        if self._stream is not None:
            self._stream.close()
        self._stream = None
        self._entry_verifier = None
        self._verifier = None


@java_class('java.util.jar.JarEntry')
class JarEntry(java_zip.ZipEntry):
    def __init__(self, source):
        java_zip.ZipEntry.__init__(self, source)
        if not isinstance(source, JarEntry):
            self._attributes = None
            self._certificates = None
            self._signers = None

    def getAttributes(self):
        return self._attributes

    def getCertificates(self):
        return None if self._certificates is None else jvm.array_type('java.security.cert.Certificate')(list(self._certificates))

    def getCodeSigners(self):
        return None if self._signers is None else jvm.array_type('java.security.CodeSigner')(list(self._signers))

    def getRealName(self):
        return self.getName()

    def clone(self):
        entry = type(self).__new__(type(self))
        entry.__dict__.update(self.__dict__)
        return entry


@java_class('java.util.jar.JarFile$JarFileEntry')
class _JarFileEntry(JarEntry):
    def getAttributes(self):
        manifest = self._jar.getManifest()
        return None if manifest is None else manifest.getAttributes(self.getName())

    def _jar_verifier(self):
        try:
            self._jar._maybe_instantiate_verifier()
        except java_io.IOException as error:
            raise _RuntimeException(error) from error
        return self._jar._verifier

    def getCertificates(self):
        verifier = self._jar_verifier()
        if self._certificates is None and verifier is not None:
            self._certificates = _signer_certificates(verifier.code_signers(self.getName()))
        return JarEntry.getCertificates(self)

    def getCodeSigners(self):
        verifier = self._jar_verifier()
        if self._signers is None and verifier is not None:
            self._signers = verifier.code_signers(self.getName())
        return JarEntry.getCodeSigners(self)


@java_class('java.util.jar.JarFile')
class JarFile(java_zip.ZipFile):
    MANIFEST_NAME = MANIFEST_NAME

    def __init__(self, source, *arguments):
        verify = True
        mode = java_zip.ZipFile.OPEN_READ
        values = list(arguments)
        if values and isinstance(values[0], bool):
            verify = values.pop(0)
        if values and isinstance(values[0], int) and not isinstance(values[0], bool):
            mode = values.pop(0)
        java_zip.ZipFile.__init__(self, source, mode)
        self._verify = bool(verify)
        self._manifest = None
        self._manifest_entry = None
        self._verifier = None
        self._verifier_initialized = False
        self._verifier_lock = threading.RLock()

    def _wrap(self, info):
        entry = java_zip._entry_from_info(info, _JarFileEntry)
        entry._jar = self
        return entry

    def getJarEntry(self, name):
        return self.getEntry(name)

    def _meta_names(self):
        return [info.filename for info in self._archive.infolist() if info.filename[:9].translate(_ASCII_UPPER) == 'META-INF/']

    def _find_manifest_entry(self):
        if self._manifest_entry is None:
            self._manifest_entry = self.getJarEntry(MANIFEST_NAME)
            if self._manifest_entry is None:
                for name in self._meta_names():
                    if name.upper() == MANIFEST_NAME:
                        self._manifest_entry = self.getJarEntry(name)
                        break
        return self._manifest_entry

    def _entry_bytes(self, entry):
        return java_zip.ZipFile.getInputStream(self, entry).read_python()

    def getManifest(self):
        with self._verifier_lock:
            if self._manifest is None:
                entry = self._find_manifest_entry()
                if entry is not None:
                    if self._verify:
                        data = self._entry_bytes(entry)
                        self._manifest = Manifest(java_io.ByteArrayInputStream(data))
                        if not self._verifier_initialized:
                            self._verifier = _JarVerifier(data)
                    else:
                        self._manifest = Manifest(java_zip.ZipFile.getInputStream(self, entry))
            return self._manifest

    def _maybe_instantiate_verifier(self):
        with self._verifier_lock:
            if self._verifier is not None:
                return
            if self._verify:
                for name in self._meta_names():
                    if name.upper().endswith(('.DSA', '.RSA', '.EC', '.SF')):
                        self.getManifest()
                        return
                self._verify = False

    def _initialize_verifier(self):
        entry_verifier = None
        try:
            for name in self._meta_names():
                upper = name.upper()
                if upper == MANIFEST_NAME or _is_block_or_sf(upper):
                    entry = self.getJarEntry(name)
                    if entry_verifier is None:
                        entry_verifier = _ManifestEntryVerifier(self.getManifest())
                    data = self._entry_bytes(entry)
                    if data:
                        self._verifier.begin_entry(entry, entry_verifier)
                        self._verifier.update(data, entry_verifier)
                        self._verifier.update(None, entry_verifier)
        except java_io.IOException:
            self._verifier = None
            self._verify = False
        if self._verifier is not None:
            self._verifier.done_with_meta()
            if self._verifier.nothing_to_verify():
                self._verifier = None
                self._verify = False

    def getInputStream(self, entry):
        with self._verifier_lock:
            self._maybe_instantiate_verifier()
            if self._verifier is None:
                return java_zip.ZipFile.getInputStream(self, entry)
            if not self._verifier_initialized:
                self._initialize_verifier()
                self._verifier_initialized = True
                if self._verifier is None:
                    return java_zip.ZipFile.getInputStream(self, entry)
            jar_entry = entry if isinstance(entry, _JarFileEntry) else self.getJarEntry(entry.getName())
            return _VerifierStream(self.getManifest(), jar_entry, java_zip.ZipFile.getInputStream(self, entry), self._verifier)


@java_class('java.util.jar.JarInputStream')
class JarInputStream(java_zip.ZipInputStream):
    def __init__(self, stream, verify=True):
        java_zip.ZipInputStream.__init__(self, stream)
        self._manifest = None
        self._first = None
        self._verifier = None
        self._entry_verifier = None
        self._verify = bool(verify)
        self._try_manifest = False
        entry = java_zip.ZipInputStream.getNextEntry(self)
        if entry is not None and entry.getName().lower() == 'meta-inf/':
            entry = java_zip.ZipInputStream.getNextEntry(self)
        self._first = self._check_manifest(entry)

    def _check_manifest(self, entry):
        if entry is not None and entry.getName().upper() == MANIFEST_NAME:
            data = java_io.InputStream.read_python(self)
            self._manifest = Manifest(java_io.ByteArrayInputStream(data))
            self.closeEntry()
            if self._verify:
                self._verifier = _JarVerifier(data)
                self._entry_verifier = _ManifestEntryVerifier(self._manifest)
            return java_zip.ZipInputStream.getNextEntry(self)
        return entry

    def createZipEntry(self, name):
        entry = JarEntry(name)
        if self._manifest is not None:
            entry._attributes = self._manifest.getAttributes(name)
        return entry

    def getManifest(self):
        return self._manifest

    def getNextEntry(self):
        if self._first is None:
            entry = java_zip.ZipInputStream.getNextEntry(self)
            if self._try_manifest:
                entry = self._check_manifest(entry)
                self._try_manifest = False
        else:
            entry = self._first
            if entry.getName().upper() == _INDEX_NAME:
                self._try_manifest = True
            self._first = None
        if self._verifier is not None and entry is not None:
            if self._verifier.nothing_to_verify():
                self._verifier = None
                self._entry_verifier = None
            else:
                self._verifier.begin_entry(entry, self._entry_verifier)
        return entry

    def getNextJarEntry(self):
        return self.getNextEntry()

    def read(self, *arguments):
        if not arguments:
            buffer = jvm.array_type('byte')(1)
            return -1 if self.read(buffer, 0, 1) == -1 else buffer[0] & 0xff
        buffer, offset, length = java_io._arguments_buffer(arguments)
        count = java_zip.ZipInputStream.read(self, buffer, offset, length) if self._first is None else -1
        if self._verifier is not None:
            self._verifier.update(None if count == -1 else java_io.read_bytes(buffer, int(offset), count), self._entry_verifier)
        return count

    def _read_chunk(self, size):
        data = java_zip.ZipInputStream._read_chunk(self, size) if self._first is None else b''
        if self._verifier is not None:
            self._verifier.update(data or None, self._entry_verifier)
        return data

    def closeEntry(self):
        self._check()
        while self._read_chunk(8192):
            pass
        java_zip.ZipInputStream.closeEntry(self)

    def skip(self, count):
        count = int(count)
        if count < 0:
            raise _IllegalArgumentException('negative skip length')
        self._check()
        limit = min(count, 0x7fffffff)
        total = 0
        while total < limit:
            data = self._read_chunk(min(512, limit - total))
            if not data:
                break
            total += len(data)
        return total


@java_class('java.util.jar.JarOutputStream')
class JarOutputStream(java_zip.ZipOutputStream):
    def __init__(self, stream, *manifest):
        java_zip.ZipOutputStream.__init__(self, stream)
        self._first_entry = True
        if manifest:
            if manifest[0] is None:
                raise _exc('java.lang.NullPointerException', 'man')
            self.putNextEntry(java_zip.ZipEntry(MANIFEST_NAME))
            data = manifest[0]._encode()
            self.write(java_io._byte_array(data), 0, len(data))
            self.closeEntry()

    @staticmethod
    def _has_magic(extra):
        position = 0
        while position + 4 <= len(extra):
            identifier = extra[position] | (extra[position + 1] << 8)
            if identifier == _JAR_MAGIC:
                return True
            position += 4 + (extra[position + 2] | (extra[position + 3] << 8))
        return False

    def putNextEntry(self, entry):
        if self._first_entry:
            extra = entry._extra or b''
            if not extra or not self._has_magic(extra):
                entry._extra = bytes((_JAR_MAGIC & 0xff, _JAR_MAGIC >> 8, 0, 0)) + extra
            self._first_entry = False
        java_zip.ZipOutputStream.putNextEntry(self, entry)

