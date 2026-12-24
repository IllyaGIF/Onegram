from onegram import jcollections, jvm
from onegram.emulation.java_io import Serializable
from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('java.security.Guard')
class Guard(JavaObject):
    pass


@java_class('java.security.Permission')
class Permission(Guard, Serializable):
    def __init__(self, name):
        self._name = name

    def checkGuard(self, value):
        return None

    def implies(self, permission):
        raise jcollections._exc('java.lang.AbstractMethodError', 'java.security.Permission.implies')

    def getName(self):
        return self._name

    def getActions(self):
        raise jcollections._exc('java.lang.AbstractMethodError', 'java.security.Permission.getActions')

    def newPermissionCollection(self):
        return Permissions()


@java_class('java.security.PermissionCollection')
class PermissionCollection(Serializable):
    def add(self, permission):
        raise jcollections._exc('java.lang.AbstractMethodError', 'java.security.PermissionCollection.add')

    def implies(self, permission):
        raise jcollections._exc('java.lang.AbstractMethodError', 'java.security.PermissionCollection.implies')

    def elements(self):
        raise jcollections._exc('java.lang.AbstractMethodError', 'java.security.PermissionCollection.elements')

    def elementsAsStream(self):
        from onegram import jstreams
        return jstreams.Stream(iter(()))

    def setReadOnly(self):
        return None

    def isReadOnly(self):
        return True


@java_class('java.security.Permissions')
class Permissions(PermissionCollection):
    def add(self, permission):
        return None

    def implies(self, permission):
        return True

    def elements(self):
        return None


@java_class('java.security.AllPermission')
class AllPermission(Permission):
    def __init__(self, *arguments):
        Permission.__init__(self, '')

    def implies(self, permission):
        return True

    def getActions(self):
        return None


@java_class('java.security.BasicPermission')
class BasicPermission(Permission):
    def __init__(self, *arguments):
        Permission.__init__(self, '')

    def implies(self, permission):
        return True

    def getActions(self):
        return ''


@java_class('java.security.UnresolvedPermission')
class UnresolvedPermission(Permission):
    def __init__(self, kind, name, actions, certificates):
        Permission.__init__(self, '')

    def implies(self, permission):
        return False

    def getActions(self):
        return None

    def getUnresolvedType(self):
        return None

    def getUnresolvedName(self):
        return None

    def getUnresolvedActions(self):
        return None

    def getUnresolvedCerts(self):
        return None


def _basic(name):
    simple = name.rsplit('.', 1)[-1]
    return jvm.register(type(simple, (BasicPermission,), {'__module__': __name__}), name)


SecurityPermission = _basic('java.security.SecurityPermission')
RuntimePermission = _basic('java.lang.RuntimePermission')
PropertyPermission = _basic('java.util.PropertyPermission')
NetPermission = _basic('java.net.NetPermission')
ReflectPermission = _basic('java.lang.reflect.ReflectPermission')
SerializablePermission = _basic('java.io.SerializablePermission')
LoggingPermission = _basic('java.util.logging.LoggingPermission')
AuthPermission = _basic('javax.security.auth.AuthPermission')
SSLPermission = _basic('javax.net.ssl.SSLPermission')
LinkPermission = _basic('java.nio.file.LinkPermission')


@java_class('java.io.FilePermission')
class FilePermission(Permission):
    def __init__(self, path, actions):
        Permission.__init__(self, path)

    def implies(self, permission):
        return True

    def getActions(self):
        return None


@java_class('java.net.SocketPermission')
class SocketPermission(Permission):
    def __init__(self, host, action):
        Permission.__init__(self, '')

    def implies(self, permission):
        return True

    def getActions(self):
        return None


@java_class('java.security.CodeSigner')
class CodeSigner(Serializable):
    def __init__(self, signer_path, timestamp):
        if signer_path is None:
            raise jcollections._exc('java.lang.NullPointerException')
        self._path = signer_path
        self._timestamp = timestamp

    def getSignerCertPath(self):
        return self._path

    def getTimestamp(self):
        return self._timestamp

    def hashCode(self):
        if self._timestamp is None:
            return self._path.hashCode()
        return jcollections._int32(self._path.hashCode() + self._timestamp.hashCode())

    def equals(self, other):
        if not isinstance(other, CodeSigner):
            return False
        if self is other:
            return True
        if not jcollections.jequals(self._timestamp, other._timestamp):
            return False
        return self._path.equals(other._path)

    def toString(self):
        text = '(Signer: ' + self._path.getCertificates().get(0).toString()
        if self._timestamp is not None:
            text += 'timestamp: ' + self._timestamp.toString()
        return text + ')'


@java_class('java.security.Timestamp')
class Timestamp(Serializable):
    def __init__(self, timestamp, signer_path):
        if timestamp is None or signer_path is None:
            raise jcollections._exc('java.lang.NullPointerException')
        self._timestamp = timestamp
        self._path = signer_path

    def getTimestamp(self):
        from onegram.emulation.java_util import Date
        return Date(self._timestamp.getTime())

    def getSignerCertPath(self):
        return self._path

    def hashCode(self):
        return jcollections._int32(self._timestamp.hashCode() + self._path.hashCode())

    def equals(self, other):
        return isinstance(other, Timestamp) and (self is other or (self._timestamp.equals(other.getTimestamp()) and self._path.equals(other._path)))

    def toString(self):
        return '(timestamp: %s TSA: %s)' % (self._timestamp.toString(), self._path.getCertificates().get(0).toString())


@java_class('java.security.CodeSource')
class CodeSource(Serializable):
    def __init__(self, url, certificates):
        return None

    def getLocation(self):
        return None

    def getCertificates(self):
        return None

    def getCodeSigners(self):
        return None

    def implies(self, codesource):
        return True


@java_class('java.security.ProtectionDomain')
class ProtectionDomain(JavaObject):
    def __init__(self, *arguments):
        return None

    def getCodeSource(self):
        return None

    def getClassLoader(self):
        return None

    def getPrincipals(self):
        return jvm.array_type('java.security.Principal')([])

    def getPermissions(self):
        return None

    def implies(self, permission):
        return True


@java_interface('java.security.DomainCombiner')
class DomainCombiner(JavaObject):
    pass


@java_class('java.security.AccessControlContext')
class AccessControlContext(JavaObject):
    def __init__(self, *arguments):
        return None

    def getDomainCombiner(self):
        return None

    def checkPermission(self, permission):
        return None


@java_class('java.security.AccessControlException')
class AccessControlException(jvm.require_class('java.lang.SecurityException')._python_class):
    java_name = 'java.security.AccessControlException'

    def __init__(self, message, permission=None):
        jvm.require_class('java.lang.SecurityException')._python_class.__init__(self, message)
        self._permission = permission

    def getPermission(self):
        return self._permission


@java_class('java.security.Policy')
class Policy(JavaObject):
    UNSUPPORTED_EMPTY_COLLECTION = None

    @staticmethod
    def getPolicy():
        return None

    @staticmethod
    def setPolicy(policy):
        return None

    @staticmethod
    def getInstance(*arguments):
        return None

    def getProvider(self):
        return None

    def getType(self):
        return None

    def getParameters(self):
        return None

    def getPermissions(self, source):
        return None

    def implies(self, domain, permission):
        return True

    def refresh(self):
        return None


Policy.UNSUPPORTED_EMPTY_COLLECTION = Permissions()
