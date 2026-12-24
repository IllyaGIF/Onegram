import ctypes
import threading

from onegram.objc import encoding as enc
from onegram.objc import runtime as rt


class method(object):
    def __init__(self, encoding=None, selector=None, class_method=False):
        self.encoding = encoding
        self.selector = selector
        self.class_method = class_method

    def __call__(self, function):
        function.__objc_method__ = self
        return function


def selector_name(python_name):
    if python_name.endswith('_'):
        return python_name.replace('_', ':')
    return python_name


_peers = {}
_peers_lock = threading.RLock()
_states = {}
_states_lock = threading.RLock()


class _ClassState(object):
    def __init__(self, name, pointer, superclass):
        self.name = name
        self.pointer = pointer
        self.superclass = superclass
        self.python_class = None
        self.implementations = {}
        self.signatures = {}


def peer_for(pointer, python_class=None):
    with _peers_lock:
        peer = _peers.get(pointer)
        if peer is not None or python_class is None:
            return peer
        peer = python_class.__new__(python_class)
        object.__setattr__(peer, '_objc_pointer', pointer)
        _peers[pointer] = peer
    awake = getattr(peer, 'objc_awake', None)
    if awake is not None:
        awake()
    return peer


def _default_result(kind):
    if kind.kind in (enc.KIND_INTEGER, enc.KIND_BOOL):
        return 0
    if kind.kind == enc.KIND_FLOAT:
        return 0.0
    return None


def _convert_result(result, kind):
    if kind.kind == enc.KIND_VOID:
        return None
    converted = rt.to_objc(result, kind, [])
    if kind.kind in (enc.KIND_OBJECT, enc.KIND_BLOCK, enc.KIND_CLASS) and converted:
        rt._send_raw(converted, 'retain')
        rt._send_raw(converted, 'autorelease')
    return converted


def _make_implementation(state, python_name, signature, class_method):
    arguments = signature.arguments
    result_kind = signature.result
    if result_kind.kind == enc.KIND_STRUCT:
        raise rt.ObjCError('Methods returning structures cannot be implemented in Python (%s)' % python_name)
    prototype = ctypes.CFUNCTYPE(result_kind.ctype, ctypes.c_void_p, ctypes.c_void_p, *[kind.ctype for kind in arguments])

    def implementation(receiver, sel, *values):
        try:
            python_class = state.python_class
            if class_method:
                target = python_class
            else:
                target = peer_for(receiver, python_class)
            converted = [rt.from_objc(value, kind) for value, kind in zip(values, arguments)]
            result = getattr(target, python_name)(*converted)
            return _convert_result(result, result_kind)
        except BaseException:
            rt._report('-[%s %s]' % (state.name, python_name))
            return _default_result(result_kind)

    return prototype(implementation)


def _dealloc_implementation(state):
    prototype = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p)

    def dealloc(receiver, sel):
        with _peers_lock:
            peer = _peers.pop(receiver, None)
        if peer is not None:
            try:
                handler = getattr(peer, 'objc_dealloc', None)
                if handler is not None:
                    handler()
            except BaseException:
                rt._report('-[%s dealloc]' % state.name)
            object.__setattr__(peer, '_objc_pointer', None)
        function = rt._sender(None, [], True)
        target = rt.ObjCSuper(receiver, state.superclass)
        function(ctypes.byref(target), rt.Selector('dealloc').pointer)

    return prototype(dealloc)


def _lookup_encoding(state, sel, protocols, class_method):
    library = rt.lib.load()
    superclass = state.superclass
    if class_method:
        found = library.class_getClassMethod(superclass, sel.pointer)
    else:
        found = library.class_getInstanceMethod(superclass, sel.pointer)
    if found:
        return library.method_getTypeEncoding(found).decode('utf-8')
    for protocol in protocols:
        for required in (True, False):
            description = library.protocol_getMethodDescription(protocol, sel.pointer, required, not class_method)
            if description.name and description.types:
                return description.types.decode('utf-8')
    return None


def define(name, superclass='NSObject', protocols=()):
    def decorate(python_class):
        build(python_class, name, superclass, protocols)
        return python_class
    return decorate


def build(python_class, name, superclass='NSObject', protocols=()):
    library = rt.lib.load()
    super_pointer = rt.ObjCClass(superclass).pointer
    protocol_pointers = []
    for protocol_name in protocols:
        pointer = library.objc_getProtocol(protocol_name.encode('utf-8'))
        if pointer:
            protocol_pointers.append(pointer)
    with _states_lock:
        state = _states.get(name)
        fresh = state is None
        if fresh:
            if library.objc_getClass(name.encode('utf-8')):
                raise rt.ObjCError('Objective-C class %s already exists' % name)
            pointer = library.objc_allocateClassPair(super_pointer, name.encode('utf-8'), 0)
            if not pointer:
                raise rt.ObjCError('Unable to allocate Objective-C class %s' % name)
            state = _ClassState(name, pointer, super_pointer)
        elif state.superclass != super_pointer:
            raise rt.ObjCError('Objective-C class %s was defined with another superclass' % name)
        state.python_class = python_class
        for protocol in protocol_pointers:
            library.class_addProtocol(state.pointer, protocol)
        methods = []
        for klass in reversed(python_class.__mro__):
            for attribute, value in klass.__dict__.items():
                function = value.__func__ if isinstance(value, (classmethod, staticmethod)) else value
                description = getattr(function, '__objc_method__', None)
                if description is not None:
                    methods.append((attribute, description))
        unique = {}
        for attribute, description in methods:
            unique[(description.selector or selector_name(attribute), description.class_method)] = (attribute, description)
        for (selector_text, class_method), (attribute, description) in unique.items():
            sel = rt.Selector(selector_text)
            encoding_text = description.encoding or _lookup_encoding(state, sel, protocol_pointers, class_method)
            if encoding_text is None:
                raise rt.ObjCError('Type encoding for %s in %s is unknown' % (selector_text, name))
            signature = rt.MethodSignature(encoding_text)
            implementation = _make_implementation(state, attribute, signature, class_method)
            target_class = library.object_getClass(state.pointer) if class_method else state.pointer
            library.class_replaceMethod(target_class, sel.pointer, ctypes.cast(implementation, ctypes.c_void_p).value,
                                        encoding_text.encode('utf-8'))
            state.implementations[(selector_text, class_method)] = implementation
            state.signatures[(selector_text, class_method)] = signature
        if fresh:
            dealloc = _dealloc_implementation(state)
            library.class_addMethod(state.pointer, rt.Selector('dealloc').pointer, ctypes.cast(dealloc, ctypes.c_void_p).value, b'v@:')
            state.implementations[('dealloc', False)] = dealloc
            library.objc_registerClassPair(state.pointer)
            _states[name] = state
    python_class.__objc_class__ = rt.ObjCClass(state.pointer)
    return python_class


class ObjCPeer(object):
    _objc_pointer = None
    __objc_class__ = None

    @classmethod
    def create(cls, *arguments, initializer='init', initializer_arguments=(), **keywords):
        objc_class = cls.__dict__.get('__objc_class__')
        if objc_class is None:
            raise rt.ObjCError('%s is not bound to an Objective-C class' % cls.__name__)
        allocated = objc_class.send('alloc')
        instance = allocated.send(initializer, *initializer_arguments)
        with _peers_lock:
            peer = _peers.get(instance.pointer)
            if peer is None or type(peer) is not cls:
                peer = cls.__new__(cls)
                object.__setattr__(peer, '_objc_pointer', instance.pointer)
                _peers[instance.pointer] = peer
        peer.__init__(*arguments, **keywords)
        return instance

    @property
    def objc(self):
        pointer = self._objc_pointer
        return rt.ObjCInstance(pointer) if pointer else None

    def send_super(self, name, *arguments, defining=None):
        instance = self.objc
        if instance is None:
            raise rt.ObjCError('Peer is detached from its Objective-C object')
        if defining is not None:
            return instance.send_super(defining.__dict__['__objc_class__'], name, *arguments)
        defining = next(klass.__dict__['__objc_class__'] for klass in type(self).__mro__ if '__objc_class__' in klass.__dict__ and klass.__dict__['__objc_class__'] is not None)
        return instance.send_super(defining, name, *arguments)


def peer(instance):
    if instance is None:
        return None
    pointer = instance.pointer if isinstance(instance, rt.ObjCInstance) else int(instance)
    with _peers_lock:
        return _peers.get(pointer)
