import random as _random
import threading

from onegram import jcollections, jstreams, jvm
from onegram.emulation import java_util_defaults as defaults
from onegram.jcollections import _call, _exc, comparator_function, comparator_key, jequals, jhash, jstr
from onegram.jvm import JavaObject, java_class


def _java_exception(name, base_name):
    base = jvm.require_class(base_name)._python_class
    return jvm.register(type(name.rsplit('.', 1)[-1], (base,), {'java_name': name, '__module__': __name__}), name)


NoSuchElementException = _java_exception('java.util.NoSuchElementException', 'java.lang.RuntimeException')
ConcurrentModificationException = _java_exception('java.util.ConcurrentModificationException', 'java.lang.RuntimeException')
EmptyStackException = _java_exception('java.util.EmptyStackException', 'java.lang.RuntimeException')
InputMismatchException = _java_exception('java.util.InputMismatchException', 'java.util.NoSuchElementException')


def _interface(name, check, defaults=None, kind=None):
    namespace = {'__module__': __name__, '__java_isinstance__': staticmethod(check)}
    bases = (JavaObject,) if defaults is None else (defaults, JavaObject)
    cls = jvm.register(type(name.rsplit('.', 1)[-1].rsplit('$', 1)[-1], bases, namespace), name, True)
    if kind is not None:
        jcollections.bind_interface(kind, cls)
    return cls


Iterable = jvm.find_class('java.lang.Iterable')._python_class
Collection = _interface('java.util.Collection', jcollections.is_collection, defaults.CollectionDefaults, 'collection')
SequencedCollection = _interface('java.util.SequencedCollection', lambda value: jcollections.is_list(value) or isinstance(value, (jcollections.LinkedHashSet, jcollections.TreeSet, jcollections.ArrayDeque)),
                                 defaults.CollectionDefaults, 'collection')
List = _interface('java.util.List', jcollections.is_list, defaults.ListDefaults, 'list')
RandomAccess = _interface('java.util.RandomAccess', lambda value: isinstance(value, (list, jcollections._FixedSizeList)))
Set = _interface('java.util.Set', jcollections.is_set, defaults.SetDefaults, 'set')
SortedSet = _interface('java.util.SortedSet', lambda value: isinstance(value, jcollections.TreeSet), defaults.SetDefaults, 'set')
NavigableSet = _interface('java.util.NavigableSet', lambda value: isinstance(value, jcollections.TreeSet), defaults.SetDefaults, 'set')
Queue = _interface('java.util.Queue', lambda value: isinstance(value, (jcollections.LinkedList, jcollections.ArrayDeque, jcollections.PriorityQueue)),
                   defaults.QueueDefaults, 'collection')
Deque = _interface('java.util.Deque', lambda value: isinstance(value, (jcollections.LinkedList, jcollections.ArrayDeque)), defaults.DequeDefaults, 'collection')
Map = _interface('java.util.Map', jcollections.is_map, defaults.MapDefaults, 'map')
SortedMap = _interface('java.util.SortedMap', lambda value: isinstance(value, (jcollections.TreeMap, jcollections._SubMapView)), defaults.MapDefaults, 'map')
NavigableMap = _interface('java.util.NavigableMap', lambda value: isinstance(value, (jcollections.TreeMap, jcollections._SubMapView)), defaults.MapDefaults, 'map')
SequencedMap = _interface('java.util.SequencedMap', lambda value: isinstance(value, (jcollections.LinkedHashMap, jcollections.TreeMap)), defaults.MapDefaults, 'map')
Iterator = _interface('java.util.Iterator', lambda value: hasattr(value, 'hasNext') and hasattr(value, 'next'), defaults.IteratorDefaults)
ListIterator = _interface('java.util.ListIterator', lambda value: isinstance(value, jcollections._ListIterator), defaults.IteratorDefaults)
Enumeration = _interface('java.util.Enumeration', lambda value: hasattr(value, 'hasMoreElements') and hasattr(value, 'nextElement'), defaults.EnumerationDefaults)
Map.Entry = _interface('java.util.Map$Entry', lambda value: isinstance(value, jcollections.ENTRY_TYPES), defaults.EntryDefaults, 'entry')


def _map_of(*items):
    result = jcollections.LinkedHashMap()
    for index in range(0, len(items) - 1, 2):
        if result.containsKey(items[index]):
            raise _exc('java.lang.IllegalArgumentException', 'duplicate key: ' + jstr(items[index]))
        result.put(items[index], items[index + 1])
    return jcollections.UnmodifiableMap(result)


def _map_of_entries(*entries):
    result = jcollections.LinkedHashMap()
    for entry in entries:
        result.put(entry.getKey(), entry.getValue())
    return jcollections.UnmodifiableMap(result)


Map.of = staticmethod(_map_of)
Map.ofEntries = staticmethod(_map_of_entries)
Map.entry = staticmethod(lambda key, value: jvm.require_class('java.util.KeyValueHolder')._python_class(key, value))
Map.copyOf = staticmethod(lambda source: jcollections.UnmodifiableMap(jcollections.LinkedHashMap(source)))


def _immutable_list(*values):
    if len(values) == 1 and getattr(type(values[0]), '__javaclass__', None) is not None and type(values[0]).__javaclass__.isArray():
        values = tuple(values[0])
    for value in values:
        if value is None:
            raise _exc('java.lang.NullPointerException')
    return jcollections.UnmodifiableList(jcollections.ArrayList(values))


def _immutable_set(*values):
    if len(values) == 1 and getattr(type(values[0]), '__javaclass__', None) is not None and type(values[0]).__javaclass__.isArray():
        values = tuple(values[0])
    result = jcollections.LinkedHashSet()
    for value in values:
        if value is None:
            raise _exc('java.lang.NullPointerException')
        if not result.add(value):
            raise _exc('java.lang.IllegalArgumentException', 'duplicate element: ' + jstr(value))
    return jcollections.UnmodifiableSet(result)


List.of = staticmethod(_immutable_list)
List.copyOf = staticmethod(lambda source: _immutable_list(*list(jcollections._source_items(source))))
Set.of = staticmethod(_immutable_set)
Set.copyOf = staticmethod(lambda source: jcollections.UnmodifiableSet(jcollections.LinkedHashSet(source)))

ArrayList = jvm.register(jcollections.ArrayList, 'java.util.ArrayList')
LinkedList = jvm.register(jcollections.LinkedList, 'java.util.LinkedList')
ArrayDeque = jvm.register(jcollections.ArrayDeque, 'java.util.ArrayDeque')
Vector = jvm.register(jcollections.Vector, 'java.util.Vector')
Stack = jvm.register(jcollections.Stack, 'java.util.Stack')
HashMap = jvm.register(jcollections.HashMap, 'java.util.HashMap')
LinkedHashMap = jvm.register(jcollections.LinkedHashMap, 'java.util.LinkedHashMap')
TreeMap = jvm.register(jcollections.TreeMap, 'java.util.TreeMap')
IdentityHashMap = jvm.register(jcollections.IdentityHashMap, 'java.util.IdentityHashMap')
WeakHashMap = jvm.register(jcollections.WeakHashMap, 'java.util.WeakHashMap')
HashSet = jvm.register(jcollections.HashSet, 'java.util.HashSet')
LinkedHashSet = jvm.register(jcollections.LinkedHashSet, 'java.util.LinkedHashSet')
TreeSet = jvm.register(jcollections.TreeSet, 'java.util.TreeSet')
PriorityQueue = jvm.register(jcollections.PriorityQueue, 'java.util.PriorityQueue')
Optional = jvm.register(jcollections.Optional, 'java.util.Optional')
jvm.register(jcollections.MapEntry, 'java.util.HashMap$Node')
jvm.register(jcollections._SubList, 'java.util.ArrayList$SubList')
jvm.register(jcollections._FixedSizeList, 'java.util.Arrays$ArrayList')
jvm.register(jcollections._KeySetView, 'java.util.HashMap$KeySet')
jvm.register(jcollections._ValuesView, 'java.util.HashMap$Values')
jvm.register(jcollections._EntrySetView, 'java.util.HashMap$EntrySet')
jvm.register(jcollections._SubMapView, 'java.util.TreeMap$NavigableSubMap')
jvm.register(jcollections.UnmodifiableList, 'java.util.Collections$UnmodifiableList')
jvm.register(jcollections.UnmodifiableSet, 'java.util.Collections$UnmodifiableSet')
jvm.register(jcollections.UnmodifiableMap, 'java.util.Collections$UnmodifiableMap')
jvm.register(jcollections._UnmodifiableCollection, 'java.util.Collections$UnmodifiableCollection')
jvm.register(jcollections._Synchronized, 'java.util.Collections$SynchronizedCollection')
jvm.register(jcollections.JavaIterator, 'java.util.Collections$IteratorAdapter')
jvm.register(jcollections._ListIterator, 'java.util.ArrayList$ListItr')
jvm.register(jcollections.Enumeration, 'java.util.Collections$IteratorEnumeration')
class ConcurrentHashMap(jcollections.HashMap):
    def __init__(self, source=None, *extra):
        jcollections.HashMap.__init__(self, source)
        self._lock = threading.RLock()

    def _store(self, key, value):
        if key is None or value is None:
            raise _exc('java.lang.NullPointerException')
        jcollections.HashMap._store(self, key, value)

    def _atomic(name):
        method = getattr(jcollections.HashMap, name)

        def locked(self, *arguments):
            with self._lock:
                return method(self, *arguments)
        locked.__name__ = name
        return locked

    put = _atomic('put')
    putIfAbsent = _atomic('putIfAbsent')
    remove = _atomic('remove')
    replace = _atomic('replace')
    compute = _atomic('compute')
    computeIfAbsent = _atomic('computeIfAbsent')
    computeIfPresent = _atomic('computeIfPresent')
    merge = _atomic('merge')
    del _atomic

    def get(self, key, default=None):
        if key is None:
            raise _exc('java.lang.NullPointerException')
        return jcollections.HashMap.get(self, key, default)

    def containsKey(self, key):
        if key is None:
            raise _exc('java.lang.NullPointerException')
        return jcollections.HashMap.containsKey(self, key)

    def keySet(self, default=None):
        view = _ConcurrentKeySet(self, default)
        return view

    def mappingCount(self):
        return len(self)

    def keys(self):
        return jcollections.Enumeration(list(self._iter_keys()))

    def elements(self):
        return jcollections.Enumeration([self._lookup(key) for key in list(self._iter_keys())])

    @staticmethod
    def newKeySet(*arguments):
        return _ConcurrentKeySet(ConcurrentHashMap(), True)


class _ConcurrentKeySet(jcollections._KeySetView):
    def __init__(self, owner, default=None):
        jcollections._KeySetView.__init__(self, owner)
        self._default = default

    def add(self, element):
        if self._default is None:
            raise _exc('java.lang.UnsupportedOperationException')
        return self._map.putIfAbsent(element, self._default) is None

    def addAll(self, items):
        changed = False
        for element in list(jcollections._source_items(items)):
            changed = self.add(element) or changed
        return changed

    def getMap(self):
        return self._map


ConcurrentHashMap.KeySetView = _ConcurrentKeySet
jvm.register(ConcurrentHashMap, 'java.util.concurrent.ConcurrentHashMap')
jvm.register(_ConcurrentKeySet, 'java.util.concurrent.ConcurrentHashMap$KeySetView')
CopyOnWriteArrayList = jvm.register(jcollections.CopyOnWriteArrayList, 'java.util.concurrent.CopyOnWriteArrayList')
Hashtable = jvm.register(type('Hashtable', (jcollections.HashMap,), {'__module__': __name__}), 'java.util.Hashtable')
Hashtable.elements = lambda self: jcollections.Enumeration(list(self.values()))
Hashtable.keys = lambda self: jcollections.Enumeration(list(self._iter_keys()))
Hashtable.contains = lambda self, value: self.containsValue(value)


@java_class('java.util.Properties')
class Properties(Hashtable):
    def __init__(self, defaults=None):
        Hashtable.__init__(self)
        self._defaults = defaults

    def getProperty(self, key, default=None):
        value = self.get(key)
        if value is None and self._defaults is not None:
            value = self._defaults.getProperty(key)
        return value if value is not None else default

    def setProperty(self, key, value):
        return self.put(key, value)

    def stringPropertyNames(self):
        names = jcollections.HashSet(key for key in self._iter_keys() if isinstance(key, str))
        if self._defaults is not None:
            names.addAll(self._defaults.stringPropertyNames())
        return jcollections.UnmodifiableSet(names)

    def load(self, source):
        if hasattr(source, 'readLine'):
            lines = []
            while True:
                line = source.readLine()
                if line is None:
                    break
                lines.append(line)
            text = '\n'.join(lines)
        else:
            data = bytearray()
            while True:
                value = source.read()
                if value < 0:
                    break
                data.append(value)
            text = data.decode('latin-1')
        pending = ''
        for raw in text.splitlines():
            line = (pending + raw.lstrip()) if pending else raw.lstrip()
            pending = ''
            if not line or line[0] in '#!':
                continue
            if line.endswith('\\') and not line.endswith('\\\\'):
                pending = line[:-1]
                continue
            index = 0
            while index < len(line) and line[index] not in '=: \t':
                index += 2 if line[index] == '\\' else 1
            key = line[:index]
            rest = line[index:].lstrip(' \t')
            if rest[:1] in ('=', ':'):
                rest = rest[1:].lstrip(' \t')
            self.put(key.encode('latin-1', 'backslashreplace').decode('unicode_escape'), rest.encode('latin-1', 'backslashreplace').decode('unicode_escape'))

    def store(self, target, comments=None):
        lines = []
        if comments:
            lines.append('#' + str(comments))
        for key in self._iter_keys():
            lines.append('%s=%s' % (jstr(key), jstr(self.get(key))))
        data = ('\n'.join(lines) + '\n')
        if hasattr(target, 'write') and hasattr(target, 'flush') and not hasattr(target, 'getChannel'):
            try:
                target.write(data)
                return
            except TypeError:
                pass
        for value in data.encode('latin-1', 'backslashreplace'):
            target.write(value)


class _Comparator(JavaObject):
    def __init__(self, function):
        self._function = function

    def compare(self, left, right):
        return int(self._function(left, right))

    def __call__(self, left, right):
        return self.compare(left, right)


def _comparator_reversed(self):
    function = comparator_function(self)
    return _Comparator(lambda left, right: function(right, left))


def _comparator_then(self, other, *arguments):
    first = comparator_function(self)
    if arguments:
        second = _comparing(other, arguments[0])
    elif hasattr(type(other), 'compare') or (callable(other) and _arity(other) == 2):
        second = other
    else:
        second = _comparing(other)
    second_function = comparator_function(second)

    def compare(left, right):
        result = first(left, right)
        return result if result != 0 else second_function(left, right)
    return _Comparator(compare)


def _arity(function):
    import inspect
    try:
        return len([parameter for parameter in inspect.signature(function).parameters.values() if parameter.kind in (parameter.POSITIONAL_ONLY, parameter.POSITIONAL_OR_KEYWORD)])
    except (TypeError, ValueError):
        return 1


def _comparing(extractor, key_comparator=None):
    compare = comparator_function(key_comparator)
    return _Comparator(lambda left, right: compare(_call(extractor, left, method='apply'), _call(extractor, right, method='apply')))


def _comparing_primitive(method):
    def build(extractor):
        return _Comparator(lambda left, right: _three_way(_call(extractor, left, method=method), _call(extractor, right, method=method)))
    return build


def _three_way(left, right):
    return (left > right) - (left < right)


def _nulls(first, comparator):
    function = comparator_function(comparator) if comparator is not None else (lambda left, right: 0)

    def compare(left, right):
        if left is None and right is None:
            return 0
        if left is None:
            return -1 if first else 1
        if right is None:
            return 1 if first else -1
        return function(left, right)
    return _Comparator(compare)


_COMPARATOR_DEFAULTS = {
    'reversed': _comparator_reversed,
    'thenComparing': _comparator_then,
    'thenComparingInt': lambda self, extractor: _comparator_then(self, _comparing_primitive('applyAsInt')(extractor)),
    'thenComparingLong': lambda self, extractor: _comparator_then(self, _comparing_primitive('applyAsLong')(extractor)),
    'thenComparingDouble': lambda self, extractor: _comparator_then(self, _comparing_primitive('applyAsDouble')(extractor)),
}
for _name, _function in _COMPARATOR_DEFAULTS.items():
    setattr(_Comparator, _name, _function)
Comparator = jvm.register(type('Comparator', (JavaObject,), dict(_COMPARATOR_DEFAULTS, **{
    '__module__': __name__,
    '__java_isinstance__': staticmethod(lambda value: hasattr(type(value), 'compare') or callable(value)),
    'compare': lambda self, left, right: _call(self, left, right, method='compare'),
    'comparing': staticmethod(_comparing),
    'comparingInt': staticmethod(_comparing_primitive('applyAsInt')),
    'comparingLong': staticmethod(_comparing_primitive('applyAsLong')),
    'comparingDouble': staticmethod(_comparing_primitive('applyAsDouble')),
    'naturalOrder': staticmethod(lambda: _Comparator(jcollections.natural_compare)),
    'reverseOrder': staticmethod(lambda: _Comparator(lambda left, right: jcollections.natural_compare(right, left))),
    'nullsFirst': staticmethod(lambda comparator: _nulls(True, comparator)),
    'nullsLast': staticmethod(lambda comparator: _nulls(False, comparator)),
})), 'java.util.Comparator', True)
jvm.register(_Comparator, 'java.util.Comparators$Comparator')


def _functional(name, method, members=None):
    def abstract(self, *arguments):
        raise _exc('java.lang.AbstractMethodError', '%s.%s' % (name, method))
    namespace = {method: abstract, '__module__': __name__, '__java_isinstance__': staticmethod(lambda value: callable(value) or hasattr(type(value), method))}
    namespace.update(members or {})
    return jvm.register(type(name.rsplit('.', 1)[-1], (JavaObject,), namespace), name, True)


class _Lambda(JavaObject):
    def __init__(self, method, function):
        self._function = function
        setattr(self, method, function)

    def __call__(self, *arguments):
        return self._function(*arguments)


def _lambda(method, function):
    return _Lambda(method, function)


Function = _functional('java.util.function.Function', 'apply', {
    'andThen': lambda self, after: _lambda('apply', lambda value: _call(after, _call(self, value, method='apply'), method='apply')),
    'compose': lambda self, before: _lambda('apply', lambda value: _call(self, _call(before, value, method='apply'), method='apply')),
    'identity': staticmethod(lambda: _lambda('apply', lambda value: value)),
})
BiFunction = _functional('java.util.function.BiFunction', 'apply', {
    'andThen': lambda self, after: _lambda('apply', lambda left, right: _call(after, _call(self, left, right, method='apply'), method='apply')),
})
UnaryOperator = _functional('java.util.function.UnaryOperator', 'apply', {'identity': staticmethod(lambda: _lambda('apply', lambda value: value))})
BinaryOperator = _functional('java.util.function.BinaryOperator', 'apply', {
    'minBy': staticmethod(lambda comparator: _lambda('apply', lambda left, right: left if comparator_function(comparator)(left, right) <= 0 else right)),
    'maxBy': staticmethod(lambda comparator: _lambda('apply', lambda left, right: left if comparator_function(comparator)(left, right) >= 0 else right)),
})
def _consumer_then(self, after):
    def accept(*arguments):
        _call(self, *arguments, method='accept')
        _call(after, *arguments, method='accept')
    return _lambda('accept', accept)


Consumer = _functional('java.util.function.Consumer', 'accept', {'andThen': _consumer_then})
BiConsumer = _functional('java.util.function.BiConsumer', 'accept', {'andThen': _consumer_then})
Supplier = _functional('java.util.function.Supplier', 'get')
Predicate = _functional('java.util.function.Predicate', 'test', {
    'and_': lambda self, other: _lambda('test', lambda value: bool(_call(self, value, method='test')) and bool(_call(other, value, method='test'))),
    'or_': lambda self, other: _lambda('test', lambda value: bool(_call(self, value, method='test')) or bool(_call(other, value, method='test'))),
    'negate': lambda self: _lambda('test', lambda value: not _call(self, value, method='test')),
    'not_': staticmethod(lambda target: _lambda('test', lambda value: not _call(target, value, method='test'))),
    'isEqual': staticmethod(lambda target: _lambda('test', lambda value: jequals(target, value))),
})
setattr(Predicate, 'and', Predicate.and_)
setattr(Predicate, 'or', Predicate.or_)
setattr(Predicate, 'not', Predicate.__dict__['not_'])
BiPredicate = _functional('java.util.function.BiPredicate', 'test', {
    'negate': lambda self: _lambda('test', lambda left, right: not _call(self, left, right, method='test')),
})
setattr(BiPredicate, 'and', lambda self, other: _lambda('test', lambda left, right: bool(_call(self, left, right, method='test')) and bool(_call(other, left, right, method='test'))))
setattr(BiPredicate, 'or', lambda self, other: _lambda('test', lambda left, right: bool(_call(self, left, right, method='test')) or bool(_call(other, left, right, method='test'))))
for _name, _method in (('IntFunction', 'apply'), ('LongFunction', 'apply'), ('DoubleFunction', 'apply'), ('ToIntFunction', 'applyAsInt'),
                       ('ToLongFunction', 'applyAsLong'), ('ToDoubleFunction', 'applyAsDouble'), ('ToIntBiFunction', 'applyAsInt'),
                       ('ToLongBiFunction', 'applyAsLong'), ('ToDoubleBiFunction', 'applyAsDouble'), ('IntUnaryOperator', 'applyAsInt'),
                       ('LongUnaryOperator', 'applyAsLong'), ('DoubleUnaryOperator', 'applyAsDouble'), ('IntBinaryOperator', 'applyAsInt'),
                       ('LongBinaryOperator', 'applyAsLong'), ('DoubleBinaryOperator', 'applyAsDouble'), ('IntPredicate', 'test'),
                       ('LongPredicate', 'test'), ('DoublePredicate', 'test'), ('IntConsumer', 'accept'), ('LongConsumer', 'accept'),
                       ('DoubleConsumer', 'accept'), ('ObjIntConsumer', 'accept'), ('ObjLongConsumer', 'accept'), ('ObjDoubleConsumer', 'accept'),
                       ('IntSupplier', 'getAsInt'), ('LongSupplier', 'getAsLong'), ('DoubleSupplier', 'getAsDouble'), ('BooleanSupplier', 'getAsBoolean'),
                       ('IntToLongFunction', 'applyAsLong'), ('IntToDoubleFunction', 'applyAsDouble'), ('LongToIntFunction', 'applyAsInt'),
                       ('LongToDoubleFunction', 'applyAsDouble'), ('DoubleToIntFunction', 'applyAsInt'), ('DoubleToLongFunction', 'applyAsLong')):
    globals()[_name] = _functional('java.util.function.' + _name, _method)

def _require_function(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


def _unary_defaults(cls, method):
    def compose(self, before):
        _require_function(before)
        return _lambda(method, lambda value: _call(self, _call(before, value, method=method), method=method))

    def and_then(self, after):
        _require_function(after)
        return _lambda(method, lambda value: _call(after, _call(self, value, method=method), method=method))
    cls.compose = compose
    cls.andThen = and_then
    cls.identity = staticmethod(lambda: _lambda(method, lambda value: value))


def _predicate_defaults(cls):
    def both(self, other):
        _require_function(other)
        return _lambda('test', lambda value: bool(_call(self, value, method='test')) and bool(_call(other, value, method='test')))

    def either(self, other):
        _require_function(other)
        return _lambda('test', lambda value: bool(_call(self, value, method='test')) or bool(_call(other, value, method='test')))
    setattr(cls, 'and', both)
    setattr(cls, 'or', either)
    cls.negate = lambda self: _lambda('test', lambda value: not _call(self, value, method='test'))


def _primitive_consumer_then(self, after):
    _require_function(after)

    def accept(value):
        _call(self, value, method='accept')
        _call(after, value, method='accept')
    return _lambda('accept', accept)


for _name, _method in (('IntUnaryOperator', 'applyAsInt'), ('LongUnaryOperator', 'applyAsLong'), ('DoubleUnaryOperator', 'applyAsDouble')):
    _unary_defaults(globals()[_name], _method)
for _name in ('IntPredicate', 'LongPredicate', 'DoublePredicate'):
    _predicate_defaults(globals()[_name])
for _name in ('IntConsumer', 'LongConsumer', 'DoubleConsumer'):
    globals()[_name].andThen = _primitive_consumer_then

jvm.register(jstreams.BaseStream, 'java.util.stream.BaseStream')
jvm.register(jstreams.Stream, 'java.util.stream.Stream')
jvm.register(jstreams.IntStream, 'java.util.stream.IntStream')
jvm.register(jstreams.LongStream, 'java.util.stream.LongStream')
jvm.register(jstreams.DoubleStream, 'java.util.stream.DoubleStream')
jvm.register(jstreams.Collectors, 'java.util.stream.Collectors')
jvm.register(jstreams.Collector, 'java.util.stream.Collector')
jvm.register(jstreams._StreamBuilder, 'java.util.stream.Stream$Builder')
jvm.register(jstreams._PrimitiveOptional, 'java.util.OptionalInt')
jvm.register(type('OptionalLong', (jstreams._PrimitiveOptional,), {'__module__': __name__}), 'java.util.OptionalLong')
jvm.register(type('OptionalDouble', (jstreams._PrimitiveOptional,), {'__module__': __name__}), 'java.util.OptionalDouble')
jvm.register(jstreams.IntSummaryStatistics, 'java.util.IntSummaryStatistics')
jvm.register(jstreams.LongSummaryStatistics, 'java.util.LongSummaryStatistics')
jvm.register(jstreams.DoubleSummaryStatistics, 'java.util.DoubleSummaryStatistics')


@java_class('java.util.stream.StreamSupport')
class StreamSupport(JavaObject):
    @staticmethod
    def stream(source, parallel=False):
        return jstreams.stream_of(source)


def _check_range(length, start, end):
    if start > end:
        raise _exc('java.lang.IllegalArgumentException', 'fromIndex(%d) > toIndex(%d)' % (start, end))
    if start < 0:
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', str(start))
    if end > length:
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', str(end))


def _array_default(array):
    java = getattr(type(array), '__javaclass__', None)
    component = java.getComponentType() if java is not None else None
    if component is not None and component.isPrimitive():
        return jvm._PRIMITIVE_DEFAULTS.get(component.getName())
    return None


def _same_array(array, values):
    cls = type(array)
    if getattr(cls, '__javaclass__', None) is not None:
        return cls(values)
    return list(values)


@java_class('java.util.Arrays')
class Arrays(JavaObject):
    @staticmethod
    def asList(*values):
        if len(values) == 1 and isinstance(values[0], list) and getattr(type(values[0]), '__javaclass__', None) is not None and type(values[0]).__javaclass__.isArray():
            component = type(values[0]).__javaclass__.getComponentType()
            if component is None or not component.isPrimitive():
                return jcollections.fixed_size_list(values[0])
        if len(values) == 1 and isinstance(values[0], (list, tuple)) and getattr(type(values[0]), '__javaclass__', None) is None:
            return jcollections.fixed_size_list(list(values[0]))
        return jcollections.fixed_size_list(list(values))

    @staticmethod
    def toString(values):
        if values is None:
            return 'null'
        return '[' + ', '.join(jstr(value) for value in values) + ']'

    @staticmethod
    def deepToString(values):
        if values is None:
            return 'null'

        def render(value):
            java = getattr(type(value), '__javaclass__', None)
            if java is not None and java.isArray():
                return Arrays.deepToString(value)
            return jstr(value)
        return '[' + ', '.join(render(value) for value in values) + ']'

    @staticmethod
    def _bounds(values, arguments):
        if len(arguments) >= 2 and isinstance(arguments[0], int) and isinstance(arguments[1], int) and not isinstance(arguments[0], bool):
            start, end = int(arguments[0]), int(arguments[1])
            _check_range(len(values), start, end)
            return start, end, arguments[2:]
        return 0, len(values), arguments

    @staticmethod
    def sort(values, *arguments):
        start, end, rest = Arrays._bounds(values, arguments)
        comparator = rest[0] if rest else None
        values[start:end] = sorted(list(values[start:end]), key=comparator_key(comparator))

    parallelSort = sort

    @staticmethod
    def fill(values, *arguments):
        if len(arguments) == 3:
            start, end, value = int(arguments[0]), int(arguments[1]), arguments[2]
            _check_range(len(values), start, end)
        else:
            start, end, value = 0, len(values), arguments[0]
        for index in range(start, end):
            values[index] = value

    @staticmethod
    def setAll(values, generator):
        for index in range(len(values)):
            values[index] = _call(generator, index, method='apply')

    @staticmethod
    def copyOf(values, length):
        length = int(length)
        if length < 0:
            raise _exc('java.lang.NegativeArraySizeException', str(length))
        result = list(values[:length])
        result.extend([_array_default(values)] * (length - len(result)))
        return _same_array(values, result)

    @staticmethod
    def copyOfRange(values, start, end):
        start, end = int(start), int(end)
        if start > end:
            raise _exc('java.lang.IllegalArgumentException', '%d > %d' % (start, end))
        if start < 0 or start > len(values):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', str(start))
        result = list(values[start:end])
        result.extend([_array_default(values)] * (end - start - len(result)))
        return _same_array(values, result)

    @staticmethod
    def equals(left, right):
        if left is None or right is None:
            return left is right
        return len(left) == len(right) and all(jequals(a, b) for a, b in zip(left, right))

    @staticmethod
    def deepEquals(left, right):
        if left is None or right is None:
            return left is right
        if len(left) != len(right):
            return False
        for a, b in zip(left, right):
            if isinstance(a, list) and isinstance(b, list):
                if not Arrays.deepEquals(a, b):
                    return False
            elif not jequals(a, b):
                return False
        return True

    @staticmethod
    def hashCode(values):
        if values is None:
            return 0
        result = 1
        for value in values:
            result = jcollections._int32(31 * result + jhash(value))
        return result

    @staticmethod
    def deepHashCode(values):
        if values is None:
            return 0
        result = 1
        for value in values:
            element = Arrays.deepHashCode(value) if isinstance(value, list) else jhash(value)
            result = jcollections._int32(31 * result + element)
        return result

    @staticmethod
    def binarySearch(values, *arguments):
        if len(arguments) >= 3 and isinstance(arguments[0], int) and isinstance(arguments[1], int):
            start, end, key = int(arguments[0]), int(arguments[1]), arguments[2]
            comparator = arguments[3] if len(arguments) > 3 else None
        else:
            start, end, key = 0, len(values), arguments[0]
            comparator = arguments[1] if len(arguments) > 1 else None
        compare = comparator_function(comparator)
        low, high = start, end - 1
        while low <= high:
            middle = (low + high) >> 1
            result = compare(values[middle], key)
            if result < 0:
                low = middle + 1
            elif result > 0:
                high = middle - 1
            else:
                return middle
        return -(low + 1)

    @staticmethod
    def stream(values, *bounds):
        java = getattr(type(values), '__javaclass__', None)
        component = java.getComponentType().getName() if java is not None and java.getComponentType() is not None else None
        items = list(values[bounds[0]:bounds[1]]) if len(bounds) == 2 else list(values)
        if component == 'int':
            return jstreams.IntStream(iter(items))
        if component == 'long':
            return jstreams.LongStream(iter(items))
        if component == 'double':
            return jstreams.DoubleStream(iter(items))
        return jstreams.Stream(iter(items))


@java_class('java.util.Collections')
class Collections(JavaObject):
    EMPTY_LIST = jcollections.UnmodifiableList(jcollections.ArrayList())
    EMPTY_SET = jcollections.UnmodifiableSet(jcollections.HashSet())
    EMPTY_MAP = jcollections.UnmodifiableMap(jcollections.HashMap())

    @staticmethod
    def emptyList():
        return Collections.EMPTY_LIST

    @staticmethod
    def emptySet():
        return Collections.EMPTY_SET

    @staticmethod
    def emptyMap():
        return Collections.EMPTY_MAP

    @staticmethod
    def emptyIterator():
        return jcollections.JavaIterator([])

    @staticmethod
    def emptyListIterator():
        return jcollections.ArrayList().listIterator()

    @staticmethod
    def emptyEnumeration():
        return jcollections.Enumeration([])

    @staticmethod
    def enumeration(collection):
        return jcollections.Enumeration(list(jcollections._source_items(collection)))

    @staticmethod
    def list(enumeration):
        result = jcollections.ArrayList()
        while enumeration.hasMoreElements():
            result.add(enumeration.nextElement())
        return result

    @staticmethod
    def singletonList(value):
        return jcollections.UnmodifiableList(jcollections.ArrayList([value]))

    @staticmethod
    def singleton(value):
        return jcollections.UnmodifiableSet(jcollections.HashSet([value]))

    @staticmethod
    def singletonMap(key, value):
        result = jcollections.HashMap()
        result.put(key, value)
        return jcollections.UnmodifiableMap(result)

    @staticmethod
    def nCopies(count, value):
        if count < 0:
            raise _exc('java.lang.IllegalArgumentException', 'List length = %d' % count)
        return jcollections.UnmodifiableList(jcollections.ArrayList([value] * int(count)))

    @staticmethod
    def unmodifiableList(value):
        return jcollections.UnmodifiableList(value)

    @staticmethod
    def unmodifiableSet(value):
        return jcollections.UnmodifiableSet(value)

    unmodifiableSortedSet = unmodifiableNavigableSet = unmodifiableSet

    @staticmethod
    def unmodifiableMap(value):
        return jcollections.UnmodifiableMap(value)

    unmodifiableSortedMap = unmodifiableNavigableMap = unmodifiableMap

    @staticmethod
    def unmodifiableCollection(value):
        return jcollections._UnmodifiableCollection(value)

    @staticmethod
    def synchronizedList(value, lock=None):
        return jcollections._Synchronized(value, lock)

    synchronizedSet = synchronizedMap = synchronizedCollection = synchronizedSortedMap = synchronizedSortedSet = synchronizedList

    @staticmethod
    def newSetFromMap(source):
        result = jcollections._MapBackedSet()
        result._map = source
        return result

    @staticmethod
    def sort(values, comparator=None):
        values.sort(comparator)

    @staticmethod
    def reverse(values):
        items = list(values)
        items.reverse()
        for index, value in enumerate(items):
            values.set(index, value)

    @staticmethod
    def shuffle(values, generator=None):
        items = list(values)
        if generator is not None and hasattr(generator, 'nextInt'):
            for index in range(len(items) - 1, 0, -1):
                other = generator.nextInt(index + 1)
                items[index], items[other] = items[other], items[index]
        else:
            _random.shuffle(items)
        for index, value in enumerate(items):
            values.set(index, value)

    @staticmethod
    def swap(values, left, right):
        values.set(left, values.set(right, values.get(left)))

    @staticmethod
    def rotate(values, distance):
        items = list(values)
        if not items:
            return
        distance = int(distance) % len(items)
        items = items[-distance:] + items[:-distance] if distance else items
        for index, value in enumerate(items):
            values.set(index, value)

    @staticmethod
    def fill(values, value):
        for index in range(len(values)):
            values.set(index, value)

    @staticmethod
    def copy(destination, source):
        items = list(source)
        if len(items) > len(destination):
            raise _exc('java.lang.IndexOutOfBoundsException', 'Source does not fit in dest')
        for index, value in enumerate(items):
            destination.set(index, value)

    @staticmethod
    def max(values, comparator=None):
        items = list(jcollections._source_items(values))
        if not items:
            raise _exc('java.util.NoSuchElementException')
        return max(items, key=comparator_key(comparator))

    @staticmethod
    def min(values, comparator=None):
        items = list(jcollections._source_items(values))
        if not items:
            raise _exc('java.util.NoSuchElementException')
        return min(items, key=comparator_key(comparator))

    @staticmethod
    def addAll(collection, *values):
        if len(values) == 1 and isinstance(values[0], list) and getattr(type(values[0]), '__javaclass__', None) is not None and type(values[0]).__javaclass__.isArray():
            values = tuple(values[0])
        changed = False
        for value in values:
            changed = bool(collection.add(value)) or changed
        return changed

    @staticmethod
    def frequency(values, item):
        return sum(1 for value in jcollections._source_items(values) if jequals(item, value))

    @staticmethod
    def disjoint(left, right):
        return not any(right.contains(value) for value in left)

    @staticmethod
    def indexOfSubList(source, target):
        source, target = list(source), list(target)
        for index in range(len(source) - len(target) + 1):
            if all(jequals(a, b) for a, b in zip(source[index:index + len(target)], target)):
                return index
        return -1

    @staticmethod
    def lastIndexOfSubList(source, target):
        source, target = list(source), list(target)
        for index in range(len(source) - len(target), -1, -1):
            if all(jequals(a, b) for a, b in zip(source[index:index + len(target)], target)):
                return index
        return -1

    @staticmethod
    def binarySearch(values, key, comparator=None):
        return Arrays.binarySearch(list(values), key, comparator) if comparator is not None else Arrays.binarySearch(list(values), key)

    @staticmethod
    def reverseOrder(comparator=None):
        if comparator is None:
            return Comparator.reverseOrder()
        return _comparator_reversed(comparator)

    @staticmethod
    def replaceAll(values, old, new):
        changed = False
        for index in range(len(values)):
            if jequals(values.get(index), old):
                values.set(index, new)
                changed = True
        return changed


@java_class('java.util.Objects')
class Objects(JavaObject):
    @staticmethod
    def equals(left, right):
        return jequals(left, right)

    @staticmethod
    def deepEquals(left, right):
        if isinstance(left, list) and isinstance(right, list):
            return Arrays.deepEquals(left, right)
        return jequals(left, right)

    @staticmethod
    def hash(*values):
        return Arrays.hashCode(list(values))

    @staticmethod
    def hashCode(value):
        return jhash(value)

    @staticmethod
    def isNull(value):
        return value is None

    @staticmethod
    def nonNull(value):
        return value is not None

    @staticmethod
    def requireNonNull(value, message=None):
        if value is None:
            if message is not None and not isinstance(message, str):
                message = _call(message, method='get')
            raise _exc('java.lang.NullPointerException', message)
        return value

    @staticmethod
    def requireNonNullElse(value, default):
        return value if value is not None else Objects.requireNonNull(default, 'defaultObj')

    @staticmethod
    def requireNonNullElseGet(value, supplier):
        return value if value is not None else Objects.requireNonNull(_call(supplier, method='get'), 'supplier.get()')

    @staticmethod
    def toString(value, default=None):
        if value is None:
            return default if default is not None else 'null'
        return jstr(value)

    @staticmethod
    def compare(left, right, comparator):
        return 0 if left is right else comparator_function(comparator)(left, right)

    @staticmethod
    def checkIndex(index, length):
        if index < 0 or index >= length:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Index %d out of bounds for length %d' % (index, length))
        return index


@java_class('java.util.StringJoiner')
class StringJoiner(JavaObject):
    def __init__(self, delimiter, prefix='', suffix=''):
        self._delimiter = str(delimiter)
        self._prefix = str(prefix)
        self._suffix = str(suffix)
        self._parts = []
        self._empty = None

    def setEmptyValue(self, value):
        self._empty = str(value)
        return self

    def add(self, value):
        self._parts.append(jstr(value))
        return self

    def merge(self, other):
        if other._parts:
            self._parts.append(other._delimiter.join(other._parts))
        return self

    def length(self):
        return len(self.toString())

    def toString(self):
        if not self._parts and self._empty is not None:
            return self._empty
        return self._prefix + self._delimiter.join(self._parts) + self._suffix


@java_class('java.util.StringTokenizer')
class StringTokenizer(JavaObject):
    def __init__(self, text, delimiters=' \t\n\r\f', return_delimiters=False):
        self._text = str(text)
        self._delimiters = str(delimiters)
        self._return = bool(return_delimiters)
        self._position = 0

    def _skip(self):
        if not self._return:
            while self._position < len(self._text) and self._text[self._position] in self._delimiters:
                self._position += 1

    def hasMoreTokens(self):
        self._skip()
        return self._position < len(self._text)

    hasMoreElements = hasMoreTokens

    def nextToken(self, delimiters=None):
        if delimiters is not None:
            self._delimiters = str(delimiters)
        self._skip()
        if self._position >= len(self._text):
            raise _exc('java.util.NoSuchElementException')
        start = self._position
        if self._return and self._text[start] in self._delimiters:
            self._position += 1
            return self._text[start]
        while self._position < len(self._text) and self._text[self._position] not in self._delimiters:
            self._position += 1
        return self._text[start:self._position]

    nextElement = nextToken

    def countTokens(self):
        position = self._position
        count = 0
        try:
            while self.hasMoreTokens():
                self.nextToken()
                count += 1
        finally:
            self._position = position
        return count


@java_class('java.util.BitSet')
class BitSet(JavaObject):
    def __init__(self, size=64):
        if size < 0:
            raise _exc('java.lang.NegativeArraySizeException', str(size))
        self._bits = 0

    @staticmethod
    def valueOf(values):
        result = BitSet()
        java = getattr(type(values), '__javaclass__', None)
        width = 8 if java is not None and java.getComponentType() is not None and java.getComponentType().getName() == 'byte' else 64
        for index, value in enumerate(values):
            result._bits |= (int(value) & ((1 << width) - 1)) << (index * width)
        return result

    def _range(self, start, end):
        return ((1 << (end - start)) - 1) << start

    def set(self, index, *arguments):
        if len(arguments) == 2 or (len(arguments) == 1 and isinstance(arguments[0], int) and not isinstance(arguments[0], bool)):
            end = int(arguments[0])
            value = bool(arguments[1]) if len(arguments) == 2 else True
            mask = self._range(int(index), end)
            self._bits = (self._bits | mask) if value else (self._bits & ~mask)
            return
        value = bool(arguments[0]) if arguments else True
        if value:
            self._bits |= 1 << int(index)
        else:
            self._bits &= ~(1 << int(index))

    def clear(self, *arguments):
        if not arguments:
            self._bits = 0
        elif len(arguments) == 1:
            self._bits &= ~(1 << int(arguments[0]))
        else:
            self._bits &= ~self._range(int(arguments[0]), int(arguments[1]))

    def get(self, index, *arguments):
        if arguments:
            result = BitSet()
            result._bits = (self._bits & self._range(int(index), int(arguments[0]))) >> int(index)
            return result
        return bool((self._bits >> int(index)) & 1)

    def flip(self, index, *arguments):
        if arguments:
            self._bits ^= self._range(int(index), int(arguments[0]))
        else:
            self._bits ^= 1 << int(index)

    def cardinality(self):
        return bin(self._bits).count('1')

    def length(self):
        return self._bits.bit_length()

    def size(self):
        return max(64, ((self._bits.bit_length() + 63) // 64) * 64)

    def isEmpty(self):
        return self._bits == 0

    def nextSetBit(self, index):
        value = self._bits >> int(index)
        if value == 0:
            return -1
        return int(index) + ((value & -value).bit_length() - 1)

    def nextClearBit(self, index):
        index = int(index)
        while (self._bits >> index) & 1:
            index += 1
        return index

    def previousSetBit(self, index):
        for position in range(int(index), -1, -1):
            if (self._bits >> position) & 1:
                return position
        return -1

    def and_(self, other):
        self._bits &= other._bits

    def or_(self, other):
        self._bits |= other._bits

    def xor(self, other):
        self._bits ^= other._bits

    def andNot(self, other):
        self._bits &= ~other._bits

    def intersects(self, other):
        return (self._bits & other._bits) != 0

    def stream(self):
        return jstreams.IntStream(iter([index for index in range(self._bits.bit_length()) if (self._bits >> index) & 1]))

    def toByteArray(self):
        length = (self._bits.bit_length() + 7) // 8
        data = self._bits.to_bytes(length, 'little') if length else b''
        return jvm.array_type('byte')([value - 256 if value > 127 else value for value in data])

    def toLongArray(self):
        length = (self._bits.bit_length() + 63) // 64
        values = []
        for index in range(length):
            value = (self._bits >> (index * 64)) & 0xffffffffffffffff
            values.append(value - (1 << 64) if value >> 63 else value)
        return jvm.array_type('long')(values)

    def clone(self):
        result = BitSet()
        result._bits = self._bits
        return result

    def equals(self, other):
        return isinstance(other, BitSet) and other._bits == self._bits

    def hashCode(self):
        value = 1234
        for index, word in enumerate(self.toLongArray()):
            value ^= (word & 0xffffffffffffffff) * (index + 1)
        value &= 0xffffffffffffffff
        return jcollections._int32((value >> 32) ^ value)

    def toString(self):
        return '{' + ', '.join(str(index) for index in range(self._bits.bit_length()) if (self._bits >> index) & 1) + '}'


setattr(BitSet, 'and', BitSet.and_)
setattr(BitSet, 'or', BitSet.or_)


def _ordinal_comparator(left, right):
    return int(left.ordinal()) - int(right.ordinal())


@java_class('java.util.EnumMap')
class EnumMap(jcollections.TreeMap):
    def __init__(self, source=None):
        jcollections.TreeMap.__init__(self, _Comparator(_ordinal_comparator))
        self._key_type = source if isinstance(source, (type, jvm.JavaClass)) else getattr(source, '_key_type', None)
        if source is not None and not isinstance(source, (type, jvm.JavaClass)):
            self.putAll(source)


@java_class('java.util.EnumSet')
class EnumSet(jcollections.TreeSet):
    def __init__(self, element_type=None):
        jcollections.TreeSet.__init__(self, _Comparator(_ordinal_comparator))
        self._element_type = element_type

    @staticmethod
    def _constants(element_type):
        python = element_type._python_class if isinstance(element_type, jvm.JavaClass) else element_type
        return list(python.values())

    @staticmethod
    def noneOf(element_type):
        return EnumSet(element_type)

    @staticmethod
    def allOf(element_type):
        result = EnumSet(element_type)
        for value in EnumSet._constants(element_type):
            result.add(value)
        return result

    @staticmethod
    def of(first, *rest):
        result = EnumSet(type(first))
        result.add(first)
        for value in rest:
            result.add(value)
        return result

    @staticmethod
    def range(start, end):
        result = EnumSet(type(start))
        for value in EnumSet._constants(type(start)):
            if start.ordinal() <= value.ordinal() <= end.ordinal():
                result.add(value)
        return result

    @staticmethod
    def copyOf(source):
        items = list(jcollections._source_items(source))
        result = EnumSet(type(items[0]) if items else getattr(source, '_element_type', None))
        for value in items:
            result.add(value)
        return result

    @staticmethod
    def complementOf(source):
        result = EnumSet(source._element_type)
        for value in EnumSet._constants(source._element_type):
            if not source.contains(value):
                result.add(value)
        return result


@java_class('java.util.Scanner')
class Scanner(JavaObject):
    def __init__(self, source, charset=None):
        if isinstance(source, str):
            self._text = source
        elif hasattr(source, 'readAllBytes'):
            self._text = bytes(value & 0xff for value in source.readAllBytes()).decode(charset or 'utf-8', 'replace')
        elif hasattr(source, 'getAbsolutePath'):
            with open(source.getAbsolutePath(), 'r', encoding=charset or 'utf-8', errors='replace') as handle:
                self._text = handle.read()
        else:
            self._text = str(source)
        self._position = 0
        import re
        self._delimiter = re.compile(r'\s+')

    def useDelimiter(self, pattern):
        import re
        self._delimiter = re.compile(pattern.pattern() if hasattr(pattern, 'pattern') and callable(pattern.pattern) else str(pattern))
        return self

    def _skip_delimiters(self):
        match = self._delimiter.match(self._text, self._position)
        while match is not None and match.end() > self._position:
            self._position = match.end()
            match = self._delimiter.match(self._text, self._position)

    def hasNext(self):
        self._skip_delimiters()
        return self._position < len(self._text)

    def next(self):
        self._skip_delimiters()
        if self._position >= len(self._text):
            raise _exc('java.util.NoSuchElementException')
        match = self._delimiter.search(self._text, self._position)
        end = match.start() if match is not None else len(self._text)
        token = self._text[self._position:end]
        self._position = end
        return token

    def hasNextLine(self):
        return self._position < len(self._text)

    def nextLine(self):
        if self._position >= len(self._text):
            raise _exc('java.util.NoSuchElementException', 'No line found')
        end = self._text.find('\n', self._position)
        if end < 0:
            line = self._text[self._position:]
            self._position = len(self._text)
        else:
            line = self._text[self._position:end]
            self._position = end + 1
        return line[:-1] if line.endswith('\r') else line

    def nextInt(self, radix=10):
        token = self.next()
        try:
            return int(token, radix)
        except ValueError:
            raise _exc('java.util.InputMismatchException', token)

    nextLong = nextInt

    def nextDouble(self):
        token = self.next()
        try:
            return float(token)
        except ValueError:
            raise _exc('java.util.InputMismatchException', token)

    def nextBoolean(self):
        token = self.next().lower()
        if token not in ('true', 'false'):
            raise _exc('java.util.InputMismatchException', token)
        return token == 'true'

    def close(self):
        pass
