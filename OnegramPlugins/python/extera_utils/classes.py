import inspect
import itertools
import random
import re
import threading
import weakref

from onegram import jvm, mvel

_PRIMITIVES = ('void', 'boolean', 'byte', 'char', 'short', 'int', 'long', 'float', 'double')
_counter = itertools.count(1)
_construction = threading.local()
_lock = threading.RLock()


class ProxyError(TypeError):
    pass


def _type_name(value):
    if value is None:
        return None
    if isinstance(value, str):
        return value
    if isinstance(value, jvm.JavaClass):
        return value.getName()
    if isinstance(value, jvm.Primitive):
        return value.name
    if isinstance(value, type) and issubclass(value, jvm.PrimitiveValue):
        return value.primitive.name
    java = getattr(value, '__javaclass__', None)
    if java is not None:
        return java.getName()
    if isinstance(value, type):
        return {int: 'int', float: 'double', bool: 'boolean', str: 'java.lang.String'}.get(value, value.__name__)
    raise ProxyError('Unsupported Java type %r' % (value,))


def _types(values):
    if values is None:
        return None
    return tuple(_type_name(value) for value in values)


def _annotation_types(function):
    signature = inspect.signature(function)
    parameters = list(signature.parameters.values())[1:]
    if any(parameter.annotation is inspect.Parameter.empty for parameter in parameters):
        return None, None
    returns = signature.return_annotation
    return tuple(_type_name(parameter.annotation) for parameter in parameters), (None if returns is inspect.Signature.empty else _type_name(returns))


def _accepts(types, arguments):
    if types is None:
        return True
    if len(types) != len(arguments):
        return False
    return all(jvm._value_matches(argument, expected) for argument, expected in zip(arguments, types))


class _Member(object):
    kind = None

    def __init__(self):
        self.attribute = None
        self.owner = None

    def __set_name__(self, owner, name):
        self.attribute = name


class _MethodMember(_Member):
    def __init__(self, kind, java_name=None, argument_types=None, return_type=None, function=None):
        _Member.__init__(self)
        self.kind = kind
        self.java_name = java_name
        self.argument_types = argument_types
        self.return_type = return_type
        self.function = function

    def __call__(self, function):
        self.function = function
        return self

    def __get__(self, instance, owner):
        if self.function is None:
            return self
        return self.function.__get__(instance, owner) if instance is not None else self.function


def joverride(name=None, arg_types=None, return_type=None):
    if callable(name) and not isinstance(name, (str, type)):
        member = _MethodMember('override', None, None, None)
        return member(name)
    return _MethodMember('override', name, _types(arg_types), _type_name(return_type) if return_type is not None else None)


def joverload(name, arg_types, return_type=None):
    return _MethodMember('override', name, _types(arg_types), _type_name(return_type) if return_type is not None else None)


def jmethod(*arguments, **keywords):
    name = keywords.get('name')
    return_type = keywords.get('return_type')
    argument_types = keywords.get('arg_types', keywords.get('argument_types'))
    if len(arguments) == 3:
        name, return_type, argument_types = arguments
    elif len(arguments) == 2:
        return_type, argument_types = arguments
    elif len(arguments) == 1:
        if callable(arguments[0]) and not isinstance(arguments[0], (str, type)):
            return _MethodMember('method', None, None, None)(arguments[0])
        name = arguments[0]
    return _MethodMember('method', name, _types(argument_types), _type_name(return_type))


class _MvelMember(_Member):
    def __init__(self, kind, code, arguments=(), return_type=None, name=None):
        _Member.__init__(self)
        self.kind = kind
        self.code = code
        self.argument_names = tuple(argument[0] for argument in arguments)
        self.argument_types = tuple(_type_name(argument[1]) for argument in arguments) if arguments else (() if kind == 'mvel_override' and arguments == [] else None)
        self.return_type = _type_name(return_type)
        self.java_name = name
        mvel.compile_script(code)


def jMVELmethod(return_type=None, arguments=(), code='', name=None):
    return _MvelMember('mvel_method', code, list(arguments), return_type, name)


def jMVELoverride(arguments=None, code='', name=None, return_type=None):
    member = _MvelMember('mvel_override', code, list(arguments) if arguments is not None else [], return_type, name)
    if arguments is None:
        member.argument_types = None
    return member


jmvelmethod = jMVELmethod
jmveloverride = jMVELoverride


class _AccessorSpec(object):
    def __init__(self, kind, name):
        self.kind = kind
        self.name = name


def jgetmethod(name):
    return _AccessorSpec('get', name)


def jsetmethod(name):
    return _AccessorSpec('set', name)


class jfield(_Member):
    kind = 'field'

    def __init__(self, type_name='java.lang.Object', default=None, methods=()):
        _Member.__init__(self)
        self.type_name = _type_name(type_name)
        self.default = default
        self.methods = tuple(methods)

    def __get__(self, instance, owner):
        if instance is None:
            return self
        java = object.__getattribute__(instance, '_java_instance')
        if java is None:
            return instance.__dict__.get('_field_' + self.attribute, self.default)
        return getattr(java, self.attribute)

    def __set__(self, instance, value):
        java = object.__getattribute__(instance, '_java_instance')
        value = jvm.convert(value, self.type_name) if self.type_name in _PRIMITIVES else value
        if java is None:
            instance.__dict__['_field_' + self.attribute] = value
        else:
            setattr(java, self.attribute, value)


class _ConstructorMember(_Member):
    def __init__(self, kind, argument_types=None):
        _Member.__init__(self)
        self.kind = kind
        self.argument_types = argument_types
        self.function = None

    def __call__(self, function):
        self.function = function
        return self

    def __get__(self, instance, owner):
        if self.function is None:
            return self
        return self.function.__get__(instance, owner) if instance is not None else self.function


def jconstructor(arg_types=None):
    if callable(arg_types) and not isinstance(arg_types, (list, tuple)):
        return _ConstructorMember('constructor', None)(arg_types)
    return _ConstructorMember('constructor', _types(arg_types))


def jpreconstructor(arg_types=None):
    if callable(arg_types) and not isinstance(arg_types, (list, tuple)):
        return _ConstructorMember('preconstructor', None)(arg_types)
    return _ConstructorMember('preconstructor', _types(arg_types))


def jclassbuilder():
    def decorate(function):
        function.__jclassbuilder__ = True
        return function
    return decorate


jOverride = joverride
jOverload = joverload
jMethod = jmethod
jField = jfield
jConstructor = jconstructor
jPreconstructor = jpreconstructor
jGetMethod = jgetmethod
jSetMethod = jsetmethod
jClassBuilder = jclassbuilder


@jvm.java_class('com.exteragram.messenger.plugins.PyObj')
class PyObj(jvm.JavaObject):
    def __init__(self, value=None):
        self.value = value

    @staticmethod
    def create(value):
        return PyObj(value)

    def get(self):
        return self.value

    def getObject(self):
        return self.value

    def toString(self):
        return 'PyObj(%r)' % (self.value,)


class ClassBuilder(object):
    def __init__(self, name, base, interfaces):
        self.name = name
        self.base = base
        self.interfaces = list(interfaces)
        self.namespace = {}

    def addField(self, name, type_name, default=None):
        self.namespace[name] = default

    def addMethod(self, name, function):
        self.namespace[name] = function


def _sanitize(name):
    return re.sub(r'[^A-Za-z0-9_]', '_', name or 'Proxy')


def _resolve_class(value):
    if isinstance(value, type):
        return value
    if isinstance(value, jvm.JavaClass):
        if value._python_class is None:
            raise ProxyError('%s cannot be subclassed' % value.getName())
        return value._python_class
    if isinstance(value, str):
        return jvm.python_class(value)
    java = getattr(value, '__javaclass__', None)
    if java is not None and java._python_class is not None:
        return java._python_class
    raise ProxyError('Unsupported Java class %r' % (value,))


def _parent_attribute(bases, name):
    for base in bases:
        for klass in base.__mro__:
            if name in klass.__dict__:
                return klass.__dict__[name], klass
    return None, None


def _call_parent(bases, java_name, instance, arguments, argument_types=None):
    member, owner = _parent_attribute(bases, java_name)
    if member is None:
        if java_name == 'toString':
            return jvm.JavaObject.toString(instance)
        if java_name == 'hashCode':
            return id(instance) & 0x7fffffff
        if java_name == 'equals':
            return instance is arguments[0]
        return None
    if isinstance(member, jvm._Dispatcher):
        if argument_types is not None:
            for candidate in member.members:
                if candidate.parameter_types is not None and tuple(_type_name(item) for item in candidate.parameter_types) == tuple(argument_types):
                    return candidate.call(instance, list(arguments))
        return member.__get__(instance, owner)(*arguments)
    if isinstance(member, staticmethod):
        return member.__func__(*arguments)
    if isinstance(member, classmethod):
        return member.__func__(type(instance), *arguments)
    if callable(member):
        return member(instance, *arguments)
    return member


def _abstract(*arguments):
    return None


class _Overload(object):
    def __init__(self, java_name):
        self.java_name = java_name
        self.handlers = []


class _BoundState(object):
    def __init__(self, peer_class, generated, bases, overloads, fields, constructors, preconstructors):
        self.peer_class = peer_class
        self.generated = generated
        self.bases = bases
        self.overloads = overloads
        self.fields = fields
        self.constructors = constructors
        self.preconstructors = preconstructors
        self.instances = weakref.WeakValueDictionary()


def _peer_of(java):
    return java.__dict__.get('_exteragram_peer') if hasattr(java, '__dict__') else None


def _make_override(state, overload):
    java_name = overload.java_name

    def method(self, *arguments):
        peer = _peer_of(self)
        for kind, argument_types, handler in overload.handlers:
            if not _accepts(argument_types, arguments):
                continue
            if peer is None:
                return _call_parent(state.bases, java_name, self, arguments, argument_types)
            if kind == 'python':
                return getattr(peer, handler)(*arguments)
            return _run_mvel(state, handler, self, peer, arguments, java_name, argument_types)
        return _call_parent(state.bases, java_name, self, arguments)

    method.__name__ = java_name
    method.__java_name__ = java_name
    return method


def _run_mvel(state, member, java, peer, arguments, java_name, argument_types):
    variables = {'java': java, 'python': peer, 'py': peer, 'self': peer, 'args': list(arguments), 'argc': len(arguments)}
    for index, value in enumerate(arguments):
        variables['arg%d' % index] = value
    for name, value in zip(member.argument_names, arguments):
        variables[name] = value
    if java_name is not None:
        variables['SUPER_' + java_name] = lambda *values: _call_parent(state.bases, java_name, java, values, argument_types)
    return mvel.execute(member.code, variables, jvm.resolve_qualified_name, java)


def _find_constructor(members, arguments):
    for member in members:
        if _accepts(member.argument_types, arguments):
            return member
    return None


def _make_init(state, base_init_owner):
    def __init__(self, *arguments):
        pending = getattr(_construction, 'pending', None)
        if pending is not None and pending[0] is state:
            _construction.pending = None
            init_arguments = pending[1]
        else:
            init_arguments = None
        peer_class = state.peer_class
        preconstructor = _find_constructor(state.preconstructors, arguments)
        if preconstructor is not None:
            replaced = preconstructor.function(peer_class, *arguments)
            if replaced is not None:
                arguments = tuple(replaced) if isinstance(replaced, (list, tuple)) else (replaced,)
        for field in state.fields:
            self.__dict__[field.attribute] = field.default
        base_init = None
        for base in state.bases:
            candidate = base.__dict__.get('__init__') if '__init__' in base.__dict__ else None
            if candidate is None:
                for klass in base.__mro__:
                    if '__init__' in klass.__dict__:
                        candidate = klass.__dict__['__init__']
                        break
            if candidate is not None and candidate is not object.__init__:
                base_init = candidate
                break
        if base_init is not None:
            base_init(self, *arguments)
        peer = peer_class.__new__(peer_class)
        object.__setattr__(peer, '_java_instance', self)
        object.__setattr__(peer, '_released', False)
        self.__dict__['_exteragram_peer'] = peer
        state.instances[id(self)] = self
        python_arguments = tuple(init_arguments) if init_arguments is not None else arguments
        peer.__init__(*python_arguments)
        constructor = _find_constructor(state.constructors, arguments)
        if constructor is not None:
            constructor.function(peer, *arguments)
        post = getattr(peer, 'on_post_init', None)
        if post is not None:
            post(*arguments)
    return __init__


class Base(object):
    _java_instance = None
    _released = False
    __bound_state__ = None

    def __init__(self, *arguments, **keywords):
        pass

    @property
    def java(self):
        return object.__getattribute__(self, '_java_instance')

    @property
    def this(self):
        return object.__getattribute__(self, '_java_instance')

    def __getattr__(self, name):
        if name.startswith('__'):
            raise AttributeError(name)
        java = object.__getattribute__(self, '_java_instance')
        if java is None:
            raise AttributeError("'%s' object has no attribute '%s'" % (type(self).__name__, name))
        return getattr(java, name)

    def on_release(self):
        pass

    def jrelease(self):
        java = object.__getattribute__(self, '_java_instance')
        if java is None:
            return
        try:
            self.on_release()
        finally:
            java.__dict__.pop('_exteragram_peer', None)
            java.__dict__['_exteragram_released'] = True
            object.__setattr__(self, '_java_instance', None)
            object.__setattr__(self, '_released', True)

    @classmethod
    def _state(cls):
        state = cls.__dict__.get('__bound_state__')
        if state is None:
            raise ProxyError('%s is not bound; decorate it with @java_subclass(...) or call bind(...)' % cls.__name__)
        return state

    @classmethod
    def bind(cls, base, *interfaces, methods=None, constructors=None, custom_name=None):
        return _bind(cls, base, interfaces, custom_name)

    @classmethod
    def java_class(cls):
        return cls._state().generated.__javaclass__

    @classmethod
    def new_java_instance(cls, *arguments):
        return cls._state().generated(*arguments)

    @classmethod
    def new_instance(cls, *arguments, init_args=None):
        state = cls._state()
        _construction.pending = (state, init_args) if init_args is not None else None
        try:
            java = state.generated(*arguments)
        finally:
            _construction.pending = None
        return _peer_of(java)

    @classmethod
    def from_java(cls, java):
        if java is None:
            return None
        if isinstance(java, Base):
            return java
        if hasattr(java, '__dict__') and java.__dict__.get('_exteragram_released'):
            return None
        peer = _peer_of(java)
        if peer is not None:
            return peer
        state = cls._state()
        if not isinstance(java, state.generated):
            return None
        peer = cls.__new__(cls)
        object.__setattr__(peer, '_java_instance', java)
        java.__dict__['_exteragram_peer'] = peer
        return peer


def _collect(peer_class):
    overloads = {}
    fields = []
    constructors = []
    preconstructors = []
    builders = []
    new_methods = []
    for klass in reversed(peer_class.__mro__):
        if klass is Base or klass is object:
            continue
        for attribute, value in klass.__dict__.items():
            if isinstance(value, jfield):
                if value.attribute is None:
                    value.attribute = attribute
                fields.append(value)
            elif isinstance(value, _MethodMember):
                java_name = value.java_name or attribute
                argument_types = value.argument_types
                return_type = value.return_type
                if argument_types is None and value.function is not None:
                    annotated, annotated_return = _annotation_types(value.function)
                    if value.kind == 'method':
                        argument_types = annotated
                        return_type = return_type or annotated_return
                if value.kind == 'method':
                    new_methods.append((java_name, argument_types, return_type, attribute))
                overloads.setdefault(java_name, _Overload(java_name)).handlers.append(('python', argument_types, attribute))
            elif isinstance(value, _MvelMember):
                java_name = value.java_name or attribute
                overloads.setdefault(java_name, _Overload(java_name)).handlers.append(('mvel', value.argument_types, value))
            elif isinstance(value, _ConstructorMember):
                (constructors if value.kind == 'constructor' else preconstructors).append(value)
            elif callable(value) and getattr(value, '__jclassbuilder__', False):
                builders.append(value)
    for overload in overloads.values():
        overload.handlers.sort(key=lambda handler: handler[1] is None)
    return overloads, fields, constructors, preconstructors, builders, new_methods


def _bind(peer_class, base, interfaces, custom_name=None):
    with _lock:
        if peer_class.__dict__.get('__bound_state__') is not None:
            raise ProxyError('%s is already bound' % peer_class.__name__)
        base_class = _resolve_class(base) if base is not None else jvm.python_class('java.lang.Object')
        interface_classes = [_resolve_class(interface) for interface in interfaces]
        bases = tuple([base_class] + [interface for interface in interface_classes if not issubclass(base_class, interface)])
        overloads, fields, constructors, preconstructors, builders, new_methods = _collect(peer_class)
        simple = base_class.__javaclass__.getSimpleName() if hasattr(base_class, '__javaclass__') else base_class.__name__
        name = 'Proxy_%s_%s_%d_%d' % (_sanitize(simple), _sanitize(custom_name or peer_class.__name__), next(_counter), random.randint(1000, 999999))
        namespace = {'__module__': 'com.exteragram.messenger.plugins.generated', '__javaname__': name}
        state = _BoundState(peer_class, None, bases, overloads, fields, constructors, preconstructors)
        namespace['__init__'] = _make_init(state, base_class)
        for java_name, overload in overloads.items():
            namespace[java_name] = _make_override(state, overload)
        for field in fields:
            namespace[field.attribute] = field.default
            for accessor in field.methods:
                if accessor.kind == 'get':
                    namespace[accessor.name] = (lambda attribute: lambda self: self.__dict__.get(attribute))(field.attribute)
                else:
                    namespace[accessor.name] = (lambda attribute: lambda self, value: self.__dict__.__setitem__(attribute, value))(field.attribute)
        builder = ClassBuilder(name, base_class, interface_classes)
        for function in builders:
            function(peer_class, builder)
        namespace.update(builder.namespace)
        metaclass = type(base_class)
        generated = metaclass(name, bases, namespace)
        jvm.register(generated, name)
        state.generated = generated
        peer_class.__bound_state__ = state
        from onegram import scope
        record = scope.current_plugin()
        if record is not None:
            record.add_cleanup(lambda: _release_state(state))
        bridge_methods = {}
        for java_name, overload in overloads.items():
            for kind, argument_types, handler in overload.handlers:
                if kind != 'python':
                    continue
                bridge_methods[handler] = (lambda java_name, argument_types: lambda self, *arguments: _call_parent(state.bases, java_name, self.java, arguments, argument_types))(java_name, argument_types)
        if bridge_methods and Base in peer_class.__bases__:
            bridge = type('%sJavaParent' % peer_class.__name__, (Base,), bridge_methods)
            peer_class.__bases__ = tuple(bridge if klass is Base else klass for klass in peer_class.__bases__)
        return peer_class


def java_subclass(base, *interfaces, methods=None, constructors=None, custom_name=None):
    def decorate(peer_class):
        return _bind(peer_class, base, interfaces, custom_name)
    return decorate


def _release_state(state):
    for java in list(state.instances.values()):
        peer = _peer_of(java)
        if peer is not None:
            try:
                peer.jrelease()
            except Exception:
                from onegram import sink
                sink.report_exception('jrelease of %s' % state.peer_class.__name__)
    state.instances.clear()


__all__ = ['Base', 'java_subclass', 'joverride', 'joverload', 'jmethod', 'jMVELmethod', 'jMVELoverride', 'jmvelmethod',
           'jmveloverride', 'jclassbuilder', 'jfield', 'jgetmethod', 'jsetmethod', 'jconstructor', 'jpreconstructor', 'PyObj',
           'ProxyError']
