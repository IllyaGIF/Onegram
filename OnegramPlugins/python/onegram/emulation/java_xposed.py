import threading
import weakref

from onegram import jcollections, jvm, scope, xposed
from onegram.emulation import java_lang
from onegram.jvm import JavaObject, java_class


def _exc(name, message=None):
    return jcollections._exc(name, message)


class _HostRecord(object):
    def __init__(self):
        from log_utils import Logger
        self.logger = Logger('xposed')
        self.lock = threading.RLock()
        self.cleanups = []

    def add_cleanup(self, cleanup):
        with self.lock:
            self.cleanups.append(cleanup)

    def remove_cleanup(self, cleanup):
        with self.lock:
            try:
                self.cleanups.remove(cleanup)
            except ValueError:
                pass


_host_record = []
_host_record_lock = threading.Lock()


def _owner_record(callback):
    record = scope.current_plugin()
    if record is not None:
        return record
    dex = getattr(type(callback), '__dex_class__', None)
    if dex is not None:
        owner = getattr(dex.linker.loader, '_owner', None)
        if owner is not None:
            return owner
    with _host_record_lock:
        if not _host_record:
            _host_record.append(_HostRecord())
        return _host_record[0]


@java_class('de.robv.android.xposed.callbacks.XCallback')
class XCallback(JavaObject):
    PRIORITY_DEFAULT = 50
    PRIORITY_LOWEST = -10000
    PRIORITY_HIGHEST = 10000

    def __init__(self, priority=50):
        self.priority = int(priority)

    def compareTo(self, other):
        if self is other:
            return 0
        if other.priority != self.priority:
            return other.priority - self.priority
        return -1 if id(self) < id(other) else 1


@java_class('de.robv.android.xposed.XC_MethodHook')
class XC_MethodHook(XCallback):
    def __init__(self, priority=50):
        XCallback.__init__(self, priority)

    def beforeHookedMethod(self, param):
        pass

    def afterHookedMethod(self, param):
        pass

    def callBeforeHookedMethod(self, param):
        self.beforeHookedMethod(param)

    def callAfterHookedMethod(self, param):
        self.afterHookedMethod(param)


def _before(self, param):
    self.beforeHookedMethod(param)


def _after(self, param):
    self.afterHookedMethod(param)


XC_MethodHook.before_hooked_method = _before
XC_MethodHook.after_hooked_method = _after
jvm.bind(xposed.MethodHookParam, 'de.robv.android.xposed.XC_MethodHook$MethodHookParam')
jvm.bind(xposed.Unhook, 'de.robv.android.xposed.XC_MethodHook$Unhook')
XC_MethodHook.MethodHookParam = xposed.MethodHookParam
XC_MethodHook.Unhook = xposed.Unhook


@java_class('de.robv.android.xposed.XC_MethodReplacement')
class XC_MethodReplacement(XC_MethodHook):
    def __init__(self, priority=50):
        XC_MethodHook.__init__(self, priority)

    def beforeHookedMethod(self, param):
        try:
            result = self.replaceHookedMethod(param)
        except Exception as error:
            param.setThrowable(error)
        else:
            param.setResult(result)

    def afterHookedMethod(self, param):
        pass

    def replaceHookedMethod(self, param):
        raise _exc('java.lang.AbstractMethodError', 'replaceHookedMethod')

    @staticmethod
    def returnConstant(*arguments):
        priority, value = (arguments[0], arguments[1]) if len(arguments) == 2 else (50, arguments[0])
        return _ConstantReplacement(priority, value)


class _ConstantReplacement(XC_MethodReplacement):
    def __init__(self, priority, value):
        XC_MethodReplacement.__init__(self, priority)
        self._value = value

    def replaceHookedMethod(self, param):
        return self._value


class _NothingReplacement(XC_MethodReplacement):
    def replaceHookedMethod(self, param):
        return None


XC_MethodReplacement.DO_NOTHING = _NothingReplacement(XCallback.PRIORITY_HIGHEST * 2)


def _member(value):
    if not jvm.is_hookable_member(value):
        raise _exc('java.lang.IllegalArgumentException', 'Only methods and constructors can be hooked: %r' % (value,))
    return value


def _check_hookable(member):
    owner = member.getDeclaringClass()
    if owner is not None and owner.isInterface():
        raise _exc('java.lang.IllegalArgumentException', 'Cannot hook interfaces: %s' % member)
    if getattr(member, 'dex_method', None) is not None and member.dex_method.abstract:
        raise _exc('java.lang.IllegalArgumentException', 'Cannot hook abstract methods: %s' % member)


@java_class('de.robv.android.xposed.XposedBridge')
class XposedBridge(JavaObject):
    TAG = 'Xposed'
    BOOTCLASSLOADER = java_lang.BootClassLoader.getInstance()

    @staticmethod
    def hookMethod(hook_method, callback):
        member = _member(hook_method)
        if callback is None:
            raise _exc('java.lang.IllegalArgumentException', 'callback must not be null')
        _check_hookable(member)
        record = _owner_record(callback)
        return xposed.hook_method(record, member, callback, int(getattr(callback, 'priority', 50)))

    @staticmethod
    def hookAllMethods(hook_class, method_name, callback):
        result = jcollections.HashSet()
        for member in jvm.find_class(hook_class).getDeclaredMethods():
            if member.getName() == method_name:
                result.add(XposedBridge.hookMethod(member, callback))
        return result

    @staticmethod
    def hookAllConstructors(hook_class, callback):
        result = jcollections.HashSet()
        for member in jvm.find_class(hook_class).getDeclaredConstructors():
            result.add(XposedBridge.hookMethod(member, callback))
        return result

    @staticmethod
    def unhookMethod(hook_method, callback):
        for entry in tuple(getattr(hook_method, '_xposed_hooks', ())):
            if entry.handler is callback:
                xposed.Unhook(hook_method, entry, entry.record).unhook()

    @staticmethod
    def invokeOriginalMethod(method, this_object, arguments):
        member = _member(method)
        values = list(arguments) if arguments is not None else []
        if not member.static and this_object is None and not isinstance(member, jvm.Constructor):
            raise _exc('java.lang.NullPointerException', 'Receiver must not be null for %s' % member)
        try:
            return member._call_original(None if member.static else this_object, values)
        except Exception as error:
            raise jvm.InvocationTargetException(error) from error

    @staticmethod
    def log(value):
        record = scope.current_plugin()
        logger = record.logger if record is not None else _owner_record(None).logger
        if isinstance(value, BaseException):
            logger.error('%s', value, exc_info=value)
        else:
            logger.info('%s', value)

    @staticmethod
    def getXposedVersion():
        return 93

    @staticmethod
    def deoptimizeMethod(method):
        return None


@java_class('de.robv.android.xposed.XposedHelpers$ClassNotFoundError')
class ClassNotFoundError(jvm.require_class('java.lang.Error')._python_class):
    pass


@java_class('de.robv.android.xposed.XposedHelpers$InvocationTargetError')
class InvocationTargetError(jvm.require_class('java.lang.Error')._python_class):
    pass


_PRIMITIVE_NAMES = {'int', 'long', 'short', 'byte', 'char', 'boolean', 'float', 'double', 'void'}


def _class_loader(loader):
    if loader is None:
        return java_lang.BootClassLoader.getInstance()
    return loader


def _find_class(name, loader):
    if name in _PRIMITIVE_NAMES:
        return jvm.find_class(name)
    if name.endswith('[]'):
        return jvm.array_type(_find_class(name[:-2], loader)).__javaclass__
    try:
        if name.startswith('['):
            return java_lang.Class.forName(name, False, _class_loader(loader))
        return _class_loader(loader).loadClass(name)
    except jvm.ClassNotFoundException as error:
        failure = ClassNotFoundError(str(error))
        failure.__cause__ = error
        raise failure from error


def _parameter_classes(types_, loader):
    result = []
    for item in types_:
        if item is None:
            raise ClassNotFoundError('parameter type must not be null')
        if isinstance(item, jvm.JavaClass):
            result.append(item)
        elif isinstance(item, str):
            result.append(_find_class(item, loader))
        else:
            java = jvm.find_class(item)
            if java is None:
                raise _exc('java.lang.IllegalArgumentException', 'parameter type must either be specified as Class or String: %r' % (item,))
            result.append(java)
    return result


def _split_callback(values):
    values = list(values)
    if not values or not isinstance(values[-1], XC_MethodHook):
        raise _exc('java.lang.IllegalArgumentException', 'no callback defined')
    return values[:-1], values[-1]


def _class_arg(clazz, loader=None):
    if isinstance(clazz, str):
        return _find_class(clazz, loader)
    return jvm.find_class(clazz)


def _signature(clazz, name, parameter_types):
    return '%s#%s(%s)#exact' % (clazz.getName(), name, ','.join(item.getName() for item in parameter_types))


def _no_such_method(text):
    return _exc('java.lang.NoSuchMethodError', text)


def _no_such_field(text):
    return _exc('java.lang.NoSuchFieldError', text)


def _value_class(value):
    from onegram.dex import runtime
    return runtime.class_of(value)


def _assignable(parameter, argument):
    if argument is None:
        return not parameter.isPrimitive()
    if parameter.isPrimitive():
        boxes = {'int': 'java.lang.Integer', 'long': 'java.lang.Long', 'short': 'java.lang.Short', 'byte': 'java.lang.Byte',
                 'char': 'java.lang.Character', 'boolean': 'java.lang.Boolean', 'float': 'java.lang.Float', 'double': 'java.lang.Double'}
        widening = {'int': ('java.lang.Byte', 'java.lang.Short', 'java.lang.Character'),
                    'long': ('java.lang.Byte', 'java.lang.Short', 'java.lang.Character', 'java.lang.Integer'),
                    'float': ('java.lang.Byte', 'java.lang.Short', 'java.lang.Character', 'java.lang.Integer', 'java.lang.Long'),
                    'double': ('java.lang.Byte', 'java.lang.Short', 'java.lang.Character', 'java.lang.Integer', 'java.lang.Long', 'java.lang.Float'),
                    'short': ('java.lang.Byte',)}
        name = argument.getName()
        return name == boxes[parameter.getName()] or name == parameter.getName() or name in widening.get(parameter.getName(), ())
    return parameter.isAssignableFrom(argument)


def _distance(parameter, argument):
    if argument is None:
        return 1
    if parameter.getName() == argument.getName():
        return 0
    if parameter.isPrimitive():
        return 1
    distance = 1
    current = argument.getSuperclass()
    while current is not None:
        if current.getName() == parameter.getName():
            return distance
        distance += 1
        current = current.getSuperclass()
    return distance + 1 if not parameter.getName() == 'java.lang.Object' else distance


def _best(candidates, argument_classes):
    matching = []
    for candidate in candidates:
        parameters = candidate.getParameterTypes()
        if len(parameters) != len(argument_classes):
            continue
        if all(_assignable(parameter, argument) for parameter, argument in zip(parameters, argument_classes)):
            matching.append((sum(_distance(parameter, argument) for parameter, argument in zip(parameters, argument_classes)), candidate))
    if not matching:
        return None
    matching.sort(key=lambda item: item[0])
    return matching[0][1]


def _hierarchy(clazz):
    current = clazz
    while current is not None:
        yield current
        current = current.getSuperclass()


_additional = weakref.WeakKeyDictionary()
_additional_strong = {}
_additional_lock = threading.Lock()


def _additional_map(owner, create):
    with _additional_lock:
        try:
            table = _additional.get(owner)
        except TypeError:
            entry = _additional_strong.get(id(owner))
            if entry is None:
                if not create:
                    return None
                entry = (owner, {})
                _additional_strong[id(owner)] = entry
            return entry[1]
        if table is None and create:
            table = {}
            _additional[owner] = table
        return table


@java_class('de.robv.android.xposed.XposedHelpers')
class XposedHelpers(JavaObject):
    @staticmethod
    def findClass(class_name, class_loader):
        return _find_class(str(class_name), class_loader)

    @staticmethod
    def findClassIfExists(class_name, class_loader):
        try:
            return _find_class(str(class_name), class_loader)
        except ClassNotFoundError:
            return None

    @staticmethod
    def findField(clazz, field_name):
        clazz = jvm.find_class(clazz)
        if type(clazz) is jvm.JavaClass:
            try:
                field = clazz.getDeclaredField(field_name)
            except jvm.NoSuchFieldException as error:
                raise _no_such_field(clazz.getName() + '#' + field_name) from error
            field.setAccessible(True)
            return field
        for current in _hierarchy(clazz):
            fields = current._python_class.__dict__.get('__java_fields__', {}) if current._python_class is not None else {}
            if field_name in fields:
                field = fields[field_name]
                field.setAccessible(True)
                return field
        try:
            field = clazz.getDeclaredField(field_name)
        except jvm.NoSuchFieldException as error:
            raise _no_such_field(clazz.getName() + '#' + field_name) from error
        field.setAccessible(True)
        return field

    @staticmethod
    def findFieldIfExists(clazz, field_name):
        try:
            return XposedHelpers.findField(clazz, field_name)
        except Exception:
            return None

    @staticmethod
    def findFirstFieldByExactType(clazz, field_type):
        clazz = jvm.find_class(clazz)
        for current in _hierarchy(clazz):
            for field in current.getDeclaredFields():
                if field.getType() == field_type:
                    field.setAccessible(True)
                    return field
        raise _no_such_field('Field of type %s in class %s' % (field_type.getName(), clazz.getName()))

    @staticmethod
    def findMethodExact(clazz, method_name, *parameter_types):
        if isinstance(clazz, str):
            loader = parameter_types[0]
            clazz = _find_class(clazz, loader)
            parameter_types = parameter_types[1:]
        clazz = jvm.find_class(clazz)
        parameters = _parameter_classes(parameter_types, clazz.getClassLoader())
        if type(clazz) is jvm.JavaClass:
            try:
                member = clazz.getDeclaredMethod(method_name, *parameters)
            except jvm.NoSuchMethodException as error:
                raise _no_such_method(_signature(clazz, method_name, parameters)) from error
            member.setAccessible(True)
            return member
        names = tuple(item.getName() for item in parameters)
        for member in clazz.getDeclaredMethods():
            if member.getName() == method_name and tuple(item.getName() for item in member.getParameterTypes()) == names:
                member.setAccessible(True)
                return member
        raise _no_such_method(_signature(clazz, method_name, parameters))

    @staticmethod
    def findMethodExactIfExists(clazz, method_name, *parameter_types):
        try:
            return XposedHelpers.findMethodExact(clazz, method_name, *parameter_types)
        except Exception:
            return None

    @staticmethod
    def findMethodsByExactParameters(clazz, return_type, *parameter_types):
        clazz = jvm.find_class(clazz)
        parameters = _parameter_classes(parameter_types, clazz.getClassLoader())
        names = tuple(item.getName() for item in parameters)
        result = []
        for member in clazz.getDeclaredMethods():
            if return_type is not None and member.getReturnType() != return_type:
                continue
            if tuple(item.getName() for item in member.getParameterTypes()) == names:
                member.setAccessible(True)
                result.append(member)
        return jvm.array_type('java.lang.reflect.Method')(result)

    @staticmethod
    def findMethodBestMatch(clazz, method_name, *arguments):
        clazz = jvm.find_class(clazz)
        if len(arguments) == 1 and isinstance(arguments[0], (list, tuple)) and all(isinstance(item, jvm.JavaClass) or item is None for item in arguments[0]):
            classes = list(arguments[0])
        elif all(isinstance(item, jvm.JavaClass) for item in arguments) and arguments:
            classes = list(arguments)
        else:
            classes = [None if item is None else _value_class(item) for item in arguments]
        for current in _hierarchy(clazz):
            candidates = (current._method_groups(True).get(method_name, ()) if type(current) is jvm.JavaClass
                          else (member for member in current.getDeclaredMethods() if member.getName() == method_name))
            best = _best(candidates, classes)
            if best is not None:
                best.setAccessible(True)
                return best
        raise _no_such_method('%s#%s(%s)#bestmatch' % (clazz.getName(), method_name, ','.join(item.getName() if item else 'null' for item in classes)))

    @staticmethod
    def findConstructorExact(clazz, *parameter_types):
        if isinstance(clazz, str):
            loader = parameter_types[0]
            clazz = _find_class(clazz, loader)
            parameter_types = parameter_types[1:]
        clazz = jvm.find_class(clazz)
        parameters = _parameter_classes(parameter_types, clazz.getClassLoader())
        names = tuple(item.getName() for item in parameters)
        for member in clazz.getDeclaredConstructors():
            if tuple(item.getName() for item in member.getParameterTypes()) == names:
                member.setAccessible(True)
                return member
        raise _no_such_method(_signature(clazz, '<init>', parameters))

    @staticmethod
    def findConstructorExactIfExists(clazz, *parameter_types):
        try:
            return XposedHelpers.findConstructorExact(clazz, *parameter_types)
        except Exception:
            return None

    @staticmethod
    def findConstructorBestMatch(clazz, *arguments):
        clazz = jvm.find_class(clazz)
        if arguments and all(isinstance(item, jvm.JavaClass) for item in arguments):
            classes = list(arguments)
        else:
            classes = [None if item is None else _value_class(item) for item in arguments]
        best = _best(clazz.getDeclaredConstructors(), classes)
        if best is None:
            raise _no_such_method('%s#<init>(%s)#bestmatch' % (clazz.getName(), ','.join(item.getName() if item else 'null' for item in classes)))
        best.setAccessible(True)
        return best

    @staticmethod
    def findAndHookMethod(clazz, *arguments):
        if isinstance(clazz, str):
            loader, method_name = arguments[0], arguments[1]
            rest = arguments[2:]
            clazz = _find_class(clazz, loader)
        else:
            method_name = arguments[0]
            rest = arguments[1:]
        parameter_types, callback = _split_callback(rest)
        member = XposedHelpers.findMethodExact(clazz, method_name, *parameter_types)
        return XposedBridge.hookMethod(member, callback)

    @staticmethod
    def findAndHookConstructor(clazz, *arguments):
        if isinstance(clazz, str):
            loader = arguments[0]
            rest = arguments[1:]
            clazz = _find_class(clazz, loader)
        else:
            rest = arguments
        parameter_types, callback = _split_callback(rest)
        member = XposedHelpers.findConstructorExact(clazz, *parameter_types)
        return XposedBridge.hookMethod(member, callback)

    @staticmethod
    def getObjectField(target, field_name):
        if target is None:
            raise _exc('java.lang.NullPointerException', 'target must not be null')
        return XposedHelpers.findField(_value_class(target), field_name).get(target)

    @staticmethod
    def setObjectField(target, field_name, value):
        if target is None:
            raise _exc('java.lang.NullPointerException', 'target must not be null')
        XposedHelpers.findField(_value_class(target), field_name).set(target, value)

    @staticmethod
    def getStaticObjectField(clazz, field_name):
        return XposedHelpers.findField(clazz, field_name).get(None)

    @staticmethod
    def setStaticObjectField(clazz, field_name, value):
        XposedHelpers.findField(clazz, field_name).set(None, value)

    @staticmethod
    def getSurroundingThis(target):
        return XposedHelpers.getObjectField(target, 'this$0')

    @staticmethod
    def callMethod(target, method_name, *arguments):
        if target is None:
            raise _exc('java.lang.NullPointerException', 'target must not be null')
        arguments = _call_arguments(arguments)
        member = XposedHelpers.findMethodBestMatch(_value_class(target), method_name, *arguments)
        return _invoke(member, target, arguments)

    @staticmethod
    def callStaticMethod(clazz, method_name, *arguments):
        arguments = _call_arguments(arguments)
        member = XposedHelpers.findMethodBestMatch(clazz, method_name, *arguments)
        return _invoke(member, None, arguments)

    @staticmethod
    def newInstance(clazz, *arguments):
        arguments = _call_arguments(arguments)
        member = XposedHelpers.findConstructorBestMatch(clazz, *arguments)
        try:
            return member.newInstance(*arguments)
        except jvm.InvocationTargetException as error:
            failure = InvocationTargetError(str(error.getCause()))
            failure.__cause__ = error.getCause()
            raise failure from error

    @staticmethod
    def setAdditionalInstanceField(target, key, value):
        if target is None:
            raise _exc('java.lang.NullPointerException', 'object must not be null')
        table = _additional_map(target, True)
        previous = table.get(key)
        table[key] = value
        return previous

    @staticmethod
    def getAdditionalInstanceField(target, key):
        if target is None:
            raise _exc('java.lang.NullPointerException', 'object must not be null')
        table = _additional_map(target, False)
        return table.get(key) if table else None

    @staticmethod
    def removeAdditionalInstanceField(target, key):
        if target is None:
            raise _exc('java.lang.NullPointerException', 'object must not be null')
        table = _additional_map(target, False)
        return table.pop(key, None) if table else None

    @staticmethod
    def setAdditionalStaticField(clazz, key, value):
        return XposedHelpers.setAdditionalInstanceField(jvm.find_class(clazz), key, value)

    @staticmethod
    def getAdditionalStaticField(clazz, key):
        return XposedHelpers.getAdditionalInstanceField(jvm.find_class(clazz), key)

    @staticmethod
    def removeAdditionalStaticField(clazz, key):
        return XposedHelpers.removeAdditionalInstanceField(jvm.find_class(clazz), key)

    @staticmethod
    def getParameterTypes(*arguments):
        return jvm.array_type('java.lang.Class')([None if item is None else _value_class(item) for item in _call_arguments(arguments)])

    @staticmethod
    def getClassesAsArray(*classes):
        return jvm.array_type('java.lang.Class')(list(classes))


def _call_arguments(arguments):
    if len(arguments) == 1 and isinstance(arguments[0], list) and hasattr(type(arguments[0]), '__javaclass__') and \
            not arguments[0].__javaclass__.getComponentType().isPrimitive():
        return list(arguments[0])
    return list(arguments)


def _invoke(member, target, arguments):
    try:
        return member.invoke(target, *arguments)
    except jvm.InvocationTargetException as error:
        failure = InvocationTargetError(str(error.getCause()))
        failure.__cause__ = error.getCause()
        raise failure from error


for _kind in ('Int', 'Long', 'Boolean', 'Float', 'Double', 'Short', 'Byte', 'Char'):
    setattr(XposedHelpers, 'get%sField' % _kind, staticmethod(XposedHelpers.getObjectField))
    setattr(XposedHelpers, 'set%sField' % _kind, staticmethod(XposedHelpers.setObjectField))
    setattr(XposedHelpers, 'getStatic%sField' % _kind, staticmethod(XposedHelpers.getStaticObjectField))
    setattr(XposedHelpers, 'setStatic%sField' % _kind, staticmethod(XposedHelpers.setStaticObjectField))
