import itertools
import math

from onegram import jcollections
from onegram.jcollections import _call, _exc, comparator_key, jequals, jhash, jstr
from onegram.jvm import JavaObject, JavaType


def _source(value):
    if value is None:
        return iter(())
    if hasattr(value, '__iter__'):
        return iter(value)
    if hasattr(value, 'iterator'):
        iterator = value.iterator()

        def generate():
            while iterator.hasNext():
                yield iterator.next()
        return generate()
    raise TypeError('Not iterable: %r' % (value,))


class _Hashable(object):
    __slots__ = ('value',)

    def __init__(self, value):
        self.value = value

    def __hash__(self):
        return jhash(self.value)

    def __eq__(self, other):
        return isinstance(other, _Hashable) and jequals(self.value, other.value)


class BaseStream(JavaObject, metaclass=JavaType):
    def __init__(self, iterable, kind='object'):
        self._iterable = iterable
        self._kind = kind
        self._used = False
        self._close_handlers = []

    @classmethod
    def of_iterable(cls, values):
        return Stream(_source(values))

    def _take(self):
        if self._used:
            raise _exc('java.lang.IllegalStateException', 'stream has already been operated upon or closed')
        self._used = True
        return self._iterable

    def _derive(self, iterable, kind=None):
        kind = kind or self._kind
        result = {'object': Stream, 'int': IntStream, 'long': LongStream, 'double': DoubleStream}[kind](iterable)
        result._close_handlers = self._close_handlers
        return result

    def iterator(self):
        return jcollections.JavaIterator(list(self._take()))

    def onClose(self, handler):
        self._close_handlers.append(handler)
        return self

    def close(self):
        handlers, self._close_handlers = self._close_handlers, []
        for handler in handlers:
            _call(handler, method='run')

    def sequential(self):
        return self

    def parallel(self):
        return self

    def unordered(self):
        return self

    def isParallel(self):
        return False

    def filter(self, predicate):
        return self._derive(element for element in self._take() if _call(predicate, element, method='test'))

    def peek(self, action):
        def generate(source):
            for element in source:
                _call(action, element, method='accept')
                yield element
        return self._derive(generate(self._take()))

    def distinct(self):
        def generate(source):
            seen = set()
            for element in source:
                key = _Hashable(element)
                if key not in seen:
                    seen.add(key)
                    yield element
        return self._derive(generate(self._take()))

    def sorted(self, comparator=None):
        source = self._take()
        return self._derive(iter(sorted(list(source), key=comparator_key(comparator))))

    def limit(self, size):
        if size < 0:
            raise _exc('java.lang.IllegalArgumentException', str(size))
        return self._derive(itertools.islice(self._take(), int(size)))

    def skip(self, count):
        if count < 0:
            raise _exc('java.lang.IllegalArgumentException', str(count))
        return self._derive(itertools.islice(self._take(), int(count), None))

    def takeWhile(self, predicate):
        return self._derive(itertools.takewhile(lambda element: _call(predicate, element, method='test'), self._take()))

    def dropWhile(self, predicate):
        return self._derive(itertools.dropwhile(lambda element: _call(predicate, element, method='test'), self._take()))

    def forEach(self, action):
        for element in self._take():
            _call(action, element, method='accept')

    forEachOrdered = forEach

    def count(self):
        return sum(1 for _ in self._take())

    def anyMatch(self, predicate):
        return any(_call(predicate, element, method='test') for element in self._take())

    def allMatch(self, predicate):
        return all(_call(predicate, element, method='test') for element in self._take())

    def noneMatch(self, predicate):
        return not any(_call(predicate, element, method='test') for element in self._take())

    def _optional(self, value, present):
        if self._kind == 'object':
            if present and value is None:
                raise _exc('java.lang.NullPointerException')
            return jcollections.Optional(value if present else None)
        return _PrimitiveOptional(value, present, self._kind)

    def findFirst(self):
        for element in self._take():
            return self._optional(element, True)
        return self._optional(None, False)

    findAny = findFirst

    def min(self, comparator=None):
        values = list(self._take())
        if not values:
            return self._optional(None, False)
        return self._optional(min(values, key=comparator_key(comparator)), True)

    def max(self, comparator=None):
        values = list(self._take())
        if not values:
            return self._optional(None, False)
        return self._optional(max(values, key=comparator_key(comparator)), True)

    def reduce(self, *arguments):
        source = self._take()
        if len(arguments) == 1:
            accumulator = arguments[0]
            present = False
            result = None
            for element in source:
                result = element if not present else _call(accumulator, result, element, method='apply')
                present = True
            return self._optional(result, present)
        identity, accumulator = arguments[0], arguments[1]
        result = identity
        for element in source:
            result = _call(accumulator, result, element, method='apply')
        return result

    def toArray(self, *arguments):
        values = list(self._take())
        if self._kind == 'object':
            template = _call(arguments[0], len(values), method='apply') if arguments else None
            return jcollections.object_array(values, template)
        from onegram import jvm
        return jvm.array_type(self._kind)(values)

    def __iter__(self):
        return iter(self._take())


class Stream(BaseStream):
    def __init__(self, iterable):
        BaseStream.__init__(self, iterable, 'object')

    @staticmethod
    def of(*values):
        if len(values) == 1 and isinstance(values[0], (list, tuple)) and getattr(type(values[0]), '__javaclass__', None) is not None:
            return Stream(iter(list(values[0])))
        return Stream(iter(values))

    @staticmethod
    def ofNullable(value):
        return Stream(iter(() if value is None else (value,)))

    @staticmethod
    def empty():
        return Stream(iter(()))

    @staticmethod
    def iterate(seed, *arguments):
        if len(arguments) == 1:
            function = arguments[0]

            def generate():
                value = seed
                while True:
                    yield value
                    value = _call(function, value, method='apply')
            return Stream(generate())
        predicate, function = arguments

        def bounded():
            value = seed
            while _call(predicate, value, method='test'):
                yield value
                value = _call(function, value, method='apply')
        return Stream(bounded())

    @staticmethod
    def generate(supplier):
        def generate():
            while True:
                yield _call(supplier, method='get')
        return Stream(generate())

    @staticmethod
    def concat(first, second):
        return Stream(itertools.chain(first._take(), second._take()))

    @staticmethod
    def builder():
        return _StreamBuilder()

    def map(self, function):
        return self._derive(_call(function, element, method='apply') for element in self._take())

    def mapToInt(self, function):
        return self._derive((int(_call(function, element, method='applyAsInt')) for element in self._take()), 'int')

    def mapToLong(self, function):
        return self._derive((int(_call(function, element, method='applyAsLong')) for element in self._take()), 'long')

    def mapToDouble(self, function):
        return self._derive((float(_call(function, element, method='applyAsDouble')) for element in self._take()), 'double')

    def flatMap(self, function):
        def generate(source):
            for element in source:
                inner = _call(function, element, method='apply')
                if inner is not None:
                    yield from inner._take()
        return self._derive(generate(self._take()))

    def mapMulti(self, mapper):
        def generate(source):
            for element in source:
                buffer = []
                _call(mapper, element, buffer.append, method='accept')
                yield from buffer
        return self._derive(generate(self._take()))

    def collect(self, *arguments):
        if len(arguments) == 1:
            collector = arguments[0]
            if isinstance(collector, Collector):
                return collector.collect(self._take())
            return collector(list(self._take()))
        supplier, accumulator, _combiner = arguments
        container = _call(supplier, method='get')
        for element in self._take():
            _call(accumulator, container, element, method='accept')
        return container

    def toList(self):
        return jcollections.UnmodifiableList(jcollections.ArrayList(self._take()))


class _NumericStream(BaseStream):
    _cast = staticmethod(int)

    def map(self, function):
        method = {'int': 'applyAsInt', 'long': 'applyAsLong', 'double': 'applyAsDouble'}[self._kind]
        cast = self._cast
        return self._derive(cast(_call(function, element, method=method)) for element in self._take())

    def mapToObj(self, function):
        return self._derive((_call(function, element, method='apply') for element in self._take()), 'object')

    def mapToInt(self, function):
        return self._derive((int(_call(function, element, method='applyAsInt')) for element in self._take()), 'int')

    def mapToLong(self, function):
        return self._derive((int(_call(function, element, method='applyAsLong')) for element in self._take()), 'long')

    def mapToDouble(self, function):
        return self._derive((float(_call(function, element, method='applyAsDouble')) for element in self._take()), 'double')

    def asDoubleStream(self):
        return self._derive((float(element) for element in self._take()), 'double')

    def asLongStream(self):
        return self._derive((int(element) for element in self._take()), 'long')

    def boxed(self):
        return self._derive(self._take(), 'object')

    def flatMap(self, function):
        def generate(source):
            for element in source:
                yield from _call(function, element, method='apply')._take()
        return self._derive(generate(self._take()))

    def sum(self):
        values = list(self._take())
        return math.fsum(values) if self._kind == 'double' else sum(values)

    def average(self):
        values = list(self._take())
        if not values:
            return _PrimitiveOptional(None, False, 'double')
        return _PrimitiveOptional(math.fsum(values) / len(values), True, 'double')

    def summaryStatistics(self):
        statistics = {'int': IntSummaryStatistics, 'long': LongSummaryStatistics, 'double': DoubleSummaryStatistics}[self._kind]()
        for element in self._take():
            statistics.accept(element)
        return statistics

    def sorted(self, comparator=None):
        return self._derive(iter(sorted(list(self._take()))))

    def min(self, comparator=None):
        values = list(self._take())
        return _PrimitiveOptional(min(values) if values else None, bool(values), self._kind)

    def max(self, comparator=None):
        values = list(self._take())
        return _PrimitiveOptional(max(values) if values else None, bool(values), self._kind)

    def collect(self, supplier, accumulator, _combiner):
        container = _call(supplier, method='get')
        for element in self._take():
            _call(accumulator, container, element, method='accept')
        return container


class IntStream(_NumericStream):
    def __init__(self, iterable):
        BaseStream.__init__(self, iterable, 'int')

    @staticmethod
    def range(start, end):
        return IntStream(iter(range(int(start), int(end))))

    @staticmethod
    def rangeClosed(start, end):
        return IntStream(iter(range(int(start), int(end) + 1)))

    @staticmethod
    def of(*values):
        if len(values) == 1 and isinstance(values[0], (list, tuple)):
            values = values[0]
        return IntStream(iter([int(value) for value in values]))

    @staticmethod
    def empty():
        return IntStream(iter(()))

    @staticmethod
    def iterate(seed, *arguments):
        stream = Stream.iterate(seed, *arguments)
        return IntStream(stream._take())

    @staticmethod
    def generate(supplier):
        return IntStream(Stream.generate(supplier)._take())

    @staticmethod
    def concat(first, second):
        return IntStream(itertools.chain(first._take(), second._take()))

    def asLongStream(self):
        return self._derive((int(element) for element in self._take()), 'long')

    def mapToObj(self, function):
        return self._derive((_call(function, element, method='apply') for element in self._take()), 'object')


class LongStream(_NumericStream):
    def __init__(self, iterable):
        BaseStream.__init__(self, iterable, 'long')

    range = staticmethod(lambda start, end: LongStream(iter(range(int(start), int(end)))))
    rangeClosed = staticmethod(lambda start, end: LongStream(iter(range(int(start), int(end) + 1))))

    @staticmethod
    def of(*values):
        if len(values) == 1 and isinstance(values[0], (list, tuple)):
            values = values[0]
        return LongStream(iter([int(value) for value in values]))

    @staticmethod
    def empty():
        return LongStream(iter(()))


class DoubleStream(_NumericStream):
    _cast = staticmethod(float)

    def __init__(self, iterable):
        BaseStream.__init__(self, iterable, 'double')

    @staticmethod
    def of(*values):
        if len(values) == 1 and isinstance(values[0], (list, tuple)):
            values = values[0]
        return DoubleStream(iter([float(value) for value in values]))

    @staticmethod
    def empty():
        return DoubleStream(iter(()))


class _StreamBuilder(JavaObject, metaclass=JavaType):
    def __init__(self):
        self._values = []
        self._built = False

    def accept(self, value):
        if self._built:
            raise _exc('java.lang.IllegalStateException')
        self._values.append(value)

    def add(self, value):
        self.accept(value)
        return self

    def build(self):
        self._built = True
        return Stream(iter(self._values))


class _PrimitiveOptional(JavaObject, metaclass=JavaType):
    def __init__(self, value, present, kind):
        self._value = value
        self._present = present
        self._kind = kind

    def isPresent(self):
        return self._present

    def isEmpty(self):
        return not self._present

    def _get(self):
        if not self._present:
            raise _exc('java.util.NoSuchElementException', 'No value present')
        return self._value

    getAsInt = getAsLong = getAsDouble = _get
    get = _get
    orElseThrow = _get

    def orElse(self, other):
        return self._value if self._present else other

    def orElseGet(self, supplier):
        return self._value if self._present else _call(supplier, method='getAs' + self._kind.capitalize())

    def ifPresent(self, action):
        if self._present:
            _call(action, self._value, method='accept')

    def toString(self):
        prefix = {'int': 'OptionalInt', 'long': 'OptionalLong', 'double': 'OptionalDouble'}[self._kind]
        return '%s[%s]' % (prefix, jstr(self._value)) if self._present else prefix + '.empty'


class _SummaryStatistics(JavaObject, metaclass=JavaType):
    _cast = staticmethod(int)

    def __init__(self):
        self._count = 0
        self._sum = self._cast(0)
        self._min = None
        self._max = None

    def accept(self, value):
        value = self._cast(value)
        self._count += 1
        self._sum += value
        self._min = value if self._min is None else min(self._min, value)
        self._max = value if self._max is None else max(self._max, value)

    def combine(self, other):
        self._count += other._count
        self._sum += other._sum
        if other._min is not None:
            self._min = other._min if self._min is None else min(self._min, other._min)
        if other._max is not None:
            self._max = other._max if self._max is None else max(self._max, other._max)

    def getCount(self):
        return self._count

    def getSum(self):
        return self._sum

    def getAverage(self):
        return self._sum / self._count if self._count else 0.0

    def toString(self):
        return '%s{count=%d, sum=%s, min=%s, average=%s, max=%s}' % (type(self).__name__, self._count, jstr(self._sum), jstr(self.getMin()), jstr(float(self.getAverage())), jstr(self.getMax()))


class IntSummaryStatistics(_SummaryStatistics):
    def getMin(self):
        return self._min if self._min is not None else 2147483647

    def getMax(self):
        return self._max if self._max is not None else -2147483648


class LongSummaryStatistics(_SummaryStatistics):
    def getMin(self):
        return self._min if self._min is not None else 9223372036854775807

    def getMax(self):
        return self._max if self._max is not None else -9223372036854775808


class DoubleSummaryStatistics(_SummaryStatistics):
    _cast = staticmethod(float)

    def getMin(self):
        return self._min if self._min is not None else math.inf

    def getMax(self):
        return self._max if self._max is not None else -math.inf


class Collector(JavaObject, metaclass=JavaType):
    def __init__(self, supplier, accumulator, finisher=None):
        self._supplier = supplier
        self._accumulator = accumulator
        self._finisher = finisher

    def collect(self, source):
        container = self._supplier()
        for element in source:
            container = self._accumulator(container, element)
        return self._finisher(container) if self._finisher is not None else container

    def supplier(self):
        return self._supplier

    def accumulator(self):
        return self._accumulator

    def finisher(self):
        return self._finisher

    @staticmethod
    def of(supplier, accumulator, combiner, *rest):
        finisher = rest[0] if rest and not isinstance(rest[0], (list, tuple)) and (callable(rest[0]) or hasattr(type(rest[0]), 'apply')) else None

        def accumulate(container, element):
            _call(accumulator, container, element, method='accept')
            return container
        return Collector(lambda: _call(supplier, method='get'), accumulate, (lambda value: _call(finisher, value, method='apply')) if finisher is not None else None)


def _append(container, element):
    container.add(element)
    return container


def _downstream(collector):
    return collector if collector is not None else Collectors.toList()


class Collectors(JavaObject, metaclass=JavaType):
    @staticmethod
    def toList():
        return Collector(jcollections.ArrayList, _append)

    @staticmethod
    def toUnmodifiableList():
        return Collector(jcollections.ArrayList, _append, jcollections.UnmodifiableList)

    @staticmethod
    def toSet():
        return Collector(jcollections.HashSet, _append)

    @staticmethod
    def toUnmodifiableSet():
        return Collector(jcollections.HashSet, _append, jcollections.UnmodifiableSet)

    @staticmethod
    def toCollection(supplier):
        return Collector(lambda: _call(supplier, method='get'), _append)

    @staticmethod
    def toMap(key_mapper, value_mapper, merge=None, supplier=None):
        def accumulate(container, element):
            key = _call(key_mapper, element, method='apply')
            value = _call(value_mapper, element, method='apply')
            if value is None:
                raise _exc('java.lang.NullPointerException')
            if container.containsKey(key):
                if merge is None:
                    raise _exc('java.lang.IllegalStateException', 'Duplicate key %s (attempted merging values %s and %s)' % (jstr(key), jstr(container.get(key)), jstr(value)))
                value = _call(merge, container.get(key), value, method='apply')
            container.put(key, value)
            return container
        return Collector((lambda: _call(supplier, method='get')) if supplier is not None else jcollections.HashMap, accumulate)

    toConcurrentMap = toMap

    @staticmethod
    def joining(delimiter='', prefix='', suffix=''):
        return Collector(list, lambda container, element: container.append(jstr(element)) or container, lambda parts: str(prefix) + str(delimiter).join(parts) + str(suffix))

    @staticmethod
    def counting():
        return Collector(lambda: [0], lambda container, element: [container[0] + 1], lambda container: container[0])

    @staticmethod
    def summingInt(function):
        return Collector(lambda: [0], lambda container, element: [container[0] + int(_call(function, element, method='applyAsInt'))], lambda container: container[0])

    summingLong = summingInt

    @staticmethod
    def summingDouble(function):
        return Collector(lambda: [0.0], lambda container, element: [container[0] + float(_call(function, element, method='applyAsDouble'))], lambda container: container[0])

    @staticmethod
    def _averaging(function, method):
        def finish(container):
            return container[0] / container[1] if container[1] else 0.0
        return Collector(lambda: [0.0, 0], lambda container, element: [container[0] + float(_call(function, element, method=method)), container[1] + 1], finish)

    @staticmethod
    def averagingInt(function):
        return Collectors._averaging(function, 'applyAsInt')

    @staticmethod
    def averagingLong(function):
        return Collectors._averaging(function, 'applyAsLong')

    @staticmethod
    def averagingDouble(function):
        return Collectors._averaging(function, 'applyAsDouble')

    @staticmethod
    def mapping(function, downstream):
        return Collector(downstream._supplier, lambda container, element: downstream._accumulator(container, _call(function, element, method='apply')), downstream._finisher)

    @staticmethod
    def filtering(predicate, downstream):
        return Collector(downstream._supplier, lambda container, element: downstream._accumulator(container, element) if _call(predicate, element, method='test') else container, downstream._finisher)

    @staticmethod
    def flatMapping(function, downstream):
        def accumulate(container, element):
            for item in _call(function, element, method='apply')._take():
                container = downstream._accumulator(container, item)
            return container
        return Collector(downstream._supplier, accumulate, downstream._finisher)

    @staticmethod
    def collectingAndThen(downstream, finisher):
        def finish(container):
            value = downstream._finisher(container) if downstream._finisher is not None else container
            return _call(finisher, value, method='apply')
        return Collector(downstream._supplier, downstream._accumulator, finish)

    @staticmethod
    def minBy(comparator):
        key = comparator_key(comparator)
        return Collector(lambda: [], lambda container, element: [element] if not container or key(element) < key(container[0]) else container, lambda container: jcollections.Optional(container[0] if container else None))

    @staticmethod
    def maxBy(comparator):
        key = comparator_key(comparator)
        return Collector(lambda: [], lambda container, element: [element] if not container or key(element) > key(container[0]) else container, lambda container: jcollections.Optional(container[0] if container else None))

    @staticmethod
    def reducing(*arguments):
        if len(arguments) == 1:
            operator = arguments[0]

            def accumulate(container, element):
                return [element] if not container else [_call(operator, container[0], element, method='apply')]
            return Collector(lambda: [], accumulate, lambda container: jcollections.Optional(container[0] if container else None))
        if len(arguments) == 2:
            identity, operator = arguments
            return Collector(lambda: [identity], lambda container, element: [_call(operator, container[0], element, method='apply')], lambda container: container[0])
        identity, mapper, operator = arguments
        return Collector(lambda: [identity], lambda container, element: [_call(operator, container[0], _call(mapper, element, method='apply'), method='apply')], lambda container: container[0])

    @staticmethod
    def groupingBy(classifier, *arguments):
        factory = None
        downstream = None
        if len(arguments) == 1:
            downstream = arguments[0]
        elif len(arguments) == 2:
            factory, downstream = arguments
        downstream = _downstream(downstream)

        def accumulate(container, element):
            key = _call(classifier, element, method='apply')
            if key is None:
                raise _exc('java.lang.NullPointerException', 'element cannot be mapped to a null key')
            bucket = container.get(key) if container.containsKey(key) else downstream._supplier()
            container.put(key, downstream._accumulator(bucket, element))
            return container

        def finish(container):
            if downstream._finisher is not None:
                for key in list(container.keySet()):
                    container.put(key, downstream._finisher(container.get(key)))
            return container
        return Collector((lambda: _call(factory, method='get')) if factory is not None else jcollections.HashMap, accumulate, finish)

    groupingByConcurrent = groupingBy

    @staticmethod
    def partitioningBy(predicate, downstream=None):
        downstream = _downstream(downstream)

        def supply():
            result = jcollections.LinkedHashMap()
            result.put(False, downstream._supplier())
            result.put(True, downstream._supplier())
            return result

        def accumulate(container, element):
            key = bool(_call(predicate, element, method='test'))
            container.put(key, downstream._accumulator(container.get(key), element))
            return container

        def finish(container):
            if downstream._finisher is not None:
                for key in (False, True):
                    container.put(key, downstream._finisher(container.get(key)))
            return container
        return Collector(supply, accumulate, finish)

    @staticmethod
    def teeing(first, second, merger):
        def supply():
            return [first._supplier(), second._supplier()]

        def accumulate(container, element):
            return [first._accumulator(container[0], element), second._accumulator(container[1], element)]

        def finish(container):
            left = first._finisher(container[0]) if first._finisher is not None else container[0]
            right = second._finisher(container[1]) if second._finisher is not None else container[1]
            return _call(merger, left, right, method='apply')
        return Collector(supply, accumulate, finish)


def stream_of(values):
    return Stream(_source(values))

