import ctypes
import unicodedata

from onegram import jcollections
from onegram.emulation import java_locale, native_icu
from onegram.emulation.java_lang import IllegalArgumentException
from onegram.emulation.java_lang_core import Cloneable, Enum, compose, define_enum, utf16
from onegram.emulation.java_locale import Locale
from onegram.emulation.java_text_iterator import StringCharacterIterator
from onegram.jvm import JavaObject, java_class

_DONE = -1
_CHARACTER, _WORD, _LINE, _SENTENCE = range(4)
_pointer = ctypes.c_void_p
_status_pointer = ctypes.POINTER(ctypes.c_int32)
_LEVEL_OVERRIDE = 0x80
_LEVEL_DEFAULT_LTR = 0xfe
_LEVEL_DEFAULT_RTL = 0xff
_RTL_CLASSES = frozenset(('R', 'AL', 'RLE', 'RLO', 'AN'))


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _api(name, restype, *argtypes):
    return native_icu.function(name, restype, *argtypes)


class _BreakHandle(object):
    def __init__(self, kind, locale):
        status = native_icu.status()
        self._buffer, length = native_icu.uchars('')
        opener = _api('ubrk_open', _pointer, ctypes.c_int, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int32, _status_pointer)
        self.pointer = opener(kind, java_locale.icu_identifier(locale).encode('ascii', 'replace'), self._buffer, length, ctypes.byref(status))
        native_icu.check(status)
        self.kind = kind
        self.locale = locale

    def set_text(self, units):
        status = native_icu.status()
        self._buffer, length = native_icu.uchars(compose(units))
        _api('ubrk_setText', None, _pointer, ctypes.c_char_p, ctypes.c_int32, _status_pointer)(self.pointer, self._buffer, length, ctypes.byref(status))
        native_icu.check(status)

    def call(self, name, *arguments):
        argtypes = (_pointer,) + (ctypes.c_int32,) * len(arguments)
        return _api(name, ctypes.c_int32, *argtypes)(self.pointer, *arguments)

    def close(self):
        if self.pointer:
            _api('ubrk_close', None, _pointer)(self.pointer)
            self.pointer = None

    def __del__(self):
        try:
            self.close()
        except OSError:
            pass


@java_class('java.text.BreakIterator')
class BreakIterator(Cloneable):
    DONE = _DONE

    def __init__(self):
        pass

    @staticmethod
    def getWordInstance(*locale):
        return _IcuBreakIterator(_WORD, locale[0] if locale else Locale.getDefault())

    @staticmethod
    def getLineInstance(*locale):
        return _IcuBreakIterator(_LINE, locale[0] if locale else Locale.getDefault())

    @staticmethod
    def getCharacterInstance(*locale):
        return _IcuBreakIterator(_CHARACTER, locale[0] if locale else Locale.getDefault())

    @staticmethod
    def getSentenceInstance(*locale):
        return _IcuBreakIterator(_SENTENCE, locale[0] if locale else Locale.getDefault())

    @staticmethod
    def getAvailableLocales():
        return Locale.getAvailableLocales()

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        return copy


@java_class('java.text.IcuIteratorWrapper')
class _IcuBreakIterator(BreakIterator):
    def __init__(self, kind, locale):
        BreakIterator.__init__(self)
        if locale is None:
            raise _exc('java.lang.NullPointerException')
        self._handle = _BreakHandle(kind, locale)
        self._iterator = StringCharacterIterator('')
        self._begin = 0
        self._end = 0

    def _offset(self, value):
        return _DONE if value == _DONE else value + self._begin

    def _check(self, offset):
        if offset < self._begin or offset > self._end:
            raise IllegalArgumentException('Valid range is [%d %d]' % (self._begin, self._end))

    def first(self):
        return self._offset(self._handle.call('ubrk_first'))

    def last(self):
        return self._offset(self._handle.call('ubrk_last'))

    def next(self, *count):
        if not count:
            return self._offset(self._handle.call('ubrk_next'))
        steps = int(count[0])
        result = self.current()
        while steps > 0 and result != _DONE:
            result = self.next()
            steps -= 1
        while steps < 0 and result != _DONE:
            result = self.previous()
            steps += 1
        return result

    def previous(self):
        return self._offset(self._handle.call('ubrk_previous'))

    def following(self, offset):
        offset = int(offset)
        self._check(offset)
        return self._offset(self._handle.call('ubrk_following', offset - self._begin))

    def preceding(self, offset):
        offset = int(offset)
        self._check(offset)
        return self._offset(self._handle.call('ubrk_preceding', offset - self._begin))

    def isBoundary(self, offset):
        offset = int(offset)
        self._check(offset)
        return bool(self._handle.call('ubrk_isBoundary', offset - self._begin))

    def current(self):
        return self._offset(self._handle.call('ubrk_current'))

    def getText(self):
        return self._iterator

    def setText(self, text):
        if text is None:
            raise _exc('java.lang.NullPointerException')
        if isinstance(text, str):
            self._iterator = StringCharacterIterator(text)
        else:
            text.current()
            self._iterator = text
        begin = self._iterator.getBeginIndex()
        end = self._iterator.getEndIndex()
        saved = self._iterator.getIndex()
        units = []
        character = self._iterator.setIndex(begin)
        while self._iterator.getIndex() < end:
            units.append(character)
            character = self._iterator.next()
        self._iterator.setIndex(saved)
        self._begin = begin
        self._end = end
        self._handle.set_text(''.join(units))
        self._handle.call('ubrk_first')

    def clone(self):
        copy = _IcuBreakIterator(self._handle.kind, self._handle.locale)
        copy.setText(self._iterator.clone())
        position = self.current()
        if position > copy._begin:
            copy.following(position - 1)
        return copy

    def equals(self, other):
        return isinstance(other, _IcuBreakIterator) and self._handle.kind == other._handle.kind and jcollections.jequals(self._iterator, other._iterator) \
            and self.current() == other.current()

    def hashCode(self):
        return jcollections._int32(self._handle.kind * 31 + jcollections.jhash(self._iterator))


@java_class('java.text.Normalizer$Form')
class Form(Enum):
    pass


define_enum(Form, ('NFD', 'NFC', 'NFKD', 'NFKC'))


@java_class('java.text.Normalizer')
class Normalizer(JavaObject):
    Form = Form

    def __init__(self):
        raise _exc('java.lang.IllegalAccessError', 'java.text.Normalizer')

    @staticmethod
    def normalize(source, form):
        if source is None or form is None:
            raise _exc('java.lang.NullPointerException')
        return utf16(unicodedata.normalize(form.name(), compose(jcollections.jstr(source))))

    @staticmethod
    def isNormalized(source, form):
        if source is None or form is None:
            raise _exc('java.lang.NullPointerException')
        return unicodedata.is_normalized(form.name(), compose(jcollections.jstr(source)))


class _BidiHandle(object):
    def __init__(self):
        self.pointer = _api('ubidi_open', _pointer)()
        self.keep = ()

    def __del__(self):
        if self.pointer:
            try:
                _api('ubidi_close', None, _pointer)(self.pointer)
            except OSError:
                pass
            self.pointer = None


@java_class('java.text.Bidi')
class Bidi(JavaObject):
    DIRECTION_LEFT_TO_RIGHT = 0
    DIRECTION_RIGHT_TO_LEFT = 1
    DIRECTION_DEFAULT_LEFT_TO_RIGHT = -2
    DIRECTION_DEFAULT_RIGHT_TO_LEFT = -1

    def __init__(self, *arguments):
        if len(arguments) == 2:
            paragraph, flags = arguments
            if paragraph is None:
                raise IllegalArgumentException('paragraph is null')
            units = utf16(str(paragraph))
            self._setup(units, 0, None, 0, len(units), int(flags))
            return
        if len(arguments) == 1:
            iterator = arguments[0]
            if iterator is None:
                raise IllegalArgumentException('paragraph is null')
            units = []
            character = iterator.first()
            while iterator.getIndex() < iterator.getEndIndex():
                units.append(character)
                character = iterator.next()
            self._setup(''.join(units), 0, None, 0, len(units), Bidi.DIRECTION_LEFT_TO_RIGHT)
            return
        text, text_start, embeddings, embedding_start, length, flags = arguments
        if text is None:
            raise IllegalArgumentException('text is null')
        self._setup(''.join(text) if not isinstance(text, str) else text, int(text_start), embeddings, int(embedding_start), int(length), int(flags))

    def _setup(self, text, start, embeddings, embedding_start, length, flags):
        if length < 0:
            raise IllegalArgumentException('bad length: %d' % length)
        if start < 0 or length > len(text) - start:
            raise IllegalArgumentException('bad range: %d length: %d for text of length: %d' % (start, length, len(text)))
        if embeddings is not None and (embedding_start < 0 or length > len(embeddings) - embedding_start):
            raise IllegalArgumentException('bad range: %d length: %d for embeddings of length: %d' % (embedding_start, length, len(embeddings)))
        level = {Bidi.DIRECTION_LEFT_TO_RIGHT: 0, Bidi.DIRECTION_RIGHT_TO_LEFT: 1, Bidi.DIRECTION_DEFAULT_RIGHT_TO_LEFT: _LEVEL_DEFAULT_RTL}.get(
            flags, _LEVEL_DEFAULT_LTR)
        self._handle = _BidiHandle()
        self._parent = None
        self._text = text[start:start + length]
        buffer, count = native_icu.uchars(compose(self._text))
        levels = None
        if embeddings is not None:
            values = []
            for index in range(length):
                value = int(embeddings[embedding_start + index])
                values.append(((-value) | _LEVEL_OVERRIDE) & 0xff if value < 0 else value & 0xff)
            levels = (ctypes.c_uint8 * max(length, 1))(*values)
        self._handle.keep = (buffer, levels)
        status = native_icu.status()
        _api('ubidi_setPara', None, _pointer, ctypes.c_char_p, ctypes.c_int32, ctypes.c_uint8, ctypes.c_void_p, _status_pointer)(
            self._handle.pointer, buffer, count, level, ctypes.cast(levels, ctypes.c_void_p) if levels is not None else None, ctypes.byref(status))
        native_icu.check(status)

    def _value(self, name, restype):
        return _api(name, restype, _pointer)(self._handle.pointer)

    def createLineBidi(self, start, limit):
        start, limit = int(start), int(limit)
        length = self.getLength()
        if not 0 <= start < limit:
            raise IllegalArgumentException('Value %d is out of range 0 to %d' % (start, limit))
        if not 0 <= limit < length + 1:
            raise IllegalArgumentException('Value %d is out of range 0 to %d' % (limit, length + 1))
        line = Bidi.__new__(Bidi)
        line._handle = _BidiHandle()
        line._parent = self
        line._text = self._text[start:limit]
        status = native_icu.status()
        _api('ubidi_setLine', None, _pointer, ctypes.c_int32, ctypes.c_int32, _pointer, _status_pointer)(
            self._handle.pointer, start, limit, line._handle.pointer, ctypes.byref(status))
        native_icu.check(status)
        return line

    def _direction(self):
        return self._value('ubidi_getDirection', ctypes.c_int)

    def isMixed(self):
        return self._direction() == 2

    def isLeftToRight(self):
        return self._direction() == 0

    def isRightToLeft(self):
        return self._direction() == 1

    def getLength(self):
        return self._value('ubidi_getLength', ctypes.c_int32)

    def getBaseLevel(self):
        return self._value('ubidi_getParaLevel', ctypes.c_uint8)

    def baseIsLeftToRight(self):
        return (self.getBaseLevel() & 1) == 0

    def getLevelAt(self, offset):
        offset = int(offset)
        if offset < 0 or offset >= self.getLength():
            return self.getBaseLevel()
        return _api('ubidi_getLevelAt', ctypes.c_uint8, _pointer, ctypes.c_int32)(self._handle.pointer, offset)

    def _runs(self):
        runs = []
        position = 0
        length = self.getLength()
        getter = _api('ubidi_getLogicalRun', None, _pointer, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32), ctypes.POINTER(ctypes.c_uint8))
        while position < length:
            limit = ctypes.c_int32(0)
            level = ctypes.c_uint8(0)
            getter(self._handle.pointer, position, ctypes.byref(limit), ctypes.byref(level))
            runs.append((position, limit.value, level.value))
            if limit.value <= position:
                break
            position = limit.value
        return runs or [(0, 0, self.getBaseLevel())]

    def getRunCount(self):
        return len(self._runs())

    def _run(self, run):
        runs = self._runs()
        run = int(run)
        if run < 0 or run >= len(runs):
            raise IllegalArgumentException('Value %d is out of range 0 to %d' % (run, len(runs)))
        return runs[run]

    def getRunLevel(self, run):
        return self._run(run)[2]

    def getRunStart(self, run):
        runs = self._runs()
        if len(runs) == 1:
            return 0
        if int(run) == len(runs):
            return self.getLength()
        return self._run(run)[0]

    def getRunLimit(self, run):
        runs = self._runs()
        if len(runs) == 1:
            return self.getLength()
        return self._run(run)[1]

    @staticmethod
    def requiresBidi(text, start, limit):
        start, limit = int(start), int(limit)
        if start < 0 or start > limit or limit > len(text):
            raise IllegalArgumentException('Value start %d is out of range 0 to %d' % (start, limit))
        for character in compose(''.join(text[start:limit])):
            if unicodedata.bidirectional(character) in _RTL_CLASSES:
                return True
        return False

    @staticmethod
    def reorderVisually(levels, level_start, objects, object_start, count):
        level_start, object_start, count = int(level_start), int(object_start), int(count)
        if count < 0:
            raise IllegalArgumentException('count %d must be >= 0' % count)
        if level_start < 0 or level_start + count > len(levels):
            raise IllegalArgumentException('levelStart %d and count %d out of range [0, %d]' % (level_start, count, len(levels)))
        if object_start < 0 or object_start + count > len(objects):
            raise IllegalArgumentException('objectStart %d and count %d out of range [0, %d]' % (object_start, count, len(objects)))
        if count == 0:
            return
        values = (ctypes.c_uint8 * count)(*[int(level) & 0xff for level in levels[level_start:level_start + count]])
        index_map = (ctypes.c_int32 * count)()
        _api('ubidi_reorderVisual', None, ctypes.c_void_p, ctypes.c_int32, ctypes.c_void_p)(
            ctypes.cast(values, ctypes.c_void_p), count, ctypes.cast(index_map, ctypes.c_void_p))
        original = [objects[object_start + index] for index in range(count)]
        for index in range(count):
            objects[object_start + index] = original[index_map[index]]

    def toString(self):
        return '%s[direction: %d baseLevel: %d length: %d runs: %d]' % (type(self).__javaclass__.getName(), self._direction(), self.getBaseLevel(),
                                                                       self.getLength(), self.getRunCount())

