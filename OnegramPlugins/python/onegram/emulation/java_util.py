import contextlib
import hashlib
import heapq
import itertools
import math
import os
import struct
import threading
import time
import weakref

from onegram import jcollections, jstreams, jvm, lifecycle, scope
from onegram.emulation import java_civil, java_lang, java_nio
from onegram.emulation.java_io import FilterOutputStream, IOException, InputStream, Serializable, read_bytes, store_bytes
from onegram.emulation.java_lang_core import Cloneable, Comparable, Float32, Long, float32
from onegram.emulation.java_locale import Locale
from onegram.jvm import JavaObject, java_class, java_interface

_MASK64 = (1 << 64) - 1
_MASK48 = (1 << 48) - 1
_LONG_MAX = (1 << 63) - 1
_DOUBLE_UNIT = 1.0 / (1 << 53)
_FLOAT_UNIT = 1.0 / (1 << 24)
_MULTIPLIER = 0x5DEECE66D
_ADDEND = 0xB
_GOLDEN_GAMMA = 0x9e3779b97f4a7c15
_BAD_BOUND = 'bound must be positive'
_BAD_RANGE = 'bound must be greater than origin'
_BAD_SIZE = 'size must be non-negative'


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _call(function, *arguments, method=None):
    return jcollections._call(function, *arguments, method=method)


def _long(value):
    value &= _MASK64
    return value - (1 << 64) if value >> 63 else value


_int = jcollections._int32


def _ushr64(value, count):
    return (value & _MASK64) >> count


def _ushr32(value, count):
    return (value & 0xffffffff) >> count


def _next_down(value):
    return math.nextafter(value, -math.inf)


def _float_down(value):
    bits = struct.unpack('<i', struct.pack('<f', value))[0]
    return struct.unpack('<f', struct.pack('<i', bits - 1 if value > 0 else bits + 1))[0]


def _byte(value):
    value &= 0xff
    return value - 256 if value > 127 else value


@java_interface('java.util.random.RandomGenerator')
class RandomGenerator(JavaObject):
    @staticmethod
    def of(name):
        if name is None:
            raise _exc('java.lang.NullPointerException')
        factory = _ALGORITHMS.get(str(name))
        if factory is None:
            raise _exc('java.lang.IllegalArgumentException',
                       'No implementation of the random number generator algorithm "%s" is available' % name)
        return factory()

    def isDeprecated(self):
        return False

    def nextBoolean(self):
        return self.nextInt() < 0

    def nextBytes(self, values):
        length = len(values)
        index = 0
        for _word in range(length >> 3):
            word = self.nextLong()
            for _part in range(8):
                values[index] = _byte(word)
                index += 1
                word = _ushr64(word, 8)
        if index < length:
            word = self.nextLong()
            while index < length:
                values[index] = _byte(word)
                index += 1
                word = _ushr64(word, 8)

    def nextFloat(self, *arguments):
        if not arguments:
            return Float32(_ushr32(self.nextInt(), 8) * _FLOAT_UNIT)
        if len(arguments) == 1:
            return _bounded_float(self, float32(arguments[0]))
        return _ranged_float(self, float32(arguments[0]), float32(arguments[1]))

    def nextDouble(self, *arguments):
        if not arguments:
            return _ushr64(self.nextLong(), 11) * _DOUBLE_UNIT
        if len(arguments) == 1:
            return _bounded_double(self, float(arguments[0]))
        return _ranged_double(self, float(arguments[0]), float(arguments[1]))

    def nextInt(self, *arguments):
        if not arguments:
            return _int(_ushr64(self.nextLong(), 32))
        if len(arguments) == 1:
            return _bounded_int(self, int(arguments[0]))
        return _ranged_int(self, int(arguments[0]), int(arguments[1]))

    def nextLong(self, *arguments):
        if not arguments:
            raise _exc('java.lang.AbstractMethodError', 'java.util.random.RandomGenerator.nextLong()')
        if len(arguments) == 1:
            return _bounded_long(self, int(arguments[0]))
        return _ranged_long(self, int(arguments[0]), int(arguments[1]))

    def nextGaussian(self, *arguments):
        if arguments:
            mean, deviation = float(arguments[0]), float(arguments[1])
            if deviation < 0.0:
                raise _exc('java.lang.IllegalArgumentException', 'standard deviation must be non-negative')
            return mean + deviation * self.nextGaussian()
        return _polar(self)[0]

    def nextExponential(self):
        return -math.log1p(-self.nextDouble())

    def ints(self, *arguments):
        return jstreams.IntStream(_stream_values(arguments, self._stream_int, self.nextInt, _check_range))

    def longs(self, *arguments):
        return jstreams.LongStream(_stream_values(arguments, self._stream_long, self.nextLong, _check_range))

    def doubles(self, *arguments):
        return jstreams.DoubleStream(_stream_values(arguments, self._stream_double, self.nextDouble, _check_double_range))

    def _stream_int(self, origin, bound):
        return _ranged_int(self, origin, bound)

    def _stream_long(self, origin, bound):
        return _ranged_long(self, origin, bound)

    def _stream_double(self, origin, bound):
        return _ranged_double(self, origin, bound)


def _polar(generator):
    while True:
        first = 2 * generator.nextDouble() - 1
        second = 2 * generator.nextDouble() - 1
        square = first * first + second * second
        if 0 < square < 1:
            multiplier = math.sqrt(-2 * math.log(square) / square)
            return first * multiplier, second * multiplier


def _check_range(origin, bound):
    if origin >= bound:
        raise _exc('java.lang.IllegalArgumentException', _BAD_RANGE)


def _check_double_range(origin, bound):
    if not (origin < bound and bound - origin < math.inf):
        raise _exc('java.lang.IllegalArgumentException', _BAD_RANGE)


def _stream_values(arguments, ranged, unbounded, check):
    size = None
    if len(arguments) in (1, 3):
        size = int(arguments[0])
        if size < 0:
            raise _exc('java.lang.IllegalArgumentException', _BAD_SIZE)
        arguments = arguments[1:]
    if arguments:
        origin, bound = arguments
        check(origin, bound)

        def produce():
            return ranged(origin, bound)
    else:
        produce = unbounded
    counter = itertools.count() if size is None else range(size)
    return (produce() for _index in counter)


def _bounded_int(generator, bound):
    if bound <= 0:
        raise _exc('java.lang.IllegalArgumentException', _BAD_BOUND)
    result = generator.nextInt()
    mask = bound - 1
    if bound & mask == 0:
        return result & mask
    unsigned = _ushr32(result, 1)
    while True:
        result = unsigned % bound
        if _int(unsigned + mask - result) >= 0:
            return result
        unsigned = _ushr32(generator.nextInt(), 1)


def _ranged_int(generator, origin, bound):
    _check_range(origin, bound)
    result = generator.nextInt()
    span = _int(bound - origin)
    mask = _int(span - 1)
    if span & mask == 0:
        return _int((result & mask) + origin)
    if span > 0:
        unsigned = _ushr32(result, 1)
        while True:
            result = unsigned % span
            if _int(unsigned + mask - result) >= 0:
                return _int(result + origin)
            unsigned = _ushr32(generator.nextInt(), 1)
    while result < origin or result >= bound:
        result = generator.nextInt()
    return result


def _bounded_long(generator, bound):
    if bound <= 0:
        raise _exc('java.lang.IllegalArgumentException', _BAD_BOUND)
    result = generator.nextLong()
    mask = bound - 1
    if bound & mask == 0:
        return result & mask
    unsigned = _ushr64(result, 1)
    while True:
        result = unsigned % bound
        if _long(unsigned + mask - result) >= 0:
            return result
        unsigned = _ushr64(generator.nextLong(), 1)


def _ranged_long(generator, origin, bound):
    _check_range(origin, bound)
    result = generator.nextLong()
    span = _long(bound - origin)
    mask = _long(span - 1)
    if span & mask == 0:
        return _long((result & mask) + origin)
    if span > 0:
        unsigned = _ushr64(result, 1)
        while True:
            result = unsigned % span
            if _long(unsigned + mask - result) >= 0:
                return _long(result + origin)
            unsigned = _ushr64(generator.nextLong(), 1)
    while result < origin or result >= bound:
        result = generator.nextLong()
    return result


def _bounded_double(generator, bound):
    if not (0.0 < bound < math.inf):
        raise _exc('java.lang.IllegalArgumentException', _BAD_BOUND)
    result = generator.nextDouble() * bound
    if result >= bound:
        result = _next_down(bound)
    return result


def _ranged_double(generator, origin, bound):
    _check_double_range(origin, bound)
    result = generator.nextDouble() * (bound - origin) + origin
    if result >= bound:
        result = _next_down(bound)
    return result


def _bounded_float(generator, bound):
    if not (0.0 < bound < math.inf):
        raise _exc('java.lang.IllegalArgumentException', _BAD_BOUND)
    result = float32(float32(generator.nextFloat()) * bound)
    if result >= bound:
        result = _float_down(bound)
    return Float32(result)


def _ranged_float(generator, origin, bound):
    if not (origin < bound and float32(bound - origin) < math.inf):
        raise _exc('java.lang.IllegalArgumentException', _BAD_RANGE)
    result = float32(float32(float32(generator.nextFloat()) * float32(bound - origin)) + origin)
    if result >= bound:
        result = _float_down(bound)
    return Float32(result)


_uniquifier_lock = threading.Lock()
_uniquifier = [8682522807148012]


def _seed_uniquifier():
    with _uniquifier_lock:
        value = _long(_uniquifier[0] * 1181783497276652981)
        _uniquifier[0] = value
        return value


@java_class('java.util.Random')
class Random(RandomGenerator, Serializable):
    def __init__(self, *arguments):
        self._seed_lock = threading.Lock()
        self._next_gaussian = None
        seed = int(arguments[0]) if arguments else _long(_seed_uniquifier() ^ time.monotonic_ns())
        if type(self) is Random:
            self._seed = (seed ^ _MULTIPLIER) & _MASK48
        else:
            self._seed = 0
            self.setSeed(seed)

    def setSeed(self, seed):
        with self._seed_lock:
            self._seed = (int(seed) ^ _MULTIPLIER) & _MASK48
            self._next_gaussian = None

    def next(self, bits):
        with self._seed_lock:
            self._seed = (self._seed * _MULTIPLIER + _ADDEND) & _MASK48
            value = self._seed >> (48 - int(bits))
        return _int(value)

    def nextInt(self, *arguments):
        if not arguments:
            return self.next(32)
        if len(arguments) == 2:
            return _ranged_int(self, int(arguments[0]), int(arguments[1]))
        bound = int(arguments[0])
        if bound <= 0:
            raise _exc('java.lang.IllegalArgumentException', _BAD_BOUND)
        result = self.next(31)
        mask = bound - 1
        if bound & mask == 0:
            return _int((bound * result) >> 31)
        unsigned = result
        while True:
            result = unsigned % bound
            if _int(unsigned - result + mask) >= 0:
                return result
            unsigned = self.next(31)

    def nextLong(self, *arguments):
        if not arguments:
            return _long((self.next(32) << 32) + self.next(32))
        return RandomGenerator.nextLong(self, *arguments)

    def nextBoolean(self):
        return self.next(1) != 0

    def nextFloat(self, *arguments):
        if not arguments:
            return Float32(self.next(24) * _FLOAT_UNIT)
        return RandomGenerator.nextFloat(self, *arguments)

    def nextDouble(self, *arguments):
        if not arguments:
            return ((self.next(26) << 27) + self.next(27)) * _DOUBLE_UNIT
        return RandomGenerator.nextDouble(self, *arguments)

    def nextBytes(self, values):
        index = 0
        length = len(values)
        while index < length:
            word = self.nextInt()
            for _part in range(min(length - index, 4)):
                values[index] = _byte(word)
                index += 1
                word >>= 8

    def nextGaussian(self, *arguments):
        if arguments:
            return RandomGenerator.nextGaussian(self, *arguments)
        with self._seed_lock:
            pending = self._next_gaussian
            self._next_gaussian = None
        if pending is not None:
            return pending
        first, second = _polar(self)
        with self._seed_lock:
            self._next_gaussian = second
        return first

    def _stream_int(self, origin, bound):
        span = _int(bound - origin)
        if span > 0:
            return self.nextInt(span) + origin
        while True:
            value = self.nextInt()
            if origin <= value < bound:
                return value

    def _stream_double(self, origin, bound):
        value = self.nextDouble() * (bound - origin) + origin
        if value >= bound:
            value = _next_down(bound)
        return value

    @staticmethod
    def _wrap(generator):
        if isinstance(generator, Random):
            return generator
        if generator is None:
            raise _exc('java.lang.NullPointerException')
        return _RandomWrapper(generator)


class _RandomWrapper(Random):
    def __init__(self, generator):
        self._generator = None
        Random.__init__(self)
        self._generator = generator

    def setSeed(self, seed):
        if self._generator is not None:
            raise _exc('java.lang.UnsupportedOperationException')

    def next(self, bits):
        return _int(_ushr32(self._generator.nextInt(), 32 - int(bits)))

    def nextInt(self, *arguments):
        return self._generator.nextInt(*arguments)

    def nextLong(self, *arguments):
        return self._generator.nextLong(*arguments)

    def nextBoolean(self):
        return self._generator.nextBoolean()

    def nextFloat(self, *arguments):
        return self._generator.nextFloat(*arguments)

    def nextDouble(self, *arguments):
        return self._generator.nextDouble(*arguments)

    def nextGaussian(self, *arguments):
        return self._generator.nextGaussian(*arguments)

    def nextBytes(self, values):
        self._generator.nextBytes(values)


setattr(Random, 'from', staticmethod(Random._wrap))
jvm.register(_RandomWrapper, 'java.util.Random$RandomWrapper')


def _mix64_murmur(value):
    value = ((value ^ _ushr64(value, 33)) * 0xff51afd7ed558ccd) & _MASK64
    value = ((value ^ (value >> 33)) * 0xc4ceb9fe1a85ec53) & _MASK64
    return _long(value ^ (value >> 33))


def _mix32_murmur(value):
    value = ((value ^ _ushr64(value, 33)) * 0xff51afd7ed558ccd) & _MASK64
    return _int((((value ^ (value >> 33)) * 0xc4ceb9fe1a85ec53) & _MASK64) >> 32)


_SEEDER_INCREMENT = 0xbb67ae8584caa73b
_tlr_lock = threading.Lock()
_tlr_seeder = [_long(_mix64_murmur(int(time.time() * 1000)) ^ _mix64_murmur(time.monotonic_ns()))]
_tlr_local = threading.local()


def _tlr_state():
    state = getattr(_tlr_local, 'state', None)
    if state is None:
        with _tlr_lock:
            seed = _tlr_seeder[0]
            _tlr_seeder[0] = _long(seed + _SEEDER_INCREMENT)
        state = [_mix64_murmur(seed), None]
        _tlr_local.state = state
    return state


@java_class('java.util.concurrent.ThreadLocalRandom')
class ThreadLocalRandom(Random):
    def __init__(self):
        self._initialized = False
        Random.__init__(self)
        self._initialized = True

    @staticmethod
    def current():
        _tlr_state()
        return _THREAD_LOCAL_RANDOM

    def setSeed(self, seed):
        if self._initialized:
            raise _exc('java.lang.UnsupportedOperationException')

    def _next_seed(self):
        state = _tlr_state()
        state[0] = _long(state[0] + _GOLDEN_GAMMA)
        return state[0]

    def next(self, bits):
        return _int(_ushr64(_mix64_murmur(self._next_seed()), 64 - int(bits)))

    def nextInt(self, *arguments):
        if not arguments:
            return _mix32_murmur(self._next_seed())
        if len(arguments) == 1:
            return _bounded_int(self, int(arguments[0]))
        return _ranged_int(self, int(arguments[0]), int(arguments[1]))

    def nextLong(self, *arguments):
        if not arguments:
            return _mix64_murmur(self._next_seed())
        return RandomGenerator.nextLong(self, *arguments)

    def nextBoolean(self):
        return _mix32_murmur(self._next_seed()) < 0

    def nextFloat(self, *arguments):
        if not arguments:
            return Float32(_ushr32(_mix32_murmur(self._next_seed()), 8) * _FLOAT_UNIT)
        return RandomGenerator.nextFloat(self, *arguments)

    def nextDouble(self, *arguments):
        if not arguments:
            return _ushr64(_mix64_murmur(self._next_seed()), 11) * _DOUBLE_UNIT
        return RandomGenerator.nextDouble(self, *arguments)

    def nextBytes(self, values):
        RandomGenerator.nextBytes(self, values)

    def nextGaussian(self, *arguments):
        if arguments:
            return RandomGenerator.nextGaussian(self, *arguments)
        state = _tlr_state()
        pending = state[1]
        if pending is not None:
            state[1] = None
            return pending
        first, second = _polar(self)
        state[1] = second
        return first

    def _stream_int(self, origin, bound):
        return _ranged_int(self, origin, bound)

    def _stream_double(self, origin, bound):
        return _ranged_double(self, origin, bound)


_THREAD_LOCAL_RANDOM = ThreadLocalRandom()


def _mix64_split(value):
    value = ((value ^ _ushr64(value, 30)) * 0xbf58476d1ce4e5b9) & _MASK64
    value = ((value ^ (value >> 27)) * 0x94d049bb133111eb) & _MASK64
    return _long(value ^ (value >> 31))


def _mix32_split(value):
    value = ((value ^ _ushr64(value, 33)) * 0x62a9d9ed799705f5) & _MASK64
    return _int((((value ^ (value >> 28)) * 0xcb24d0a5c88c35b3) & _MASK64) >> 32)


def _mix_gamma(value):
    value = ((value ^ _ushr64(value, 33)) * 0xff51afd7ed558ccd) & _MASK64
    value = ((value ^ (value >> 33)) * 0xc4ceb9fe1a85ec53) & _MASK64
    value = (value ^ (value >> 33)) | 1
    count = bin(value ^ (value >> 1)).count('1')
    return _long(value ^ 0xaaaaaaaaaaaaaaaa) if count < 24 else _long(value)


_split_lock = threading.Lock()
_split_seeder = [_long(_mix64_split(int(time.time() * 1000)) ^ _mix64_split(time.monotonic_ns()))]


@java_class('java.util.SplittableRandom')
class SplittableRandom(RandomGenerator):
    def __init__(self, *arguments):
        if len(arguments) == 2:
            self._seed = _long(int(arguments[0]))
            self._gamma = _long(int(arguments[1]))
        elif arguments:
            self._seed = _long(int(arguments[0]))
            self._gamma = _long(_GOLDEN_GAMMA)
        else:
            with _split_lock:
                seed = _split_seeder[0]
                _split_seeder[0] = _long(seed + 2 * _GOLDEN_GAMMA)
            self._seed = _mix64_split(seed)
            self._gamma = _mix_gamma(_long(seed + _GOLDEN_GAMMA))

    def _next_seed(self):
        self._seed = _long(self._seed + self._gamma)
        return self._seed

    def split(self, *arguments):
        return SplittableRandom(self.nextLong(), _mix_gamma(self._next_seed()))

    def splits(self, *arguments):
        size = None
        if arguments and isinstance(arguments[0], int):
            size = int(arguments[0])
            if size < 0:
                raise _exc('java.lang.IllegalArgumentException', _BAD_SIZE)
        counter = itertools.count() if size is None else range(size)
        return jstreams.Stream(self.split() for _index in counter)

    def nextInt(self, *arguments):
        if not arguments:
            return _mix32_split(self._next_seed())
        return RandomGenerator.nextInt(self, *arguments)

    def nextLong(self, *arguments):
        if not arguments:
            return _mix64_split(self._next_seed())
        return RandomGenerator.nextLong(self, *arguments)


_ALGORITHMS = {
    'Random': Random,
    'SplittableRandom': SplittableRandom,
}


@java_class('java.util.UUID')
class UUID(Serializable, Comparable):
    def __init__(self, most, least):
        self._most = _long(int(most))
        self._least = _long(int(least))

    @staticmethod
    def _from_bytes(data):
        value = int.from_bytes(bytes(data), 'big')
        return UUID(value >> 64, value & _MASK64)

    @staticmethod
    def randomUUID():
        data = bytearray(os.urandom(16))
        data[6] = (data[6] & 0x0f) | 0x40
        data[8] = (data[8] & 0x3f) | 0x80
        return UUID._from_bytes(data)

    @staticmethod
    def nameUUIDFromBytes(name):
        data = bytearray(hashlib.md5(read_bytes(name, 0, len(name))).digest())
        data[6] = (data[6] & 0x0f) | 0x30
        data[8] = (data[8] & 0x3f) | 0x80
        return UUID._from_bytes(data)

    @staticmethod
    def fromString(name):
        if name is None:
            raise _exc('java.lang.NullPointerException')
        name = str(name)
        if len(name) > 36:
            raise _exc('java.lang.IllegalArgumentException', 'UUID string too large')
        first = name.find('-')
        second = name.find('-', first + 1)
        third = name.find('-', second + 1)
        fourth = name.find('-', third + 1)
        fifth = name.find('-', fourth + 1)
        if fourth < 0 or fifth >= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid UUID string: ' + name)
        most = Long.parseLong(name[:first], 16) & 0xffffffff
        most = (most << 16) | (Long.parseLong(name[first + 1:second], 16) & 0xffff)
        most = (most << 16) | (Long.parseLong(name[second + 1:third], 16) & 0xffff)
        least = Long.parseLong(name[third + 1:fourth], 16) & 0xffff
        least = (least << 48) | (Long.parseLong(name[fourth + 1:], 16) & 0xffffffffffff)
        return UUID(most, least)

    def getLeastSignificantBits(self):
        return self._least

    def getMostSignificantBits(self):
        return self._most

    def version(self):
        return (self._most >> 12) & 0x0f

    def variant(self):
        least = self._least & _MASK64
        return _int((least >> (64 - (least >> 62))) & (self._least >> 63))

    def _time_based(self):
        if self.version() != 1:
            raise _exc('java.lang.UnsupportedOperationException', 'Not a time-based UUID')

    def timestamp(self):
        self._time_based()
        most = self._most & _MASK64
        return _long(((most & 0x0FFF) << 48) | (((most >> 16) & 0xFFFF) << 32) | (most >> 32))

    def clockSequence(self):
        self._time_based()
        return (self._least & 0x3FFF000000000000) >> 48

    def node(self):
        self._time_based()
        return self._least & 0x0000FFFFFFFFFFFF

    def toString(self):
        most = self._most & _MASK64
        least = self._least & _MASK64
        return '%08x-%04x-%04x-%04x-%012x' % (most >> 32, (most >> 16) & 0xffff, most & 0xffff, least >> 48,
                                              least & 0xffffffffffff)

    def hashCode(self):
        mixed = (self._most ^ self._least) & _MASK64
        return _int((mixed >> 32) ^ mixed)

    def equals(self, other):
        return isinstance(other, UUID) and other._most == self._most and other._least == self._least

    def compareTo(self, other):
        if self._most != other._most:
            return -1 if self._most < other._most else 1
        if self._least != other._least:
            return -1 if self._least < other._least else 1
        return 0


_WEEKDAY_NAMES = ('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat')
_MONTH_NAMES = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec')
_PARSE_WORDS = ('am', 'pm', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday',
                'january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september', 'october',
                'november', 'december', 'gmt', 'ut', 'utc', 'est', 'edt', 'cst', 'cdt', 'mst', 'mdt', 'pst', 'pdt')
_PARSE_ACTIONS = (14, 1, 0, 0, 0, 0, 0, 0, 0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13,
                  10000, 10000, 10000, 10300, 10240, 10360, 10300, 10420, 10360, 10480, 10420)


def _default_zone():
    return jvm.require_class('java.util.TimeZone')._python_class.getDefault()


def _local_fields(millis, zone):
    local = millis + zone.getOffset(millis)
    days, hours, minutes, seconds, milliseconds = java_civil.split_millis(local)
    year, month, day = java_civil.civil_date(days)
    return year, month, day, hours, minutes, seconds, milliseconds, java_civil.day_of_week(days)


def _local_millis(year, month, day, hours, minutes, seconds, milliseconds=0):
    year += month // 12
    month %= 12
    if year >= 1582:
        days = java_civil.gregorian_days(year, month + 1, 1)
    else:
        days = java_civil.julian_days(year, month + 1, 1)
    days += day - 1
    return (((days * 24 + hours) * 60 + minutes) * 60 + seconds) * 1000 + milliseconds


def _syntax():
    return _exc('java.lang.IllegalArgumentException')


def _parse_date(text):
    year = None
    month = -1
    day = -1
    hour = -1
    minute = -1
    second = -1
    offset = None
    previous = ''
    index = 0
    limit = len(text)
    while index < limit:
        character = text[index]
        index += 1
        if character <= ' ' or character == ',':
            continue
        if character == '(':
            depth = 1
            while index < limit:
                character = text[index]
                index += 1
                if character == '(':
                    depth += 1
                elif character == ')':
                    depth -= 1
                    if depth <= 0:
                        break
            continue
        if '0' <= character <= '9':
            number = ord(character) - 48
            while index < limit and '0' <= text[index] <= '9':
                number = number * 10 + ord(text[index]) - 48
                index += 1
            character = text[index] if index < limit else text[index - 1]
            if previous == '+' or (previous == '-' and year is not None):
                number = number * 60 if number < 24 else number % 100 + number // 100 * 60
                if previous == '+':
                    number = -number
                if offset is not None and offset != 0:
                    raise _syntax()
                offset = number
            elif number >= 70:
                if year is not None:
                    raise _syntax()
                if character <= ' ' or character in ',/' or index >= limit:
                    year = number
                else:
                    raise _syntax()
            elif character == ':':
                if hour < 0:
                    hour = number
                elif minute < 0:
                    minute = number
                else:
                    raise _syntax()
            elif character == '/':
                if month < 0:
                    month = number - 1
                elif day < 0:
                    day = number
                else:
                    raise _syntax()
            elif index < limit and character != ',' and character > ' ' and character != '-':
                raise _syntax()
            elif hour >= 0 and minute < 0:
                minute = number
            elif minute >= 0 and second < 0:
                second = number
            elif day < 0:
                day = number
            elif year is None and month >= 0 and day >= 0:
                year = number
            else:
                raise _syntax()
            previous = ''
        elif character in '/:+-':
            previous = character
        else:
            start = index - 1
            while index < limit and ('A' <= text[index] <= 'Z' or 'a' <= text[index] <= 'z'):
                index += 1
            if index <= start + 1:
                raise _syntax()
            word = text[start:index].lower()
            for position in range(len(_PARSE_WORDS) - 1, -1, -1):
                if _PARSE_WORDS[position].startswith(word):
                    action = _PARSE_ACTIONS[position]
                    if action == 1:
                        if hour > 12 or hour < 1:
                            raise _syntax()
                        if hour < 12:
                            hour += 12
                    elif action == 14:
                        if hour > 12 or hour < 1:
                            raise _syntax()
                        if hour == 12:
                            hour = 0
                    elif 2 <= action <= 13:
                        if month >= 0:
                            raise _syntax()
                        month = action - 2
                    elif action >= 10000:
                        offset = action - 10000
                    break
            else:
                raise _syntax()
            previous = ''
    if year is None or month < 0 or day < 0:
        raise _syntax()
    if year < 100:
        century_start = _local_fields(int(time.time() * 1000), _default_zone())[0] - 80
        year += (century_start // 100) * 100
        if year < century_start:
            year += 100
    local = _local_millis(year, month, day, max(hour, 0), max(minute, 0), max(second, 0))
    if offset is None:
        return java_civil.local_to_utc(_default_zone(), local)
    return local + offset * 60000


@java_class('java.util.Date')
class Date(Serializable, Cloneable, Comparable):
    def __init__(self, *arguments):
        if not arguments:
            self._millis = int(time.time() * 1000)
        elif len(arguments) == 1:
            value = arguments[0]
            if isinstance(value, str):
                self._millis = _parse_date(value)
            else:
                self._millis = _long(int(value))
        else:
            year, month, day = (int(value) for value in arguments[:3])
            hours, minutes, seconds = (int(value) for value in (tuple(arguments[3:6]) + (0, 0, 0))[:3])
            local = _local_millis(year + 1900, month, day, hours, minutes, seconds)
            self._millis = java_civil.local_to_utc(_default_zone(), local)

    @staticmethod
    def UTC(year, month, day, hours, minutes, seconds):
        return _local_millis(int(year) + 1900, int(month), int(day), int(hours), int(minutes), int(seconds))

    @staticmethod
    def parse(text):
        if text is None:
            raise _syntax()
        return _parse_date(str(text))

    @staticmethod
    def _from_instant(instant):
        try:
            return Date(instant.toEpochMilli())
        except java_lang.ArithmeticException as error:
            raise _exc('java.lang.IllegalArgumentException', error)

    def toInstant(self):
        return jvm.require_class('java.time.Instant')._python_class.ofEpochMilli(self._millis)

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        return copy

    def getTime(self):
        return self._millis

    def setTime(self, value):
        self._millis = _long(int(value))

    def before(self, other):
        return self._millis < other.getTime()

    def after(self, other):
        return self._millis > other.getTime()

    def equals(self, other):
        return isinstance(other, Date) and other.getTime() == self._millis

    def compareTo(self, other):
        right = other.getTime()
        return -1 if self._millis < right else (0 if self._millis == right else 1)

    def hashCode(self):
        return _int(self._millis ^ (self._millis >> 32))

    def _fields(self):
        return _local_fields(self._millis, _default_zone())

    def _update(self, position, value):
        fields = list(self._fields()[:7])
        fields[1] -= 1
        fields[position] = value
        self._millis = java_civil.local_to_utc(_default_zone(), _local_millis(*fields))

    def getYear(self):
        return self._fields()[0] - 1900

    def setYear(self, year):
        self._update(0, int(year) + 1900)

    def getMonth(self):
        return self._fields()[1] - 1

    def setMonth(self, month):
        self._update(1, int(month))

    def getDate(self):
        return self._fields()[2]

    def setDate(self, day):
        self._update(2, int(day))

    def getDay(self):
        return self._fields()[7] - 1

    def getHours(self):
        return self._fields()[3]

    def setHours(self, hours):
        self._update(3, int(hours))

    def getMinutes(self):
        return self._fields()[4]

    def setMinutes(self, minutes):
        self._update(4, int(minutes))

    def getSeconds(self):
        return self._fields()[5]

    def setSeconds(self, seconds):
        self._update(5, int(seconds))

    def getTimezoneOffset(self):
        return -(_default_zone().getOffset(self._millis) // 60000)

    def toString(self):
        zone = _default_zone()
        year, month, day, hours, minutes, seconds, _milliseconds, weekday = _local_fields(self._millis, zone)
        name = zone.getDisplayName(zone.inDaylightTime(self), 0, Locale.US)
        return '%s %s %02d %02d:%02d:%02d %s %d' % (_WEEKDAY_NAMES[weekday - 1], _MONTH_NAMES[month - 1], day, hours,
                                                    minutes, seconds, name, year)

    def toGMTString(self):
        days, hours, minutes, seconds, _milliseconds = java_civil.split_millis(self._millis)
        year, month, day = java_civil.civil_date(days)
        return '%d %s %d %02d:%02d:%02d GMT' % (day, _MONTH_NAMES[month - 1], year, hours, minutes, seconds)

    def toLocaleString(self):
        return jvm.require_class('java.text.DateFormat')._python_class.getDateTimeInstance().format(self)


setattr(Date, 'from', staticmethod(Date._from_instant))

_VIRGIN = 0
_SCHEDULED = 1
_EXECUTED = 2
_CANCELLED = 3
_timer_numbers = itertools.count()
_timer_queues_lock = threading.Lock()
_timer_queues = weakref.WeakSet()


@java_class('java.util.TimerTask')
class TimerTask(jvm.require_class('java.lang.Runnable')._python_class):
    def __init__(self, *arguments):
        self._task_lock = threading.Lock()
        self._state = _VIRGIN
        self._next_time = 0
        self._period = 0
        self._context = None
        self._plugin_token = None
        self._owner_token = lifecycle.capture()

    def _task_fields(self):
        if '_task_lock' not in self.__dict__:
            TimerTask.__init__(self)

    def run(self):
        raise _exc('java.lang.AbstractMethodError', 'java.util.TimerTask.run()')

    def cancel(self):
        self._task_fields()
        with self._task_lock:
            result = self._state == _SCHEDULED
            self._state = _CANCELLED
            return result

    def scheduledExecutionTime(self):
        self._task_fields()
        with self._task_lock:
            return self._next_time + self._period if self._period < 0 else self._next_time - self._period


class _TaskQueue(object):
    def __init__(self):
        self.condition = threading.Condition(threading.Lock())
        self.heap = []
        self.order = itertools.count()
        self.accepting = True
        self.owner_token = lifecycle.capture()
        with _timer_queues_lock:
            _timer_queues.add(self)

    def add(self, task):
        heapq.heappush(self.heap, (task._next_time, next(self.order), task))

    def minimum(self):
        return self.heap[0][2]

    def remove_minimum(self):
        heapq.heappop(self.heap)

    def reschedule_minimum(self, when):
        task = heapq.heappop(self.heap)[2]
        task._next_time = when
        heapq.heappush(self.heap, (when, next(self.order), task))

    def clear(self):
        self.heap = []

    def purge(self):
        before = len(self.heap)
        self.heap = [entry for entry in self.heap if entry[2]._state != _CANCELLED]
        heapq.heapify(self.heap)
        return before - len(self.heap)


def _now_millis():
    return int(time.time() * 1000)


class _TimerThread(java_lang.Thread):
    def __init__(self, queue, name):
        java_lang.Thread.__init__(self, name)
        self._queue = queue

    def run(self):
        queue = self._queue
        try:
            self._loop(queue)
        finally:
            with queue.condition:
                queue.accepting = False
                queue.clear()

    def _loop(self, queue):
        while True:
            if not lifecycle.active(queue.owner_token):
                with queue.condition:
                    queue.accepting = False
                    queue.clear()
                    queue.condition.notify_all()
                return
            with queue.condition:
                while not queue.heap and queue.accepting:
                    queue.condition.wait()
                if not queue.heap:
                    return
                task = queue.minimum()
                with task._task_lock:
                    if task._state == _CANCELLED:
                        queue.remove_minimum()
                        continue
                    current = _now_millis()
                    execution = task._next_time
                    fired = execution <= current
                    if fired:
                        if task._period == 0:
                            queue.remove_minimum()
                            task._state = _EXECUTED
                        elif task._period < 0:
                            queue.reschedule_minimum(current - task._period)
                        else:
                            queue.reschedule_minimum(execution + task._period)
                if not fired:
                    queue.condition.wait((execution - current) / 1000.0)
                    continue
            context = task._context
            if not lifecycle.active(task._plugin_token) or not lifecycle.active(task._owner_token):
                task.cancel()
                task._context = None
                continue
            try:
                if context is not None:
                    context.run(task.run)
                else:
                    task.run()
            finally:
                if task._period == 0:
                    task._context = None


jvm.register(_TimerThread, 'java.util.TimerThread')


def _reap(queue):
    with queue.condition:
        queue.accepting = False
        queue.condition.notify_all()


@java_class('java.util.Timer')
class Timer(JavaObject):
    def __init__(self, *arguments):
        name = None
        daemon = False
        for argument in arguments:
            if argument is None:
                raise _exc('java.lang.NullPointerException')
            if isinstance(argument, bool):
                daemon = argument
            else:
                name = str(argument)
        if name is None:
            name = 'Timer-%d' % next(_timer_numbers)
        self._queue = _TaskQueue()
        self._thread = _TimerThread(self._queue, name)
        self._thread.setDaemon(daemon)
        self._thread.start()
        weakref.finalize(self, _reap, self._queue)

    def _schedule(self, task, when, period):
        if when < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal execution time.')
        if abs(period) > (_LONG_MAX >> 1):
            period >>= 1
        task._task_fields()
        queue = self._queue
        token = lifecycle.capture()
        tokens = (token, task._owner_token, queue.owner_token)
        owners = {id(record): record for record in (lifecycle.owner(item) for item in tokens) if record is not None}
        with contextlib.ExitStack() as guards:
            for identifier in sorted(owners):
                guards.enter_context(owners[identifier].thread_lock)
            if not all(lifecycle.active(item) for item in tokens):
                raise _exc('java.lang.IllegalStateException', 'Plugin is no longer active.')
            with queue.condition:
                if not queue.accepting:
                    raise _exc('java.lang.IllegalStateException', 'Timer already cancelled.')
                with task._task_lock:
                    if task._state != _VIRGIN:
                        raise _exc('java.lang.IllegalStateException', 'Task already scheduled or cancelled')
                    task._next_time = when
                    task._period = period
                    task._state = _SCHEDULED
                    task._context = scope.capture()
                    task._plugin_token = token
                queue.add(task)
                if queue.minimum() is task:
                    queue.condition.notify()

    def _first_time(self, value):
        if isinstance(value, Date):
            return value.getTime()
        delay = int(value)
        if delay < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Negative delay.')
        return _now_millis() + delay

    def schedule(self, task, when, *period):
        if task is None or when is None:
            raise _exc('java.lang.NullPointerException')
        if not period:
            self._schedule(task, self._first_time(when), 0)
            return
        value = int(period[0])
        if value <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Non-positive period.')
        self._schedule(task, self._first_time(when), -value)

    def scheduleAtFixedRate(self, task, when, period):
        if task is None or when is None:
            raise _exc('java.lang.NullPointerException')
        value = int(period)
        if value <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Non-positive period.')
        self._schedule(task, self._first_time(when), value)

    def cancel(self):
        queue = self._queue
        with queue.condition:
            queue.accepting = False
            queue.clear()
            queue.condition.notify_all()

    def purge(self):
        queue = self._queue
        with queue.condition:
            return queue.purge()


def _release_plugin_timers(record):
    with _timer_queues_lock:
        queues = tuple(_timer_queues)
    for queue in queues:
        with queue.condition:
            if lifecycle.belongs(queue.owner_token, record):
                queue.accepting = False
                removed = queue.heap
                queue.clear()
            else:
                removed = [item for item in queue.heap if lifecycle.belongs(item[2]._plugin_token, record)
                           or lifecycle.belongs(item[2]._owner_token, record)]
                if removed:
                    queue.heap = [item for item in queue.heap if not lifecycle.belongs(item[2]._plugin_token, record)
                                  and not lifecycle.belongs(item[2]._owner_token, record)]
                    heapq.heapify(queue.heap)
            for _, _, task in removed:
                with task._task_lock:
                    task._state = _CANCELLED
                    task._context = None
            if removed or not queue.accepting:
                queue.condition.notify_all()


lifecycle.on_release(_release_plugin_timers)


_BASE64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
_BASE64_URL = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'


def _reverse(alphabet):
    table = [-1] * 256
    for index, character in enumerate(alphabet):
        table[ord(character)] = index
    table[ord('=')] = -2
    return tuple(table)


_FROM_BASE64 = _reverse(_BASE64)
_FROM_BASE64_URL = _reverse(_BASE64_URL)


def _array(data):
    return jvm.array_type('byte')([value - 256 if value > 127 else value for value in data])


def _units(alphabet, data, padding):
    output = []
    full = len(data) - len(data) % 3
    for index in range(0, full, 3):
        bits = (data[index] << 16) | (data[index + 1] << 8) | data[index + 2]
        output.append(alphabet[bits >> 18] + alphabet[(bits >> 12) & 63] + alphabet[(bits >> 6) & 63] + alphabet[bits & 63])
    rest = len(data) - full
    if rest == 1:
        first = data[full]
        output.append(alphabet[first >> 2] + alphabet[(first << 4) & 63] + ('==' if padding else ''))
    elif rest == 2:
        first = data[full]
        second = data[full + 1]
        output.append(alphabet[first >> 2] + alphabet[((first << 4) & 63) | (second >> 4)] + alphabet[(second << 2) & 63]
                      + ('=' if padding else ''))
    return output


class _Encoding(object):
    __slots__ = ('alphabet', 'newline', 'linemax', 'padding')

    def __init__(self, alphabet, newline, linemax, padding):
        self.alphabet = alphabet
        self.newline = newline
        self.linemax = linemax
        self.padding = padding

    def length(self, size):
        if self.padding:
            length = 4 * ((size + 2) // 3)
        else:
            remainder = size % 3
            length = 4 * (size // 3) + (0 if remainder == 0 else remainder + 1)
        if self.linemax > 0 and length > 0:
            length += (length - 1) // self.linemax * len(self.newline)
        return length

    def encode(self, data):
        text = ''.join(_units(self.alphabet, data, self.padding)).encode('latin-1')
        if self.linemax <= 0 or len(text) <= self.linemax:
            return text
        return self.newline.join(text[index:index + self.linemax] for index in range(0, len(text), self.linemax))


@java_class('java.util.Base64$Encoder')
class _Encoder(JavaObject):
    def __init__(self, encoding):
        self._encoding = encoding

    def encode(self, *arguments):
        if len(arguments) == 2:
            source, target = arguments
            data = read_bytes(source, 0, len(source))
            if len(target) < self._encoding.length(len(data)):
                raise _exc('java.lang.IllegalArgumentException', 'Output byte array is too small for encoding all input bytes')
            encoded = self._encoding.encode(data)
            store_bytes(target, 0, encoded)
            return len(encoded)
        source = arguments[0]
        if isinstance(source, java_nio.ByteBuffer):
            encoded = self._encoding.encode(java_nio.take_bytes(source, source.remaining()))
            return java_nio.ByteBuffer.wrap(_array(encoded))
        return _array(self._encoding.encode(read_bytes(source, 0, len(source))))

    def encodeToString(self, source):
        return self._encoding.encode(read_bytes(source, 0, len(source))).decode('latin-1')

    def withoutPadding(self):
        encoding = self._encoding
        if not encoding.padding:
            return self
        return _Encoder(_Encoding(encoding.alphabet, encoding.newline, encoding.linemax, False))

    def wrap(self, stream):
        if stream is None:
            raise _exc('java.lang.NullPointerException')
        return _EncodingOutputStream(stream, self._encoding)


class _EncodingOutputStream(FilterOutputStream):
    def __init__(self, stream, encoding):
        FilterOutputStream.__init__(self, stream)
        self._encoding = encoding
        self._pending = bytearray()
        self._line = 0

    def _newline(self):
        encoding = self._encoding
        if encoding.linemax > 0 and self._line == encoding.linemax:
            self.out.write(_array(encoding.newline))
            self._line = 0

    def write(self, *arguments):
        if self._closed:
            raise IOException('Stream is closed')
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            buffer = arguments[0]
            offset, length = (0, len(buffer)) if len(arguments) == 1 else (int(arguments[1]), int(arguments[2]))
            if offset < 0 or length < 0 or length > len(buffer) - offset:
                raise _exc('java.lang.ArrayIndexOutOfBoundsException')
            data = read_bytes(buffer, offset, length)
        self._pending.extend(data)
        complete = len(self._pending) - len(self._pending) % 3
        if not complete:
            return
        groups = bytes(self._pending[:complete])
        del self._pending[:complete]
        for unit in _units(self._encoding.alphabet, groups, True):
            self._newline()
            self.out.write(_array(unit.encode('latin-1')))
            self._line += 4

    def close(self):
        if self._closed:
            return
        self._closed = True
        if self._pending:
            self._newline()
            tail = ''.join(_units(self._encoding.alphabet, bytes(self._pending), self._encoding.padding))
            self.out.write(_array(tail.encode('latin-1')))
            self._pending = bytearray()
        self.out.close()


jvm.register(_EncodingOutputStream, 'java.util.Base64$EncOutputStream')


def _hex(value):
    return ('-' if value < 0 else '') + format(abs(value), 'x')


class _Decoding(object):
    __slots__ = ('table', 'mime')

    def __init__(self, table, mime):
        self.table = table
        self.mime = mime

    def length(self, data):
        table = self.table
        size = len(data)
        if size == 0:
            return 0
        if size < 2:
            if self.mime and table[0] == -1:
                return 0
            raise _exc('java.lang.IllegalArgumentException', 'Input byte[] should at least have 2 bytes for base64 bytes')
        paddings = 0
        if self.mime:
            invalid = 0
            for position, value in enumerate(data):
                if value == 61:
                    size -= len(data) - position
                    break
                if table[value] == -1:
                    invalid += 1
            size -= invalid
        elif data[-1] == 61:
            paddings += 1
            if data[-2] == 61:
                paddings += 1
        if paddings == 0 and size & 3:
            paddings = 4 - (size & 3)
        return 3 * ((size + 3) // 4) - paddings

    def decode(self, data):
        table = self.table
        output = bytearray()
        bits = 0
        shift = 18
        position = 0
        limit = len(data)
        while position < limit:
            value = data[position]
            position += 1
            mapped = table[value]
            if mapped < 0:
                if mapped == -2:
                    if shift == 18 or (shift == 6 and (position == limit or data[position] != 61)):
                        raise _exc('java.lang.IllegalArgumentException', 'Input byte array has wrong 4-byte ending unit')
                    if shift == 6:
                        position += 1
                    break
                if self.mime:
                    continue
                raise _exc('java.lang.IllegalArgumentException', 'Illegal base64 character ' + _hex(value - 256 if value > 127 else value))
            bits |= mapped << shift
            shift -= 6
            if shift < 0:
                output.extend(((bits >> 16) & 0xff, (bits >> 8) & 0xff, bits & 0xff))
                shift = 18
                bits = 0
        if shift == 6:
            output.append((bits >> 16) & 0xff)
        elif shift == 0:
            output.extend(((bits >> 16) & 0xff, (bits >> 8) & 0xff))
        elif shift == 12:
            raise _exc('java.lang.IllegalArgumentException', 'Last unit does not have enough valid bits')
        while position < limit:
            value = data[position]
            position += 1
            if self.mime and table[value] < 0:
                continue
            raise _exc('java.lang.IllegalArgumentException', 'Input byte array has incorrect ending byte at %d' % position)
        return bytes(output)


@java_class('java.util.Base64$Decoder')
class _Decoder(JavaObject):
    def __init__(self, decoding):
        self._decoding = decoding

    def _source(self, source):
        if isinstance(source, str):
            return source.encode('latin-1', 'replace')
        return read_bytes(source, 0, len(source))

    def decode(self, *arguments):
        if len(arguments) == 2:
            source, target = arguments
            data = self._source(source)
            if len(target) < self._decoding.length(data):
                raise _exc('java.lang.IllegalArgumentException', 'Output byte array is too small for decoding all input bytes')
            decoded = self._decoding.decode(data)
            store_bytes(target, 0, decoded)
            return len(decoded)
        source = arguments[0]
        if isinstance(source, java_nio.ByteBuffer):
            position = source.position()
            try:
                data = java_nio.take_bytes(source, source.remaining())
                self._decoding.length(data)
                return java_nio.ByteBuffer.wrap(_array(self._decoding.decode(data)))
            except java_lang.IllegalArgumentException:
                source.position(position)
                raise
        data = self._source(source)
        self._decoding.length(data)
        return _array(self._decoding.decode(data))

    def wrap(self, stream):
        if stream is None:
            raise _exc('java.lang.NullPointerException')
        return _DecodingInputStream(stream, self._decoding)


class _DecodingInputStream(InputStream):
    def __init__(self, stream, decoding):
        self._stream = stream
        self._decoding = decoding
        self._bits = 0
        self._next_in = 18
        self._next_out = -8
        self._eof = False
        self._closed = False

    def _tail(self, output, length):
        output.append((self._bits >> 16) & 0xff)
        length -= 1
        if self._next_in == 0:
            if length == 0:
                self._bits >>= 8
                self._next_out = 0
            else:
                output.append((self._bits >> 8) & 0xff)

    def read(self, *arguments):
        if not arguments:
            single = jvm.array_type('byte')(1)
            count = self.read(single, 0, 1)
            return -1 if count == -1 else single[0] & 0xff
        buffer = arguments[0]
        offset, length = (0, len(buffer)) if len(arguments) == 1 else (int(arguments[1]), int(arguments[2]))
        if self._closed:
            raise IOException('Stream is closed')
        if self._eof and self._next_out < 0:
            return -1
        if offset < 0 or length < 0 or length > len(buffer) - offset:
            raise _exc('java.lang.IndexOutOfBoundsException')
        output = bytearray()
        if self._next_out >= 0:
            while self._next_out >= 0:
                if length == 0:
                    store_bytes(buffer, offset, output)
                    return len(output)
                output.append((self._bits >> self._next_out) & 0xff)
                length -= 1
                self._next_out -= 8
            self._bits = 0
        table = self._decoding.table
        while length > 0:
            value = self._stream.read()
            if value == -1:
                self._eof = True
                if self._next_in != 18:
                    if self._next_in == 12:
                        raise IOException('Base64 stream has one un-decoded dangling byte.')
                    self._tail(output, length)
                store_bytes(buffer, offset, output)
                return len(output) if output else -1
            if value == 61:
                if self._next_in in (18, 12) or (self._next_in == 6 and self._stream.read() != 61):
                    raise IOException('Illegal base64 ending sequence:%d' % self._next_in)
                self._tail(output, length)
                self._eof = True
                break
            mapped = table[value & 0xff]
            if mapped == -1:
                if self._decoding.mime:
                    continue
                raise IOException('Illegal base64 character ' + _hex(mapped))
            self._bits |= mapped << self._next_in
            if self._next_in == 0:
                self._next_in = 18
                self._next_out = 16
                while self._next_out >= 0:
                    output.append((self._bits >> self._next_out) & 0xff)
                    length -= 1
                    self._next_out -= 8
                    if length == 0 and self._next_out >= 0:
                        store_bytes(buffer, offset, output)
                        return len(output)
                self._bits = 0
            else:
                self._next_in -= 6
        store_bytes(buffer, offset, output)
        return len(output)

    def available(self):
        if self._closed:
            raise IOException('Stream is closed')
        return self._stream.available()

    def close(self):
        if not self._closed:
            self._closed = True
            self._stream.close()


jvm.register(_DecodingInputStream, 'java.util.Base64$DecInputStream')

_BASIC_ENCODER = _Encoder(_Encoding(_BASE64, b'', -1, True))
_URL_ENCODER = _Encoder(_Encoding(_BASE64_URL, b'', -1, True))
_MIME_ENCODER = _Encoder(_Encoding(_BASE64, b'\r\n', 76, True))
_BASIC_DECODER = _Decoder(_Decoding(_FROM_BASE64, False))
_URL_DECODER = _Decoder(_Decoding(_FROM_BASE64_URL, False))
_MIME_DECODER = _Decoder(_Decoding(_FROM_BASE64, True))


@java_class('java.util.Base64')
class Base64(JavaObject):
    Encoder = _Encoder
    Decoder = _Decoder

    @staticmethod
    def getEncoder():
        return _BASIC_ENCODER

    @staticmethod
    def getUrlEncoder():
        return _URL_ENCODER

    @staticmethod
    def getMimeEncoder(*arguments):
        if not arguments:
            return _MIME_ENCODER
        line_length, separator = int(arguments[0]), arguments[1]
        if separator is None:
            raise _exc('java.lang.NullPointerException')
        data = read_bytes(separator, 0, len(separator))
        for value in data:
            if _FROM_BASE64[value] != -1:
                raise _exc('java.lang.IllegalArgumentException', 'Illegal base64 line separator character 0x' + format(value, 'x'))
        line_length &= ~3
        if line_length <= 0:
            return _BASIC_ENCODER
        return _Encoder(_Encoding(_BASE64, data, line_length, True))

    @staticmethod
    def getDecoder():
        return _BASIC_DECODER

    @staticmethod
    def getUrlDecoder():
        return _URL_DECODER

    @staticmethod
    def getMimeDecoder():
        return _MIME_DECODER


@java_interface('java.util.Observer')
class Observer(JavaObject):
    def update(self, observable, argument):
        raise _exc('java.lang.AbstractMethodError', 'java.util.Observer.update')


@java_class('java.util.Observable')
class Observable(JavaObject):
    def __init__(self):
        self._observers = []
        self._changed = False
        self._observable_lock = threading.RLock()

    def _guard(self):
        if '_observable_lock' not in self.__dict__:
            Observable.__init__(self)
        return self._observable_lock

    def addObserver(self, observer):
        if observer is None:
            raise _exc('java.lang.NullPointerException')
        with self._guard():
            if not any(jcollections.jequals(existing, observer) for existing in self._observers):
                self._observers.append(observer)

    def deleteObserver(self, observer):
        with self._guard():
            for index, existing in enumerate(self._observers):
                if jcollections.jequals(existing, observer):
                    del self._observers[index]
                    return

    def notifyObservers(self, *arguments):
        argument = arguments[0] if arguments else None
        with self._guard():
            if not self._changed:
                return
            observers = list(self._observers)
            self.clearChanged()
        for observer in reversed(observers):
            _call(observer, self, argument, method='update')

    def deleteObservers(self):
        with self._guard():
            self._observers = []

    def setChanged(self):
        with self._guard():
            self._changed = True

    def clearChanged(self):
        with self._guard():
            self._changed = False

    def hasChanged(self):
        with self._guard():
            return self._changed

    def countObservers(self):
        with self._guard():
            return len(self._observers)


@java_interface('java.util.EventListener')
class EventListener(JavaObject):
    pass


@java_class('java.util.EventObject')
class EventObject(Serializable):
    def __init__(self, source):
        if source is None:
            raise _exc('java.lang.IllegalArgumentException', 'null source')
        self.source = source

    def getSource(self):
        return self.source

    def toString(self):
        return '%s[source=%s]' % (type(self).__javaclass__.getName(), jcollections.jstr(self.source))


@java_class('java.util.EventListenerProxy')
class EventListenerProxy(EventListener):
    def __init__(self, listener):
        self._listener = listener

    def getListener(self):
        return self._listener


@java_class('java.util.ServiceConfigurationError')
class ServiceConfigurationError(java_lang.Error):
    java_name = 'java.util.ServiceConfigurationError'


_SERVICES = 'META-INF/services/'


def _service_error(service, message, cause=None):
    text = service.getName() + ': ' + message
    return ServiceConfigurationError(text) if cause is None else ServiceConfigurationError(text, cause)


def _identifier_start(character):
    return character.isalpha() or character in '_$'


def _identifier_part(character):
    return character.isalnum() or character in '_$'


def _service_names(service, url, stream):
    names = []
    reader = jvm.require_class('java.io.BufferedReader')._python_class(
        jvm.require_class('java.io.InputStreamReader')._python_class(stream, 'UTF-8'))
    number = 0
    try:
        while True:
            line = reader.readLine()
            if line is None:
                return names
            number += 1
            comment = line.find('#')
            if comment >= 0:
                line = line[:comment]
            line = line.strip()
            if not line:
                continue
            if ' ' in line or '\t' in line:
                raise _service_error(service, '%s:%d: Illegal configuration-file syntax' % (jcollections.jstr(url), number))
            valid = _identifier_start(line[0]) and all(_identifier_part(character) or character == '.' for character in line[1:])
            if not valid:
                raise _service_error(service, '%s:%d: Illegal provider-class name: %s' % (jcollections.jstr(url), number, line))
            if line not in names:
                names.append(line)
    finally:
        reader.close()


@java_interface('java.util.ServiceLoader$Provider')
class _Provider(jvm.require_class('java.util.function.Supplier')._python_class):
    def type(self):
        raise _exc('java.lang.AbstractMethodError', 'java.util.ServiceLoader$Provider.type')


class _ServiceProvider(_Provider):
    def __init__(self, loader, provider_class):
        self._loader = loader
        self._class = provider_class

    def type(self):
        return self._class

    def get(self):
        return self._loader._instantiate(self._class)

    def equals(self, other):
        return isinstance(other, _ServiceProvider) and other._class is self._class

    def hashCode(self):
        return self._class.hashCode()


jvm.register(_ServiceProvider, 'java.util.ServiceLoader$ProviderImpl')


class _ServiceIterator(jvm.require_class('java.util.Iterator')._python_class):
    def __init__(self, loader):
        self._loader = loader
        self._index = 0

    def hasNext(self):
        return self._loader._provider(self._index) is not None

    def next(self):
        provider = self._loader._provider(self._index)
        if provider is None:
            raise _exc('java.util.NoSuchElementException')
        self._index += 1
        return provider.get()

    def remove(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def __iter__(self):
        return self

    def __next__(self):
        if not self.hasNext():
            raise StopIteration
        return self.next()


jvm.register(_ServiceIterator, 'java.util.ServiceLoader$LazyClassPathLookupIterator')


@java_class('java.util.ServiceLoader')
class ServiceLoader(jvm.require_class('java.lang.Iterable')._python_class):
    Provider = _Provider

    def __init__(self, service, loader):
        if service is None:
            raise _exc('java.lang.NullPointerException', 'Service interface cannot be null')
        self._service = jvm.find_class(service)
        self._loader = loader if loader is not None else java_lang.ClassLoader.getSystemClassLoader()
        self._lock = threading.Lock()
        self.reload()

    @staticmethod
    def load(service, *loader):
        if loader:
            return ServiceLoader(service, loader[0])
        return ServiceLoader(service, java_lang.Thread.currentThread().getContextClassLoader())

    @staticmethod
    def loadInstalled(service):
        return ServiceLoader(service, java_lang.BootClassLoader.getInstance())

    def reload(self):
        with self._lock:
            self._providers = []
            self._pending = None

    def _configurations(self):
        try:
            found = self._loader.getResources(_SERVICES + self._service.getName())
        except IOException as error:
            raise _service_error(self._service, 'Error locating configuration files', error)
        names = []
        while found.hasMoreElements():
            url = found.nextElement()
            try:
                stream = url.openStream()
            except IOException as error:
                raise _service_error(self._service, 'Error reading configuration file', error)
            for name in _service_names(self._service, url, stream):
                if name not in names:
                    names.append(name)
        return names

    def _resolve(self, name):
        try:
            provider_class = java_lang.Class.forName(name, False, self._loader)
        except jvm.ClassNotFoundException:
            raise _service_error(self._service, 'Provider ' + name + ' not found')
        if not self._service.isAssignableFrom(provider_class):
            raise _service_error(self._service, 'Provider ' + name + ' not a subtype')
        return provider_class

    def _instantiate(self, provider_class):
        try:
            return provider_class.newInstance()
        except Exception as error:
            raise _service_error(self._service, 'Provider ' + provider_class.getName() + ' could not be instantiated', error)

    def _provider(self, index):
        with self._lock:
            if index < len(self._providers):
                return self._providers[index]
            pending = self._pending
        if pending is None:
            pending = list(self._configurations())
            with self._lock:
                if self._pending is None:
                    self._pending = pending
                pending = self._pending
        with self._lock:
            if index < len(self._providers):
                return self._providers[index]
            if not self._pending:
                return None
            name = self._pending.pop(0)
        provider = _ServiceProvider(self, self._resolve(name))
        with self._lock:
            self._providers.append(provider)
            return self._providers[index] if index < len(self._providers) else provider

    def _providers_from(self):
        index = 0
        while True:
            provider = self._provider(index)
            if provider is None:
                return
            yield provider
            index += 1

    def iterator(self):
        return _ServiceIterator(self)

    def __iter__(self):
        for provider in self._providers_from():
            yield provider.get()

    def stream(self):
        return jstreams.Stream(self._providers_from())

    def findFirst(self):
        for provider in self._providers_from():
            return jcollections.Optional.of(provider.get())
        return jcollections.Optional.empty()

    def toString(self):
        return 'java.util.ServiceLoader[' + self._service.getName() + ']'
