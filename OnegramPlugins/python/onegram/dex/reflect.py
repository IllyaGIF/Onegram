from onegram import jvm
from onegram.dex import format as dexformat

RUNTIME_VISIBILITY = 1
_SYSTEM_PREFIX = 'Ldalvik/annotation/'


def _exc(name, message=None):
    from onegram import jcollections
    return jcollections._exc(name, message)


class AnnotationInstance(object):
    def __init__(self, annotation_class, values):
        self._annotation_class = annotation_class
        self._values = values

    def annotationType(self):
        return self._annotation_class

    def getClass(self):
        return self.__class__.__javaclass__

    def equals(self, other):
        return isinstance(other, AnnotationInstance) and other._annotation_class == self._annotation_class and _values_equal(other._values, self._values)

    def hashCode(self):
        from onegram import jcollections
        total = 0
        for key, value in self._values.items():
            total += (127 * jcollections.jhash(key)) ^ _value_hash(value)
        total &= 0xffffffff
        return total - (1 << 32) if total & 0x80000000 else total

    def toString(self):
        items = ', '.join('%s=%s' % (key, _value_text(value)) for key, value in self._values.items())
        return '@%s(%s)' % (self._annotation_class.getName(), items)

    __repr__ = toString

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


def _values_equal(left, right):
    from onegram import jcollections
    if left.keys() != right.keys():
        return False
    for key in left:
        a, b = left[key], right[key]
        if isinstance(a, list) and isinstance(b, list):
            if len(a) != len(b) or not all(jcollections.jequals(x, y) for x, y in zip(a, b)):
                return False
        elif not jcollections.jequals(a, b):
            return False
    return True


def _value_hash(value):
    from onegram import jcollections
    if isinstance(value, list):
        result = 1
        for item in value:
            result = (31 * result + jcollections.jhash(item)) & 0xffffffff
        return result
    return jcollections.jhash(value)


def _value_text(value):
    from onegram.emulation.java_lang_core import value_string
    if isinstance(value, list):
        return '{' + ', '.join(_value_text(item) for item in value) + '}'
    if isinstance(value, str):
        return '"%s"' % value
    return value_string(value)


_annotation_types = {}


def _annotation_python(annotation_class):
    cached = _annotation_types.get(id(annotation_class))
    if cached is not None and cached[0] is annotation_class:
        return cached[1]
    bases = (AnnotationInstance,)
    python = annotation_class._python_class
    if python is not None:
        bases = (AnnotationInstance, python)
    names = set()
    dex = getattr(python, '__dex_class__', None) if python is not None else None
    if dex is not None:
        names = {method.name for method in dex.methods.values() if not method.static and method.name.isidentifier()}
    namespace = {'__module__': 'dex'}
    for name in names:
        namespace[name] = _element_accessor(name)
    namespace['annotationType'] = AnnotationInstance.annotationType
    namespace['equals'] = AnnotationInstance.equals
    namespace['hashCode'] = AnnotationInstance.hashCode
    namespace['toString'] = AnnotationInstance.toString
    generated = type('$Proxy_' + annotation_class.getSimpleName(), bases, namespace)
    java = jvm.JavaClass('$Proxy_' + annotation_class.getName(), generated, False)
    generated.__javaclass__ = java
    _annotation_types[id(annotation_class)] = (annotation_class, generated)
    return generated


def _element_accessor(name):
    def element(self):
        if name not in self._values:
            raise _exc('java.lang.annotation.IncompleteAnnotationException', '%s missing element %s' % (self._annotation_class.getName(), name))
        value = self._values[name]
        return value.clone() if hasattr(value, 'clone') and isinstance(value, list) else value
    element.__name__ = name
    return element


def _element_types(annotation_class):
    python = annotation_class._python_class
    dex = getattr(python, '__dex_class__', None) if python is not None else None
    if dex is None:
        return {}
    return {method.name: method.proto.return_type for method in dex.methods.values() if not method.static}


def _defaults(linker, annotation_class, types_):
    dex = getattr(annotation_class._python_class, '__dex_class__', None) if annotation_class._python_class is not None else None
    if dex is None:
        return {}
    annotations = dex.class_annotations().get('Ldalvik/annotation/AnnotationDefault;')
    if annotations is None:
        return {}
    nested = annotations[1].elements.get('value')
    if nested is None or nested.kind != dexformat.VALUE_ANNOTATION:
        return {}
    return {key: decode(linker, value, types_.get(key)) for key, value in nested.value.elements.items()}


def decode(linker, value, descriptor=None):
    if value is None:
        return None
    kind = value.kind
    if kind == dexformat.VALUE_ANNOTATION:
        return instantiate(linker, value.value)
    if kind == dexformat.VALUE_ARRAY:
        component = descriptor[1:] if descriptor is not None and descriptor.startswith('[') else None
        items = [decode(linker, item, component) for item in value.value]
        if component is None:
            return jvm.array_type('java.lang.Object')(items)
        return linker.array(component)(items)
    if kind == dexformat.VALUE_METHOD:
        return linker.method_member(value.value)
    if kind == dexformat.VALUE_FIELD:
        return linker.field_member(value.value)
    return linker.constant_value(value, descriptor or 'Ljava/lang/Object;')


def instantiate(linker, encoded):
    annotation_class = linker.resolve(encoded.type)
    types_ = _element_types(annotation_class)
    values = _defaults(linker, annotation_class, types_)
    for key, value in encoded.elements.items():
        values[key] = decode(linker, value, types_.get(key))
    return _annotation_python(annotation_class)(annotation_class, values)


def runtime_annotations(linker, annotation_set):
    result = []
    for descriptor, (visibility, encoded) in annotation_set.items():
        if visibility != RUNTIME_VISIBILITY or descriptor.startswith(_SYSTEM_PREFIX):
            continue
        try:
            result.append(instantiate(linker, encoded))
        except Exception as error:
            if isinstance(error, jvm.JavaException) and type(error).__name__ in ('NoClassDefFoundError', 'ClassNotFoundException'):
                continue
            raise
    return result


def system_annotation(annotation_set, name):
    entry = annotation_set.get('Ldalvik/annotation/%s;' % name)
    return entry[1] if entry is not None else None


class DexJavaClass(jvm.JavaClass):
    def __init__(self, dex_class):
        jvm.JavaClass.__init__(self, dex_class.name, dex_class.python, dex_class.interface)
        self._dex_class = dex_class
        self._loader = dex_class.linker.loader

    def getSuperclass(self):
        if self._dex_class.interface:
            return None
        return self._dex_class.superclass

    def getGenericSuperclass(self):
        return self.getSuperclass()

    def getInterfaces(self):
        return jvm.array_type('java.lang.Class')(list(self._dex_class.interfaces))

    getGenericInterfaces = getInterfaces

    def isInstance(self, value):
        from onegram.dex import runtime
        return runtime.is_instance(value, self)

    def isAssignableFrom(self, other):
        other = other if isinstance(other, jvm.JavaClass) else jvm.find_class(other)
        if other is None:
            raise _exc('java.lang.NullPointerException')
        source = getattr(other, '_dex_class', None) if isinstance(other, DexJavaClass) else None
        return source is not None and source.is_subtype_of(self._dex_class)

    def getModifiers(self):
        inner = system_annotation(self._dex_class.class_annotations(), 'InnerClass')
        if inner is not None:
            flags = inner.elements.get('accessFlags')
            if flags is not None:
                return flags.value & 0xffff
        return self._dex_class.access & 0xffff & ~dexformat.ACC_SYNCHRONIZED

    def isEnum(self):
        return bool(self._dex_class.access & dexformat.ACC_ENUM) and self._dex_class.superclass is not None and \
            self._dex_class.superclass.getName() == 'java.lang.Enum'

    def isAnnotation(self):
        return bool(self._dex_class.access & dexformat.ACC_ANNOTATION)

    def isSynthetic(self):
        return bool(self._dex_class.access & dexformat.ACC_SYNTHETIC)

    def isArray(self):
        return False

    def isPrimitive(self):
        return False

    def getEnumConstants(self):
        if not self.isEnum():
            return None
        dex = self._dex_class
        dex.ensure_initialized()
        values = [field.reflect.get(None) for field in dex.fields.values() if field.static and field.access & dexformat.ACC_ENUM]
        return jvm.array_type(self)(values)

    def _inner(self):
        return system_annotation(self._dex_class.class_annotations(), 'InnerClass')

    def getSimpleName(self):
        inner = self._inner()
        if inner is not None:
            name = inner.elements.get('name')
            return '' if name is None else name.value
        return self._name.rsplit('.', 1)[-1]

    def getCanonicalName(self):
        inner = self._inner()
        if inner is None:
            return self._name
        enclosing = self.getEnclosingClass()
        if self.isAnonymousClass() or self.isLocalClass() or enclosing is None:
            return None
        outer = enclosing.getCanonicalName()
        return None if outer is None else outer + '.' + self.getSimpleName()

    def getEnclosingClass(self):
        annotations = self._dex_class.class_annotations()
        enclosing = system_annotation(annotations, 'EnclosingClass')
        if enclosing is not None:
            return self._dex_class.linker.resolve(enclosing.elements['value'].value)
        method = system_annotation(annotations, 'EnclosingMethod')
        if method is not None:
            return self._dex_class.linker.resolve(method.elements['value'].value.class_type)
        return None

    def getDeclaringClass(self):
        if self.isAnonymousClass() or self.isLocalClass():
            return None
        enclosing = system_annotation(self._dex_class.class_annotations(), 'EnclosingClass')
        if enclosing is None:
            return None
        return self._dex_class.linker.resolve(enclosing.elements['value'].value)

    def getEnclosingMethod(self):
        method = system_annotation(self._dex_class.class_annotations(), 'EnclosingMethod')
        if method is None or method.elements['value'].value.name == '<init>':
            return None
        return self._dex_class.linker.method_member(method.elements['value'].value)

    def getEnclosingConstructor(self):
        method = system_annotation(self._dex_class.class_annotations(), 'EnclosingMethod')
        if method is None or method.elements['value'].value.name != '<init>':
            return None
        return self._dex_class.linker.method_member(method.elements['value'].value)

    def isAnonymousClass(self):
        inner = self._inner()
        return inner is not None and inner.elements.get('name') is None

    def isLocalClass(self):
        annotations = self._dex_class.class_annotations()
        return system_annotation(annotations, 'EnclosingMethod') is not None and not self.isAnonymousClass()

    def isMemberClass(self):
        return system_annotation(self._dex_class.class_annotations(), 'EnclosingClass') is not None and not self.isAnonymousClass()

    def getDeclaredClasses(self):
        member = system_annotation(self._dex_class.class_annotations(), 'MemberClasses')
        if member is None:
            return jvm.array_type('java.lang.Class')([])
        return jvm.array_type('java.lang.Class')([self._dex_class.linker.resolve(item.value) for item in member.elements['value'].value])

    def getClasses(self):
        return jvm.array_type('java.lang.Class')([item for item in self.getDeclaredClasses() if item.getModifiers() & dexformat.ACC_PUBLIC])

    def getDeclaredFields(self):
        return jvm.array_type('java.lang.reflect.Field')([field.reflect for field in self._dex_class.fields.values()])

    def getDeclaredField(self, name):
        for field in self._dex_class.fields.values():
            if field.name == name:
                return field.reflect
        raise jvm.NoSuchFieldException(name)

    def getField(self, name):
        current = self
        while current is not None:
            if isinstance(current, DexJavaClass):
                for field in current._dex_class.fields.values():
                    if field.name == name and field.access & dexformat.ACC_PUBLIC:
                        return field.reflect
                for interface in current._dex_class.interfaces:
                    try:
                        return interface.getField(name)
                    except jvm.NoSuchFieldException:
                        pass
                current = current.getSuperclass()
            else:
                return current.getField(name)
        raise jvm.NoSuchFieldException(name)

    def getFields(self):
        result = []
        seen = set()
        current = self
        while current is not None:
            fields = current.getDeclaredFields() if isinstance(current, DexJavaClass) else current.getFields()
            for field in fields:
                if field.name not in seen and (not isinstance(current, DexJavaClass) or field.getModifiers() & dexformat.ACC_PUBLIC):
                    seen.add(field.name)
                    result.append(field)
            if not isinstance(current, DexJavaClass):
                break
            current = current.getSuperclass()
        return jvm.array_type('java.lang.reflect.Field')(result)

    def getDeclaredMethods(self):
        return jvm.array_type('java.lang.reflect.Method')(list(self._python_class.__java_methods__))

    def getDeclaredMethod(self, name, *parameter_types):
        return self._exact(list(self._python_class.__java_methods__), name, parameter_types)

    def _exact(self, members, name, parameter_types):
        if len(parameter_types) == 1 and isinstance(parameter_types[0], (list, tuple)):
            parameter_types = tuple(parameter_types[0])
        names = tuple(jvm.find_class(item).getName() if not isinstance(item, jvm.JavaClass) else item.getName() for item in parameter_types)
        matches = [member for member in members if member.getName() == name and tuple(member.parameter_types) == names]
        if not matches:
            raise jvm.NoSuchMethodException('%s.%s [%s]' % (self._name, name, ', '.join('class ' + item for item in names)))
        return min(matches, key=lambda member: member.dex_method.access & dexformat.ACC_BRIDGE if hasattr(member, 'dex_method') else 0)

    def getMethods(self):
        result = []
        seen = set()
        pending = [self]
        while pending:
            current = pending.pop(0)
            if current is None:
                continue
            if isinstance(current, DexJavaClass):
                for member in current._python_class.__java_methods__:
                    key = (member.name, member.parameter_types)
                    if member.modifiers & dexformat.ACC_PUBLIC and key not in seen:
                        seen.add(key)
                        result.append(member)
                pending.append(current.getSuperclass())
                pending.extend(current.getInterfaces())
            else:
                for member in current.getMethods():
                    key = (member.name, member.parameter_types)
                    if key not in seen:
                        seen.add(key)
                        result.append(member)
        return jvm.array_type('java.lang.reflect.Method')(result)

    def getMethod(self, name, *parameter_types):
        return self._exact(list(self.getMethods()), name, parameter_types)

    def getDeclaredConstructors(self):
        return jvm.array_type('java.lang.reflect.Constructor')(list(self._python_class.__java_constructors__))

    def getConstructors(self):
        return jvm.array_type('java.lang.reflect.Constructor')([item for item in self._python_class.__java_constructors__ if item.modifiers & dexformat.ACC_PUBLIC])

    def getDeclaredConstructor(self, *parameter_types):
        return self._exact(list(self._python_class.__java_constructors__), '<init>', parameter_types)

    def getConstructor(self, *parameter_types):
        return self._exact(list(self.getConstructors()), '<init>', parameter_types)

    def newInstance(self):
        try:
            constructor = self.getDeclaredConstructor()
        except jvm.NoSuchMethodException as error:
            failure = _exc('java.lang.InstantiationException', self._name)
            failure.__cause__ = error
            raise failure from error
        try:
            return constructor.newInstance()
        except jvm.InvocationTargetException as error:
            raise error.getCause() from error

    def getAnnotations(self):
        result = []
        seen = set()
        current = self
        while isinstance(current, DexJavaClass):
            for annotation in runtime_annotations(current._dex_class.linker, current._dex_class.class_annotations()):
                name = annotation.annotationType().getName()
                if name not in seen and (current is self or _inherited(annotation.annotationType())):
                    seen.add(name)
                    result.append(annotation)
            current = current.getSuperclass()
        return jvm.array_type('java.lang.annotation.Annotation')(result)

    def getDeclaredAnnotations(self):
        return jvm.array_type('java.lang.annotation.Annotation')(runtime_annotations(self._dex_class.linker, self._dex_class.class_annotations()))

    def getAnnotation(self, annotation_class):
        for annotation in self.getAnnotations():
            if annotation.annotationType() == annotation_class:
                return annotation
        return None

    def getDeclaredAnnotation(self, annotation_class):
        for annotation in self.getDeclaredAnnotations():
            if annotation.annotationType() == annotation_class:
                return annotation
        return None

    def isAnnotationPresent(self, annotation_class):
        return self.getAnnotation(annotation_class) is not None

    def getAnnotationsByType(self, annotation_class):
        return jvm.array_type('java.lang.annotation.Annotation')([item for item in self.getAnnotations() if item.annotationType() == annotation_class])

    def getPackage(self):
        return self._name.rsplit('.', 1)[0] if '.' in self._name else ''

    def getPackageName(self):
        return self.getPackage()

    def desiredAssertionStatus(self):
        return False

    def getTypeParameters(self):
        return jvm.array_type('java.lang.Object')([])


def _inherited(annotation_class):
    dex = getattr(annotation_class._python_class, '__dex_class__', None) if annotation_class._python_class is not None else None
    if dex is None:
        return False
    return 'Ljava/lang/annotation/Inherited;' in dex.class_annotations()


def member_annotations(member, kind, index):
    dex = member.dex_method.owner if kind == 'methods' else member.dex_field.owner
    annotations = dex.member_annotations(kind, index)
    return runtime_annotations(dex.linker, annotations)
