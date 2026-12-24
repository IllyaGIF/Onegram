from typing import Any, Optional

from onegram import jvm, sink

__all__ = ('find_class', 'java_class', 'get_method', 'get_constructor', 'get_field', 'get_private_field', 'set_private_field', 'get_static_private_field', 'set_static_private_field')


def _report(message):
    import traceback
    sink.write(6, 'hook_utils', '%s\n%s' % (message, traceback.format_exc()))


def find_class(class_name: str):
    try:
        from java import jclass
        return jclass(str(class_name))
    except Exception:
        _report("Error finding class '%s'" % class_name)
        return None


def _java_lang_class(target):
    if isinstance(target, jvm.JavaClass):
        return target
    if isinstance(target, type):
        java = getattr(target, '__javaclass__', None)
        if java is not None:
            return java
    return jvm.find_class(type(target))


def _find_declared_field(java_class, field_name):
    current = java_class
    while current is not None:
        python_class = current._python_class
        if python_class is not None:
            fields = python_class.__dict__.get('__java_fields__', {})
            if field_name in fields:
                field = fields[field_name]
                field.setAccessible(True)
                return field
            if field_name in python_class.__dict__ and not callable(python_class.__dict__[field_name]):
                return jvm.Field(python_class, field_name, None, not isinstance(python_class.__dict__[field_name], property))
        current = current.getSuperclass()
    return None


def java_class(clazz: Any) -> Optional[Any]:
    if clazz is None:
        return None
    if isinstance(clazz, str):
        name = clazz.strip()
        if name.startswith('[') or name.endswith('[]'):
            from onegram.dex import runtime as dex_runtime
            dimensions = 0
            while name.endswith('[]'):
                name = name[:-2].rstrip()
                dimensions += 1
            descriptor = '[' * dimensions + dex_runtime.name_to_descriptor(name)
            return dex_runtime.array_class(descriptor[1:]).__javaclass__
        found = jvm.find_class(name)
        if found is None:
            sink.write(6, 'hook_utils', "Class '%s' not found" % name)
        return found
    return jvm.find_class(clazz)


def _parameter_classes(param_types):
    classes = [java_class(param_type) for param_type in param_types]
    return None if any(item is None for item in classes) else classes


def get_method(clazz: Any, method_name: str, *param_types: Any) -> Optional[Any]:
    owner = java_class(clazz)
    parameters = _parameter_classes(param_types)
    if owner is None or parameters is None:
        return None
    current = owner
    while current is not None:
        try:
            method = current.getDeclaredMethod(method_name, *parameters)
        except jvm.NoSuchMethodException:
            current = current.getSuperclass()
            continue
        method.setAccessible(True)
        return method
    sink.write(6, 'hook_utils', "Method '%s' not found in class hierarchy of %s" % (method_name, owner.getName()))
    return None


def get_constructor(clazz: Any, *param_types: Any) -> Optional[Any]:
    owner = java_class(clazz)
    parameters = _parameter_classes(param_types)
    if owner is None or parameters is None:
        return None
    try:
        constructor = owner.getDeclaredConstructor(*parameters)
    except jvm.NoSuchMethodException:
        sink.write(6, 'hook_utils', 'Matching constructor not found in %s' % owner.getName())
        return None
    constructor.setAccessible(True)
    return constructor


def get_field(clazz: Any, field_name: str) -> Optional[Any]:
    owner = java_class(clazz)
    if owner is None:
        return None
    field = _find_declared_field(owner, field_name)
    if field is None:
        sink.write(6, 'hook_utils', "Field '%s' not found in class hierarchy of %s" % (field_name, owner.getName()))
    return field


def _accessor(target, field_name):
    for klass in type(target).__mro__:
        accessor = klass.__dict__.get('__private_fields__', {}).get(field_name)
        if accessor is not None:
            return accessor
    return None


def _instance_value(target, field_name):
    accessor = _accessor(target, field_name)
    if accessor is not None:
        return True, accessor[0](target), None
    instance_dict = getattr(target, '__dict__', None)
    if instance_dict is not None and field_name in instance_dict:
        return True, instance_dict[field_name], field_name
    return False, None, None


def get_private_field(obj: Any, field_name: str) -> Optional[Any]:
    try:
        found, value, _name = _instance_value(obj, field_name)
        if found:
            return value
        field = _find_declared_field(_java_lang_class(obj), field_name)
        if field is None:
            sink.write(6, 'hook_utils', "Field '%s' not found in class hierarchy of %s" % (field_name, type(obj).__name__))
            return None
        return field.get(obj)
    except Exception:
        _report("Error accessing field '%s'" % field_name)
        return None


def set_private_field(obj: Any, field_name: str, new_value: Any) -> bool:
    try:
        accessor = _accessor(obj, field_name)
        if accessor is not None and accessor[1] is not None:
            accessor[1](obj, new_value)
            return True
        found, _value, name = _instance_value(obj, field_name)
        if found and name is not None:
            setattr(obj, name, new_value)
            return True
        field = _find_declared_field(_java_lang_class(obj), field_name)
        if field is None:
            sink.write(6, 'hook_utils', "Field '%s' not found in class hierarchy of %s" % (field_name, type(obj).__name__))
            return False
        field.set(obj, new_value)
        return True
    except Exception:
        _report("Error setting field '%s'" % field_name)
        return False


def get_static_private_field(clazz: Any, field_name: str) -> Optional[Any]:
    try:
        java_class = _java_lang_class(clazz)
        field = _find_declared_field(java_class, field_name)
        if field is None:
            sink.write(6, 'hook_utils', "Field '%s' not found in class hierarchy of %s" % (field_name, java_class.getName()))
            return None
        return field.get(None)
    except Exception:
        _report("Error accessing static field '%s'" % field_name)
        return None


def set_static_private_field(clazz: Any, field_name: str, new_value: Any) -> bool:
    try:
        java_class = _java_lang_class(clazz)
        field = _find_declared_field(java_class, field_name)
        if field is None:
            sink.write(6, 'hook_utils', "Field '%s' not found in class hierarchy of %s" % (field_name, java_class.getName()))
            return False
        field.set(None, new_value)
        return True
    except Exception:
        _report("Error setting static field '%s'" % field_name)
        return False
