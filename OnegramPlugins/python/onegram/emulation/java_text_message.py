import re

from onegram import jcollections, jvm
from onegram.emulation.java_lang import IllegalArgumentException
from onegram.emulation.java_lang_core import Number, StringBuffer, utf16
from onegram.emulation.java_locale import Locale
from onegram.emulation.java_text_date import DateFormat, SimpleDateFormat
from onegram.emulation.java_text_format import AttributedString, Field, Format, ParseException, ParsePosition, concatenate
from onegram.emulation.java_text_number import ChoiceFormat, DecimalFormat, NumberFormat
from onegram.emulation.java_text_symbols import DecimalFormatSymbols
from onegram.jvm import java_class

_ARGUMENT_NUMBER = re.compile(r'[+-]?[0-9]+\Z')
_SEG_RAW = 0
_SEG_INDEX = 1
_SEG_TYPE = 2
_SEG_MODIFIER = 3
_TYPE_KEYWORDS = ('', 'number', 'date', 'time', 'choice')
_NUMBER_KEYWORDS = ('', 'currency', 'percent', 'integer')
_DATE_KEYWORDS = ('', 'short', 'medium', 'long', 'full')
_DATE_MODIFIERS = (DateFormat.DEFAULT, DateFormat.SHORT, DateFormat.MEDIUM, DateFormat.LONG, DateFormat.FULL)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _find_keyword(text, keywords):
    if text in keywords:
        return keywords.index(text)
    lowered = text.strip().lower()
    if lowered in keywords:
        return keywords.index(lowered)
    return -1


def _date_class():
    from onegram.emulation.java_util import Date
    return Date


@java_class('java.text.MessageFormat$Field')
class MessageFormatField(Field):
    def readResolve(self):
        if self.getName() == MessageFormatField.ARGUMENT.getName():
            return MessageFormatField.ARGUMENT
        raise _exc('java.io.InvalidObjectException', 'unknown attribute name')


MessageFormatField.ARGUMENT = MessageFormatField('message argument field')


def _copy_fixing_quotes(source, start, end, target):
    quoted = False
    for character in source[start:end]:
        if character == '{':
            if not quoted:
                target.append("'")
                quoted = True
            target.append(character)
        elif character == "'":
            target.append("''")
        else:
            if quoted:
                target.append("'")
                quoted = False
            target.append(character)
    if quoted:
        target.append("'")


def _is_array(value):
    java = getattr(type(value), '__javaclass__', None)
    return java is not None and java.isArray()


def _arguments(value):
    if value is None:
        return None
    if isinstance(value, (list, tuple)) or _is_array(value):
        return list(value)
    raise _exc('java.lang.ClassCastException', '%s cannot be cast to java.lang.Object[]' % jcollections.jstr(type(value).__name__))


@java_class('java.text.MessageFormat')
class MessageFormat(Format):
    Field = MessageFormatField

    def __init__(self, pattern, *locale):
        self._locale = locale[0] if locale else Locale.getDefault(Locale.Category.FORMAT)
        self._pattern = ''
        self._formats = []
        self._offsets = []
        self._numbers = []
        self.applyPattern(pattern)

    def setLocale(self, locale):
        self._locale = locale

    def getLocale(self):
        return self._locale

    def applyPattern(self, pattern):
        segments = [[], None, None, None]
        part = _SEG_RAW
        number = 0
        in_quote = False
        braces = 0
        self._formats = []
        self._offsets = []
        self._numbers = []
        index = 0
        length = len(pattern)
        while index < length:
            character = pattern[index]
            if part == _SEG_RAW:
                if character == "'":
                    if index + 1 < length and pattern[index + 1] == "'":
                        segments[part].append(character)
                        index += 1
                    else:
                        in_quote = not in_quote
                elif character == '{' and not in_quote:
                    part = _SEG_INDEX
                    if segments[_SEG_INDEX] is None:
                        segments[_SEG_INDEX] = []
                else:
                    segments[part].append(character)
            elif in_quote:
                segments[part].append(character)
                if character == "'":
                    in_quote = False
            elif character == ',':
                if part < _SEG_MODIFIER:
                    part += 1
                    if segments[part] is None:
                        segments[part] = []
                else:
                    segments[part].append(character)
            elif character == '{':
                braces += 1
                segments[part].append(character)
            elif character == '}':
                if braces == 0:
                    part = _SEG_RAW
                    self._make_format(number, segments)
                    number += 1
                    segments[_SEG_INDEX] = segments[_SEG_TYPE] = segments[_SEG_MODIFIER] = None
                else:
                    braces -= 1
                    segments[part].append(character)
            elif character == ' ':
                if part != _SEG_TYPE or segments[_SEG_TYPE]:
                    segments[part].append(character)
            else:
                if character == "'":
                    in_quote = True
                segments[part].append(character)
            index += 1
        if braces == 0 and part != 0:
            self._formats = []
            self._offsets = []
            self._numbers = []
            raise IllegalArgumentException('Unmatched braces in the pattern.')
        self._pattern = ''.join(segments[0])

    def _make_format(self, offset_number, text_segments):
        segments = [''.join(segment) if segment is not None else '' for segment in text_segments]
        if _ARGUMENT_NUMBER.match(segments[_SEG_INDEX]) is None or not -2147483648 <= int(segments[_SEG_INDEX]) <= 2147483647:
            raise IllegalArgumentException("can't parse argument number: " + segments[_SEG_INDEX])
        argument = int(segments[_SEG_INDEX])
        if argument < 0:
            raise IllegalArgumentException('negative argument number: %d' % argument)
        locale = self._locale
        created = None
        if segments[_SEG_TYPE]:
            kind = _find_keyword(segments[_SEG_TYPE], _TYPE_KEYWORDS)
            modifier = segments[_SEG_MODIFIER]
            if kind == 0:
                created = None
            elif kind == 1:
                choice = _find_keyword(modifier, _NUMBER_KEYWORDS)
                if choice == 0:
                    created = NumberFormat.getInstance(locale)
                elif choice == 1:
                    created = NumberFormat.getCurrencyInstance(locale)
                elif choice == 2:
                    created = NumberFormat.getPercentInstance(locale)
                elif choice == 3:
                    created = NumberFormat.getIntegerInstance(locale)
                else:
                    created = DecimalFormat(modifier, DecimalFormatSymbols.getInstance(locale))
            elif kind in (2, 3):
                choice = _find_keyword(modifier, _DATE_KEYWORDS)
                if 0 <= choice < len(_DATE_KEYWORDS):
                    if kind == 2:
                        created = DateFormat.getDateInstance(_DATE_MODIFIERS[choice], locale)
                    else:
                        created = DateFormat.getTimeInstance(_DATE_MODIFIERS[choice], locale)
                else:
                    created = SimpleDateFormat(modifier, locale)
            elif kind == 4:
                try:
                    created = ChoiceFormat(modifier)
                except jvm.require_class('java.lang.Exception')._python_class as error:
                    raise IllegalArgumentException('Choice Pattern incorrect: ' + modifier, error)
            else:
                raise IllegalArgumentException('unknown format type: ' + segments[_SEG_TYPE])
        self._offsets.append(len(utf16(segments[_SEG_RAW])))
        self._numbers.append(argument)
        self._formats.append(created)

    def toPattern(self):
        last = 0
        result = []
        units = utf16(self._pattern)
        locale = self._locale
        for index, offset in enumerate(self._offsets):
            _copy_fixing_quotes(units, last, offset, result)
            last = offset
            result.append('{%d' % self._numbers[index])
            current = self._formats[index]
            if current is None:
                pass
            elif isinstance(current, NumberFormat):
                if current.equals(NumberFormat.getInstance(locale)):
                    result.append(',number')
                elif current.equals(NumberFormat.getCurrencyInstance(locale)):
                    result.append(',number,currency')
                elif current.equals(NumberFormat.getPercentInstance(locale)):
                    result.append(',number,percent')
                elif current.equals(NumberFormat.getIntegerInstance(locale)):
                    result.append(',number,integer')
                elif isinstance(current, DecimalFormat):
                    result.append(',number,' + current.toPattern())
                elif isinstance(current, ChoiceFormat):
                    result.append(',choice,' + current.toPattern())
            elif isinstance(current, DateFormat):
                found = len(_DATE_MODIFIERS)
                for choice, style in enumerate(_DATE_MODIFIERS):
                    if current.equals(DateFormat.getDateInstance(style, locale)):
                        result.append(',date')
                        found = choice
                        break
                    if current.equals(DateFormat.getTimeInstance(style, locale)):
                        result.append(',time')
                        found = choice
                        break
                if found >= len(_DATE_MODIFIERS):
                    if isinstance(current, SimpleDateFormat):
                        result.append(',date,' + current.toPattern())
                elif found != 0:
                    result.append(',' + _DATE_KEYWORDS[found])
            result.append('}')
        _copy_fixing_quotes(units, last, len(units), result)
        return ''.join(result)

    def setFormatsByArgumentIndex(self, formats):
        for index, argument in enumerate(self._numbers):
            if argument < len(formats):
                self._formats[index] = formats[argument]

    def setFormats(self, formats):
        count = min(len(formats), len(self._formats))
        for index in range(count):
            self._formats[index] = formats[index]

    def setFormatByArgumentIndex(self, argument, format_object):
        for index, current in enumerate(self._numbers):
            if current == int(argument):
                self._formats[index] = format_object

    def setFormat(self, index, format_object):
        index = int(index)
        if index < 0 or index >= len(self._formats):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', str(index))
        self._formats[index] = format_object

    def getFormatsByArgumentIndex(self):
        maximum = max(self._numbers) if self._numbers else -1
        result = [None] * (maximum + 1)
        for index, argument in enumerate(self._numbers):
            result[argument] = self._formats[index]
        return jvm.array_type(Format)(result)

    def getFormats(self):
        return jvm.array_type(Format)(list(self._formats))

    def format(self, *arguments):
        if isinstance(self, str):
            if len(arguments) == 1 and _is_array(arguments[0]):
                arguments = tuple(arguments[0])
            return MessageFormat(self).format(jvm.array_type('java.lang.Object')(list(arguments)))
        if len(arguments) == 1:
            return Format.format(self, arguments[0])
        values, buffer, position = arguments
        return self._subformat(_arguments(values), buffer, position, None)

    def formatToCharacterIterator(self, values):
        if values is None:
            raise _exc('java.lang.NullPointerException', 'formatToCharacterIterator must be passed non-null object')
        buffer = StringBuffer()
        iterators = []
        self._subformat(_arguments(values), buffer, None, iterators)
        if not iterators:
            return AttributedString('').getIterator()
        return concatenate(iterators).getIterator()

    def _subformat(self, values, result, position, iterators):
        last_offset = 0
        last = result.length()
        units = utf16(self._pattern)
        date_class = _date_class()
        for index, offset in enumerate(self._offsets):
            result.append(units[last_offset:offset])
            last_offset = offset
            argument = self._numbers[index]
            if values is None or argument >= len(values):
                result.append('{%d}' % argument)
                continue
            value = values[argument]
            text = None
            formatter = None
            if value is None:
                text = 'null'
            elif self._formats[index] is not None:
                formatter = self._formats[index]
                if isinstance(formatter, ChoiceFormat):
                    text = formatter.format(value)
                    if '{' in text:
                        formatter = MessageFormat(text, self._locale)
                        value = values
                        text = None
            elif isinstance(value, (int, float, Number)) and not isinstance(value, bool):
                formatter = NumberFormat.getInstance(self._locale)
            elif isinstance(value, date_class):
                formatter = DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.SHORT, self._locale)
            elif isinstance(value, str):
                text = value
            else:
                text = jcollections.jstr(value)
            if iterators is not None:
                if last != result.length():
                    iterators.append(AttributedString(result.substring(last)).getIterator())
                    last = result.length()
                if formatter is not None:
                    if isinstance(formatter, MessageFormat):
                        value = jvm.array_type('java.lang.Object')(list(values))
                    sub = formatter.formatToCharacterIterator(value)
                    _append_iterator(result, sub)
                    if last != result.length():
                        string = AttributedString(sub)
                        string.addAttribute(MessageFormatField.ARGUMENT, argument)
                        iterators.append(string.getIterator())
                        last = result.length()
                    text = None
                if text:
                    result.append(text)
                    string = AttributedString(text)
                    string.addAttribute(MessageFormatField.ARGUMENT, argument)
                    iterators.append(string.getIterator())
                    last = result.length()
            else:
                if formatter is not None:
                    if isinstance(formatter, MessageFormat):
                        value = jvm.array_type('java.lang.Object')(list(values))
                    text = formatter.format(value)
                last = result.length()
                result.append(text)
                if index == 0 and position is not None and MessageFormatField.ARGUMENT.equals(position.getFieldAttribute()):
                    position.setBeginIndex(last)
                    position.setEndIndex(result.length())
                last = result.length()
        result.append(units[last_offset:])
        if iterators is not None and last != result.length():
            iterators.append(AttributedString(result.substring(last)).getIterator())
        return result

    def parse(self, source, *position):
        if not position:
            cursor = ParsePosition(0)
            result = self.parse(source, cursor)
            if cursor.index == 0:
                raise ParseException('MessageFormat parse error!', cursor.errorIndex)
            return result
        cursor = position[0]
        if source is None:
            return jvm.array_type('java.lang.Object')([])
        text = utf16(source)
        pattern = utf16(self._pattern)
        maximum = max(self._numbers) if self._numbers else -1
        values = [None] * (maximum + 1)
        pattern_offset = 0
        source_offset = cursor.index
        status = ParsePosition(0)
        last_index = len(self._offsets) - 1
        for index, offset in enumerate(self._offsets):
            length = offset - pattern_offset
            if length == 0 or text[source_offset:source_offset + length] == pattern[pattern_offset:offset]:
                source_offset += length
                pattern_offset += length
            else:
                cursor.errorIndex = source_offset
                return None
            if self._formats[index] is None:
                limit = self._offsets[index + 1] if index != last_index else len(pattern)
                if pattern_offset >= limit:
                    following = len(text)
                else:
                    following = text.find(pattern[pattern_offset:limit], source_offset)
                if following < 0:
                    cursor.errorIndex = source_offset
                    return None
                value = text[source_offset:following]
                if value != '{%d}' % self._numbers[index]:
                    values[self._numbers[index]] = value
                source_offset = following
            else:
                status.index = source_offset
                values[self._numbers[index]] = self._formats[index].parseObject(source, status)
                if status.index == source_offset:
                    cursor.errorIndex = source_offset
                    return None
                source_offset = status.index
        length = len(pattern) - pattern_offset
        if length == 0 or text[source_offset:source_offset + length] == pattern[pattern_offset:]:
            cursor.index = source_offset + length
        else:
            cursor.errorIndex = source_offset
            return None
        return jvm.array_type('java.lang.Object')(values)

    def parseObject(self, source, *position):
        if not position:
            return Format.parseObject(self, source)
        return self.parse(source, position[0])

    def clone(self):
        copy = Format.clone(self)
        copy._formats = [None if item is None else item.clone() for item in self._formats]
        copy._offsets = list(self._offsets)
        copy._numbers = list(self._numbers)
        return copy

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(self) is not type(other):
            return False
        if len(self._offsets) != len(other._offsets) or self._pattern != other._pattern or not jcollections.jequals(self._locale, other._locale):
            return False
        if self._offsets != other._offsets or self._numbers != other._numbers:
            return False
        return all(jcollections.jequals(left, right) for left, right in zip(self._formats, other._formats))

    def hashCode(self):
        return jcollections.jhash(self._pattern)


def _append_iterator(result, iterator):
    start = iterator.getBeginIndex()
    end = iterator.getEndIndex()
    index = start
    character = iterator.setIndex(index) if start < end else None
    parts = []
    while index < end:
        parts.append(character)
        character = iterator.next()
        index += 1
    if parts:
        from onegram.emulation.java_lang_core import compose
        result.append(compose(''.join(parts)))

