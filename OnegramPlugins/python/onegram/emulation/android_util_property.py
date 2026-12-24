from onegram import jvm
from onegram.emulation import java_lang
from onegram.emulation.java_lang_core import Character
from onegram.jcollections import _exc
from onegram.jvm import JavaObject, java_class

_BOXES = {'float': 'java.lang.Float', 'int': 'java.lang.Integer', 'boolean': 'java.lang.Boolean', 'long': 'java.lang.Long',
          'double': 'java.lang.Double', 'short': 'java.lang.Short', 'byte': 'java.lang.Byte', 'char': 'java.lang.Character'}


@java_class('android.util.NoSuchPropertyException')
class NoSuchPropertyException(java_lang.RuntimeException):
    java_name = 'android.util.NoSuchPropertyException'


@java_class('android.util.Property')
class Property(JavaObject):
    def __init__(self, kind, name):
        self._name = name
        self._type = kind

    @staticmethod
    def of(host_type, value_type, name):
        return ReflectiveProperty(host_type, value_type, name)

    def isReadOnly(self):
        return False

    def set(self, target, value):
        raise _exc('java.lang.UnsupportedOperationException', 'Property %s is read-only' % self.getName())

    def get(self, target):
        raise _exc('java.lang.AbstractMethodError', 'android.util.Property.get')

    def getName(self):
        return self._name

    def getType(self):
        return self._type


def _types_match(value_type, member_type):
    if member_type == value_type:
        return True
    if member_type.isPrimitive():
        box = _BOXES.get(member_type.getName())
        return box is not None and value_type is not None and value_type.getName() == box
    return False


def _undeclared(member):
    if isinstance(member, jvm.Method):
        return member.return_type is None
    return isinstance(member, jvm.Field) and member.type_name is None


@java_class('android.util.ReflectiveProperty')
class ReflectiveProperty(Property):
    def __init__(self, holder, value_type, name):
        Property.__init__(self, value_type, name)
        self._setter = None
        self._getter = None
        self._field = None
        capitalized = Character.toUpperCase(name[0]) + name[1:]
        try:
            self._getter = holder.getMethod('get' + capitalized)
        except jvm.NoSuchMethodException:
            try:
                self._getter = holder.getMethod('is' + capitalized)
            except jvm.NoSuchMethodException:
                try:
                    self._field = holder.getField(name)
                except jvm.NoSuchFieldException:
                    raise NoSuchPropertyException('No accessor method or field found for property with name ' + name)
                field_type = self._field.getType()
                if not _undeclared(self._field) and not _types_match(value_type, field_type):
                    raise NoSuchPropertyException('Underlying type (%s) does not match Property type (%s)' % (field_type.toString(), _class_string(value_type)))
                return
        getter_type = value_type if _undeclared(self._getter) else self._getter.getReturnType()
        if not _types_match(value_type, getter_type):
            raise NoSuchPropertyException('Underlying type (%s) does not match Property type (%s)' % (getter_type.toString(), _class_string(value_type)))
        try:
            self._setter = holder.getMethod('set' + capitalized, getter_type)
        except jvm.NoSuchMethodException:
            self._setter = None

    def set(self, target, value):
        if self._setter is not None:
            try:
                self._setter.invoke(target, value)
            except jvm.InvocationTargetException as error:
                raise java_lang.RuntimeException(error.getCause())
            except java_lang.IllegalAccessException:
                raise java_lang.AssertionError()
        elif self._field is not None:
            try:
                self._field.set(target, value)
            except java_lang.IllegalAccessException:
                raise java_lang.AssertionError()
        else:
            raise _exc('java.lang.UnsupportedOperationException', 'Property %s is read-only' % self.getName())

    def get(self, target):
        if self._getter is not None:
            try:
                return self._getter.invoke(target)
            except jvm.InvocationTargetException as error:
                raise java_lang.RuntimeException(error.getCause())
            except java_lang.IllegalAccessException:
                raise java_lang.AssertionError()
        if self._field is not None:
            try:
                return self._field.get(target)
            except java_lang.IllegalAccessException:
                raise java_lang.AssertionError()
        raise java_lang.AssertionError()

    def isReadOnly(self):
        return self._setter is None and self._field is None


def _class_string(java):
    return 'null' if java is None else java.toString()


@java_class('android.util.IntProperty')
class IntProperty(Property):
    def __init__(self, name):
        Property.__init__(self, jvm.require_class('java.lang.Integer'), name)

    def setValue(self, target, value):
        raise _exc('java.lang.AbstractMethodError', 'android.util.IntProperty.setValue')

    def set(self, target, value):
        if value is None:
            raise _exc('java.lang.NullPointerException')
        self.setValue(target, int(value))


@java_class('android.util.FloatProperty')
class FloatProperty(Property):
    def __init__(self, name):
        Property.__init__(self, jvm.require_class('java.lang.Float'), name)

    def setValue(self, target, value):
        raise _exc('java.lang.AbstractMethodError', 'android.util.FloatProperty.setValue')

    def set(self, target, value):
        if value is None:
            raise _exc('java.lang.NullPointerException')
        self.setValue(target, jvm.Float32(jvm.float32(value)))
