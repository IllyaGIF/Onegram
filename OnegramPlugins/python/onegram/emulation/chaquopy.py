from onegram.jvm import JavaObject, java_class


@java_class('com.chaquo.python.PyObject')
class PyObject(JavaObject):
    def __init__(self, value=None):
        self._value = value

    @staticmethod
    def fromJava(value):
        return value if isinstance(value, PyObject) else PyObject(value)

    def toJava(self, target=None):
        value = self._value
        if target is None or value is None:
            return value
        if isinstance(target, type):
            if isinstance(value, target):
                return value
            return target(value)
        return value

    def asMap(self):
        if not isinstance(self._value, dict):
            raise TypeError('PyObject does not contain a mapping')
        return self._value

    def asList(self):
        if not isinstance(self._value, (list, tuple)):
            raise TypeError('PyObject does not contain a sequence')
        return list(self._value)

    def get(self, key):
        return PyObject.fromJava(self._value[key])

    def put(self, key, value):
        self.asMap()[str(key)] = value.toJava() if isinstance(value, PyObject) else value

    def callAttr(self, name, *arguments):
        values = [item.toJava() if isinstance(item, PyObject) else item for item in arguments]
        return PyObject.fromJava(getattr(self._value, str(name))(*values))

    def toString(self):
        return str(self._value)


@java_class('com.chaquo.python.PyException')
class PyException(JavaObject, RuntimeError):
    def __init__(self, message, cause=None):
        RuntimeError.__init__(self, message)
        self.__cause__ = cause

    def getMessage(self):
        return RuntimeError.__str__(self)

    def __str__(self):
        return RuntimeError.__str__(self)


@java_class('com.chaquo.python.Python')
class Python(JavaObject):
    _instance = None

    @staticmethod
    def getInstance():
        if Python._instance is None:
            Python._instance = Python()
        return Python._instance

    @staticmethod
    def isStarted():
        return True

    def getModule(self, name):
        import importlib
        return PyObject(importlib.import_module(str(name)))

    def getBuiltins(self):
        import builtins
        return PyObject(builtins)
