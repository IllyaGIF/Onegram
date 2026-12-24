import importlib.util
import sys
from types import ModuleType


def install():
    if importlib.util.find_spec('_sha256') is not None or '_sha256' in sys.modules:
        return
    from _hashlib import openssl_sha224, openssl_sha256
    module = ModuleType('_sha256')
    module.sha224 = openssl_sha224
    module.sha256 = openssl_sha256
    sys.modules['_sha256'] = module
