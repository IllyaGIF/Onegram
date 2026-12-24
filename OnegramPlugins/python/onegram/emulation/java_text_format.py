from onegram import jcollections
from onegram.emulation import java_lang
from onegram.emulation.java_io import Serializable
from onegram.emulation.java_lang_core import Cloneable, StringBuffer, compose, utf16
from onegram.emulation.java_text_iterator import DONE, CharacterIterator
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


def unit_length(text):
    return len(utf16(text))


@java_class('java.text.ParseException')
class ParseException(java_lang.Exception):
    java_name = 'java.text.ParseException'

    def __init__(self, message, offset):
        java_lang.Exception.__init__(self, message)
        self.errorOffset = int(offset)

    def getErrorOffset(self):
        return self.errorOffset


@java_class('java.text.AttributedCharacterIterator$Attribute')
class Attribute(Serializable):
    def __init__(self, name):
        self._name = name

    def getName(self):
        return self._name

    def toString(self):
        return '%s(%s)' % (type(self).__javaclass__.getName(), self._name)

    def readResolve(self):
        if type(self) is not Attribute:
            raise _exc('java.io.InvalidObjectException', 'subclass didn\'t correctly implement readResolve')
        for constant in (Attribute.LANGUAGE, Attribute.READING, Attribute.INPUT_METHOD_SEGMENT):
            if constant._name == self._name:
                return constant
        raise _exc('java.io.InvalidObjectException', 'unknown attribute name')


Attribute.LANGUAGE = Attribute('language')
Attribute.READING = Attribute('reading')
Attribute.INPUT_METHOD_SEGMENT = Attribute('input_method_segment')


@java_interface('java.text.AttributedCharacterIterator')
class AttributedCharacterIterator(CharacterIterator):
    Attribute = Attribute


@java_class('java.text.Annotation')
class Annotation(JavaObject):
    def __init__(self, value):
        self._value = value

    def getValue(self):
        return self._value

    def toString(self):
        return '%s[value=%s]' % (type(self).__javaclass__.getName(), jcollections.jstr(self._value))


@java_class('java.text.Format$Field')
class Field(Attribute):
    pass


@java_class('java.text.FieldPosition')
class FieldPosition(JavaObject):
    def __init__(self, *arguments):
        self.field = 0
        self.attribute = None
        self.beginIndex = 0
        self.endIndex = 0
        if len(arguments) == 2:
            self.attribute = arguments[0]
            self.field = int(arguments[1])
        elif isinstance(arguments[0], Attribute) or arguments[0] is None:
            self.attribute = arguments[0]
            self.field = -1
        else:
            self.field = int(arguments[0])

    def getFieldAttribute(self):
        return self.attribute

    def getField(self):
        return self.field

    def getBeginIndex(self):
        return self.beginIndex

    def getEndIndex(self):
        return self.endIndex

    def setBeginIndex(self, value):
        self.beginIndex = int(value)

    def setEndIndex(self, value):
        self.endIndex = int(value)

    def delegate(self):
        return _PositionDelegate(self)

    def matches(self, attribute, field=None):
        if self.attribute is not None:
            return self.attribute.equals(attribute)
        return field is not None and field == self.field

    def equals(self, other):
        if not isinstance(other, FieldPosition):
            return False
        if self.attribute is None:
            if other.attribute is not None:
                return False
        elif not self.attribute.equals(other.attribute):
            return False
        return self.beginIndex == other.beginIndex and self.endIndex == other.endIndex and self.field == other.field

    def hashCode(self):
        return jcollections._int32((self.field << 24) | (self.beginIndex << 16) | self.endIndex)

    def toString(self):
        return '%s[field=%d,attribute=%s,beginIndex=%d,endIndex=%d]' % (type(self).__javaclass__.getName(), self.field, jcollections.jstr(self.attribute),
                                                                       self.beginIndex, self.endIndex)


class _PositionDelegate(object):
    def __init__(self, position):
        self._position = position
        self._encountered = False

    def formatted(self, field, attribute, value, start, end, buffer):
        if not self._encountered and self._position.matches(attribute, field):
            self._position.setBeginIndex(start)
            self._position.setEndIndex(end)
            self._encountered = start != end


class AttributeDelegate(object):
    def __init__(self):
        self._strings = []
        self._size = 0

    def formatted(self, field, attribute, value, start, end, buffer):
        if start == end:
            return
        if start < self._size:
            index = self._size
            position = len(self._strings) - 1
            while start < index:
                string = self._strings[position]
                position -= 1
                new_index = index - string.length()
                begin = max(0, start - new_index)
                string.addAttribute(attribute, value, begin, min(end - start, string.length() - begin) + begin)
                index = new_index
        if self._size < start:
            self._strings.append(AttributedString(buffer.substring(self._size, start)))
            self._size = start
        if self._size < end:
            begin = max(start, self._size)
            string = AttributedString(buffer.substring(begin, end))
            string.addAttribute(attribute, value)
            self._strings.append(string)
            self._size = end

    def iterator(self, text):
        units = utf16(text)
        if len(units) > self._size:
            self._strings.append(AttributedString(compose(units[self._size:])))
            self._size = len(units)
        return concatenate([string.getIterator() for string in self._strings]).getIterator()


@java_class('java.text.Format')
class Format(Serializable, Cloneable):
    Field = Field

    def format(self, *arguments):
        if len(arguments) == 1:
            buffer = StringBuffer()
            self.format(arguments[0], buffer, FieldPosition(0))
            return buffer.toString()
        raise _exc('java.lang.AbstractMethodError', 'java.text.Format.format(Object, StringBuffer, FieldPosition)')

    def formatToCharacterIterator(self, value):
        return attributed_iterator(self.format(value))

    def parseObject(self, source, *position):
        if position:
            raise _exc('java.lang.AbstractMethodError', 'java.text.Format.parseObject(String, ParsePosition)')
        cursor = ParsePosition(0)
        result = self.parseObject(source, cursor)
        if cursor.index == 0:
            raise ParseException('Format.parseObject(String) failed', cursor.errorIndex)
        return result

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        return copy


def attributed_iterator(text, attribute=None, value=None):
    string = AttributedString(text)
    if attribute is not None:
        string.addAttribute(attribute, value)
    return string.getIterator()


@java_class('java.text.ParsePosition')
class ParsePosition(JavaObject):
    def __init__(self, index):
        self.index = int(index)
        self.errorIndex = -1

    def getIndex(self):
        return self.index

    def setIndex(self, index):
        self.index = int(index)

    def getErrorIndex(self):
        return self.errorIndex

    def setErrorIndex(self, index):
        self.errorIndex = int(index)

    def equals(self, other):
        return isinstance(other, ParsePosition) and self.index == other.index and self.errorIndex == other.errorIndex

    def hashCode(self):
        return jcollections._int32((self.errorIndex << 16) | self.index)

    def toString(self):
        return '%s[index=%d,errorIndex=%d]' % (type(self).__javaclass__.getName(), self.index, self.errorIndex)


def _values_match(left, right):
    if left is None:
        return right is None
    return jcollections.jequals(left, right)


def _require_attribute(attribute):
    if attribute is None:
        raise _exc('java.lang.NullPointerException')


@java_class('java.text.AttributedString')
class AttributedString(JavaObject):
    def __init__(self, source, *arguments):
        self._starts = []
        self._runs = []
        if isinstance(source, str):
            self._text = source
            self._units = utf16(source)
            if arguments:
                attributes = arguments[0]
                if attributes is None:
                    raise _exc('java.lang.NullPointerException')
                if not self._units:
                    if attributes.isEmpty():
                        return
                    raise _exc('java.lang.IllegalArgumentException', "Can't add attribute to 0-length text")
                if not attributes.isEmpty():
                    self._starts = [0]
                    self._runs = [[]]
                    for entry in attributes.entrySet():
                        self._add_run_data(entry.getKey(), entry.getValue(), 0, 1)
            return
        if source is None:
            raise _exc('java.lang.NullPointerException')
        if arguments:
            begin, end = int(arguments[0]), int(arguments[1])
            keys = arguments[2] if len(arguments) > 2 else None
        else:
            begin, end, keys = source.getBeginIndex(), source.getEndIndex(), None
        self._copy_from(source, begin, end, keys)

    def _copy_from(self, text, begin, end, keys):
        if begin < text.getBeginIndex() or end > text.getEndIndex() or begin > end:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid substring range')
        units = []
        character = text.setIndex(begin)
        while text.getIndex() < end:
            units.append(character)
            character = text.next()
        self._units = ''.join(units)
        self._text = compose(self._units)
        if begin == end:
            return
        available = list(text.getAllAttributeKeys())
        if keys is None:
            selected = available
        else:
            wanted = list(keys)
            selected = [key for key in available if any(jcollections.jequals(key, candidate) for candidate in wanted)]
        for key in selected:
            text.setIndex(text.getBeginIndex())
            while text.getIndex() < end:
                start = text.getRunStart(key)
                limit = text.getRunLimit(key)
                value = text.getAttribute(key)
                if value is not None:
                    if isinstance(value, Annotation):
                        if start >= begin and limit <= end:
                            self.addAttribute(key, value, start - begin, limit - begin)
                        elif limit > end:
                            break
                    else:
                        if start >= end:
                            break
                        if limit > begin:
                            start = max(start, begin)
                            limit = min(limit, end)
                            if start != limit:
                                self.addAttribute(key, value, start - begin, limit - begin)
                text.setIndex(limit)

    def length(self):
        return len(self._units)

    def text(self):
        return self._text

    def addAttribute(self, attribute, value, *bounds):
        _require_attribute(attribute)
        if bounds:
            begin, end = int(bounds[0]), int(bounds[1])
            if begin < 0 or end > len(self._units) or begin >= end:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid substring range')
        else:
            if not self._units:
                raise _exc('java.lang.IllegalArgumentException', "Can't add attribute to 0-length text")
            begin, end = 0, len(self._units)
        self._add(attribute, value, begin, end)

    def addAttributes(self, attributes, begin, end):
        if attributes is None:
            raise _exc('java.lang.NullPointerException')
        begin, end = int(begin), int(end)
        if begin < 0 or end > len(self._units) or begin > end:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid substring range')
        if begin == end:
            if attributes.isEmpty():
                return
            raise _exc('java.lang.IllegalArgumentException', "Can't add attribute to 0-length text")
        if not self._starts:
            self._starts = [0]
            self._runs = [[]]
        first = self.ensure_break(begin, True)
        last = self.ensure_break(end, True)
        for entry in attributes.entrySet():
            self._add_run_data(entry.getKey(), entry.getValue(), first, last)

    def _add(self, attribute, value, begin, end):
        if not self._starts:
            self._starts = [0]
            self._runs = [[]]
        first = self.ensure_break(begin, True)
        last = self.ensure_break(end, True)
        self._add_run_data(attribute, value, first, last)

    def ensure_break(self, offset, copy_attributes):
        if offset == len(self._units):
            return len(self._starts)
        index = 0
        while index < len(self._starts) and self._starts[index] < offset:
            index += 1
        if index < len(self._starts) and self._starts[index] == offset:
            return index
        run = list(self._runs[index - 1]) if copy_attributes else []
        self._starts.insert(index, offset)
        self._runs.insert(index, run)
        return index

    def _add_run_data(self, attribute, value, first, last):
        for index in range(first, last):
            run = self._runs[index]
            for position, (key, _old) in enumerate(run):
                if jcollections.jequals(key, attribute):
                    run[position] = (key, value)
                    break
            else:
                run.append((attribute, value))

    def set_run(self, attributes, offset):
        if not self._starts:
            self._starts = [0]
            self._runs = [[]]
        index = self.ensure_break(offset, False)
        if attributes is not None and attributes.size():
            self._runs[index] = [(entry.getKey(), entry.getValue()) for entry in attributes.entrySet()]

    def value(self, attribute, run):
        if run < 0 or run >= len(self._runs):
            return None
        for key, value in self._runs[run]:
            if jcollections.jequals(key, attribute):
                return value
        return None

    def checked_value(self, attribute, run, begin, end):
        value = self.value(attribute, run)
        if isinstance(value, Annotation):
            if begin > 0:
                current = run
                start = self._starts[current]
                while start >= begin and _values_match(value, self.value(attribute, current - 1)):
                    current -= 1
                    start = self._starts[current]
                if start < begin:
                    return None
            length = len(self._units)
            if end < length:
                current = run
                limit = self._starts[current + 1] if current < len(self._starts) - 1 else length
                while limit <= end and _values_match(value, self.value(attribute, current + 1)):
                    current += 1
                    limit = self._starts[current + 1] if current < len(self._starts) - 1 else length
                if limit > end:
                    return None
        return value

    def values_match(self, attributes, first, second):
        for key in attributes:
            if not _values_match(self.value(key, first), self.value(key, second)):
                return False
        return True

    def getIterator(self, *arguments):
        if not arguments:
            return _AttributedStringIterator(self, None, 0, len(self._units))
        if len(arguments) == 1:
            return _AttributedStringIterator(self, arguments[0], 0, len(self._units))
        return _AttributedStringIterator(self, arguments[0], int(arguments[1]), int(arguments[2]))


def concatenate(iterators):
    result = AttributedString('')
    parts = []
    for iterator in iterators:
        character = iterator.first()
        while iterator.getIndex() < iterator.getEndIndex():
            parts.append(character)
            character = iterator.next()
    result._units = ''.join(parts)
    result._text = compose(result._units)
    if not result._units:
        return result
    offset = 0
    last = None
    for iterator in iterators:
        start = iterator.getBeginIndex()
        end = iterator.getEndIndex()
        index = start
        while index < end:
            iterator.setIndex(index)
            attributes = iterator.getAttributes()
            if (attributes.size() > 0) if last is None else not last.equals(attributes):
                result.set_run(attributes, index - start + offset)
            last = attributes
            index = iterator.getRunLimit()
        offset += end - start
    return result


@java_class('java.text.AttributedString$AttributedStringIterator')
class _AttributedStringIterator(AttributedCharacterIterator):
    def __init__(self, string, relevant, begin, end):
        if begin < 0 or begin > end or end > string.length():
            raise _exc('java.lang.IllegalArgumentException', 'Invalid substring range')
        self._string = string
        self._relevant = None if relevant is None else list(relevant)
        self._begin = begin
        self._end = end
        self._index = begin
        self._update()

    def _update(self):
        string = self._string
        if self._index == self._end:
            self._run_start = self._run_limit = self._end
            self._run = -1
            return
        run = -1
        while run < len(string._starts) - 1 and string._starts[run + 1] <= self._index:
            run += 1
        self._run = run
        if run >= 0:
            self._run_start = max(string._starts[run], self._begin)
        else:
            self._run_start = self._begin
        if run < len(string._starts) - 1:
            self._run_limit = min(string._starts[run + 1], self._end)
        else:
            self._run_limit = self._end

    def _move(self, index):
        if index < self._begin or index > self._end:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid index')
        self._index = index
        if not self._run_start <= index < self._run_limit:
            self._update()
        return self.current()

    def first(self):
        return self._move(self._begin)

    def last(self):
        return self._move(self._end - 1 if self._end > self._begin else self._end)

    def current(self):
        if self._index == self._end:
            return DONE
        return self._string._units[self._index]

    def next(self):
        if self._index < self._end:
            return self._move(self._index + 1)
        return DONE

    def previous(self):
        if self._index > self._begin:
            return self._move(self._index - 1)
        return DONE

    def setIndex(self, index):
        return self._move(int(index))

    def getBeginIndex(self):
        return self._begin

    def getEndIndex(self):
        return self._end

    def getIndex(self):
        return self._index

    def _keys(self, argument):
        if isinstance(argument, Attribute):
            return [argument]
        return list(argument)

    def getRunStart(self, *arguments):
        if not arguments:
            return self._run_start
        if self._run_start == self._begin or self._run == -1:
            return self._run_start
        string = self._string
        start = self._run_start
        run = self._run
        if isinstance(arguments[0], Attribute):
            value = self.getAttribute(arguments[0])
            while start > self._begin and _values_match(value, string.value(arguments[0], run - 1)):
                run -= 1
                start = string._starts[run]
        else:
            keys = self._keys(arguments[0])
            while start > self._begin and string.values_match(keys, self._run, run - 1):
                run -= 1
                start = string._starts[run]
        return max(start, self._begin)

    def getRunLimit(self, *arguments):
        if not arguments:
            return self._run_limit
        if self._run_limit == self._end or self._run == -1:
            return self._run_limit
        string = self._string
        limit = self._run_limit
        run = self._run
        count = len(string._starts)
        if isinstance(arguments[0], Attribute):
            value = self.getAttribute(arguments[0])
            while limit < self._end and _values_match(value, string.value(arguments[0], run + 1)):
                run += 1
                limit = string._starts[run + 1] if run < count - 1 else self._end
        else:
            keys = self._keys(arguments[0])
            while limit < self._end and string.values_match(keys, self._run, run + 1):
                run += 1
                limit = string._starts[run + 1] if run < count - 1 else self._end
        return min(limit, self._end)

    def getAttributes(self):
        result = jcollections.HashMap()
        if self._run == -1:
            return result
        for key, value in self._string._runs[self._run]:
            if isinstance(value, Annotation):
                value = self._string.checked_value(key, self._run, self._begin, self._end)
                if value is None:
                    continue
            result.put(key, value)
        return result

    def getAllAttributeKeys(self):
        string = self._string
        keys = jcollections.HashSet()
        count = len(string._starts)
        for index in range(count):
            if string._starts[index] < self._end and (index == count - 1 or string._starts[index + 1] > self._begin):
                for key, _value in string._runs[index]:
                    keys.add(key)
        return keys

    def getAttribute(self, attribute):
        if self._run < 0:
            return None
        return self._string.checked_value(attribute, self._run, self._begin, self._end)

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, _AttributedStringIterator):
            return False
        return self._string is other._string and self._index == other._index and self._begin == other._begin and self._end == other._end

    def hashCode(self):
        return jcollections._int32(jcollections.jhash(self._string._text) ^ self._index ^ self._begin ^ self._end)

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        return copy
