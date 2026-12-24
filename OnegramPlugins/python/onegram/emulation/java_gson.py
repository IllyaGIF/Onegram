import json
from collections.abc import Mapping

from onegram.jvm import JavaObject, java_class, signature


def _object(value, visiting):
    if value is None or isinstance(value, (str, int, bool)):
        return value
    if isinstance(value, float):
        return value
    identity = id(value)
    if identity in visiting:
        from onegram.emulation.java_lang import IllegalArgumentException
        raise IllegalArgumentException('Circular reference in JSON object graph')
    visiting.add(identity)
    try:
        if isinstance(value, Mapping):
            return {str(key): _object(item, visiting) for key, item in value.items()}
        if isinstance(value, (list, tuple, set, frozenset)):
            return [_object(item, visiting) for item in value]
        klass = type(value)
        java_name = getattr(klass, 'java_name', None) or getattr(klass, '__javaname__', '')
        if java_name.startswith(('android.', 'androidx.')):
            return None
        if hasattr(value, 'name') and callable(value.name) and 'Enum' in str(klass.__mro__):
            return str(value.name())
        fields = getattr(value, '__dict__', None)
        if fields is None:
            from onegram.emulation.java_lang import UnsupportedOperationException
            raise UnsupportedOperationException('JSON serialization is not supported for %s' % klass.__name__)
        return {str(key): _object(item, visiting) for key, item in fields.items()
                if not str(key).startswith('_') and not callable(item)}
    finally:
        visiting.remove(identity)


@java_class('com.google.gson.Gson')
class Gson(JavaObject):
    _instance = None

    @classmethod
    def instance(cls):
        if cls._instance is None:
            cls._instance = cls()
        return cls._instance

    @signature('java.lang.Object', returns='java.lang.String')
    def toJson(self, value):
        return json.dumps(_object(value, set()), ensure_ascii=False, indent=2, allow_nan=True)
