from onegram import jcollections
from onegram.emulation.java_lang_core import Cloneable, String, compose, utf16
from onegram.jvm import java_class, java_interface

DONE = '￿'


def _exc(name, message=None):
    return jcollections._exc(name, message)


@java_interface('java.text.CharacterIterator')
class CharacterIterator(Cloneable):
    DONE = DONE


@java_class('java.text.StringCharacterIterator')
class StringCharacterIterator(CharacterIterator):
    def __init__(self, text, *arguments):
        if text is None:
            raise _exc('java.lang.NullPointerException')
        units = utf16(str(text))
        if len(arguments) == 3:
            begin, end, position = (int(value) for value in arguments)
        else:
            begin, end = 0, len(units)
            position = int(arguments[0]) if arguments else 0
        if begin < 0 or begin > end or end > len(units):
            raise _exc('java.lang.IllegalArgumentException', 'Invalid substring range')
        if position < begin or position > end:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid position')
        self._text = str(text)
        self._units = units
        self._begin = begin
        self._end = end
        self._position = position

    def setText(self, text):
        if text is None:
            raise _exc('java.lang.NullPointerException')
        self._text = str(text)
        self._units = utf16(self._text)
        self._begin = 0
        self._end = len(self._units)
        self._position = 0

    def first(self):
        self._position = self._begin
        return self.current()

    def last(self):
        self._position = self._end - 1 if self._end != self._begin else self._end
        return self.current()

    def setIndex(self, position):
        position = int(position)
        if position < self._begin or position > self._end:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid index')
        self._position = position
        return self.current()

    def current(self):
        if self._begin <= self._position < self._end:
            return self._units[self._position]
        return DONE

    def next(self):
        if self._position < self._end - 1:
            self._position += 1
            return self._units[self._position]
        self._position = self._end
        return DONE

    def previous(self):
        if self._position > self._begin:
            self._position -= 1
            return self._units[self._position]
        return DONE

    def getBeginIndex(self):
        return self._begin

    def getEndIndex(self):
        return self._end

    def getIndex(self):
        return self._position

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, StringCharacterIterator) or self.hashCode() != other.hashCode():
            return False
        return (self._text == other._text and self._position == other._position and self._begin == other._begin
                and self._end == other._end)

    def hashCode(self):
        return jcollections._int32(String.hashCode(self._text) ^ self._position ^ self._begin ^ self._end)

    def clone(self):
        copy = StringCharacterIterator.__new__(StringCharacterIterator)
        copy.__dict__.update(self.__dict__)
        return copy


def iterator_text(iterator):
    if iterator is None:
        raise _exc('java.lang.NullPointerException')
    saved = iterator.getIndex()
    units = []
    character = iterator.first()
    while iterator.getIndex() < iterator.getEndIndex():
        units.append(character)
        character = iterator.next()
    iterator.setIndex(saved)
    return compose(''.join(units))
