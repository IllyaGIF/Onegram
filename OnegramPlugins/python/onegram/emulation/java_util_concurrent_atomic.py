import threading

from onegram import jcollections, jvm
from onegram.emulation import java_lang_core as core
from onegram.jvm import JavaObject, java_class

_Number = jvm.require_class('java.lang.Number')._python_class


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _apply(function, method, *arguments):
    return jcollections._call(function, *arguments, method=method)


def same(left, right):
    if left is right:
        return True
    if isinstance(left, str) and isinstance(right, str):
        return left == right
    if isinstance(left, bool) or isinstance(right, bool):
        return False
    if isinstance(left, int) and isinstance(right, int):
        return left == right and -128 <= left <= 127
    return False


class _AtomicValue(JavaObject):
    _method = 'apply'
    _binary = 'apply'

    def _init_value(self, value):
        self._value = value
        self._lock = threading.Lock()

    def _coerce(self, value):
        return value

    def _equal(self, left, right):
        return left == right

    def get(self):
        return self._value

    def set(self, value):
        self._value = self._coerce(value)

    lazySet = set
    setPlain = set
    setOpaque = set
    setRelease = set
    getPlain = get
    getOpaque = get
    getAcquire = get

    def getAndSet(self, value):
        with self._lock:
            previous = self._value
            self._value = self._coerce(value)
            return previous

    def compareAndSet(self, expected, value):
        with self._lock:
            if self._equal(self._value, expected):
                self._value = self._coerce(value)
                return True
            return False

    weakCompareAndSet = compareAndSet
    weakCompareAndSetPlain = compareAndSet
    weakCompareAndSetVolatile = compareAndSet
    weakCompareAndSetAcquire = compareAndSet
    weakCompareAndSetRelease = compareAndSet

    def compareAndExchange(self, expected, value):
        with self._lock:
            previous = self._value
            if self._equal(previous, expected):
                self._value = self._coerce(value)
            return previous

    compareAndExchangeAcquire = compareAndExchange
    compareAndExchangeRelease = compareAndExchange

    def getAndUpdate(self, function):
        while True:
            previous = self._value
            updated = self._coerce(_apply(function, self._method, previous))
            with self._lock:
                if self._value is previous or self._equal(self._value, previous):
                    self._value = updated
                    return previous

    def updateAndGet(self, function):
        while True:
            previous = self._value
            updated = self._coerce(_apply(function, self._method, previous))
            with self._lock:
                if self._value is previous or self._equal(self._value, previous):
                    self._value = updated
                    return updated

    def getAndAccumulate(self, value, function):
        while True:
            previous = self._value
            updated = self._coerce(_apply(function, self._binary, previous, value))
            with self._lock:
                if self._value is previous or self._equal(self._value, previous):
                    self._value = updated
                    return previous

    def accumulateAndGet(self, value, function):
        while True:
            previous = self._value
            updated = self._coerce(_apply(function, self._binary, previous, value))
            with self._lock:
                if self._value is previous or self._equal(self._value, previous):
                    self._value = updated
                    return updated

    def toString(self):
        return core.value_string(self._value)


@java_class('java.util.concurrent.atomic.AtomicBoolean')
class AtomicBoolean(_AtomicValue, jvm.require_class('java.io.Serializable')._python_class):
    def __init__(self, value=False):
        self._init_value(bool(value))

    def _coerce(self, value):
        return bool(value)


class _AtomicIntegral(_AtomicValue, _Number):
    _bits = 32

    def _coerce(self, value):
        return core.wrap(int(value), self._bits)

    def getAndIncrement(self):
        return self.getAndAdd(1)

    def getAndDecrement(self):
        return self.getAndAdd(-1)

    def incrementAndGet(self):
        return self.addAndGet(1)

    def decrementAndGet(self):
        return self.addAndGet(-1)

    def getAndAdd(self, delta):
        with self._lock:
            previous = self._value
            self._value = core.wrap(previous + int(delta), self._bits)
            return previous

    def addAndGet(self, delta):
        with self._lock:
            self._value = core.wrap(self._value + int(delta), self._bits)
            return self._value

    def intValue(self):
        return core.wrap(self._value, 32)

    def longValue(self):
        return int(self._value)

    def shortValue(self):
        return core.wrap(self._value, 16)

    def byteValue(self):
        return core.wrap(self._value, 8)

    def floatValue(self):
        return core.Float32(core.float32(self._value))

    def doubleValue(self):
        return float(self._value)


@java_class('java.util.concurrent.atomic.AtomicInteger')
class AtomicInteger(_AtomicIntegral):
    _method = 'applyAsInt'
    _binary = 'applyAsInt'

    def __init__(self, value=0):
        self._init_value(core.wrap(int(value), 32))


@java_class('java.util.concurrent.atomic.AtomicLong')
class AtomicLong(_AtomicIntegral):
    _bits = 64
    _method = 'applyAsLong'
    _binary = 'applyAsLong'

    def __init__(self, value=0):
        self._init_value(core.wrap(int(value), 64))


@java_class('java.util.concurrent.atomic.AtomicReference')
class AtomicReference(_AtomicValue):
    def __init__(self, value=None):
        self._init_value(value)

    def _equal(self, left, right):
        return same(left, right)


class _AtomicArray(JavaObject):
    _method = 'apply'
    _binary = 'apply'

    def _init_array(self, source, default):
        if isinstance(source, int) and not isinstance(source, bool):
            self._values = [default] * int(source)
        else:
            if source is None:
                raise _exc('java.lang.NullPointerException')
            self._values = [self._coerce(value) for value in source]
        self._lock = threading.Lock()

    def _coerce(self, value):
        return value

    def _equal(self, left, right):
        return left == right

    def _index(self, index):
        index = int(index)
        if index < 0 or index >= len(self._values):
            raise _exc('java.lang.IndexOutOfBoundsException', 'index %d' % index)
        return index

    def length(self):
        return len(self._values)

    def get(self, index):
        return self._values[self._index(index)]

    getPlain = getOpaque = getAcquire = get

    def set(self, index, value):
        self._values[self._index(index)] = self._coerce(value)

    lazySet = setPlain = setOpaque = setRelease = set

    def getAndSet(self, index, value):
        index = self._index(index)
        with self._lock:
            previous = self._values[index]
            self._values[index] = self._coerce(value)
            return previous

    def compareAndSet(self, index, expected, value):
        index = self._index(index)
        with self._lock:
            if self._equal(self._values[index], expected):
                self._values[index] = self._coerce(value)
                return True
            return False

    weakCompareAndSet = weakCompareAndSetPlain = weakCompareAndSetVolatile = weakCompareAndSetAcquire = weakCompareAndSetRelease = compareAndSet

    def compareAndExchange(self, index, expected, value):
        index = self._index(index)
        with self._lock:
            previous = self._values[index]
            if self._equal(previous, expected):
                self._values[index] = self._coerce(value)
            return previous

    def getAndUpdate(self, index, function):
        index = self._index(index)
        with self._lock:
            previous = self._values[index]
            self._values[index] = self._coerce(_apply(function, self._method, previous))
            return previous

    def updateAndGet(self, index, function):
        index = self._index(index)
        with self._lock:
            self._values[index] = self._coerce(_apply(function, self._method, self._values[index]))
            return self._values[index]

    def getAndAccumulate(self, index, value, function):
        index = self._index(index)
        with self._lock:
            previous = self._values[index]
            self._values[index] = self._coerce(_apply(function, self._binary, previous, value))
            return previous

    def accumulateAndGet(self, index, value, function):
        index = self._index(index)
        with self._lock:
            self._values[index] = self._coerce(_apply(function, self._binary, self._values[index], value))
            return self._values[index]

    def toString(self):
        return '[' + ', '.join(core.value_string(value) for value in self._values) + ']'


class _AtomicIntegralArray(_AtomicArray):
    _bits = 32

    def _coerce(self, value):
        return core.wrap(int(value), self._bits)

    def getAndIncrement(self, index):
        return self.getAndAdd(index, 1)

    def getAndDecrement(self, index):
        return self.getAndAdd(index, -1)

    def incrementAndGet(self, index):
        return self.addAndGet(index, 1)

    def decrementAndGet(self, index):
        return self.addAndGet(index, -1)

    def getAndAdd(self, index, delta):
        index = self._index(index)
        with self._lock:
            previous = self._values[index]
            self._values[index] = core.wrap(previous + int(delta), self._bits)
            return previous

    def addAndGet(self, index, delta):
        index = self._index(index)
        with self._lock:
            self._values[index] = core.wrap(self._values[index] + int(delta), self._bits)
            return self._values[index]


@java_class('java.util.concurrent.atomic.AtomicIntegerArray')
class AtomicIntegerArray(_AtomicIntegralArray):
    _method = 'applyAsInt'
    _binary = 'applyAsInt'

    def __init__(self, source):
        self._init_array(source, 0)


@java_class('java.util.concurrent.atomic.AtomicLongArray')
class AtomicLongArray(_AtomicIntegralArray):
    _bits = 64
    _method = 'applyAsLong'
    _binary = 'applyAsLong'

    def __init__(self, source):
        self._init_array(source, 0)


@java_class('java.util.concurrent.atomic.AtomicReferenceArray')
class AtomicReferenceArray(_AtomicArray):
    def __init__(self, source):
        self._init_array(source, None)

    def _equal(self, left, right):
        return same(left, right)


@java_class('java.util.concurrent.atomic.AtomicMarkableReference')
class AtomicMarkableReference(JavaObject):
    def __init__(self, reference, mark):
        self._pair = (reference, bool(mark))
        self._lock = threading.Lock()

    def getReference(self):
        return self._pair[0]

    def isMarked(self):
        return self._pair[1]

    def get(self, holder):
        reference, mark = self._pair
        holder[0] = mark
        return reference

    def compareAndSet(self, expected_reference, new_reference, expected_mark, new_mark):
        with self._lock:
            reference, mark = self._pair
            if same(reference, expected_reference) and mark == bool(expected_mark):
                self._pair = (new_reference, bool(new_mark))
                return True
            return False

    weakCompareAndSet = compareAndSet

    def set(self, reference, mark):
        self._pair = (reference, bool(mark))

    def attemptMark(self, expected_reference, new_mark):
        with self._lock:
            reference, mark = self._pair
            if same(reference, expected_reference):
                self._pair = (reference, bool(new_mark))
                return True
            return False


@java_class('java.util.concurrent.atomic.AtomicStampedReference')
class AtomicStampedReference(JavaObject):
    def __init__(self, reference, stamp):
        self._pair = (reference, int(stamp))
        self._lock = threading.Lock()

    def getReference(self):
        return self._pair[0]

    def getStamp(self):
        return self._pair[1]

    def get(self, holder):
        reference, stamp = self._pair
        holder[0] = stamp
        return reference

    def compareAndSet(self, expected_reference, new_reference, expected_stamp, new_stamp):
        with self._lock:
            reference, stamp = self._pair
            if same(reference, expected_reference) and stamp == int(expected_stamp):
                self._pair = (new_reference, int(new_stamp))
                return True
            return False

    weakCompareAndSet = compareAndSet

    def set(self, reference, stamp):
        self._pair = (reference, int(stamp))

    def attemptStamp(self, expected_reference, new_stamp):
        with self._lock:
            reference, stamp = self._pair
            if same(reference, expected_reference):
                self._pair = (reference, int(new_stamp))
                return True
            return False


class _Striped(_Number):
    def _setup(self, identity):
        self._value = identity
        self._identity = identity
        self._lock = threading.Lock()

    def intValue(self):
        return core.wrap(int(self.sum_value()), 32)

    def longValue(self):
        return core.wrap(int(self.sum_value()), 64)

    def floatValue(self):
        return core.Float32(core.float32(float(self.sum_value())))

    def doubleValue(self):
        return float(self.sum_value())

    def toString(self):
        return core.value_string(self.sum_value())


@java_class('java.util.concurrent.atomic.LongAdder')
class LongAdder(_Striped):
    def __init__(self):
        self._setup(0)

    def add(self, value):
        with self._lock:
            self._value = core.wrap(self._value + int(value), 64)

    def increment(self):
        self.add(1)

    def decrement(self):
        self.add(-1)

    def sum_value(self):
        return self._value

    def sum(self):
        return self._value

    def reset(self):
        self._value = 0

    def sumThenReset(self):
        with self._lock:
            value, self._value = self._value, 0
            return value


@java_class('java.util.concurrent.atomic.DoubleAdder')
class DoubleAdder(_Striped):
    def __init__(self):
        self._setup(0.0)

    def add(self, value):
        with self._lock:
            self._value += float(value)

    def sum_value(self):
        return self._value

    def sum(self):
        return self._value

    def reset(self):
        self._value = 0.0

    def sumThenReset(self):
        with self._lock:
            value, self._value = self._value, 0.0
            return value


@java_class('java.util.concurrent.atomic.LongAccumulator')
class LongAccumulator(_Striped):
    def __init__(self, function, identity):
        self._function = function
        self._setup(core.wrap(int(identity), 64))

    def accumulate(self, value):
        with self._lock:
            self._value = core.wrap(int(_apply(self._function, 'applyAsLong', self._value, int(value))), 64)

    def get(self):
        return self._value

    def sum_value(self):
        return self._value

    def reset(self):
        self._value = self._identity

    def getThenReset(self):
        with self._lock:
            value, self._value = self._value, self._identity
            return value


@java_class('java.util.concurrent.atomic.DoubleAccumulator')
class DoubleAccumulator(_Striped):
    def __init__(self, function, identity):
        self._function = function
        self._setup(float(identity))

    def accumulate(self, value):
        with self._lock:
            self._value = float(_apply(self._function, 'applyAsDouble', self._value, float(value)))

    def get(self):
        return self._value

    def sum_value(self):
        return self._value

    def reset(self):
        self._value = self._identity

    def getThenReset(self):
        with self._lock:
            value, self._value = self._value, self._identity
            return value


class _FieldUpdater(JavaObject):
    _method = 'apply'
    _binary = 'apply'
    _lock = threading.Lock()

    def _setup(self, owner, name):
        self._field = owner.getDeclaredField(name)
        self._field.setAccessible(True)
        self._owner = owner

    def _check(self, target):
        if target is None or not self._owner.isInstance(target):
            raise _exc('java.lang.ClassCastException', 'Cannot cast %s to %s' % (core.value_string(target), self._owner.getName()))

    def _coerce(self, value):
        return value

    def _equal(self, left, right):
        return left == right

    def get(self, target):
        self._check(target)
        return self._field.get(target)

    def set(self, target, value):
        self._check(target)
        self._field.set(target, self._coerce(value))

    lazySet = set

    def getAndSet(self, target, value):
        self._check(target)
        with _FieldUpdater._lock:
            previous = self._field.get(target)
            self._field.set(target, self._coerce(value))
            return previous

    def compareAndSet(self, target, expected, value):
        self._check(target)
        with _FieldUpdater._lock:
            if self._equal(self._field.get(target), expected):
                self._field.set(target, self._coerce(value))
                return True
            return False

    weakCompareAndSet = compareAndSet

    def getAndUpdate(self, target, function):
        self._check(target)
        with _FieldUpdater._lock:
            previous = self._field.get(target)
            self._field.set(target, self._coerce(_apply(function, self._method, previous)))
            return previous

    def updateAndGet(self, target, function):
        self._check(target)
        with _FieldUpdater._lock:
            value = self._coerce(_apply(function, self._method, self._field.get(target)))
            self._field.set(target, value)
            return value

    def getAndAccumulate(self, target, value, function):
        self._check(target)
        with _FieldUpdater._lock:
            previous = self._field.get(target)
            self._field.set(target, self._coerce(_apply(function, self._binary, previous, value)))
            return previous

    def accumulateAndGet(self, target, value, function):
        self._check(target)
        with _FieldUpdater._lock:
            result = self._coerce(_apply(function, self._binary, self._field.get(target), value))
            self._field.set(target, result)
            return result


class _IntegralFieldUpdater(_FieldUpdater):
    _bits = 32

    def _coerce(self, value):
        return core.wrap(int(value), self._bits)

    def getAndAdd(self, target, delta):
        self._check(target)
        with _FieldUpdater._lock:
            previous = int(self._field.get(target))
            self._field.set(target, core.wrap(previous + int(delta), self._bits))
            return previous

    def addAndGet(self, target, delta):
        self._check(target)
        with _FieldUpdater._lock:
            value = core.wrap(int(self._field.get(target)) + int(delta), self._bits)
            self._field.set(target, value)
            return value

    def getAndIncrement(self, target):
        return self.getAndAdd(target, 1)

    def getAndDecrement(self, target):
        return self.getAndAdd(target, -1)

    def incrementAndGet(self, target):
        return self.addAndGet(target, 1)

    def decrementAndGet(self, target):
        return self.addAndGet(target, -1)


@java_class('java.util.concurrent.atomic.AtomicIntegerFieldUpdater')
class AtomicIntegerFieldUpdater(_IntegralFieldUpdater):
    _method = 'applyAsInt'
    _binary = 'applyAsInt'

    @staticmethod
    def newUpdater(owner, name):
        updater = AtomicIntegerFieldUpdater()
        updater._setup(owner, name)
        return updater


@java_class('java.util.concurrent.atomic.AtomicLongFieldUpdater')
class AtomicLongFieldUpdater(_IntegralFieldUpdater):
    _bits = 64
    _method = 'applyAsLong'
    _binary = 'applyAsLong'

    @staticmethod
    def newUpdater(owner, name):
        updater = AtomicLongFieldUpdater()
        updater._setup(owner, name)
        return updater


@java_class('java.util.concurrent.atomic.AtomicReferenceFieldUpdater')
class AtomicReferenceFieldUpdater(_FieldUpdater):
    @staticmethod
    def newUpdater(owner, value_class, name):
        updater = AtomicReferenceFieldUpdater()
        updater._setup(owner, name)
        return updater

    def _equal(self, left, right):
        return same(left, right)
