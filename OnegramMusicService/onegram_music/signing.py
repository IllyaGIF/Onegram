import base64
import os

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

RESPONSE_CONTEXT = b"onegram-music-response\n"


class SigningKey:
    def __init__(self, private_key):
        self._private_key = private_key

    @classmethod
    def load(cls, path):
        with open(path, "rb") as handle:
            key = serialization.load_pem_private_key(handle.read(), password=None)
        if not isinstance(key, Ed25519PrivateKey):
            raise ValueError("%s is not an Ed25519 private key" % path)
        return cls(key)

    @classmethod
    def generate(cls, path):
        key = Ed25519PrivateKey.generate()
        pem = key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption())
        descriptor = os.open(str(path), os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(descriptor, "wb") as handle:
            handle.write(pem)
        return cls(key)

    def public_key_bytes(self):
        return self._private_key.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)

    def sign_response(self, path, body):
        return self._private_key.sign(RESPONSE_CONTEXT + path.encode("utf-8") + b"\n" + body)


def describe_public_key(key):
    raw = key.public_key_bytes()
    return "base64: %s\nC: {%s}" % (base64.b64encode(raw).decode("ascii"), ", ".join("0x%02x" % byte for byte in raw))
