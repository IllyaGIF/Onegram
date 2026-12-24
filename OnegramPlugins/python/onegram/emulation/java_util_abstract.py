from onegram import jcollections, jvm
from onegram.emulation.java_util_collections import Collection, Deque, Iterator, List, ListIterator, Map, Queue, RandomAccess, Set
from onegram.jcollections import _exc, jequals, jhash, jstr
from onegram.jvm import java_class

_jint = jvm.PRIMITIVES['int'][1]
_int32 = jcollections._int32


def _require(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


def _index(value):
    return int(jvm.unwrap(value))


def _index_error(index, size):
    return _exc('java.lang.IndexOutOfBoundsException', 'Index: %d, Size: %d' % (index, size))


def _class_cast():
    return jvm.require_class('java.lang.ClassCastException')._python_class


def _null_pointer():
    return jvm.require_class('java.lang.NullPointerException')._python_class


def _items(source):
    _require(source)
    return list(jcollections._source_items(source))


@java_class('java.util.AbstractCollection')
class AbstractCollection(Collection):
    def __init__(self, *arguments):
        pass

    def iterator(self):
        raise _exc('java.lang.AbstractMethodError', 'java.util.AbstractCollection.iterator')

    def size(self):
        raise _exc('java.lang.AbstractMethodError', 'java.util.AbstractCollection.size')

    def isEmpty(self):
        return self.size() == 0

    def contains(self, element):
        iterator = self.iterator()
        while iterator.hasNext():
            if jequals(element, iterator.next()):
                return True
        return False

    def _values(self):
        values = []
        iterator = self.iterator()
        while iterator.hasNext():
            values.append(iterator.next())
        return values

    def toArray(self, *arguments):
        if not arguments:
            return jcollections.object_array(self._values())
        target = _require(arguments[0])
        java = getattr(type(target), '__javaclass__', None)
        if java is None or not java.isArray():
            return self.toArray(jcollections._call(target, 0, method='apply'))
        return jcollections.object_array(self._values(), target)

    def add(self, *arguments):
        raise _exc('java.lang.UnsupportedOperationException')

    def remove(self, element):
        iterator = self.iterator()
        while iterator.hasNext():
            if jequals(element, iterator.next()):
                iterator.remove()
                return True
        return False

    def containsAll(self, items):
        for item in _items(items):
            if not self.contains(item):
                return False
        return True

    def addAll(self, *arguments):
        modified = False
        for item in _items(arguments[-1]):
            if self.add(item):
                modified = True
        return modified

    def removeAll(self, items):
        _require(items)
        modified = False
        iterator = self.iterator()
        while iterator.hasNext():
            if items.contains(iterator.next()):
                iterator.remove()
                modified = True
        return modified

    def retainAll(self, items):
        _require(items)
        modified = False
        iterator = self.iterator()
        while iterator.hasNext():
            if not items.contains(iterator.next()):
                iterator.remove()
                modified = True
        return modified

    def clear(self):
        iterator = self.iterator()
        while iterator.hasNext():
            iterator.next()
            iterator.remove()

    def toString(self):
        parts = []
        iterator = self.iterator()
        while iterator.hasNext():
            element = iterator.next()
            parts.append('(this Collection)' if element is self else jstr(element))
        return '[' + ', '.join(parts) + ']'

    def __repr__(self):
        return self.toString()


class _Itr(Iterator):
    def __init__(self, owner):
        self._owner = owner
        self._cursor = 0
        self._last = -1
        self._expected = owner.modCount

    def _check(self):
        if self._owner.modCount != self._expected:
            raise _exc('java.util.ConcurrentModificationException')

    def hasNext(self):
        return self._cursor != self._owner.size()

    def next(self):
        self._check()
        position = self._cursor
        try:
            value = self._owner.get(_jint(position))
        except jvm.require_class('java.lang.IndexOutOfBoundsException')._python_class:
            self._check()
            raise _exc('java.util.NoSuchElementException')
        self._last = position
        self._cursor = position + 1
        return value

    def remove(self):
        if self._last < 0:
            raise _exc('java.lang.IllegalStateException')
        self._check()
        try:
            self._owner.remove(_jint(self._last))
            if self._last < self._cursor:
                self._cursor -= 1
            self._last = -1
            self._expected = self._owner.modCount
        except jvm.require_class('java.lang.IndexOutOfBoundsException')._python_class:
            raise _exc('java.util.ConcurrentModificationException')


class _ListItr(_Itr, ListIterator):
    def __init__(self, owner, index):
        _Itr.__init__(self, owner)
        self._cursor = index

    def hasPrevious(self):
        return self._cursor != 0

    def previous(self):
        self._check()
        position = self._cursor - 1
        try:
            value = self._owner.get(_jint(position))
        except jvm.require_class('java.lang.IndexOutOfBoundsException')._python_class:
            self._check()
            raise _exc('java.util.NoSuchElementException')
        self._last = self._cursor = position
        return value

    def nextIndex(self):
        return self._cursor

    def previousIndex(self):
        return self._cursor - 1

    def set(self, element):
        if self._last < 0:
            raise _exc('java.lang.IllegalStateException')
        self._check()
        try:
            self._owner.set(_jint(self._last), element)
            self._expected = self._owner.modCount
        except jvm.require_class('java.lang.IndexOutOfBoundsException')._python_class:
            raise _exc('java.util.ConcurrentModificationException')

    def add(self, element):
        self._check()
        try:
            position = self._cursor
            self._owner.add(_jint(position), element)
            self._last = -1
            self._cursor = position + 1
            self._expected = self._owner.modCount
        except jvm.require_class('java.lang.IndexOutOfBoundsException')._python_class:
            raise _exc('java.util.ConcurrentModificationException')


jvm.register(_Itr, 'java.util.AbstractList$Itr')
jvm.register(_ListItr, 'java.util.AbstractList$ListItr')


@java_class('java.util.AbstractList')
class AbstractList(AbstractCollection, List):
    modCount = 0
    __java_instance_fields__ = {'modCount': 'int'}

    def add(self, *arguments):
        if len(arguments) == 1:
            self.add(_jint(self.size()), arguments[0])
            return True
        raise _exc('java.lang.UnsupportedOperationException')

    def get(self, index):
        raise _exc('java.lang.AbstractMethodError', 'java.util.AbstractList.get')

    def set(self, index, element):
        raise _exc('java.lang.UnsupportedOperationException')

    def remove(self, value):
        if jcollections.is_index(value):
            raise _exc('java.lang.UnsupportedOperationException')
        return AbstractCollection.remove(self, value)

    def indexOf(self, element):
        iterator = self.listIterator()
        while iterator.hasNext():
            if jequals(element, iterator.next()):
                return iterator.previousIndex()
        return -1

    def lastIndexOf(self, element):
        iterator = self.listIterator(_jint(self.size()))
        while iterator.hasPrevious():
            if jequals(element, iterator.previous()):
                return iterator.nextIndex()
        return -1

    def clear(self):
        self.removeRange(0, self.size())

    def addAll(self, *arguments):
        if len(arguments) == 1:
            return AbstractCollection.addAll(self, arguments[0])
        index = _index(arguments[0])
        self._check_position(index)
        modified = False
        for item in _items(arguments[1]):
            self.add(_jint(index), item)
            index += 1
            modified = True
        return modified

    def iterator(self):
        return _Itr(self)

    def listIterator(self, *arguments):
        index = _index(arguments[0]) if arguments else 0
        self._check_position(index)
        return _ListItr(self, index)

    def _check_position(self, index):
        size = self.size()
        if index < 0 or index > size:
            raise _index_error(index, size)

    def subList(self, start, end):
        start = _index(start)
        end = _index(end)
        _sublist_range(start, end, self.size())
        if isinstance(self, RandomAccess):
            return _RandomAccessSubList(self, None, start, end)
        return _SubList(self, None, start, end)

    def equals(self, other):
        if other is self:
            return True
        if not jvm.find_class('java.util.List').isInstance(other):
            return False
        left = self.listIterator()
        right = other.listIterator()
        while left.hasNext() and right.hasNext():
            if not jequals(left.next(), right.next()):
                return False
        return not (left.hasNext() or right.hasNext())

    def hashCode(self):
        value = 1
        iterator = self.iterator()
        while iterator.hasNext():
            value = _int32(31 * value + jhash(iterator.next()))
        return value

    def removeRange(self, start, end):
        iterator = self.listIterator(_jint(_index(start)))
        for _position in range(_index(end) - _index(start)):
            iterator.next()
            iterator.remove()


def _sublist_range(start, end, size):
    if start < 0:
        raise _exc('java.lang.IndexOutOfBoundsException', 'fromIndex = %d' % start)
    if end > size:
        raise _exc('java.lang.IndexOutOfBoundsException', 'toIndex = %d' % end)
    if start > end:
        raise _exc('java.lang.IllegalArgumentException', 'fromIndex(%d) > toIndex(%d)' % (start, end))


class _SubList(AbstractList):
    def __init__(self, root, parent, start, end):
        self._root = root if parent is None else parent._root
        self._parent = parent
        self._offset = start if parent is None else parent._offset + start
        self._size = end - start
        self.modCount = self._root.modCount

    def _check_modification(self):
        if self._root.modCount != self.modCount:
            raise _exc('java.util.ConcurrentModificationException')

    def _check_element(self, index):
        if index < 0 or index >= self._size:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Index %d out of bounds for length %d' % (index, self._size))

    def _check_position(self, index):
        if index < 0 or index > self._size:
            raise _index_error(index, self._size)

    def _update(self, change):
        current = self
        while current is not None:
            current._size += change
            current.modCount = self._root.modCount
            current = current._parent

    def set(self, index, element):
        index = _index(index)
        self._check_element(index)
        self._check_modification()
        return self._root.set(_jint(self._offset + index), element)

    def get(self, index):
        index = _index(index)
        self._check_element(index)
        self._check_modification()
        return self._root.get(_jint(self._offset + index))

    def size(self):
        self._check_modification()
        return self._size

    def add(self, *arguments):
        if len(arguments) == 1:
            return AbstractList.add(self, arguments[0])
        index = _index(arguments[0])
        self._check_position(index)
        self._check_modification()
        self._root.add(_jint(self._offset + index), arguments[1])
        self._update(1)

    def remove(self, value):
        if not jcollections.is_index(value):
            return AbstractCollection.remove(self, value)
        index = _index(value)
        self._check_element(index)
        self._check_modification()
        result = self._root.remove(_jint(self._offset + index))
        self._update(-1)
        return result

    def removeRange(self, start, end):
        self._check_modification()
        self._root.removeRange(self._offset + _index(start), self._offset + _index(end))
        self._update(_index(start) - _index(end))

    def addAll(self, *arguments):
        if len(arguments) == 1:
            return self.addAll(_jint(self._size), arguments[0])
        index = _index(arguments[0])
        self._check_position(index)
        items = _items(arguments[1])
        if not items:
            return False
        self._check_modification()
        self._root.addAll(_jint(self._offset + index), jcollections.ArrayList(items))
        self._update(len(items))
        return True

    def listIterator(self, *arguments):
        self._check_modification()
        return AbstractList.listIterator(self, *arguments)

    def subList(self, start, end):
        start = _index(start)
        end = _index(end)
        _sublist_range(start, end, self._size)
        return type(self)(self._root, self, start, end)


class _RandomAccessSubList(_SubList, RandomAccess):
    pass


jvm.register(_SubList, 'java.util.AbstractList$SubList')
jvm.register(_RandomAccessSubList, 'java.util.AbstractList$RandomAccessSubList')


@java_class('java.util.AbstractSequentialList')
class AbstractSequentialList(AbstractList):
    def get(self, index):
        try:
            return self.listIterator(_jint(_index(index))).next()
        except jvm.require_class('java.util.NoSuchElementException')._python_class:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Index: %d' % _index(index))

    def set(self, index, element):
        try:
            iterator = self.listIterator(_jint(_index(index)))
            previous = iterator.next()
            iterator.set(element)
            return previous
        except jvm.require_class('java.util.NoSuchElementException')._python_class:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Index: %d' % _index(index))

    def add(self, *arguments):
        if len(arguments) == 1:
            return AbstractList.add(self, arguments[0])
        try:
            self.listIterator(_jint(_index(arguments[0]))).add(arguments[1])
        except jvm.require_class('java.util.NoSuchElementException')._python_class:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Index: %d' % _index(arguments[0]))

    def remove(self, value):
        if not jcollections.is_index(value):
            return AbstractCollection.remove(self, value)
        try:
            iterator = self.listIterator(_jint(_index(value)))
            removed = iterator.next()
            iterator.remove()
            return removed
        except jvm.require_class('java.util.NoSuchElementException')._python_class:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Index: %d' % _index(value))

    def addAll(self, *arguments):
        if len(arguments) == 1:
            return AbstractCollection.addAll(self, arguments[0])
        try:
            modified = False
            iterator = self.listIterator(_jint(_index(arguments[0])))
            for item in _items(arguments[1]):
                iterator.add(item)
                modified = True
            return modified
        except jvm.require_class('java.util.NoSuchElementException')._python_class:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Index: %d' % _index(arguments[0]))

    def iterator(self):
        return self.listIterator()

    def listIterator(self, *arguments):
        raise _exc('java.lang.AbstractMethodError', 'java.util.AbstractSequentialList.listIterator')


@java_class('java.util.AbstractSet')
class AbstractSet(AbstractCollection, Set):
    def equals(self, other):
        if other is self:
            return True
        if not jvm.find_class('java.util.Set').isInstance(other):
            return False
        if other.size() != self.size():
            return False
        try:
            return bool(self.containsAll(other))
        except (_class_cast(), _null_pointer()):
            return False

    def hashCode(self):
        value = 0
        iterator = self.iterator()
        while iterator.hasNext():
            value = _int32(value + jhash(iterator.next()))
        return value

    def removeAll(self, items):
        _require(items)
        modified = False
        if self.size() > items.size():
            for item in _items(items):
                if self.remove(item):
                    modified = True
        else:
            iterator = self.iterator()
            while iterator.hasNext():
                if items.contains(iterator.next()):
                    iterator.remove()
                    modified = True
        return modified


@java_class('java.util.AbstractQueue')
class AbstractQueue(AbstractCollection, Queue):
    def add(self, *arguments):
        if self.offer(arguments[0]):
            return True
        raise _exc('java.lang.IllegalStateException', 'Queue full')

    def remove(self, *arguments):
        if arguments:
            return AbstractCollection.remove(self, arguments[0])
        value = self.poll()
        if value is None:
            raise _exc('java.util.NoSuchElementException')
        return value

    def element(self):
        value = self.peek()
        if value is None:
            raise _exc('java.util.NoSuchElementException')
        return value

    def clear(self):
        while self.poll() is not None:
            pass

    def addAll(self, *arguments):
        items = _require(arguments[-1])
        if items is self:
            raise _exc('java.lang.IllegalArgumentException')
        modified = False
        for item in _items(items):
            if self.add(item):
                modified = True
        return modified


class _KeyIterator(Iterator):
    def __init__(self, entries, value):
        self._entries = entries
        self._value = value

    def hasNext(self):
        return self._entries.hasNext()

    def next(self):
        entry = self._entries.next()
        return entry.getValue() if self._value else entry.getKey()

    def remove(self):
        self._entries.remove()


class _KeySet(AbstractSet):
    def __init__(self, owner):
        self._owner = owner

    def iterator(self):
        return _KeyIterator(self._owner.entrySet().iterator(), False)

    def size(self):
        return self._owner.size()

    def isEmpty(self):
        return self._owner.isEmpty()

    def clear(self):
        self._owner.clear()

    def contains(self, key):
        return self._owner.containsKey(key)


class _Values(AbstractCollection):
    def __init__(self, owner):
        self._owner = owner

    def iterator(self):
        return _KeyIterator(self._owner.entrySet().iterator(), True)

    def size(self):
        return self._owner.size()

    def isEmpty(self):
        return self._owner.isEmpty()

    def clear(self):
        self._owner.clear()

    def contains(self, value):
        return self._owner.containsValue(value)


jvm.register(_KeySet, 'java.util.AbstractMap$1')
jvm.register(_Values, 'java.util.AbstractMap$2')


def _entry_equals(entry, other):
    if not jvm.find_class('java.util.Map$Entry').isInstance(other):
        return False
    return jequals(entry.getKey(), other.getKey()) and jequals(entry.getValue(), other.getValue())


def _entry_hash(entry):
    return jhash(entry.getKey()) ^ jhash(entry.getValue())


@java_class('java.util.AbstractMap$SimpleEntry')
class SimpleEntry(Map.Entry):
    def __init__(self, *arguments):
        if len(arguments) == 1:
            entry = arguments[0]
            self._key = entry.getKey()
            self._value = entry.getValue()
        else:
            self._key, self._value = arguments

    def getKey(self):
        return self._key

    def getValue(self):
        return self._value

    def setValue(self, value):
        previous = self._value
        self._value = value
        return previous

    def equals(self, other):
        return _entry_equals(self, other)

    def hashCode(self):
        return _entry_hash(self)

    def toString(self):
        return jstr(self._key) + '=' + jstr(self._value)


@java_class('java.util.AbstractMap$SimpleImmutableEntry')
class SimpleImmutableEntry(SimpleEntry):
    def setValue(self, value):
        raise _exc('java.lang.UnsupportedOperationException')


@java_class('java.util.KeyValueHolder')
class KeyValueHolder(Map.Entry):
    def __init__(self, key, value):
        self._key = _require(key)
        self._value = _require(value)

    def getKey(self):
        return self._key

    def getValue(self):
        return self._value

    def setValue(self, value):
        raise _exc('java.lang.UnsupportedOperationException', 'not supported')

    def equals(self, other):
        return _entry_equals(self, other)

    def hashCode(self):
        return _entry_hash(self)

    def toString(self):
        return jstr(self._key) + '=' + jstr(self._value)


@java_class('java.util.AbstractMap')
class AbstractMap(Map):
    SimpleEntry = SimpleEntry
    SimpleImmutableEntry = SimpleImmutableEntry

    def __init__(self, *arguments):
        pass

    def entrySet(self):
        raise _exc('java.lang.AbstractMethodError', 'java.util.AbstractMap.entrySet')

    def size(self):
        return self.entrySet().size()

    def isEmpty(self):
        return self.size() == 0

    def _find(self, predicate):
        iterator = self.entrySet().iterator()
        while iterator.hasNext():
            entry = iterator.next()
            if predicate(entry):
                return iterator, entry
        return None, None

    def containsValue(self, value):
        return self._find(lambda entry: jequals(value, entry.getValue()))[1] is not None

    def containsKey(self, key):
        return self._find(lambda entry: jequals(key, entry.getKey()))[1] is not None

    def get(self, key):
        entry = self._find(lambda candidate: jequals(key, candidate.getKey()))[1]
        return None if entry is None else entry.getValue()

    def put(self, key, value):
        raise _exc('java.lang.UnsupportedOperationException')

    def remove(self, *arguments):
        if len(arguments) == 2:
            return Map.remove(self, *arguments)
        key = arguments[0]
        iterator, entry = self._find(lambda candidate: jequals(key, candidate.getKey()))
        if entry is None:
            return None
        previous = entry.getValue()
        iterator.remove()
        return previous

    def putAll(self, source):
        for entry in jcollections._source_items(_require(source).entrySet()):
            self.put(entry.getKey(), entry.getValue())

    def clear(self):
        self.entrySet().clear()

    def keySet(self):
        view = self.__dict__.get('_key_set')
        if view is None:
            view = _KeySet(self)
            self.__dict__['_key_set'] = view
        return view

    def values(self):
        view = self.__dict__.get('_values_view')
        if view is None:
            view = _Values(self)
            self.__dict__['_values_view'] = view
        return view

    def equals(self, other):
        if other is self:
            return True
        if not jvm.find_class('java.util.Map').isInstance(other):
            return False
        if other.size() != self.size():
            return False
        try:
            for entry in jcollections._source_items(self.entrySet()):
                key = entry.getKey()
                value = entry.getValue()
                if value is None:
                    if not (other.get(key) is None and other.containsKey(key)):
                        return False
                elif not jequals(value, other.get(key)):
                    return False
        except (_class_cast(), _null_pointer()):
            return False
        return True

    def hashCode(self):
        value = 0
        for entry in jcollections._source_items(self.entrySet()):
            value = _int32(value + jhash(entry))
        return value

    def toString(self):
        parts = []
        for entry in jcollections._source_items(self.entrySet()):
            key = entry.getKey()
            value = entry.getValue()
            parts.append(('(this Map)' if key is self else jstr(key)) + '=' + ('(this Map)' if value is self else jstr(value)))
        return '{' + ', '.join(parts) + '}'

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        copy.__dict__.pop('_key_set', None)
        copy.__dict__.pop('_values_view', None)
        return copy

    def __repr__(self):
        return self.toString()


class ReverseListView(AbstractList):
    def __init__(self, base):
        self._base = base

    def _position(self, index):
        return self._base.size() - 1 - _index(index)

    def get(self, index):
        size = self._base.size()
        index = _index(index)
        if index < 0 or index >= size:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Index %d out of bounds for length %d' % (index, size))
        return self._base.get(_jint(self._position(index)))

    def set(self, index, element):
        return self._base.set(_jint(self._position(index)), element)

    def add(self, *arguments):
        if len(arguments) == 1:
            self._base.add(_jint(0), arguments[0])
            return True
        self._base.add(_jint(self._base.size() - _index(arguments[0])), arguments[1])

    def remove(self, value):
        if not jcollections.is_index(value):
            return AbstractCollection.remove(self, value)
        return self._base.remove(_jint(self._position(value)))

    def size(self):
        return self._base.size()

    def reversed(self):
        return self._base

    @property
    def modCount(self):
        return getattr(self._base, 'modCount', 0)


jvm.register(ReverseListView, 'java.util.ReverseOrderListView')


class ReverseDequeView(AbstractCollection, Deque):
    def __init__(self, base):
        self._base = base

    def iterator(self):
        return self._base.descendingIterator()

    def descendingIterator(self):
        return self._base.iterator()

    def size(self):
        return self._base.size()

    def contains(self, element):
        return self._base.contains(element)

    def add(self, element):
        self._base.addFirst(element)
        return True

    def addFirst(self, element):
        self._base.addLast(element)

    def addLast(self, element):
        self._base.addFirst(element)

    def offer(self, element):
        return self._base.offerFirst(element)

    def offerFirst(self, element):
        return self._base.offerLast(element)

    def offerLast(self, element):
        return self._base.offerFirst(element)

    def remove(self, *arguments):
        if arguments:
            return self._base.removeLastOccurrence(arguments[0])
        return self._base.removeLast()

    def removeFirst(self):
        return self._base.removeLast()

    def removeLast(self):
        return self._base.removeFirst()

    def poll(self):
        return self._base.pollLast()

    def pollFirst(self):
        return self._base.pollLast()

    def pollLast(self):
        return self._base.pollFirst()

    def element(self):
        return self._base.getLast()

    def getFirst(self):
        return self._base.getLast()

    def getLast(self):
        return self._base.getFirst()

    def peek(self):
        return self._base.peekLast()

    def peekFirst(self):
        return self._base.peekLast()

    def peekLast(self):
        return self._base.peekFirst()

    def push(self, element):
        self._base.addLast(element)

    def pop(self):
        return self._base.removeLast()

    def removeFirstOccurrence(self, element):
        return self._base.removeLastOccurrence(element)

    def removeLastOccurrence(self, element):
        return self._base.removeFirstOccurrence(element)

    def reversed(self):
        return self._base


jvm.register(ReverseDequeView, 'java.util.ReverseOrderDequeView')


class EnumerationIterator(Iterator):
    def __init__(self, enumeration):
        self._enumeration = enumeration

    def hasNext(self):
        return self._enumeration.hasMoreElements()

    def next(self):
        return self._enumeration.nextElement()


jvm.register(EnumerationIterator, 'java.util.Enumeration$1')
