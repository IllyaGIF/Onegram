import ctypes
import functools
import threading
import weakref

from onegram import jcollections, jvm
from onegram.emulation import java_locale, native_icu
from onegram.emulation.java_lang_core import Cloneable, Comparable, String
from onegram.emulation.java_util_collections import Comparator
from onegram.jvm import JavaObject, java_class

_ICU_STRENGTH = {0: 0, 1: 1, 2: 2, 3: 15}
_ICU_IDENTICAL = 15
_UCOL_NORMALIZATION_MODE = 4
_UCOL_OFF = 16
_UCOL_ON = 17
_UCOL_DEFAULT = -1
_NULLORDER = -1

_pointer = ctypes.c_void_p
_status_pointer = ctypes.POINTER(ctypes.c_int32)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _api(name, restype, *argtypes):
    return native_icu.function(name, restype, *argtypes)


def _close(handle):
    _api('ucol_close', None, _pointer)(handle)


def _close_elements(handle):
    _api('ucol_closeElements', None, _pointer)(handle)


class _Handle(object):
    def __init__(self, handle, closer):
        self.handle = handle
        self._finalizer = weakref.finalize(self, closer, handle)


def _open_locale(identifier):
    status = native_icu.status()
    handle = _api('ucol_open', _pointer, ctypes.c_char_p, _status_pointer)(identifier.encode('ascii'), ctypes.byref(status))
    native_icu.check(status)
    return _Handle(handle, _close)


def _open_rules(rules):
    from onegram.emulation.java_text_format import ParseException
    buffer, length = native_icu.uchars(rules)
    error = native_icu.UParseError()
    status = native_icu.status()
    handle = _api('ucol_openRules', _pointer, ctypes.c_char_p, ctypes.c_int32, ctypes.c_int, ctypes.c_int, ctypes.POINTER(native_icu.UParseError),
                  _status_pointer)(buffer, length, _UCOL_DEFAULT, _UCOL_DEFAULT, ctypes.byref(error), ctypes.byref(status))
    try:
        native_icu.check(status)
    except native_icu.ICUError as failure:
        raise ParseException(failure.name, error.offset)
    return _Handle(handle, _close)


def _clone(source):
    size = ctypes.c_int32(1)
    status = native_icu.status()
    handle = _api('ucol_safeClone', _pointer, _pointer, _pointer, _status_pointer, _status_pointer)(source.handle, None, ctypes.byref(size), ctypes.byref(status))
    native_icu.check(status)
    return _Handle(handle, _close)


@java_class('java.text.CollationKey')
class CollationKey(Comparable):
    def __init__(self, source, key=None):
        if source is None:
            raise _exc('java.lang.NullPointerException')
        self._source = source
        self._key = key

    def compareTo(self, other):
        if self._key < other._key:
            return -1
        if self._key > other._key:
            return 1
        return 0

    def getSourceString(self):
        return self._source

    def toByteArray(self):
        return jvm.array_type('byte')([value - 256 if value > 127 else value for value in self._key])

    def equals(self, other):
        return isinstance(other, CollationKey) and other._key == self._key

    def hashCode(self):
        key = self._key
        units = []
        index = 0
        while index + 1 < len(key) and key[index] != 0 and key[index + 1] != 0:
            units.append(chr((key[index] << 8) | key[index + 1]))
            index += 2
        if index < len(key) and key[index] != 0:
            units.append(chr(key[index] << 8))
        return String.hashCode(''.join(units))


@java_class('java.text.Collator')
class Collator(Comparator, Cloneable):
    PRIMARY = 0
    SECONDARY = 1
    TERTIARY = 2
    IDENTICAL = 3
    NO_DECOMPOSITION = 0
    CANONICAL_DECOMPOSITION = 1
    FULL_DECOMPOSITION = 2
    _cache = {}
    _cache_lock = threading.Lock()

    def __init__(self, *arguments):
        self._native = None
        self._rules = None

    @staticmethod
    def getInstance(locale=None):
        if locale is None:
            locale = java_locale.Locale.getDefault()
        identifier = java_locale.icu_identifier(locale)
        with Collator._cache_lock:
            prototype = Collator._cache.get(identifier)
            if prototype is None:
                prototype = RuleBasedCollator._wrap(_open_locale(identifier))
                Collator._cache[identifier] = prototype
        return prototype.clone()

    @staticmethod
    def getAvailableLocales():
        count = _api('ucol_countAvailable', ctypes.c_int32)()
        available = _api('ucol_getAvailable', ctypes.c_char_p, ctypes.c_int32)
        locales = []
        for index in range(count):
            identifier = available(index).decode('ascii')
            locales.append(java_locale.Locale.forLanguageTag(identifier.replace('_', '-')))
        return jvm.array_type(java_locale.Locale)(locales)

    def _handle(self):
        return self._native.handle

    def compare(self, left, right):
        if left is None or right is None:
            raise _exc('java.lang.NullPointerException')
        if not isinstance(left, str) or not isinstance(right, str):
            raise _exc('java.lang.ClassCastException')
        first, first_length = native_icu.uchars(left)
        second, second_length = native_icu.uchars(right)
        return _api('ucol_strcoll', ctypes.c_int, _pointer, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32)(
            self._handle(), first, first_length, second, second_length)

    def equals(self, *arguments):
        if len(arguments) == 2:
            return self.compare(arguments[0], arguments[1]) == 0
        other = arguments[0]
        if self is other:
            return True
        return (isinstance(other, Collator) and type(other) is type(self) and other.getRules() == self.getRules()
                and other.getStrength() == self.getStrength() and other.getDecomposition() == self.getDecomposition())

    def hashCode(self):
        return jcollections._int32(String.hashCode(self.getRules()) ^ self.getStrength() ^ (self.getDecomposition() << 4))

    def getCollationKey(self, source):
        if source is None:
            return None
        buffer, length = native_icu.uchars(source)
        sort_key = _api('ucol_getSortKey', ctypes.c_int32, _pointer, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32)
        size = sort_key(self._handle(), buffer, length, None, 0)
        output = ctypes.create_string_buffer(size)
        sort_key(self._handle(), buffer, length, output, size)
        return CollationKey(source, output.raw[:size])

    def getStrength(self):
        value = _api('ucol_getStrength', ctypes.c_int, _pointer)(self._handle())
        return Collator.IDENTICAL if value == _ICU_IDENTICAL else value

    def setStrength(self, strength):
        strength = int(strength)
        if strength not in _ICU_STRENGTH:
            raise _exc('java.lang.IllegalArgumentException', 'Incorrect comparison level.')
        _api('ucol_setStrength', None, _pointer, ctypes.c_int)(self._handle(), _ICU_STRENGTH[strength])

    def getDecomposition(self):
        status = native_icu.status()
        value = _api('ucol_getAttribute', ctypes.c_int, _pointer, ctypes.c_int, _status_pointer)(self._handle(), _UCOL_NORMALIZATION_MODE, ctypes.byref(status))
        native_icu.check(status)
        return Collator.NO_DECOMPOSITION if value == _UCOL_OFF else Collator.CANONICAL_DECOMPOSITION

    def setDecomposition(self, mode):
        mode = int(mode)
        if mode not in (0, 1, 2):
            raise _exc('java.lang.IllegalArgumentException', 'Wrong decomposition mode.')
        status = native_icu.status()
        _api('ucol_setAttribute', None, _pointer, ctypes.c_int, ctypes.c_int, _status_pointer)(
            self._handle(), _UCOL_NORMALIZATION_MODE, _UCOL_OFF if mode == 0 else _UCOL_ON, ctypes.byref(status))
        native_icu.check(status)

    def getRules(self):
        length = ctypes.c_int32(0)
        pointer = _api('ucol_getRules', ctypes.c_void_p, _pointer, _status_pointer)(self._handle(), ctypes.byref(length))
        return native_icu.from_uchars(pointer, length.value)

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        copy._native = _clone(self._native)
        return copy

    def __call__(self, left, right):
        return self.compare(left, right)


@java_class('java.text.RuleBasedCollator')
class RuleBasedCollator(Collator):
    def __init__(self, rules):
        Collator.__init__(self)
        if rules is None:
            raise _exc('java.lang.NullPointerException', 'rules == null')
        self._native = _open_rules(rules)

    @classmethod
    def _wrap(cls, native):
        instance = cls.__new__(cls)
        Collator.__init__(instance)
        instance._native = native
        return instance

    def getCollationElementIterator(self, source):
        if source is None:
            raise _exc('java.lang.NullPointerException', 'source == null')
        if not isinstance(source, str):
            from onegram.emulation import java_text_iterator
            source = java_text_iterator.iterator_text(source)
        return CollationElementIterator(self, source)


@java_class('java.text.CollationElementIterator')
class CollationElementIterator(JavaObject):
    NULLORDER = _NULLORDER

    def __init__(self, collator, text):
        self._collator = collator
        buffer, length = native_icu.uchars(text)
        status = native_icu.status()
        handle = _api('ucol_openElements', _pointer, _pointer, ctypes.c_char_p, ctypes.c_int32, _status_pointer)(
            collator._handle(), buffer, length, ctypes.byref(status))
        native_icu.check(status)
        self._buffer = buffer
        self._native = _Handle(handle, _close_elements)

    def reset(self):
        _api('ucol_reset', None, _pointer)(self._native.handle)

    def _step(self, name):
        status = native_icu.status()
        value = _api(name, ctypes.c_int32, _pointer, _status_pointer)(self._native.handle, ctypes.byref(status))
        native_icu.check(status)
        return value

    def next(self):
        return self._step('ucol_next')

    def previous(self):
        return self._step('ucol_previous')

    @staticmethod
    def primaryOrder(order):
        return (int(order) & 0xffffffff) >> 16

    @staticmethod
    def secondaryOrder(order):
        return (int(order) >> 8) & 0xff

    @staticmethod
    def tertiaryOrder(order):
        return int(order) & 0xff

    def setOffset(self, offset):
        status = native_icu.status()
        _api('ucol_setOffset', None, _pointer, ctypes.c_int32, _status_pointer)(self._native.handle, int(offset), ctypes.byref(status))
        native_icu.check(status)

    def getOffset(self):
        return _api('ucol_getOffset', ctypes.c_int32, _pointer)(self._native.handle)

    def getMaxExpansion(self, order):
        return _api('ucol_getMaxExpansion', ctypes.c_int32, _pointer, ctypes.c_int32)(self._native.handle, int(order))

    def setText(self, source):
        if not isinstance(source, str):
            from onegram.emulation import java_text_iterator
            source = java_text_iterator.iterator_text(source)
        buffer, length = native_icu.uchars(source)
        status = native_icu.status()
        _api('ucol_setText', None, _pointer, ctypes.c_char_p, ctypes.c_int32, _status_pointer)(self._native.handle, buffer, length, ctypes.byref(status))
        native_icu.check(status)
        self._buffer = buffer


def sort_key(collator=None):
    collator = collator or Collator.getInstance()
    return functools.cmp_to_key(collator.compare)
