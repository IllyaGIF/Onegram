from onegram import jvm
from onegram.jvm import JNone, JavaException, JavaObject, PRIMITIVES

jboolean = PRIMITIVES['boolean'][1]
jbyte = PRIMITIVES['byte'][1]
jchar = PRIMITIVES['char'][1]
jshort = PRIMITIVES['short'][1]
jint = PRIMITIVES['int'][1]
jlong = PRIMITIVES['long'][1]
jfloat = PRIMITIVES['float'][1]
jdouble = PRIMITIVES['double'][1]
jvoid = PRIMITIVES['void'][1]

_PRIMITIVE_BY_WRAPPER = {wrapper: primitive for primitive, wrapper in PRIMITIVES.values()}


def jclass(name):
    if isinstance(name, type) and issubclass(name, jvm.PrimitiveValue):
        return name.primitive.java_class
    java = jvm.require_class(name)
    from onegram import ui_bridge
    ui_bridge.note_class_reference(java.getName())
    return java._python_class if java._python_class is not None else java


def _element(element_type):
    if isinstance(element_type, type) and issubclass(element_type, jvm.PrimitiveValue):
        return element_type.primitive
    if isinstance(element_type, str) and element_type in PRIMITIVES:
        return PRIMITIVES[element_type][0]
    return element_type


def jarray(element_type):
    return jvm.array_type(_element(element_type))


def cast(cls, obj):
    if obj is None:
        return None
    if isinstance(cls, type) and issubclass(cls, jvm.PrimitiveValue):
        return cls(obj)
    target = jvm.find_class(cls)
    if target is None or not target.isInstance(obj):
        raise jvm.ClassCastException('%r cannot be cast to %s' % (obj, getattr(target, 'getName', lambda: cls)()))
    return obj


def dynamic_proxy(*interfaces):
    resolved = []
    for interface in interfaces:
        python_class = interface if isinstance(interface, type) else jvm.python_class(interface)
        resolved.append(python_class)
    if not resolved:
        raise TypeError('dynamic_proxy requires at least one interface')
    namespace = {'__module__': __name__, '__java_proxy__': tuple(resolved), '__javaname__': 'java.lang.reflect.Proxy'}
    return jvm.JavaType('DynamicProxy', tuple(resolved), namespace)


def static_proxy(base=None, *interfaces, package=None, modifiers='public'):
    bases = []
    if base is not None:
        bases.append(base if isinstance(base, type) else jvm.python_class(base))
    for interface in interfaces:
        bases.append(interface if isinstance(interface, type) else jvm.python_class(interface))
    if not bases:
        bases.append(JavaObject)
    namespace = {'__module__': __name__, '__java_proxy__': tuple(bases), '__javaname__': (package + '.' if package else '') + 'StaticProxy'}
    return jvm.JavaType('StaticProxy', tuple(bases), namespace)


def constructor(*types):
    def decorate(function):
        function.__java_signature__ = (types, None)
        return function
    return decorate


def method(return_type, argument_types=(), *, modifiers='public'):
    def decorate(function):
        function.__java_signature__ = (tuple(argument_types), return_type)
        return function
    return decorate


def Override(function):
    return function


def detach():
    return None


def set_import_enabled(enabled):
    from onegram import jvm as runtime
    if enabled:
        runtime.install_importer()


def instanceof(obj, cls):
    target = jvm.find_class(cls)
    return target is not None and target.isInstance(obj)


__all__ = ['jclass', 'jarray', 'cast', 'dynamic_proxy', 'static_proxy', 'constructor', 'method', 'Override', 'detach',
           'set_import_enabled', 'instanceof', 'JNone', 'JavaException', 'jboolean', 'jbyte', 'jchar', 'jshort', 'jint',
           'jlong', 'jfloat', 'jdouble', 'jvoid']
