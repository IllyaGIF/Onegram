import threading

from onegram import jcollections
from onegram.emulation import java_lang
from onegram.native import native_views
from onegram.jvm import JavaObject, java_class

_DETECT_DISK_WRITE = 0x01
_DETECT_DISK_READ = 0x02
_DETECT_NETWORK = 0x04
_DETECT_CUSTOM = 0x08
_DETECT_RESOURCE_MISMATCH = 0x10
_DETECT_UNBUFFERED_IO = 0x20
_DETECT_EXPLICIT_GC = 0x40
_DETECT_ALL = 0xffff
_PENALTY_LOG = 0x10000
_PENALTY_DIALOG = 0x20000
_PENALTY_DEATH = 0x40000
_PENALTY_FLASH = 0x80000
_PENALTY_DROPBOX = 0x100000
_PENALTY_DEATH_ON_NETWORK = 0x200000
_PENALTY_GATHER = 0x400000

_state = threading.local()


@java_class('android.os.NetworkOnMainThreadException')
class NetworkOnMainThreadException(java_lang.RuntimeException):
    java_name = 'android.os.NetworkOnMainThreadException'


@java_class('android.os.strictmode.Violation')
class Violation(java_lang.Throwable):
    java_name = 'android.os.strictmode.Violation'


@java_class('android.os.strictmode.NetworkViolation')
class NetworkViolation(Violation):
    java_name = 'android.os.strictmode.NetworkViolation'


@java_class('android.os.StrictMode$ThreadPolicy')
class ThreadPolicy(JavaObject):
    def __init__(self, mask, listener=None):
        self.mask = int(mask)
        self._listener = listener

    def toString(self):
        return '[StrictMode.ThreadPolicy; mask=%d]' % self.mask


@java_class('android.os.StrictMode$ThreadPolicy$Builder')
class _ThreadPolicyBuilder(JavaObject):
    def __init__(self, *policy):
        self._mask = policy[0].mask if policy else 0
        self._listener = None

    def _enable(self, bits):
        self._mask |= bits
        return self

    def _disable(self, bits):
        self._mask &= ~bits
        return self

    def detectAll(self):
        return self._enable(_DETECT_DISK_WRITE | _DETECT_DISK_READ | _DETECT_NETWORK | _DETECT_CUSTOM | _DETECT_RESOURCE_MISMATCH | _DETECT_UNBUFFERED_IO | _DETECT_EXPLICIT_GC)

    def permitAll(self):
        return self._disable(_DETECT_ALL)

    def detectNetwork(self):
        return self._enable(_DETECT_NETWORK)

    def permitNetwork(self):
        return self._disable(_DETECT_NETWORK | _PENALTY_DEATH_ON_NETWORK)

    def detectDiskReads(self):
        return self._enable(_DETECT_DISK_READ)

    def permitDiskReads(self):
        return self._disable(_DETECT_DISK_READ)

    def detectDiskWrites(self):
        return self._enable(_DETECT_DISK_WRITE)

    def permitDiskWrites(self):
        return self._disable(_DETECT_DISK_WRITE)

    def detectCustomSlowCalls(self):
        return self._enable(_DETECT_CUSTOM)

    def permitCustomSlowCalls(self):
        return self._disable(_DETECT_CUSTOM)

    def detectResourceMismatches(self):
        return self._enable(_DETECT_RESOURCE_MISMATCH)

    def permitResourceMismatches(self):
        return self._disable(_DETECT_RESOURCE_MISMATCH)

    def detectUnbufferedIo(self):
        return self._enable(_DETECT_UNBUFFERED_IO)

    def permitUnbufferedIo(self):
        return self._disable(_DETECT_UNBUFFERED_IO)

    def detectExplicitGc(self):
        return self._enable(_DETECT_EXPLICIT_GC)

    def permitExplicitGc(self):
        return self._disable(_DETECT_EXPLICIT_GC)

    def penaltyLog(self):
        return self._enable(_PENALTY_LOG)

    def penaltyDialog(self):
        return self._enable(_PENALTY_DIALOG)

    def penaltyDeath(self):
        return self._enable(_PENALTY_DEATH)

    def penaltyDeathOnNetwork(self):
        return self._enable(_PENALTY_DEATH_ON_NETWORK)

    def penaltyFlashScreen(self):
        return self._enable(_PENALTY_FLASH)

    def penaltyDropBox(self):
        return self._enable(_PENALTY_DROPBOX)

    def penaltyListener(self, executor, listener):
        self._listener = (executor, listener)
        return self

    def build(self):
        if self._listener is None and self._mask and not self._mask & 0xffff0000:
            self._mask |= _PENALTY_LOG
        return ThreadPolicy(self._mask, self._listener)


ThreadPolicy.Builder = _ThreadPolicyBuilder
ThreadPolicy.LAX = ThreadPolicy(0)


@java_class('android.os.StrictMode$VmPolicy')
class VmPolicy(JavaObject):
    def __init__(self, mask):
        self.mask = int(mask)

    def toString(self):
        return '[StrictMode.VmPolicy; mask=%d]' % self.mask


@java_class('android.os.StrictMode$VmPolicy$Builder')
class _VmPolicyBuilder(JavaObject):
    def __init__(self, *policy):
        self._mask = policy[0].mask if policy else 0
        self._limits = {}
        self._listener = None

    def detectAll(self):
        self._mask |= 1 << 0
        return self

    def detectLeakedSqlLiteObjects(self):
        self._mask |= 1 << 1
        return self

    def detectLeakedClosableObjects(self):
        self._mask |= 1 << 2
        return self

    def detectActivityLeaks(self):
        self._mask |= 1 << 3
        return self

    def detectLeakedRegistrationObjects(self):
        self._mask |= 1 << 4
        return self

    def detectFileUriExposure(self):
        self._mask |= 1 << 5
        return self

    def detectCleartextNetwork(self):
        self._mask |= 1 << 6
        return self

    def detectContentUriWithoutPermission(self):
        self._mask |= 1 << 7
        return self

    def detectUntaggedSockets(self):
        self._mask |= 1 << 8
        return self

    def detectNonSdkApiUsage(self):
        self._mask |= 1 << 9
        return self

    def detectCredentialProtectedWhileLocked(self):
        self._mask |= 1 << 10
        return self

    def detectImplicitDirectBoot(self):
        self._mask |= 1 << 11
        return self

    def detectIncorrectContextUse(self):
        self._mask |= 1 << 12
        return self

    def detectUnsafeIntentLaunch(self):
        self._mask |= 1 << 13
        return self

    def penaltyLog(self):
        self._mask |= 1 << 14
        return self

    def penaltyDeath(self):
        self._mask |= 1 << 15
        return self

    def penaltyDropBox(self):
        self._mask |= 1 << 16
        return self

    def penaltyDeathOnCleartextNetwork(self):
        self._mask |= 1 << 17
        return self

    def penaltyDeathOnFileUriExposure(self):
        self._mask |= 1 << 18
        return self

    def permitNonSdkApiUsage(self):
        self._mask &= ~(1 << 9)
        return self

    def permitUnsafeIntentLaunch(self):
        self._mask &= ~(1 << 13)
        return self

    def penaltyListener(self, executor, listener):
        self._listener = (executor, listener)
        return self

    def setClassInstanceLimit(self, klass, limit):
        self._limits[klass] = int(limit)
        return self

    def build(self):
        return VmPolicy(self._mask)

VmPolicy.Builder = _VmPolicyBuilder
VmPolicy.LAX = VmPolicy(0)
_vm_policy = [VmPolicy.LAX]


def _main_default():
    return ThreadPolicy(_DETECT_NETWORK | _PENALTY_DEATH_ON_NETWORK)


def _current():
    policy = getattr(_state, 'policy', None)
    if policy is None:
        policy = _main_default() if native_views.on_main() else ThreadPolicy.LAX
        _state.policy = policy
    return policy


@java_class('android.os.StrictMode')
class StrictMode(JavaObject):
    ThreadPolicy = ThreadPolicy
    VmPolicy = VmPolicy

    @staticmethod
    def setThreadPolicy(policy):
        if policy is None:
            raise jcollections._exc('java.lang.NullPointerException')
        _state.policy = policy

    @staticmethod
    def getThreadPolicy():
        return _current()

    @staticmethod
    def getThreadPolicyMask():
        return _current().mask

    @staticmethod
    def allowThreadDiskReads():
        previous = _current()
        _state.policy = ThreadPolicy(previous.mask & ~_DETECT_DISK_READ, previous._listener)
        return previous

    @staticmethod
    def allowThreadDiskWrites():
        previous = _current()
        _state.policy = ThreadPolicy(previous.mask & ~(_DETECT_DISK_WRITE | _DETECT_DISK_READ), previous._listener)
        return previous

    @staticmethod
    def allowThreadViolations():
        previous = _current()
        _state.policy = ThreadPolicy.LAX
        return previous

    @staticmethod
    def setVmPolicy(policy):
        _vm_policy[0] = policy

    @staticmethod
    def getVmPolicy():
        return _vm_policy[0]

    @staticmethod
    def enableDefaults():
        StrictMode.setThreadPolicy(_ThreadPolicyBuilder().detectAll().penaltyLog().build())

    @staticmethod
    def noteSlowCall(name):
        return None

    @staticmethod
    def isBundledSystemApp():
        return False


def check_network():
    policy = _current()
    if not policy.mask & _DETECT_NETWORK:
        return
    if policy.mask & _PENALTY_DEATH_ON_NETWORK:
        raise NetworkOnMainThreadException()
    if policy.mask & _PENALTY_DEATH:
        raise NetworkOnMainThreadException()
