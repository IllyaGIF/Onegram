from onegram import jvm
from onegram.emulation.class_index import DEFERRED_CLASSES, MODULE_CLASSES

_installed = False


def install():
    global _installed
    if _installed:
        return
    from onegram.emulation import crypto_compat
    crypto_compat.install()
    from onegram.emulation import network_requests
    network_requests.install()
    jvm.install_class_index(MODULE_CLASSES, DEFERRED_CLASSES)
    _installed = True
