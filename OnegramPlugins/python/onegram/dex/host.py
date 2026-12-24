import collections.abc
import inspect
import threading

from onegram import jcollections, jthreads, jvm
from onegram.dex import runtime
from onegram.dex.jdk_varargs import VARARGS


def _core():
    from onegram.emulation import java_lang_core
    return java_lang_core


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _identity(value):
    return value


host_converters = runtime.host_converters


def convert_arguments(converters, values):
    if converters is None:
        return values
    count = min(len(converters), len(values))
    if count == 1:
        return (converters[0](values[0]),)
    if count == 2:
        return (converters[0](values[0]), converters[1](values[1]))
    return tuple(converter(value) for converter, value in zip(converters, values))


def dex_converter(descriptor):
    return runtime.from_host_converter(descriptor)


def _void(value):
    return None


_signature_cache = {}
_signature_lock = threading.Lock()


def _positional_shape(function):
    key = function
    try:
        cached = _signature_cache.get(key)
    except TypeError:
        cached = None
        key = None
    if cached is not None:
        return cached
    try:
        parameters = inspect.signature(function, follow_wrapped=True).parameters.values()
    except (TypeError, ValueError):
        shape = (None, False)
    else:
        positional = sum(1 for parameter in parameters if parameter.kind in (parameter.POSITIONAL_ONLY, parameter.POSITIONAL_OR_KEYWORD))
        variadic = any(parameter.kind == parameter.VAR_POSITIONAL for parameter in parameters)
        shape = (positional, variadic)
    if key is not None:
        with _signature_lock:
            _signature_cache[key] = shape
    return shape


_JDK_PACKAGES = ('java/', 'javax/')


def _jdk_owner(python):
    for klass in python.__mro__:
        java = klass.__dict__.get('__javaclass__')
        if java is not None:
            name = java.getName().replace('.', '/')
            if name.startswith(_JDK_PACKAGES):
                return name
    return None


def java_varargs(reference, python):
    owner = reference.class_type[1:-1]
    if not owner.startswith(_JDK_PACKAGES):
        owner = _jdk_owner(python) if isinstance(python, type) else None
        if owner is None:
            return None
    return reference.name + '(' + ''.join(reference.proto.parameters) + ')' in VARARGS.get(owner, ())


class CallSite(object):
    __slots__ = ('parameters', 'varargs')

    def __init__(self, reference, python):
        self.parameters = reference.proto.parameters
        self.varargs = java_varargs(reference, python) if self.parameters and self.parameters[-1][0] == '[' else False


def spreads(function, site, bound):
    parameters = site.parameters
    if not parameters or parameters[-1][0] != '[' or site.varargs is False:
        return False
    raw = getattr(function, '__func__', function)
    positional, variadic = _positional_shape(raw)
    if not variadic or positional is None:
        return False
    if bound or hasattr(function, '__self__'):
        positional -= 1
    return len(parameters) - 1 == positional


def spread(arguments):
    tail = arguments[-1]
    return list(arguments[:-1]) + (list(tail) if tail is not None else [])


def descriptor_names(parameters):
    return tuple(runtime.descriptor_to_name(descriptor) for descriptor in parameters)


def member_for(dispatcher, parameters):
    names = descriptor_names(parameters)
    typed = [member for member in dispatcher.members if member.parameter_types is not None]
    for member in typed:
        if member.parameter_types == names:
            return member
    for member in typed:
        if member.matches(names):
            return member
    untyped = [member for member in dispatcher.members if member.parameter_types is None]
    if len(untyped) == 1 and not typed:
        return untyped[0]
    return None


_BUILTIN_BASES = frozenset((object, int, float, str, bool, list, tuple, dict, set, frozenset))


def lookup(cls, name, skip_dex, builtin=False):
    for klass in cls.__mro__:
        if skip_dex and '__dex_class__' in klass.__dict__:
            continue
        if builtin and (klass in _BUILTIN_BASES or klass is jvm.JavaObject):
            continue
        if name in klass.__dict__:
            return klass.__dict__[name], klass
    return None, None


def _no_method(kind, reference, owner):
    return _exc('java.lang.NoSuchMethodError', 'No %s method %s%s in class %s or its super classes' % (
        kind, reference.name, reference.proto.descriptor, owner))


def _incompatible(reference, expected):
    return _exc('java.lang.IncompatibleClassChangeError', 'The method \'%s%s\' was expected to be of type %s' % (
        reference.name, reference.proto.descriptor, expected))


def _member_caller(member, site, receiver_argument):
    function = member.function
    bound = not member.static
    use_spread = spreads(function, site, bound)
    direct = type(member)._call_original is jvm._Executable._call_original
    if member.static:
        if receiver_argument:
            def call_static_receiver(this, arguments):
                if use_spread:
                    arguments = spread(arguments)
                if direct and not member._xposed_hooks:
                    return member.function(this, *arguments)
                return member.call(None, (this, *arguments))
            return call_static_receiver

        def call_static(this, arguments):
            values = spread(arguments) if use_spread else arguments
            if direct and not member._xposed_hooks:
                return member.function(*values)
            return member.call(None, values)
        return call_static

    def call_instance(this, arguments):
        values = spread(arguments) if use_spread else arguments
        if direct and not member._xposed_hooks:
            return member.function(this, *values)
        return member.call(this, values)
    return call_instance


def _dispatcher_caller(dispatcher, site, receiver_argument):
    member = member_for(dispatcher, site.parameters)
    if member is not None:
        return _member_caller(member, site, receiver_argument)
    static = dispatcher.static

    def call_selected(this, arguments):
        selected = dispatcher.select(arguments)
        values = spread(arguments) if spreads(selected.function, site, not selected.static) else arguments
        if selected.static:
            return selected.call(None, (this, *values) if receiver_argument else values)
        return selected.call(this, values)
    if static and not receiver_argument:
        return lambda this, arguments: call_selected(None, arguments)
    return call_selected


def _function_caller(function, site, bound):
    use_spread = spreads(function, site, bound)
    if bound:
        def call_function(this, arguments):
            return function(this, *(spread(arguments) if use_spread else arguments))
        return call_function

    def call_unbound(this, arguments):
        return function(*(spread(arguments) if use_spread else arguments))
    return call_unbound


def _dynamic_call(target, site, arguments):
    if isinstance(target, jvm._Bound):
        member = member_for(target._dispatcher, site.parameters)
        if member is not None:
            return member.call(target._instance, spread(arguments) if spreads(member.function, site, True) else arguments)
        return target(*arguments)
    if isinstance(target, jvm._BoundStatic):
        member = member_for(target._dispatcher, site.parameters)
        if member is not None:
            return member.call(None, spread(arguments) if spreads(member.function, site, False) else arguments)
        return target(*arguments)
    function = target.__func__ if inspect.ismethod(target) else target
    if inspect.isfunction(function):
        dispatcher = function.__dict__.get('__java_dispatcher__')
        if dispatcher is not None:
            member = member_for(dispatcher, site.parameters)
            if member is not None and (dispatcher.static or inspect.ismethod(target)):
                receiver = None if dispatcher.static else target.__self__
                return member.call(receiver, spread(arguments) if spreads(member.function, site, not dispatcher.static) else arguments)
    if spreads(target, site, False):
        arguments = spread(arguments)
    return target(*arguments)


def _object_hash(value):
    return jcollections.jhash(value)


def _object_class(value):
    return runtime.class_of(value)


def _object_wait(value, milliseconds=0, nanoseconds=0):
    if milliseconds < 0:
        raise _exc('java.lang.IllegalArgumentException', 'timeout value is negative')
    seconds = milliseconds / 1000.0 + nanoseconds / 1e9 if milliseconds or nanoseconds else None
    jthreads.wait_on(runtime.monitor(value), seconds)


def _object_notify(value):
    condition = runtime.monitor(value)
    with condition:
        condition.notify()


def _object_notify_all(value):
    condition = runtime.monitor(value)
    with condition:
        condition.notify_all()


OBJECT_METHODS = {
    'hashCode()I': lambda this: _object_hash(this),
    'equals(Ljava/lang/Object;)Z': lambda this, other: jcollections.jequals(this, other),
    'toString()Ljava/lang/String;': lambda this: jcollections.jstr(this),
    'getClass()Ljava/lang/Class;': _object_class,
    'notify()V': _object_notify,
    'notifyAll()V': _object_notify_all,
    'wait()V': _object_wait,
    'wait(J)V': _object_wait,
    'wait(JI)V': _object_wait,
}


def _builtin_receiver(cls):
    core = _core()
    if cls is str:
        return (core.String, core.Character), _identity
    if cls is bool:
        return (core.Boolean,), _identity
    if cls is int:
        return (core.BoxedInt,), core.BoxedInt
    if cls is float:
        return (core.BoxedFloat,), core.BoxedFloat
    if cls is core.Float32:
        return (core.Float,), core.Float
    if issubclass(cls, jvm.PrimitiveValue):
        return None, jvm.unwrap
    if cls in (list, tuple, dict, set, frozenset) or (issubclass(cls, collections.abc.Iterator) and not hasattr(cls, 'hasNext')):
        return None, jcollections.python_view
    if cls in (bytes, bytearray):
        return None, lambda value: runtime.array_class('B')(list(value))
    return None, None


def _callable_receiver(reference):
    key = reference.key
    fallback = OBJECT_METHODS.get(key)

    def call_functional(this, arguments):
        if fallback is not None:
            return fallback(this, *arguments)
        if callable(this):
            return this(*arguments)
        raise _no_method('virtual', reference, runtime.type_name(this))
    return call_functional


def _resolve_on_class(cls, reference, skip_dex, receiver_argument=False):
    name = reference.name
    site = CallSite(reference, cls)
    attribute, _owner = lookup(cls, name, skip_dex, receiver_argument)
    if attribute is None:
        return None
    if isinstance(attribute, jvm._Dispatcher):
        if attribute.static and not receiver_argument:
            raise _incompatible(reference, 'virtual')
        return _dispatcher_caller(attribute, site, receiver_argument)
    if isinstance(attribute, staticmethod):
        if not receiver_argument:
            raise _incompatible(reference, 'virtual')
        function = attribute.__func__
        use_spread = spreads(function, site, True)
        return lambda this, arguments: function(this, *(spread(arguments) if use_spread else arguments))
    if inspect.isfunction(attribute):
        return _function_caller(attribute, site, True)
    if isinstance(attribute, runtime.OverloadSet):
        return None
    return lambda this, arguments: _dynamic_call(getattr(this, name), site, arguments)


def _instance_resolver(cls, reference, skip_dex):
    owners, adapter = _builtin_receiver(cls) if not skip_dex else (None, None)
    name = reference.name
    site = CallSite(reference, cls)
    if owners is not None:
        for owner in owners:
            caller = _resolve_on_class(owner, reference, False, True)
            if caller is not None:
                if adapter is _identity:
                    return caller
                return lambda this, arguments, caller=caller: caller(adapter(this), arguments)
        fallback = OBJECT_METHODS.get(reference.key)
        if fallback is not None:
            return lambda this, arguments: fallback(this, *arguments)
        raise _no_method('virtual', reference, runtime.type_name_of_class(cls))
    if adapter is not None:
        view_resolver = {}

        def call_adapted(this, arguments):
            adapted = adapter(this)
            view_class = adapted.__class__
            caller = view_resolver.get(view_class)
            if caller is None:
                caller = _instance_resolver(view_class, reference, False)
                view_resolver[view_class] = caller
            return caller(adapted, arguments)
        return call_adapted
    caller = _resolve_on_class(cls, reference, skip_dex)
    if caller is not None:
        return caller
    functional = _callable_receiver(reference)

    def call_dynamic(this, arguments):
        try:
            target = getattr(this, name)
        except AttributeError:
            return functional(this, arguments)
        return _dynamic_call(target, site, arguments)
    return call_dynamic


class _HostVirtual(object):
    __slots__ = ('reference', 'converters', 'result', 'callers', 'base', 'lock')

    def __init__(self, reference, base):
        self.reference = reference
        self.converters = host_converters(reference.proto.parameters)
        self.result = dex_converter(reference.proto.return_type)
        self.callers = {}
        self.base = base
        self.lock = threading.Lock()

    def caller_for(self, cls):
        caller = self.callers.get(cls)
        if caller is None:
            if self.base is not None:
                caller = _resolve_on_class(self.base, self.reference, True)
                if caller is None:
                    caller = _instance_resolver(cls, self.reference, True)
            else:
                caller = _instance_resolver(cls, self.reference, hasattr(cls, '__dex_class__'))
            with self.lock:
                if len(self.callers) < 32:
                    self.callers[cls] = caller
        return caller

    def __call__(self, this, *values):
        if this is None or (this.__class__ is int and this == 0):
            reference = self.reference
            raise _exc('java.lang.NullPointerException', "Attempt to invoke virtual method '%s %s.%s(%s)' on a null object reference" % (
                runtime.descriptor_to_name(reference.proto.return_type), runtime.descriptor_to_name(reference.class_type), reference.name,
                ', '.join(descriptor_names(reference.proto.parameters))))
        caller = self.callers.get(this.__class__)
        if caller is None:
            caller = self.caller_for(this.__class__)
        arguments = convert_arguments(self.converters, values)
        return self.result(caller(this, arguments))


def virtual_call(linker, base, reference):
    caller = _HostVirtual(reference, base)
    if base is None and reference.class_type == 'Ljava/lang/String;' and reference.key == 'equals(Ljava/lang/Object;)Z':
        from onegram.emulation.java_lang_core import String
        descriptor = String.__dict__['equals']
        member = next((item for item in String.__javaclass__.getDeclaredMethods() if item.name == 'equals'), None)

        def equals(this, other):
            if isinstance(this, str) and String.__dict__.get('equals') is descriptor and not getattr(member, '_xposed_hooks', ()):
                return 1 if isinstance(other, str) and this == other else 0
            return caller(this, other)

        return equals
    return caller.__call__


def _resolve_static(python, reference):
    name = reference.name
    site = CallSite(reference, python)
    attribute, _owner = lookup(python, name, False)
    if attribute is None:
        try:
            target = getattr(python, name)
        except AttributeError:
            raise _no_method('static', reference, python.__javaclass__.getName() if hasattr(python, '__javaclass__') else python.__name__)
        return lambda arguments: _dynamic_call(target, site, arguments)
    if isinstance(attribute, jvm._Dispatcher):
        caller = _dispatcher_caller(attribute, site, False)
        if attribute.static:
            return lambda arguments: caller(None, arguments)
        return lambda arguments: caller(arguments[0], arguments[1:])
    if isinstance(attribute, staticmethod):
        caller = _function_caller(attribute.__func__, site, False)
        return lambda arguments: caller(None, arguments)
    if isinstance(attribute, classmethod):
        bound = attribute.__get__(None, python)
        caller = _function_caller(bound, site, False)
        return lambda arguments: caller(None, arguments)
    if inspect.isfunction(attribute):
        caller = _function_caller(attribute, site, False)
        return lambda arguments: caller(None, arguments)
    if hasattr(attribute, '__get__'):
        target = attribute.__get__(None, python)
        return lambda arguments: _dynamic_call(target, site, arguments)
    if callable(attribute):
        caller = _function_caller(attribute, site, False)
        return lambda arguments: caller(None, arguments)
    raise _no_method('static', reference, python.__javaclass__.getName() if hasattr(python, '__javaclass__') else python.__name__)


def static_call(linker, java, reference):
    python = java._python_class
    if python is None:
        raise _no_method('static', reference, java.getName())
    caller = _resolve_static(python, reference)
    converters = host_converters(reference.proto.parameters)
    result = dex_converter(reference.proto.return_type)
    if converters is None:
        return lambda *values: result(caller(values))
    return lambda *values: result(caller(convert_arguments(converters, values)))


def construct(linker, python, arguments, reference):
    initializer = python.__init__
    if spreads(initializer, CallSite(reference, python), True):
        arguments = spread(arguments)
    return python(*arguments)


def initialize_super(linker, python, instance, arguments, reference):
    initializer = python.__init__
    if initializer is object.__init__:
        if arguments:
            raise _no_method('direct', reference, python.__javaclass__.getName() if hasattr(python, '__javaclass__') else python.__name__)
        return
    if spreads(initializer, CallSite(reference, python), True):
        arguments = spread(arguments)
    initializer(instance, *arguments)
