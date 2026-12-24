import collections
import heapq
import itertools
import threading

import time

from onegram import jcollections, jthreads, jvm
from onegram.emulation.java_util_concurrent import TimeUnit, await_condition
from onegram.jvm import JavaObject, java_class, java_interface

_INT_MAX = 2147483647


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _not_null(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


def _nanos(arguments):
    return arguments[1].toNanos(arguments[0])


_Queue = jvm.require_class('java.util.Queue')._python_class
_Deque = jvm.require_class('java.util.Deque')._python_class


@java_interface('java.util.concurrent.BlockingQueue')
class BlockingQueue(_Queue):
    pass


@java_interface('java.util.concurrent.BlockingDeque')
class BlockingDeque(BlockingQueue, _Deque):
    pass


@java_interface('java.util.concurrent.TransferQueue')
class TransferQueue(BlockingQueue):
    pass


class _Iterator(jcollections.JavaIterator):
    pass


class _ConcurrentCollection(jcollections._CollectionMethods, JavaObject):
    def _setup(self, capacity=_INT_MAX):
        self._items = collections.deque()
        self._capacity = capacity
        self._lock = threading.Condition(threading.RLock())

    def __len__(self):
        with self._lock:
            return len(self._items)

    def __iter__(self):
        with self._lock:
            return iter(list(self._items))

    def __contains__(self, element):
        return self.contains(element)

    def contains(self, element):
        if element is None:
            return False
        with self._lock:
            return any(jcollections.jequals(element, item) for item in self._items)

    def _remove_item(self, element, _index):
        with self._lock:
            for position, item in enumerate(self._items):
                if item is element:
                    del self._items[position]
                    self._lock.notify_all()
                    return

    def iterator(self):
        with self._lock:
            return jcollections.JavaIterator(list(self._items), self._remove_item)

    def remove(self, *arguments):
        if not arguments:
            with self._lock:
                if not self._items:
                    raise _exc('java.util.NoSuchElementException')
                value = self._items.popleft()
                self._lock.notify_all()
                return value
        element = arguments[0]
        if element is None:
            return False
        with self._lock:
            for position, item in enumerate(self._items):
                if jcollections.jequals(element, item):
                    del self._items[position]
                    self._lock.notify_all()
                    return True
            return False

    def clear(self):
        with self._lock:
            self._items.clear()
            self._lock.notify_all()

    def peek(self):
        with self._lock:
            return self._items[0] if self._items else None

    def element(self):
        value = self.peek()
        if value is None:
            raise _exc('java.util.NoSuchElementException')
        return value

    def add(self, element):
        if self.offer(element):
            return True
        raise _exc('java.lang.IllegalStateException', 'Queue full')

    def addAll(self, items):
        if items is self:
            raise _exc('java.lang.IllegalArgumentException')
        changed = False
        for item in list(jcollections._source_items(items)):
            changed = self.add(item) or changed
        return changed

    def removeIf(self, predicate):
        with self._lock:
            kept = [item for item in self._items if not jcollections._call(predicate, item, method='test')]
            changed = len(kept) != len(self._items)
            self._items = collections.deque(kept)
            if changed:
                self._lock.notify_all()
            return changed

    def toString(self):
        with self._lock:
            return '[' + ', '.join(jcollections.jstr(item) for item in self._items) + ']'


class _BlockingMethods(object):
    def remainingCapacity(self):
        with self._lock:
            return self._capacity - len(self._items)

    def offer(self, element, *arguments):
        _not_null(element)
        with self._lock:
            if arguments:
                if not await_condition(self._lock, lambda: len(self._items) < self._capacity, _nanos(arguments)):
                    return False
            elif len(self._items) >= self._capacity:
                return False
            self._items.append(element)
            self._lock.notify_all()
            return True

    def put(self, element):
        _not_null(element)
        with self._lock:
            await_condition(self._lock, lambda: len(self._items) < self._capacity)
            self._items.append(element)
            self._lock.notify_all()

    def take(self):
        with self._lock:
            await_condition(self._lock, lambda: len(self._items) > 0)
            value = self._items.popleft()
            self._lock.notify_all()
            return value

    def poll(self, *arguments):
        with self._lock:
            if arguments:
                if not await_condition(self._lock, lambda: len(self._items) > 0, _nanos(arguments)):
                    return None
            elif not self._items:
                return None
            value = self._items.popleft()
            self._lock.notify_all()
            return value

    def drainTo(self, target, maximum=_INT_MAX):
        _not_null(target)
        if target is self:
            raise _exc('java.lang.IllegalArgumentException')
        count = 0
        with self._lock:
            while self._items and count < int(maximum):
                target.add(self._items.popleft())
                count += 1
            if count:
                self._lock.notify_all()
        return count


@java_class('java.util.concurrent.LinkedBlockingQueue')
class LinkedBlockingQueue(_BlockingMethods, _ConcurrentCollection, BlockingQueue):
    def __init__(self, source=None):
        if isinstance(source, int) and not isinstance(source, bool):
            if source <= 0:
                raise _exc('java.lang.IllegalArgumentException')
            self._setup(int(source))
            return
        self._setup()
        if source is not None:
            for item in list(jcollections._source_items(source)):
                if len(self._items) >= self._capacity:
                    raise _exc('java.lang.IllegalStateException', 'Queue full')
                self._items.append(_not_null(item))


@java_class('java.util.concurrent.ArrayBlockingQueue')
class ArrayBlockingQueue(_BlockingMethods, _ConcurrentCollection, BlockingQueue):
    def __init__(self, capacity, fair=False, source=None):
        if int(capacity) <= 0:
            raise _exc('java.lang.IllegalArgumentException')
        self._setup(int(capacity))
        self._fair = bool(fair)
        if source is not None:
            for item in list(jcollections._source_items(source)):
                if len(self._items) >= self._capacity:
                    raise _exc('java.lang.IllegalArgumentException')
                self._items.append(_not_null(item))


class _DequeMethods(_BlockingMethods):
    def offerFirst(self, element, *arguments):
        _not_null(element)
        with self._lock:
            if arguments:
                if not await_condition(self._lock, lambda: len(self._items) < self._capacity, _nanos(arguments)):
                    return False
            elif len(self._items) >= self._capacity:
                return False
            self._items.appendleft(element)
            self._lock.notify_all()
            return True

    def offerLast(self, element, *arguments):
        return self.offer(element, *arguments)

    def addFirst(self, element):
        if not self.offerFirst(element):
            raise _exc('java.lang.IllegalStateException', 'Deque full')

    def addLast(self, element):
        if not self.offerLast(element):
            raise _exc('java.lang.IllegalStateException', 'Deque full')

    def putFirst(self, element):
        _not_null(element)
        with self._lock:
            await_condition(self._lock, lambda: len(self._items) < self._capacity)
            self._items.appendleft(element)
            self._lock.notify_all()

    def putLast(self, element):
        self.put(element)

    def takeFirst(self):
        return self.take()

    def takeLast(self):
        with self._lock:
            await_condition(self._lock, lambda: len(self._items) > 0)
            value = self._items.pop()
            self._lock.notify_all()
            return value

    def pollFirst(self, *arguments):
        return self.poll(*arguments)

    def pollLast(self, *arguments):
        with self._lock:
            if arguments:
                if not await_condition(self._lock, lambda: len(self._items) > 0, _nanos(arguments)):
                    return None
            elif not self._items:
                return None
            value = self._items.pop()
            self._lock.notify_all()
            return value

    def peekFirst(self):
        return self.peek()

    def peekLast(self):
        with self._lock:
            return self._items[-1] if self._items else None

    def getFirst(self):
        return self.element()

    def getLast(self):
        value = self.peekLast()
        if value is None:
            raise _exc('java.util.NoSuchElementException')
        return value

    def removeFirst(self):
        return self.remove()

    def removeLast(self):
        value = self.pollLast()
        if value is None:
            raise _exc('java.util.NoSuchElementException')
        return value

    def push(self, element):
        self.addFirst(element)

    def pop(self):
        return self.removeFirst()

    def removeFirstOccurrence(self, element):
        return self.remove(element)

    def removeLastOccurrence(self, element):
        if element is None:
            return False
        with self._lock:
            for position in range(len(self._items) - 1, -1, -1):
                if jcollections.jequals(element, self._items[position]):
                    del self._items[position]
                    self._lock.notify_all()
                    return True
            return False

    def descendingIterator(self):
        with self._lock:
            return jcollections.JavaIterator(list(reversed(self._items)), self._remove_item)


@java_class('java.util.concurrent.LinkedBlockingDeque')
class LinkedBlockingDeque(_DequeMethods, _ConcurrentCollection, BlockingDeque):
    def __init__(self, source=None):
        if isinstance(source, int) and not isinstance(source, bool):
            if source <= 0:
                raise _exc('java.lang.IllegalArgumentException')
            self._setup(int(source))
            return
        self._setup()
        for item in list(jcollections._source_items(source)):
            self._items.append(_not_null(item))


class _Unbounded(object):
    def remainingCapacity(self):
        return _INT_MAX


@java_class('java.util.concurrent.ConcurrentLinkedQueue')
class ConcurrentLinkedQueue(_DequeMethods, _ConcurrentCollection, _Queue):
    def __init__(self, source=None):
        self._setup()
        for item in list(jcollections._source_items(source)):
            self._items.append(_not_null(item))


@java_class('java.util.concurrent.ConcurrentLinkedDeque')
class ConcurrentLinkedDeque(_DequeMethods, _ConcurrentCollection, _Deque):
    def __init__(self, source=None):
        self._setup()
        for item in list(jcollections._source_items(source)):
            self._items.append(_not_null(item))


@java_class('java.util.concurrent.LinkedTransferQueue')
class LinkedTransferQueue(_BlockingMethods, _ConcurrentCollection, TransferQueue):
    def __init__(self, source=None):
        self._setup()
        self._waiting_consumers = 0
        for item in list(jcollections._source_items(source)):
            self._items.append(_not_null(item))

    def take(self):
        with self._lock:
            self._waiting_consumers += 1
            self._lock.notify_all()
            try:
                return _BlockingMethods.take(self)
            finally:
                self._waiting_consumers -= 1

    def poll(self, *arguments):
        with self._lock:
            self._waiting_consumers += 1
            self._lock.notify_all()
            try:
                return _BlockingMethods.poll(self, *arguments)
            finally:
                self._waiting_consumers -= 1

    def transfer(self, element):
        _not_null(element)
        with self._lock:
            marker = [element]
            self._items.append(element)
            self._lock.notify_all()
            await_condition(self._lock, lambda: not any(item is marker[0] for item in self._items))

    def tryTransfer(self, element, *arguments):
        _not_null(element)
        with self._lock:
            if not arguments:
                if self._waiting_consumers > 0:
                    self._items.append(element)
                    self._lock.notify_all()
                    return True
                return False
            self._items.append(element)
            self._lock.notify_all()
            delivered = await_condition(self._lock, lambda: not any(item is element for item in self._items), _nanos(arguments))
            if not delivered:
                for position, item in enumerate(self._items):
                    if item is element:
                        del self._items[position]
                        break
            return delivered

    def hasWaitingConsumer(self):
        return self._waiting_consumers > 0

    def getWaitingConsumerCount(self):
        return self._waiting_consumers


@java_class('java.util.concurrent.SynchronousQueue')
class SynchronousQueue(_ConcurrentCollection, BlockingQueue):
    def __init__(self, fair=False):
        self._setup(0)
        self._offered = collections.deque()
        self._takers = 0

    def __len__(self):
        return 0

    def __iter__(self):
        return iter(())

    def iterator(self):
        return jcollections.JavaIterator([])

    def isEmpty(self):
        return True

    def size(self):
        return 0

    def remainingCapacity(self):
        return 0

    def contains(self, element):
        return False

    def remove(self, *arguments):
        if not arguments:
            raise _exc('java.util.NoSuchElementException')
        return False

    def peek(self):
        return None

    def clear(self):
        pass

    def toArray(self, *arguments):
        return jcollections.object_array([], arguments[0] if arguments else None)

    def _handoff(self, element, nanos):
        slot = [element, False]
        with self._lock:
            self._offered.append(slot)
            self._lock.notify_all()
            try:
                await_condition(self._lock, lambda: slot[1], nanos)
            finally:
                if not slot[1] and slot in self._offered:
                    self._offered.remove(slot)
            return slot[1]

    def offer(self, element, *arguments):
        _not_null(element)
        if arguments:
            return self._handoff(element, _nanos(arguments))
        with self._lock:
            if self._takers <= len(self._offered):
                return False
            slot = [element, False]
            self._offered.append(slot)
            self._lock.notify_all()
            await_condition(self._lock, lambda: slot[1] or self._takers == 0, None, False)
            if not slot[1] and slot in self._offered:
                self._offered.remove(slot)
            return slot[1]

    def put(self, element):
        _not_null(element)
        self._handoff(element, None)

    def _receive(self, nanos, block):
        with self._lock:
            self._takers += 1
            self._lock.notify_all()
            try:
                if block:
                    if not await_condition(self._lock, lambda: bool(self._offered), nanos):
                        return None
                elif not self._offered:
                    return None
                slot = self._offered.popleft()
                slot[1] = True
                self._lock.notify_all()
                return slot[0]
            finally:
                self._takers -= 1
                self._lock.notify_all()

    def take(self):
        return self._receive(None, True)

    def poll(self, *arguments):
        if arguments:
            return self._receive(_nanos(arguments), True)
        return self._receive(None, False)

    def drainTo(self, target, maximum=_INT_MAX):
        count = 0
        while count < int(maximum):
            value = self.poll()
            if value is None:
                break
            target.add(value)
            count += 1
        return count

    def toString(self):
        return '[]'


class _HeapEntry(object):
    __slots__ = ('item', 'key', 'sequence')

    def __init__(self, item, key, sequence):
        self.item = item
        self.key = key
        self.sequence = sequence

    def __lt__(self, other):
        order = self.key(self.item, other.item)
        if order != 0:
            return order < 0
        return self.sequence < other.sequence


class _HeapQueue(_ConcurrentCollection):
    def _setup_heap(self, comparator=None):
        self._setup()
        self._heap = []
        self._counter = itertools.count()
        self._comparator = comparator
        function = jcollections.comparator_function(comparator) if comparator is not None else jcollections.natural_compare
        self._order = function

    def __len__(self):
        with self._lock:
            return len(self._heap)

    def __iter__(self):
        with self._lock:
            return iter([entry.item for entry in self._heap])

    def contains(self, element):
        if element is None:
            return False
        with self._lock:
            return any(jcollections.jequals(element, entry.item) for entry in self._heap)

    def _remove_item(self, element, _index):
        with self._lock:
            for position, entry in enumerate(self._heap):
                if entry.item is element:
                    self._heap.pop(position)
                    heapq.heapify(self._heap)
                    self._lock.notify_all()
                    return

    def iterator(self):
        with self._lock:
            return jcollections.JavaIterator([entry.item for entry in self._heap], self._remove_item)

    def _push(self, element):
        heapq.heappush(self._heap, _HeapEntry(element, self._order, next(self._counter)))
        self._lock.notify_all()

    def _pop(self):
        entry = heapq.heappop(self._heap)
        self._lock.notify_all()
        return entry.item

    def peek(self):
        with self._lock:
            return self._heap[0].item if self._heap else None

    def remove(self, *arguments):
        if not arguments:
            with self._lock:
                if not self._heap:
                    raise _exc('java.util.NoSuchElementException')
                return self._pop()
        element = arguments[0]
        if element is None:
            return False
        with self._lock:
            for position, entry in enumerate(self._heap):
                if jcollections.jequals(element, entry.item):
                    self._heap.pop(position)
                    heapq.heapify(self._heap)
                    self._lock.notify_all()
                    return True
            return False

    def clear(self):
        with self._lock:
            self._heap = []
            self._lock.notify_all()

    def removeIf(self, predicate):
        with self._lock:
            kept = [entry for entry in self._heap if not jcollections._call(predicate, entry.item, method='test')]
            changed = len(kept) != len(self._heap)
            self._heap = kept
            heapq.heapify(self._heap)
            return changed

    def offer(self, element, *arguments):
        _not_null(element)
        with self._lock:
            self._push(element)
            return True

    def put(self, element):
        self.offer(element)

    def remainingCapacity(self):
        return _INT_MAX

    def comparator(self):
        return self._comparator

    def _ready(self):
        return bool(self._heap)

    def take(self):
        with self._lock:
            await_condition(self._lock, self._ready)
            return self._pop()

    def poll(self, *arguments):
        with self._lock:
            if arguments:
                if not await_condition(self._lock, self._ready, _nanos(arguments)):
                    return None
            elif not self._ready():
                return None
            return self._pop()

    def drainTo(self, target, maximum=_INT_MAX):
        _not_null(target)
        if target is self:
            raise _exc('java.lang.IllegalArgumentException')
        count = 0
        with self._lock:
            while count < int(maximum) and self._ready():
                target.add(self._pop())
                count += 1
        return count

    def toString(self):
        with self._lock:
            return '[' + ', '.join(jcollections.jstr(entry.item) for entry in self._heap) + ']'


@java_class('java.util.concurrent.PriorityBlockingQueue')
class PriorityBlockingQueue(_HeapQueue, BlockingQueue):
    def __init__(self, *arguments):
        comparator = None
        source = None
        for argument in arguments:
            if isinstance(argument, int) and not isinstance(argument, bool):
                if argument < 1:
                    raise _exc('java.lang.IllegalArgumentException')
            elif jcollections.is_comparator(argument):
                comparator = argument
            elif argument is not None:
                source = argument
        if source is not None and comparator is None:
            comparator = getattr(source, 'comparator', lambda: None)() if hasattr(source, 'comparator') else None
        self._setup_heap(comparator)
        for item in list(jcollections._source_items(source)):
            self._push(_not_null(item))


def _expired(item):
    return item.getDelay(TimeUnit.NANOSECONDS) <= 0


class _DelayMethods(object):
    def _ready(self):
        return bool(self._heap) and _expired(self._heap[0].item)

    def _await_ready(self, nanos):
        deadline = None if nanos is None else _monotonic() + nanos
        while True:
            if self._ready():
                return True
            wait = None
            if self._heap:
                wait = max(0, self._heap[0].item.getDelay(TimeUnit.NANOSECONDS))
            if deadline is not None:
                remaining = deadline - _monotonic()
                if remaining <= 0:
                    return False
                wait = remaining if wait is None else min(wait, remaining)
            jthreads.wait_on(self._lock, (wait if wait is not None else 1000000000) / 1e9)

    def take(self):
        with self._lock:
            self._await_ready(None)
            return self._pop()

    def poll(self, *arguments):
        with self._lock:
            if arguments:
                if not self._await_ready(_nanos(arguments)):
                    return None
            elif not self._ready():
                return None
            return self._pop()

    def peek(self):
        with self._lock:
            return self._heap[0].item if self._heap else None


def _monotonic():
    return time.monotonic_ns()


@java_class('java.util.concurrent.DelayQueue')
class DelayQueue(_DelayMethods, _HeapQueue, BlockingQueue):
    def __init__(self, source=None):
        self._setup_heap(None)
        for item in list(jcollections._source_items(source)):
            self._push(_not_null(item))


class DelayedWorkQueue(_DelayMethods, _HeapQueue, BlockingQueue):
    def __init__(self):
        self._setup_heap(None)


jvm.bind(DelayedWorkQueue, 'java.util.concurrent.ScheduledThreadPoolExecutor$DelayedWorkQueue')


@java_class('java.util.concurrent.CopyOnWriteArraySet')
class CopyOnWriteArraySet(jcollections._SetMethods, JavaObject):
    def __init__(self, source=None):
        self._items = []
        self._lock = threading.RLock()
        for item in list(jcollections._source_items(source)):
            self.add(item)

    def __len__(self):
        return len(self._items)

    def __iter__(self):
        return iter(list(self._items))

    def __contains__(self, element):
        return self.contains(element)

    def contains(self, element):
        return any(jcollections.jequals(element, item) for item in self._items)

    def add(self, element):
        with self._lock:
            if self.contains(element):
                return False
            self._items = self._items + [element]
            return True

    def remove(self, element):
        with self._lock:
            for position, item in enumerate(self._items):
                if jcollections.jequals(element, item):
                    self._items = self._items[:position] + self._items[position + 1:]
                    return True
            return False

    def clear(self):
        with self._lock:
            self._items = []

    def iterator(self):
        return jcollections.JavaIterator(list(self._items))

    def removeIf(self, predicate):
        with self._lock:
            kept = [item for item in self._items if not jcollections._call(predicate, item, method='test')]
            changed = len(kept) != len(self._items)
            self._items = kept
            return changed

    def toString(self):
        return '[' + ', '.join(jcollections.jstr(item) for item in self._items) + ']'


@java_class('java.util.concurrent.ConcurrentSkipListMap')
class ConcurrentSkipListMap(jcollections.TreeMap):
    pass


@java_class('java.util.concurrent.ConcurrentSkipListSet')
class ConcurrentSkipListSet(jcollections.TreeSet):
    pass

