import importlib
import importlib.abc
import importlib.machinery
import dis as _dis
import functools
import inspect
import math
import struct
import sys
import threading
import types
import weakref

from onegram import xposed

_lock = threading.RLock()
_classes = {}
_loader_generation = 0


def _invalidate_loader_cache():
    global _loader_generation
    _loader_generation += 1


_providers = {}
_class_providers = {}
_deferred_class_factories = {}
_package_members = {}
ROOTS = ('java', 'javax', 'android', 'androidx', 'org', 'com', 'de', 'kotlin', 'dalvik', 'libcore', 'sun')


_UNSET_CAUSE = object()


class JavaException(Exception):
    java_name = 'java.lang.Exception'

    def __init__(self, *arguments):
        message = None
        cause = _UNSET_CAUSE
        if len(arguments) == 1:
            value = arguments[0]
            if isinstance(value, BaseException):
                cause = value
                message = _throwable_string(value)
            elif value is not None:
                message = value if isinstance(value, str) else str(value)
        elif len(arguments) >= 2:
            message = arguments[0]
            cause = arguments[1]
            if message is not None and not isinstance(message, str):
                message = str(message)
        Exception.__init__(self, *(() if message is None else (message,)))
        self._detail_message = message
        self._cause_value = cause
        self._suppressed = [] if len(arguments) < 3 or arguments[2] else None
        self._frame = sys._getframe(1)
        self._stack_trace = None
        if cause is not _UNSET_CAUSE and cause is not None:
            self.__cause__ = cause

    def _message(self):
        if '_detail_message' in self.__dict__:
            return self._detail_message
        return str(self.args[0]) if self.args else None

    def getMessage(self):
        return self._message()

    def getLocalizedMessage(self):
        return self.getMessage()

    def getCause(self):
        cause = self.__dict__.get('_cause_value', _UNSET_CAUSE)
        if cause is _UNSET_CAUSE:
            cause = self.__cause__
        return None if cause is self else cause

    def initCause(self, cause):
        current = self.__dict__.get('_cause_value', _UNSET_CAUSE)
        if current is not _UNSET_CAUSE and current is not self:
            raise _lang_exception('java.lang.IllegalStateException', "Can't overwrite cause with %s" % (
                'a null' if cause is None else _throwable_string(cause)))
        if cause is self:
            raise _lang_exception('java.lang.IllegalArgumentException', 'Self-causation not permitted')
        self._cause_value = cause
        self.__cause__ = cause
        return self

    def getClass(self):
        java = type(self).__dict__.get('__javaclass__')
        if java is not None:
            return java
        for klass in type(self).__mro__:
            java = klass.__dict__.get('__javaclass__')
            if java is not None:
                return java
        return find_class(self.java_name)

    def toString(self):
        message = self.getLocalizedMessage()
        name = self.getClass().getName() if self.getClass() is not None else self.java_name
        return name + (': ' + message if message is not None else '')

    def __str__(self):
        return self.toString()

    def fillInStackTrace(self):
        self._frame = sys._getframe(1)
        self._stack_trace = None
        return self

    def getStackTrace(self):
        if self.__dict__.get('_stack_trace') is None:
            self._stack_trace = _stack_elements(self)
        element = find_class('java.lang.StackTraceElement')
        return array_type(element)(list(self._stack_trace))

    def setStackTrace(self, elements):
        if elements is None:
            raise _lang_exception('java.lang.NullPointerException')
        self._stack_trace = list(elements)

    def addSuppressed(self, exception):
        if exception is self:
            raise _lang_exception('java.lang.IllegalArgumentException', 'Self-suppression not permitted', exception)
        if exception is None:
            raise _lang_exception('java.lang.NullPointerException', 'Cannot suppress a null exception.')
        suppressed = self.__dict__.get('_suppressed', [])
        if suppressed is None:
            return
        suppressed.append(exception)
        self._suppressed = suppressed

    def getSuppressed(self):
        return array_type(find_class('java.lang.Throwable'))(list(self.__dict__.get('_suppressed') or ()))

    def printStackTrace(self, target=None):
        text = _format_throwable(self)
        if target is None:
            from onegram.emulation import java_lang_core
            target = java_lang_core.System.err
        for line in text.split('\n'):
            target.println(line)

    def stack_text(self):
        return _format_throwable(self)


def _lang_exception(name, message=None, cause=None):
    cls = require_class(name)._python_class
    return cls(message) if message is not None else cls()


def _throwable_string(value):
    if value is None:
        return None
    to_string = getattr(value, 'toString', None)
    if callable(to_string):
        return to_string()
    return '%s: %s' % (type(value).__name__, value) if str(value) else type(value).__name__


def _frame_element(frame, line):
    code = frame.f_code
    filename = code.co_filename
    if filename.startswith('<dex ') and '->' in filename:
        descriptor = filename[5:-1]
        owner, _arrow, method = descriptor.partition('->')
        name = owner[1:-1].replace('/', '.') if owner.startswith('L') else owner
        method_name = method.split('(', 1)[0]
        source = None
        try:
            dex_python = find_class(name)
            dex_class = dex_python.__dict__.get('_dex_class') if dex_python is not None else None
            if dex_class is not None:
                source = dex_class.class_def.source_file
        except Exception:
            source = None
        return (name, method_name, source, -1)
    module = frame.f_globals.get('__name__', '?')
    qualified = code.co_qualname if hasattr(code, 'co_qualname') else code.co_name
    owner, _dot, method_name = qualified.rpartition('.')
    return (module + ('.' + owner if owner else ''), method_name, filename.rsplit('/', 1)[-1], line)


def _frames_of(throwable):
    frames = []
    traceback_item = throwable.__traceback__
    inner = []
    while traceback_item is not None:
        inner.append((traceback_item.tb_frame, traceback_item.tb_lineno))
        traceback_item = traceback_item.tb_next
    frames.extend(reversed(inner))
    frame = inner[0][0].f_back if inner else throwable.__dict__.get('_frame')
    while frame is not None:
        frames.append((frame, frame.f_lineno))
        frame = frame.f_back
    return frames


def _stack_elements(throwable):
    element = require_class('java.lang.StackTraceElement')._python_class
    result = []
    for frame, line in _frames_of(throwable):
        filename = frame.f_code.co_filename
        if filename.endswith(('/onegram/jvm.py', '/onegram/dex/runtime.py', '/onegram/dex/host.py')):
            continue
        name, method, source, number = _frame_element(frame, line)
        result.append(element(name, method, source, number))
    return result


def _format_throwable(throwable, prefix='', seen=None):
    seen = set() if seen is None else seen
    seen.add(id(throwable))
    lines = [prefix + _throwable_string(throwable)]
    elements = throwable.getStackTrace() if isinstance(throwable, JavaException) else []
    for item in elements:
        lines.append('\tat ' + item.toString())
    if isinstance(throwable, JavaException):
        for suppressed in throwable.getSuppressed():
            if id(suppressed) not in seen:
                lines.append('\tSuppressed: ' + _format_throwable(suppressed, '', seen).replace('\n', '\n\t'))
    cause = throwable.getCause() if isinstance(throwable, JavaException) else throwable.__cause__
    if cause is not None and id(cause) not in seen:
        lines.append('Caused by: ' + _format_throwable(cause, '', seen))
    return '\n'.join(lines)


_provider_matches = {}


def install_class_index(modules, deferred):
    classes = {}
    members = {}

    def add(name, module):
        for key in (name, name.replace('$', '.')):
            classes[key] = 'onegram.emulation.' + module
            parts = key.split('.')
            for end in range(1, len(parts)):
                package = '.'.join(parts[:end])
                members.setdefault(package, set()).add(parts[end])

    for module, names in modules.items():
        for name in names:
            add(name, module)
    factories = {}
    for name, (module, factory) in deferred.items():
        add(name, module)
        factory_lock = threading.RLock()
        for key in (name, name.replace('$', '.')):
            factories[key] = ('onegram.emulation.' + module, factory, factory_lock)
    with _lock:
        _class_providers.clear()
        _class_providers.update(classes)
        _deferred_class_factories.clear()
        _deferred_class_factories.update(factories)
        _package_members.clear()
        _package_members.update(members)


def provide(package, module):
    with _lock:
        _providers.setdefault(package, []).append(module)
        _provider_matches.clear()


def _matching_providers(name):
    matches = _provider_matches.get(name)
    if matches is None:
        package = name.rsplit('.', 1)[0] if '.' in name else name
        found = []
        for prefix, modules in _providers.items():
            if package == prefix or package.startswith(prefix + '.') or name == prefix or name.startswith(prefix + '.') or name.startswith(prefix + '$'):
                found.extend(modules)
        matches = tuple(found)
        _provider_matches[name] = matches
    return matches


def _load_providers(name):
    with _lock:
        indexed = _class_providers.get(name)
        candidates = ((indexed,) if indexed is not None else ()) + _matching_providers(name)
        factory = _deferred_class_factories.get(name)
    for module in candidates:
        importlib.import_module(module)
    if factory is not None:
        with factory[2]:
            with _lock:
                registered = name in _classes
            if not registered:
                getattr(importlib.import_module(factory[0]), factory[1])()


class Modifier(object):
    PUBLIC = 1
    PRIVATE = 2
    PROTECTED = 4
    STATIC = 8
    FINAL = 16
    INTERFACE = 512
    ABSTRACT = 1024

    @staticmethod
    def isStatic(value):
        return bool(value & Modifier.STATIC)

    @staticmethod
    def isPublic(value):
        return bool(value & Modifier.PUBLIC)

    @staticmethod
    def isPrivate(value):
        return bool(value & Modifier.PRIVATE)

    @staticmethod
    def isFinal(value):
        return bool(value & Modifier.FINAL)

    @staticmethod
    def isAbstract(value):
        return bool(value & Modifier.ABSTRACT)

    @staticmethod
    def isInterface(value):
        return bool(value & Modifier.INTERFACE)


def _type_name(value):
    if value is None:
        return None
    if isinstance(value, str):
        return value
    if isinstance(value, JavaClass):
        return value.getName()
    java = getattr(value, '__javaclass__', None)
    if java is not None:
        return java.getName()
    if isinstance(value, Primitive):
        return value.name
    if isinstance(value, type) and issubclass(value, PrimitiveValue):
        return value.primitive.name
    return getattr(value, '__name__', str(value))


class _Member(object):
    modifiers = Modifier.PUBLIC

    def setAccessible(self, *arguments):
        if isinstance(self, list):
            for member in self:
                member.setAccessible(arguments[0])
            return
        self._accessible = bool(arguments[0])

    def isAccessible(self):
        return getattr(self, '_accessible', False)

    def trySetAccessible(self):
        self._accessible = True
        return True

    def getModifiers(self):
        return self.modifiers

    def getDeclaringClass(self):
        return self.owner.__javaclass__

    def canAccess(self, target):
        return True

    def isSynthetic(self):
        return False

    def getAnnotation(self, annotation_class):
        for annotation in self.getAnnotations():
            if annotation.annotationType() == find_class(annotation_class):
                return annotation
        return None

    getDeclaredAnnotation = getAnnotation

    def getAnnotations(self):
        annotations = self.function.__dict__.get('__java_annotations__', ()) if isinstance(self, _Executable) else ()
        return array_type(require_class('java.lang.annotation.Annotation'))(annotations)

    getDeclaredAnnotations = getAnnotations

    def getAnnotationsByType(self, annotation_class):
        return array_type(find_class(annotation_class))([annotation for annotation in self.getAnnotations()
                                                       if annotation.annotationType() == find_class(annotation_class)])

    def isAnnotationPresent(self, annotation_class):
        return self.getAnnotation(annotation_class) is not None


class _Executable(_Member):
    def __init__(self, owner, name, function, parameter_types=None, return_type=None, static=False):
        self.owner = owner
        self.name = name
        self.function = function
        self.parameter_types = tuple(_type_name(item) for item in parameter_types) if parameter_types is not None else None
        self.return_type = _type_name(return_type) if return_type is not None else None
        self.static = static
        self.modifiers = Modifier.PUBLIC | (Modifier.STATIC if static else 0)
        self._xposed_hooks = ()
        self._parameter_classes = None

    def getName(self):
        return self.name

    def getParameterTypes(self):
        classes = self._parameter_classes
        if classes is None:
            classes = tuple(find_class(name) for name in (self.parameter_types or ()))
            self._parameter_classes = classes
        return array_type(require_class('java.lang.Class'))(classes)

    def getParameterCount(self):
        if self.parameter_types is not None:
            return len(self.parameter_types)
        signature = inspect.signature(self.function)
        count = len([item for item in signature.parameters.values() if item.kind in (item.POSITIONAL_ONLY, item.POSITIONAL_OR_KEYWORD)])
        return count if self.static else max(0, count - 1)

    def getParameters(self):
        parameter = require_class('java.lang.reflect.Parameter')._python_class
        return array_type(require_class('java.lang.reflect.Parameter'))(
            [parameter('arg%d' % index, kind, self, index) for index, kind in enumerate(self.getParameterTypes())])

    def isVarArgs(self):
        return False

    def getExceptionTypes(self):
        return array_type(require_class('java.lang.Class'))([])

    def getGenericExceptionTypes(self):
        return self.getExceptionTypes()

    def getGenericParameterTypes(self):
        return self.getParameterTypes()

    def getParameterAnnotations(self):
        annotation = array_type(require_class('java.lang.annotation.Annotation'))
        return array_type(annotation.__javaclass__)([annotation([]) for _ in range(self.getParameterCount())])

    def getTypeParameters(self):
        return array_type(require_class('java.lang.Object'))([])

    def toGenericString(self):
        return self.toString()

    def matches(self, types_):
        if self.parameter_types is None:
            return True
        names = tuple(_type_name(item) for item in types_)
        if len(names) != len(self.parameter_types):
            return False
        return all(expected == given or _assignable(given, expected) for expected, given in zip(self.parameter_types, names))

    def accepts(self, arguments):
        if self.parameter_types is None:
            return True
        if len(arguments) != len(self.parameter_types):
            return False
        return all(_value_matches(value, expected) for value, expected in zip(arguments, self.parameter_types))

    def _call_original(self, this_object, arguments):
        if self.static:
            return self.function(*arguments)
        return self.function(this_object, *arguments)

    def call(self, this_object, arguments):
        if self._xposed_hooks:
            return xposed.invoke(self, this_object, arguments, self._call_original)
        return self._call_original(this_object, arguments)

    def _hooks_changed(self):
        listener = getattr(self.owner, '_java_hooks_changed', None)
        if listener is not None:
            listener(self)

    def equals(self, other):
        return type(other) is type(self) and other.owner is self.owner and other.name == self.name and other.parameter_types == self.parameter_types

    def hashCode(self):
        return hash((self.owner.__javaclass__.getName(), self.name)) & 0x7fffffff

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


def _reflection_arguments(arguments, parameter_types):
    if len(arguments) != 1:
        return arguments
    value = arguments[0]
    if isinstance(value, JavaArray):
        return tuple(value) if value.element._primitive is None else arguments
    if isinstance(value, (list, tuple)) and parameter_types is not None and len(parameter_types) != 1:
        return tuple(value)
    if value is None and parameter_types is not None and len(parameter_types) == 0:
        return ()
    return arguments


class Method(_Executable):
    def getReturnType(self):
        return find_class(self.return_type) if self.return_type else find_class('java.lang.Object')

    def getGenericReturnType(self):
        return self.getReturnType()

    def isBridge(self):
        return False

    def isDefault(self):
        return False

    def getDefaultValue(self):
        return None

    def _override_for(self, cls):
        if cls is self.owner or not issubclass(cls, self.owner):
            return None
        for current in cls.__mro__:
            if current is self.owner:
                return None
            if self.name not in current.__dict__:
                continue
            if '__java_methods__' not in current.__dict__:
                function = current.__dict__[self.name]
                return lambda target, arguments: function.__get__(target, cls)(*arguments)
            for member in current.__dict__['__java_methods__']:
                if member.name == self.name and (member.parameter_types is None or member.parameter_types == self.parameter_types):
                    return member.call
        return None

    def invoke(self, target, *arguments):
        arguments = _reflection_arguments(arguments, self.parameter_types)
        try:
            if self.static:
                return self.call(None, arguments)
            override = self._override_for(type(target))
            return self.call(target, arguments) if override is None else override(target, arguments)
        except InvocationTargetException:
            raise
        except Exception as error:
            wrapped = InvocationTargetException(error)
            wrapped._invoked_member = self
            raise wrapped from error

    def __repr__(self):
        parameters = ','.join(self.parameter_types) if self.parameter_types is not None else '...'
        return '%s %s.%s(%s)' % ('public static' if self.static else 'public', self.owner.__javaclass__.getName(), self.name, parameters)

    toString = __repr__


class Constructor(_Executable):
    def __init__(self, owner, function, parameter_types=None):
        _Executable.__init__(self, owner, '<init>', function, parameter_types, None, False)

    def getName(self):
        return self.owner.__javaclass__.getName()

    def _hooks_changed(self):
        _refresh_constructor_hooks(self.owner)
        _Executable._hooks_changed(self)

    def newInstance(self, *arguments):
        arguments = _reflection_arguments(arguments, self.parameter_types)
        instance = self.owner.__new__(self.owner)
        try:
            self.call(instance, arguments)
        except Exception as error:
            wrapped = InvocationTargetException(error)
            wrapped._invoked_member = self
            raise wrapped from error
        return instance

    def __repr__(self):
        parameters = ','.join(self.parameter_types) if self.parameter_types is not None else '...'
        return 'public %s(%s)' % (self.owner.__javaclass__.getName(), parameters)

    toString = __repr__


class Field(_Member):
    def __init__(self, owner, name, type_name=None, static=False):
        self.owner = owner
        self.name = name
        self.type_name = _type_name(type_name)
        self.static = static
        self.modifiers = Modifier.PUBLIC | (Modifier.STATIC if static else 0)

    def getName(self):
        return self.name

    def getType(self):
        return find_class(self.type_name) if self.type_name else find_class('java.lang.Object')

    def getGenericType(self):
        return self.getType()

    def isEnumConstant(self):
        return False

    def toGenericString(self):
        return self.toString()

    def equals(self, other):
        return isinstance(other, Field) and other.owner is self.owner and other.name == self.name

    def hashCode(self):
        return hash((self.owner.__javaclass__.getName(), self.name)) & 0x7fffffff

    def get(self, target):
        holder = self.owner if self.static or target is None else target
        try:
            return getattr(holder, self.name)
        except AttributeError as error:
            if not self.static and target is not None and _has_instance_field(self.owner, self.name):
                return None
            from onegram import jcollections
            failure = jcollections._exc('java.lang.NoSuchFieldError', 'No field %s in %s' % (self.name, self.owner.__name__))
            raise failure from error

    def set(self, target, value):
        holder = self.owner if self.static or target is None else target
        try:
            setattr(holder, self.name, value)
        except AttributeError as error:
            from onegram import jcollections
            failure = jcollections._exc('java.lang.NoSuchFieldError', 'No field %s in %s' % (self.name, self.owner.__name__))
            raise failure from error

    getInt = getLong = getBoolean = getFloat = getDouble = getShort = getByte = getChar = get
    setInt = setLong = setBoolean = setFloat = setDouble = setShort = setByte = setChar = set

    def __repr__(self):
        return '%s %s.%s' % (self.type_name or 'java.lang.Object', self.owner.__javaclass__.getName(), self.name)

    toString = __repr__


def select_member(members, arguments, name):
    if len(members) == 1:
        return members[0]
    for member in members:
        if member.parameter_types is not None and member.accepts(arguments):
            return member
    for member in members:
        if member.parameter_types is None:
            return member
    raise TypeError('No overload of %s matches %d argument(s)' % (name, len(arguments)))


def _refresh_constructor_hooks(owner):
    constructors = owner.__dict__.get('__java_constructors__', ())
    hooked = any(member._xposed_hooks for member in constructors)
    unhooked = owner.__dict__.get('__java_unhooked_init__')
    if hooked and unhooked is None:
        type.__setattr__(owner, '__java_unhooked_init__', owner.__dict__['__init__'])

        def __init__(instance, *arguments):
            member = select_member(constructors, arguments, owner.__javaclass__.getName())
            member.call(instance, arguments)
        __init__.__wrapped__ = owner.__dict__['__init__']
        type.__setattr__(owner, '__init__', __init__)
    elif not hooked and unhooked is not None:
        type.__setattr__(owner, '__init__', unhooked)
        type.__delattr__(owner, '__java_unhooked_init__')


class _Dispatcher(object):
    def __init__(self, name, members, static):
        self.name = name
        self.members = members
        self.static = static
        if len(members) == 1:
            member = members[0]
            direct = type(member)._call_original is _Executable._call_original
            if static:
                def dispatch(*arguments):
                    if member._xposed_hooks:
                        return xposed.invoke(member, None, arguments, member._call_original)
                    if direct:
                        return member.function(*arguments)
                    return member._call_original(None, arguments)
            else:
                def dispatch(instance, *arguments):
                    if member._xposed_hooks:
                        return xposed.invoke(member, instance, arguments, member._call_original)
                    if direct:
                        return member.function(instance, *arguments)
                    return member._call_original(instance, arguments)
            dispatch.__wrapped__ = member.function
        elif static:
            def dispatch(*arguments):
                member = self.select(arguments)
                return member.call(None, arguments)
        else:
            def dispatch(instance, *arguments):
                member = self.select(arguments)
                return member.call(instance, arguments)
        dispatch.__name__ = name
        dispatch.__java_dispatcher__ = self
        self._dispatch = dispatch

    def select(self, arguments):
        return select_member(self.members, arguments, self.name)

    def __get__(self, instance, owner):
        if self.static:
            return self._dispatch
        return self._dispatch.__get__(instance, owner)

    def __set_name__(self, owner, name):
        self.name = name



class _Bound(object):
    __slots__ = ('_dispatcher', '_instance')

    def __init__(self, dispatcher, instance):
        self._dispatcher = dispatcher
        self._instance = instance

    def __call__(self, *arguments):
        member = self._dispatcher.select(arguments)
        return member.call(self._instance, arguments)

    @property
    def __name__(self):
        return self._dispatcher.name

    def __repr__(self):
        return '<bound Java method %s of %r>' % (self._dispatcher.name, self._instance)


class _BoundStatic(object):
    __slots__ = ('_dispatcher',)

    def __init__(self, dispatcher):
        self._dispatcher = dispatcher

    def __call__(self, *arguments):
        member = self._dispatcher.select(arguments)
        return member.call(None, arguments)

    @property
    def __name__(self):
        return self._dispatcher.name


class _Unbound(object):
    __slots__ = ('_dispatcher', '_owner')

    def __init__(self, dispatcher, owner):
        self._dispatcher = dispatcher
        self._owner = owner

    def __call__(self, instance, *arguments):
        member = self._dispatcher.select(arguments)
        return member.call(instance, arguments)

    @property
    def __name__(self):
        return self._dispatcher.name


def signature(*parameter_types, returns=None):
    def decorate(function):
        target = function.__func__ if isinstance(function, (staticmethod, classmethod)) else function
        target.__java_signature__ = (parameter_types, returns)
        return function
    return decorate


def java_name(name):
    def decorate(function):
        target = function.__func__ if isinstance(function, (staticmethod, classmethod)) else function
        target.__java_name__ = name
        return function
    return decorate


def _same_sources(previous, current):
    return previous is not None and len(previous) == len(current) and all(left is right for left, right in zip(previous, current))


class JavaClass(object):
    _chaquopyType = 'java.lang.Class'
    def __init__(self, name, python_class, interface=False, primitive=None):
        self._name = name
        self._python_class = python_class
        self._interface = interface
        self._primitive = primitive
        self._declared_method_source = None
        self._declared_method_groups = None
        self._public_method_sources = None
        self._public_method_groups = None
        self._public_methods = ()
        self._method_lookups = {}
        self._field_sources = None
        self._field_hierarchy = None
        self._field_lookups = {}
        self._declared_field_source = None
        self._declared_fields = None

    def getName(self):
        return self._name

    def getTypeName(self):
        return self._name.replace('$', '.')

    def getCanonicalName(self):
        return self._name.replace('$', '.')

    def getSimpleName(self):
        return self._name.rsplit('.', 1)[-1].rsplit('$', 1)[-1]

    def getPackage(self):
        return self._name.rsplit('.', 1)[0] if '.' in self._name else ''

    def getModifiers(self):
        value = Modifier.PUBLIC
        if '$' in self._name:
            value |= Modifier.STATIC
        if self._interface:
            return value | Modifier.INTERFACE | Modifier.ABSTRACT
        if self._primitive is not None or self.isArray() or self.isEnum():
            return value | Modifier.FINAL
        if self._python_class is not None and self._python_class.__dict__.get('__java_abstract__', False):
            value |= Modifier.ABSTRACT
        return value

    def isInterface(self):
        return self._interface

    def isPrimitive(self):
        return self._primitive is not None

    def isArray(self):
        return self._name.startswith('[')

    def getComponentType(self):
        return getattr(self, '_component', None)

    def isEnum(self):
        return bool(getattr(self._python_class, '__java_enum__', False))

    def isInstance(self, value):
        if self._primitive is not None:
            return False
        if self._name == 'java.lang.Object':
            return value is not None
        return _instance_of(value, self)

    def isAssignableFrom(self, other):
        other = other if isinstance(other, JavaClass) else find_class(_type_name(other))
        if other is None:
            return False
        if self._name == 'java.lang.Object':
            return other._primitive is None
        if self._python_class is None or other._python_class is None:
            return self._name == other._name
        return issubclass(other._python_class, self._python_class)

    def getSuperclass(self):
        if self._python_class is None or self._interface:
            return None
        for base in self._python_class.__mro__[1:]:
            java = base.__dict__.get('__javaclass__')
            if java is not None and not java._interface:
                return java
        return find_class('java.lang.Object') if self._name != 'java.lang.Object' else None

    def getInterfaces(self):
        if self._python_class is None:
            return []
        result = []
        for base in self._python_class.__bases__:
            java = base.__dict__.get('__javaclass__')
            if java is not None and java._interface:
                result.append(java)
        return result

    def _members(self, kind):
        if self._python_class is None:
            return []
        return list(self._python_class.__dict__.get('__java_' + kind + '__', ()))

    def getDeclaredMethods(self):
        return self._members('methods')

    def _method_groups(self, declared):
        if self._python_class is None:
            return {}
        if declared:
            source = self._python_class.__dict__.get('__java_methods__', ())
            if self._declared_method_source is not source:
                groups = {}
                for member in source:
                    groups.setdefault(member.name, []).append(member)
                self._declared_method_groups = {name: tuple(items) for name, items in groups.items()}
                self._declared_method_source = source
                self._method_lookups.clear()
            return self._declared_method_groups
        sources = tuple(cls.__dict__.get('__java_methods__', ()) for cls in self._python_class.__mro__)
        if not _same_sources(self._public_method_sources, sources):
            groups = {}
            members = []
            seen = set()
            for source in sources:
                for member in source:
                    key = (member.name, member.parameter_types)
                    if key in seen:
                        continue
                    seen.add(key)
                    members.append(member)
                    groups.setdefault(member.name, []).append(member)
            self._public_method_groups = {name: tuple(items) for name, items in groups.items()}
            self._public_methods = tuple(members)
            self._public_method_sources = sources
            self._method_lookups.clear()
        return self._public_method_groups

    def getMethods(self):
        self._method_groups(False)
        return list(self._public_methods)

    def _lookup_method(self, name, parameter_types, declared):
        name = str(name)
        candidates = self._method_groups(declared).get(name, ())
        signature = tuple(_type_name(item) for item in parameter_types)
        key = (declared, name, signature)
        member = self._method_lookups.get(key)
        if member is None:
            member = _choose(candidates, parameter_types, self, name)
            self._method_lookups[key] = member
        return member

    def getDeclaredMethod(self, name, *parameter_types):
        return self._lookup_method(name, parameter_types, True)

    def getMethod(self, name, *parameter_types):
        return self._lookup_method(name, parameter_types, False)

    def getDeclaredConstructors(self):
        return self._members('constructors')

    getConstructors = getDeclaredConstructors

    def getDeclaredConstructor(self, *parameter_types):
        return _choose(self.getDeclaredConstructors(), parameter_types, self, '<init>')

    getConstructor = getDeclaredConstructor

    def getDeclaredFields(self):
        if self._python_class is None:
            return []
        cls = self._python_class
        declared = cls.__dict__.get('__java_fields__', {})
        names = _instance_field_names(cls)
        if self._declared_field_source is not declared or self._declared_fields is None:
            result = list(declared.values())
            for name in sorted(names):
                if name not in declared:
                    result.append(self.getDeclaredField(name))
            declared = cls.__dict__.get('__java_fields__', {})
            self._declared_field_source = declared
            self._declared_fields = tuple(result)
        return list(self._declared_fields)

    def getFields(self):
        result = []
        if self._python_class is None:
            return result
        seen = set()
        for cls in _emulation_hierarchy(self._python_class):
            for field in cls.__javaclass__.getDeclaredFields() if '__javaclass__' in cls.__dict__ else cls.__dict__.get('__java_fields__', {}).values():
                if field.name not in seen:
                    seen.add(field.name)
                    result.append(field)
        return result

    def getDeclaredField(self, name):
        name = str(name)
        if self._python_class is None:
            raise NoSuchFieldException(name)
        hierarchy = self._field_hierarchy
        if hierarchy is None:
            hierarchy = tuple(_emulation_hierarchy(self._python_class))
            self._field_hierarchy = hierarchy
        sources = tuple(cls.__dict__.get('__java_fields__') for cls in hierarchy)
        if not _same_sources(self._field_sources, sources):
            self._field_sources = sources
            self._field_lookups.clear()
        cached = self._field_lookups.get(name)
        if cached is not None:
            return cached
        for cls in hierarchy:
            fields = cls.__dict__.get('__java_fields__', {})
            if name in fields:
                field = fields[name]
                self._field_lookups[name] = field
                return field
            instance = _has_instance_field(cls, name)
            if instance or _is_constant(cls, name):
                field = Field(cls, name, None if instance else _constant_type(cls.__dict__[name]), not instance)
                fields = dict(fields)
                fields[name] = field
                type.__setattr__(cls, '__java_fields__', fields)
                self._field_sources = tuple(item.__dict__.get('__java_fields__') for item in hierarchy)
                self._field_lookups[name] = field
                return field
        raise NoSuchFieldException(name)

    getField = getDeclaredField

    def getDeclaredClasses(self):
        if self._python_class is None:
            return []
        return [value.__javaclass__ for value in self._python_class.__dict__.values() if isinstance(value, type) and '__javaclass__' in value.__dict__]

    def getEnumConstants(self):
        values = getattr(self._python_class, 'values', None)
        return list(values()) if callable(values) else None

    def newInstance(self):
        return self._python_class()

    def cast(self, value):
        if value is not None and not self.isInstance(value):
            raise ClassCastException('%s cannot be cast to %s' % (type(value).__name__, self._name))
        return value

    def getClassLoader(self):
        loader = getattr(self, '_loader', None)
        if loader is not None:
            return loader
        from onegram.emulation import java_lang
        return java_lang.class_loader_for(self._name)

    def hashCode(self):
        return hash(self._name) & 0x7fffffff

    def equals(self, other):
        return isinstance(other, JavaClass) and other._name == self._name

    def toString(self):
        if self._primitive is not None:
            return self._name
        return ('interface ' if self._interface else 'class ') + self._name

    def __repr__(self):
        return self.toString()

    def __eq__(self, other):
        return isinstance(other, JavaClass) and other._name == self._name

    def __hash__(self):
        return hash(self._name)

    def __call__(self, *arguments):
        if self._python_class is None:
            raise TypeError('%s cannot be instantiated' % self._name)
        return self._python_class(*arguments)

    def __getattr__(self, name):
        if name.startswith('__'):
            raise AttributeError(name)
        if self._python_class is None:
            raise AttributeError(name)
        return getattr(self._python_class, name)


def _choose(candidates, parameter_types, java_class, name):
    if not candidates:
        raise NoSuchMethodException('%s.%s' % (java_class.getName(), name))
    typed = [member for member in candidates if member.parameter_types is not None and member.matches(parameter_types)]
    if typed:
        return typed[0]
    loose = [member for member in candidates if member.parameter_types is None]
    if loose:
        return loose[0]
    raise NoSuchMethodException('%s.%s(%s)' % (java_class.getName(), name, ', '.join(str(_type_name(item)) for item in parameter_types)))


_ASSIGNABLE = {
    'java.lang.CharSequence': ('java.lang.String',),
    'java.lang.Object': None,
}


def _assignable(given, expected):
    if given is None or expected is None:
        return False
    if expected == 'java.lang.Object':
        return True
    allowed = _ASSIGNABLE.get(expected)
    if allowed and given in allowed:
        return True
    expected_class = find_class(expected)
    given_class = find_class(given)
    if expected_class is not None and given_class is not None:
        return expected_class.isAssignableFrom(given_class)
    return False


_PRIMITIVE_CHECKS = {
    'int': lambda value: isinstance(value, int) and not isinstance(value, bool),
    'long': lambda value: isinstance(value, int) and not isinstance(value, bool),
    'short': lambda value: isinstance(value, int) and not isinstance(value, bool),
    'byte': lambda value: isinstance(value, int) and not isinstance(value, bool),
    'char': lambda value: isinstance(value, str) and len(value) == 1,
    'boolean': lambda value: isinstance(value, bool),
    'float': lambda value: isinstance(value, (int, float)) and not isinstance(value, bool),
    'double': lambda value: isinstance(value, (int, float)) and not isinstance(value, bool),
}


def _value_matches(value, expected):
    if isinstance(value, PrimitiveValue):
        return value.primitive.name == expected or expected in ('java.lang.Object',)
    check = _PRIMITIVE_CHECKS.get(expected)
    if check is not None:
        return check(value)
    if value is None:
        return True
    if expected == 'java.lang.Object':
        return True
    if expected in ('java.lang.String', 'java.lang.CharSequence'):
        return isinstance(value, str) or _instance_of(value, find_class(expected))
    if expected in ('java.lang.Integer', 'java.lang.Long', 'java.lang.Short', 'java.lang.Byte'):
        return isinstance(value, int) and not isinstance(value, bool)
    if expected == 'java.lang.Boolean':
        return isinstance(value, bool)
    if expected in ('java.lang.Float', 'java.lang.Double', 'java.lang.Number'):
        return isinstance(value, (int, float)) and not isinstance(value, bool)
    target = find_class(expected)
    if target is None:
        return True
    return _instance_of(value, target)


def _instance_of(value, java_class):
    if java_class is None or value is None:
        return False
    python_class = java_class._python_class
    if python_class is None:
        return False
    if isinstance(value, python_class):
        return True
    adapter = python_class.__dict__.get('__java_isinstance__')
    return bool(adapter(value)) if adapter is not None else False


class Primitive(object):
    def __init__(self, name, python_type):
        self.name = name
        self.python_type = python_type
        self.java_class = JavaClass(name, None, primitive=self)

    def __repr__(self):
        return self.name


class PrimitiveValue(object):
    primitive = None
    __slots__ = ('value',)

    def __init__(self, value):
        self.value = self.primitive.python_type(value)

    def __int__(self):
        return int(self.value)

    def __float__(self):
        return float(self.value)

    def __index__(self):
        return int(self.value)

    def __bool__(self):
        return bool(self.value)

    def __eq__(self, other):
        return self.value == (other.value if isinstance(other, PrimitiveValue) else other)

    def __hash__(self):
        return hash(self.value)

    def __repr__(self):
        return '%s(%r)' % (self.primitive.name, self.value)


def _primitive_type(name, python_type):
    primitive = Primitive(name, python_type)
    cls = type('j' + name, (PrimitiveValue,), {'primitive': primitive, '__slots__': ()})
    return primitive, cls


PRIMITIVES = {}
for _name, _type in (('int', int), ('long', int), ('short', int), ('byte', int), ('char', str), ('boolean', bool), ('float', float), ('double', float), ('void', type(None))):
    PRIMITIVES[_name] = _primitive_type(_name, _type)


def unwrap(value):
    if isinstance(value, PrimitiveValue):
        return value.value
    return value


class InvocationTargetException(JavaException):
    java_name = 'java.lang.reflect.InvocationTargetException'

    def __init__(self, target=None, message=None):
        if message is None:
            JavaException.__init__(self)
        else:
            JavaException.__init__(self, message)
        self.target = target
        if target is not None:
            self.__cause__ = target

    def getTargetException(self):
        return self.target

    def getCause(self):
        return self.target

    def __str__(self):
        summary = JavaException.__str__(self)
        member = getattr(self, '_invoked_member', None)
        if member is not None:
            try:
                summary += '\nInvoked: ' + repr(member)
            except Exception:
                pass
        target = self.target
        if target is None:
            return summary
        try:
            if isinstance(target, JavaException):
                details = target.stack_text()
            else:
                import traceback
                details = ''.join(traceback.format_exception(type(target), target, target.__traceback__, limit=24))
        except Exception:
            details = type(target).__name__
        details = details.strip()
        if len(details) > 8192:
            details = details[:4096] + '\n... stack trace truncated ...\n' + details[-4096:]
        return summary + '\nCaused by: ' + details


class NoSuchMethodException(JavaException):
    java_name = 'java.lang.NoSuchMethodException'


class NoSuchFieldException(JavaException):
    java_name = 'java.lang.NoSuchFieldException'


class ClassNotFoundException(JavaException):
    java_name = 'java.lang.ClassNotFoundException'


class ClassCastException(JavaException, TypeError):
    java_name = 'java.lang.ClassCastException'


def _emulation_hierarchy(cls):
    for current in cls.__mro__:
        if current is JavaObject or current is object:
            return
        yield current


@functools.lru_cache(maxsize=2048)
def _direct_self_stores(code, receiver):
    names = set()
    previous = None
    for instruction in _dis.get_instructions(code):
        if instruction.opname == 'STORE_ATTR' and previous is not None:
            loaded = previous.argval
            if (previous.opname in ('LOAD_FAST', 'LOAD_DEREF', 'LOAD_CLASSDEREF') and loaded == receiver or
                    previous.opname == 'LOAD_FAST_LOAD_FAST' and isinstance(loaded, tuple) and loaded[-1] == receiver):
                names.add(instruction.argval)
        previous = instruction
    return frozenset(names)


def _self_stores(code, receiver, names, requested=None):
    if requested is None or requested in code.co_names:
        direct = _direct_self_stores(code, receiver)
        if requested is None:
            names.update(direct)
        elif requested in direct:
            names.add(requested)
            return
    for constant in code.co_consts:
        if isinstance(constant, types.CodeType) and receiver in constant.co_freevars:
            _self_stores(constant, receiver, names, requested)
            if requested is not None and requested in names:
                return


def _instance_codes(cls):
    seen = set()
    for value in tuple(cls.__dict__.values()):
        if isinstance(value, (staticmethod, classmethod)):
            continue
        if inspect.isfunction(value):
            code = value.__code__
            if code.co_argcount and code not in seen:
                seen.add(code)
                yield code
    for kind in ('__java_methods__', '__java_constructors__'):
        for member in cls.__dict__.get(kind, ()):
            if member.static or not inspect.isfunction(member.function):
                continue
            code = member.function.__code__
            if code.co_argcount and code not in seen:
                seen.add(code)
                yield code


def _instance_code_names(code, receiver):
    names = set(code.co_names)
    for constant in code.co_consts:
        if isinstance(constant, types.CodeType) and receiver in constant.co_freevars:
            names.update(_instance_code_names(constant, receiver))
    return names


def _instance_code_candidates(cls, name):
    namespace = cls.__dict__
    ignored = ('__java_instance_code_index__', '__java_instance_found__',
               '__java_instance_missing__', '__java_instance_names__')
    size = len(namespace) - sum(member in namespace for member in ignored)
    methods = namespace.get('__java_methods__')
    constructors = namespace.get('__java_constructors__')
    cached = namespace.get('__java_instance_code_index__')
    if (cached is None or cached[0] != size or
            cached[1] is not methods or cached[2] is not constructors):
        index = {}
        for code in _instance_codes(cls):
            receiver = code.co_varnames[0]
            for candidate in _instance_code_names(code, receiver):
                index.setdefault(candidate, []).append((code, receiver))
        cached = (size, methods, constructors,
                  {candidate: tuple(codes) for candidate, codes in index.items()})
        type.__setattr__(cls, '__java_instance_code_index__', cached)
    return cached[3].get(name, ())


def _constant_type(value):
    if isinstance(value, bool):
        return 'boolean'
    if isinstance(value, int):
        return 'int' if -0x80000000 <= value <= 0x7fffffff else 'long'
    if isinstance(value, float):
        return 'float'
    if isinstance(value, str):
        return 'java.lang.String'
    return _type_name(value.getClass()) if isinstance(value, JavaObject) else None


def _is_constant(cls, name):
    value = cls.__dict__.get(name)
    return value is not None and not name.startswith('_') and not callable(value) and not isinstance(value, (property, staticmethod, classmethod))


def _has_instance_field(cls, name):
    cached = cls.__dict__.get('__java_instance_names__')
    if cached is not None:
        return name in cached
    if name in (getattr(cls, '__java_instance_fields__', {}) or ()):
        return True
    if name.startswith('_'):
        return False
    found = cls.__dict__.get('__java_instance_found__', frozenset())
    if name in found:
        return True
    missing = cls.__dict__.get('__java_instance_missing__', frozenset())
    if name in missing:
        return False
    names = set()
    for code, receiver in _instance_code_candidates(cls, name):
        _self_stores(code, receiver, names, name)
        if names:
            type.__setattr__(cls, '__java_instance_found__', found | {name})
            return True
    type.__setattr__(cls, '__java_instance_missing__', missing | {name})
    return False


def _instance_field_names(cls):
    cached = cls.__dict__.get('__java_instance_names__')
    if cached is not None:
        return cached
    names = set(getattr(cls, '__java_instance_fields__', {}) or ())
    for code in _instance_codes(cls):
        _self_stores(code, code.co_varnames[0], names)
    result = frozenset(name for name in names if not name.startswith('_'))
    type.__setattr__(cls, '__java_instance_names__', result)
    return result


def _shared_methods(cls):
    if not getattr(cls, '_java_shares_methods', False):
        return []
    known = set(cls.__dict__)
    result = []
    for base in cls.__mro__[1:]:
        if '__javaclass__' in base.__dict__:
            break
        for name, value in base.__dict__.items():
            if name not in known and not name.startswith('_') and inspect.isfunction(value):
                result.append((name, value))
        known.update(base.__dict__)
    return result


def _collect_members(cls):
    methods = []
    constructors = []
    fields = {}
    for name, value in [*cls.__dict__.items(), *_shared_methods(cls)]:
        if name.startswith('__') and name not in ('__init__',):
            continue
        static = isinstance(value, staticmethod)
        function = value.__func__ if isinstance(value, (staticmethod, classmethod)) else value
        if isinstance(value, classmethod):
            continue
        if name == '__init__':
            if inspect.isfunction(function):
                variants = getattr(function, '__java_variants__', None) or [function]
                for variant in variants:
                    parameter_types = getattr(variant, '__java_signature__', (None, None))[0]
                    constructors.append(Constructor(cls, variant, parameter_types))
            continue
        if name.startswith('_'):
            continue
        if inspect.isfunction(function):
            java = getattr(function, '__java_name__', name)
            variants = getattr(function, '__java_variants__', None) or [function]
            members = []
            for variant in variants:
                parameter_types, return_type = getattr(variant, '__java_signature__', (None, None))
                members.append(Method(cls, java, variant, parameter_types, return_type, static))
            methods.extend(members)
            setattr(cls, name, _Dispatcher(java, members, static))
        elif isinstance(value, property):
            fields[name] = Field(cls, name, None, False)
        elif isinstance(value, (type, _GetClass)):
            continue
        elif not callable(value):
            fields[name] = Field(cls, name, type(value).__name__ if value is not None else None, True)
    for name, type_name in cls.__dict__.get('__java_static_fields__', {}).items():
        fields[name] = Field(cls, name, type_name, True)
    for name, type_name in getattr(cls, '__java_instance_fields__', {}).items():
        fields[name] = Field(cls, name, type_name, False)
    cls.__java_methods__ = tuple(methods)
    cls.__java_constructors__ = tuple(constructors)
    cls.__java_fields__ = fields


class StaticOrInstance(object):
    __slots__ = ('_static', '_instance', '_arities')

    def __init__(self, static, instance, arities):
        self._static = static
        self._instance = instance
        self._arities = arities

    def __get__(self, instance, owner):
        static = self._static
        if instance is None:
            return static
        bound = self._instance.__get__(instance, owner)
        arities = self._arities

        def invoke(*arguments):
            if len(arguments) in arities:
                return bound(*arguments)
            return static(*arguments)
        return invoke


def variants(*functions):
    primary = functions[0]
    primary.__java_variants__ = list(functions)
    return primary


class _JNoneType(object):
    _instance = None

    def __new__(cls):
        if cls._instance is None:
            cls._instance = object.__new__(cls)
        return cls._instance

    def __bool__(self):
        return False

    def __getattr__(self, name):
        if name.startswith('__'):
            raise AttributeError(name)
        return self

    def __call__(self, *arguments, **keywords):
        return self

    def __iter__(self):
        return iter(())

    def __len__(self):
        return 0

    def __repr__(self):
        return 'JNone'

    def __eq__(self, other):
        return other is self or other is None

    def __hash__(self):
        return hash(None)


JNone = _JNoneType()
_MODIFIER_ALIASES = {
    'JUseGetterAndSetter': 'JGS', 'JNotUseGetterAndSetter': 'JNGS', 'JAccessAll': 'JA', 'JNotAccessAll': 'JNA',
    'JIgnoreResult': 'JIR', 'JNotIgnoreResult': 'JNIR', 'JSafe': 'JS', 'JNotSafe': 'JNS',
}
MODIFIER_NAMES = tuple(_MODIFIER_ALIASES) + tuple(_MODIFIER_ALIASES.values())


def _field_like(name):
    if not name or not name[0].islower():
        return False
    for prefix in ('get', 'set', 'is'):
        if name.startswith(prefix) and len(name) > len(prefix) and name[len(prefix)].isupper():
            return False
    return True


def _accessor(target, name, use_getters):
    if not use_getters or not _field_like(name):
        return None
    capital = name[0].upper() + name[1:]
    for prefix in ('get', 'is'):
        candidate = getattr(type(target) if not isinstance(target, type) else target, prefix + capital, None)
        if candidate is not None:
            return prefix + capital
    return None


class _IgnoreResultChain(object):
    __slots__ = ('_target',)

    def __init__(self, target):
        object.__setattr__(self, '_target', target)

    def __getattr__(self, name):
        name = _MODIFIER_ALIASES.get(name, name)
        target = self._target
        if name == 'JNIR':
            return target
        if name == 'JIR':
            return self
        value = getattr(target, name)
        if callable(value):
            def call(*arguments, **keywords):
                value(*arguments, **keywords)
                return self
            return call
        return value

    def __setattr__(self, name, value):
        setattr(self._target, name, value)


class _SafeCall(object):
    __slots__ = ('_function',)

    def __init__(self, function):
        self._function = function

    def __call__(self, *arguments, **keywords):
        try:
            return _safe(self._function(*arguments, **keywords))
        except Exception:
            return JNone


def _safe(value):
    if value is None or value is JNone:
        return JNone
    if isinstance(value, (JavaObject, type)) or hasattr(value, '__javaclass__'):
        return _SafeChain(value)
    return value


class _SafeChain(object):
    __slots__ = ('_target',)

    def __init__(self, target):
        object.__setattr__(self, '_target', target)

    def __getattr__(self, name):
        name = _MODIFIER_ALIASES.get(name, name)
        if name == 'JNS':
            return self._target
        if name == 'JS':
            return self
        try:
            value = getattr(self._target, name)
        except Exception:
            return JNone
        if callable(value) and not isinstance(value, type):
            return _SafeCall(value)
        return _safe(value)

    def __setattr__(self, name, value):
        try:
            setattr(self._target, name, value)
        except Exception:
            pass

    def __bool__(self):
        return bool(self._target)

    def __repr__(self):
        return repr(self._target)


def _modifier(target, name, store):
    name = _MODIFIER_ALIASES.get(name, name)
    if name == 'JGS':
        store('_j_getters', True)
        return target
    if name == 'JNGS':
        store('_j_getters', False)
        return target
    if name == 'JA':
        store('_j_access_all', True)
        return target
    if name == 'JNA':
        store('_j_access_all', False)
        return target
    if name == 'JIR':
        return _IgnoreResultChain(target)
    if name == 'JNIR':
        return target
    if name == 'JS':
        return _SafeChain(target)
    if name == 'JNS':
        return target
    raise AttributeError(name)


def _private_lookup(owner, name):
    for candidate in ('_' + name, '__' + name):
        for klass in (owner.__mro__ if isinstance(owner, type) else type(owner).__mro__):
            if candidate in klass.__dict__:
                return candidate
    return None


def java_getattr(self, name):
    if name.startswith('__'):
        raise AttributeError(name)
    if name in MODIFIER_NAMES:
        return _modifier(self, name, lambda key, value: object.__setattr__(self, key, value))
    accessor = _accessor(self, name, self.__dict__.get('_j_getters', type(self).__dict__.get('_j_getters', True)) if hasattr(self, '__dict__') else True)
    if accessor is not None:
        return getattr(self, accessor)()
    if getattr(self, '__dict__', {}).get('_j_access_all') or getattr(type(self), '_j_access_all', False):
        private = _private_lookup(self, name)
        if private is not None:
            return getattr(self, private)
    raise AttributeError("'%s' object has no attribute '%s'" % (type(self).__name__, name))


_clinit_lock = threading.Lock()
_clinit_states = weakref.WeakKeyDictionary()


def _run_clinit(cls):
    with _clinit_lock:
        state = _clinit_states.get(cls)
        if state is None:
            state = [threading.RLock(), None]
            _clinit_states[cls] = state
    with state[0]:
        initializer = cls.__dict__.get('__java_clinit__')
        if initializer is None or state[1] == threading.get_ident():
            return False
        state[1] = threading.get_ident()
        try:
            values = initializer()
            for key, value in values.items():
                type.__setattr__(cls, key, value)
            type.__setattr__(cls, '__java_clinit__', None)
            return True
        finally:
            state[1] = None


def _nested_class(cls, name):
    if not name[:1].isupper():
        return None
    for base in cls.__mro__:
        owner = base.__dict__.get('__javaname__')
        nested = '%s$%s' % (owner, name)
        if owner is not None and nested in _class_providers:
            return python_class(nested)
    return None


class JavaType(type):
    def __getattr__(cls, name):
        if name.startswith('__'):
            raise AttributeError(name)
        if name in cls.__dict__.get('__java_static_fields__', ()) and _run_clinit(cls):
            return type.__getattribute__(cls, name)
        if name in MODIFIER_NAMES:
            return _modifier(cls, name, lambda key, value: type.__setattr__(cls, key, value))
        nested = _nested_class(cls, name)
        if nested is not None:
            return nested
        accessor = _accessor(cls, name, cls.__dict__.get('_j_getters', True))
        if accessor is not None:
            member = getattr(cls, accessor)
            try:
                return member()
            except TypeError:
                pass
        if cls.__dict__.get('_j_access_all'):
            private = _private_lookup(cls, name)
            if private is not None:
                return getattr(cls, private)
        raise AttributeError("type object '%s' has no attribute '%s'" % (cls.__name__, name))


class _GetClass(object):
    def __get__(self, instance, owner):
        if instance is None:
            return lambda: owner.__javaclass__
        return lambda: type(instance).__javaclass__


class JavaObject(object, metaclass=JavaType):
    __javaname__ = 'java.lang.Object'
    __getattr__ = java_getattr
    getClass = _GetClass()

    def hashCode(self):
        return id(self) & 0x7fffffff

    def equals(self, other):
        return self is other

    def __eq__(self, other):
        return bool(self.equals(other))

    def __ne__(self, other):
        return not bool(self.equals(other))

    def __hash__(self):
        return int(self.hashCode())

    def toString(self):
        return '%s@%x' % (type(self).__javaclass__.getName(), self.hashCode())

    def notify(self):
        from onegram import jthreads
        condition = jthreads.monitor(self)
        with condition:
            condition.notify()

    def notifyAll(self):
        from onegram import jthreads
        condition = jthreads.monitor(self)
        with condition:
            condition.notify_all()

    def wait(self, milliseconds=0, nanoseconds=0):
        from onegram import jthreads
        if milliseconds < 0 or not 0 <= nanoseconds <= 999999:
            from onegram.emulation.java_lang import IllegalArgumentException
            raise IllegalArgumentException('timeout value is negative' if milliseconds < 0 else 'nanosecond timeout value out of range')
        seconds = milliseconds / 1000.0 + nanoseconds / 1e9 if milliseconds or nanoseconds else None
        jthreads.wait_on(jthreads.monitor(self), seconds)

    def __str__(self):
        return self.toString()


def register(cls, name=None, interface=False):
    name = name or cls.__dict__.get('__javaname__')
    if not name:
        raise ValueError('Java class name is required for %r' % cls)
    existing = cls.__dict__.get('__javaclass__')
    if existing is not None and existing.getName() == name and existing._interface == interface:
        with _lock:
            if _classes.get(name) is existing:
                return cls
    cls.__javaname__ = name
    if not any('__getattr__' in klass.__dict__ for klass in cls.__mro__):
        cls.__getattr__ = java_getattr
    java = JavaClass(name, cls, interface)
    cls.__javaclass__ = java
    _collect_members(cls)
    with _lock:
        _classes[name] = java
        _invalidate_loader_cache()
        if '$' in name:
            _classes[name.replace('$', '.')] = java
    for attribute, value in list(cls.__dict__.items()):
        if isinstance(value, type) and '__javaname__' in value.__dict__ and '__javaclass__' not in value.__dict__:
            register(value, name + '$' + attribute, value.__dict__.get('__javainterface__', False))
    return cls


def alias(name, cls):
    java = cls.__javaclass__
    with _lock:
        def bind_alias(key):
            previous = _classes.get(key)
            if previous is None or ('_tl_key' in cls.__dict__ and previous._python_class is not cls and
                                    getattr(previous._python_class, '_tl_key', None) == cls.__dict__['_tl_key']):
                _classes[key] = java
        bind_alias(name)
        if '$' in name:
            bind_alias(name.replace('$', '.'))
        _invalidate_loader_cache()
    return cls


def bind(cls, name, interface=False):
    java = JavaClass(name, cls, interface)
    cls.__javaclass__ = java
    cls.__javaname__ = name
    with _lock:
        _classes[name] = java
        _invalidate_loader_cache()
        if '$' in name:
            _classes[name.replace('$', '.')] = java
    return cls


def declare_static_fields(cls, type_name, values):
    fields = dict(cls.__dict__.get('__java_fields__', {}))
    for name, value in values.items():
        setattr(cls, name, value)
        fields[name] = Field(cls, name, type_name, True)
    type.__setattr__(cls, '__java_fields__', fields)


def java_class(name, interface=False):
    def decorate(cls):
        return register(cls, name, interface)
    return decorate


def java_interface(name):
    return java_class(name, True)


def find_class(name):
    if name is None:
        return None
    if isinstance(name, JavaClass):
        return name
    if not isinstance(name, str):
        java = getattr(name, '__javaclass__', None)
        if java is not None:
            return java
        name = _type_name(name)
    if name in PRIMITIVES:
        return PRIMITIVES[name][0].java_class
    with _lock:
        java = _classes.get(name)
    if java is not None:
        return java
    _load_providers(name)
    with _lock:
        java = _classes.get(name) or _classes.get(name.replace('$', '.'))
    if java is not None:
        return java
    tl = sys.modules.get('onegram.tl')
    if tl is not None and tl._installed:
        java = tl._resolve_java(name)
        if java is not None:
            return java
    if '.' in name:
        outer, _, inner = name.rpartition('.')
        outer_class = find_class(outer)
        if outer_class is not None and outer_class._python_class is not None:
            nested = getattr(outer_class._python_class, inner, None)
            if isinstance(nested, type) and '__javaclass__' in nested.__dict__:
                return nested.__javaclass__
    return None


def require_class(name):
    java = find_class(name)
    if java is None:
        raise ClassNotFoundException(name)
    return java


def python_class(name):
    return require_class(name)._python_class


def is_hookable_member(member):
    return isinstance(member, _Executable)


def declared_methods(clazz):
    java = find_class(clazz)
    return java.getDeclaredMethods() if java is not None else []


def declared_constructors(clazz):
    java = find_class(clazz)
    return java.getDeclaredConstructors() if java is not None else []


def resolve_qualified_name(name):
    java = find_class(name)
    if java is not None:
        return java._python_class
    return None


def convert(value, target):
    name = _type_name(target)
    if name in ('int', 'long', 'short', 'byte', 'java.lang.Integer', 'java.lang.Long'):
        return int(value)
    if name in ('float', 'double', 'java.lang.Float', 'java.lang.Double'):
        return float(value)
    if name in ('boolean', 'java.lang.Boolean'):
        return bool(value)
    if name in ('java.lang.String', 'java.lang.CharSequence'):
        return None if value is None else str(value)
    return value


class JavaPackage(types.ModuleType):
    def __init__(self, name):
        types.ModuleType.__init__(self, name)
        self.__path__ = []
        self.__package__ = name

    def __getattr__(self, attribute):
        if attribute.startswith('__'):
            raise AttributeError(attribute)
        qualified = self.__name__ + '.' + attribute
        java = find_class(qualified)
        if java is not None:
            value = java._python_class if java._python_class is not None else java
            setattr(self, attribute, value)
            return value
        if _package_exists(qualified):
            return importlib.import_module(qualified)
        raise AttributeError('Java class %s is not available in this client' % qualified)

    def __dir__(self):
        prefix = self.__name__ + '.'
        with _lock:
            names = set(_package_members.get(self.__name__, ()))
            names.update(name[len(prefix):].split('.', 1)[0] for name in _classes if name.startswith(prefix))
            names.update(name[len(prefix):].split('.', 1)[0] for name in _providers if name.startswith(prefix))
        tl = sys.modules.get('onegram.tl')
        if tl is not None and tl._installed:
            names.update(name[len(prefix):].split('.', 1)[0] for name in tl._java_names if name.startswith(prefix))
        return sorted(names)


def _package_exists(name):
    prefix = name + '.'
    with _lock:
        if name in _package_members:
            return True
        if any(key.startswith(prefix) for key in _classes):
            return True
        if any(key == name or key.startswith(prefix) for key in _providers):
            return True
    tl = sys.modules.get('onegram.tl')
    if tl is not None and tl._installed and any(key.startswith(prefix) for key in tl._java_names):
        return True
    return False


class _JavaLoader(importlib.abc.Loader):
    def create_module(self, spec):
        return JavaPackage(spec.name)

    def exec_module(self, module):
        pass


class _JavaFinder(importlib.abc.MetaPathFinder):
    def find_spec(self, fullname, path=None, target=None):
        if fullname.split('.', 1)[0] not in ROOTS or not _package_exists(fullname):
            return None
        spec = importlib.machinery.ModuleSpec(fullname, _JavaLoader(), is_package=True)
        spec.submodule_search_locations = []
        return spec


_finder = _JavaFinder()


def install_importer():
    if _finder not in sys.meta_path:
        sys.meta_path.append(_finder)


_DESCRIPTORS = {'int': 'I', 'long': 'J', 'boolean': 'Z', 'byte': 'B', 'char': 'C', 'short': 'S', 'float': 'F', 'double': 'D'}
_PRIMITIVE_DEFAULTS = {'int': 0, 'long': 0, 'short': 0, 'byte': 0, 'char': '\0', 'boolean': False, 'float': 0.0, 'double': 0.0}
_array_types = {}


def _element_descriptor(element):
    name = element.getName()
    if name in _DESCRIPTORS:
        return _DESCRIPTORS[name]
    if name.startswith('['):
        return name
    return 'L' + name + ';'


class Float32(float):
    def floatValue(self):
        return Float32(self)

    def doubleValue(self):
        return float(self)


def float32(value):
    value = float(value)
    try:
        return struct.unpack('<f', struct.pack('<f', value))[0]
    except OverflowError:
        return math.copysign(math.inf, value)


class JavaArray(list):
    element = None

    def __init__(self, values=()):
        if isinstance(values, int) and not isinstance(values, bool):
            list.__init__(self, [self._coerce(self._default())] * values)
            return
        if isinstance(values, (bytes, bytearray, memoryview)) and self.element.getName() == 'byte':
            list.__init__(self, memoryview(values).cast('B').cast('b').tolist())
            return
        list.__init__(self, [self._coerce(value) for value in values])

    @classmethod
    def _default(cls):
        name = cls.element.getName()
        return _PRIMITIVE_DEFAULTS.get(name)

    @classmethod
    def _coerce(cls, value):
        name = cls.element.getName()
        value = unwrap(value)
        if name in ('int', 'long', 'short', 'byte'):
            bits = {'int': 32, 'long': 64, 'short': 16, 'byte': 8}[name]
            value = int(value) & ((1 << bits) - 1)
            return value - (1 << bits) if value >> (bits - 1) else value
        if name == 'float':
            return Float32(float32(value))
        if name == 'double':
            return float(value)
        if name == 'boolean':
            return bool(value)
        if name == 'char':
            return chr(value) if isinstance(value, int) else str(value)[:1]
        return value

    def __setitem__(self, index, value):
        if isinstance(index, slice):
            list.__setitem__(self, index, [self._coerce(item) for item in value])
        else:
            list.__setitem__(self, index, self._coerce(value))

    def __getitem__(self, index):
        if isinstance(index, slice):
            result = list.__new__(type(self))
            list.extend(result, list.__getitem__(self, index))
            return result
        return list.__getitem__(self, index)

    @property
    def length(self):
        return len(self)

    def __bytes__(self):
        name = self.element.getName()
        if name not in ('byte', 'short', 'int', 'long', 'char', 'boolean'):
            raise TypeError('cannot convert %s array to bytes' % name)
        if name == 'char':
            return bytes(ord(value) & 0xff for value in self)
        return bytes(int(value) & 0xff for value in self)

    def getClass(self):
        return type(self).__javaclass__

    def clone(self):
        return type(self)(self)

    def hashCode(self):
        return id(self) & 0x7fffffff

    def equals(self, other):
        return self is other

    def toString(self):
        return '[%s@%x' % (_element_descriptor(self.element), self.hashCode())


def array_type(element):
    if isinstance(element, str):
        element = require_class(element)
    elif isinstance(element, Primitive):
        element = element.java_class
    elif not isinstance(element, JavaClass):
        element = find_class(element)
        if element is None:
            raise ClassNotFoundException(repr(element))
    key = (element.getName(), element._python_class)
    with _lock:
        cached = _array_types.get(key)
        if cached is not None:
            return cached
        name = '[' + _element_descriptor(element)
        cls = type(name, (JavaArray,), {'element': element, '__module__': 'java'})
        java = JavaClass(name, cls, False)
        java._component = element
        cls.__javaclass__ = java
        cls.__javaname__ = name
        if _classes.get(element.getName()) is element or element._primitive is not None or element.getName().startswith('['):
            _classes.setdefault(name, java)
        _array_types[key] = cls
        return cls
