import ctypes
import itertools
import sys
import threading
import weakref

from onegram import capability_gate
from onegram.analysis import CAP_NATIVE_CODE
from onegram.objc import encoding as enc

POINTER_SIZE = enc.POINTER_SIZE
BOOL = ctypes.c_bool if POINTER_SIZE == 8 else ctypes.c_byte
NSUTF8StringEncoding = 4

BLOCK_HAS_COPY_DISPOSE = 1 << 25
BLOCK_HAS_SIGNATURE = 1 << 30


class ObjCError(Exception):
    pass


try:
    from _onegram import objc_invoke as _guarded_invoke, objc_signature as _guarded_signature, objc_set_exception as _set_exception
except ImportError:
    _guarded_invoke = None
    _guarded_signature = None
else:
    _set_exception(ObjCError)


class _Library(object):
    def __init__(self):
        self._lock = threading.Lock()
        self._loaded = False

    def load(self):
        if self._loaded:
            return self
        with self._lock:
            if self._loaded:
                return self
            objc = ctypes.CDLL('/usr/lib/libobjc.A.dylib')
            system = ctypes.CDLL('/usr/lib/libSystem.B.dylib')
            ctypes.CDLL('/System/Library/Frameworks/Foundation.framework/Foundation')
            void_p = ctypes.c_void_p
            char_p = ctypes.c_char_p
            declarations = (
                (objc, 'objc_getClass', void_p, [char_p]),
                (objc, 'objc_getMetaClass', void_p, [char_p]),
                (objc, 'objc_getProtocol', void_p, [char_p]),
                (objc, 'object_getClass', void_p, [void_p]),
                (objc, 'class_getName', char_p, [void_p]),
                (objc, 'class_getSuperclass', void_p, [void_p]),
                (objc, 'class_isMetaClass', BOOL, [void_p]),
                (objc, 'class_getInstanceMethod', void_p, [void_p, void_p]),
                (objc, 'class_getClassMethod', void_p, [void_p, void_p]),
                (objc, 'class_respondsToSelector', BOOL, [void_p, void_p]),
                (objc, 'class_getProperty', void_p, [void_p, char_p]),
                (objc, 'class_addMethod', BOOL, [void_p, void_p, void_p, char_p]),
                (objc, 'class_replaceMethod', void_p, [void_p, void_p, void_p, char_p]),
                (objc, 'class_addProtocol', BOOL, [void_p, void_p]),
                (objc, 'class_conformsToProtocol', BOOL, [void_p, void_p]),
                (objc, 'method_getTypeEncoding', char_p, [void_p]),
                (objc, 'property_getAttributes', char_p, [void_p]),
                (objc, 'objc_allocateClassPair', void_p, [void_p, char_p, ctypes.c_size_t]),
                (objc, 'objc_registerClassPair', None, [void_p]),
                (objc, 'sel_registerName', void_p, [char_p]),
                (objc, 'sel_getName', char_p, [void_p]),
                (objc, 'objc_setAssociatedObject', None, [void_p, void_p, void_p, ctypes.c_uint]),
                (objc, 'objc_getAssociatedObject', void_p, [void_p, void_p]),
                (system, '_Block_copy', void_p, [void_p]),
                (system, '_Block_release', None, [void_p]),
                (system, 'pthread_main_np', ctypes.c_int, []),
                (system, 'dispatch_sync_f', None, [void_p, void_p, void_p]),
                (system, 'dispatch_async_f', None, [void_p, void_p, void_p]),
            )
            for library, name, restype, argtypes in declarations:
                function = getattr(library, name)
                function.restype = restype
                function.argtypes = argtypes
                setattr(self, name, function)

            class MethodDescription(ctypes.Structure):
                _fields_ = [('name', void_p), ('types', char_p)]

            protocol_method = objc.protocol_getMethodDescription
            protocol_method.restype = MethodDescription
            protocol_method.argtypes = [void_p, void_p, BOOL, BOOL]
            self.protocol_getMethodDescription = protocol_method
            pool_push = getattr(objc, 'objc_autoreleasePoolPush', None)
            pool_pop = getattr(objc, 'objc_autoreleasePoolPop', None)
            if pool_push is not None and pool_pop is not None:
                pool_push.restype = void_p
                pool_push.argtypes = []
                pool_pop.restype = None
                pool_pop.argtypes = [void_p]
            else:
                pool_push = pool_pop = None
            self.objc_autoreleasePoolPush = pool_push
            self.objc_autoreleasePoolPop = pool_pop
            self.msgSend = ctypes.cast(objc.objc_msgSend, void_p).value
            self.msgSendSuper = ctypes.cast(objc.objc_msgSendSuper, void_p).value
            if POINTER_SIZE == 4:
                self.msgSendStret = ctypes.cast(objc.objc_msgSend_stret, void_p).value
                self.msgSendSuperStret = ctypes.cast(objc.objc_msgSendSuper_stret, void_p).value
            else:
                self.msgSendStret = None
                self.msgSendSuperStret = None
            self.stack_block_isa = ctypes.addressof(ctypes.c_void_p.in_dll(system, '_NSConcreteStackBlock'))
            self.main_queue = ctypes.addressof(ctypes.c_void_p.in_dll(system, '_dispatch_main_q'))
            self._loaded = True
        return self


lib = _Library()


def _pointer(value):
    if value is None:
        return None
    if isinstance(value, int):
        return value or None
    if isinstance(value, ctypes.c_void_p):
        return value.value
    return int(value)


def selector(name):
    if isinstance(name, Selector):
        return name
    return Selector(name)


class Selector(object):
    __slots__ = ('name', 'pointer')
    _cache = {}

    def __new__(cls, name):
        if isinstance(name, bytes):
            name = name.decode('utf-8')
        cached = cls._cache.get(name)
        if cached is not None:
            return cached
        instance = object.__new__(cls)
        instance.name = name
        instance.pointer = lib.load().sel_registerName(name.encode('utf-8'))
        cls._cache[name] = instance
        return instance

    @classmethod
    def from_pointer(cls, pointer):
        if not pointer:
            return None
        return cls(lib.load().sel_getName(pointer))

    def __repr__(self):
        return '@selector(%s)' % self.name

    def __str__(self):
        return self.name


_senders = {}
_senders_lock = threading.Lock()


def _sender(restype, argtypes, use_super):
    returns_struct = isinstance(restype, type) and issubclass(restype, (ctypes.Structure, ctypes.Union))
    stret = returns_struct and POINTER_SIZE == 4 and ctypes.sizeof(restype) > 4
    key = (restype, tuple(argtypes), use_super, stret)
    function = _senders.get(key)
    if function is not None:
        return function
    library = lib.load()
    if use_super:
        address = library.msgSendSuperStret if stret else library.msgSendSuper
    else:
        address = library.msgSendStret if stret else library.msgSend
    prototype = ctypes.CFUNCTYPE(restype, ctypes.c_void_p, ctypes.c_void_p, *argtypes)
    function = prototype(address)
    with _senders_lock:
        _senders[key] = function
    return function


class ObjCSuper(ctypes.Structure):
    _fields_ = [('receiver', ctypes.c_void_p), ('super_class', ctypes.c_void_p)]


class MethodSignature(object):
    __slots__ = ('encoding', 'result', 'arguments', 'guarded')

    def __init__(self, encoding):
        self.encoding = encoding
        result, arguments = enc.parse_signature(encoding)
        self.result = result
        self.arguments = arguments[2:]
        raw = encoding if isinstance(encoding, bytes) else str(encoding).encode('ascii')
        self.guarded = _guarded_signature(raw) if _guarded_signature is not None else None

    def argtypes(self):
        return [argument.ctype for argument in self.arguments]


_signatures = {}


def _signature(encoding):
    signature = _signatures.get(encoding)
    if signature is None:
        signature = MethodSignature(encoding)
        _signatures[encoding] = signature
    return signature


_classes = {}
_classes_lock = threading.RLock()


class ObjCClass(object):
    def __new__(cls, name_or_pointer):
        library = lib.load()
        if isinstance(name_or_pointer, ObjCClass):
            return name_or_pointer
        capability_gate.require_caller(CAP_NATIVE_CODE, 'objc.class')
        if isinstance(name_or_pointer, str):
            pointer = library.objc_getClass(name_or_pointer.encode('utf-8'))
            if not pointer:
                raise ObjCError('Objective-C class %s is not available' % name_or_pointer)
        else:
            pointer = _pointer(name_or_pointer)
            if not pointer:
                raise ObjCError('Null class pointer')
        with _classes_lock:
            existing = _classes.get(pointer)
            if existing is not None:
                return existing
            instance = object.__new__(cls)
            object.__setattr__(instance, 'pointer', pointer)
            object.__setattr__(instance, 'name', library.class_getName(pointer).decode('utf-8'))
            object.__setattr__(instance, '_methods', {})
            object.__setattr__(instance, '_properties', {})
            _classes[pointer] = instance
            return instance

    @property
    def _as_parameter_(self):
        return ctypes.c_void_p(self.pointer)

    @property
    def superclass(self):
        pointer = lib.load().class_getSuperclass(self.pointer)
        return ObjCClass(pointer) if pointer else None

    @property
    def metaclass(self):
        return lib.load().object_getClass(self.pointer)

    def instance_signature(self, sel):
        cached = self._methods.get(('i', sel.name))
        if cached is not None:
            return cached
        method = lib.load().class_getInstanceMethod(self.pointer, sel.pointer)
        if not method:
            return None
        signature = _signature(lib.load().method_getTypeEncoding(method).decode('utf-8'))
        self._methods[('i', sel.name)] = signature
        return signature

    def class_signature(self, sel):
        cached = self._methods.get(('c', sel.name))
        if cached is not None:
            return cached
        method = lib.load().class_getClassMethod(self.pointer, sel.pointer)
        if not method:
            return None
        signature = _signature(lib.load().method_getTypeEncoding(method).decode('utf-8'))
        self._methods[('c', sel.name)] = signature
        return signature

    def property(self, name):
        if name in self._properties:
            return self._properties[name]
        prop = lib.load().class_getProperty(self.pointer, name.encode('utf-8'))
        description = None
        if prop:
            attributes = lib.load().property_getAttributes(prop).decode('utf-8').split(',')
            getter = name
            setter = 'set%s%s:' % (name[:1].upper(), name[1:])
            readonly = False
            for attribute in attributes[1:]:
                if attribute.startswith('G'):
                    getter = attribute[1:]
                elif attribute.startswith('S'):
                    setter = attribute[1:]
                elif attribute == 'R':
                    readonly = True
            description = (getter, None if readonly else setter)
        self._properties[name] = description
        return description

    def responds(self, name):
        return bool(lib.load().class_respondsToSelector(self.metaclass, selector(name).pointer))

    def instances_respond(self, name):
        return bool(lib.load().class_respondsToSelector(self.pointer, selector(name).pointer))

    def is_subclass_of(self, other):
        other = ObjCClass(other)
        current = self
        while current is not None:
            if current.pointer == other.pointer:
                return True
            current = current.superclass
        return False

    def send(self, name, *arguments):
        sel = selector(name)
        signature = self.class_signature(sel)
        if signature is None:
            raise AttributeError('+[%s %s] does not exist' % (self.name, sel.name))
        return _invoke(self.pointer, sel, signature, arguments, None, _ownership(sel.name), receiver=None)

    def __getattr__(self, name):
        if name.startswith('__'):
            raise AttributeError(name)
        return _BoundMethod(self, name, True)

    def __repr__(self):
        return '<ObjCClass %s>' % self.name

    def __eq__(self, other):
        return isinstance(other, ObjCClass) and other.pointer == self.pointer

    def __hash__(self):
        return hash(self.pointer)


_instances = weakref.WeakValueDictionary()
_instances_lock = threading.RLock()


def _is_main_thread():
    return lib.load().pthread_main_np() != 0


class ObjCInstance(object):
    __slots__ = ('pointer', '_released', '__weakref__')

    def __new__(cls, pointer, owned=False):
        pointer = _pointer(pointer)
        if not pointer:
            return None
        with _instances_lock:
            existing = _instances.get(pointer)
            if existing is not None and not existing._released:
                if owned:
                    _send_raw(pointer, 'release')
                return existing
            instance = object.__new__(cls)
            object.__setattr__(instance, 'pointer', pointer)
            object.__setattr__(instance, '_released', False)
            if not owned:
                _send_raw(pointer, 'retain')
            _instances[pointer] = instance
            return instance

    @property
    def _as_parameter_(self):
        return ctypes.c_void_p(self.pointer)

    @property
    def objc_class(self):
        return ObjCClass(lib.load().object_getClass(self.pointer))

    def send(self, name, *arguments):
        _check_managed(name)
        sel = selector(name)
        cls = self.objc_class
        signature = cls.instance_signature(sel)
        if signature is None:
            raise AttributeError('-[%s %s] does not exist' % (cls.name, sel.name))
        return _invoke(self.pointer, sel, signature, arguments, None, _ownership(sel.name), receiver=self)

    def send_super(self, defining_class, name, *arguments):
        _check_managed(name)
        sel = selector(name)
        superclass = ObjCClass(defining_class).superclass
        signature = superclass.instance_signature(sel)
        if signature is None:
            raise AttributeError('-[%s %s] does not exist' % (superclass.name, sel.name))
        return _invoke(self.pointer, sel, signature, arguments, superclass.pointer, _ownership(sel.name), receiver=self)

    def responds(self, name):
        return bool(lib.load().class_respondsToSelector(lib.load().object_getClass(self.pointer), selector(name).pointer))

    def conforms_to(self, protocol):
        handle = lib.load().objc_getProtocol(protocol.encode('utf-8'))
        return bool(handle) and bool(_send_raw(self.pointer, 'conformsToProtocol:', handle, restype=BOOL, argtypes=[ctypes.c_void_p]))

    def is_kind_of(self, cls):
        return bool(_send_raw(self.pointer, 'isKindOfClass:', ObjCClass(cls).pointer, restype=BOOL, argtypes=[ctypes.c_void_p]))

    def py(self):
        return to_python(self)

    def __getattr__(self, name):
        if name.startswith('__'):
            raise AttributeError(name)
        description = self.objc_class.property(name)
        if description is not None:
            return self.send(description[0])
        return _BoundMethod(self, name, False)

    def __setattr__(self, name, value):
        if name in ObjCInstance.__slots__:
            object.__setattr__(self, name, value)
            return
        description = self.objc_class.property(name)
        if description is None or description[1] is None:
            raise AttributeError('Property %s of %s is not writable' % (name, self.objc_class.name))
        self.send(description[1], value)

    def _consume(self):
        with _instances_lock:
            if _instances.get(self.pointer) is self:
                del _instances[self.pointer]
        object.__setattr__(self, '_released', True)

    def __del__(self):
        pointer = self.pointer
        with _instances_lock:
            if self._released:
                return
            object.__setattr__(self, '_released', True)
            if _instances.get(pointer) is self:
                del _instances[pointer]
        try:
            if not _is_main_thread() and _needs_main_release(pointer):
                _send_raw(pointer, 'performSelectorOnMainThread:withObject:waitUntilDone:',
                          Selector('release').pointer, None, False,
                          argtypes=[ctypes.c_void_p, ctypes.c_void_p, BOOL])
            else:
                _send_raw(pointer, 'release')
        except Exception:
            pass

    def __repr__(self):
        try:
            description = to_python(_invoke(self.pointer, selector('description'), _signature('@8@0:4'), (), None, None, receiver=self))
        except Exception:
            description = '?'
        return '<ObjCInstance %s %s>' % (self.objc_class.name, description)

    def __str__(self):
        value = to_python(self)
        return value if isinstance(value, str) else repr(self)

    def __eq__(self, other):
        if isinstance(other, ObjCInstance):
            return self.pointer == other.pointer or bool(_send_raw(self.pointer, 'isEqual:', other.pointer, restype=BOOL, argtypes=[ctypes.c_void_p]))
        return False

    def __hash__(self):
        return hash(self.pointer)


_main_release_classes = None


def _needs_main_release(pointer):
    global _main_release_classes
    if _main_release_classes is None:
        names = []
        for name in ('UIResponder', 'CALayer', 'UIImage'):
            candidate = lib.load().objc_getClass(name.encode('utf-8'))
            if candidate:
                names.append(candidate)
        _main_release_classes = names
    for cls in _main_release_classes:
        if _send_raw(pointer, 'isKindOfClass:', cls, restype=BOOL, argtypes=[ctypes.c_void_p]):
            return True
    return False


def _send_raw(pointer, name, *arguments, restype=ctypes.c_void_p, argtypes=None):
    function = _sender(restype, argtypes or [], False)
    return function(pointer, Selector(name).pointer, *arguments)


OWN_ALLOC = 'alloc'
OWN_INIT = 'init'


_MANAGED_SELECTORS = frozenset(('retain', 'release', 'autorelease'))


def _check_managed(name):
    if name in _MANAGED_SELECTORS:
        raise ObjCError('-%s is managed by the Objective-C bridge; keep or drop the Python reference instead' % name)


def _ownership(name):
    for prefix in ('alloc', 'new', 'copy', 'mutableCopy'):
        if name.startswith(prefix) and (len(name) == len(prefix) or not name[len(prefix)].islower()):
            return OWN_ALLOC
    if name.startswith('init') and (len(name) == 4 or not name[4].islower()):
        return OWN_INIT
    return None


class _BoundMethod(object):
    __slots__ = ('target', 'name', 'is_class')

    def __init__(self, target, name, is_class):
        self.target = target
        self.name = name
        self.is_class = is_class

    def _selector(self, arguments, keywords):
        if keywords:
            base = self.name if self.name.endswith('_') is False else self.name[:-1]
            return base + ':' + ''.join(key.rstrip('_') + ':' for key in keywords)
        if not arguments:
            return self.name
        if self.name.endswith('_'):
            candidate = self.name.replace('_', ':')
            if candidate.count(':') == len(arguments):
                return candidate
        if len(arguments) == 1:
            return self.name + ':'
        raise ObjCError('Cannot derive selector for %s with %d arguments' % (self.name, len(arguments)))

    def __call__(self, *arguments, **keywords):
        name = self._selector(arguments, keywords)
        values = tuple(arguments) + tuple(keywords.values())
        return self.target.send(name, *values)

    def __repr__(self):
        return '<ObjC method %s of %r>' % (self.name, self.target)


class _PoolState(threading.local):
    def __init__(self):
        self.active = False


_pool_state = _PoolState()


def _pool_push():
    library = lib.load()
    if library.objc_autoreleasePoolPush is not None:
        return library.objc_autoreleasePoolPush()
    return _send_raw(_send_raw(library.objc_getClass(b'NSAutoreleasePool'), 'alloc'), 'init')


def _pool_pop(token):
    library = lib.load()
    if library.objc_autoreleasePoolPop is not None:
        library.objc_autoreleasePoolPop(token)
    else:
        _send_raw(token, 'drain')


def _invoke(pointer, sel, signature, arguments, super_class, ownership, receiver):
    state = _pool_state
    if state.active or _is_main_thread():
        return _perform(pointer, sel, signature, arguments, super_class, ownership, receiver)
    state.active = True
    token = _pool_push()
    try:
        return _perform(pointer, sel, signature, arguments, super_class, ownership, receiver)
    finally:
        _pool_pop(token)
        state.active = False


def _perform(pointer, sel, signature, arguments, super_class, ownership, receiver):
    if len(arguments) != len(signature.arguments):
        raise ObjCError('%s expects %d arguments, got %d' % (sel.name, len(signature.arguments), len(arguments)))
    keep = []
    converted = [to_objc(value, kind, keep) for value, kind in zip(arguments, signature.arguments)]
    restype = signature.result.ctype
    if signature.result.kind == enc.KIND_STRUCT and restype is None:
        raise ObjCError('Unsupported structure return type %s' % signature.result.encoding)
    if super_class is None and ownership == OWN_INIT and receiver is not None:
        receiver._consume()
    raw = NotImplemented
    if signature.guarded is not None and pointer:
        structure = restype() if signature.result.kind == enc.KIND_STRUCT else None
        raw = _guarded_invoke(signature.guarded, pointer, sel.pointer, tuple(map(_plain_argument, converted)), structure, super_class)
    if raw is NotImplemented:
        function = _sender(restype, signature.argtypes(), super_class is not None)
        if super_class is not None:
            target = ObjCSuper(pointer, super_class)
            raw = function(ctypes.byref(target), sel.pointer, *converted)
        else:
            raw = function(pointer, sel.pointer, *converted)
    del keep
    return from_objc(raw, signature.result, owned=ownership in (OWN_ALLOC, OWN_INIT) and super_class is None)


def _plain_argument(value):
    if type(value).__name__ == 'CArgObject':
        return ctypes.addressof(value._obj)
    return value


def to_objc(value, kind, keep):
    category = kind.kind
    if category in (enc.KIND_OBJECT, enc.KIND_BLOCK, enc.KIND_CLASS):
        if value is None:
            return None
        if isinstance(value, (ObjCInstance, ObjCClass)):
            return value.pointer
        if isinstance(value, Block):
            return value.pointer
        if category == enc.KIND_BLOCK and callable(value):
            raise ObjCError('Pass an objc.Block with an explicit signature for block parameters')
        if category == enc.KIND_CLASS and isinstance(value, str):
            return ObjCClass(value).pointer
        if hasattr(value, '__objc__'):
            return to_objc(value.__objc__(), kind, keep)
        instance = to_foundation(value)
        keep.append(instance)
        return instance.pointer
    if category == enc.KIND_SELECTOR:
        if value is None:
            return None
        return selector(value).pointer
    if category == enc.KIND_BOOL:
        return bool(value)
    if category == enc.KIND_INTEGER:
        if isinstance(value, bool):
            return int(value)
        if hasattr(value, '__index__'):
            return value.__index__()
        return int(value)
    if category == enc.KIND_FLOAT:
        return float(value)
    if category == enc.KIND_STRING:
        if value is None:
            return None
        if isinstance(value, str):
            value = value.encode('utf-8')
        keep.append(value)
        return value
    if category == enc.KIND_STRUCT:
        if isinstance(value, kind.ctype):
            return value
        if isinstance(value, (tuple, list)):
            if kind.ctype is enc.CGRect and len(value) == 4:
                return enc.CGRect.make(*value)
            return kind.ctype(*value)
        raise ObjCError('Expected %s, got %r' % (kind.ctype.__name__, value))
    if category in (enc.KIND_POINTER, enc.KIND_ARRAY):
        if value is None:
            return None
        if isinstance(value, (ObjCInstance, ObjCClass, Block)):
            return value.pointer
        if isinstance(value, int):
            return value
        if isinstance(value, ctypes._Pointer) or isinstance(value, ctypes.Array):
            return ctypes.cast(value, ctypes.c_void_p).value
        if isinstance(value, ctypes._SimpleCData) or isinstance(value, ctypes.Structure):
            return ctypes.addressof(value)
        if type(value).__name__ == 'CArgObject':
            return value
        if isinstance(value, bytearray):
            buffer = (ctypes.c_char * len(value)).from_buffer(value)
            keep.append(buffer)
            return ctypes.addressof(buffer)
        if isinstance(value, (bytes, memoryview)):
            data = bytes(value)
            buffer = ctypes.create_string_buffer(data, len(data))
            keep.append(buffer)
            return ctypes.addressof(buffer)
        raise ObjCError('Cannot pass %r as pointer' % (value,))
    raise ObjCError('Unsupported parameter kind %s' % category)


def from_objc(raw, kind, owned=False):
    category = kind.kind
    if category == enc.KIND_VOID:
        return None
    if category in (enc.KIND_OBJECT, enc.KIND_BLOCK):
        if not raw:
            return None
        return ObjCInstance(raw, owned=owned)
    if category == enc.KIND_CLASS:
        return ObjCClass(raw) if raw else None
    if category == enc.KIND_SELECTOR:
        return Selector.from_pointer(raw).name if raw else None
    if category == enc.KIND_STRING:
        if raw is None:
            return None
        if isinstance(raw, int):
            raw = ctypes.c_char_p(raw).value
        return raw.decode('utf-8', 'replace') if isinstance(raw, bytes) else raw
    if category == enc.KIND_BOOL:
        return bool(raw)
    if category == enc.KIND_INTEGER:
        return int(raw or 0)
    if category == enc.KIND_FLOAT:
        return float(raw)
    return raw


_foundation = {}


def foundation(name):
    cls = _foundation.get(name)
    if cls is None:
        cls = ObjCClass(name)
        _foundation[name] = cls
    return cls


def ns_string(value):
    data = value.encode('utf-8', 'surrogatepass') if isinstance(value, str) else bytes(value)
    allocated = foundation('NSString').send('alloc')
    return allocated.send('initWithBytes:length:encoding:', data, len(data), NSUTF8StringEncoding)


def to_foundation(value):
    if value is None:
        return foundation('NSNull').send('null')
    if isinstance(value, (ObjCInstance, ObjCClass)):
        return value
    if isinstance(value, str):
        return ns_string(value)
    if isinstance(value, bool):
        return foundation('NSNumber').send('numberWithBool:', value)
    if isinstance(value, int):
        return foundation('NSNumber').send('numberWithLongLong:', value)
    if isinstance(value, float):
        return foundation('NSNumber').send('numberWithDouble:', value)
    if isinstance(value, (bytes, bytearray, memoryview)):
        data = bytes(value)
        return foundation('NSData').send('dataWithBytes:length:', data, len(data))
    if isinstance(value, dict):
        dictionary = foundation('NSMutableDictionary').send('dictionaryWithCapacity:', len(value))
        for key, item in value.items():
            dictionary.send('setObject:forKey:', to_foundation(item), to_foundation(key))
        return dictionary
    if isinstance(value, (list, tuple, set, frozenset)):
        array = foundation('NSMutableArray').send('arrayWithCapacity:', len(value))
        for item in value:
            array.send('addObject:', to_foundation(item))
        return array
    if hasattr(value, '__objc__'):
        return value.__objc__()
    raise ObjCError('Cannot convert %r to a Foundation object' % (value,))


def to_python(value):
    if not isinstance(value, ObjCInstance):
        return value
    if value.is_kind_of('NSString'):
        raw = _send_raw(value.pointer, 'UTF8String')
        return ctypes.c_char_p(raw).value.decode('utf-8', 'replace') if raw else ''
    if value.is_kind_of('NSNumber'):
        type_code = ctypes.c_char_p(_send_raw(value.pointer, 'objCType')).value.decode('ascii')
        if value.objc_class.name in ('__NSCFBoolean', 'NSCFBoolean') or type_code == 'B':
            return bool(_send_raw(value.pointer, 'boolValue', restype=BOOL))
        if type_code in 'fd':
            return _send_raw(value.pointer, 'doubleValue', restype=ctypes.c_double)
        return _send_raw(value.pointer, 'longLongValue', restype=ctypes.c_longlong)
    if value.is_kind_of('NSNull'):
        return None
    if value.is_kind_of('NSData'):
        length = _send_raw(value.pointer, 'length', restype=ctypes.c_ulong)
        bytes_pointer = _send_raw(value.pointer, 'bytes')
        return ctypes.string_at(bytes_pointer, length) if length else b''
    if value.is_kind_of('NSDictionary'):
        keys = value.send('allKeys')
        result = {}
        for index in range(keys.send('count')):
            key = keys.send('objectAtIndex:', index)
            result[to_python(key)] = to_python(value.send('objectForKey:', key))
        return result
    if value.is_kind_of('NSArray'):
        return [to_python(value.send('objectAtIndex:', index)) for index in range(value.send('count'))]
    if value.is_kind_of('NSSet'):
        return set(to_python(value.send('allObjects')))
    if value.is_kind_of('NSDate'):
        return value.send('timeIntervalSince1970')
    if value.is_kind_of('NSURL'):
        return to_python(value.send('absoluteString'))
    return value


class _BlockDescriptor(ctypes.Structure):
    _fields_ = [('reserved', ctypes.c_ulong), ('size', ctypes.c_ulong), ('copy_helper', ctypes.c_void_p),
                ('dispose_helper', ctypes.c_void_p), ('signature', ctypes.c_char_p)]


class _BlockLiteral(ctypes.Structure):
    _fields_ = [('isa', ctypes.c_void_p), ('flags', ctypes.c_int), ('reserved', ctypes.c_int),
                ('invoke', ctypes.c_void_p), ('descriptor', ctypes.c_void_p), ('token', ctypes.c_void_p)]


class _BlockHeader(ctypes.Structure):
    _fields_ = [('isa', ctypes.c_void_p), ('flags', ctypes.c_int), ('reserved', ctypes.c_int),
                ('invoke', ctypes.c_void_p), ('descriptor', ctypes.c_void_p)]


_block_lock = threading.Lock()
_block_tokens = {}
_block_counter = itertools.count(1)
_COPY_HELPER = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p)
_DISPOSE_HELPER = ctypes.CFUNCTYPE(None, ctypes.c_void_p)


def _block_retain(token):
    with _block_lock:
        entry = _block_tokens.get(token)
        if entry is not None:
            entry[1] += 1


def _block_release(token):
    with _block_lock:
        entry = _block_tokens.get(token)
        if entry is None:
            return
        entry[1] -= 1
        if entry[1] <= 0:
            del _block_tokens[token]


def _block_copy(destination, source):
    _block_retain(_BlockLiteral.from_address(source).token)


def _block_dispose(source):
    _block_release(_BlockLiteral.from_address(source).token)


_copy_helper = _COPY_HELPER(_block_copy)
_dispose_helper = _DISPOSE_HELPER(_block_dispose)


class Block(object):
    def __init__(self, function, signature):
        result, arguments = enc.parse_signature(signature)
        self.function = function
        self.result = result
        self.arguments = arguments
        prototype = ctypes.CFUNCTYPE(result.ctype, ctypes.c_void_p, *[argument.ctype for argument in arguments])
        self._invoke = prototype(self._call)
        self._signature = (result.encoding + '@?' + ''.join(argument.encoding for argument in arguments)).encode('ascii')
        self._descriptor = _BlockDescriptor(0, ctypes.sizeof(_BlockLiteral), ctypes.cast(_copy_helper, ctypes.c_void_p).value,
                                            ctypes.cast(_dispose_helper, ctypes.c_void_p).value, self._signature)
        token = next(_block_counter)
        self._token = token
        with _block_lock:
            _block_tokens[token] = [self, 1]
        self._literal = _BlockLiteral(lib.load().stack_block_isa, BLOCK_HAS_COPY_DISPOSE | BLOCK_HAS_SIGNATURE, 0,
                                      ctypes.cast(self._invoke, ctypes.c_void_p).value,
                                      ctypes.addressof(self._descriptor), token)
        self._released = False

    @property
    def pointer(self):
        return ctypes.addressof(self._literal)

    def _call(self, block, *arguments):
        try:
            values = [from_objc(value, kind) for value, kind in zip(arguments, self.arguments)]
            result = self.function(*values)
            if self.result.kind == enc.KIND_VOID:
                return None
            if self.result.kind in (enc.KIND_OBJECT, enc.KIND_BLOCK, enc.KIND_CLASS):
                converted = to_objc(result, self.result, [])
                if converted:
                    _send_raw(converted, 'retain')
                    _send_raw(converted, 'autorelease')
                return converted
            return to_objc(result, self.result, [])
        except BaseException:
            _report('block callback')
            return None if self.result.kind in (enc.KIND_VOID, enc.KIND_OBJECT, enc.KIND_BLOCK, enc.KIND_CLASS,
                                                enc.KIND_POINTER, enc.KIND_STRING, enc.KIND_SELECTOR) else 0

    def release(self):
        if not self._released:
            self._released = True
            _block_release(self._token)

    def __del__(self):
        try:
            self.release()
        except Exception:
            pass


def block_signature(block):
    header = _BlockHeader.from_address(block.pointer if isinstance(block, (ObjCInstance, Block)) else block)
    if not header.flags & BLOCK_HAS_SIGNATURE:
        return None
    offset = 2 * ctypes.sizeof(ctypes.c_ulong)
    if header.flags & BLOCK_HAS_COPY_DISPOSE:
        offset += 2 * POINTER_SIZE
    raw = ctypes.c_char_p.from_address(header.descriptor + offset).value
    return raw.decode('ascii') if raw else None


def call_block(block, *arguments, signature=None):
    pointer = block.pointer if isinstance(block, (ObjCInstance, Block)) else _pointer(block)
    if not pointer:
        return None
    text = signature or block_signature(pointer)
    if text is None:
        raise ObjCError('Block signature is unknown; pass signature=')
    result, parameters = enc.parse_signature(text)
    if parameters and parameters[0].kind == enc.KIND_BLOCK and not signature:
        parameters = parameters[1:]
    elif parameters and parameters[0].kind == enc.KIND_BLOCK and len(parameters) == len(arguments) + 1:
        parameters = parameters[1:]
    header = _BlockHeader.from_address(pointer)
    prototype = ctypes.CFUNCTYPE(result.ctype, ctypes.c_void_p, *[parameter.ctype for parameter in parameters])
    keep = []
    converted = [to_objc(value, kind, keep) for value, kind in zip(arguments, parameters)]
    raw = prototype(header.invoke)(pointer, *converted)
    return from_objc(raw, result)


def _report(context):
    try:
        from onegram import sink
        sink.report_exception('objc ' + context)
    except Exception:
        import traceback
        traceback.print_exc()


_DISPATCH_FUNCTION = ctypes.CFUNCTYPE(None, ctypes.c_void_p)
_dispatch_lock = threading.Lock()
_dispatch_jobs = {}
_dispatch_counter = itertools.count(1)


def _dispatch_entry(context):
    with _dispatch_lock:
        job = _dispatch_jobs.pop(context or 0, None)
    if job is None:
        return
    function, box = job
    try:
        box.append(function())
    except BaseException as error:
        box.append(error)
        box.append(sys.exc_info())


_dispatch_trampoline = _DISPATCH_FUNCTION(_dispatch_entry)


def is_main_thread():
    return _is_main_thread()


def run_on_main_sync(function):
    if _is_main_thread():
        return function()
    token = next(_dispatch_counter)
    box = []
    with _dispatch_lock:
        _dispatch_jobs[token] = (function, box)
    lib.load().dispatch_sync_f(lib.load().main_queue, token, ctypes.cast(_dispatch_trampoline, ctypes.c_void_p).value)
    if len(box) == 3 and isinstance(box[0], BaseException):
        raise box[0].with_traceback(box[2][2])
    return box[0] if box else None


def run_on_main(function, delay=0.0):
    import _onegram
    _onegram.run_on_main(function, float(delay))


class AutoreleasePool(object):
    def __enter__(self):
        self.pool = foundation('NSAutoreleasePool').send('alloc').send('init')
        return self

    def __exit__(self, kind, value, traceback):
        pool = self.pool
        self.pool = None
        pool._consume()
        _send_raw(pool.pointer, 'drain')
        return False
