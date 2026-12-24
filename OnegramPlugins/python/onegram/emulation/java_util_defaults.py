from onegram import jcollections, jstreams, jvm
from onegram.jcollections import _call, _exc, comparator_function, jequals

_jint = jvm.PRIMITIVES['int'][1]


def _require(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


def _is_array(value):
    java = getattr(type(value), '__javaclass__', None)
    return isinstance(value, (list, tuple)) or (java is not None and java.isArray())


def _illegal_state():
    return jvm.require_class('java.lang.IllegalStateException')._python_class


class IterableDefaults(object):
    def __iter__(self):
        iterator = self.iterator()
        while iterator.hasNext():
            yield iterator.next()


class IteratorDefaults(object):
    def remove(self):
        raise _exc('java.lang.UnsupportedOperationException', 'remove')

    def forEachRemaining(self, action):
        _require(action)
        while self.hasNext():
            _call(action, self.next(), method='accept')

    def __iter__(self):
        return self

    def __next__(self):
        if not self.hasNext():
            raise StopIteration
        return self.next()


class EnumerationDefaults(object):
    def asIterator(self):
        from onegram.emulation import java_util_abstract
        return java_util_abstract.EnumerationIterator(self)


class CollectionDefaults(IterableDefaults):
    def removeIf(self, predicate):
        _require(predicate)
        removed = False
        iterator = self.iterator()
        while iterator.hasNext():
            if _call(predicate, iterator.next(), method='test'):
                iterator.remove()
                removed = True
        return removed

    def toArray(self, *arguments):
        if len(arguments) == 1 and not _is_array(_require(arguments[0])):
            return self.toArray(_call(arguments[0], 0, method='apply'))
        raise _exc('java.lang.AbstractMethodError', 'java.util.Collection.toArray')

    def stream(self):
        return jstreams.Stream(iter(self))

    def parallelStream(self):
        return self.stream()

    def spliterator(self):
        return self.iterator()

    def __len__(self):
        return self.size()

    def __contains__(self, element):
        return bool(self.contains(element))


class ListDefaults(CollectionDefaults):
    def replaceAll(self, operator):
        _require(operator)
        iterator = self.listIterator()
        while iterator.hasNext():
            iterator.set(_call(operator, iterator.next(), method='apply'))

    def sort(self, comparator):
        values = list(self.toArray())
        values.sort(key=jcollections.comparator_key(comparator))
        iterator = self.listIterator()
        for value in values:
            iterator.next()
            iterator.set(value)

    def addFirst(self, element):
        self.add(_jint(0), element)

    def addLast(self, element):
        self.add(element)

    def getFirst(self):
        if self.isEmpty():
            raise _exc('java.util.NoSuchElementException')
        return self.get(_jint(0))

    def getLast(self):
        if self.isEmpty():
            raise _exc('java.util.NoSuchElementException')
        return self.get(_jint(self.size() - 1))

    def removeFirst(self):
        if self.isEmpty():
            raise _exc('java.util.NoSuchElementException')
        return self.remove(_jint(0))

    def removeLast(self):
        if self.isEmpty():
            raise _exc('java.util.NoSuchElementException')
        return self.remove(_jint(self.size() - 1))

    def reversed(self):
        from onegram.emulation import java_util_abstract
        return java_util_abstract.ReverseListView(self)

    def __getitem__(self, index):
        if isinstance(index, slice):
            return [self.get(_jint(position)) for position in range(*index.indices(self.size()))]
        size = self.size()
        if index < 0:
            index += size
        if not 0 <= index < size:
            raise IndexError(index)
        return self.get(_jint(index))


class SetDefaults(CollectionDefaults):
    pass


class QueueDefaults(CollectionDefaults):
    pass


class DequeDefaults(QueueDefaults):
    def reversed(self):
        from onegram.emulation import java_util_abstract
        return java_util_abstract.ReverseDequeView(self)


class MapDefaults(object):
    def getOrDefault(self, key, default):
        value = self.get(key)
        return value if value is not None or self.containsKey(key) else default

    def forEach(self, action):
        _require(action)
        for entry in jcollections._source_items(self.entrySet()):
            try:
                key = entry.getKey()
                value = entry.getValue()
            except _illegal_state() as error:
                raise _exc('java.util.ConcurrentModificationException', error)
            _call(action, key, value, method='accept')

    def replaceAll(self, function):
        _require(function)
        for entry in jcollections._source_items(self.entrySet()):
            try:
                key = entry.getKey()
                value = entry.getValue()
            except _illegal_state() as error:
                raise _exc('java.util.ConcurrentModificationException', error)
            value = _call(function, key, value, method='apply')
            try:
                entry.setValue(value)
            except _illegal_state() as error:
                raise _exc('java.util.ConcurrentModificationException', error)

    def putIfAbsent(self, key, value):
        current = self.get(key)
        if current is None:
            current = self.put(key, value)
        return current

    def remove(self, *arguments):
        if len(arguments) != 2:
            raise _exc('java.lang.AbstractMethodError', 'java.util.Map.remove')
        key, value = arguments
        current = self.get(key)
        if not jequals(current, value) or (current is None and not self.containsKey(key)):
            return False
        self.remove(key)
        return True

    def replace(self, *arguments):
        if len(arguments) == 3:
            key, old, new = arguments
            current = self.get(key)
            if not jequals(current, old) or (current is None and not self.containsKey(key)):
                return False
            self.put(key, new)
            return True
        key, value = arguments
        current = self.get(key)
        if current is not None or self.containsKey(key):
            current = self.put(key, value)
        return current

    def computeIfAbsent(self, key, function):
        _require(function)
        current = self.get(key)
        if current is None:
            created = _call(function, key, method='apply')
            if created is not None:
                self.put(key, created)
                return created
        return current

    def computeIfPresent(self, key, function):
        _require(function)
        current = self.get(key)
        if current is None:
            return None
        updated = _call(function, key, current, method='apply')
        if updated is not None:
            self.put(key, updated)
            return updated
        self.remove(key)
        return None

    def compute(self, key, function):
        _require(function)
        current = self.get(key)
        updated = _call(function, key, current, method='apply')
        if updated is None:
            if current is not None or self.containsKey(key):
                self.remove(key)
            return None
        self.put(key, updated)
        return updated

    def merge(self, key, value, function):
        _require(function)
        _require(value)
        current = self.get(key)
        updated = value if current is None else _call(function, current, value, method='apply')
        if updated is None:
            self.remove(key)
        else:
            self.put(key, updated)
        return updated

    def __len__(self):
        return self.size()

    def __contains__(self, key):
        return bool(self.containsKey(key))

    def __iter__(self):
        return iter(jcollections._source_items(self.keySet()))


def _entry_comparator(extract, comparator=None):
    compare = comparator_function(comparator) if comparator is not None else jcollections.natural_compare
    from onegram.emulation.java_util_collections import _Comparator
    return _Comparator(lambda left, right: compare(extract(left), extract(right)))


class EntryDefaults(object):
    @staticmethod
    def comparingByKey(*comparator):
        return _entry_comparator(lambda entry: entry.getKey(), comparator[0] if comparator else None)

    @staticmethod
    def comparingByValue(*comparator):
        return _entry_comparator(lambda entry: entry.getValue(), comparator[0] if comparator else None)

    @staticmethod
    def copyOf(entry):
        _require(entry)
        holder = jvm.require_class('java.util.KeyValueHolder')._python_class
        if isinstance(entry, holder):
            return entry
        return holder(entry.getKey(), entry.getValue())
