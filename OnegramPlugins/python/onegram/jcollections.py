import abc
import bisect
import collections.abc
import functools
import heapq
import itertools
import math
import struct
import threading
import weakref

from onegram import jvm
from onegram.jvm import JavaObject, JavaType


class JavaABCMeta(JavaType, abc.ABCMeta):
    pass


def _exc(name, message=None):
    cls = jvm.require_class(name)._python_class
    return cls(message) if message is not None else cls()


def is_index(value):
    if type(value) is int:
        return True
    return isinstance(value, jvm.PrimitiveValue) and value.primitive.name in ('int', 'short', 'byte')


def _index_error(index, size):
    return _exc('java.lang.IndexOutOfBoundsException', 'Index %d out of bounds for length %d' % (index, size))


def _call(function, *args, **kwargs):
    method = kwargs.get('method')
    if method is not None and hasattr(type(function), method):
        return getattr(function, method)(*args)
    if callable(function):
        return function(*args)
    if method is not None and hasattr(function, method):
        return getattr(function, method)(*args)
    for name in ('run', 'accept', 'apply', 'test', 'compare', 'call', 'get', 'onResult', 'invoke'):
        if hasattr(type(function), name):
            return getattr(function, name)(*args)
    raise TypeError('Object is not callable: %r' % (function,))


def _source_items(source):
    if source is None or (isinstance(source, (int, float)) and not isinstance(source, bool)):
        return ()
    if isinstance(source, collections.abc.Mapping):
        return list(source.items())
    if hasattr(source, '__iter__'):
        return source
    iterator = source.iterator()
    items = []
    while iterator.hasNext():
        items.append(iterator.next())
    return items


def jequals(left, right):
    if left is right:
        return True
    if left is None or right is None:
        return False
    return bool(left == right)


def _string_hash(text):
    value = 0
    data = text.encode('utf-16-le', 'surrogatepass')
    for index in range(0, len(data), 2):
        value = (31 * value + (data[index] | (data[index + 1] << 8))) & 0xffffffff
    return value - (1 << 32) if value & 0x80000000 else value


def _int32(value):
    value &= 0xffffffff
    return value - (1 << 32) if value & 0x80000000 else value


def jhash(value):
    if value is None:
        return 0
    if isinstance(value, bool):
        return 1231 if value else 1237
    if isinstance(value, int):
        if -(1 << 31) <= value < (1 << 31):
            return value
        value &= 0xffffffffffffffff
        return _int32(value ^ (value >> 32))
    if isinstance(value, float):
        if value != value:
            bits = 0x7ff8000000000000
        else:
            bits = struct.unpack('<q', struct.pack('<d', value))[0] & 0xffffffffffffffff
        return _int32(bits ^ (bits >> 32))
    if isinstance(value, str):
        return _string_hash(value)
    method = getattr(value, 'hashCode', None)
    if callable(method):
        return _int32(int(method()))
    return _int32(hash(value))


def _double_string(value):
    if value != value:
        return 'NaN'
    if value in (math.inf, -math.inf):
        return 'Infinity' if value > 0 else '-Infinity'
    if value == 0.0:
        return '-0.0' if math.copysign(1.0, value) < 0 else '0.0'
    magnitude = abs(value)
    text = repr(value)
    if 1e-3 <= magnitude < 1e7:
        if 'e' in text or 'E' in text:
            text = format(value, 'f').rstrip('0')
        if '.' not in text:
            text += '.0'
        elif text.endswith('.'):
            text += '0'
        return text
    digits = repr(value).lower()
    if 'e' in digits:
        mantissa, _, exponent = digits.partition('e')
    else:
        sign = '-' if value < 0 else ''
        stripped = digits.lstrip('-').replace('.', '')
        point = digits.lstrip('-').index('.')
        leading = len(stripped) - len(stripped.lstrip('0'))
        significant = stripped.lstrip('0').rstrip('0') or '0'
        exponent = str(point - leading - 1)
        mantissa = sign + significant[0] + '.' + (significant[1:] or '0')
    if '.' not in mantissa:
        mantissa += '.0'
    return '%sE%d' % (mantissa, int(exponent))


def jstr(value):
    if value is None:
        return 'null'
    if isinstance(value, bool):
        return 'true' if value else 'false'
    if isinstance(value, str):
        return value
    if isinstance(value, float):
        return _double_string(value)
    if isinstance(value, int):
        return str(value)
    method = getattr(value, 'toString', None)
    if callable(method):
        try:
            return str(method())
        except TypeError:
            pass
    return str(value)


def natural_compare(left, right):
    if left is None or right is None:
        raise _exc('java.lang.NullPointerException')
    compare = getattr(left, 'compareTo', None)
    if callable(compare) and not isinstance(left, (str, int, float)):
        return int(compare(right))
    try:
        return (left > right) - (left < right)
    except TypeError:
        raise _exc('java.lang.ClassCastException', '%s cannot be cast to java.lang.Comparable' % type(left).__name__)


def comparator_function(comparator):
    if comparator is None:
        return natural_compare
    return lambda left, right: int(_call(comparator, left, right, method='compare'))


def comparator_key(comparator):
    return functools.cmp_to_key(comparator_function(comparator))


def object_array(values, template=None):
    values = list(values)
    if template is not None and getattr(type(template), '__javaclass__', None) is not None and type(template).__javaclass__.isArray():
        array_type = type(template)
        if len(template) >= len(values):
            for index, value in enumerate(values):
                template[index] = value
            if len(template) > len(values):
                template[len(values)] = None
            return template
        return array_type(values)
    return jvm.array_type('java.lang.Object')(values)


class JavaIterator(JavaObject, metaclass=JavaType):
    def __init__(self, items, remover=None, guard=None):
        self._items = items
        self._index = 0
        self._last = -1
        self._remover = remover
        self._guard = guard

    def _check(self):
        if self._guard is not None and not self._guard():
            raise _exc('java.util.ConcurrentModificationException')

    def hasNext(self):
        return self._index < len(self._items)

    def next(self):
        self._check()
        if self._index >= len(self._items):
            raise _exc('java.util.NoSuchElementException')
        element = self._items[self._index]
        self._last = self._index
        self._index += 1
        return element

    def __next__(self):
        if self._index >= len(self._items):
            raise StopIteration
        return self.next()

    def __iter__(self):
        return self

    def remove(self):
        if self._remover is None:
            raise _exc('java.lang.UnsupportedOperationException', 'remove')
        if self._last < 0:
            raise _exc('java.lang.IllegalStateException')
        self._check()
        self._remover(self._items[self._last], self._last)
        self._last = -1

    def forEachRemaining(self, action):
        while self.hasNext():
            _call(action, self.next(), method='accept')


class _CollectionMethods(object):
    def size(self):
        return len(self)

    def isEmpty(self):
        return len(self) == 0

    def contains(self, element):
        return any(jequals(element, item) for item in self)

    def containsAll(self, items):
        return all(self.contains(item) for item in _source_items(items))

    def addAll(self, items):
        changed = False
        for item in list(_source_items(items)):
            changed = bool(self.add(item)) or changed
        return changed

    def removeAll(self, items):
        source = items if hasattr(items, 'contains') else ArrayList(_source_items(items))
        return self.removeIf(lambda element: source.contains(element))

    def retainAll(self, items):
        source = items if hasattr(items, 'contains') else ArrayList(_source_items(items))
        return self.removeIf(lambda element: not source.contains(element))

    def removeIf(self, predicate):
        iterator = self.iterator()
        removed = False
        while iterator.hasNext():
            if _call(predicate, iterator.next(), method='test'):
                iterator.remove()
                removed = True
        return removed

    def toArray(self, *arguments):
        template = arguments[0] if arguments else None
        if callable(template) and not hasattr(type(template), '__javaclass__'):
            template = template(0)
        return object_array(list(self), template)

    def stream(self):
        from onegram import jstreams
        return jstreams.Stream.of_iterable(self)

    def parallelStream(self):
        return self.stream()

    def forEach(self, action):
        for element in list(self):
            _call(action, element, method='accept')

    def spliterator(self):
        return self.iterator()

    def toString(self):
        return '[' + ', '.join('(this Collection)' if element is self else jstr(element) for element in self) + ']'

    def __repr__(self):
        return self.toString()

    def __str__(self):
        return self.toString()


class _ListMethods(_CollectionMethods):
    def indexOf(self, element):
        for index, item in enumerate(self):
            if jequals(element, item):
                return index
        return -1

    def lastIndexOf(self, element):
        items = list(self)
        for index in range(len(items) - 1, -1, -1):
            if jequals(element, items[index]):
                return index
        return -1

    def contains(self, element):
        return self.indexOf(element) >= 0

    def listIterator(self, index=0):
        return _ListIterator(self, int(index))

    def iterator(self):
        return _ListIterator(self, 0)

    def hashCode(self):
        value = 1
        for element in self:
            value = _int32(31 * value + jhash(element))
        return value

    def equals(self, other):
        if other is self:
            return True
        if not isinstance(other, LIST_TYPES):
            return False
        left = list(self)
        right = list(other)
        return len(left) == len(right) and all(jequals(a, b) for a, b in zip(left, right))

    def getFirst(self):
        if len(self) == 0:
            raise _exc('java.util.NoSuchElementException')
        return self.get(0)

    def getLast(self):
        if len(self) == 0:
            raise _exc('java.util.NoSuchElementException')
        return self.get(len(self) - 1)

    def removeFirst(self):
        if len(self) == 0:
            raise _exc('java.util.NoSuchElementException')
        return self._remove_at(0)

    def removeLast(self):
        if len(self) == 0:
            raise _exc('java.util.NoSuchElementException')
        return self._remove_at(len(self) - 1)

    def addFirst(self, element):
        self.add(0, element)

    def addLast(self, element):
        self.add(element)

    def replaceAll(self, operator):
        for index in range(len(self)):
            self.set(index, _call(operator, self.get(index), method='apply'))

    def reversed(self):
        return ArrayList(reversed(list(self)))

    def _check_position(self, index):
        if index < 0 or index > len(self):
            raise _index_error(index, len(self))
        return index

    def _check_element(self, index):
        if index < 0 or index >= len(self):
            raise _index_error(index, len(self))
        return index


class _ListIterator(JavaObject, metaclass=JavaType):
    def __init__(self, owner, index):
        owner._check_position(index)
        self._owner = owner
        self._cursor = index
        self._last = -1
        self._expected = owner._modification()

    def _check(self):
        if self._owner._modification() != self._expected:
            raise _exc('java.util.ConcurrentModificationException')

    def hasNext(self):
        return self._cursor < len(self._owner)

    def next(self):
        self._check()
        if self._cursor >= len(self._owner):
            raise _exc('java.util.NoSuchElementException')
        self._last = self._cursor
        self._cursor += 1
        return self._owner.get(self._last)

    def hasPrevious(self):
        return self._cursor > 0

    def previous(self):
        self._check()
        if self._cursor <= 0:
            raise _exc('java.util.NoSuchElementException')
        self._cursor -= 1
        self._last = self._cursor
        return self._owner.get(self._cursor)

    def nextIndex(self):
        return self._cursor

    def previousIndex(self):
        return self._cursor - 1

    def remove(self):
        if self._last < 0:
            raise _exc('java.lang.IllegalStateException')
        self._check()
        self._owner._remove_at(self._last)
        self._cursor = self._last
        self._last = -1
        self._expected = self._owner._modification()

    def set(self, element):
        if self._last < 0:
            raise _exc('java.lang.IllegalStateException')
        self._check()
        self._owner.set(self._last, element)

    def add(self, element):
        self._check()
        self._owner.add(self._cursor, element)
        self._cursor += 1
        self._last = -1
        self._expected = self._owner._modification()

    def forEachRemaining(self, action):
        while self.hasNext():
            _call(action, self.next(), method='accept')

    def __iter__(self):
        return self

    def __next__(self):
        if not self.hasNext():
            raise StopIteration
        return self.next()


def _mutating(name):
    original = getattr(list, name)

    def method(self, *arguments, **keywords):
        self._mod += 1
        return original(self, *arguments, **keywords)
    method.__name__ = name
    return method


class ArrayList(list, _ListMethods, JavaObject, metaclass=JavaType):
    _mod = 0

    def __init__(self, source=None, *extra):
        if extra:
            source = (source,) + extra
        list.__init__(self, _source_items(source))
        self._mod = 0

    append = _mutating('append')
    extend = _mutating('extend')
    insert = _mutating('insert')
    pop = _mutating('pop')
    __delitem__ = _mutating('__delitem__')
    __iadd__ = _mutating('__iadd__')
    __imul__ = _mutating('__imul__')
    reverse = _mutating('reverse')

    def __setitem__(self, index, value):
        if isinstance(index, slice):
            self._mod += 1
        list.__setitem__(self, index, value)

    def _modification(self):
        return self._mod

    def _remove_at(self, index):
        self._check_element(index)
        self._mod += 1
        return list.pop(self, index)

    def add(self, *args):
        if len(args) == 1:
            self._mod += 1
            list.append(self, args[0])
            return True
        index, element = args
        self._check_position(int(index))
        self._mod += 1
        list.insert(self, int(index), element)

    def addAll(self, *args):
        if len(args) == 1:
            items = list(_source_items(args[0]))
            self._mod += 1
            list.extend(self, items)
            return len(items) != 0
        index, items = args
        self._check_position(int(index))
        items = list(_source_items(items))
        self._mod += 1
        list.__setitem__(self, slice(int(index), int(index)), items)
        return len(items) != 0

    def get(self, index):
        index = int(index)
        self._check_element(index)
        return list.__getitem__(self, index)

    def set(self, index, element):
        index = int(index)
        self._check_element(index)
        previous = list.__getitem__(self, index)
        list.__setitem__(self, index, element)
        return previous

    def remove(self, *args):
        if not args:
            return self.removeFirst()
        element = args[0]
        if is_index(element):
            return self._remove_at(int(element))
        index = self.indexOf(element)
        if index < 0:
            return False
        self._remove_at(index)
        return True

    def removeIf(self, predicate):
        kept = [element for element in self if not _call(predicate, element, method='test')]
        if len(kept) == len(self):
            return False
        self._mod += 1
        list.__setitem__(self, slice(None), kept)
        return True

    def clear(self):
        self._mod += 1
        list.clear(self)

    def subList(self, start, end):
        start = int(start)
        end = int(end)
        if start < 0 or end > len(self) or start > end:
            raise _exc('java.lang.IndexOutOfBoundsException', 'fromIndex: %d, toIndex: %d, size: %d' % (start, end, len(self)))
        return _SubList(self, start, end - start)

    def sort(self, comparator=None, key=None, reverse=False):
        self._mod += 1
        if key is not None or reverse:
            list.sort(self, key=key, reverse=reverse)
        else:
            list.sort(self, key=comparator_key(comparator))

    def ensureCapacity(self, capacity):
        pass

    def trimToSize(self):
        pass

    def clone(self):
        return type(self)(list(self))

    def __copy__(self):
        return self.clone()

    __hash__ = None

    def __eq__(self, other):
        return list.__eq__(self, other)

    def __ne__(self, other):
        return list.__ne__(self, other)

    def __repr__(self):
        return self.toString()

    def __str__(self):
        return self.toString()


class _SubList(_ListMethods, JavaObject, metaclass=JavaType):
    def __init__(self, parent, offset, size):
        self._parent = parent
        self._offset = offset
        self._size = size
        self._expected = parent._modification()

    def _check_modification(self):
        if self._parent._modification() != self._expected:
            raise _exc('java.util.ConcurrentModificationException')

    def _modification(self):
        self._check_modification()
        return self._expected

    def __len__(self):
        self._check_modification()
        return self._size

    def __iter__(self):
        self._check_modification()
        return iter([self._parent.get(self._offset + index) for index in range(self._size)])

    def __getitem__(self, index):
        if isinstance(index, slice):
            return [self.get(item) for item in range(*index.indices(len(self)))]
        return self.get(index if index >= 0 else len(self) + index)

    def __setitem__(self, index, value):
        self.set(index if index >= 0 else len(self) + index, value)

    def __contains__(self, element):
        return self.contains(element)

    def get(self, index):
        index = int(index)
        self._check_element(index)
        return self._parent.get(self._offset + index)

    def set(self, index, element):
        index = int(index)
        self._check_element(index)
        return self._parent.set(self._offset + index, element)

    def add(self, *args):
        if len(args) == 1:
            index, element = len(self), args[0]
        else:
            index, element = int(args[0]), args[1]
        self._check_position(index)
        self._parent.add(self._offset + index, element)
        self._expected = self._parent._modification()
        self._size += 1
        return True if len(args) == 1 else None

    def _remove_at(self, index):
        self._check_element(index)
        value = self._parent._remove_at(self._offset + index)
        self._expected = self._parent._modification()
        self._size -= 1
        return value

    def remove(self, element):
        if is_index(element):
            return self._remove_at(int(element))
        index = self.indexOf(element)
        if index < 0:
            return False
        self._remove_at(index)
        return True

    def clear(self):
        while len(self):
            self._remove_at(len(self) - 1)

    def subList(self, start, end):
        if start < 0 or end > len(self) or start > end:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return _SubList(self, start, end - start)

    def sort(self, comparator=None):
        values = sorted(list(self), key=comparator_key(comparator))
        for index, value in enumerate(values):
            self.set(index, value)


class _DequeMethods(object):
    def _reject_null(self, element):
        if element is None and self._rejects_null:
            raise _exc('java.lang.NullPointerException')

    _rejects_null = False

    def addFirst(self, element):
        self._reject_null(element)
        self.add(0, element)

    def addLast(self, element):
        self._reject_null(element)
        self.add(element)

    def offerFirst(self, element):
        self.addFirst(element)
        return True

    def offerLast(self, element):
        self.addLast(element)
        return True

    def offer(self, element):
        return self.offerLast(element)

    def push(self, element):
        self.addFirst(element)

    def pop(self, *arguments):
        if arguments:
            return ArrayList.pop(self, *arguments)
        return self.removeFirst()

    def poll(self):
        return self.pollFirst()

    def pollFirst(self):
        return self._remove_at(0) if len(self) else None

    def pollLast(self):
        return self._remove_at(len(self) - 1) if len(self) else None

    def peek(self):
        return self.peekFirst()

    def peekFirst(self):
        return self.get(0) if len(self) else None

    def peekLast(self):
        return self.get(len(self) - 1) if len(self) else None

    def element(self):
        return self.getFirst()

    def removeFirstOccurrence(self, element):
        index = self.indexOf(element)
        if index < 0:
            return False
        self._remove_at(index)
        return True

    def removeLastOccurrence(self, element):
        index = self.lastIndexOf(element)
        if index < 0:
            return False
        self._remove_at(index)
        return True

    def descendingIterator(self):
        items = list(reversed(list(self)))
        return JavaIterator(items, lambda element, _index: self.removeLastOccurrence(element))


class LinkedList(_DequeMethods, ArrayList):
    pass


class ArrayDeque(_DequeMethods, ArrayList):
    _rejects_null = True

    def add(self, *args):
        if len(args) == 1:
            if args[0] is None:
                raise _exc('java.lang.NullPointerException')
            return ArrayList.add(self, args[0])
        return ArrayList.add(self, *args)


class Vector(ArrayList):
    def elementAt(self, index):
        return self.get(index)

    def firstElement(self):
        return self.getFirst()

    def lastElement(self):
        return self.getLast()

    def addElement(self, element):
        self.add(element)

    def removeElement(self, element):
        index = self.indexOf(element)
        if index < 0:
            return False
        self._remove_at(index)
        return True

    def removeElementAt(self, index):
        self._remove_at(index)

    def insertElementAt(self, element, index):
        self.add(index, element)

    def setElementAt(self, element, index):
        self.set(index, element)

    def removeAllElements(self):
        self.clear()

    def elements(self):
        return Enumeration(list(self))


class Stack(Vector):
    def push(self, element):
        self.add(element)
        return element

    def pop(self, *arguments):
        if arguments:
            return ArrayList.pop(self, *arguments)
        if not len(self):
            raise _exc('java.util.EmptyStackException')
        return self._remove_at(len(self) - 1)

    def peek(self):
        if not len(self):
            raise _exc('java.util.EmptyStackException')
        return self.get(len(self) - 1)

    def empty(self):
        return len(self) == 0

    def search(self, element):
        index = self.lastIndexOf(element)
        return len(self) - index if index >= 0 else -1


class CopyOnWriteArrayList(ArrayList):
    def iterator(self):
        return JavaIterator(list(self))

    def addIfAbsent(self, element):
        if self.contains(element):
            return False
        self.add(element)
        return True


class Enumeration(JavaObject, metaclass=JavaType):
    def __init__(self, items):
        self._items = list(items)
        self._index = 0

    def hasMoreElements(self):
        return self._index < len(self._items)

    def nextElement(self):
        if self._index >= len(self._items):
            raise _exc('java.util.NoSuchElementException')
        value = self._items[self._index]
        self._index += 1
        return value

    def asIterator(self):
        return JavaIterator(self._items[self._index:])

    def __iter__(self):
        while self.hasMoreElements():
            yield self.nextElement()


class MapEntry(JavaObject, metaclass=JavaType):
    def __init__(self, key, value, owner=None):
        self._key = key
        self._value = value
        self._map = owner

    def getKey(self):
        return self._key

    def getValue(self):
        if self._map is not None and self._map._has(self._key):
            self._value = self._map._lookup(self._key)
        return self._value

    def setValue(self, value):
        previous = self.getValue()
        if self._map is not None:
            self._map._store(self._key, value)
        self._value = value
        return previous

    def __hash__(self):
        return jhash(self._key) ^ jhash(self.getValue())

    def hashCode(self):
        return jhash(self._key) ^ jhash(self.getValue())

    def __eq__(self, other):
        return isinstance(other, ENTRY_TYPES) and jequals(other.getKey(), self._key) and jequals(other.getValue(), self.getValue())

    def equals(self, other):
        return self.__eq__(other)

    def toString(self):
        return '%s=%s' % (jstr(self._key), jstr(self.getValue()))

    def __iter__(self):
        yield self._key
        yield self.getValue()

    def __repr__(self):
        return self.toString()


class _SetMethods(_CollectionMethods):
    def hashCode(self):
        return _int32(sum(jhash(element) for element in self))

    def equals(self, other):
        if other is self:
            return True
        if not isinstance(other, SET_TYPES):
            return False
        return len(other) == len(self) and all(self.contains(element) for element in other)


class _KeySetView(_SetMethods, JavaObject, metaclass=JavaType):
    def __init__(self, owner, descending=False):
        self._map = owner
        self._descending = descending

    def _keys(self):
        keys = list(self._map._iter_keys())
        return keys[::-1] if self._descending else keys

    def __len__(self):
        return len(self._map)

    def __iter__(self):
        return iter(self._keys())

    def __contains__(self, key):
        return self._map._has(key)

    def contains(self, key):
        return self._map._has(key)

    def iterator(self):
        owner = self._map
        expected = [owner._modification()]
        iterator = JavaIterator(self._keys(), lambda key, _index: (owner._delete(key), expected.__setitem__(0, owner._modification())), lambda: owner._modification() == expected[0])
        return iterator

    def remove(self, key):
        if not self._map._has(key):
            return False
        self._map._delete(key)
        return True

    def add(self, element):
        raise _exc('java.lang.UnsupportedOperationException')

    def clear(self):
        self._map.clear()

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()

    def first(self):
        return self._map.firstKey()

    def last(self):
        return self._map.lastKey()

    def descendingIterator(self):
        return _KeySetView(self._map, not self._descending).iterator()


class _ValuesView(_CollectionMethods, JavaObject, metaclass=JavaType):
    def __init__(self, owner):
        self._map = owner

    def __len__(self):
        return len(self._map)

    def __iter__(self):
        owner = self._map
        return iter([owner._lookup(key) for key in list(owner._iter_keys())])

    def __contains__(self, element):
        return self.contains(element)

    def __getitem__(self, index):
        return list(self)[index]

    def iterator(self):
        owner = self._map
        keys = list(owner._iter_keys())
        expected = [owner._modification()]
        iterator = _MappedIterator(keys, owner._lookup, lambda key: (owner._delete(key), expected.__setitem__(0, owner._modification())), lambda: owner._modification() == expected[0])
        return iterator

    def remove(self, element):
        for key in list(self._map._iter_keys()):
            if jequals(element, self._map._lookup(key)):
                self._map._delete(key)
                return True
        return False

    def add(self, element):
        raise _exc('java.lang.UnsupportedOperationException')

    def clear(self):
        self._map.clear()


class _MappedIterator(JavaObject, metaclass=JavaType):
    def __init__(self, keys, mapper, remover, guard):
        self._keys = keys
        self._mapper = mapper
        self._remover = remover
        self._guard = guard
        self._index = 0
        self._last = None
        self._has_last = False

    def hasNext(self):
        return self._index < len(self._keys)

    def next(self):
        if not self._guard():
            raise _exc('java.util.ConcurrentModificationException')
        if self._index >= len(self._keys):
            raise _exc('java.util.NoSuchElementException')
        self._last = self._keys[self._index]
        self._has_last = True
        self._index += 1
        return self._mapper(self._last)

    def remove(self):
        if not self._has_last:
            raise _exc('java.lang.IllegalStateException')
        if not self._guard():
            raise _exc('java.util.ConcurrentModificationException')
        self._remover(self._last)
        self._has_last = False

    def forEachRemaining(self, action):
        while self.hasNext():
            _call(action, self.next(), method='accept')

    def __iter__(self):
        return self

    def __next__(self):
        if not self.hasNext():
            raise StopIteration
        return self.next()


class _EntrySetView(_SetMethods, JavaObject, metaclass=JavaType):
    def __init__(self, owner):
        self._map = owner

    def __len__(self):
        return len(self._map)

    def __iter__(self):
        owner = self._map
        return iter([MapEntry(key, owner._lookup(key), owner) for key in list(owner._iter_keys())])

    def __contains__(self, entry):
        return self.contains(entry)

    def contains(self, entry):
        if not isinstance(entry, MapEntry):
            return False
        key = entry.getKey()
        return self._map._has(key) and jequals(self._map._lookup(key), entry.getValue())

    def iterator(self):
        owner = self._map
        keys = list(owner._iter_keys())
        expected = [owner._modification()]
        return _MappedIterator(keys, lambda key: MapEntry(key, owner._lookup(key), owner), lambda key: (owner._delete(key), expected.__setitem__(0, owner._modification())), lambda: owner._modification() == expected[0])

    def remove(self, entry):
        if not self.contains(entry):
            return False
        self._map._delete(entry.getKey())
        return True

    def add(self, entry):
        raise _exc('java.lang.UnsupportedOperationException')

    def clear(self):
        self._map.clear()

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


_MISSING = object()


class _MapMethods(object):
    def _touch(self, key):
        pass

    def _after_insert(self):
        pass

    def size(self):
        return len(self)

    def isEmpty(self):
        return len(self) == 0

    def containsKey(self, key):
        return self._has(key)

    def containsValue(self, value):
        return any(jequals(value, self._lookup(key)) for key in list(self._iter_keys()))

    def get(self, key, default=None):
        if not self._has(key):
            return default
        self._touch(key)
        return self._lookup(key)

    def getOrDefault(self, key, default):
        return self.get(key, default)

    def put(self, key, value):
        if self._has(key):
            previous = self._lookup(key)
            self._store(key, value)
            self._touch(key)
            return previous
        self._store(key, value)
        self._after_insert()
        return None

    def putAll(self, other):
        for key, value in list(_map_items(other)):
            self.put(key, value)

    def putIfAbsent(self, key, value):
        current = self.get(key)
        if current is None:
            return self.put(key, value)
        return current

    def remove(self, key, *expected):
        if not self._has(key):
            return False if expected else None
        value = self._lookup(key)
        if expected:
            if not jequals(value, expected[0]):
                return False
            self._delete(key)
            return True
        self._delete(key)
        return value

    def replace(self, key, *arguments):
        if not self._has(key):
            return False if len(arguments) == 2 else None
        current = self._lookup(key)
        if len(arguments) == 2:
            if not jequals(current, arguments[0]):
                return False
            self._store(key, arguments[1])
            self._touch(key)
            return True
        self._store(key, arguments[0])
        self._touch(key)
        return current

    def replaceAll(self, function):
        for key in list(self._iter_keys()):
            self._store(key, _call(function, key, self._lookup(key), method='apply'))

    def computeIfAbsent(self, key, function):
        current = self.get(key)
        if current is not None:
            return current
        value = _call(function, key, method='apply')
        if value is not None:
            self.put(key, value)
        return value

    def computeIfPresent(self, key, function):
        current = self.get(key)
        if current is None:
            return None
        value = _call(function, key, current, method='apply')
        if value is None:
            self._delete(key)
        else:
            self._store(key, value)
        return value

    def compute(self, key, function):
        current = self.get(key)
        value = _call(function, key, current, method='apply')
        if value is None:
            if self._has(key):
                self._delete(key)
            return None
        self.put(key, value)
        return value

    def merge(self, key, value, function):
        if value is None:
            raise _exc('java.lang.NullPointerException')
        current = self.get(key)
        result = value if current is None else _call(function, current, value, method='apply')
        if result is None:
            self._delete(key)
        else:
            self.put(key, result)
        return result

    def forEach(self, action):
        for key in list(self._iter_keys()):
            _call(action, key, self._lookup(key), method='accept')

    def keySet(self):
        return _KeySetView(self)

    def navigableKeySet(self):
        return _KeySetView(self)

    def values(self):
        return _ValuesView(self)

    def entrySet(self):
        return _EntrySetView(self)

    def toString(self):
        parts = []
        for key in list(self._iter_keys()):
            value = self._lookup(key)
            parts.append('%s=%s' % ('(this Map)' if key is self else jstr(key), '(this Map)' if value is self else jstr(value)))
        return '{' + ', '.join(parts) + '}'

    def equals(self, other):
        if other is self:
            return True
        if not isinstance(other, MAP_TYPES) or len(other) != len(self):
            return False
        for key in list(self._iter_keys()):
            present = other.containsKey(key) if hasattr(other, 'containsKey') else key in other
            if not present or not jequals(self._lookup(key), other.get(key)):
                return False
        return True

    def hashCode(self):
        return _int32(sum(jhash(key) ^ jhash(self._lookup(key)) for key in list(self._iter_keys())))

    def __repr__(self):
        return self.toString()

    def __str__(self):
        return self.toString()


def is_comparator(value):
    if value is None or isinstance(value, (int, float, str, bytes)) or hasattr(value, '__iter__') or hasattr(value, 'iterator') or isinstance(value, collections.abc.Mapping):
        return False
    return callable(value) or hasattr(type(value), 'compare')


def _map_items(source):
    if source is None:
        return []
    if isinstance(source, _MapMethods):
        return [(key, source._lookup(key)) for key in list(source._iter_keys())]
    if isinstance(source, collections.abc.Mapping):
        return list(source.items())
    if hasattr(source, 'entrySet'):
        return [(entry.getKey(), entry.getValue()) for entry in source.entrySet()]
    return list(source)


class HashMap(_MapMethods, dict, JavaObject, metaclass=JavaType):
    _mod = 0

    def __init__(self, source=None, *extra, **keywords):
        dict.__init__(self)
        self._mod = 0
        if not isinstance(source, (int, float)) or isinstance(source, bool):
            for key, value in _map_items(source):
                dict.__setitem__(self, key, value)
        for key, value in keywords.items():
            dict.__setitem__(self, key, value)

    def _modification(self):
        return self._mod

    def _iter_keys(self):
        return dict.keys(self)

    def _has(self, key):
        return dict.__contains__(self, key)

    def _lookup(self, key):
        return dict.__getitem__(self, key)

    def _store(self, key, value):
        if not dict.__contains__(self, key):
            self._mod += 1
        dict.__setitem__(self, key, value)

    def _delete(self, key):
        self._mod += 1
        dict.__delitem__(self, key)

    def __setitem__(self, key, value):
        self._store(key, value)

    def __delitem__(self, key):
        self._delete(key)

    def pop(self, key, *default):
        if dict.__contains__(self, key):
            self._mod += 1
        return dict.pop(self, key, *default)

    def popitem(self):
        self._mod += 1
        return dict.popitem(self)

    def setdefault(self, key, default=None):
        if not dict.__contains__(self, key):
            self._mod += 1
        return dict.setdefault(self, key, default)

    def update(self, *arguments, **keywords):
        for key, value in dict(*arguments, **keywords).items():
            self._store(key, value)

    def clear(self):
        self._mod += 1
        dict.clear(self)

    def values(self):
        return _ValuesView(self)

    def clone(self):
        result = type(self).__new__(type(self))
        HashMap.__init__(result, self)
        return result

    def __copy__(self):
        return self.clone()

    __hash__ = None

    def __eq__(self, other):
        return dict.__eq__(self, other)

    def __ne__(self, other):
        return dict.__ne__(self, other)

    def __repr__(self):
        return self.toString()

    def __str__(self):
        return self.toString()


class LinkedHashMap(HashMap):
    def __init__(self, source=None, load_factor=None, access_order=False, *extra):
        HashMap.__init__(self, source)
        self._access_order = bool(access_order)

    def _touch(self, key):
        if getattr(self, '_access_order', False) and dict.__contains__(self, key):
            value = dict.pop(self, key)
            dict.__setitem__(self, key, value)
            self._mod += 1

    def _after_insert(self):
        if not len(self):
            return
        eldest_key = next(iter(dict.keys(self)))
        entry = MapEntry(eldest_key, dict.__getitem__(self, eldest_key), self)
        if self.removeEldestEntry(entry) and dict.__contains__(self, eldest_key):
            self._delete(eldest_key)

    def removeEldestEntry(self, eldest):
        return False

    def sequencedKeySet(self):
        return self.keySet()


class IdentityHashMap(_MapMethods, collections.abc.MutableMapping, JavaObject, metaclass=JavaABCMeta):
    def __init__(self, source=None):
        self._data = {}
        self._mod = 0
        if not isinstance(source, int) or isinstance(source, bool):
            for key, value in _map_items(source):
                self._store(key, value)

    def _modification(self):
        return self._mod

    def _iter_keys(self):
        return [pair[0] for pair in self._data.values()]

    def _has(self, key):
        return id(key) in self._data

    def _lookup(self, key):
        return self._data[id(key)][1]

    def _store(self, key, value):
        if id(key) not in self._data:
            self._mod += 1
        self._data[id(key)] = (key, value)

    def _delete(self, key):
        self._mod += 1
        del self._data[id(key)]

    def __getitem__(self, key):
        if id(key) not in self._data:
            raise KeyError(key)
        return self._lookup(key)

    def __setitem__(self, key, value):
        self._store(key, value)

    def __delitem__(self, key):
        if id(key) not in self._data:
            raise KeyError(key)
        self._delete(key)

    def __iter__(self):
        return iter(self._iter_keys())

    def __len__(self):
        return len(self._data)

    def clear(self):
        self._mod += 1
        self._data.clear()

    def values(self):
        return _ValuesView(self)

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class WeakHashMap(_MapMethods, collections.abc.MutableMapping, JavaObject, metaclass=JavaABCMeta):
    def __init__(self, source=None, *extra):
        self._weak = weakref.WeakKeyDictionary()
        self._strong = {}
        self._mod = 0
        if not isinstance(source, (int, float)) or isinstance(source, bool):
            for key, value in _map_items(source):
                self._store(key, value)

    def _modification(self):
        return self._mod

    def _bucket(self, key):
        try:
            weakref.ref(key)
            return self._weak
        except TypeError:
            return self._strong

    def _iter_keys(self):
        return list(self._weak.keys()) + list(self._strong.keys())

    def _has(self, key):
        return key in self._bucket(key)

    def _lookup(self, key):
        return self._bucket(key)[key]

    def _store(self, key, value):
        bucket = self._bucket(key)
        if key not in bucket:
            self._mod += 1
        bucket[key] = value

    def _delete(self, key):
        self._mod += 1
        del self._bucket(key)[key]

    def __getitem__(self, key):
        return self._lookup(key)

    def __setitem__(self, key, value):
        self._store(key, value)

    def __delitem__(self, key):
        self._delete(key)

    def __iter__(self):
        return iter(self._iter_keys())

    def __len__(self):
        return len(self._weak) + len(self._strong)

    def clear(self):
        self._mod += 1
        self._weak.clear()
        self._strong.clear()

    def values(self):
        return _ValuesView(self)

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class TreeMap(_MapMethods, collections.abc.MutableMapping, JavaObject, metaclass=JavaABCMeta):
    def __init__(self, source=None, *extra):
        self._keys = []
        self._values = []
        self._mod = 0
        self._comparator = None
        if is_comparator(source):
            self._comparator = source
            source = None
        elif isinstance(source, TreeMap):
            self._comparator = source._comparator
        self._compare = comparator_function(self._comparator)
        self._key = functools.cmp_to_key(self._compare)
        for key, value in _map_items(source):
            self.put(key, value)

    def comparator(self):
        return self._comparator

    def _modification(self):
        return self._mod

    def _find(self, key):
        if key is None and self._comparator is None:
            raise _exc('java.lang.NullPointerException')
        index = bisect.bisect_left(self._keys, self._key(key), key=self._key)
        found = index < len(self._keys) and self._compare(self._keys[index], key) == 0
        return index, found

    def _iter_keys(self):
        return list(self._keys)

    def _has(self, key):
        return self._find(key)[1]

    def _lookup(self, key):
        index, found = self._find(key)
        if not found:
            raise KeyError(key)
        return self._values[index]

    def _store(self, key, value):
        index, found = self._find(key)
        if found:
            self._values[index] = value
            return
        self._keys.insert(index, key)
        self._values.insert(index, value)
        self._mod += 1

    def _delete(self, key):
        index, found = self._find(key)
        if not found:
            raise KeyError(key)
        del self._keys[index]
        del self._values[index]
        self._mod += 1

    def __getitem__(self, key):
        return self._lookup(key)

    def __setitem__(self, key, value):
        self._store(key, value)

    def __delitem__(self, key):
        self._delete(key)

    def __iter__(self):
        return iter(list(self._keys))

    def __len__(self):
        return len(self._keys)

    def __contains__(self, key):
        return self._has(key)

    def clear(self):
        self._keys = []
        self._values = []
        self._mod += 1

    def values(self):
        return _ValuesView(self)

    def _entry(self, index):
        if 0 <= index < len(self._keys):
            return MapEntry(self._keys[index], self._values[index])
        return None

    def _key_at(self, index):
        return self._keys[index] if 0 <= index < len(self._keys) else None

    def firstKey(self):
        if not self._keys:
            raise _exc('java.util.NoSuchElementException')
        return self._keys[0]

    def lastKey(self):
        if not self._keys:
            raise _exc('java.util.NoSuchElementException')
        return self._keys[-1]

    def firstEntry(self):
        return self._entry(0)

    def lastEntry(self):
        return self._entry(len(self._keys) - 1)

    def pollFirstEntry(self):
        entry = self._entry(0)
        if entry is not None:
            self._delete(entry.getKey())
        return entry

    def pollLastEntry(self):
        entry = self._entry(len(self._keys) - 1)
        if entry is not None:
            self._delete(entry.getKey())
        return entry

    def _floor_index(self, key, inclusive):
        index, found = self._find(key)
        if found and inclusive:
            return index
        return index - 1

    def _ceiling_index(self, key, inclusive):
        index, found = self._find(key)
        if found and not inclusive:
            return index + 1
        return index

    def floorKey(self, key):
        return self._key_at(self._floor_index(key, True))

    def floorEntry(self, key):
        return self._entry(self._floor_index(key, True))

    def lowerKey(self, key):
        return self._key_at(self._floor_index(key, False))

    def lowerEntry(self, key):
        return self._entry(self._floor_index(key, False))

    def ceilingKey(self, key):
        return self._key_at(self._ceiling_index(key, True))

    def ceilingEntry(self, key):
        return self._entry(self._ceiling_index(key, True))

    def higherKey(self, key):
        return self._key_at(self._ceiling_index(key, False))

    def higherEntry(self, key):
        return self._entry(self._ceiling_index(key, False))

    def headMap(self, to_key, inclusive=False):
        return _SubMapView(self, None, False, to_key, bool(inclusive), False)

    def tailMap(self, from_key, inclusive=True):
        return _SubMapView(self, from_key, bool(inclusive), None, False, False)

    def subMap(self, from_key, *arguments):
        if len(arguments) == 1:
            return _SubMapView(self, from_key, True, arguments[0], False, False)
        from_inclusive, to_key, to_inclusive = arguments
        return _SubMapView(self, from_key, bool(from_inclusive), to_key, bool(to_inclusive), False)

    def descendingMap(self):
        return _SubMapView(self, None, False, None, False, True)

    def descendingKeySet(self):
        return _KeySetView(self, True)

    def clone(self):
        return TreeMap(self)

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class _SubMapView(_MapMethods, collections.abc.MutableMapping, JavaObject, metaclass=JavaABCMeta):
    def __init__(self, owner, low, low_inclusive, high, high_inclusive, descending):
        self._owner = owner
        self._low = low
        self._low_inclusive = low_inclusive
        self._high = high
        self._high_inclusive = high_inclusive
        self._descending = descending

    def _in_range(self, key):
        compare = self._owner._compare
        if self._low is not None:
            result = compare(key, self._low)
            if result < 0 or (result == 0 and not self._low_inclusive):
                return False
        if self._high is not None:
            result = compare(key, self._high)
            if result > 0 or (result == 0 and not self._high_inclusive):
                return False
        return True

    def _modification(self):
        return self._owner._modification()

    def _iter_keys(self):
        keys = [key for key in self._owner._iter_keys() if self._in_range(key)]
        return keys[::-1] if self._descending else keys

    def _has(self, key):
        return self._in_range(key) and self._owner._has(key)

    def _lookup(self, key):
        if not self._in_range(key):
            raise KeyError(key)
        return self._owner._lookup(key)

    def _store(self, key, value):
        if not self._in_range(key):
            raise _exc('java.lang.IllegalArgumentException', 'key out of range')
        self._owner._store(key, value)

    def _delete(self, key):
        self._owner._delete(key)

    def __getitem__(self, key):
        return self._lookup(key)

    def __setitem__(self, key, value):
        self._store(key, value)

    def __delitem__(self, key):
        if not self._has(key):
            raise KeyError(key)
        self._delete(key)

    def __iter__(self):
        return iter(self._iter_keys())

    def __len__(self):
        return len(self._iter_keys())

    def clear(self):
        for key in self._iter_keys():
            self._delete(key)

    def values(self):
        return _ValuesView(self)

    def firstKey(self):
        keys = self._iter_keys()
        if not keys:
            raise _exc('java.util.NoSuchElementException')
        return keys[0]

    def lastKey(self):
        keys = self._iter_keys()
        if not keys:
            raise _exc('java.util.NoSuchElementException')
        return keys[-1]

    def firstEntry(self):
        keys = self._iter_keys()
        return MapEntry(keys[0], self._lookup(keys[0])) if keys else None

    def lastEntry(self):
        keys = self._iter_keys()
        return MapEntry(keys[-1], self._lookup(keys[-1])) if keys else None

    def comparator(self):
        return self._owner.comparator()

    def descendingMap(self):
        return _SubMapView(self._owner, self._low, self._low_inclusive, self._high, self._high_inclusive, not self._descending)

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class _MapBackedSet(_SetMethods, collections.abc.MutableSet, JavaObject, metaclass=JavaABCMeta):
    _map_type = LinkedHashMap

    def __init__(self, source=None, *extra):
        self._map = self._new_map(source)
        if not is_comparator(source):
            for element in _source_items(source):
                self._map.put(element, True)

    def _new_map(self, source):
        return self._map_type()

    def _modification(self):
        return self._map._modification()

    def __contains__(self, element):
        return self._map._has(element)

    def __iter__(self):
        return iter(list(self._map._iter_keys()))

    def __len__(self):
        return len(self._map)

    def add(self, element):
        if self._map._has(element):
            return False
        self._map.put(element, True)
        return True

    def discard(self, element):
        if self._map._has(element):
            self._map._delete(element)

    def remove(self, element):
        if not self._map._has(element):
            return False
        self._map._delete(element)
        return True

    def contains(self, element):
        return self._map._has(element)

    def clear(self):
        self._map.clear()

    def iterator(self):
        return _KeySetView(self._map).iterator()

    def clone(self):
        return type(self)(list(self))

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class LinkedHashSet(_MapBackedSet):
    _map_type = LinkedHashMap


class TreeSet(_MapBackedSet):
    def _new_map(self, source):
        if is_comparator(source):
            return TreeMap(source)
        if isinstance(source, TreeSet):
            return TreeMap(source._map.comparator())
        return TreeMap()

    def comparator(self):
        return self._map.comparator()

    def first(self):
        return self._map.firstKey()

    def last(self):
        return self._map.lastKey()

    def floor(self, element):
        return self._map.floorKey(element)

    def ceiling(self, element):
        return self._map.ceilingKey(element)

    def lower(self, element):
        return self._map.lowerKey(element)

    def higher(self, element):
        return self._map.higherKey(element)

    def pollFirst(self):
        entry = self._map.pollFirstEntry()
        return entry.getKey() if entry is not None else None

    def pollLast(self):
        entry = self._map.pollLastEntry()
        return entry.getKey() if entry is not None else None

    def _from_map(self, view):
        result = TreeSet(self._map.comparator())
        result._map = view
        return result

    def headSet(self, to_element, inclusive=False):
        return self._from_map(self._map.headMap(to_element, inclusive))

    def tailSet(self, from_element, inclusive=True):
        return self._from_map(self._map.tailMap(from_element, inclusive))

    def subSet(self, from_element, *arguments):
        return self._from_map(self._map.subMap(from_element, *arguments))

    def descendingSet(self):
        return self._from_map(self._map.descendingMap())

    def descendingIterator(self):
        return _KeySetView(self._map, True).iterator()


class HashSet(_SetMethods, set, JavaObject, metaclass=JavaType):
    _mod = 0

    def __init__(self, source=None, *extra):
        set.__init__(self, _source_items(source))
        self._mod = 0

    def _modification(self):
        return self._mod

    def add(self, element):
        if set.__contains__(self, element):
            return False
        self._mod += 1
        set.add(self, element)
        return True

    def discard(self, element):
        if set.__contains__(self, element):
            self._mod += 1
        set.discard(self, element)

    def remove(self, element):
        if not set.__contains__(self, element):
            return False
        self._mod += 1
        set.discard(self, element)
        return True

    def contains(self, element):
        return set.__contains__(self, element)

    def update(self, *others):
        self._mod += 1
        set.update(self, *others)

    def pop(self):
        self._mod += 1
        return set.pop(self)

    def clear(self):
        self._mod += 1
        set.clear(self)

    def addAll(self, items):
        before = len(self)
        for element in list(_source_items(items)):
            self.add(element)
        return len(self) != before

    def removeIf(self, predicate):
        removed = [element for element in self if _call(predicate, element, method='test')]
        for element in removed:
            self.discard(element)
        return bool(removed)

    def iterator(self):
        expected = [self._mod]
        return JavaIterator(list(self), lambda element, _index: (self.discard(element), expected.__setitem__(0, self._mod)), lambda: self._mod == expected[0])

    def clone(self):
        return type(self)(list(self))

    def __copy__(self):
        return self.clone()

    __hash__ = None

    def __eq__(self, other):
        return set.__eq__(self, other)

    def __ne__(self, other):
        return set.__ne__(self, other)

    def __repr__(self):
        return self.toString()

    def __str__(self):
        return self.toString()


class PriorityQueue(_CollectionMethods, JavaObject, metaclass=JavaType):
    def __init__(self, *arguments):
        self._heap = []
        self._counter = itertools.count()
        self._comparator = None
        self._mod = 0
        source = None
        for argument in arguments:
            if isinstance(argument, int) and not isinstance(argument, bool):
                continue
            if isinstance(argument, PriorityQueue):
                self._comparator = argument._comparator
                source = list(argument)
            elif hasattr(argument, '__iter__') or hasattr(argument, 'iterator'):
                source = list(_source_items(argument))
                comparator = getattr(argument, 'comparator', None)
                if callable(comparator):
                    self._comparator = comparator()
            else:
                self._comparator = argument
        self._key = comparator_key(self._comparator)
        for element in source or ():
            self.add(element)

    def _modification(self):
        return self._mod

    def comparator(self):
        return self._comparator

    def add(self, element):
        if element is None:
            raise _exc('java.lang.NullPointerException')
        self._mod += 1
        heapq.heappush(self._heap, (self._key(element), next(self._counter), element))
        return True

    offer = add

    def peek(self):
        return self._heap[0][2] if self._heap else None

    def element(self):
        if not self._heap:
            raise _exc('java.util.NoSuchElementException')
        return self._heap[0][2]

    def poll(self):
        if not self._heap:
            return None
        self._mod += 1
        return heapq.heappop(self._heap)[2]

    def remove(self, *arguments):
        if not arguments:
            if not self._heap:
                raise _exc('java.util.NoSuchElementException')
            return self.poll()
        element = arguments[0]
        for index, item in enumerate(self._heap):
            if jequals(item[2], element):
                self._heap[index] = self._heap[-1]
                self._heap.pop()
                heapq.heapify(self._heap)
                self._mod += 1
                return True
        return False

    def __len__(self):
        return len(self._heap)

    def __iter__(self):
        return iter([item[2] for item in self._heap])

    def __contains__(self, element):
        return self.contains(element)

    def clear(self):
        self._heap = []
        self._mod += 1

    def iterator(self):
        expected = [self._mod]
        return JavaIterator([item[2] for item in self._heap], lambda element, _index: (self.remove(element), expected.__setitem__(0, self._mod)), lambda: self._mod == expected[0])


class _FixedSizeList(_ListMethods, collections.abc.MutableSequence, JavaObject, metaclass=JavaABCMeta):
    def __init__(self, array):
        self._array = array

    def _modification(self):
        return 0

    def __len__(self):
        return len(self._array)

    def __getitem__(self, index):
        return self._array[index]

    def __setitem__(self, index, value):
        self._array[index] = value

    def __delitem__(self, index):
        raise _exc('java.lang.UnsupportedOperationException')

    def insert(self, index, value):
        raise _exc('java.lang.UnsupportedOperationException')

    def __iter__(self):
        return iter(list(self._array))

    def get(self, index):
        self._check_element(int(index))
        return self._array[int(index)]

    def set(self, index, element):
        self._check_element(int(index))
        previous = self._array[int(index)]
        self._array[int(index)] = element
        return previous

    def add(self, *args):
        raise _exc('java.lang.UnsupportedOperationException')

    def remove(self, *args):
        raise _exc('java.lang.UnsupportedOperationException')

    def _remove_at(self, index):
        raise _exc('java.lang.UnsupportedOperationException')

    def clear(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def sort(self, comparator=None):
        values = sorted(list(self._array), key=comparator_key(comparator))
        for index, value in enumerate(values):
            self._array[index] = value

    def subList(self, start, end):
        if start < 0 or end > len(self) or start > end:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return _SubList(self, start, end - start)

    def toArray(self, *arguments):
        return object_array(list(self._array), arguments[0] if arguments else None)

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class _UnmodifiableCollection(_CollectionMethods, JavaObject, metaclass=JavaType):
    def __init__(self, source):
        self._source = source

    def _deny(self, *arguments, **keywords):
        raise _exc('java.lang.UnsupportedOperationException')

    add = addAll = remove = removeAll = retainAll = removeIf = clear = _deny
    put = putAll = putIfAbsent = replace = replaceAll = compute = computeIfAbsent = computeIfPresent = merge = _deny
    set = sort = addFirst = addLast = removeFirst = removeLast = _deny
    append = extend = insert = pop = discard = update = _deny

    def __len__(self):
        return len(self._source)

    def __iter__(self):
        return iter(list(self._source))

    def __contains__(self, element):
        return element in self._source

    def __getitem__(self, index):
        return self._source[index]

    def __setitem__(self, index, value):
        self._deny()

    def __delitem__(self, index):
        self._deny()

    def contains(self, element):
        return self._source.contains(element) if hasattr(self._source, 'contains') else element in self._source

    def iterator(self):
        return JavaIterator(list(self._source))

    def get(self, *arguments):
        return self._source.get(*arguments)

    def __getattr__(self, name):
        if name.startswith('__'):
            raise AttributeError(name)
        return getattr(self._source, name)

    def equals(self, other):
        return other is self or (self._source.equals(other) if hasattr(self._source, 'equals') else self._source == other)

    def hashCode(self):
        return self._source.hashCode() if hasattr(self._source, 'hashCode') else jhash(self._source)

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class UnmodifiableList(_UnmodifiableCollection, collections.abc.Sequence, metaclass=JavaABCMeta):
    def listIterator(self, index=0):
        return JavaIterator(list(self._source)[index:])

    def subList(self, start, end):
        return UnmodifiableList(self._source.subList(start, end))

    def indexOf(self, element):
        return self._source.indexOf(element)

    def lastIndexOf(self, element):
        return self._source.lastIndexOf(element)


class UnmodifiableSet(_UnmodifiableCollection, collections.abc.Set, metaclass=JavaABCMeta):
    pass


class UnmodifiableMap(_MapMethods, collections.abc.Mapping, JavaObject, metaclass=JavaABCMeta):
    def __init__(self, source):
        self._source = source

    def _deny(self, *arguments, **keywords):
        raise _exc('java.lang.UnsupportedOperationException')

    put = putAll = putIfAbsent = remove = replace = replaceAll = compute = computeIfAbsent = computeIfPresent = merge = clear = _deny
    _store = _delete = _deny

    def _modification(self):
        source = self._source
        return source._modification() if hasattr(source, '_modification') else 0

    def _iter_keys(self):
        source = self._source
        return source._iter_keys() if hasattr(source, '_iter_keys') else list(source.keys())

    def _has(self, key):
        source = self._source
        return source._has(key) if hasattr(source, '_has') else key in source

    def _lookup(self, key):
        source = self._source
        return source._lookup(key) if hasattr(source, '_lookup') else source[key]

    def __getitem__(self, key):
        return self._lookup(key)

    def __iter__(self):
        return iter(list(self._iter_keys()))

    def __len__(self):
        return len(self._source)

    def keySet(self):
        return UnmodifiableSet(_KeySetView(self))

    def values(self):
        return _UnmodifiableCollection(_ValuesView(self))

    def entrySet(self):
        return UnmodifiableSet(_EntrySetView(self))

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class _Synchronized(JavaObject, metaclass=JavaType):
    def __init__(self, source, lock=None):
        object.__setattr__(self, '_source', source)
        object.__setattr__(self, '_lock', lock if lock is not None else threading.RLock())

    def __getattr__(self, name):
        attribute = getattr(self._source, name)
        if not callable(attribute):
            return attribute
        lock = self._lock

        def locked(*arguments, **keywords):
            with lock:
                return attribute(*arguments, **keywords)
        return locked

    def __len__(self):
        with self._lock:
            return len(self._source)

    def __iter__(self):
        with self._lock:
            return iter(list(self._source))

    def __contains__(self, element):
        with self._lock:
            return element in self._source

    def __getitem__(self, index):
        with self._lock:
            return self._source[index]

    def __setitem__(self, index, value):
        with self._lock:
            self._source[index] = value

    def __delitem__(self, index):
        with self._lock:
            del self._source[index]

    def equals(self, other):
        with self._lock:
            return other is self or self._source.equals(other)

    def hashCode(self):
        with self._lock:
            return self._source.hashCode()

    def toString(self):
        with self._lock:
            return self._source.toString()

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class PythonListView(_FixedSizeList):
    def __delitem__(self, index):
        del self._array[index]

    def insert(self, index, value):
        self._array.insert(index, value)

    def add(self, *args):
        if len(args) == 1:
            self._array.append(args[0])
            return True
        index, element = args
        self._check_position(int(index))
        self._array.insert(int(index), element)

    def addAll(self, *args):
        if len(args) == 1:
            items = list(_source_items(args[0]))
            self._array.extend(items)
            return len(items) != 0
        index, items = args
        self._check_position(int(index))
        items = list(_source_items(items))
        self._array[int(index):int(index)] = items
        return len(items) != 0

    def remove(self, *args):
        if not args:
            return self.removeFirst()
        element = args[0]
        if is_index(element):
            return self._remove_at(int(element))
        index = self.indexOf(element)
        if index < 0:
            return False
        self._remove_at(index)
        return True

    def _remove_at(self, index):
        self._check_element(index)
        return self._array.pop(index)

    def removeIf(self, predicate):
        kept = [element for element in self._array if not _call(predicate, element, method='test')]
        if len(kept) == len(self._array):
            return False
        self._array[:] = kept
        return True

    def clear(self):
        del self._array[:]

    def iterator(self):
        return _ListIterator(self, 0)


class PythonSetView(_SetMethods, collections.abc.MutableSet, JavaObject, metaclass=JavaABCMeta):
    def __init__(self, source):
        self._set = source

    def _modification(self):
        return 0

    def __contains__(self, element):
        return element in self._set

    def __iter__(self):
        return iter(list(self._set))

    def __len__(self):
        return len(self._set)

    def add(self, element):
        if element in self._set:
            return False
        self._set.add(element)
        return True

    def discard(self, element):
        self._set.discard(element)

    def remove(self, element):
        if element not in self._set:
            return False
        self._set.discard(element)
        return True

    def contains(self, element):
        return element in self._set

    def clear(self):
        self._set.clear()

    def iterator(self):
        return JavaIterator(list(self._set), lambda element, _index: self._set.discard(element))

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class PythonMapView(_MapMethods, collections.abc.MutableMapping, JavaObject, metaclass=JavaABCMeta):
    def __init__(self, source):
        self._data = source

    def _modification(self):
        return 0

    def _iter_keys(self):
        return list(self._data.keys())

    def _has(self, key):
        return key in self._data

    def _lookup(self, key):
        return self._data[key]

    def _store(self, key, value):
        self._data[key] = value

    def _delete(self, key):
        del self._data[key]

    def __getitem__(self, key):
        return self._data[key]

    def __setitem__(self, key, value):
        self._data[key] = value

    def __delitem__(self, key):
        del self._data[key]

    def __iter__(self):
        return iter(self._iter_keys())

    def __len__(self):
        return len(self._data)

    def clear(self):
        self._data.clear()

    def values(self):
        return _ValuesView(self)

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return self.hashCode()


class PythonIteratorView(JavaObject, metaclass=JavaType):
    _EMPTY = object()

    def __init__(self, source):
        self._source = source
        self._pending = self._EMPTY

    def hasNext(self):
        if self._pending is self._EMPTY:
            try:
                self._pending = next(self._source)
            except StopIteration:
                return False
        return True

    def next(self):
        if not self.hasNext():
            raise _exc('java.util.NoSuchElementException')
        value = self._pending
        self._pending = self._EMPTY
        return value

    def remove(self):
        raise _exc('java.lang.UnsupportedOperationException', 'remove')

    def forEachRemaining(self, action):
        while self.hasNext():
            _call(action, self.next(), method='accept')

    def __iter__(self):
        return self

    def __next__(self):
        if not self.hasNext():
            raise StopIteration
        return self.next()


def python_view(value):
    cls = type(value)
    if cls is list:
        return PythonListView(value)
    if cls is tuple:
        return UnmodifiableList(value)
    if cls is dict:
        return PythonMapView(value)
    if cls is set:
        return PythonSetView(value)
    if cls is frozenset:
        return UnmodifiableSet(value)
    if isinstance(value, collections.abc.Iterator) and not hasattr(cls, 'hasNext'):
        return PythonIteratorView(value)
    if isinstance(value, collections.abc.Mapping) and not isinstance(value, _MapMethods):
        return UnmodifiableMap(value) if not isinstance(value, collections.abc.MutableMapping) else PythonMapView(value)
    return None


LIST_TYPES = (list, tuple, _SubList, _FixedSizeList, UnmodifiableList)
SET_TYPES = (set, frozenset, _SetMethods, UnmodifiableSet, collections.abc.Set)
MAP_TYPES = (dict, _MapMethods, collections.abc.Mapping)
COLLECTION_TYPES = (list, tuple, set, frozenset, _CollectionMethods, collections.abc.Collection)
ENTRY_TYPES = (MapEntry,)


def bind_interface(kind, cls):
    global LIST_TYPES, SET_TYPES, MAP_TYPES, COLLECTION_TYPES, ENTRY_TYPES
    if kind == 'list':
        LIST_TYPES += (cls,)
        COLLECTION_TYPES += (cls,)
    elif kind == 'set':
        SET_TYPES += (cls,)
        COLLECTION_TYPES += (cls,)
    elif kind == 'collection':
        COLLECTION_TYPES += (cls,)
    elif kind == 'map':
        MAP_TYPES += (cls,)
    elif kind == 'entry':
        ENTRY_TYPES += (cls,)
    else:
        raise ValueError(kind)


def is_list(value):
    return isinstance(value, LIST_TYPES) or (isinstance(value, _Synchronized) and is_list(value._source))


def is_set(value):
    return (isinstance(value, SET_TYPES) and not isinstance(value, collections.abc.Mapping)) or (isinstance(value, _Synchronized) and is_set(value._source))


def is_map(value):
    return isinstance(value, MAP_TYPES) or (isinstance(value, _Synchronized) and is_map(value._source))


def is_collection(value):
    if isinstance(value, (str, bytes, collections.abc.Mapping)) or isinstance(value, _MapMethods):
        return False
    return isinstance(value, COLLECTION_TYPES) or (isinstance(value, _Synchronized) and is_collection(value._source))


def fixed_size_list(array):
    return _FixedSizeList(array)


class Optional(JavaObject, metaclass=JavaType):
    def __init__(self, value=None):
        self._value = value

    @staticmethod
    def of(value):
        if value is None:
            raise _exc('java.lang.NullPointerException')
        return Optional(value)

    @staticmethod
    def ofNullable(value):
        return Optional(value)

    @staticmethod
    def empty():
        return Optional(None)

    def isPresent(self):
        return self._value is not None

    def isEmpty(self):
        return self._value is None

    def get(self):
        if self._value is None:
            raise _exc('java.util.NoSuchElementException', 'No value present')
        return self._value

    def orElse(self, other):
        return self._value if self._value is not None else other

    def orElseGet(self, supplier):
        return self._value if self._value is not None else _call(supplier, method='get')

    def orElseThrow(self, supplier=None):
        if self._value is not None:
            return self._value
        if supplier is None:
            raise _exc('java.util.NoSuchElementException', 'No value present')
        raise _call(supplier, method='get')

    def ifPresent(self, action):
        if self._value is not None:
            _call(action, self._value, method='accept')

    def ifPresentOrElse(self, action, empty_action):
        if self._value is not None:
            _call(action, self._value, method='accept')
        else:
            _call(empty_action, method='run')

    def map(self, function):
        if self._value is None:
            return self
        return Optional(_call(function, self._value, method='apply'))

    def flatMap(self, function):
        if self._value is None:
            return self
        result = _call(function, self._value, method='apply')
        if result is None:
            raise _exc('java.lang.NullPointerException')
        return result

    def filter(self, predicate):
        if self._value is None or _call(predicate, self._value, method='test'):
            return self
        return Optional(None)

    def or_(self, supplier):
        return self if self._value is not None else _call(supplier, method='get')

    def stream(self):
        from onegram import jstreams
        return jstreams.Stream.of_iterable([] if self._value is None else [self._value])

    def equals(self, other):
        return isinstance(other, Optional) and jequals(self._value, other._value)

    def hashCode(self):
        return jhash(self._value)

    def toString(self):
        return 'Optional[%s]' % jstr(self._value) if self._value is not None else 'Optional.empty'


setattr(Optional, 'or', Optional.or_)


def __getattr__(name):
    if name == 'JavaStream':
        from onegram import jstreams
        return jstreams.Stream.of_iterable
    if name == 'Collectors':
        from onegram import jstreams
        return jstreams.Collectors
    raise AttributeError(name)
