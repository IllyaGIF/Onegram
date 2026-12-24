import threading

from onegram import jcollections, jvm
from onegram.emulation.android_util import _aioobe, _element, arraycopy, binary_search
from onegram.emulation.java_lang_core import System, value_string
from onegram.emulation.java_util_collections import Collection, Iterator, Map, Set
from onegram.jcollections import _exc, _int32, jequals, jhash
from onegram.jvm import JavaObject, java_class

_BASE_SIZE = 4
_IMMUTABLE_HASHES = []


def _concurrent_modification():
    return _exc('java.util.ConcurrentModificationException')


def _key_equals(key, other):
    if isinstance(key, JavaObject):
        return bool(key.equals(other))
    return jequals(key, other)


def _search_hashes(hashes, size, hash_value):
    try:
        return binary_search(hashes, size, hash_value)
    except IndexError:
        raise _concurrent_modification()


def _deep_to_string(value, trail=()):
    java = getattr(type(value), '__javaclass__', None)
    if value is None or java is None or not java.isArray():
        return value_string(value)
    if java.getComponentType().isPrimitive():
        return '[' + ', '.join(value_string(item) for item in value) + ']'
    parts = []
    for item in value:
        item_java = getattr(type(item), '__javaclass__', None)
        if item_java is not None and item_java.isArray() and not item_java.getComponentType().isPrimitive():
            parts.append('[...]' if any(item is earlier for earlier in trail + (value,)) else _deep_to_string(item, trail + (value,)))
        else:
            parts.append(_deep_to_string(item, trail + (value,)))
    return '[' + ', '.join(parts) + ']'


def _items(collection):
    if collection is None:
        raise _exc('java.lang.NullPointerException')
    return list(jcollections._source_items(collection))


def _is_java_array(value):
    java = getattr(type(value), '__javaclass__', None)
    return java is not None and java.isArray()


def _object_array(values):
    return jvm.array_type('java.lang.Object')(values)


def _fill_array(target, values):
    if len(target) < len(values):
        target = jvm.array_type(type(target).__javaclass__.getComponentType())(len(values))
    for index, value in enumerate(values):
        target[index] = value
    if len(target) > len(values):
        target[len(values)] = None
    return target


def _to_array(collection, arguments, values):
    if not arguments:
        return _object_array(values())
    target = arguments[0]
    if target is None:
        raise _exc('java.lang.NullPointerException')
    if not _is_java_array(target):
        return collection.toArray(jcollections._call(target, 0, method='apply'))
    return _fill_array(target, values())


def _contains_all(collection, other):
    for item in _items(other):
        if not collection.contains(item):
            return False
    return True


def _equals_set(collection, other):
    if collection is other:
        return True
    if not jvm.find_class('java.util.Set').isInstance(other):
        return False
    try:
        return collection.size() == other.size() and collection.containsAll(other)
    except (jvm.require_class('java.lang.NullPointerException')._python_class, jvm.require_class('java.lang.ClassCastException')._python_class):
        return False


def _contains_all_keys(owner, collection):
    for item in _items(collection):
        if not owner.containsKey(item):
            return False
    return True


def _remove_all_keys(owner, collection):
    size = owner.size()
    for item in _items(collection):
        owner.remove(item)
    return size != owner.size()


def _retain_all_keys(owner, collection):
    size = owner.size()
    iterator = owner.keySet().iterator()
    while iterator.hasNext():
        if not collection.contains(iterator.next()):
            iterator.remove()
    return size != owner.size()


class _ArrayIterator(Iterator):
    def __init__(self, collections, offset):
        self._collections = collections
        self._offset = offset
        self._size = collections._size()
        self._index = 0
        self._can_remove = False

    def hasNext(self):
        return self._index < self._size

    def next(self):
        if not self.hasNext():
            raise _exc('java.util.NoSuchElementException')
        result = self._collections._entry(self._index, self._offset)
        self._index += 1
        self._can_remove = True
        return result

    def remove(self):
        if not self._can_remove:
            raise _exc('java.lang.IllegalStateException')
        self._index -= 1
        self._size -= 1
        self._can_remove = False
        self._collections._remove_at(self._index)


def _retained(iterator):
    if not iterator._valid:
        raise _exc('java.lang.IllegalStateException', 'This container does not support retaining Map.Entry objects')


class _MapIterator(Iterator, Map.Entry):
    def __init__(self, collections):
        self._collections = collections
        self._end = collections._size() - 1
        self._index = -1
        self._valid = False

    def hasNext(self):
        return self._index < self._end

    def next(self):
        if not self.hasNext():
            raise _exc('java.util.NoSuchElementException')
        self._index += 1
        self._valid = True
        return self

    def remove(self):
        if not self._valid:
            raise _exc('java.lang.IllegalStateException')
        self._collections._remove_at(self._index)
        self._index -= 1
        self._end -= 1
        self._valid = False

    def getKey(self):
        _retained(self)
        return self._collections._entry(self._index, 0)

    def getValue(self):
        _retained(self)
        return self._collections._entry(self._index, 1)

    def setValue(self, value):
        _retained(self)
        return self._collections._set_value(self._index, value)

    def equals(self, other):
        _retained(self)
        if not jvm.find_class('java.util.Map$Entry').isInstance(other):
            return False
        return jequals(other.getKey(), self._collections._entry(self._index, 0)) and jequals(other.getValue(), self._collections._entry(self._index, 1))

    def hashCode(self):
        _retained(self)
        return jhash(self._collections._entry(self._index, 0)) ^ jhash(self._collections._entry(self._index, 1))

    def toString(self):
        return value_string(self.getKey()) + '=' + value_string(self.getValue())


class _EntrySet(Set):
    def __init__(self, collections):
        self._collections = collections

    def add(self, entry):
        raise _exc('java.lang.UnsupportedOperationException')

    def addAll(self, collection):
        size = self._collections._size()
        for entry in _items(collection):
            self._collections._put(entry.getKey(), entry.getValue())
        return size != self._collections._size()

    def clear(self):
        self._collections._clear()

    def contains(self, entry):
        if not jvm.find_class('java.util.Map$Entry').isInstance(entry):
            return False
        index = self._collections._index_of_key(entry.getKey())
        if index < 0:
            return False
        return jequals(self._collections._entry(index, 1), entry.getValue())

    def containsAll(self, collection):
        return _contains_all(self, collection)

    def isEmpty(self):
        return self._collections._size() == 0

    def iterator(self):
        return _MapIterator(self._collections)

    def remove(self, entry):
        raise _exc('java.lang.UnsupportedOperationException')

    def removeAll(self, collection):
        raise _exc('java.lang.UnsupportedOperationException')

    def retainAll(self, collection):
        raise _exc('java.lang.UnsupportedOperationException')

    def size(self):
        return self._collections._size()

    def toArray(self, *arguments):
        raise _exc('java.lang.UnsupportedOperationException')

    def equals(self, other):
        return _equals_set(self, other)

    def hashCode(self):
        result = 0
        for index in range(self._collections._size() - 1, -1, -1):
            result = _int32(result + (jhash(self._collections._entry(index, 0)) ^ jhash(self._collections._entry(index, 1))))
        return result


class _KeySet(Set):
    def __init__(self, collections):
        self._collections = collections

    def add(self, key):
        raise _exc('java.lang.UnsupportedOperationException')

    def addAll(self, collection):
        raise _exc('java.lang.UnsupportedOperationException')

    def clear(self):
        self._collections._clear()

    def contains(self, key):
        return self._collections._index_of_key(key) >= 0

    def containsAll(self, collection):
        return _contains_all_keys(self._collections._map(), collection)

    def isEmpty(self):
        return self._collections._size() == 0

    def iterator(self):
        return _ArrayIterator(self._collections, 0)

    def remove(self, key):
        index = self._collections._index_of_key(key)
        if index >= 0:
            self._collections._remove_at(index)
            return True
        return False

    def removeAll(self, collection):
        return _remove_all_keys(self._collections._map(), collection)

    def retainAll(self, collection):
        return _retain_all_keys(self._collections._map(), collection)

    def size(self):
        return self._collections._size()

    def toArray(self, *arguments):
        return _to_array(self, arguments, lambda: self._collections._values_at(0))

    def equals(self, other):
        return _equals_set(self, other)

    def hashCode(self):
        result = 0
        for index in range(self._collections._size() - 1, -1, -1):
            result = _int32(result + jhash(self._collections._entry(index, 0)))
        return result


class _ValuesCollection(Collection):
    def __init__(self, collections):
        self._collections = collections

    def add(self, value):
        raise _exc('java.lang.UnsupportedOperationException')

    def addAll(self, collection):
        raise _exc('java.lang.UnsupportedOperationException')

    def clear(self):
        self._collections._clear()

    def contains(self, value):
        return self._collections._index_of_value(value) >= 0

    def containsAll(self, collection):
        return _contains_all(self, collection)

    def isEmpty(self):
        return self._collections._size() == 0

    def iterator(self):
        return _ArrayIterator(self._collections, 1)

    def remove(self, value):
        index = self._collections._index_of_value(value)
        if index >= 0:
            self._collections._remove_at(index)
            return True
        return False

    def _remove_matching(self, collection, keep):
        size = self._collections._size()
        changed = False
        index = 0
        while index < size:
            if bool(collection.contains(self._collections._entry(index, 1))) != keep:
                self._collections._remove_at(index)
                index -= 1
                size -= 1
                changed = True
            index += 1
        return changed

    def removeAll(self, collection):
        return self._remove_matching(collection, False)

    def retainAll(self, collection):
        return self._remove_matching(collection, True)

    def size(self):
        return self._collections._size()

    def toArray(self, *arguments):
        return _to_array(self, arguments, lambda: self._collections._values_at(1))


jvm.register(_ArrayIterator, 'android.util.MapCollections$ArrayIterator')
jvm.register(_MapIterator, 'android.util.MapCollections$MapIterator')
jvm.register(_EntrySet, 'android.util.MapCollections$EntrySet')
jvm.register(_KeySet, 'android.util.MapCollections$KeySet')
jvm.register(_ValuesCollection, 'android.util.MapCollections$ValuesCollection')


class _MapCollections(object):
    def __init__(self, owner):
        self._owner = owner
        self._entry_set = None
        self._key_set = None
        self._values = None

    def entry_set(self):
        if self._entry_set is None:
            self._entry_set = _EntrySet(self)
        return self._entry_set

    def key_set(self):
        if self._key_set is None:
            self._key_set = _KeySet(self)
        return self._key_set

    def values(self):
        if self._values is None:
            self._values = _ValuesCollection(self)
        return self._values

    def _values_at(self, offset):
        return [self._entry(index, offset) for index in range(self._size())]

    def _size(self):
        return self._owner._size_value

    def _remove_at(self, index):
        self._owner.removeAt(index)

    def _clear(self):
        self._owner.clear()


class _ArrayMapCollections(_MapCollections):
    def _entry(self, index, offset):
        return _element(self._owner._array, (index << 1) + offset)

    def _index_of_key(self, key):
        return self._owner.indexOfKey(key)

    def _index_of_value(self, value):
        return self._owner.indexOfValue(value)

    def _map(self):
        return self._owner

    def _put(self, key, value):
        self._owner.put(key, value)

    def _set_value(self, index, value):
        return self._owner.setValueAt(index, value)


class _ArraySetCollections(_MapCollections):
    def _entry(self, index, offset):
        return _element(self._owner._array, index)

    def _index_of_key(self, key):
        return self._owner.indexOf(key)

    def _index_of_value(self, value):
        return self._owner.indexOf(value)

    def _map(self):
        raise _exc('java.lang.UnsupportedOperationException', 'not a map')

    def _put(self, key, value):
        self._owner.add(key)

    def _set_value(self, index, value):
        raise _exc('java.lang.UnsupportedOperationException', 'not a map')


def _hash_of(container, key):
    if key is None:
        return 0
    return System.identityHashCode(key) if container._identity else jhash(key)


@java_class('android.util.ArrayMap')
class ArrayMap(Map):
    def __init__(self, *arguments):
        self._identity = False
        self._collections = None
        self._size_value = 0
        self._hashes = []
        self._array = []
        if len(arguments) == 1 and (arguments[0] is None or isinstance(arguments[0], ArrayMap)):
            if arguments[0] is not None:
                self.putAll(arguments[0])
            return
        capacity = int(arguments[0]) if arguments else 0
        self._identity = bool(arguments[1]) if len(arguments) > 1 else False
        if capacity < 0:
            self._hashes = _IMMUTABLE_HASHES
        elif capacity > 0:
            self._alloc(capacity)

    def _index_of(self, key, hash_value):
        size = self._size_value
        if size == 0:
            return ~0
        index = _search_hashes(self._hashes, size, hash_value)
        if index < 0:
            return index
        if _key_equals(key, self._array[index << 1]):
            return index
        end = index + 1
        while end < size and self._hashes[end] == hash_value:
            if _key_equals(key, self._array[end << 1]):
                return end
            end += 1
        position = index - 1
        while position >= 0 and self._hashes[position] == hash_value:
            if _key_equals(key, self._array[position << 1]):
                return position
            position -= 1
        return ~end

    def _index_of_null(self):
        size = self._size_value
        if size == 0:
            return ~0
        index = _search_hashes(self._hashes, size, 0)
        if index < 0:
            return index
        if self._array[index << 1] is None:
            return index
        end = index + 1
        while end < size and self._hashes[end] == 0:
            if self._array[end << 1] is None:
                return end
            end += 1
        position = index - 1
        while position >= 0 and self._hashes[position] == 0:
            if self._array[position << 1] is None:
                return position
            position -= 1
        return ~end

    def _alloc(self, size):
        if self._hashes is _IMMUTABLE_HASHES:
            raise _exc('java.lang.UnsupportedOperationException', 'ArrayMap is immutable')
        self._hashes = [0] * size
        self._array = [None] * (size << 1)

    def clear(self):
        if self._size_value > 0:
            self._hashes = []
            self._array = []
            self._size_value = 0
        if self._size_value > 0:
            raise _concurrent_modification()

    def erase(self):
        if self._size_value > 0:
            for index in range(self._size_value << 1):
                self._array[index] = None
            self._size_value = 0

    def ensureCapacity(self, minimum):
        size = self._size_value
        if len(self._hashes) < int(minimum):
            hashes = self._hashes
            array = self._array
            self._alloc(int(minimum))
            if self._size_value > 0:
                arraycopy(hashes, 0, self._hashes, 0, size)
                arraycopy(array, 0, self._array, 0, size << 1)
        if self._size_value != size:
            raise _concurrent_modification()

    def containsKey(self, key):
        return self.indexOfKey(key) >= 0

    def indexOfKey(self, key):
        if key is None:
            return self._index_of_null()
        return self._index_of(key, _hash_of(self, key))

    def indexOfValue(self, value):
        limit = self._size_value * 2
        array = self._array
        for index in range(1, limit, 2):
            if value is None:
                if array[index] is None:
                    return index >> 1
            elif _key_equals(value, array[index]):
                return index >> 1
        return -1

    def containsValue(self, value):
        return self.indexOfValue(value) >= 0

    def get(self, key):
        index = self.indexOfKey(key)
        return self._array[(index << 1) + 1] if index >= 0 else None

    def keyAt(self, index):
        index = int(index)
        if index >= self._size_value:
            raise _aioobe(index)
        return _element(self._array, index << 1)

    def valueAt(self, index):
        index = int(index)
        if index >= self._size_value:
            raise _aioobe(index)
        return _element(self._array, (index << 1) + 1)

    def setValueAt(self, index, value):
        index = int(index)
        if index >= self._size_value:
            raise _aioobe(index)
        position = (index << 1) + 1
        old = _element(self._array, position)
        self._array[position] = value
        return old

    def isEmpty(self):
        return self._size_value <= 0

    def put(self, key, value):
        size = self._size_value
        if key is None:
            hash_value = 0
            index = self._index_of_null()
        else:
            hash_value = _hash_of(self, key)
            index = self._index_of(key, hash_value)
        if index >= 0:
            position = (index << 1) + 1
            old = self._array[position]
            self._array[position] = value
            return old
        index = ~index
        if size >= len(self._hashes):
            grown = size + (size >> 1) if size >= _BASE_SIZE * 2 else (_BASE_SIZE * 2 if size >= _BASE_SIZE else _BASE_SIZE)
            hashes = self._hashes
            array = self._array
            self._alloc(grown)
            if size != self._size_value:
                raise _concurrent_modification()
            if len(self._hashes) > 0:
                arraycopy(hashes, 0, self._hashes, 0, len(hashes))
                arraycopy(array, 0, self._array, 0, len(array))
        if index < size:
            arraycopy(self._hashes, index, self._hashes, index + 1, size - index)
            arraycopy(self._array, index << 1, self._array, (index + 1) << 1, (self._size_value - index) << 1)
        if size != self._size_value or index >= len(self._hashes):
            raise _concurrent_modification()
        self._hashes[index] = hash_value
        self._array[index << 1] = key
        self._array[(index << 1) + 1] = value
        self._size_value += 1
        return None

    def append(self, key, value):
        index = self._size_value
        hash_value = _hash_of(self, key)
        if index >= len(self._hashes):
            raise _exc('java.lang.IllegalStateException', 'Array is full')
        if index > 0 and self._hashes[index - 1] > hash_value:
            from onegram.emulation.android_util import Log
            error = jvm.require_class('java.lang.RuntimeException')._python_class('here')
            error.fillInStackTrace()
            Log.w('ArrayMap', 'New hash %d is before end of array hash %d at index %d' % (hash_value, self._hashes[index - 1], index), error)
            self.put(key, value)
            return
        self._size_value = index + 1
        self._hashes[index] = hash_value
        index <<= 1
        self._array[index] = key
        self._array[index + 1] = value

    def validate(self):
        size = self._size_value
        if size <= 1:
            return
        base_hash = self._hashes[0]
        base_index = 0
        for index in range(1, size):
            hash_value = self._hashes[index]
            if hash_value != base_hash:
                base_hash = hash_value
                base_index = index
                continue
            current = self._array[index << 1]
            for previous_index in range(index - 1, base_index - 1, -1):
                previous = self._array[previous_index << 1]
                if current is previous or (current is not None and previous is not None and _key_equals(current, previous)):
                    raise _exc('java.lang.IllegalArgumentException', 'Duplicate key in ArrayMap: ' + value_string(current))

    def putAll(self, source):
        if isinstance(source, ArrayMap):
            count = source._size_value
            self.ensureCapacity(self._size_value + count)
            if self._size_value == 0:
                if count > 0:
                    arraycopy(source._hashes, 0, self._hashes, 0, count)
                    arraycopy(source._array, 0, self._array, 0, count << 1)
                    self._size_value = count
            else:
                for index in range(count):
                    self.put(source.keyAt(index), source.valueAt(index))
            return
        if source is None:
            raise _exc('java.lang.NullPointerException')
        self.ensureCapacity(self._size_value + source.size())
        for entry in _items(source.entrySet()):
            self.put(entry.getKey(), entry.getValue())

    def remove(self, *arguments):
        if len(arguments) == 2:
            return Map.remove(self, *arguments)
        index = self.indexOfKey(arguments[0])
        if index >= 0:
            return self.removeAt(index)
        return None

    def removeAt(self, index):
        index = int(index)
        if index >= self._size_value:
            raise _aioobe(index)
        old = _element(self._array, (index << 1) + 1)
        size = self._size_value
        if size <= 1:
            self._hashes = []
            self._array = []
            remaining = 0
        else:
            remaining = size - 1
            if len(self._hashes) > _BASE_SIZE * 2 and self._size_value < len(self._hashes) // 3:
                grown = size + (size >> 1) if size > _BASE_SIZE * 2 else _BASE_SIZE * 2
                hashes = self._hashes
                array = self._array
                self._alloc(grown)
                if size != self._size_value:
                    raise _concurrent_modification()
                if index > 0:
                    arraycopy(hashes, 0, self._hashes, 0, index)
                    arraycopy(array, 0, self._array, 0, index << 1)
                if index < remaining:
                    arraycopy(hashes, index + 1, self._hashes, index, remaining - index)
                    arraycopy(array, (index + 1) << 1, self._array, index << 1, (remaining - index) << 1)
            else:
                if index < remaining:
                    arraycopy(self._hashes, index + 1, self._hashes, index, remaining - index)
                    arraycopy(self._array, (index + 1) << 1, self._array, index << 1, (remaining - index) << 1)
                self._array[remaining << 1] = None
                self._array[(remaining << 1) + 1] = None
        if size != self._size_value:
            raise _concurrent_modification()
        self._size_value = remaining
        return old

    def size(self):
        return self._size_value

    def equals(self, other):
        if self is other:
            return True
        if not jvm.find_class('java.util.Map').isInstance(other):
            return False
        if self.size() != other.size():
            return False
        try:
            for index in range(self._size_value):
                key = self.keyAt(index)
                mine = self.valueAt(index)
                theirs = other.get(key)
                if mine is None:
                    if theirs is not None or not other.containsKey(key):
                        return False
                elif not _key_equals(mine, theirs):
                    return False
        except (jvm.require_class('java.lang.NullPointerException')._python_class, jvm.require_class('java.lang.ClassCastException')._python_class):
            return False
        return True

    def hashCode(self):
        result = 0
        for index in range(self._size_value):
            result = _int32(result + (self._hashes[index] ^ jhash(self._array[(index << 1) + 1])))
        return result

    def toString(self):
        if self.isEmpty():
            return '{}'
        parts = []
        for index in range(self._size_value):
            key = self.keyAt(index)
            value = self.valueAt(index)
            parts.append(('(this Map)' if key is self else value_string(key)) + '=' + ('(this Map)' if value is self else _deep_to_string(value)))
        return '{' + ', '.join(parts) + '}'

    def _collection(self):
        if self._collections is None:
            self._collections = _ArrayMapCollections(self)
        return self._collections

    def containsAll(self, collection):
        return _contains_all_keys(self, collection)

    def forEach(self, action):
        if action is None:
            raise _exc('java.lang.NullPointerException', 'action must not be null')
        size = self._size_value
        for index in range(size):
            if size != self._size_value:
                raise _concurrent_modification()
            jcollections._call(action, self.keyAt(index), self.valueAt(index), method='accept')

    def removeAll(self, collection):
        return _remove_all_keys(self, collection)

    def replaceAll(self, function):
        if function is None:
            raise _exc('java.lang.NullPointerException', 'function must not be null')
        size = self._size_value
        try:
            for index in range(size):
                position = (index << 1) + 1
                self._array[position] = jcollections._call(function, self._array[index << 1], self._array[position], method='apply')
        except IndexError:
            raise _concurrent_modification()
        if size != self._size_value:
            raise _concurrent_modification()

    def retainAll(self, collection):
        return _retain_all_keys(self, collection)

    def entrySet(self):
        return self._collection().entry_set()

    def keySet(self):
        return self._collection().key_set()

    def values(self):
        return self._collection().values()


ArrayMap.EMPTY = ArrayMap(-1)


@java_class('android.util.ArraySet')
class ArraySet(Set):
    def __init__(self, *arguments):
        self._identity = False
        self._collections = None
        self._size_value = 0
        self._hashes = []
        self._array = []
        if not arguments:
            return
        source = arguments[0]
        if isinstance(source, int) and not isinstance(source, bool):
            self._identity = bool(arguments[1]) if len(arguments) > 1 else False
            if int(source) != 0:
                self._alloc(int(source))
            return
        if source is None:
            return
        if _is_java_array(source):
            for value in source:
                self.add(value)
            return
        self.addAll(source)

    def _binary_search(self, hash_value):
        return _search_hashes(self._hashes, self._size_value, hash_value)

    def _index_of(self, key, hash_value):
        size = self._size_value
        if size == 0:
            return ~0
        index = self._binary_search(hash_value)
        if index < 0:
            return index
        if _key_equals(key, self._array[index]):
            return index
        end = index + 1
        while end < size and self._hashes[end] == hash_value:
            if _key_equals(key, self._array[end]):
                return end
            end += 1
        position = index - 1
        while position >= 0 and self._hashes[position] == hash_value:
            if _key_equals(key, self._array[position]):
                return position
            position -= 1
        return ~end

    def _index_of_null(self):
        size = self._size_value
        if size == 0:
            return ~0
        index = self._binary_search(0)
        if index < 0:
            return index
        if self._array[index] is None:
            return index
        end = index + 1
        while end < size and self._hashes[end] == 0:
            if self._array[end] is None:
                return end
            end += 1
        position = index - 1
        while position >= 0 and self._hashes[position] == 0:
            if self._array[position] is None:
                return position
            position -= 1
        return ~end

    def _alloc(self, size):
        self._hashes = [0] * size
        self._array = [None] * size

    def clear(self):
        if self._size_value != 0:
            self._hashes = []
            self._array = []
            self._size_value = 0
        if self._size_value != 0:
            raise _concurrent_modification()

    def ensureCapacity(self, minimum):
        size = self._size_value
        if len(self._hashes) < int(minimum):
            hashes = self._hashes
            array = self._array
            self._alloc(int(minimum))
            if self._size_value > 0:
                arraycopy(hashes, 0, self._hashes, 0, self._size_value)
                arraycopy(array, 0, self._array, 0, self._size_value)
        if self._size_value != size:
            raise _concurrent_modification()

    def contains(self, key):
        return self.indexOf(key) >= 0

    def indexOf(self, key):
        if key is None:
            return self._index_of_null()
        return self._index_of(key, _hash_of(self, key))

    def valueAt(self, index):
        index = int(index)
        if index >= self._size_value:
            raise _aioobe(index)
        return self.valueAtUnchecked(index)

    def valueAtUnchecked(self, index):
        return _element(self._array, int(index))

    def isEmpty(self):
        return self._size_value <= 0

    def add(self, value):
        size = self._size_value
        if value is None:
            hash_value = 0
            index = self._index_of_null()
        else:
            hash_value = _hash_of(self, value)
            index = self._index_of(value, hash_value)
        if index >= 0:
            return False
        index = ~index
        if size >= len(self._hashes):
            grown = size + (size >> 1) if size >= _BASE_SIZE * 2 else (_BASE_SIZE * 2 if size >= _BASE_SIZE else _BASE_SIZE)
            hashes = self._hashes
            array = self._array
            self._alloc(grown)
            if size != self._size_value:
                raise _concurrent_modification()
            if len(self._hashes) > 0:
                arraycopy(hashes, 0, self._hashes, 0, len(hashes))
                arraycopy(array, 0, self._array, 0, len(array))
        if index < size:
            arraycopy(self._hashes, index, self._hashes, index + 1, size - index)
            arraycopy(self._array, index, self._array, index + 1, size - index)
        if size != self._size_value or index >= len(self._hashes):
            raise _concurrent_modification()
        self._hashes[index] = hash_value
        self._array[index] = value
        self._size_value += 1
        return True

    def append(self, value):
        size = self._size_value
        index = self._size_value
        hash_value = _hash_of(self, value)
        if index >= len(self._hashes):
            raise _exc('java.lang.IllegalStateException', 'Array is full')
        if index > 0 and self._hashes[index - 1] > hash_value:
            self.add(value)
            return
        if size != self._size_value:
            raise _concurrent_modification()
        self._size_value = index + 1
        self._hashes[index] = hash_value
        self._array[index] = value

    def addAll(self, source):
        if isinstance(source, ArraySet):
            count = source._size_value
            self.ensureCapacity(self._size_value + count)
            if self._size_value == 0:
                if count > 0:
                    arraycopy(source._hashes, 0, self._hashes, 0, count)
                    arraycopy(source._array, 0, self._array, 0, count)
                    if self._size_value != 0:
                        raise _concurrent_modification()
                    self._size_value = count
            else:
                for index in range(count):
                    self.add(source.valueAt(index))
            return None
        if source is None:
            raise _exc('java.lang.NullPointerException')
        self.ensureCapacity(self._size_value + source.size())
        added = False
        for value in _items(source):
            added = self.add(value) or added
        return added

    def remove(self, value):
        index = self.indexOf(value)
        if index >= 0:
            self.removeAt(index)
            return True
        return False

    def _should_shrink(self):
        return len(self._hashes) > _BASE_SIZE * 2 and self._size_value < len(self._hashes) // 3

    def _shrunken_size(self):
        return self._size_value + (self._size_value >> 1) if self._size_value > _BASE_SIZE * 2 else _BASE_SIZE * 2

    def removeAt(self, index):
        index = int(index)
        if index >= self._size_value:
            raise _aioobe(index)
        size = self._size_value
        old = _element(self._array, index)
        if size <= 1:
            self.clear()
            return old
        remaining = size - 1
        if self._should_shrink():
            grown = self._shrunken_size()
            hashes = self._hashes
            array = self._array
            self._alloc(grown)
            if index > 0:
                arraycopy(hashes, 0, self._hashes, 0, index)
                arraycopy(array, 0, self._array, 0, index)
            if index < remaining:
                arraycopy(hashes, index + 1, self._hashes, index, remaining - index)
                arraycopy(array, index + 1, self._array, index, remaining - index)
        else:
            if index < remaining:
                arraycopy(self._hashes, index + 1, self._hashes, index, remaining - index)
                arraycopy(self._array, index + 1, self._array, index, remaining - index)
            self._array[remaining] = None
        if size != self._size_value:
            raise _concurrent_modification()
        self._size_value = remaining
        return old

    def removeAll(self, source):
        if isinstance(source, ArraySet):
            size = self._size_value
            for index in range(source._size_value):
                self.remove(source.valueAt(index))
            return size != self._size_value
        removed = False
        for value in _items(source):
            removed = self.remove(value) or removed
        return removed

    def removeIf(self, predicate):
        if self._size_value == 0:
            return False
        replace_index = 0
        removed = 0
        for index in range(self._size_value):
            if jcollections._call(predicate, self._array[index], method='test'):
                removed += 1
            else:
                if replace_index != index:
                    self._array[replace_index] = self._array[index]
                    self._hashes[replace_index] = self._hashes[index]
                replace_index += 1
        if removed == 0:
            return False
        if removed == self._size_value:
            self.clear()
            return True
        self._size_value -= removed
        if self._should_shrink():
            grown = self._shrunken_size()
            hashes = self._hashes
            array = self._array
            self._alloc(grown)
            arraycopy(hashes, 0, self._hashes, 0, self._size_value)
            arraycopy(array, 0, self._array, 0, self._size_value)
        else:
            for index in range(self._size_value, len(self._array)):
                self._array[index] = None
        return True

    def size(self):
        return self._size_value

    def forEach(self, action):
        if action is None:
            raise _exc('java.lang.NullPointerException', 'action must not be null')
        index = 0
        while index < self._size_value:
            jcollections._call(action, self.valueAt(index), method='accept')
            index += 1

    def toArray(self, *arguments):
        return _to_array(self, arguments, lambda: self._array[:self._size_value])

    def equals(self, other):
        if self is other:
            return True
        if not jvm.find_class('java.util.Set').isInstance(other):
            return False
        if self.size() != other.size():
            return False
        try:
            for index in range(self._size_value):
                if not other.contains(self.valueAt(index)):
                    return False
        except (jvm.require_class('java.lang.NullPointerException')._python_class, jvm.require_class('java.lang.ClassCastException')._python_class):
            return False
        return True

    def hashCode(self):
        result = 0
        for index in range(self._size_value):
            result = _int32(result + self._hashes[index])
        return result

    def toString(self):
        if self.isEmpty():
            return '{}'
        parts = []
        for index in range(self._size_value):
            value = self.valueAt(index)
            parts.append('(this Set)' if value is self else value_string(value))
        return '{' + ', '.join(parts) + '}'

    def _collection(self):
        if self._collections is None:
            self._collections = _ArraySetCollections(self)
        return self._collections

    def iterator(self):
        return self._collection().key_set().iterator()

    def containsAll(self, collection):
        return _contains_all(self, collection)

    def retainAll(self, collection):
        removed = False
        for index in range(self._size_value - 1, -1, -1):
            if not collection.contains(self._array[index]):
                self.removeAt(index)
                removed = True
        return removed


@java_class('android.util.LruCache')
class LruCache(JavaObject):
    def __init__(self, max_size):
        max_size = int(max_size)
        if max_size <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'maxSize <= 0')
        self._max_size = max_size
        self._map = jcollections.LinkedHashMap(0, 0.75, True)
        self._lock = threading.RLock()
        self._size = 0
        self._put_count = 0
        self._create_count = 0
        self._eviction_count = 0
        self._hit_count = 0
        self._miss_count = 0

    def resize(self, max_size):
        max_size = int(max_size)
        if max_size <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'maxSize <= 0')
        with self._lock:
            self._max_size = max_size
        self.trimToSize(max_size)

    def get(self, key):
        if key is None:
            raise _exc('java.lang.NullPointerException', 'key == null')
        with self._lock:
            value = self._map.get(key)
            if value is not None:
                self._hit_count += 1
                return value
            self._miss_count += 1
        created = self.create(key)
        if created is None:
            return None
        with self._lock:
            self._create_count += 1
            value = self._map.put(key, created)
            if value is not None:
                self._map.put(key, value)
            else:
                self._size = _int32(self._size + self._safe_size_of(key, created))
        if value is not None:
            self.entryRemoved(False, key, created, value)
            return value
        self.trimToSize(self._max_size)
        return created

    def put(self, key, value):
        if key is None or value is None:
            raise _exc('java.lang.NullPointerException', 'key == null || value == null')
        with self._lock:
            self._put_count += 1
            self._size = _int32(self._size + self._safe_size_of(key, value))
            previous = self._map.put(key, value)
            if previous is not None:
                self._size = _int32(self._size - self._safe_size_of(key, previous))
        if previous is not None:
            self.entryRemoved(False, key, previous, value)
        self.trimToSize(self._max_size)
        return previous

    def trimToSize(self, max_size):
        max_size = int(max_size)
        while True:
            with self._lock:
                if self._size < 0 or (self._map.isEmpty() and self._size != 0):
                    raise _exc('java.lang.IllegalStateException', self.getClass().getName() + '.sizeOf() is reporting inconsistent results!')
                if self._size <= max_size:
                    break
                iterator = self._map.entrySet().iterator()
                if not iterator.hasNext():
                    break
                eldest = iterator.next()
                key = eldest.getKey()
                value = eldest.getValue()
                self._map.remove(key)
                self._size = _int32(self._size - self._safe_size_of(key, value))
                self._eviction_count += 1
            self.entryRemoved(True, key, value, None)

    def remove(self, key):
        if key is None:
            raise _exc('java.lang.NullPointerException', 'key == null')
        with self._lock:
            previous = self._map.remove(key)
            if previous is not None:
                self._size = _int32(self._size - self._safe_size_of(key, previous))
        if previous is not None:
            self.entryRemoved(False, key, previous, None)
        return previous

    def entryRemoved(self, evicted, key, old_value, new_value):
        pass

    def create(self, key):
        return None

    def _safe_size_of(self, key, value):
        result = int(self.sizeOf(key, value))
        if result < 0:
            raise _exc('java.lang.IllegalStateException', 'Negative size: %s=%s' % (value_string(key), value_string(value)))
        return result

    def sizeOf(self, key, value):
        return 1

    def evictAll(self):
        self.trimToSize(-1)

    def size(self):
        with self._lock:
            return self._size

    def maxSize(self):
        with self._lock:
            return self._max_size

    def hitCount(self):
        with self._lock:
            return self._hit_count

    def missCount(self):
        with self._lock:
            return self._miss_count

    def createCount(self):
        with self._lock:
            return self._create_count

    def putCount(self):
        with self._lock:
            return self._put_count

    def evictionCount(self):
        with self._lock:
            return self._eviction_count

    def snapshot(self):
        with self._lock:
            return jcollections.LinkedHashMap(self._map)

    def toString(self):
        with self._lock:
            accesses = self._hit_count + self._miss_count
            percent = 100 * self._hit_count // accesses if accesses != 0 else 0
            return 'LruCache[maxSize=%d,hits=%d,misses=%d,hitRate=%d%%]' % (self._max_size, self._hit_count, self._miss_count, percent)
