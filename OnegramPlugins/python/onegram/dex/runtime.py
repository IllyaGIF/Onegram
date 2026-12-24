import math
import struct
import threading
import types
import weakref

from onegram import jcollections, jthreads, jvm
from onegram.dex import cache, compiler, reflect
from onegram.dex import format as dexformat

_pack_f = struct.Struct('<f').pack
_unpack_f = struct.Struct('<f').unpack
_pack_i = struct.Struct('<i').pack
_unpack_d = struct.Struct('<d').unpack
_pack_q = struct.Struct('<q').pack

PRIMITIVE_NAMES = {'I': 'int', 'J': 'long', 'Z': 'boolean', 'B': 'byte', 'S': 'short', 'C': 'char', 'F': 'float', 'D': 'double', 'V': 'void'}
DEFAULTS = {'I': 0, 'J': 0, 'Z': False, 'B': 0, 'S': 0, 'C': '\x00', 'F': 0.0, 'D': 0.0}


def _core():
    from onegram.emulation import java_lang_core
    return java_lang_core


def _exc(name, message=None):
    return jcollections._exc(name, message)


def descriptor_to_name(descriptor):
    if descriptor in PRIMITIVE_NAMES:
        return PRIMITIVE_NAMES[descriptor]
    if descriptor.startswith('['):
        return descriptor.replace('/', '.')
    return descriptor[1:-1].replace('/', '.')


def name_to_descriptor(name):
    for descriptor, primitive in PRIMITIVE_NAMES.items():
        if primitive == name:
            return descriptor
    if name.startswith('['):
        return name.replace('.', '/')
    return 'L' + name.replace('.', '/') + ';'


def F32(value):
    try:
        return _unpack_f(_pack_f(value))[0]
    except OverflowError:
        return math.copysign(math.inf, value)


def FV(value):
    if value.__class__ is int:
        return _unpack_f(_pack_i(((value + 2147483648) & 4294967295) - 2147483648))[0]
    return value


def DV(value):
    if value.__class__ is int:
        return _unpack_d(_pack_q(((value + 9223372036854775808) & 18446744073709551615) - 9223372036854775808))[0]
    return value


def F2I(value):
    if value != value:
        return 0
    if value >= 2147483647.0:
        return 2147483647
    if value <= -2147483648.0:
        return -2147483648
    return int(value)


def F2L(value):
    if value != value:
        return 0
    if value >= 9.223372036854776e18:
        return 9223372036854775807
    if value <= -9.223372036854776e18:
        return -9223372036854775808
    return int(value)


def IDIV(left, right):
    if right == 0:
        raise _exc('java.lang.ArithmeticException', 'divide by zero')
    if left == -2147483648 and right == -1:
        return -2147483648
    quotient = abs(left) // abs(right)
    return quotient if (left < 0) == (right < 0) else -quotient


def IREM(left, right):
    if right == 0:
        raise _exc('java.lang.ArithmeticException', 'divide by zero')
    remainder = abs(left) % abs(right)
    return -remainder if left < 0 else remainder


def LDIV(left, right):
    if right == 0:
        raise _exc('java.lang.ArithmeticException', 'divide by zero')
    if left == -9223372036854775808 and right == -1:
        return -9223372036854775808
    quotient = abs(left) // abs(right)
    return quotient if (left < 0) == (right < 0) else -quotient


LREM = IREM


def FDIV(left, right):
    if right == 0.0:
        if left != left or left == 0.0:
            return math.nan
        return math.copysign(math.inf, left) * math.copysign(1.0, right)
    return left / right


def FREM(left, right):
    if right == 0.0 or left != left or right != right or math.isinf(left):
        return math.nan
    if math.isinf(right):
        return left
    return math.fmod(left, right)


def FCMP(left, right, bias):
    if left != left or right != right:
        return bias
    return (left > right) - (left < right)


def EQ(left, right):
    if left is right:
        return True
    left_type = left.__class__
    right_type = right.__class__
    if left_type is int:
        if right_type is int:
            return left == right
        return left == 0 and right is None
    if left is None:
        return right_type is int and right == 0
    if left_type is str and right_type is str:
        return left == right
    if left_type is not bool and right_type is not bool and isinstance(left, int) and isinstance(right, int):
        return left == right and -128 <= left <= 127 and left.getClass() == right.getClass()
    return False


def ISZERO(value):
    return value is None or (value.__class__ is int and value == 0)


def REF(value):
    if value.__class__ is int and value == 0:
        return None
    return value


def box(value):
    cls = value.__class__
    if cls is int:
        return _core().BoxedInt(value)
    if cls is float:
        return _core().BoxedFloat(value)
    return value


def _host_long(value):
    return _core().Long(value)


def _host_char(value):
    return chr(value & 0xffff) if value.__class__ is int else value


def _host_float(value):
    return _core().Float32(FV(value))


def _host_reference(value):
    if value.__class__ is int and value == 0:
        return None
    return value


_HOST_CONVERTERS = {'I': None, 'S': None, 'B': None, 'J': _host_long, 'Z': bool, 'C': _host_char, 'F': _host_float, 'D': DV,
                    'L': _host_reference, '[': _host_reference, 'V': None}


def host_converters(parameters):
    converters = tuple(_HOST_CONVERTERS[descriptor[0]] for descriptor in parameters)
    if all(converter is None for converter in converters):
        return None
    return tuple(converter or _identity for converter in converters)


def to_host(value, descriptor):
    converter = _HOST_CONVERTERS[descriptor[0]]
    return value if converter is None else converter(value)


_PRIMITIVE_BITS = {'I': 32, 'J': 64, 'S': 16, 'B': 8}


def from_host(value, descriptor):
    kind = descriptor[0]
    if isinstance(value, jvm.PrimitiveValue):
        value = value.value
    if kind == 'L' or kind == '[':
        if value is None or value is jvm.JNone:
            return None
        cls = value.__class__
        if cls is int:
            return _core().BoxedInt(value)
        if cls is float:
            return _core().BoxedFloat(value)
        if cls is _core().Float32:
            return _core().Float(value)
        if kind == '[' and cls in (bytes, bytearray, tuple):
            return array_class(descriptor[1:])(list(value))
        return value
    if kind == 'V':
        return None
    if value is None or value is jvm.JNone:
        return DEFAULT_REGISTERS[kind]
    if kind == 'Z':
        return 1 if value else 0
    if kind == 'C':
        return ord(value) if isinstance(value, str) else int(value) & 0xffff
    if kind == 'F':
        return F32(float(value))
    if kind == 'D':
        return float(value)
    return _core().wrap(int(value), _PRIMITIVE_BITS[kind])


_from_host_converters = {}


def from_host_converter(descriptor):
    kind = descriptor[0]
    key = descriptor if kind == '[' else kind
    converter = _from_host_converters.get(key)
    if converter is not None:
        return converter
    if kind in ('L', '['):
        core = _core()
        boxed_int, boxed_float, boxed_single = core.BoxedInt, core.BoxedFloat, core.Float
        single = core.Float32
        array_component = descriptor[1:] if kind == '[' else None

        def convert(value):
            if isinstance(value, jvm.PrimitiveValue):
                value = value.value
            if value is None or value is jvm.JNone:
                return None
            cls = value.__class__
            if cls is int:
                return boxed_int(value)
            if cls is float:
                return boxed_float(value)
            if cls is single:
                return boxed_single(value)
            if array_component is not None and cls in (bytes, bytearray, tuple):
                return array_class(array_component)(list(value))
            return value
    elif kind == 'V':
        def convert(value):
            return None
    else:
        default = DEFAULT_REGISTERS[kind]
        if kind == 'Z':
            operation = lambda value: 1 if value else 0
        elif kind == 'C':
            operation = lambda value: ord(value) if isinstance(value, str) else int(value) & 0xffff
        elif kind == 'F':
            operation = lambda value: F32(float(value))
        elif kind == 'D':
            operation = float
        else:
            wrap = _core().wrap
            bits = _PRIMITIVE_BITS[kind]
            operation = lambda value: wrap(int(value), bits)

        def convert(value):
            if isinstance(value, jvm.PrimitiveValue):
                value = value.value
            if value is None or value is jvm.JNone:
                return default
            return operation(value)
    if len(_from_host_converters) < 512:
        _from_host_converters[key] = convert
    return convert


DEFAULT_REGISTERS = {'I': 0, 'J': 0, 'S': 0, 'B': 0, 'Z': 0, 'C': 0, 'F': 0.0, 'D': 0.0}
_array_classes = {}


def array_class(component_descriptor):
    cached = _array_classes.get(component_descriptor)
    if cached is not None:
        return cached
    if component_descriptor in PRIMITIVE_NAMES:
        result = jvm.array_type(PRIMITIVE_NAMES[component_descriptor])
    elif component_descriptor.startswith('['):
        result = jvm.array_type(array_class(component_descriptor[1:]).__javaclass__)
    else:
        element = jvm.find_class(descriptor_to_name(component_descriptor)) or jvm.find_class('java.lang.Object')
        result = jvm.array_type(element)
    _array_classes[component_descriptor] = result
    return result


def ALEN(array):
    if array is None or array.__class__ is int:
        raise _exc('java.lang.NullPointerException', 'Attempt to get length of null array')
    return len(array)


def _check_index(array, index):
    if array is None or array.__class__ is int:
        raise _exc('java.lang.NullPointerException', 'Attempt to read from null array')
    if index < 0 or index >= len(array):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; index=%d' % (len(array), index))


def AGET(array, index):
    _check_index(array, index)
    return list.__getitem__(array, index)


def AGET_OBJECT(array, index):
    _check_index(array, index)
    value = list.__getitem__(array, index)
    cls = value.__class__
    if cls is int or cls is float:
        return box(value)
    return value


def AGET_BOOLEAN(array, index):
    _check_index(array, index)
    return 1 if list.__getitem__(array, index) else 0


def AGET_CHAR(array, index):
    _check_index(array, index)
    value = list.__getitem__(array, index)
    return ord(value) if value.__class__ is str else int(value)


def _component(array):
    java = getattr(array.__class__, '__javaclass__', None)
    return java.getComponentType().getName() if java is not None and java.getComponentType() is not None else None


def APUT(array, index, value):
    _check_index(array, index)
    if value.__class__ is int:
        component = _component(array)
        if component == 'float':
            value = FV(value)
        elif component == 'double':
            value = DV(value)
    array[index] = value


def APUT_OBJECT(array, index, value):
    _check_index(array, index)
    value = REF(value)
    if value is not None:
        java = getattr(array.__class__, '__javaclass__', None)
        component = java.getComponentType() if java is not None else None
        if component is not None and component.getName() != 'java.lang.Object' and not is_instance(value, component):
            raise _exc('java.lang.ArrayStoreException', '%s cannot be stored in an array of type %s' % (type_name(value), java.getName()))
    list.__setitem__(array, index, value)


def APUT_BOOLEAN(array, index, value):
    _check_index(array, index)
    list.__setitem__(array, index, bool(value))


def APUT_CHAR(array, index, value):
    _check_index(array, index)
    list.__setitem__(array, index, chr(value & 0xffff) if value.__class__ is int else value)


def APUT_NUMBER(array, index, value):
    _check_index(array, index)
    array[index] = value


def FILL(array, values):
    if array is None or array.__class__ is int:
        raise _exc('java.lang.NullPointerException', 'Attempt to fill null array')
    component = _component(array)
    if len(values) > len(array):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'fill-array-data: length=%d; index=%d' % (len(array), len(values)))
    for index, value in enumerate(values):
        if component == 'float':
            array[index] = FV(value)
        elif component == 'double':
            array[index] = DV(value)
        elif component == 'char':
            list.__setitem__(array, index, chr(value & 0xffff))
        elif component == 'boolean':
            list.__setitem__(array, index, bool(value))
        else:
            array[index] = value


_value_monitors = {}
_weak_monitors = weakref.WeakKeyDictionary()
_identity_monitors = {}
_monitors_lock = threading.Lock()


def monitor(value):
    if value is None or value.__class__ is int and value == 0:
        raise _exc('java.lang.NullPointerException', 'Attempt to lock a null object')
    if hasattr(value, '__dict__'):
        return jthreads.monitor(value)
    with _monitors_lock:
        if isinstance(value, (str, int, float, bytes, frozenset)):
            key = (value.__class__, value)
            table = _value_monitors
        else:
            try:
                condition = _weak_monitors.get(value)
            except TypeError:
                key = id(value)
                table = _identity_monitors
            else:
                if condition is None:
                    condition = threading.Condition(threading.RLock())
                    _weak_monitors[value] = condition
                return condition
        condition = table.get(key)
        if condition is None:
            condition = threading.Condition(threading.RLock())
            table[key] = condition
        return condition


def MONITOR_ENTER(value):
    monitor(value).acquire()


def MONITOR_EXIT(value):
    try:
        monitor(value).release()
    except RuntimeError:
        raise _exc('java.lang.IllegalMonitorStateException', 'monitor-exit on unowned monitor')


def THROW(value):
    if value is None or (value.__class__ is int and value == 0):
        return _exc('java.lang.NullPointerException', 'throw with null exception')
    if isinstance(value, BaseException):
        return value
    return _exc('java.lang.ClassCastException', '%s is not a Throwable' % type_name(value))


def class_of(value):
    if getattr(value.__class__, 'getClass', None) is not None:
        result = value.getClass()
        if isinstance(result, jvm.JavaClass):
            return result
    return jvm.find_class(type_name(value)) or jvm.find_class('java.lang.Object')


def type_name_of_class(cls):
    java = cls.__dict__.get('__javaclass__') if isinstance(cls, type) else None
    if java is None:
        java = getattr(cls, '__javaclass__', None)
    if java is not None:
        return java.getName()
    if issubclass(cls, str):
        return 'java.lang.String'
    if issubclass(cls, bool):
        return 'java.lang.Boolean'
    if issubclass(cls, int):
        return 'java.lang.Integer' if not issubclass(cls, _core().Long) else 'java.lang.Long'
    if issubclass(cls, float):
        return 'java.lang.Float' if issubclass(cls, _core().Float32) else 'java.lang.Double'
    if issubclass(cls, (list, tuple)):
        return 'java.util.List'
    if issubclass(cls, dict):
        return 'java.util.Map'
    if issubclass(cls, (set, frozenset)):
        return 'java.util.Set'
    return cls.__module__ + '.' + cls.__qualname__


def type_name(value):
    java = getattr(value.__class__, '__javaclass__', None)
    if java is not None:
        try:
            return value.getClass().getName()
        except Exception:
            return java.getName()
    if isinstance(value, str):
        return 'java.lang.String' if len(value) != 1 else 'java.lang.Character'
    return type_name_of_class(value.__class__)


def is_instance(value, java_class):
    if value is None:
        return False
    if java_class is None:
        return False
    dex_target = getattr(java_class._python_class, '__dex_class__', None) if java_class._python_class is not None else None
    dex_value = getattr(value.__class__, '__dex_class__', None)
    if dex_target is not None:
        return dex_value is not None and dex_value.is_subtype_of(dex_target)
    if dex_value is not None and dex_value.implements_host(java_class):
        return True
    name = java_class.getName()
    if name == 'java.lang.Object':
        return True
    if java_class.isArray():
        value_java = getattr(value.__class__, '__javaclass__', None)
        if value_java is None or not value_java.isArray():
            return False
        return _array_assignable(java_class, value_java)
    return java_class.isInstance(value)


def _array_assignable(target, source):
    target_component = target.getComponentType()
    source_component = source.getComponentType()
    if target_component.isPrimitive() or source_component.isPrimitive():
        return target_component.getName() == source_component.getName()
    if target_component.getName() == 'java.lang.Object':
        return True
    if target_component.isArray() and source_component.isArray():
        return _array_assignable(target_component, source_component)
    source_python = source_component._python_class
    target_python = target_component._python_class
    if source_python is None or target_python is None:
        return target_component.getName() == source_component.getName()
    dex_target = getattr(target_python, '__dex_class__', None)
    dex_source = getattr(source_python, '__dex_class__', None)
    if dex_target is not None:
        return dex_source is not None and dex_source.is_subtype_of(dex_target)
    return issubclass(source_python, target_python) or (dex_source is not None and dex_source.implements_host(target_component))


def java_throwable(error):
    throwable = jvm.find_class('java.lang.Throwable')._python_class
    if isinstance(error, throwable) or isinstance(error, jvm.JavaException):
        return error
    if isinstance(error, ZeroDivisionError):
        converted = _exc('java.lang.ArithmeticException', str(error))
    elif isinstance(error, RecursionError):
        converted = _exc('java.lang.StackOverflowError', 'stack size exceeded')
    elif isinstance(error, MemoryError):
        converted = _exc('java.lang.OutOfMemoryError', str(error))
    elif isinstance(error, IndexError):
        converted = _exc('java.lang.ArrayIndexOutOfBoundsException', str(error))
    elif isinstance(error, AttributeError):
        text = str(error)
        converted = _exc('java.lang.NullPointerException' if "'NoneType'" in text else 'java.lang.NoSuchFieldError', text)
    elif isinstance(error, KeyError):
        converted = _exc('java.util.NoSuchElementException', str(error))
    elif isinstance(error, NotImplementedError):
        converted = _exc('java.lang.UnsupportedOperationException', str(error))
    elif isinstance(error, (ValueError, UnicodeError)):
        converted = _exc('java.lang.IllegalArgumentException', str(error))
    elif isinstance(error, TypeError):
        converted = _exc('java.lang.IllegalArgumentException', str(error))
    elif isinstance(error, OSError):
        converted = _exc('java.io.IOException', str(error))
    else:
        converted = _exc('java.lang.RuntimeException', '%s: %s' % (type(error).__name__, error))
    converted.__cause__ = error
    converted.__traceback__ = error.__traceback__
    return converted


_base_env = []


def base_env():
    if _base_env:
        return _base_env[0]
    environment = {
        '_F32': F32, '_FV': FV, '_DV': DV, '_F2I': F2I, '_F2L': F2L, '_IDIV': IDIV, '_IREM': IREM, '_LDIV': LDIV, '_LREM': LREM, '_FDIV': FDIV,
        '_FREM': FREM, '_FCMP': FCMP, '_EQ': EQ, '_ISZERO': ISZERO, '_REF': REF, '_ALEN': ALEN, '_FILL': FILL, '_THROW': THROW,
        '_MONITOR_ENTER': MONITOR_ENTER, '_MONITOR_EXIT': MONITOR_EXIT, '_VerifyError': jvm.require_class('java.lang.VerifyError')._python_class,
        '_Exception': Exception, '_AGET_INT': AGET, '_AGET_WIDE': AGET, '_AGET_OBJECT': AGET_OBJECT, '_AGET_BOOLEAN': AGET_BOOLEAN,
        '_AGET_BYTE': AGET, '_AGET_CHAR': AGET_CHAR, '_AGET_SHORT': AGET, '_APUT_INT': APUT, '_APUT_WIDE': APUT, '_APUT_OBJECT': APUT_OBJECT,
        '_APUT_BOOLEAN': APUT_BOOLEAN, '_APUT_BYTE': APUT_NUMBER, '_APUT_CHAR': APUT_CHAR, '_APUT_SHORT': APUT_NUMBER,
    }
    _base_env.append(environment)
    return environment


class PendingNew(object):
    __slots__ = ('python_class', 'java_class')

    def __init__(self, python_class, java_class):
        self.python_class = python_class
        self.java_class = java_class

    def __repr__(self):
        return '<uninitialized %s>' % self.java_class.getName()


def field_attribute(owner_descriptor, name):
    return owner_descriptor + name


class DexField(object):
    __slots__ = ('owner', 'name', 'type', 'access', 'static', 'attribute', 'reflect', 'index')

    def __init__(self, owner, encoded):
        self.owner = owner
        self.index = encoded.ref.index
        self.name = encoded.ref.name
        self.type = encoded.ref.type
        self.access = encoded.access
        self.static = encoded.static
        self.attribute = field_attribute(owner.descriptor, self.name)
        self.reflect = None


class DexMethod(object):
    def __init__(self, owner, encoded):
        self.owner = owner
        self.ref = encoded.ref
        self.name = encoded.ref.name
        self.proto = encoded.ref.proto
        self.key = encoded.ref.key
        self.access = encoded.access
        self.code = encoded.code
        self.static = bool(self.access & dexformat.ACC_STATIC)
        self.private = bool(self.access & dexformat.ACC_PRIVATE)
        self.varargs = bool(self.access & dexformat.ACC_VARARGS)
        self.abstract = self.code is None
        self.constructor = self.name == '<init>'
        self.synchronized = bool(self.access & (dexformat.ACC_SYNCHRONIZED | dexformat.ACC_DECLARED_SYNCHRONIZED))
        self._compiled = None
        self._lock = threading.Lock()
        self.member = None
        self.entry = self._entry_first
        self._argument_converters = None

    def describe(self):
        return '%s->%s%s' % (self.owner.descriptor, self.name, self.proto.descriptor)

    def compile(self):
        compiled = getattr(self, '_compiled', None)
        if compiled is not None:
            return compiled
        from onegram import execution
        with execution.engine_initialization():
            return self._compile()

    def _compile(self):
        with self._lock:
            if self._compiled is not None:
                return self._compiled
            if self.code is None:
                raise _exc('java.lang.AbstractMethodError', self.describe())
            from onegram.dex import native
            function = native.compile_method(self)
            if function is not None:
                if self.synchronized:
                    function = self._synchronized(function)
                self._compiled = function
                self.refresh_entry()
                return function
            cached = cache.read(self)
            if cached is not None:
                code, recipe = cached
                try:
                    env = compiler.rebuild_environment(self, recipe)
                except (ValueError, TypeError, IndexError, KeyError, compiler.CompileError):
                    cached = None
            if cached is None:
                compiler_ = compiler.MethodCompiler(self.owner.linker, self)
                source, env = compiler_.compile()
                filename = '<dex %s>' % self.describe()
                try:
                    code = compile(source, filename, 'exec')
                except SyntaxError as error:
                    raise _exc('java.lang.VerifyError', 'Failed to translate %s: %s' % (self.describe(), error))
            namespace = dict(base_env())
            namespace.update(env)
            namespace['__name__'] = 'dex'
            exec(code, namespace)
            for name, value in env.items():
                install = getattr(value, 'install', None)
                if install is not None:
                    install(namespace, name)
            function = namespace['_dex_method']
            if cached is None:
                cache.write(self, code, compiler_.recipe)
            if self.synchronized:
                function = self._synchronized(function)
            self._compiled = function
            self.refresh_entry()
            return function

    def _synchronized(self, function):
        if self.static:
            owner = self.owner

            def static_locked(*arguments):
                with monitor(owner.java):
                    return function(*arguments)
            return static_locked

        def locked(this, *arguments):
            with monitor(this):
                return function(this, *arguments)
        return locked

    def _entry_first(self, *arguments):
        self.compile()
        return self.entry(*arguments)

    def refresh_entry(self):
        if self._compiled is not None:
            self.entry = self._hooked_entry if self.member._xposed_hooks else self._compiled

    def _hooked_entry(self, *arguments):
        return self.call_hooked(arguments)

    def call_hooked(self, arguments):
        if self.static:
            this = None
            values = arguments
        else:
            this = arguments[0]
            values = arguments[1:]
        host = [to_host(value, descriptor) for value, descriptor in zip(values, self.proto.parameters)]
        result = self.member.call(this, host)
        return from_host(result, self.proto.return_type)

    def pack_arguments(self, host_arguments):
        parameters = self.proto.parameters
        if not self.varargs or not parameters:
            return host_arguments
        arguments = list(host_arguments)
        fixed = len(parameters) - 1
        if len(arguments) == len(parameters):
            last = arguments[-1]
            if last is None or hasattr(last.__class__, '__javaclass__') and last.__class__.__javaclass__.isArray() or last.__class__ is list:
                return arguments
        if len(arguments) < fixed:
            return arguments
        component = parameters[-1][1:]
        packed = self.owner.linker.array(component)([from_host(value, component) for value in arguments[fixed:]])
        return arguments[:fixed] + [packed]

    def call_raw(self, this, host_arguments):
        host_arguments = self.pack_arguments(host_arguments)
        if len(host_arguments) != len(self.proto.parameters):
            raise _exc('java.lang.IllegalArgumentException', 'Wrong number of arguments for %s; expected %d, got %d' % (
                self.describe(), len(self.proto.parameters), len(host_arguments)))
        converters = self._argument_converters
        if converters is None:
            converters = tuple(from_host_converter(descriptor) for descriptor in self.proto.parameters)
            self._argument_converters = converters
        values = tuple(converter(value) for converter, value in zip(converters, host_arguments))
        function = self._compiled or self.compile()
        if self.static:
            self.owner.ensure_initialized()
            result = function(*values)
        else:
            if this is None:
                raise _exc('java.lang.NullPointerException', 'Attempt to invoke %s on a null object reference' % self.describe())
            result = function(this, *values)
        return to_host(result, self.proto.return_type)

    def accepts(self, arguments):
        arguments = self.pack_arguments(arguments)
        if len(arguments) != len(self.proto.parameters):
            return False
        for value, descriptor in zip(arguments, self.proto.parameters):
            if not _host_matches(value, descriptor, self.owner.linker):
                return False
        return True


def _host_matches(value, descriptor, linker):
    kind = descriptor[0]
    if isinstance(value, jvm.PrimitiveValue):
        return value.primitive.name == PRIMITIVE_NAMES.get(kind)
    if kind in 'IJSB':
        return isinstance(value, int) and not isinstance(value, bool)
    if kind == 'Z':
        return isinstance(value, bool)
    if kind == 'C':
        return (isinstance(value, str) and len(value) == 1) or (isinstance(value, int) and not isinstance(value, bool))
    if kind in 'FD':
        return isinstance(value, (int, float)) and not isinstance(value, bool)
    if value is None:
        return True
    try:
        target = linker.resolve(descriptor)
    except Exception:
        return True
    return is_instance(value, target) or (kind == '[' and isinstance(value, (list, tuple)))


class _DexMember(jvm.Method):
    def __init__(self, method, python_class):
        parameters = [descriptor_to_name(descriptor) for descriptor in method.proto.parameters]
        jvm.Method.__init__(self, python_class, method.name, self._invoke_raw, parameters, descriptor_to_name(method.proto.return_type), method.static)
        self.dex_method = method
        self.modifiers = method.access & 0xffff

    def _hooks_changed(self):
        self.dex_method.refresh_entry()
        jvm.Method._hooks_changed(self)

    def _invoke_raw(self, *arguments):
        if self.dex_method.static:
            return self.dex_method.call_raw(None, arguments)
        return self.dex_method.call_raw(arguments[0], arguments[1:])

    def _call_original(self, this_object, arguments):
        return self.dex_method.call_raw(this_object, arguments)

    def getParameterTypes(self):
        classes = self._parameter_classes
        if classes is None:
            linker = self.dex_method.owner.linker
            classes = tuple(linker.resolve(descriptor) for descriptor in self.dex_method.proto.parameters)
            self._parameter_classes = classes
        return jvm.array_type('java.lang.Class')(classes)

    def getReturnType(self):
        return self.dex_method.owner.linker.resolve(self.dex_method.proto.return_type)

    def getDeclaringClass(self):
        return self.dex_method.owner.java

    def isVarArgs(self):
        return bool(self.dex_method.access & dexformat.ACC_VARARGS)

    def isBridge(self):
        return bool(self.dex_method.access & dexformat.ACC_BRIDGE)

    def isSynthetic(self):
        return bool(self.dex_method.access & dexformat.ACC_SYNTHETIC)

    def isDefault(self):
        return self.dex_method.owner.interface and not self.dex_method.abstract and not self.dex_method.static

    def getExceptionTypes(self):
        signature = reflect.system_annotation(self.dex_method.owner.member_annotations('methods', self.dex_method.ref.index), 'Throws')
        linker = self.dex_method.owner.linker
        values = [linker.resolve(item.value) for item in signature.elements['value'].value] if signature is not None else []
        return jvm.array_type('java.lang.Class')(values)

    def getDeclaredAnnotations(self):
        return jvm.array_type('java.lang.annotation.Annotation')(reflect.member_annotations(self, 'methods', self.dex_method.ref.index))

    getAnnotations = getDeclaredAnnotations

    def getAnnotation(self, annotation_class):
        for annotation in self.getDeclaredAnnotations():
            if annotation.annotationType() == annotation_class:
                return annotation
        return None

    def isAnnotationPresent(self, annotation_class):
        return self.getAnnotation(annotation_class) is not None

    def getParameterAnnotations(self):
        owner = self.dex_method.owner
        sets = owner.member_annotations('parameters', self.dex_method.ref.index)
        annotation_array = jvm.array_type('java.lang.annotation.Annotation')
        rows = [annotation_array(reflect.runtime_annotations(owner.linker, item)) for item in sets]
        while len(rows) < len(self.dex_method.proto.parameters):
            rows.append(annotation_array([]))
        return jvm.array_type(annotation_array.__javaclass__)(rows)

    def getDefaultValue(self):
        owner = self.dex_method.owner
        default = reflect.system_annotation(owner.class_annotations(), 'AnnotationDefault')
        if default is None:
            return None
        value = default.elements['value'].value.elements.get(self.name)
        return reflect.decode(owner.linker, value, self.dex_method.proto.return_type) if value is not None else None

    def getGenericReturnType(self):
        return self.getReturnType()

    def getGenericParameterTypes(self):
        return self.getParameterTypes()

    def toString(self):
        parameters = ','.join(descriptor_to_name(descriptor) for descriptor in self.dex_method.proto.parameters)
        return '%s%s %s.%s(%s)' % (_modifier_text(self.modifiers), descriptor_to_name(self.dex_method.proto.return_type),
                                   self.dex_method.owner.name, self.name, parameters)

    __repr__ = toString


class _DexConstructor(jvm.Constructor):
    def __init__(self, method, python_class):
        parameters = [descriptor_to_name(descriptor) for descriptor in method.proto.parameters]
        jvm.Constructor.__init__(self, python_class, self._initialize, parameters)
        self.dex_method = method
        self.modifiers = method.access & 0xffff

    def _hooks_changed(self):
        self.dex_method.refresh_entry()

    def _initialize(self, this, *arguments):
        self.dex_method.call_raw(this, arguments)

    def _call_original(self, this_object, arguments):
        return self.dex_method.call_raw(this_object, arguments)

    def newInstance(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], (list, tuple)) and len(self.parameter_types) != 1:
            arguments = tuple(arguments[0])
        owner = self.dex_method.owner
        instance = owner.allocate()
        try:
            self.call(instance, list(arguments))
        except Exception as error:
            raise jvm.InvocationTargetException(error) from error
        return instance

    def getParameterTypes(self):
        linker = self.dex_method.owner.linker
        return jvm.array_type('java.lang.Class')([linker.resolve(descriptor) for descriptor in self.dex_method.proto.parameters])

    def getDeclaringClass(self):
        return self.dex_method.owner.java

    def toString(self):
        parameters = ','.join(descriptor_to_name(descriptor) for descriptor in self.dex_method.proto.parameters)
        return '%s%s(%s)' % (_modifier_text(self.modifiers), self.dex_method.owner.name, parameters)

    __repr__ = toString


class _DexReflectField(jvm.Field):
    def __init__(self, field, python_class):
        jvm.Field.__init__(self, python_class, field.name, descriptor_to_name(field.type), field.static)
        self.dex_field = field
        self.modifiers = field.access & 0xffff

    def get(self, target):
        field = self.dex_field
        if field.static:
            field.owner.ensure_initialized()
            return stored_to_host(field.owner.python.__dict__[field.attribute], field.type)
        if target is None:
            raise _exc('java.lang.NullPointerException')
        if not isinstance(target, field.owner.python):
            raise _exc('java.lang.IllegalArgumentException', 'Expected receiver of type %s, but got %s' % (field.owner.name, type_name(target)))
        return stored_to_host(target.__dict__.get(field.attribute, DEFAULTS.get(field.type[0])), field.type)

    def set(self, target, value):
        field = self.dex_field
        value = _coerce_field(value, field.type)
        if field.static:
            field.owner.ensure_initialized()
            setattr(field.owner.python, field.attribute, value)
        else:
            if target is None:
                raise _exc('java.lang.NullPointerException')
            if not isinstance(target, field.owner.python):
                raise _exc('java.lang.IllegalArgumentException', 'Expected receiver of type %s, but got %s' % (field.owner.name, type_name(target)))
            target.__dict__[field.attribute] = value

    getInt = getLong = getBoolean = getFloat = getDouble = getShort = getByte = getChar = get
    setInt = setLong = setBoolean = setFloat = setDouble = setShort = setByte = setChar = set

    def getType(self):
        return self.dex_field.owner.linker.resolve(self.dex_field.type)

    def getDeclaringClass(self):
        return self.dex_field.owner.java

    def getGenericType(self):
        return self.getType()

    def isSynthetic(self):
        return bool(self.dex_field.access & dexformat.ACC_SYNTHETIC)

    def isEnumConstant(self):
        return bool(self.dex_field.access & dexformat.ACC_ENUM)

    def getDeclaredAnnotations(self):
        index = self.dex_field.index
        return jvm.array_type('java.lang.annotation.Annotation')(reflect.member_annotations(self, 'fields', index))

    getAnnotations = getDeclaredAnnotations

    def getAnnotation(self, annotation_class):
        for annotation in self.getDeclaredAnnotations():
            if annotation.annotationType() == annotation_class:
                return annotation
        return None

    def isAnnotationPresent(self, annotation_class):
        return self.getAnnotation(annotation_class) is not None

    def toString(self):
        return '%s%s %s.%s' % (_modifier_text(self.modifiers), descriptor_to_name(self.dex_field.type), self.dex_field.owner.name, self.name)

    __repr__ = toString


def _modifier_text(modifiers):
    names = []
    for flag, name in ((0x1, 'public'), (0x4, 'protected'), (0x2, 'private'), (0x400, 'abstract'), (0x8, 'static'), (0x10, 'final'),
                       (0x80, 'transient'), (0x40, 'volatile'), (0x20, 'synchronized'), (0x100, 'native'), (0x800, 'strictfp')):
        if modifiers & flag:
            names.append(name)
    return ' '.join(names) + (' ' if names else '')


def stored_to_host(value, descriptor):
    kind = descriptor[0]
    if kind == 'F':
        return _core().Float32(value)
    if kind == 'J':
        return _core().Long(value)
    return value


def _coerce_field(value, descriptor):
    kind = descriptor[0]
    if isinstance(value, jvm.PrimitiveValue):
        value = value.value
    if kind in 'L[':
        return value
    if value is None:
        raise _exc('java.lang.IllegalArgumentException', 'Cannot set primitive field to null')
    if kind == 'Z':
        return bool(value)
    if kind == 'C':
        return chr(value & 0xffff) if isinstance(value, int) and not isinstance(value, bool) else value
    if kind in 'IJSB':
        bits = {'I': 32, 'J': 64, 'S': 16, 'B': 8}[kind]
        return _core().wrap(int(value), bits)
    if kind == 'F':
        return F32(float(value))
    if kind == 'D':
        return float(value)
    return value


class OverloadSet(object):
    def __init__(self, name, members, python_class):
        self.name = name
        self.members = members
        self.python_class = python_class

    def _base_attribute(self):
        for base in self.python_class.__mro__[1:]:
            if self.name in base.__dict__:
                return base.__dict__[self.name]
        return None

    def _select(self, arguments):
        count = len(arguments)
        candidates = [member for member in self.members if len(member.dex_method.proto.parameters) == count or
                      (member.dex_method.varargs and count >= len(member.dex_method.proto.parameters) - 1)]
        for member in candidates:
            if member.dex_method.accepts(arguments):
                return member
        if self._base_attribute() is not None:
            return None
        return candidates[0] if candidates else None

    def __get__(self, instance, owner):
        overloads = self

        def bound(*arguments):
            member = overloads._select(arguments)
            if member is None:
                attribute = overloads._base_attribute()
                if attribute is None:
                    raise TypeError('No overload of %s accepts %d argument(s)' % (overloads.name, len(arguments)))
                if hasattr(attribute, '__get__'):
                    attribute = attribute.__get__(instance, owner)
                return attribute(*arguments)
            if member.static:
                return member.call(None, list(arguments))
            target = instance
            values = list(arguments)
            if target is None:
                if not values:
                    raise TypeError('%s requires an instance' % overloads.name)
                target = values.pop(0)
            return member.call(target, values)
        bound.__name__ = self.name
        return bound


def _consistent(bases):
    try:
        types.new_class('_probe', tuple(bases))
    except TypeError:
        return False
    return True


class DexClass(object):
    def __init__(self, linker, class_def):
        self.linker = linker
        self.class_def = class_def
        self.descriptor = class_def.type
        self.name = descriptor_to_name(self.descriptor)
        self.access = class_def.access
        self.interface = bool(self.access & dexformat.ACC_INTERFACE)
        self.abstract = bool(self.access & (dexformat.ACC_ABSTRACT | dexformat.ACC_INTERFACE))
        self.enum = bool(self.access & dexformat.ACC_ENUM)
        self.superclass = None
        self.super_dex = None
        self.interfaces = []
        self.dex_interfaces = []
        self.host_interfaces = []
        self.fields = {}
        self.methods = {}
        self.methods_by_name = {}
        self.python = None
        self.java = None
        self.instance_defaults = {}
        self._state = 0
        self._init_thread = None
        self._init_lock = threading.RLock()
        self._vtable = {}
        self._annotations = None

    def define(self):
        class_def = self.class_def
        linker = self.linker
        if class_def.superclass is not None:
            self.superclass = linker.resolve_class_for_definition(class_def.superclass, self)
            self.super_dex = getattr(self.superclass._python_class, '__dex_class__', None)
        self.interfaces = [linker.resolve_class_for_definition(descriptor, self) for descriptor in class_def.interfaces]
        for interface in self.interfaces:
            dex_interface = getattr(interface._python_class, '__dex_class__', None) if interface._python_class is not None else None
            if dex_interface is not None:
                self.dex_interfaces.append(dex_interface)
            else:
                self.host_interfaces.append(interface)
        static_fields, instance_fields, direct_methods, virtual_methods = class_def.data()
        for encoded in static_fields + instance_fields:
            field = DexField(self, encoded)
            self.fields[(field.name, field.type)] = field
        for encoded in direct_methods + virtual_methods:
            method = DexMethod(self, encoded)
            self.methods[method.key] = method
            self.methods_by_name.setdefault(method.name, []).append(method)
        defaults = dict(self.super_dex.instance_defaults) if self.super_dex is not None else {}
        for field in self.fields.values():
            if not field.static:
                defaults[field.attribute] = DEFAULTS.get(field.type[0])
        self.instance_defaults = defaults
        self._build_python()

    def _base_classes(self):
        if self.interface:
            candidates = [interface._python_class for interface in self.interfaces if interface._python_class is not None]
            first = [jvm.JavaObject]
        else:
            superclass = self.superclass._python_class if self.superclass is not None else jvm.JavaObject
            candidates = [interface._python_class for interface in self.interfaces if interface._python_class is not None]
            first = [superclass]
        bases = list(first) if not self.interface else []
        for candidate in candidates:
            if any(issubclass(base, candidate) for base in bases):
                continue
            trial = [base for base in bases if not issubclass(candidate, base)] + [candidate]
            if _consistent(trial):
                bases = trial
        if not bases:
            bases = first
        return tuple(bases)

    def _exposes(self, name, overloads, bases):
        if not compiler.safe_identifier(name):
            return False
        if all(member.dex_method.private or member.dex_method.static for member in overloads):
            return not any(name in base.__dict__ for klass in bases for base in klass.__mro__)
        return True

    def _build_python(self):
        namespace = {'__module__': 'dex', '__javaname__': self.name, '__dex_class__': self, '__qualname__': self.name.rsplit('.', 1)[-1]}
        for field in self.fields.values():
            if field.static:
                namespace[field.attribute] = DEFAULTS.get(field.type[0])
        simple = self.name.rsplit('.', 1)[-1].replace('$', '_')
        bases = self._base_classes()
        python = types.new_class(simple, bases, exec_body=lambda body: body.update(namespace))
        if getattr(python, '__abstractmethods__', None):
            python.__abstractmethods__ = frozenset()
        self.python = python
        java = reflect.DexJavaClass(self)
        python.__javaclass__ = java
        self.java = java
        members = []
        constructors = []
        by_name = {}
        for method in self.methods.values():
            if method.constructor:
                constructor = _DexConstructor(method, python)
                method.member = constructor
                constructors.append(constructor)
                continue
            member = _DexMember(method, python)
            method.member = member
            if method.name == '<clinit>':
                continue
            members.append(member)
            by_name.setdefault(method.name, []).append(member)
        reflect_fields = {}
        for field in self.fields.values():
            field.reflect = _DexReflectField(field, python)
            reflect_fields[field.name] = field.reflect
        python.__java_methods__ = tuple(members)
        python.__java_constructors__ = tuple(constructors)
        python.__java_fields__ = reflect_fields
        for name, overloads in by_name.items():
            if self._exposes(name, overloads, bases):
                setattr(python, name, OverloadSet(name, overloads, python))
        if constructors:
            python.__init__ = self._initializer(constructors)

    def _initializer(self, constructors):
        dex_class = self

        def __init__(instance, *arguments):
            dex_class.ensure_initialized()
            for key, value in dex_class.instance_defaults.items():
                instance.__dict__.setdefault(key, value)
            count = len(arguments)
            candidates = [item for item in constructors if len(item.dex_method.proto.parameters) == count or
                          (item.dex_method.varargs and count >= len(item.dex_method.proto.parameters) - 1)]
            selected = None
            for candidate in candidates:
                if candidate.dex_method.accepts(arguments):
                    selected = candidate
                    break
            if selected is None:
                if not candidates:
                    raise TypeError('No constructor of %s accepts %d argument(s)' % (dex_class.name, count))
                selected = candidates[0]
            selected.call(instance, list(arguments))
        return __init__

    def allocate(self):
        self.ensure_initialized()
        if self.abstract:
            raise _exc('java.lang.InstantiationError', self.name)
        python = self.python
        instance = python.__new__(python)
        instance.__dict__.update(self.instance_defaults)
        return instance

    def ensure_initialized(self):
        if self._state == 2:
            return
        if self._state == 3:
            raise _exc('java.lang.NoClassDefFoundError', 'Could not initialize class %s' % self.name)
        with self._init_lock:
            if self._state == 2:
                return
            if self._state == 1 and self._init_thread == threading.get_ident():
                return
            if self._state == 3:
                raise _exc('java.lang.NoClassDefFoundError', 'Could not initialize class %s' % self.name)
            self._state = 1
            self._init_thread = threading.get_ident()
            try:
                if self.super_dex is not None and not self.interface:
                    self.super_dex.ensure_initialized()
                self._apply_static_values()
                clinit = self.methods.get('<clinit>()V')
                if clinit is not None:
                    clinit.compile()()
                self._state = 2
            except BaseException as error:
                self._state = 3
                if not isinstance(error, Exception):
                    raise
                throwable = jvm.find_class('java.lang.Error')._python_class
                if isinstance(error, throwable):
                    raise
                wrapped = _exc('java.lang.ExceptionInInitializerError', None)
                wrapped.__cause__ = error
                raise wrapped from error
            finally:
                self._init_thread = None

    def _apply_static_values(self):
        values = self.class_def.static_values()
        if not values:
            return
        static_fields = [field for field in self.class_def.data()[0]]
        for encoded, value in zip(static_fields, values):
            field = self.fields[(encoded.ref.name, encoded.ref.type)]
            setattr(self.python, field.attribute, self.linker.constant_value(value, field.type))

    def _annotation_directory(self):
        if self._annotations is None:
            self._annotations = self.class_def.annotations() or {'class': {}, 'fields': {}, 'methods': {}, 'parameters': {}}
        return self._annotations

    def class_annotations(self):
        return self._annotation_directory()['class']

    def member_annotations(self, kind, index):
        return self._annotation_directory()[kind].get(index, {} if kind != 'parameters' else [])

    def is_subtype_of(self, other):
        if other is self:
            return True
        if self.super_dex is not None and self.super_dex.is_subtype_of(other):
            return True
        for interface in self.dex_interfaces:
            if interface.is_subtype_of(other):
                return True
        return False

    def implements_host(self, java_class):
        python = java_class._python_class
        if python is not None and issubclass(self.python, python):
            return True
        for interface in self.host_interfaces:
            if interface == java_class or (python is not None and interface._python_class is not None and issubclass(interface._python_class, python)):
                return True
        for interface in self.dex_interfaces:
            if interface.implements_host(java_class):
                return True
        if self.super_dex is not None:
            return self.super_dex.implements_host(java_class)
        return False

    def find_field(self, name, descriptor):
        current = self
        while current is not None:
            field = current.fields.get((name, descriptor))
            if field is not None:
                return field
            for interface in current.dex_interfaces:
                found = interface.find_field(name, descriptor)
                if found is not None:
                    return found
            current = current.super_dex
        return None

    def find_method(self, key):
        current = self
        while current is not None:
            method = current.methods.get(key)
            if method is not None:
                return method
            current = current.super_dex
        return self._find_interface_method(key)

    def _find_interface_method(self, key):
        seen = set()
        pending = [self]
        while pending:
            current = pending.pop(0)
            if current is None or id(current) in seen:
                continue
            seen.add(id(current))
            if current is not self or current.interface:
                method = current.methods.get(key)
                if method is not None and not method.static:
                    return method
            pending.extend(current.dex_interfaces)
            if current.super_dex is not None:
                pending.append(current.super_dex)
        return None

    def virtual_target(self, key):
        cached = self._vtable.get(key, _MISSING)
        if cached is not _MISSING:
            return cached
        current = self
        target = None
        while current is not None:
            method = current.methods.get(key)
            if method is not None and not method.static and not method.constructor and not method.abstract:
                target = method
                break
            current = current.super_dex
        if target is None:
            default = self._find_interface_method(key)
            if default is not None and not default.abstract:
                target = default
        self._vtable[key] = target
        return target

    def host_base(self):
        current = self
        while current.super_dex is not None:
            current = current.super_dex
        if current.superclass is None:
            return jvm.JavaObject
        return current.superclass._python_class


_MISSING = object()


class _Installable(object):
    def install(self, namespace, name):
        self._namespace = namespace
        self._name = name

    def _replace(self, value):
        namespace = getattr(self, '_namespace', None)
        if namespace is not None:
            namespace[self._name] = value


class _ClassConstant(_Installable):
    def __init__(self, linker, descriptor):
        self.linker = linker
        self.descriptor = descriptor

    def __call__(self):
        java = self.linker.resolve(self.descriptor)
        self._replace(lambda: java)
        return java


class _NewInstance(_Installable):
    def __init__(self, linker, descriptor):
        self.linker = linker
        self.descriptor = descriptor

    def __call__(self):
        java = self.linker.resolve(self.descriptor)
        dex = getattr(java._python_class, '__dex_class__', None) if java._python_class is not None else None
        if dex is not None:
            dex.ensure_initialized()
            allocate = dex.allocate
            self._replace(allocate)
            return allocate()
        if java._python_class is None or java.isInterface():
            raise _exc('java.lang.InstantiationError', java.getName())
        python = java._python_class

        def pending():
            return PendingNew(python, java)
        self._replace(pending)
        return pending()


class _NewArray(_Installable):
    def __init__(self, linker, descriptor):
        self.linker = linker
        self.descriptor = descriptor

    def __call__(self, length):
        cls = self.linker.array(self.descriptor[1:])

        def create(size):
            if size < 0:
                raise _exc('java.lang.NegativeArraySizeException', str(size))
            return cls(size)
        self._replace(create)
        return create(length)


class _FilledArray(_Installable):
    def __init__(self, linker, descriptor):
        self.linker = linker
        self.descriptor = descriptor

    def __call__(self, *values):
        component = self.descriptor[1:]
        cls = self.linker.array(component)
        reference = component[0] in ('L', '[')

        def create(*items):
            if reference:
                return cls([REF(item) for item in items])
            return cls(list(items))
        self._replace(create)
        return create(*values)


class _CheckCast(_Installable):
    def __init__(self, linker, descriptor):
        self.linker = linker
        self.descriptor = descriptor

    def __call__(self, value):
        java = self.linker.resolve(self.descriptor)

        def check(item):
            if item is None or (item.__class__ is int and item == 0):
                return
            if not is_instance(item, java):
                raise _exc('java.lang.ClassCastException', '%s cannot be cast to %s' % (type_name(item), java.getName()))
        self._replace(check)
        check(value)


class _InstanceOf(_Installable):
    def __init__(self, linker, descriptor):
        self.linker = linker
        self.descriptor = descriptor

    def __call__(self, value):
        try:
            java = self.linker.resolve(self.descriptor)
        except Exception:
            if value is None or (value.__class__ is int and value == 0):
                return 0
            raise

        def test(item):
            if item is None or (item.__class__ is int and item == 0):
                return 0
            return 1 if is_instance(item, java) else 0
        self._replace(test)
        return test(value)


def _field_error(reference, receiver=None):
    return _exc('java.lang.NoSuchFieldError', 'No field %s of type %s in class %s%s' % (reference.name, reference.type, reference.class_type,
                                                                                         '' if receiver is None else ' or its superclasses'))


class _FieldAccess(_Installable):
    def __init__(self, linker, reference, static, setter):
        self.linker = linker
        self.reference = reference
        self.static = static
        self.setter = setter

    def _resolve(self):
        reference = self.reference
        java = self.linker.resolve(reference.class_type)
        dex = getattr(java._python_class, '__dex_class__', None) if java._python_class is not None else None
        field = dex.find_field(reference.name, reference.type) if dex is not None else None
        return java, dex, field

    def __call__(self, *arguments):
        reference = self.reference
        java, dex, field = self._resolve()
        descriptor = reference.type
        if field is not None:
            attribute = field.attribute
            owner = field.owner
            converter = _store_converter(descriptor)
            reader = _load_converter(descriptor)
            default = DEFAULTS.get(descriptor[0])
            if self.static:
                python = owner.python
                if self.setter:
                    def static_set(value):
                        owner.ensure_initialized()
                        setattr(python, attribute, converter(value))
                    function = static_set
                else:
                    def static_get():
                        owner.ensure_initialized()
                        return reader(getattr(python, attribute, default))
                    function = static_get
            elif self.setter:
                def instance_set(target, value):
                    if target is None or target.__class__ is int:
                        raise _exc('java.lang.NullPointerException', "Attempt to write to field '%s %s.%s' on a null object reference" % (descriptor_to_name(descriptor), owner.name, reference.name))
                    target.__dict__[attribute] = converter(value)
                function = instance_set
            else:
                def instance_get(target):
                    if target is None or target.__class__ is int:
                        raise _exc('java.lang.NullPointerException', "Attempt to read from field '%s %s.%s' on a null object reference" % (descriptor_to_name(descriptor), owner.name, reference.name))
                    return reader(target.__dict__.get(attribute, default))
                function = instance_get
        else:
            name = reference.name
            python = java._python_class
            if python is None:
                raise _field_error(reference)
            converter = _host_store_converter(descriptor)
            reader = _host_load_converter(descriptor)
            host_dex = dex
            if self.static:
                if self.setter:
                    def host_static_set(value):
                        if host_dex is not None:
                            host_dex.ensure_initialized()
                        setattr(python, name, converter(value))
                    function = host_static_set
                else:
                    def host_static_get():
                        if host_dex is not None:
                            host_dex.ensure_initialized()
                        try:
                            return reader(getattr(python, name))
                        except AttributeError:
                            raise _field_error(reference)
                    function = host_static_get
            elif self.setter:
                def host_set(target, value):
                    if target is None or target.__class__ is int:
                        raise _exc('java.lang.NullPointerException', "Attempt to write to field '%s' on a null object reference" % name)
                    setattr(target, name, converter(value))
                function = host_set
            else:
                def host_get(target):
                    if target is None or target.__class__ is int:
                        raise _exc('java.lang.NullPointerException', "Attempt to read from field '%s' on a null object reference" % name)
                    try:
                        value = getattr(target, name)
                    except AttributeError:
                        raise _field_error(reference, target)
                    return reader(value)
                function = host_get
        self._replace(function)
        return function(*arguments)


def _store_converter(descriptor):
    kind = descriptor[0]
    if kind == 'Z':
        return bool
    if kind == 'C':
        return lambda value: chr(value & 0xffff) if value.__class__ is int else value
    if kind == 'F':
        return FV
    if kind == 'D':
        return DV
    if kind in 'L[':
        return REF
    return _identity


def _load_converter(descriptor):
    kind = descriptor[0]
    if kind == 'Z':
        return lambda value: 1 if value else 0
    if kind == 'C':
        return lambda value: ord(value) if value.__class__ is str else int(value)
    return _identity


def _host_store_converter(descriptor):
    converter = _HOST_CONVERTERS[descriptor[0]]
    return converter or _identity


def _host_load_converter(descriptor):
    return from_host_converter(descriptor)


def _identity(value):
    return value


def _caller_for_name(caller):
    loader = caller.owner.linker.loader

    def for_name(name):
        return jvm.require_class('java.lang.Class')._python_class.forName(name, True, loader)
    return for_name


_CALLER_SENSITIVE = {
    ('Ljava/lang/Class;', 'forName(Ljava/lang/String;)Ljava/lang/Class;'): _caller_for_name,
}


class _StaticInvoke(_Installable):
    def __init__(self, linker, reference, caller):
        self.linker = linker
        self.reference = reference
        self.caller = caller

    def __call__(self, *arguments):
        reference = self.reference
        sensitive = _CALLER_SENSITIVE.get((reference.class_type, reference.key))
        if sensitive is not None:
            function = sensitive(self.caller)
            self._replace(function)
            return function(*arguments)
        java = self.linker.resolve(reference.class_type)
        dex = getattr(java._python_class, '__dex_class__', None) if java._python_class is not None else None
        method = dex.find_method(reference.key) if dex is not None else None
        if method is not None:
            owner = method.owner

            def call_dex(*values):
                owner.ensure_initialized()
                return method.entry(*values)
            self._replace(call_dex)
            return call_dex(*arguments)
        function = self.linker.host_static(java, reference)
        self._replace(function)
        return function(*arguments)


class _DirectInvoke(_Installable):
    def __init__(self, linker, reference):
        self.linker = linker
        self.reference = reference

    def __call__(self, *arguments):
        reference = self.reference
        java = self.linker.resolve(reference.class_type)
        dex = getattr(java._python_class, '__dex_class__', None) if java._python_class is not None else None
        method = dex.find_method(reference.key) if dex is not None else None
        if method is not None:
            name = method.describe()

            def call_dex(this, *values):
                if this is None or this.__class__ is int:
                    raise _exc('java.lang.NullPointerException', 'Attempt to invoke direct method %s on a null object reference' % name)
                return method.entry(this, *values)
            self._replace(call_dex)
            return call_dex(*arguments)
        function = self.linker.host_virtual(java._python_class, reference)
        self._replace(function)
        return function(*arguments)


class _VirtualInvoke(_Installable):
    def __init__(self, linker, reference, kind):
        self.linker = linker
        self.reference = reference
        self.kind = kind
        self.cache = {}
        self.host = linker.host_virtual(None, reference)

    def install(self, namespace, name):
        _Installable.install(self, namespace, name)
        self._replace(self.__call__)

    def __call__(self, this, *arguments):
        cls = this.__class__
        target = self.cache.get(cls)
        if target is None:
            if this is None or (cls is int and this == 0):
                raise _exc('java.lang.NullPointerException', 'Attempt to invoke %s method \'%s %s.%s()\' on a null object reference' % (
                    'interface' if self.kind == 'interface' else 'virtual', descriptor_to_name(self.reference.proto.return_type),
                    descriptor_to_name(self.reference.class_type), self.reference.name))
            target = self._resolve(cls)
            if len(self.cache) >= 64:
                self.cache.pop(next(iter(self.cache)))
            self.cache[cls] = target
        return target(this, *arguments)

    def _resolve(self, cls):
        reference = self.reference
        name = reference.name
        for klass in cls.__mro__:
            dex = klass.__dict__.get('__dex_class__')
            if dex is not None:
                method = dex.virtual_target(reference.key)
                if method is not None:
                    return lambda this, *values: method.entry(this, *values)
                break
            if name in klass.__dict__:
                break
        return self.host


class _SuperInvoke(_Installable):
    def __init__(self, linker, reference, caller):
        self.linker = linker
        self.reference = reference
        self.caller = caller

    def __call__(self, *arguments):
        reference = self.reference
        java = self.linker.resolve(reference.class_type)
        target_dex = getattr(java._python_class, '__dex_class__', None) if java._python_class is not None else None
        if target_dex is not None and target_dex.interface:
            start = target_dex
        else:
            start = self.caller.owner.super_dex
        method = None
        current = start
        while current is not None:
            candidate = current.methods.get(reference.key)
            if candidate is not None and not candidate.abstract and not candidate.static:
                method = candidate
                break
            current = current.super_dex if not current.interface else None
        if method is None and start is not None:
            method = start._find_interface_method(reference.key)
            if method is not None and method.abstract:
                method = None
        if method is not None:
            self._replace(lambda this, *values: method.entry(this, *values))
            return method.entry(*arguments)
        if target_dex is None and java.isInterface():
            base = java._python_class
        else:
            base = self.caller.owner.host_base()
        function = self.linker.host_virtual(base, reference)
        self._replace(function)
        return function(*arguments)


class _Constructor(_Installable):
    def __init__(self, linker, reference):
        self.linker = linker
        self.reference = reference

    def __call__(self, this, *arguments):
        reference = self.reference
        java = self.linker.resolve(reference.class_type)
        dex = getattr(java._python_class, '__dex_class__', None) if java._python_class is not None else None
        if dex is not None:
            method = dex.methods.get(reference.key)
            if method is None:
                raise _exc('java.lang.NoSuchMethodError', 'No direct method %s%s in class %s' % (reference.name, reference.proto.descriptor, reference.class_type))

            def construct_dex(instance, *values):
                if instance is None or instance.__class__ is int:
                    raise _exc('java.lang.NullPointerException', 'Attempt to invoke constructor on a null object reference')
                method.entry(instance, *values)
                return instance
            self._replace(construct_dex)
            return construct_dex(this, *arguments)
        converters = host_converters(reference.proto.parameters)
        python = java._python_class
        if java.getName() == 'java.lang.Object':
            def construct_object(instance, *values):
                if isinstance(instance, PendingNew):
                    return instance.python_class()
                return instance
            self._replace(construct_object)
            return construct_object(this, *arguments)
        linker = self.linker

        def construct_host(instance, *values):
            host = [converter(value) for converter, value in zip(converters, values)] if converters is not None else list(values)
            if isinstance(instance, PendingNew):
                return linker.construct_host(instance.python_class, host, reference)
            linker.initialize_host_super(python, instance, host, reference)
            return instance
        self._replace(construct_host)
        return construct_host(this, *arguments)


class _ExceptionDispatcher(object):
    def __init__(self, linker, handler_map):
        self.linker = linker
        self.handler_map = handler_map
        self.resolved = {}

    def _handlers(self, block_start):
        resolved = self.resolved.get(block_start)
        if resolved is None:
            entry = self.handler_map.get(block_start)
            if entry is None:
                resolved = ((), None)
            else:
                handlers, catch_all = entry
                classes = []
                for descriptor, address in handlers:
                    try:
                        classes.append((self.linker.resolve(descriptor), address))
                    except Exception:
                        continue
                resolved = (tuple(classes), catch_all)
            self.resolved[block_start] = resolved
        return resolved

    def __call__(self, block_start, error):
        handlers, catch_all = self._handlers(block_start)
        if not handlers and catch_all is None:
            raise error
        throwable = java_throwable(error)
        for java, address in handlers:
            if is_instance(throwable, java):
                return address, throwable
        if catch_all is not None:
            return catch_all, throwable
        raise error


class Linker(object):
    def __init__(self, loader, dex_files):
        self.loader = loader
        self.dex_files = list(dex_files)
        self.classes = {}
        self._defining = {}
        self._lock = threading.RLock()

    def class_def(self, descriptor):
        for dex in self.dex_files:
            class_def = dex.class_def(descriptor)
            if class_def is not None:
                return class_def
        return None

    def descriptors(self):
        result = []
        for dex in self.dex_files:
            result.extend(dex.class_types())
        return result

    def define(self, descriptor):
        with self._lock:
            existing = self.classes.get(descriptor)
            if existing is not None:
                return existing
            class_def = self.class_def(descriptor)
            if class_def is None:
                return None
            if descriptor in self._defining:
                raise _exc('java.lang.ClassCircularityError', descriptor_to_name(descriptor))
            dex_class = DexClass(self, class_def)
            self._defining[descriptor] = dex_class
            try:
                dex_class.define()
            finally:
                self._defining.pop(descriptor, None)
            self.classes[descriptor] = dex_class
            return dex_class

    def resolve_class_for_definition(self, descriptor, requester):
        try:
            return self.resolve(descriptor)
        except Exception as error:
            if isinstance(error, jvm.JavaException) and type(error).__name__ in ('NoClassDefFoundError', 'ClassCircularityError'):
                raise
            wrapped = _exc('java.lang.NoClassDefFoundError', 'Failed resolution of: %s (required by %s)' % (descriptor, requester.descriptor))
            raise wrapped from error

    def resolve(self, descriptor):
        if descriptor in PRIMITIVE_NAMES:
            return jvm.PRIMITIVES[PRIMITIVE_NAMES[descriptor]][0].java_class
        if descriptor.startswith('['):
            return self.array(descriptor[1:]).__javaclass__
        try:
            return self.loader.loadClass(descriptor_to_name(descriptor))
        except jvm.ClassNotFoundException as error:
            wrapped = _exc('java.lang.NoClassDefFoundError', 'Failed resolution of: %s' % descriptor)
            raise wrapped from error

    def array(self, component):
        if component in PRIMITIVE_NAMES:
            return jvm.array_type(PRIMITIVE_NAMES[component])
        return jvm.array_type(self.resolve(component))

    def constant_value(self, value, descriptor):
        if value is None:
            return None
        kind = value.kind
        if kind == dexformat.VALUE_STRING:
            return value.value
        if kind == dexformat.VALUE_TYPE:
            return self.resolve(value.value)
        if kind == dexformat.VALUE_BOOLEAN:
            return bool(value.value)
        if kind == dexformat.VALUE_CHAR:
            return chr(value.value) if descriptor[0] == 'C' else value.value
        if kind in (dexformat.VALUE_FLOAT, dexformat.VALUE_DOUBLE):
            return float(value.value)
        if kind == dexformat.VALUE_ENUM:
            field = value.value
            owner = self.resolve(field.class_type)
            dex = getattr(owner._python_class, '__dex_class__', None)
            if dex is not None:
                dex.ensure_initialized()
                return owner._python_class.__dict__[field_attribute(dex.descriptor, field.name)]
            return getattr(owner._python_class, field.name)
        if kind == dexformat.VALUE_ARRAY:
            return [self.constant_value(item, 'Ljava/lang/Object;') for item in value.value]
        if kind == dexformat.VALUE_NULL:
            return None
        if descriptor[0] == 'Z':
            return bool(value.value)
        if descriptor[0] == 'C':
            return chr(value.value & 0xffff)
        if descriptor[0] in 'FD':
            return float(value.value)
        return value.value

    def method_member(self, reference):
        java = self.resolve(reference.class_type)
        dex = getattr(java._python_class, '__dex_class__', None) if java._python_class is not None else None
        if dex is not None:
            method = dex.methods.get(reference.key)
            if method is not None:
                return method.member
        names = tuple(descriptor_to_name(descriptor) for descriptor in reference.proto.parameters)
        members = java.getDeclaredConstructors() if reference.name == '<init>' else java.getDeclaredMethods()
        for member in members:
            if (reference.name == '<init>' or member.getName() == reference.name) and member.parameter_types == names:
                return member
        raise _exc('java.lang.NoSuchMethodError', '%s->%s%s' % (reference.class_type, reference.name, reference.proto.descriptor))

    def field_member(self, reference):
        java = self.resolve(reference.class_type)
        dex = getattr(java._python_class, '__dex_class__', None) if java._python_class is not None else None
        if dex is not None:
            field = dex.find_field(reference.name, reference.type)
            if field is not None:
                return field.reflect
        return java.getDeclaredField(reference.name)

    def class_constant(self, descriptor):
        return _ClassConstant(self, descriptor)

    def new_instance(self, descriptor):
        return _NewInstance(self, descriptor)

    def new_array(self, descriptor):
        return _NewArray(self, descriptor)

    def filled_array(self, descriptor):
        return _FilledArray(self, descriptor)

    def check_cast(self, descriptor):
        return _CheckCast(self, descriptor)

    def instance_of(self, descriptor):
        return _InstanceOf(self, descriptor)

    def instance_getter(self, reference):
        return _FieldAccess(self, reference, False, False)

    def instance_setter(self, reference):
        return _FieldAccess(self, reference, False, True)

    def static_getter(self, reference):
        return _FieldAccess(self, reference, True, False)

    def static_setter(self, reference):
        return _FieldAccess(self, reference, True, True)

    def invoke(self, kind, reference, caller):
        if kind == 'static':
            return _StaticInvoke(self, reference, caller)
        if kind == 'direct':
            return _DirectInvoke(self, reference)
        if kind == 'super':
            return _SuperInvoke(self, reference, caller)
        return _VirtualInvoke(self, reference, kind)

    def constructor(self, reference):
        return _Constructor(self, reference)

    def exception_dispatcher(self, method, handler_map):
        return _ExceptionDispatcher(self, handler_map)

    def method_handle_constant(self, dex, index):
        from onegram.dex import invoke
        return invoke.MethodHandleConstant(self, dex, index)

    def method_type_constant(self, proto):
        from onegram.dex import invoke
        return invoke.MethodTypeConstant(self, proto)

    def invoke_polymorphic(self, reference, proto):
        from onegram.dex import invoke
        return invoke.PolymorphicInvoke(self, reference, proto)

    def invoke_custom(self, dex, index, site):
        from onegram.dex import invoke
        return invoke.CustomInvoke(self, dex, index, site)

    def host_static(self, java, reference):
        from onegram.dex import host
        return host.static_call(self, java, reference)

    def host_virtual(self, base, reference):
        from onegram.dex import host
        return host.virtual_call(self, base, reference)

    def construct_host(self, python, arguments, reference):
        from onegram.dex import host
        return host.construct(self, python, arguments, reference)

    def initialize_host_super(self, python, instance, arguments, reference):
        from onegram.dex import host
        return host.initialize_super(self, python, instance, arguments, reference)
