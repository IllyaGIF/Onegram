from onegram import jcollections, jvm
from onegram.emulation.java_lang_core import Character, Enum, String, _AbstractStringBuilder, compose, define_enum, utf16, value_string
from onegram.jvm import JavaObject, java_class, java_interface

_INT_MAX = 2147483647
ELLIPSIS_FILLER = chr(0xfeff)
ELLIPSIS_NORMAL = chr(0x2026)
ELLIPSIS_TWO_DOTS = chr(0x2025)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _char(value):
    if isinstance(value, str):
        return value
    return chr(int(value) & 0xffff)


class _TextUnits(object):
    def _unit_string(self):
        raise NotImplementedError


def units(text):
    if isinstance(text, str):
        return utf16(text)
    if isinstance(text, _TextUnits):
        return text._unit_string()
    if text is None:
        raise _exc('java.lang.NullPointerException')
    if isinstance(text, _AbstractStringBuilder):
        return text._flat()
    if isinstance(text, (list, tuple)):
        return ''.join(_char(item) for item in text)
    return utf16(str(text.toString()))


def length(text):
    if isinstance(text, str):
        return len(utf16(text))
    if text is None:
        raise _exc('java.lang.NullPointerException')
    return int(text.length())


def char_at(text, index):
    if isinstance(text, str):
        return String.charAt(text, index)
    return _char(text.charAt(index))


def to_string(text):
    if isinstance(text, str):
        return text
    return str(text.toString())


def sub_sequence(text, start, end):
    if isinstance(text, str):
        return String.substring(text, start, end)
    return text.subSequence(start, end)


def plain(text):
    if text is None:
        return ''
    if isinstance(text, str):
        return text
    return str(text.toString())


def java_kind(kind):
    if isinstance(kind, jvm.JavaClass):
        return kind
    found = jvm.find_class(kind)
    if found is None:
        raise _exc('java.lang.IllegalArgumentException', 'unknown class %r' % (kind,))
    return found


def kind_test(kind):
    if kind.getName() == 'java.lang.Object':
        return None
    return kind.isInstance


def typed_array(kind, items):
    return jvm.array_type(kind)(items)


def object_class():
    return jvm.require_class('java.lang.Object')


def grow_size(size):
    return 8 if size <= 4 else size * 2


def get_chars(text, start, end, destination, destination_offset):
    if isinstance(text, GetChars) and not isinstance(text, _TextUnits):
        text.getChars(start, end, destination, destination_offset)
        return
    data = units(text)
    if start < 0 or end < start or end > len(data):
        raise _exc('java.lang.StringIndexOutOfBoundsException', 'begin %d, end %d, length %d' % (start, end, len(data)))
    for index in range(start, end):
        destination[destination_offset + index - start] = data[index]


def remove_span(text, what, flags):
    if isinstance(text, (SpannableStringBuilder, SpannableString)):
        text.removeSpan(what, flags)
    else:
        text.removeSpan(what)


@java_interface('android.text.NoCopySpan')
class NoCopySpan(JavaObject):
    pass


@java_class('android.text.NoCopySpan$Concrete')
class NoCopySpanConcrete(NoCopySpan):
    pass


NoCopySpan.Concrete = NoCopySpanConcrete


@java_interface('android.text.GetChars')
class GetChars(JavaObject):
    def getChars(self, start, end, destination, destination_offset):
        raise _exc('java.lang.AbstractMethodError', 'getChars')


@java_interface('android.text.Spanned')
class Spanned(JavaObject):
    SPAN_POINT_MARK_MASK = 0x33
    SPAN_MARK_MARK = 0x11
    SPAN_MARK_POINT = 0x12
    SPAN_POINT_MARK = 0x21
    SPAN_POINT_POINT = 0x22
    SPAN_PARAGRAPH = 0x33
    SPAN_INCLUSIVE_EXCLUSIVE = SPAN_MARK_MARK
    SPAN_INCLUSIVE_INCLUSIVE = SPAN_MARK_POINT
    SPAN_EXCLUSIVE_EXCLUSIVE = SPAN_POINT_MARK
    SPAN_EXCLUSIVE_INCLUSIVE = SPAN_POINT_POINT
    SPAN_COMPOSING = 0x100
    SPAN_INTERMEDIATE = 0x200
    SPAN_USER_SHIFT = 24
    SPAN_USER = jcollections._int32(0xFFFFFFFF << 24)
    SPAN_PRIORITY_SHIFT = 16
    SPAN_PRIORITY = 0xFF << 16

    def getSpans(self, start, end, kind):
        raise _exc('java.lang.AbstractMethodError', 'getSpans')

    def getSpanStart(self, tag):
        raise _exc('java.lang.AbstractMethodError', 'getSpanStart')

    def getSpanEnd(self, tag):
        raise _exc('java.lang.AbstractMethodError', 'getSpanEnd')

    def getSpanFlags(self, tag):
        raise _exc('java.lang.AbstractMethodError', 'getSpanFlags')

    def nextSpanTransition(self, start, limit, kind):
        raise _exc('java.lang.AbstractMethodError', 'nextSpanTransition')


@java_class('android.text.Spannable$Factory')
class SpannableFactory(JavaObject):
    _instance = None

    @staticmethod
    def getInstance():
        return SpannableFactory._instance

    def newSpannable(self, source):
        return SpannableString(source)


@java_interface('android.text.Spannable')
class Spannable(Spanned):
    Factory = SpannableFactory

    def setSpan(self, what, start, end, flags):
        raise _exc('java.lang.AbstractMethodError', 'setSpan')

    def removeSpan(self, what, *flags):
        raise _exc('java.lang.AbstractMethodError', 'removeSpan')


SpannableFactory._instance = SpannableFactory()


@java_class('android.text.Editable$Factory')
class EditableFactory(JavaObject):
    _instance = None

    @staticmethod
    def getInstance():
        return EditableFactory._instance

    def newEditable(self, source):
        return SpannableStringBuilder(source)


@java_interface('android.text.Editable')
class Editable(GetChars, Spannable):
    Factory = EditableFactory


EditableFactory._instance = EditableFactory()


@java_interface('android.text.TextWatcher')
class TextWatcher(NoCopySpan):
    def beforeTextChanged(self, text, start, count, after):
        raise _exc('java.lang.AbstractMethodError', 'beforeTextChanged')

    def onTextChanged(self, text, start, before, count):
        raise _exc('java.lang.AbstractMethodError', 'onTextChanged')

    def afterTextChanged(self, editable):
        raise _exc('java.lang.AbstractMethodError', 'afterTextChanged')


@java_interface('android.text.SpanWatcher')
class SpanWatcher(NoCopySpan):
    def onSpanAdded(self, text, what, start, end):
        raise _exc('java.lang.AbstractMethodError', 'onSpanAdded')

    def onSpanRemoved(self, text, what, start, end):
        raise _exc('java.lang.AbstractMethodError', 'onSpanRemoved')

    def onSpanChanged(self, text, what, old_start, old_end, new_start, new_end):
        raise _exc('java.lang.AbstractMethodError', 'onSpanChanged')


@java_interface('android.text.ParcelableSpan')
class ParcelableSpan(JavaObject):
    def getSpanTypeId(self):
        raise _exc('java.lang.AbstractMethodError', 'getSpanTypeId')

    def getSpanTypeIdInternal(self):
        raise _exc('java.lang.AbstractMethodError', 'getSpanTypeIdInternal')

    def writeToParcelInternal(self, destination, flags):
        raise _exc('java.lang.AbstractMethodError', 'writeToParcelInternal')


@java_class('android.text.Annotation')
class Annotation(ParcelableSpan):
    def __init__(self, *arguments):
        if len(arguments) == 1:
            self._key = arguments[0].readString()
            self._value = arguments[0].readString()
        else:
            self._key, self._value = arguments

    def getSpanTypeId(self):
        return self.getSpanTypeIdInternal()

    def getSpanTypeIdInternal(self):
        return TextUtils.ANNOTATION

    def describeContents(self):
        return 0

    def writeToParcel(self, destination, flags):
        self.writeToParcelInternal(destination, flags)

    def writeToParcelInternal(self, destination, flags):
        destination.writeString(self._key)
        destination.writeString(self._value)

    def getKey(self):
        return self._key

    def getValue(self):
        return self._value


@java_interface('android.text.InputFilter')
class InputFilter(JavaObject):
    def filter(self, source, start, end, destination, destination_start, destination_end):
        raise _exc('java.lang.AbstractMethodError', 'filter')


@java_class('android.text.InputFilter$AllCaps$CharSequenceWrapper')
class _CharSequenceWrapper(_TextUnits, Spanned):
    def __init__(self, source, start, end):
        self._source = source
        self._start = start
        self._end = end
        self._length = end - start

    def _unit_string(self):
        return units(self._source)[self._start:self._end]

    def length(self):
        return self._length

    def charAt(self, index):
        if index < 0 or index >= self._length:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return char_at(self._source, self._start + index)

    def subSequence(self, start, end):
        if start < 0 or end < 0 or end > self._length or start > end:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return _CharSequenceWrapper(self._source, self._start + start, self._start + end)

    def toString(self):
        return to_string(sub_sequence(self._source, self._start, self._end))

    def getSpans(self, start, end, kind):
        return self._source.getSpans(self._start + start, self._start + end, kind)

    def getSpanStart(self, tag):
        return self._source.getSpanStart(tag) - self._start

    def getSpanEnd(self, tag):
        return self._source.getSpanEnd(tag) - self._start

    def getSpanFlags(self, tag):
        return self._source.getSpanFlags(tag)

    def nextSpanTransition(self, start, limit, kind):
        return self._source.nextSpanTransition(self._start + start, self._start + limit, kind) - self._start


@java_class('android.text.InputFilter$AllCaps')
class AllCaps(InputFilter):
    def __init__(self, *locale):
        if locale and locale[0] is None:
            raise _exc('java.lang.NullPointerException')
        self._locale = locale[0] if locale else None

    def filter(self, source, start, end, destination, destination_start, destination_end):
        wrapper = _CharSequenceWrapper(source, start, end)
        text = units(wrapper)
        found = False
        index = 0
        while index < len(text):
            code = Character.codePointAt(text, index)
            if Character.isLowerCase(code) or Character.isTitleCase(code):
                found = True
                break
            index += Character.charCount(code)
        if not found:
            return None
        copy_spans = isinstance(source, Spanned)
        upper = TextUtils.toUpperCase(self._locale, wrapper, copy_spans)
        if upper is wrapper:
            return None
        return SpannableString(upper) if copy_spans else to_string(upper)


@java_class('android.text.InputFilter$LengthFilter')
class LengthFilter(InputFilter):
    def __init__(self, maximum):
        self._max = int(maximum)

    def filter(self, source, start, end, destination, destination_start, destination_end):
        keep = self._max - (length(destination) - (destination_end - destination_start))
        if keep <= 0:
            return ''
        if keep >= end - start:
            return None
        keep += start
        if Character.isHighSurrogate(char_at(source, keep - 1)):
            keep -= 1
            if keep == start:
                return ''
        return sub_sequence(source, start, keep)

    def getMax(self):
        return self._max


InputFilter.AllCaps = AllCaps
InputFilter.LengthFilter = LengthFilter


@java_class('android.text.InputType')
class InputType(JavaObject):
    TYPE_MASK_CLASS = 0x0000000f
    TYPE_MASK_VARIATION = 0x00000ff0
    TYPE_MASK_FLAGS = 0x00fff000
    TYPE_NULL = 0x00000000
    TYPE_CLASS_TEXT = 0x00000001
    TYPE_TEXT_FLAG_CAP_CHARACTERS = 0x00001000
    TYPE_TEXT_FLAG_CAP_WORDS = 0x00002000
    TYPE_TEXT_FLAG_CAP_SENTENCES = 0x00004000
    TYPE_TEXT_FLAG_AUTO_CORRECT = 0x00008000
    TYPE_TEXT_FLAG_AUTO_COMPLETE = 0x00010000
    TYPE_TEXT_FLAG_MULTI_LINE = 0x00020000
    TYPE_TEXT_FLAG_IME_MULTI_LINE = 0x00040000
    TYPE_TEXT_FLAG_NO_SUGGESTIONS = 0x00080000
    TYPE_TEXT_FLAG_ENABLE_TEXT_CONVERSION_SUGGESTIONS = 0x00100000
    TYPE_TEXT_VARIATION_NORMAL = 0x00000000
    TYPE_TEXT_VARIATION_URI = 0x00000010
    TYPE_TEXT_VARIATION_EMAIL_ADDRESS = 0x00000020
    TYPE_TEXT_VARIATION_EMAIL_SUBJECT = 0x00000030
    TYPE_TEXT_VARIATION_SHORT_MESSAGE = 0x00000040
    TYPE_TEXT_VARIATION_LONG_MESSAGE = 0x00000050
    TYPE_TEXT_VARIATION_PERSON_NAME = 0x00000060
    TYPE_TEXT_VARIATION_POSTAL_ADDRESS = 0x00000070
    TYPE_TEXT_VARIATION_PASSWORD = 0x00000080
    TYPE_TEXT_VARIATION_VISIBLE_PASSWORD = 0x00000090
    TYPE_TEXT_VARIATION_WEB_EDIT_TEXT = 0x000000a0
    TYPE_TEXT_VARIATION_FILTER = 0x000000b0
    TYPE_TEXT_VARIATION_PHONETIC = 0x000000c0
    TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS = 0x000000d0
    TYPE_TEXT_VARIATION_WEB_PASSWORD = 0x000000e0
    TYPE_CLASS_NUMBER = 0x00000002
    TYPE_NUMBER_FLAG_SIGNED = 0x00001000
    TYPE_NUMBER_FLAG_DECIMAL = 0x00002000
    TYPE_NUMBER_VARIATION_NORMAL = 0x00000000
    TYPE_NUMBER_VARIATION_PASSWORD = 0x00000010
    TYPE_CLASS_PHONE = 0x00000003
    TYPE_CLASS_DATETIME = 0x00000004
    TYPE_DATETIME_VARIATION_NORMAL = 0x00000000
    TYPE_DATETIME_VARIATION_DATE = 0x00000010
    TYPE_DATETIME_VARIATION_TIME = 0x00000020


_MARK = 1
_POINT = 2
_PARAGRAPH = 3
_START_MASK = 0xF0
_END_MASK = 0x0F
_START_SHIFT = 4
_SPAN_ADDED = 0x800
_SPAN_START_AT_START = 0x1000
_SPAN_START_AT_END = 0x2000
_SPAN_END_AT_START = 0x4000
_SPAN_END_AT_END = 0x8000
_SPAN_START_END_MASK = 0xF000


def _region(start, end):
    return '(%d ... %d)' % (start, end)


def _check_range(operation, start, end, size):
    if end < start:
        raise _exc('java.lang.IndexOutOfBoundsException', '%s %s has end before start' % (operation, _region(start, end)))
    if start > size or end > size:
        raise _exc('java.lang.IndexOutOfBoundsException', '%s %s ends beyond length %d' % (operation, _region(start, end), size))
    if start < 0 or end < 0:
        raise _exc('java.lang.IndexOutOfBoundsException', '%s %s starts before 0' % (operation, _region(start, end)))


def _highest_one_bit(value):
    return 1 << (value.bit_length() - 1) if value > 0 else 0


def _left_child(index):
    return index - (((index + 1) & ~index) >> 1)


def _right_child(index):
    return index + (((index + 1) & ~index) >> 1)


def _spans_equal(this, other):
    if not isinstance(other, Spanned) or to_string(this) != to_string(other):
        return False
    other_spans = other.getSpans(0, length(other), object_class())
    this_spans = this.getSpans(0, this.length(), object_class())
    if this._span_count() != len(other_spans):
        return False
    for this_span, other_span in zip(this_spans, other_spans):
        if this_span is this:
            if other is not other_span:
                return False
        elif not jcollections.jequals(this_span, other_span):
            return False
        if (this.getSpanStart(this_span) != other.getSpanStart(other_span) or this.getSpanEnd(this_span) != other.getSpanEnd(other_span)
                or this.getSpanFlags(this_span) != other.getSpanFlags(other_span)):
            return False
    return True


def _spans_hash(this, spans):
    value = jcollections._string_hash(units(this))
    value = jcollections._int32(value * 31 + len(spans))
    for span in spans:
        if span is not this:
            value = jcollections._int32(value * 31 + jcollections.jhash(span))
        value = jcollections._int32(value * 31 + this.getSpanStart(span))
        value = jcollections._int32(value * 31 + this.getSpanEnd(span))
        value = jcollections._int32(value * 31 + this.getSpanFlags(span))
    return value


def _watcher_class():
    return SpanWatcher.__javaclass__


@java_class('android.text.SpannableStringBuilder')
class SpannableStringBuilder(_TextUnits, Editable):
    _NO_FILTERS = None

    def __init__(self, *arguments):
        if not arguments:
            text, start, end = '', 0, 0
        elif len(arguments) == 1:
            text = arguments[0]
            start, end = 0, length(text)
        else:
            text, start, end = arguments[0], int(arguments[1]), int(arguments[2])
        source_length = end - start
        if source_length < 0:
            raise _exc('java.lang.StringIndexOutOfBoundsException')
        size = grow_size(source_length)
        self._text = [''] * size
        self._gap_start = source_length
        self._gap_length = size - source_length
        self._flat = None
        data = units(text)
        if start < 0 or end > len(data):
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'begin %d, end %d, length %d' % (start, end, len(data)))
        self._text[0:source_length] = list(data[start:end])
        self._span_count_value = 0
        self._span_insert_count = 0
        self._spans = []
        self._span_starts = []
        self._span_ends = []
        self._span_flags = []
        self._span_max = []
        self._span_order = []
        self._index_of_span = None
        self._low_water_mark = _INT_MAX
        self._text_watcher_depth = 0
        self._filters = SpannableStringBuilder._NO_FILTERS
        if isinstance(text, Spanned):
            for span in text.getSpans(start, end, object_class()):
                if isinstance(span, NoCopySpan):
                    continue
                span_start = min(max(text.getSpanStart(span) - start, 0), end - start)
                span_end = min(max(text.getSpanEnd(span) - start, 0), end - start)
                self._set_span(False, span, span_start, span_end, text.getSpanFlags(span), False)
            self._restore_invariants()

    def _unit_string(self):
        if self._flat is None:
            self._flat = ''.join(self._text[:self._gap_start]) + ''.join(self._text[self._gap_start + self._gap_length:])
        return self._flat

    def _span_count(self):
        return self._span_count_value

    @staticmethod
    def valueOf(source):
        if isinstance(source, SpannableStringBuilder):
            return source
        return SpannableStringBuilder(source)

    def charAt(self, where):
        size = self.length()
        if where < 0:
            raise _exc('java.lang.IndexOutOfBoundsException', 'charAt: %d < 0' % where)
        if where >= size:
            raise _exc('java.lang.IndexOutOfBoundsException', 'charAt: %d >= length %d' % (where, size))
        if where >= self._gap_start:
            return self._text[where + self._gap_length]
        return self._text[where]

    def length(self):
        return len(self._text) - self._gap_length

    def __len__(self):
        return self.length()

    def isEmpty(self):
        return self.length() == 0

    def _resize_for(self, size):
        old_length = len(self._text)
        if size + 1 <= old_length:
            return
        new_length = grow_size(size)
        delta = new_length - old_length
        after = old_length - (self._gap_start + self._gap_length)
        self._text = self._text[:self._gap_start] + [''] * (new_length - self._gap_start - after) + self._text[old_length - after:]
        self._gap_length += delta
        if self._span_count_value != 0:
            for index in range(self._span_count_value):
                if self._span_starts[index] > self._gap_start:
                    self._span_starts[index] += delta
                if self._span_ends[index] > self._gap_start:
                    self._span_ends[index] += delta
            self._calc_max(self._tree_root())

    def _move_gap_to(self, where):
        if where == self._gap_start:
            return
        at_end = where == self.length()
        text = self._text
        if where < self._gap_start:
            overlap = self._gap_start - where
            target = self._gap_start + self._gap_length - overlap
            text[target:target + overlap] = text[where:where + overlap]
        else:
            overlap = where - self._gap_start
            source = where + self._gap_length - overlap
            text[self._gap_start:self._gap_start + overlap] = text[source:source + overlap]
        if self._span_count_value != 0:
            gap_start, gap_length = self._gap_start, self._gap_length
            for index in range(self._span_count_value):
                start = self._span_starts[index]
                end = self._span_ends[index]
                if start > gap_start:
                    start -= gap_length
                if start > where:
                    start += gap_length
                elif start == where:
                    flag = (self._span_flags[index] & _START_MASK) >> _START_SHIFT
                    if flag == _POINT or (at_end and flag == _PARAGRAPH):
                        start += gap_length
                if end > gap_start:
                    end -= gap_length
                if end > where:
                    end += gap_length
                elif end == where:
                    flag = self._span_flags[index] & _END_MASK
                    if flag == _POINT or (at_end and flag == _PARAGRAPH):
                        end += gap_length
                self._span_starts[index] = start
                self._span_ends[index] = end
            self._calc_max(self._tree_root())
        self._gap_start = where

    def insert(self, where, text, *arguments):
        if arguments:
            return self.replace(where, where, text, arguments[0], arguments[1])
        return self.replace(where, where, text, 0, length(text))

    def delete(self, start, end):
        result = self.replace(start, end, '', 0, 0)
        if self._gap_length > 2 * self.length():
            self._resize_for(self.length())
        return result

    def clear(self):
        self.replace(0, self.length(), '', 0, 0)
        self._span_insert_count = 0

    def clearSpans(self):
        index = self._span_count_value - 1
        while index >= 0:
            what = self._spans[index]
            start = self._resolve_gap(self._span_starts[index])
            end = self._resolve_gap(self._span_ends[index])
            self._span_count_value = index
            del self._spans[index:]
            del self._span_starts[index:]
            del self._span_ends[index:]
            del self._span_flags[index:]
            del self._span_order[index:]
            self._send_span_removed(what, start, end)
            index -= 1
        if self._index_of_span is not None:
            self._index_of_span.clear()
        self._span_insert_count = 0

    def append(self, text, *arguments):
        if len(arguments) == 2 and type(arguments[0]) is int and type(arguments[1]) is int:
            size = self.length()
            return self.replace(size, size, text, arguments[0], arguments[1])
        if len(arguments) == 2:
            start = self.length()
            self.append(text)
            self.setSpan(arguments[0], start, self.length(), arguments[1])
            return self
        size = self.length()
        return self.replace(size, size, text, 0, length(text))

    def _remove_spans_for_change(self, start, end, text_is_removed, index):
        if index & 1:
            if self._resolve_gap(self._span_max[index]) >= start and self._remove_spans_for_change(start, end, text_is_removed, _left_child(index)):
                return True
        if index < self._span_count_value:
            limit = self._gap_start + self._gap_length
            span_start = self._span_starts[index]
            span_end = self._span_ends[index]
            if ((self._span_flags[index] & Spanned.SPAN_EXCLUSIVE_EXCLUSIVE) == Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
                    and start <= span_start < limit and start <= span_end < limit
                    and (text_is_removed or span_start > start or span_end < self._gap_start)):
                del self._index_of_span[id(self._spans[index])]
                self._remove_span_at(index, 0)
                return True
            return (self._resolve_gap(span_start) <= end and (index & 1) != 0
                    and self._remove_spans_for_change(start, end, text_is_removed, _right_child(index)))
        return False

    def _change(self, start, end, text, text_start, text_end):
        replaced_length = end - start
        replacement_length = text_end - text_start
        new_chars = replacement_length - replaced_length
        changed = False
        for index in range(self._span_count_value - 1, -1, -1):
            span_start = self._resolve_gap(self._span_starts[index])
            span_end = self._resolve_gap(self._span_ends[index])
            if (self._span_flags[index] & Spanned.SPAN_PARAGRAPH) == Spanned.SPAN_PARAGRAPH:
                original_start = span_start
                original_end = span_end
                size = self.length()
                if start < span_start <= end:
                    span_start = end
                    while span_start < size:
                        if span_start > end and self.charAt(span_start - 1) == '\n':
                            break
                        span_start += 1
                if start < span_end <= end:
                    span_end = end
                    while span_end < size:
                        if span_end > end and self.charAt(span_end - 1) == '\n':
                            break
                        span_end += 1
                if span_start != original_start or span_end != original_end:
                    self._set_span(False, self._spans[index], span_start, span_end, self._span_flags[index], True)
                    changed = True
            flags = 0
            if span_start == start:
                flags |= _SPAN_START_AT_START
            elif span_start == end + new_chars:
                flags |= _SPAN_START_AT_END
            if span_end == start:
                flags |= _SPAN_END_AT_START
            elif span_end == end + new_chars:
                flags |= _SPAN_END_AT_END
            self._span_flags[index] |= flags
        if changed:
            self._restore_invariants()
        self._move_gap_to(end)
        if new_chars >= self._gap_length:
            self._resize_for(len(self._text) + new_chars - self._gap_length)
        text_is_removed = replacement_length == 0
        if replaced_length > 0:
            while self._span_count_value > 0 and self._remove_spans_for_change(start, end, text_is_removed, self._tree_root()):
                pass
        self._gap_start += new_chars
        self._gap_length -= new_chars
        self._text[start:start + replacement_length] = list(units(text)[text_start:text_end])
        self._flat = None
        if replaced_length > 0:
            at_end = self._gap_start + self._gap_length == len(self._text)
            for index in range(self._span_count_value):
                start_flag = (self._span_flags[index] & _START_MASK) >> _START_SHIFT
                self._span_starts[index] = self._updated_interval_bound(self._span_starts[index], start, new_chars, start_flag, at_end, text_is_removed)
                end_flag = self._span_flags[index] & _END_MASK
                self._span_ends[index] = self._updated_interval_bound(self._span_ends[index], start, new_chars, end_flag, at_end, text_is_removed)
            self._restore_invariants()
        if isinstance(text, Spanned):
            for span in text.getSpans(text_start, text_end, object_class()):
                span_start = max(text.getSpanStart(span), text_start)
                span_end = min(text.getSpanEnd(span), text_end)
                if self.getSpanStart(span) < 0:
                    self._set_span(False, span, span_start - text_start + start, span_end - text_start + start, text.getSpanFlags(span) | _SPAN_ADDED, False)
            self._restore_invariants()

    def _updated_interval_bound(self, offset, start, new_chars, flag, at_end, text_is_removed):
        if start <= offset < self._gap_start + self._gap_length:
            if flag == _POINT:
                if text_is_removed or offset > start:
                    return self._gap_start + self._gap_length
            elif flag == _PARAGRAPH:
                if at_end:
                    return self._gap_start + self._gap_length
            elif text_is_removed or offset < self._gap_start - new_chars:
                return start
            else:
                return self._gap_start
        return offset

    def _remove_span_at(self, index, flags):
        what = self._spans[index]
        start = self._resolve_gap(self._span_starts[index])
        end = self._resolve_gap(self._span_ends[index])
        del self._spans[index]
        del self._span_starts[index]
        del self._span_ends[index]
        del self._span_flags[index]
        del self._span_order[index]
        self._span_count_value -= 1
        self._invalidate_index(index)
        self._restore_invariants()
        if (flags & Spanned.SPAN_INTERMEDIATE) == 0:
            self._send_span_removed(what, start, end)

    def replace(self, start, end, text, *arguments):
        if arguments:
            text_start, text_end = int(arguments[0]), int(arguments[1])
        else:
            text_start, text_end = 0, length(text)
        start, end = int(start), int(end)
        _check_range('replace', start, end, self.length())
        for input_filter in list(self._filters):
            replacement = input_filter.filter(text, text_start, text_end, self, start, end)
            if replacement is not None:
                text = replacement
                text_start = 0
                text_end = length(replacement)
        original_length = end - start
        new_length = text_end - text_start
        if original_length == 0 and new_length == 0 and not _has_non_exclusive_exclusive_span_at(text, text_start):
            return self
        text_watchers = self.getSpans(start, start + original_length, TextWatcher.__javaclass__)
        self._send_before_text_changed(text_watchers, start, original_length, new_length)
        adjust_selection = original_length != 0 and new_length != 0
        selection_start = 0
        selection_end = 0
        if adjust_selection:
            selection_start = Selection.getSelectionStart(self)
            selection_end = Selection.getSelectionEnd(self)
        self._change(start, end, text, text_start, text_end)
        if adjust_selection:
            changed = False
            if start < selection_start < end:
                selection_start = start + (selection_start - start) * new_length // original_length
                changed = True
                self._set_span(False, Selection.SELECTION_START, selection_start, selection_start, Spanned.SPAN_POINT_POINT, True)
            if start < selection_end < end:
                selection_end = start + (selection_end - start) * new_length // original_length
                changed = True
                self._set_span(False, Selection.SELECTION_END, selection_end, selection_end, Spanned.SPAN_POINT_POINT, True)
            if changed:
                self._restore_invariants()
        self._send_text_changed(text_watchers, start, original_length, new_length)
        self._send_after_text_changed(text_watchers)
        self._send_to_span_watchers(start, end, new_length - original_length)
        return self

    def _send_to_span_watchers(self, replace_start, replace_end, new_chars):
        index = 0
        while index < self._span_count_value:
            span_flags = self._span_flags[index]
            if span_flags & _SPAN_ADDED:
                index += 1
                continue
            span_start = self._resolve_gap(self._span_starts[index])
            span_end = self._resolve_gap(self._span_ends[index])
            new_replace_end = replace_end + new_chars
            span_changed = False
            previous_start = span_start
            if span_start > new_replace_end:
                if new_chars != 0:
                    previous_start -= new_chars
                    span_changed = True
            elif span_start >= replace_start:
                if ((span_start != replace_start or (span_flags & _SPAN_START_AT_START) != _SPAN_START_AT_START)
                        and (span_start != new_replace_end or (span_flags & _SPAN_START_AT_END) != _SPAN_START_AT_END)):
                    span_changed = True
            previous_end = span_end
            if span_end > new_replace_end:
                if new_chars != 0:
                    previous_end -= new_chars
                    span_changed = True
            elif span_end >= replace_start:
                if ((span_end != replace_start or (span_flags & _SPAN_END_AT_START) != _SPAN_END_AT_START)
                        and (span_end != new_replace_end or (span_flags & _SPAN_END_AT_END) != _SPAN_END_AT_END)):
                    span_changed = True
            if span_changed:
                self._send_span_changed(self._spans[index], previous_start, previous_end, span_start, span_end)
            if index < self._span_count_value:
                self._span_flags[index] &= ~_SPAN_START_END_MASK
            index += 1
        index = 0
        while index < self._span_count_value:
            if self._span_flags[index] & _SPAN_ADDED:
                self._span_flags[index] &= ~_SPAN_ADDED
                self._send_span_added(self._spans[index], self._resolve_gap(self._span_starts[index]), self._resolve_gap(self._span_ends[index]))
            index += 1

    def setSpan(self, what, start, end, flags):
        self._set_span(True, what, int(start), int(end), int(flags), True)

    def _set_span(self, send, what, start, end, flags, enforce_paragraph):
        _check_range('setSpan', start, end, self.length())
        flags_start = (flags & _START_MASK) >> _START_SHIFT
        if self._is_invalid_paragraph(start, flags_start):
            if not enforce_paragraph:
                return
            raise _exc('java.lang.RuntimeException', 'PARAGRAPH span must start at paragraph boundary (%d follows %s)' % (start, self.charAt(start - 1)))
        flags_end = flags & _END_MASK
        if self._is_invalid_paragraph(end, flags_end):
            if not enforce_paragraph:
                return
            raise _exc('java.lang.RuntimeException', 'PARAGRAPH span must end at paragraph boundary (%d follows %s)' % (end, self.charAt(end - 1)))
        if flags_start == _POINT and flags_end == _MARK and start == end:
            if send:
                from onegram.emulation.android_util import Log
                Log.e('SpannableStringBuilder', 'SPAN_EXCLUSIVE_EXCLUSIVE spans cannot have a zero length')
            return
        new_start = start
        new_end = end
        if start > self._gap_start:
            start += self._gap_length
        elif start == self._gap_start:
            if flags_start == _POINT or (flags_start == _PARAGRAPH and start == self.length()):
                start += self._gap_length
        if end > self._gap_start:
            end += self._gap_length
        elif end == self._gap_start:
            if flags_end == _POINT or (flags_end == _PARAGRAPH and end == self.length()):
                end += self._gap_length
        if self._index_of_span is not None:
            index = self._index_of_span.get(id(what))
            if index is not None:
                old_start = self._resolve_gap(self._span_starts[index])
                old_end = self._resolve_gap(self._span_ends[index])
                self._span_starts[index] = start
                self._span_ends[index] = end
                self._span_flags[index] = flags
                if send:
                    self._restore_invariants()
                    self._send_span_changed(what, old_start, old_end, new_start, new_end)
                return
        self._spans.append(what)
        self._span_starts.append(start)
        self._span_ends.append(end)
        self._span_flags.append(flags)
        self._span_order.append(self._span_insert_count)
        self._invalidate_index(self._span_count_value)
        self._span_count_value += 1
        self._span_insert_count += 1
        size_of_max = 2 * self._tree_root() + 1
        if len(self._span_max) < size_of_max:
            self._span_max = [0] * size_of_max
        if send:
            self._restore_invariants()
            self._send_span_added(what, new_start, new_end)

    def _is_invalid_paragraph(self, index, flag):
        return flag == _PARAGRAPH and index != 0 and index != self.length() and self.charAt(index - 1) != '\n'

    def removeSpan(self, what, *flags):
        if self._index_of_span is None:
            return
        index = self._index_of_span.pop(id(what), None)
        if index is not None:
            self._remove_span_at(index, int(flags[0]) if flags else 0)

    def _resolve_gap(self, value):
        return value - self._gap_length if value > self._gap_start else value

    def getSpanStart(self, what):
        if self._index_of_span is None:
            return -1
        index = self._index_of_span.get(id(what))
        return -1 if index is None else self._resolve_gap(self._span_starts[index])

    def getSpanEnd(self, what):
        if self._index_of_span is None:
            return -1
        index = self._index_of_span.get(id(what))
        return -1 if index is None else self._resolve_gap(self._span_ends[index])

    def getSpanFlags(self, what):
        if self._index_of_span is None:
            return 0
        index = self._index_of_span.get(id(what))
        return 0 if index is None else self._span_flags[index]

    def getSpans(self, query_start, query_end, kind, *sort_by_insertion_order):
        sort = bool(sort_by_insertion_order[0]) if sort_by_insertion_order else True
        if kind is None:
            return typed_array(object_class(), ())
        kind = java_kind(kind)
        if self._span_count_value == 0:
            return typed_array(kind, ())
        result = []
        priorities = []
        orders = []
        self._get_spans_rec(int(query_start), int(query_end), kind_test(kind), self._tree_root(), result, priorities, orders, sort)
        if sort and len(result) > 1:
            _heap_sort(result, priorities, orders)
        return typed_array(kind, result)

    def _get_spans_rec(self, query_start, query_end, test, index, result, priorities, orders, sort):
        if index & 1:
            left = _left_child(index)
            if self._resolve_gap(self._span_max[left]) >= query_start:
                self._get_spans_rec(query_start, query_end, test, left, result, priorities, orders, sort)
        if index >= self._span_count_value:
            return
        span_start = self._resolve_gap(self._span_starts[index])
        if span_start <= query_end:
            span_end = self._resolve_gap(self._span_ends[index])
            if (span_end >= query_start and (span_start == span_end or query_start == query_end or (span_start != query_end and span_end != query_start))
                    and (test is None or test(self._spans[index]))):
                priority = self._span_flags[index] & Spanned.SPAN_PRIORITY
                span = self._spans[index]
                if sort:
                    result.append(span)
                    priorities.append(priority)
                    orders.append(self._span_order[index])
                elif priority != 0:
                    position = 0
                    while position < len(result):
                        if priority > (self.getSpanFlags(result[position]) & Spanned.SPAN_PRIORITY):
                            break
                        position += 1
                    result.insert(position, span)
                else:
                    result.append(span)
            if index & 1:
                self._get_spans_rec(query_start, query_end, test, _right_child(index), result, priorities, orders, sort)

    def nextSpanTransition(self, start, limit, kind):
        if self._span_count_value == 0:
            return limit
        test = None if kind is None else kind_test(java_kind(kind))
        return self._next_span_transition_rec(int(start), int(limit), test, self._tree_root())

    def _next_span_transition_rec(self, start, limit, test, index):
        if index & 1:
            left = _left_child(index)
            if self._resolve_gap(self._span_max[left]) > start:
                limit = self._next_span_transition_rec(start, limit, test, left)
        if index < self._span_count_value:
            span_start = self._resolve_gap(self._span_starts[index])
            span_end = self._resolve_gap(self._span_ends[index])
            matches = test is None or test(self._spans[index])
            if start < span_start < limit and matches:
                limit = span_start
            if start < span_end < limit and matches:
                limit = span_end
            if span_start < limit and (index & 1):
                limit = self._next_span_transition_rec(start, limit, test, _right_child(index))
        return limit

    def subSequence(self, start, end):
        return SpannableStringBuilder(self, start, end)

    def getChars(self, start, end, destination, destination_offset):
        _check_range('getChars', start, end, self.length())
        data = self._unit_string()
        for index in range(start, end):
            destination[destination_offset + index - start] = data[index]

    def toString(self):
        return compose(self._unit_string())

    def substring(self, start, end):
        return compose(self._unit_string()[start:end])

    def getTextWatcherDepth(self):
        return self._text_watcher_depth

    def _send_before_text_changed(self, watchers, start, before, after):
        self._text_watcher_depth += 1
        try:
            for watcher in watchers:
                watcher.beforeTextChanged(self, start, before, after)
        finally:
            self._text_watcher_depth -= 1

    def _send_text_changed(self, watchers, start, before, after):
        self._text_watcher_depth += 1
        try:
            for watcher in watchers:
                watcher.onTextChanged(self, start, before, after)
        finally:
            self._text_watcher_depth -= 1

    def _send_after_text_changed(self, watchers):
        self._text_watcher_depth += 1
        try:
            for watcher in watchers:
                watcher.afterTextChanged(self)
        finally:
            self._text_watcher_depth -= 1

    def _send_span_added(self, what, start, end):
        for watcher in self.getSpans(start, end, _watcher_class()):
            watcher.onSpanAdded(self, what, start, end)

    def _send_span_removed(self, what, start, end):
        for watcher in self.getSpans(start, end, _watcher_class()):
            watcher.onSpanRemoved(self, what, start, end)

    def _send_span_changed(self, what, old_start, old_end, start, end):
        for watcher in self.getSpans(min(old_start, start), min(max(old_end, end), self.length()), _watcher_class()):
            watcher.onSpanChanged(self, what, old_start, old_end, start, end)

    def _chars(self, start, end):
        return jvm.array_type('char')(self._unit_string()[start:end])

    def drawText(self, canvas, start, end, x, y, paint):
        _check_range('drawText', start, end, self.length())
        canvas.drawText(self._chars(start, end), 0, end - start, x, y, paint)

    def drawTextRun(self, canvas, start, end, context_start, context_end, x, y, is_rtl, paint):
        _check_range('drawTextRun', start, end, self.length())
        canvas.drawTextRun(self._chars(context_start, context_end), start - context_start, end - start, 0, context_end - context_start, x, y, is_rtl, paint)

    def measureText(self, start, end, paint):
        _check_range('measureText', start, end, self.length())
        return paint.measureText(self._chars(start, end), 0, end - start)

    def getTextWidths(self, start, end, widths, paint):
        _check_range('getTextWidths', start, end, self.length())
        return paint.getTextWidths(self._chars(start, end), 0, end - start, widths)

    def getTextRunAdvances(self, start, end, context_start, context_end, is_rtl, advances, advances_position, paint):
        return paint.getTextRunAdvances(self._chars(context_start, context_end), start - context_start, end - start, 0, context_end - context_start, is_rtl,
                                        advances, advances_position)

    def getTextRunCursor(self, context_start, context_end, direction, offset, cursor_option, paint):
        is_rtl = direction if isinstance(direction, bool) else direction == 1
        return paint.getTextRunCursor(self._chars(context_start, context_end), 0, context_end - context_start, is_rtl, offset - context_start,
                                      cursor_option) + context_start

    def setFilters(self, filters):
        if filters is None:
            raise _exc('java.lang.IllegalArgumentException')
        self._filters = filters

    def getFilters(self):
        return self._filters

    def equals(self, other):
        return _spans_equal(self, other)

    def hashCode(self):
        return _spans_hash(self, self._spans[:self._span_count_value])

    def _tree_root(self):
        return _highest_one_bit(self._span_count_value) - 1

    def _calc_max(self, index):
        maximum = 0
        if index & 1:
            maximum = self._calc_max(_left_child(index))
        if index < self._span_count_value:
            maximum = max(maximum, self._span_ends[index])
            if index & 1:
                maximum = max(maximum, self._calc_max(_right_child(index)))
        self._span_max[index] = maximum
        return maximum

    def _restore_invariants(self):
        if self._span_count_value == 0:
            return
        starts = self._span_starts
        for index in range(1, self._span_count_value):
            if starts[index] < starts[index - 1]:
                span = self._spans[index]
                start = starts[index]
                end = self._span_ends[index]
                flags = self._span_flags[index]
                order = self._span_order[index]
                position = index
                while True:
                    self._spans[position] = self._spans[position - 1]
                    starts[position] = starts[position - 1]
                    self._span_ends[position] = self._span_ends[position - 1]
                    self._span_flags[position] = self._span_flags[position - 1]
                    self._span_order[position] = self._span_order[position - 1]
                    position -= 1
                    if not (position > 0 and start < starts[position - 1]):
                        break
                self._spans[position] = span
                starts[position] = start
                self._span_ends[position] = end
                self._span_flags[position] = flags
                self._span_order[position] = order
                self._invalidate_index(position)
        self._calc_max(self._tree_root())
        if self._index_of_span is None:
            self._index_of_span = {}
        for index in range(self._low_water_mark, self._span_count_value):
            self._index_of_span[id(self._spans[index])] = index
        self._low_water_mark = _INT_MAX

    def _invalidate_index(self, index):
        self._low_water_mark = min(index, self._low_water_mark)


def _compare(left, right):
    return (left > right) - (left < right)


def _compare_spans(left, right, priorities, orders):
    if priorities[left] == priorities[right]:
        return _compare(orders[left], orders[right])
    return _compare(priorities[right], priorities[left])


def _swap(index, other, spans, priorities, orders):
    spans[index], spans[other] = spans[other], spans[index]
    priorities[index], priorities[other] = priorities[other], priorities[index]
    orders[index], orders[other] = orders[other], orders[index]


def _sift_down(index, spans, size, priorities, orders):
    left = 2 * index + 1
    while left < size:
        if left < size - 1 and _compare_spans(left, left + 1, priorities, orders) < 0:
            left += 1
        if _compare_spans(index, left, priorities, orders) >= 0:
            break
        _swap(index, left, spans, priorities, orders)
        index = left
        left = 2 * index + 1


def _heap_sort(spans, priorities, orders):
    size = len(spans)
    for index in range(size // 2 - 1, -1, -1):
        _sift_down(index, spans, size, priorities, orders)
    for index in range(size - 1, 0, -1):
        _swap(0, index, spans, priorities, orders)
        _sift_down(0, spans, index, priorities, orders)


def _has_non_exclusive_exclusive_span_at(text, offset):
    if isinstance(text, Spanned):
        for span in text.getSpans(offset, offset, object_class()):
            if text.getSpanFlags(span) != Spanned.SPAN_EXCLUSIVE_EXCLUSIVE:
                return True
    return False


SpannableStringBuilder._NO_FILTERS = jvm.array_type(InputFilter.__javaclass__)(())


_START = 0
_END = 1
_FLAGS = 2
_COLUMNS = 3


def _is_out_of_copy_range(start, end, span_start, span_end):
    if span_start > end or span_end < start:
        return True
    if span_start != span_end and start != end:
        if span_start == end or span_end == start:
            return True
    return False


class SpannableStringInternal(_TextUnits):
    def _init_internal(self, source, start, end, ignore_no_copy_span):
        text = units(source)
        if start < 0 or end > len(text) or start > end:
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'begin %d, end %d, length %d' % (start, end, len(text)))
        self._text = text if start == 0 and end == len(text) else text[start:end]
        self._string = None
        self._span_list = []
        self._span_data = []
        if isinstance(source, Spanned):
            if isinstance(source, SpannableStringInternal):
                self._copy_spans_from_internal(source, start, end, ignore_no_copy_span)
            else:
                self._copy_spans_from_spanned(source, start, end, ignore_no_copy_span)

    def _unit_string(self):
        return self._text

    def _span_count(self):
        return len(self._span_list)

    def _copy_spans_from_spanned(self, source, start, end, ignore_no_copy_span):
        for span in source.getSpans(start, end, object_class()):
            if ignore_no_copy_span and isinstance(span, NoCopySpan):
                continue
            span_start = max(source.getSpanStart(span), start)
            span_end = min(source.getSpanEnd(span), end)
            self._set_span_internal(span, span_start - start, span_end - start, source.getSpanFlags(span), False)

    def _copy_spans_from_internal(self, source, start, end, ignore_no_copy_span):
        for index, span in enumerate(source._span_list):
            span_start = source._span_data[index * _COLUMNS + _START]
            span_end = source._span_data[index * _COLUMNS + _END]
            if _is_out_of_copy_range(start, end, span_start, span_end):
                continue
            if ignore_no_copy_span and isinstance(span, NoCopySpan):
                continue
            self._span_list.append(span)
            self._span_data.extend((max(span_start, start) - start, min(span_end, end) - start, source._span_data[index * _COLUMNS + _FLAGS]))

    def length(self):
        return len(self._text)

    def __len__(self):
        return len(self._text)

    def isEmpty(self):
        return not self._text

    def charAt(self, index):
        if index < 0 or index >= len(self._text):
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'index=%d length=%d' % (index, len(self._text)))
        return self._text[index]

    def toString(self):
        if self._string is None:
            self._string = compose(self._text)
        return self._string

    def getChars(self, start, end, destination, destination_offset):
        if start < 0 or end > len(self._text) or start > end:
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'begin %d, end %d, length %d' % (start, end, len(self._text)))
        for index in range(start, end):
            destination[destination_offset + index - start] = self._text[index]

    def _is_index_follows_next_line(self, index):
        return index != 0 and index != len(self._text) and self._text[index - 1] != '\n'

    def _set_span_internal(self, what, start, end, flags, enforce_paragraph):
        _check_range('setSpan', start, end, len(self._text))
        if (flags & Spanned.SPAN_PARAGRAPH) == Spanned.SPAN_PARAGRAPH:
            if self._is_index_follows_next_line(start):
                if not enforce_paragraph:
                    return
                raise _exc('java.lang.RuntimeException', 'PARAGRAPH span must start at paragraph boundary (%d follows %s)' % (start, self._text[start - 1]))
            if self._is_index_follows_next_line(end):
                if not enforce_paragraph:
                    return
                raise _exc('java.lang.RuntimeException', 'PARAGRAPH span must end at paragraph boundary (%d follows %s)' % (end, self._text[end - 1]))
        data = self._span_data
        for index, span in enumerate(self._span_list):
            if span is what:
                old_start = data[index * _COLUMNS + _START]
                old_end = data[index * _COLUMNS + _END]
                data[index * _COLUMNS + _START] = start
                data[index * _COLUMNS + _END] = end
                data[index * _COLUMNS + _FLAGS] = flags
                self._send_span_changed(what, old_start, old_end, start, end)
                return
        self._span_list.append(what)
        data.extend((start, end, flags))
        if isinstance(self, Spannable):
            self._send_span_added(what, start, end)

    def _remove_span_internal(self, what, flags):
        data = self._span_data
        for index in range(len(self._span_list) - 1, -1, -1):
            if self._span_list[index] is what:
                old_start = data[index * _COLUMNS + _START]
                old_end = data[index * _COLUMNS + _END]
                del self._span_list[index]
                del data[index * _COLUMNS:index * _COLUMNS + _COLUMNS]
                if (flags & Spanned.SPAN_INTERMEDIATE) == 0:
                    self._send_span_removed(what, old_start, old_end)
                return

    def _lookup(self, what, column, default):
        for index in range(len(self._span_list) - 1, -1, -1):
            if self._span_list[index] is what:
                return self._span_data[index * _COLUMNS + column]
        return default

    def getSpanStart(self, what):
        return self._lookup(what, _START, -1)

    def getSpanEnd(self, what):
        return self._lookup(what, _END, -1)

    def getSpanFlags(self, what):
        return self._lookup(what, _FLAGS, 0)

    def getSpans(self, query_start, query_end, kind):
        java = object_class() if kind is None else java_kind(kind)
        test = kind_test(java)
        result = []
        data = self._span_data
        for index, span in enumerate(self._span_list):
            span_start = data[index * _COLUMNS + _START]
            span_end = data[index * _COLUMNS + _END]
            if span_start > query_end or span_end < query_start:
                continue
            if span_start != span_end and query_start != query_end and (span_start == query_end or span_end == query_start):
                continue
            if test is not None and not test(span):
                continue
            if not result:
                result.append(span)
                continue
            priority = data[index * _COLUMNS + _FLAGS] & Spanned.SPAN_PRIORITY
            if priority != 0:
                position = 0
                while position < len(result):
                    if priority > (self.getSpanFlags(result[position]) & Spanned.SPAN_PRIORITY):
                        break
                    position += 1
                result.insert(position, span)
            else:
                result.append(span)
        return typed_array(java, result)

    def nextSpanTransition(self, start, limit, kind):
        test = None if kind is None else kind_test(java_kind(kind))
        data = self._span_data
        for index, span in enumerate(self._span_list):
            span_start = data[index * _COLUMNS + _START]
            span_end = data[index * _COLUMNS + _END]
            matches = test is None or test(span)
            if start < span_start < limit and matches:
                limit = span_start
            if start < span_end < limit and matches:
                limit = span_end
        return limit

    def _send_span_added(self, what, start, end):
        for watcher in self.getSpans(start, end, _watcher_class()):
            watcher.onSpanAdded(self, what, start, end)

    def _send_span_removed(self, what, start, end):
        for watcher in self.getSpans(start, end, _watcher_class()):
            watcher.onSpanRemoved(self, what, start, end)

    def _send_span_changed(self, what, old_start, old_end, start, end):
        for watcher in self.getSpans(min(old_start, start), max(old_end, end), _watcher_class()):
            watcher.onSpanChanged(self, what, old_start, old_end, start, end)

    def equals(self, other):
        return _spans_equal(self, other)

    def hashCode(self):
        return _spans_hash(self, list(self._span_list))


jvm.register(SpannableStringInternal, 'android.text.SpannableStringInternal')


@java_class('android.text.SpannableString')
class SpannableString(SpannableStringInternal, GetChars, Spannable):
    def __init__(self, source, *arguments):
        if len(arguments) == 2:
            self._init_internal(source, int(arguments[0]), int(arguments[1]), False)
        else:
            self._init_internal(source, 0, length(source), bool(arguments[0]) if arguments else False)

    @staticmethod
    def valueOf(source):
        if isinstance(source, SpannableString):
            return source
        return SpannableString(source)

    def setSpan(self, what, start, end, flags):
        self._set_span_internal(what, int(start), int(end), int(flags), True)

    def removeSpan(self, what, *flags):
        self._remove_span_internal(what, int(flags[0]) if flags else 0)

    def subSequence(self, start, end):
        return SpannableString(self, start, end)


@java_class('android.text.SpannedString')
class SpannedString(SpannableStringInternal, GetChars, Spanned):
    def __init__(self, source, *arguments):
        if len(arguments) == 2:
            self._init_internal(source, int(arguments[0]), int(arguments[1]), False)
        else:
            self._init_internal(source, 0, length(source), bool(arguments[0]) if arguments else False)

    @staticmethod
    def valueOf(source):
        if isinstance(source, SpannedString):
            return source
        return SpannedString(source)

    def subSequence(self, start, end):
        return SpannedString(self, start, end)


@java_class('android.text.Selection$START')
class _SelectionStart(NoCopySpan):
    pass


@java_class('android.text.Selection$END')
class _SelectionEnd(NoCopySpan):
    pass


@java_class('android.text.Selection$MEMORY')
class _SelectionMemory(NoCopySpan):
    pass


_SELECTION_MEMORY = _SelectionMemory()


@java_class('android.text.Selection$MemoryTextWatcher')
class MemoryTextWatcher(TextWatcher):
    def beforeTextChanged(self, text, start, count, after):
        pass

    def onTextChanged(self, text, start, before, count):
        pass

    def afterTextChanged(self, editable):
        editable.removeSpan(_SELECTION_MEMORY)
        editable.removeSpan(self)


@java_interface('android.text.Selection$PositionIterator')
class PositionIterator(JavaObject):
    DONE = -1

    def preceding(self, position):
        raise _exc('java.lang.AbstractMethodError', 'preceding')

    def following(self, position):
        raise _exc('java.lang.AbstractMethodError', 'following')


@java_class('android.text.Selection')
class Selection(JavaObject):
    SELECTION_START = _SelectionStart()
    SELECTION_END = _SelectionEnd()
    MemoryTextWatcher = MemoryTextWatcher
    PositionIterator = PositionIterator

    @staticmethod
    def getSelectionStart(text):
        if isinstance(text, Spanned):
            return text.getSpanStart(Selection.SELECTION_START)
        return -1

    @staticmethod
    def getSelectionEnd(text):
        if isinstance(text, Spanned):
            return text.getSpanStart(Selection.SELECTION_END)
        return -1

    @staticmethod
    def _get_selection_memory(text):
        if isinstance(text, Spanned):
            return text.getSpanStart(_SELECTION_MEMORY)
        return -1

    @staticmethod
    def setSelection(text, start, *stop):
        Selection._set_selection(text, start, stop[0] if stop else start, -1)

    @staticmethod
    def _set_selection(text, start, stop, memory):
        old_start = Selection.getSelectionStart(text)
        old_end = Selection.getSelectionEnd(text)
        if old_start != start or old_end != stop:
            text.setSpan(Selection.SELECTION_START, start, start, Spanned.SPAN_POINT_POINT | Spanned.SPAN_INTERMEDIATE)
            text.setSpan(Selection.SELECTION_END, stop, stop, Spanned.SPAN_POINT_POINT)
            Selection._update_memory(text, memory)

    @staticmethod
    def _update_memory(text, memory):
        if memory > -1:
            current = Selection._get_selection_memory(text)
            if memory != current:
                text.setSpan(_SELECTION_MEMORY, memory, memory, Spanned.SPAN_POINT_POINT)
                if current == -1:
                    text.setSpan(MemoryTextWatcher(), 0, length(text), Spanned.SPAN_INCLUSIVE_INCLUSIVE)
        else:
            Selection._remove_memory(text)

    @staticmethod
    def _remove_memory(text):
        text.removeSpan(_SELECTION_MEMORY)
        for watcher in text.getSpans(0, length(text), MemoryTextWatcher.__javaclass__):
            text.removeSpan(watcher)

    @staticmethod
    def selectAll(text):
        Selection.setSelection(text, 0, length(text))

    @staticmethod
    def extendSelection(text, index):
        Selection._extend_selection(text, index, -1)

    @staticmethod
    def _extend_selection(text, index, memory):
        if text.getSpanStart(Selection.SELECTION_END) != index:
            text.setSpan(Selection.SELECTION_END, index, index, Spanned.SPAN_POINT_POINT)
        Selection._update_memory(text, memory)

    @staticmethod
    def removeSelection(text):
        remove_span(text, Selection.SELECTION_START, Spanned.SPAN_INTERMEDIATE)
        text.removeSpan(Selection.SELECTION_END)
        Selection._remove_memory(text)

    @staticmethod
    def moveUp(text, layout):
        start = Selection.getSelectionStart(text)
        end = Selection.getSelectionEnd(text)
        if start != end:
            minimum = min(start, end)
            maximum = max(start, end)
            Selection.setSelection(text, minimum)
            return not (minimum == 0 and maximum == length(text))
        line = layout.getLineForOffset(end)
        if line > 0:
            Selection._set_selection_and_memory(text, layout, line, end, -1, False)
            return True
        if end != 0:
            Selection.setSelection(text, 0)
            return True
        return False

    @staticmethod
    def _set_selection_and_memory(text, layout, line, end, direction, extend):
        if layout.getParagraphDirection(line) == layout.getParagraphDirection(line + direction):
            memory = Selection._get_selection_memory(text)
            if memory > -1:
                move = layout.getOffsetForHorizontal(line + direction, layout.getPrimaryHorizontal(memory))
                new_memory = memory
            else:
                move = layout.getOffsetForHorizontal(line + direction, layout.getPrimaryHorizontal(end))
                new_memory = end
        else:
            move = layout.getLineStart(line + direction)
            new_memory = -1
        if extend:
            Selection._extend_selection(text, move, new_memory)
        else:
            Selection._set_selection(text, move, move, new_memory)

    @staticmethod
    def moveDown(text, layout):
        start = Selection.getSelectionStart(text)
        end = Selection.getSelectionEnd(text)
        if start != end:
            minimum = min(start, end)
            maximum = max(start, end)
            Selection.setSelection(text, maximum)
            return not (minimum == 0 and maximum == length(text))
        line = layout.getLineForOffset(end)
        if line < layout.getLineCount() - 1:
            Selection._set_selection_and_memory(text, layout, line, end, 1, False)
            return True
        if end != length(text):
            Selection.setSelection(text, length(text))
            return True
        return False

    @staticmethod
    def moveLeft(text, layout):
        start = Selection.getSelectionStart(text)
        end = Selection.getSelectionEnd(text)
        if start != end:
            Selection.setSelection(text, Selection._choose_horizontal(layout, -1, start, end))
            return True
        target = layout.getOffsetToLeftOf(end)
        if target != end:
            Selection.setSelection(text, target)
            return True
        return False

    @staticmethod
    def moveRight(text, layout):
        start = Selection.getSelectionStart(text)
        end = Selection.getSelectionEnd(text)
        if start != end:
            Selection.setSelection(text, Selection._choose_horizontal(layout, 1, start, end))
            return True
        target = layout.getOffsetToRightOf(end)
        if target != end:
            Selection.setSelection(text, target)
            return True
        return False

    @staticmethod
    def moveToParagraphStart(text, layout):
        start = Selection.getSelectionStart(text)
        end = Selection.getSelectionEnd(text)
        if start != end:
            Selection.setSelection(text, Selection._choose_horizontal(layout, -1, start, end))
            return True
        target = TextUtils.lastIndexOf(text, '\n', start - 1)
        if target == -1:
            target = 0
        if target != end:
            Selection.setSelection(text, target)
            return True
        return False

    @staticmethod
    def moveToParagraphEnd(text, layout):
        start = Selection.getSelectionStart(text)
        end = Selection.getSelectionEnd(text)
        if start != end:
            Selection.setSelection(text, Selection._choose_horizontal(layout, 1, start, end))
            return True
        target = TextUtils.indexOf(text, '\n', end + 1)
        if target == -1:
            target = length(text)
        if target != end:
            Selection.setSelection(text, target)
            return True
        return False

    @staticmethod
    def extendToParagraphStart(text):
        end = Selection.getSelectionEnd(text)
        target = TextUtils.lastIndexOf(text, '\n', end - 1)
        if target == -1:
            target = 0
        if target != end:
            Selection.extendSelection(text, target)
            return True
        return False

    @staticmethod
    def extendToParagraphEnd(text):
        end = Selection.getSelectionEnd(text)
        target = TextUtils.indexOf(text, '\n', end + 1)
        if target == -1:
            target = length(text)
        if target != end:
            Selection.extendSelection(text, target)
            return True
        return False

    @staticmethod
    def extendUp(text, layout):
        end = Selection.getSelectionEnd(text)
        line = layout.getLineForOffset(end)
        if line > 0:
            Selection._set_selection_and_memory(text, layout, line, end, -1, True)
        elif end != 0:
            Selection.extendSelection(text, 0)
        return True

    @staticmethod
    def extendDown(text, layout):
        end = Selection.getSelectionEnd(text)
        line = layout.getLineForOffset(end)
        if line < layout.getLineCount() - 1:
            Selection._set_selection_and_memory(text, layout, line, end, 1, True)
        elif end != length(text):
            Selection._extend_selection(text, length(text), -1)
        return True

    @staticmethod
    def extendLeft(text, layout):
        end = Selection.getSelectionEnd(text)
        target = layout.getOffsetToLeftOf(end)
        if target != end:
            Selection.extendSelection(text, target)
        return True

    @staticmethod
    def extendRight(text, layout):
        end = Selection.getSelectionEnd(text)
        target = layout.getOffsetToRightOf(end)
        if target != end:
            Selection.extendSelection(text, target)
        return True

    @staticmethod
    def extendToLeftEdge(text, layout):
        Selection.extendSelection(text, Selection._find_edge(text, layout, -1))
        return True

    @staticmethod
    def extendToRightEdge(text, layout):
        Selection.extendSelection(text, Selection._find_edge(text, layout, 1))
        return True

    @staticmethod
    def moveToLeftEdge(text, layout):
        Selection.setSelection(text, Selection._find_edge(text, layout, -1))
        return True

    @staticmethod
    def moveToRightEdge(text, layout):
        Selection.setSelection(text, Selection._find_edge(text, layout, 1))
        return True

    @staticmethod
    def moveToPreceding(text, iterator, extend_selection):
        offset = iterator.preceding(Selection.getSelectionEnd(text))
        if offset != PositionIterator.DONE:
            if extend_selection:
                Selection.extendSelection(text, offset)
            else:
                Selection.setSelection(text, offset)
        return True

    @staticmethod
    def moveToFollowing(text, iterator, extend_selection):
        offset = iterator.following(Selection.getSelectionEnd(text))
        if offset != PositionIterator.DONE:
            if extend_selection:
                Selection.extendSelection(text, offset)
            else:
                Selection.setSelection(text, offset)
        return True

    @staticmethod
    def _find_edge(text, layout, direction):
        point = Selection.getSelectionEnd(text)
        line = layout.getLineForOffset(point)
        if direction * layout.getParagraphDirection(line) < 0:
            return layout.getLineStart(line)
        end = layout.getLineEnd(line)
        if line == layout.getLineCount() - 1:
            return end
        return end - 1

    @staticmethod
    def _choose_horizontal(layout, direction, first, second):
        first_line = layout.getLineForOffset(first)
        second_line = layout.getLineForOffset(second)
        if first_line == second_line:
            first_horizontal = layout.getPrimaryHorizontal(first)
            second_horizontal = layout.getPrimaryHorizontal(second)
            if direction < 0:
                return first if first_horizontal < second_horizontal else second
            return first if first_horizontal > second_horizontal else second
        if layout.getParagraphDirection(layout.getLineForOffset(first)) == direction:
            return max(first, second)
        return min(first, second)


class _Edit(object):
    __slots__ = ('source_index', 'source_length', 'destination_index', 'destination_length', 'changed')

    def __init__(self, source_index, source_length, destination_index, destination_length, changed):
        self.source_index = source_index
        self.source_length = source_length
        self.destination_index = destination_index
        self.destination_length = destination_length
        self.changed = changed


def _upper_edits(locale, text):
    edits = []
    pieces = []
    index = 0
    destination = 0
    while index < len(text):
        code = Character.codePointAt(text, index)
        count = Character.charCount(code)
        original = text[index:index + count]
        upper = utf16(String.toUpperCase(compose(original), locale))
        changed = upper != original
        if edits and not changed and not edits[-1].changed:
            edits[-1].source_length += count
            edits[-1].destination_length += len(upper)
        else:
            edits.append(_Edit(index, count, destination, len(upper), changed))
        pieces.append(upper)
        destination += len(upper)
        index += count
    return ''.join(pieces), edits


def _upper_map_to_destination(edits, source_index):
    for edit in edits:
        if edit.source_index <= source_index < edit.source_index + edit.source_length:
            if source_index == edit.source_index:
                return edit.destination_index
            if edit.changed:
                return edit.destination_index + edit.destination_length
            return edit.destination_index + (source_index - edit.source_index)
    last = edits[-1]
    return last.destination_index + last.destination_length


@java_interface('android.text.TextUtils$EllipsizeCallback')
class EllipsizeCallback(JavaObject):
    def ellipsized(self, start, end):
        raise _exc('java.lang.AbstractMethodError', 'ellipsized')


_Iterable = jvm.require_class('java.lang.Iterable')._python_class
_Iterator = jvm.require_class('java.util.Iterator')._python_class


@java_interface('android.text.TextUtils$StringSplitter')
class StringSplitter(_Iterable):
    def setString(self, string):
        raise _exc('java.lang.AbstractMethodError', 'setString')


@java_class('android.text.TextUtils$SimpleStringSplitter')
class SimpleStringSplitter(StringSplitter, _Iterator):
    def __init__(self, delimiter):
        self._delimiter = _char(delimiter)
        self._string = None
        self._position = 0
        self._length = 0

    def setString(self, string):
        self._string = utf16(string)
        self._position = 0
        self._length = len(self._string)

    def iterator(self):
        return self

    def hasNext(self):
        return self._position < self._length

    def next(self):
        end = self._string.find(self._delimiter, self._position)
        if end == -1:
            end = self._length
        result = compose(self._string[self._position:end])
        self._position = end + 1
        return result

    def remove(self):
        raise _exc('java.lang.UnsupportedOperationException')


@java_class('android.text.TextUtils$Reverser')
class _Reverser(_TextUnits, GetChars):
    def __init__(self, source, start, end):
        self._source = source
        self._start = start
        self._end = end

    def _unit_string(self):
        from onegram.emulation.android_text_bidi import AndroidCharacter
        data = list(units(self._source)[self._start:self._end])
        AndroidCharacter.mirror(data, 0, len(data))
        return ''.join(reversed(data))

    def length(self):
        return self._end - self._start

    def charAt(self, offset):
        from onegram.emulation.android_text_bidi import AndroidCharacter
        return AndroidCharacter.getMirror(char_at(self._source, self._end - 1 - offset))

    def subSequence(self, start, end):
        return compose(self._unit_string()[start:end])

    def toString(self):
        return compose(self._unit_string())

    def getChars(self, start, end, destination, destination_offset):
        data = self._unit_string()
        for index in range(start, end):
            destination[destination_offset + index - start] = data[index]


@java_class('android.text.TextUtils$TruncateAt')
class TruncateAt(Enum):
    pass


define_enum(TruncateAt, ('START', 'MIDDLE', 'END', 'MARQUEE', 'END_SMALL'))


def _type(code):
    return Character.getType(code)


def _int64(value):
    value &= 0xffffffffffffffff
    return value - (1 << 64) if value & (1 << 63) else value


_NON_GRAPHIC = frozenset((Character.CONTROL, Character.FORMAT, Character.SURROGATE, Character.UNASSIGNED, Character.LINE_SEPARATOR,
                          Character.PARAGRAPH_SEPARATOR, Character.SPACE_SEPARATOR))
_PUNCTUATION = frozenset((Character.CONNECTOR_PUNCTUATION, Character.DASH_PUNCTUATION, Character.END_PUNCTUATION, Character.FINAL_QUOTE_PUNCTUATION,
                          Character.INITIAL_QUOTE_PUNCTUATION, Character.OTHER_PUNCTUATION, Character.START_PUNCTUATION))


@java_class('android.text.TextUtils')
class TextUtils(JavaObject):
    SAFE_STRING_FLAG_TRIM = 0x1
    SAFE_STRING_FLAG_SINGLE_LINE = 0x2
    SAFE_STRING_FLAG_FIRST_LINE = 0x4
    LINE_FEED_CODE_POINT = 10
    ALIGNMENT_SPAN = 1
    FIRST_SPAN = 1
    FOREGROUND_COLOR_SPAN = 2
    RELATIVE_SIZE_SPAN = 3
    SCALE_X_SPAN = 4
    STRIKETHROUGH_SPAN = 5
    UNDERLINE_SPAN = 6
    STYLE_SPAN = 7
    BULLET_SPAN = 8
    QUOTE_SPAN = 9
    LEADING_MARGIN_SPAN = 10
    URL_SPAN = 11
    BACKGROUND_COLOR_SPAN = 12
    TYPEFACE_SPAN = 13
    SUPERSCRIPT_SPAN = 14
    SUBSCRIPT_SPAN = 15
    ABSOLUTE_SIZE_SPAN = 16
    TEXT_APPEARANCE_SPAN = 17
    ANNOTATION = 18
    SUGGESTION_SPAN = 19
    SPELL_CHECK_SPAN = 20
    SUGGESTION_RANGE_SPAN = 21
    EASY_EDIT_SPAN = 22
    LOCALE_SPAN = 23
    TTS_SPAN = 24
    ACCESSIBILITY_CLICKABLE_SPAN = 25
    ACCESSIBILITY_URL_SPAN = 26
    LINE_BACKGROUND_SPAN = 27
    LINE_HEIGHT_SPAN = 28
    ACCESSIBILITY_REPLACEMENT_SPAN = 29
    LAST_SPAN = 29
    CAP_MODE_CHARACTERS = InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS
    CAP_MODE_WORDS = InputType.TYPE_TEXT_FLAG_CAP_WORDS
    CAP_MODE_SENTENCES = InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
    TruncateAt = TruncateAt
    EllipsizeCallback = EllipsizeCallback
    StringSplitter = StringSplitter
    SimpleStringSplitter = SimpleStringSplitter

    @staticmethod
    def getEllipsisString(method):
        return ELLIPSIS_TWO_DOTS if method is TruncateAt.END_SMALL else ELLIPSIS_NORMAL

    @staticmethod
    def getChars(text, start, end, destination, destination_offset):
        get_chars(text, start, end, destination, destination_offset)

    @staticmethod
    def indexOf(text, needle, *arguments):
        if isinstance(needle, str) and len(needle) == 1:
            start = int(arguments[0]) if arguments else 0
            if isinstance(text, str) and len(arguments) < 2:
                return String.indexOf(text, needle, start)
            data = units(text)
            end = int(arguments[1]) if len(arguments) > 1 else len(data)
            if start >= end:
                return -1
            if start < 0:
                raise _exc('java.lang.IndexOutOfBoundsException', 'getChars %s starts before 0' % _region(start, end))
            return data.find(needle, start, end)
        start = int(arguments[0]) if arguments else 0
        end = int(arguments[1]) if len(arguments) > 1 else length(text)
        needle_units = units(needle)
        size = len(needle_units)
        if size == 0:
            return start
        first = needle_units[0]
        haystack = units(text)
        while True:
            start = TextUtils.indexOf(text, first, start)
            if start > end - size:
                break
            if start < 0:
                return -1
            if haystack[start:start + size] == needle_units:
                return start
            start += 1
        return -1

    @staticmethod
    def lastIndexOf(text, character, *arguments):
        character = _char(character)
        if not arguments:
            return TextUtils.lastIndexOf(text, character, length(text) - 1)
        if len(arguments) == 1:
            if isinstance(text, str):
                return String.lastIndexOf(text, character, int(arguments[0]))
            return TextUtils.lastIndexOf(text, character, 0, int(arguments[0]))
        start, last = int(arguments[0]), int(arguments[1])
        if last < 0:
            return -1
        data = units(text)
        if last >= len(data):
            last = len(data) - 1
        end = last + 1
        if start >= end:
            return -1
        if start < 0:
            raise _exc('java.lang.IndexOutOfBoundsException', 'getChars %s starts before 0' % _region(start, end))
        return data.rfind(character, start, end)

    @staticmethod
    def regionMatches(one, offset, two, other_offset, size):
        if 2 * size < size:
            raise _exc('java.lang.IndexOutOfBoundsException')
        first = units(one)
        second = units(two)
        if offset < 0 or size < 0 or offset + size > len(first) or other_offset < 0 or other_offset + size > len(second):
            raise _exc('java.lang.StringIndexOutOfBoundsException')
        return first[offset:offset + size] == second[other_offset:other_offset + size]

    @staticmethod
    def substring(source, start, end):
        if isinstance(source, str):
            return String.substring(source, start, end)
        data = units(source)
        if start < 0 or end > len(data) or start > end:
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'begin %d, end %d, length %d' % (start, end, len(data)))
        return compose(data[start:end])

    @staticmethod
    def truncateStringForUtf8Storage(string, max_bytes):
        if max_bytes < 0:
            raise _exc('java.lang.IndexOutOfBoundsException')
        text = utf16(string)
        size = 0
        index = 0
        while index < len(text):
            code = ord(text[index])
            if code < 0x80:
                size += 1
            elif code < 0x800:
                size += 2
            elif code < 0xd800 or code > 0xdfff or Character.codePointAt(text, index) < 0x10000:
                size += 3
            else:
                size += 4
                index += 0 if size > max_bytes else 1
            if size > max_bytes:
                return compose(text[:index])
            index += 1
        return string

    @staticmethod
    def join(delimiter, tokens):
        items = list(tokens) if isinstance(tokens, (list, tuple)) else list(jcollections._source_items(tokens))
        if not items:
            return ''
        return value_string(delimiter).join(value_string(item) for item in items)

    @staticmethod
    def split(text, expression):
        if len(text) == 0:
            return jvm.array_type('java.lang.String')(())
        if isinstance(expression, str):
            return String.split(text, expression, -1)
        return expression.split(text, -1)

    @staticmethod
    def stringOrSpannedString(source):
        if source is None:
            return None
        if isinstance(source, SpannedString):
            return source
        if isinstance(source, Spanned):
            return SpannedString(source)
        return to_string(source)

    @staticmethod
    def isEmpty(text):
        return text is None or length(text) == 0

    @staticmethod
    def nullIfEmpty(text):
        return None if TextUtils.isEmpty(text) else text

    @staticmethod
    def emptyIfNull(text):
        return '' if text is None else text

    @staticmethod
    def firstNotEmpty(first, second):
        if not TextUtils.isEmpty(first):
            return first
        if TextUtils.isEmpty(second):
            raise _exc('java.lang.IllegalArgumentException')
        return second

    @staticmethod
    def length(text):
        return 0 if text is None else len(utf16(text))

    @staticmethod
    def safeIntern(text):
        return text

    @staticmethod
    def getTrimmedLength(text):
        data = units(text)
        size = len(data)
        start = 0
        while start < size and data[start] <= ' ':
            start += 1
        end = size
        while end > start and data[end - 1] <= ' ':
            end -= 1
        return end - start

    @staticmethod
    def equals(first, second):
        if first is second:
            return True
        if first is None or second is None:
            return False
        if isinstance(first, str) and isinstance(second, str):
            return first == second
        return units(first) == units(second)

    @staticmethod
    def getReverse(source, start, end):
        return _Reverser(source, start, end)

    @staticmethod
    def dumpSpans(text, printer, prefix):
        if isinstance(text, Spanned):
            for span in text.getSpans(0, length(text), object_class()):
                start = text.getSpanStart(span)
                end = text.getSpanEnd(span)
                printer.println('%s%s: %x %s (%d-%d) fl=#%d' % (prefix, to_string(sub_sequence(text, start, end)), id(span) & 0x7fffffff,
                                                               type(span).__javaclass__.getCanonicalName(), start, end, text.getSpanFlags(span)))
        else:
            printer.println('%s%s: (no spans)' % (prefix, to_string(text)))

    @staticmethod
    def replace(template, sources, destinations):
        builder = SpannableStringBuilder(template)
        for source in sources:
            where = TextUtils.indexOf(builder, source)
            if where >= 0:
                builder.setSpan(source, where, where + length(source), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        for source, destination in zip(sources, destinations):
            start = builder.getSpanStart(source)
            end = builder.getSpanEnd(source)
            if start >= 0:
                builder.replace(start, end, destination)
        return builder

    @staticmethod
    def expandTemplate(template, *values):
        if len(values) == 1 and isinstance(values[0], (list, tuple)):
            values = tuple(values[0])
        if len(values) > 9:
            raise _exc('java.lang.IllegalArgumentException', 'max of 9 values are supported')
        builder = SpannableStringBuilder(template)
        index = 0
        while index < builder.length():
            if builder.charAt(index) == '^':
                if index + 1 >= builder.length():
                    break
                following = builder.charAt(index + 1)
                if following == '^':
                    builder.delete(index + 1, index + 2)
                    index += 1
                    continue
                if Character.isDigit(following):
                    which = Character.getNumericValue(following) - 1
                    if which < 0:
                        raise _exc('java.lang.IllegalArgumentException', 'template requests value ^%d' % (which + 1))
                    if which >= len(values):
                        raise _exc('java.lang.IllegalArgumentException', 'template requests value ^%d; only %d provided' % (which + 1, len(values)))
                    builder.replace(index, index + 2, values[which])
                    index += length(values[which])
                    continue
            index += 1
        return builder

    @staticmethod
    def getOffsetBefore(text, offset):
        if offset == 0 or offset == 1:
            return 0
        code = ord(char_at(text, offset - 1))
        if 0xdc00 <= code <= 0xdfff:
            offset -= 2 if 0xd800 <= ord(char_at(text, offset - 2)) <= 0xdbff else 1
        else:
            offset -= 1
        if isinstance(text, Spanned):
            from onegram.emulation.android_text_style import ReplacementSpan
            for span in text.getSpans(offset, offset, ReplacementSpan.__javaclass__):
                start = text.getSpanStart(span)
                end = text.getSpanEnd(span)
                if start < offset < end:
                    offset = start
        return offset

    @staticmethod
    def getOffsetAfter(text, offset):
        size = length(text)
        if offset == size or offset == size - 1:
            return size
        code = ord(char_at(text, offset))
        if 0xd800 <= code <= 0xdbff:
            offset += 2 if 0xdc00 <= ord(char_at(text, offset + 1)) <= 0xdfff else 1
        else:
            offset += 1
        if isinstance(text, Spanned):
            from onegram.emulation.android_text_style import ReplacementSpan
            for span in text.getSpans(offset, offset, ReplacementSpan.__javaclass__):
                start = text.getSpanStart(span)
                end = text.getSpanEnd(span)
                if start < offset < end:
                    offset = end
        return offset

    @staticmethod
    def copySpansFrom(source, start, end, kind, destination, destination_offset):
        if kind is None:
            kind = object_class()
        for span in source.getSpans(start, end, kind):
            span_start = max(source.getSpanStart(span), start)
            span_end = min(source.getSpanEnd(span), end)
            destination.setSpan(span, span_start - start + destination_offset, span_end - start + destination_offset, source.getSpanFlags(span))

    @staticmethod
    def toUpperCase(locale, source, copy_spans):
        text = units(source)
        upper, edits = _upper_edits(locale, text)
        if not any(edit.changed for edit in edits):
            return source
        if not copy_spans:
            from onegram.emulation.java_lang_core import StringBuilder
            return StringBuilder(compose(upper))
        result = SpannableStringBuilder(compose(upper))
        source_length = len(text)
        for span in source.getSpans(0, source_length, object_class()):
            source_start = source.getSpanStart(span)
            source_end = source.getSpanEnd(span)
            destination_start = result.length() if source_start == source_length else _upper_map_to_destination(edits, source_start)
            destination_end = result.length() if source_end == source_length else _upper_map_to_destination(edits, source_end)
            result.setSpan(span, destination_start, destination_end, source.getSpanFlags(span))
        return result

    @staticmethod
    def ellipsize(text, paint, avail, where, *arguments):
        from onegram.emulation.android_text_bidi import TextDirectionHeuristics
        preserve_length = bool(arguments[0]) if arguments else False
        callback = arguments[1] if len(arguments) > 1 else None
        text_direction = arguments[2] if len(arguments) > 2 else TextDirectionHeuristics.FIRSTSTRONG_LTR
        ellipsis = arguments[3] if len(arguments) > 3 else TextUtils.getEllipsisString(where)
        return _ellipsize(text, paint, float(avail), where, preserve_length, callback, text_direction, ellipsis)

    @staticmethod
    def listEllipsize(context, elements, separator, paint, avail, more_id):
        from onegram.emulation.android_text_bidi import BidiFormatter
        if elements is None:
            return ''
        items = list(jcollections._source_items(elements))
        total = len(items)
        if total == 0:
            return ''
        if context is None:
            resources = None
            formatter = BidiFormatter.getInstance()
        else:
            resources = context.getResources()
            formatter = BidiFormatter.getInstance(resources.getConfiguration().getLocales().get(0))
        output = SpannableStringBuilder()
        end_indexes = []
        for index, element in enumerate(items):
            output.append(formatter.unicodeWrap(element))
            if index != total - 1:
                output.append(separator)
            end_indexes.append(output.length())
        for index in range(total - 1, -1, -1):
            output.delete(end_indexes[index], output.length())
            remaining = total - index - 1
            if remaining > 0:
                more = ELLIPSIS_NORMAL if resources is None else resources.getQuantityString(more_id, remaining, remaining)
                output.append(formatter.unicodeWrap(more))
            if paint.measureText(output, 0, output.length()) <= avail:
                return output
        return ''

    @staticmethod
    def commaEllipsize(text, paint, avail, one_more, more, *direction):
        from onegram.emulation.android_text_bidi import TextDirectionHeuristics
        from onegram.emulation.android_text_layout import MeasuredParagraph
        text_direction = direction[0] if direction else TextDirectionHeuristics.FIRSTSTRONG_LTR
        size = length(text)
        measured = MeasuredParagraph.buildForMeasurement(paint, text, 0, size, text_direction, None)
        temporary = None
        try:
            if measured.getWholeWidth() <= avail:
                return text
            buffer = measured.getChars()
            remaining = list(buffer).count(',') + 1
            accepted = 0
            accepted_format = ''
            width = 0
            widths = measured.getWidths().getRawArray()
            for index in range(size):
                width = int(width + widths[index])
                if buffer[index] == ',':
                    remaining -= 1
                    suffix = ' ' + one_more if remaining == 1 else ' ' + String.format(more, remaining)
                    temporary = MeasuredParagraph.buildForMeasurement(paint, suffix, 0, length(suffix), text_direction, temporary)
                    if width + temporary.getWholeWidth() <= avail:
                        accepted = index + 1
                        accepted_format = suffix
            output = SpannableStringBuilder(accepted_format)
            output.insert(0, text, 0, accepted)
            return output
        finally:
            measured.recycle()
            if temporary is not None:
                temporary.recycle()

    @staticmethod
    def couldAffectRtl(character):
        code = ord(_char(character))
        return (0x0590 <= code <= 0x08FF or code == 0x200E or code == 0x200F or 0x202A <= code <= 0x202E or 0x2066 <= code <= 0x2069
                or 0xD800 <= code <= 0xDFFF or 0xFB1D <= code <= 0xFDFF or 0xFE70 <= code <= 0xFEFE)

    @staticmethod
    def doesNotNeedBidi(text, start, size):
        for index in range(start, start + size):
            if TextUtils.couldAffectRtl(text[index]):
                return False
        return True

    @staticmethod
    def htmlEncode(text):
        output = []
        for character in text:
            if character == '<':
                output.append('&lt;')
            elif character == '>':
                output.append('&gt;')
            elif character == '&':
                output.append('&amp;')
            elif character == "'":
                output.append('&#39;')
            elif character == '"':
                output.append('&quot;')
            else:
                output.append(character)
        return ''.join(output)

    @staticmethod
    def concat(*text):
        if len(text) == 1 and isinstance(text[0], (list, tuple)):
            text = tuple(text[0])
        if len(text) == 0:
            return ''
        if len(text) == 1:
            return text[0]
        if any(isinstance(piece, Spanned) for piece in text):
            builder = SpannableStringBuilder()
            for piece in text:
                builder.append('null' if piece is None else piece)
            return SpannedString(builder)
        return ''.join('null' if piece is None else to_string(piece) for piece in text)

    @staticmethod
    def isGraphic(text):
        if isinstance(text, str) and len(text) == 1:
            return _type(ord(text)) not in _NON_GRAPHIC
        data = units(text)
        index = 0
        while index < len(data):
            code = Character.codePointAt(data, index)
            if _type(code) not in _NON_GRAPHIC:
                return True
            index += Character.charCount(code)
        return False

    @staticmethod
    def isDigitsOnly(text):
        data = units(text)
        index = 0
        while index < len(data):
            code = Character.codePointAt(data, index)
            if not Character.isDigit(code):
                return False
            index += Character.charCount(code)
        return True

    @staticmethod
    def isPrintableAscii(character):
        code = ord(_char(character))
        return 0x20 <= code <= 0x7E or code == 13 or code == 10

    @staticmethod
    def isPrintableAsciiOnly(text):
        return all(TextUtils.isPrintableAscii(unit) for unit in units(text))

    @staticmethod
    def getCapsMode(text, offset, required_modes):
        if offset < 0:
            return 0
        mode = 0
        if required_modes & TextUtils.CAP_MODE_CHARACTERS:
            mode |= TextUtils.CAP_MODE_CHARACTERS
        if (required_modes & (TextUtils.CAP_MODE_WORDS | TextUtils.CAP_MODE_SENTENCES)) == 0:
            return mode
        data = units(text)
        index = offset
        while index > 0:
            character = data[index - 1]
            if character != '"' and character != "'" and _type(ord(character)) != Character.START_PUNCTUATION:
                break
            index -= 1
        position = index
        while position > 0 and data[position - 1] in (' ', '\t'):
            position -= 1
        if position == 0 or data[position - 1] == '\n':
            return mode | TextUtils.CAP_MODE_WORDS
        if (required_modes & TextUtils.CAP_MODE_SENTENCES) == 0:
            if index != position:
                mode |= TextUtils.CAP_MODE_WORDS
            return mode
        if index == position:
            return mode
        while position > 0:
            character = data[position - 1]
            if character != '"' and character != "'" and _type(ord(character)) != Character.END_PUNCTUATION:
                break
            position -= 1
        if position > 0:
            character = data[position - 1]
            if character in ('.', '?', '!'):
                if character == '.':
                    for back in range(position - 2, -1, -1):
                        character = data[back]
                        if character == '.':
                            return mode
                        if not Character.isLetter(character):
                            break
                return mode | TextUtils.CAP_MODE_SENTENCES
        return mode

    @staticmethod
    def delimitedStringContains(delimited, delimiter, item):
        if TextUtils.isEmpty(delimited) or TextUtils.isEmpty(item):
            return False
        position = -1
        size = len(delimited)
        while True:
            position = delimited.find(item, position + 1)
            if position == -1:
                return False
            if position > 0 and delimited[position - 1] != delimiter:
                continue
            expected = position + len(item)
            if expected == size or delimited[expected] == delimiter:
                return True

    @staticmethod
    def removeEmptySpans(spans, spanned, kind):
        kept = [span for span in spans if spanned.getSpanStart(span) != spanned.getSpanEnd(span)]
        if len(kept) == len(spans):
            return spans
        return typed_array(java_kind(kind), kept)

    @staticmethod
    def packRangeInLong(start, end):
        return _int64((start << 32) | end)

    @staticmethod
    def unpackRangeStartFromLong(packed):
        return jcollections._int32((packed & 0xffffffffffffffff) >> 32)

    @staticmethod
    def unpackRangeEndFromLong(packed):
        return jcollections._int32(packed & 0xffffffff)

    @staticmethod
    def getLayoutDirectionFromLocale(locale):
        from onegram.emulation import java_locale
        if locale is not None and not locale.equals(java_locale.Locale.ROOT) and _locale_is_rtl(java_locale.icu_identifier(locale)):
            return 1
        return 0

    @staticmethod
    def formatSimple(template, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], (list, tuple)):
            arguments = tuple(arguments[0])
        builder = list(utf16(template))
        consumed = 0
        index = 0
        while index < len(builder):
            if builder[index] != '%':
                index += 1
                continue
            code = builder[index + 1]
            prefix_char = ''
            prefix_length = 0
            consume = 2
            while '0' <= code <= '9':
                if prefix_char == '':
                    prefix_char = '0' if code == '0' else ' '
                prefix_length = prefix_length * 10 + int(code)
                consume += 1
                code = builder[index + consume - 1]
            if code == '%':
                replacement = '%'
            elif code in ('b', 'c', 'd', 'f', 's', 'x'):
                if consumed == len(arguments):
                    raise _exc('java.lang.IllegalArgumentException', 'Too few arguments')
                argument = arguments[consumed]
                consumed += 1
                if code == 'b':
                    replacement = ('true' if argument else 'false') if isinstance(argument, bool) else ('true' if argument is not None else 'false')
                elif code == 'x':
                    replacement = _hex_string(argument)
                else:
                    replacement = utf16(value_string(argument))
            else:
                raise _exc('java.lang.IllegalArgumentException', 'Unsupported format code ' + code)
            builder[index:index + consume] = list(replacement)
            prefix_insert = 1 if prefix_char == '0' and replacement[:1] == '-' else 0
            for _position in range(len(replacement), prefix_length):
                builder.insert(index + prefix_insert, prefix_char)
            index += max(len(replacement), prefix_length)
        if consumed != len(arguments):
            raise _exc('java.lang.IllegalArgumentException', 'Too many arguments')
        return compose(''.join(builder))

    @staticmethod
    def hasStyleSpan(spanned):
        if spanned is None:
            raise _exc('java.lang.IllegalArgumentException')
        from onegram.emulation import android_text_style as style
        size = spanned.length()
        for kind in (style.CharacterStyle, style.ParagraphStyle, style.UpdateAppearance):
            if spanned.nextSpanTransition(-1, size, kind.__javaclass__) < size:
                return True
        return False

    @staticmethod
    def trimNoCopySpans(text):
        if isinstance(text, Spanned):
            return SpannableStringBuilder(text)
        return text

    @staticmethod
    def wrap(builder, start, end):
        builder.insert(0, start)
        builder.append(end)

    @staticmethod
    def trimToParcelableSize(text):
        return TextUtils.trimToSize(text, 100000)

    @staticmethod
    def trimToSize(text, size):
        if size <= 0:
            raise _exc('java.lang.IllegalArgumentException')
        if TextUtils.isEmpty(text) or length(text) <= size:
            return text
        if Character.isHighSurrogate(char_at(text, size - 1)) and Character.isLowSurrogate(char_at(text, size)):
            size -= 1
        return sub_sequence(text, 0, size)

    @staticmethod
    def trimToLengthWithEllipsis(text, size):
        trimmed = TextUtils.trimToSize(text, size)
        if text is not None and length(trimmed) < length(text):
            trimmed = to_string(trimmed) + '...'
        return trimmed

    @staticmethod
    def isNewline(code_point):
        kind = _type(code_point)
        return kind == Character.PARAGRAPH_SEPARATOR or kind == Character.LINE_SEPARATOR or code_point == 10

    @staticmethod
    def isWhitespace(code_point):
        return Character.isWhitespace(code_point) or code_point == 160

    @staticmethod
    def isWhitespaceExceptNewline(code_point):
        return TextUtils.isWhitespace(code_point) and not TextUtils.isNewline(code_point)

    @staticmethod
    def isPunctuation(code_point):
        return _type(code_point) in _PUNCTUATION

    @staticmethod
    def withoutPrefix(prefix, text):
        if prefix is None or text is None:
            return text
        return text[len(prefix):] if text.startswith(prefix) else text

    @staticmethod
    def makeSafeForPresentation(unclean, max_characters, ellipsize_dip, flags):
        only_first_line = (flags & TextUtils.SAFE_STRING_FLAG_FIRST_LINE) != 0
        single_line = (flags & TextUtils.SAFE_STRING_FLAG_SINGLE_LINE) != 0
        trim = (flags & TextUtils.SAFE_STRING_FLAG_TRIM) != 0
        if unclean is None:
            raise _exc('java.lang.NullPointerException')
        if max_characters < 0:
            raise _exc('java.lang.IllegalArgumentException')
        if ellipsize_dip < 0:
            raise _exc('java.lang.IllegalArgumentException', 'ellipsizeDip must not be negative')
        allowed = TextUtils.SAFE_STRING_FLAG_TRIM | TextUtils.SAFE_STRING_FLAG_SINGLE_LINE | TextUtils.SAFE_STRING_FLAG_FIRST_LINE
        if flags & ~allowed:
            raise _exc('java.lang.IllegalArgumentException', 'Requested flags 0x%x, but only 0x%x are allowed' % (flags, allowed))
        if only_first_line and single_line:
            raise _exc('java.lang.IllegalArgumentException', 'Cannot set SAFE_STRING_FLAG_SINGLE_LINE and SAFE_STRING_FLAG_FIRST_LINE at thesame time')
        source = utf16(unclean)
        short = compose(source[:min(len(source), max_characters)]) if max_characters > 0 else unclean
        from onegram.emulation.android_text_html import Html
        original = utf16(to_string(Html.fromHtml(short)))
        size = len(original)
        removed = [False] * size
        first_non_white = -1
        first_trailing_white = -1
        offset = 0
        while offset < size:
            code = Character.codePointAt(original, offset)
            kind = _type(code)
            count = Character.charCount(code)
            newline = TextUtils.isNewline(code)
            if only_first_line and newline:
                removed[offset:] = [True] * (size - offset)
                break
            if single_line and newline:
                removed[offset:offset + count] = [True] * count
            elif kind == Character.CONTROL and not newline:
                removed[offset:offset + count] = [True] * count
            elif trim and not TextUtils.isWhitespace(code):
                if first_non_white == -1:
                    first_non_white = offset
                first_trailing_white = offset + count
            offset += count
        if trim:
            if first_non_white == -1:
                removed = [True] * size
            else:
                removed[:first_non_white] = [True] * first_non_white
                if first_trailing_white < size:
                    removed[first_trailing_white:] = [True] * (size - first_trailing_white)
        cleaned = compose(''.join(unit for unit, gone in zip(original, removed) if not gone))
        if ellipsize_dip == 0:
            return cleaned
        from onegram.emulation.android_text_layout import TextPaint
        paint = TextPaint()
        paint.setTextSize(42)
        return TextUtils.ellipsize(cleaned, paint, ellipsize_dip, TruncateAt.END)


def _hex_string(argument):
    from onegram.emulation.java_lang_core import Integer, Long
    if isinstance(argument, Long):
        return '%x' % (int(argument) & 0xffffffffffffffff)
    if isinstance(argument, Integer):
        return '%x' % (int(argument) & 0xffffffff)
    if isinstance(argument, int) and not isinstance(argument, bool):
        if -(1 << 31) <= argument < (1 << 31):
            return '%x' % (argument & 0xffffffff)
        return '%x' % (argument & 0xffffffffffffffff)
    name = 'null' if argument is None else jvm.find_class(type(argument)).getName()
    raise _exc('java.lang.IllegalArgumentException', 'Unsupported hex type class ' + name)


def _locale_is_rtl(identifier):
    import ctypes
    from onegram.emulation import native_icu
    function = native_icu.function('uloc_isRightToLeft', ctypes.c_int8, ctypes.c_char_p)
    return bool(function(identifier.encode('ascii')))


def _ellipsize(text, paint, avail, where, preserve_length, callback, text_direction, ellipsis):
    from onegram.emulation.android_text_layout import MeasuredParagraph
    size = length(text)
    measured = MeasuredParagraph.buildForMeasurement(paint, text, 0, size, text_direction, None)
    try:
        if measured.getWholeWidth() <= avail:
            if callback is not None:
                callback.ellipsized(0, 0)
            return text
        avail -= paint.measureText(ellipsis)
        left = 0
        right = size
        if avail < 0:
            pass
        elif where is TruncateAt.START:
            right = size - measured.breakText(size, False, avail)
        elif where is TruncateAt.END or where is TruncateAt.END_SMALL:
            left = measured.breakText(size, True, avail)
        else:
            right = size - measured.breakText(size, False, avail / 2)
            avail -= measured.measure(right, size)
            left = measured.breakText(right, True, avail)
        if callback is not None:
            callback.ellipsized(left, right)
        buffer = list(measured.getChars())
        spanned = text if isinstance(text, Spanned) else None
        removed = right - left
        remaining = size - removed
        ellipsis_units = utf16(ellipsis)
        if preserve_length:
            if remaining > 0 and removed >= len(ellipsis_units):
                buffer[left:left + len(ellipsis_units)] = list(ellipsis_units)
                left += len(ellipsis_units)
            for index in range(left, right):
                buffer[index] = ELLIPSIS_FILLER
            result = compose(''.join(buffer[:size]))
            if spanned is None:
                return result
            spannable = SpannableString(result)
            TextUtils.copySpansFrom(spanned, 0, size, object_class(), spannable, 0)
            return spannable
        if remaining == 0:
            return ''
        if spanned is None:
            return compose(''.join(buffer[:left]) + ellipsis_units + ''.join(buffer[right:size]))
        builder = SpannableStringBuilder()
        builder.append(text, 0, left)
        builder.append(ellipsis)
        builder.append(text, right, size)
        return builder
    finally:
        measured.recycle()


_UCHAR_BIDI_CONTROL = 2
_UCHAR_VARIATION_SELECTOR = 36
_UCHAR_EMOJI = 57
_UCHAR_EMOJI_MODIFIER = 59
_UCHAR_EMOJI_MODIFIER_BASE = 60
UCHAR_WORD_BREAK = 0x1014


def icu_has_property(code_point, prop):
    import ctypes
    from onegram.emulation import native_icu
    return bool(native_icu.function('u_hasBinaryProperty', ctypes.c_int8, ctypes.c_int32, ctypes.c_int)(int(code_point), prop))


def icu_int_property(code_point, prop):
    import ctypes
    from onegram.emulation import native_icu
    return int(native_icu.function('u_getIntPropertyValue', ctypes.c_int32, ctypes.c_int32, ctypes.c_int)(int(code_point), prop))


def icu_combining_class(code_point):
    import ctypes
    from onegram.emulation import native_icu
    return int(native_icu.function('u_getCombiningClass', ctypes.c_uint8, ctypes.c_int32)(int(code_point)))


def is_variation_selector(code_point):
    return icu_has_property(code_point, _UCHAR_VARIATION_SELECTOR)


def is_bidi_control(code_point):
    return icu_has_property(code_point, _UCHAR_BIDI_CONTROL)


@java_class('android.text.Emoji')
class Emoji(JavaObject):
    COMBINING_ENCLOSING_KEYCAP = 0x20E3
    ZERO_WIDTH_JOINER = 0x200D
    VARIATION_SELECTOR_16 = 0xFE0F
    CANCEL_TAG = 0xE007F

    @staticmethod
    def isRegionalIndicatorSymbol(code_point):
        return 0x1F1E6 <= code_point <= 0x1F1FF

    @staticmethod
    def isEmojiModifier(code_point):
        return icu_has_property(code_point, _UCHAR_EMOJI_MODIFIER)

    @staticmethod
    def isEmojiModifierBase(code_point):
        if code_point == 0x1F91D or code_point == 0x1F93C:
            return True
        return icu_has_property(code_point, _UCHAR_EMOJI_MODIFIER_BASE)

    @staticmethod
    def isEmoji(code_point):
        return icu_has_property(code_point, _UCHAR_EMOJI)

    @staticmethod
    def isKeycapBase(code_point):
        return 0x30 <= code_point <= 0x39 or code_point == 0x23 or code_point == 0x2A

    @staticmethod
    def isTagSpecChar(code_point):
        return 0xE0020 <= code_point <= 0xE007E


def char_array(text):
    return jvm.array_type('char')(list(utf16(text)))


@java_class('android.text.AlteredCharSequence')
class AlteredCharSequence(_TextUnits, GetChars):
    def __init__(self, source, sub, substart, subend):
        self._source = source
        self._chars = sub
        self._start = substart
        self._end = subend

    @staticmethod
    def make(source, sub, substart, subend):
        if isinstance(source, Spanned):
            return AlteredSpanned(source, sub, substart, subend)
        return AlteredCharSequence(source, sub, substart, subend)

    def update(self, sub, substart, subend):
        self._chars = sub
        self._start = substart
        self._end = subend

    def _unit_string(self):
        size = self.length()
        buffer = [''] * size
        self.getChars(0, size, buffer, 0)
        return ''.join(buffer)

    def charAt(self, offset):
        if self._start <= offset < self._end:
            return _char(self._chars[offset - self._start])
        return char_at(self._source, offset)

    def length(self):
        return length(self._source)

    def subSequence(self, start, end):
        return AlteredCharSequence.make(sub_sequence(self._source, start, end), self._chars, self._start - start, self._end - start)

    def getChars(self, start, end, destination, offset):
        TextUtils.getChars(self._source, start, end, destination, offset)
        start = max(self._start, start)
        end = min(self._end, end)
        if start > end:
            for index in range(end - start):
                destination[offset + index] = self._chars[start - self._start + index]

    def toString(self):
        return compose(self._unit_string())


@java_class('android.text.AlteredCharSequence$AlteredSpanned')
class AlteredSpanned(AlteredCharSequence, Spanned):
    def __init__(self, source, sub, substart, subend):
        AlteredCharSequence.__init__(self, source, sub, substart, subend)
        self._spanned = source

    def getSpans(self, start, end, kind):
        return self._spanned.getSpans(start, end, kind)

    def getSpanStart(self, span):
        return self._spanned.getSpanStart(span)

    def getSpanEnd(self, span):
        return self._spanned.getSpanEnd(span)

    def getSpanFlags(self, span):
        return self._spanned.getSpanFlags(span)

    def nextSpanTransition(self, start, end, kind):
        return self._spanned.nextSpanTransition(start, end, kind)


@java_class('android.text.ClipboardManager')
class ClipboardManager(JavaObject):
    def getText(self):
        raise _exc('java.lang.AbstractMethodError', 'getText')

    def setText(self, text):
        raise _exc('java.lang.AbstractMethodError', 'setText')

    def hasText(self):
        raise _exc('java.lang.AbstractMethodError', 'hasText')


@java_class('android.text.LoginFilter')
class LoginFilter(InputFilter):
    def __init__(self, *append_invalid):
        self._append_invalid = bool(append_invalid[0]) if append_invalid else False

    def filter(self, source, start, end, destination, destination_start, destination_end):
        self.onStart()
        for index in range(destination_start):
            character = char_at(destination, index)
            if not self.isAllowed(character):
                self.onInvalidCharacter(character)
        modification = None
        modification_offset = 0
        for index in range(start, end):
            character = char_at(source, index)
            if self.isAllowed(character):
                modification_offset += 1
            else:
                if self._append_invalid:
                    modification_offset += 1
                else:
                    if modification is None:
                        modification = SpannableStringBuilder(source, start, end)
                        modification_offset = index - start
                    modification.delete(modification_offset, modification_offset + 1)
                self.onInvalidCharacter(character)
        for index in range(destination_end, length(destination)):
            character = char_at(destination, index)
            if not self.isAllowed(character):
                self.onInvalidCharacter(character)
        self.onStop()
        return modification

    def onStart(self):
        pass

    def onInvalidCharacter(self, character):
        pass

    def onStop(self):
        pass

    def isAllowed(self, character):
        raise _exc('java.lang.AbstractMethodError', 'isAllowed')


def _is_ascii_alphanumeric(character):
    return '0' <= character <= '9' or 'a' <= character <= 'z' or 'A' <= character <= 'Z'


@java_class('android.text.LoginFilter$UsernameFilterGMail')
class UsernameFilterGMail(LoginFilter):
    def isAllowed(self, character):
        character = _char(character)
        return _is_ascii_alphanumeric(character) or character == '.'


@java_class('android.text.LoginFilter$UsernameFilterGeneric')
class UsernameFilterGeneric(LoginFilter):
    def isAllowed(self, character):
        character = _char(character)
        return _is_ascii_alphanumeric(character) or character in '@_-+.'


@java_class('android.text.LoginFilter$PasswordFilterGMail')
class PasswordFilterGMail(LoginFilter):
    def isAllowed(self, character):
        code = ord(_char(character))
        return 32 <= code <= 127 or 160 <= code <= 255


LoginFilter.UsernameFilterGMail = UsernameFilterGMail
LoginFilter.UsernameFilterGeneric = UsernameFilterGeneric
LoginFilter.PasswordFilterGMail = PasswordFilterGMail


@java_class('android.text.SegmentFinder')
class SegmentFinder(JavaObject):
    DONE = -1

    def previousStartBoundary(self, offset):
        raise _exc('java.lang.AbstractMethodError', 'previousStartBoundary')

    def previousEndBoundary(self, offset):
        raise _exc('java.lang.AbstractMethodError', 'previousEndBoundary')

    def nextStartBoundary(self, offset):
        raise _exc('java.lang.AbstractMethodError', 'nextStartBoundary')

    def nextEndBoundary(self, offset):
        raise _exc('java.lang.AbstractMethodError', 'nextEndBoundary')


def _binary_search(values, key):
    low = 0
    high = len(values) - 1
    while low <= high:
        middle = (low + high) >> 1
        value = values[middle]
        if value < key:
            low = middle + 1
        elif value > key:
            high = middle - 1
        else:
            return middle
    return -(low + 1)


@java_class('android.text.SegmentFinder$PrescribedSegmentFinder')
class PrescribedSegmentFinder(SegmentFinder):
    def __init__(self, segments):
        PrescribedSegmentFinder._check_segments_valid(segments)
        self._segments = segments

    def previousStartBoundary(self, offset):
        return self._find_previous(offset, True)

    def previousEndBoundary(self, offset):
        return self._find_previous(offset, False)

    def nextStartBoundary(self, offset):
        return self._find_next(offset, True)

    def nextEndBoundary(self, offset):
        return self._find_next(offset, False)

    def _find_next(self, offset, is_start):
        segments = self._segments
        if offset < 0:
            return SegmentFinder.DONE
        if len(segments) < 1 or offset > segments[-1]:
            return SegmentFinder.DONE
        if offset < segments[0]:
            return segments[0] if is_start else segments[1]
        index = _binary_search(segments, offset)
        if index >= 0:
            if index + 1 < len(segments) and segments[index + 1] == offset:
                index += 1
            index += 1
        else:
            index = -(index + 1)
        if index >= len(segments):
            return SegmentFinder.DONE
        if is_start != (index % 2 == 0):
            return segments[index + 1] if index + 1 < len(segments) else SegmentFinder.DONE
        return segments[index]

    def _find_previous(self, offset, is_start):
        segments = self._segments
        if len(segments) < 1 or offset < segments[0]:
            return SegmentFinder.DONE
        if offset > segments[-1]:
            return segments[-2] if is_start else segments[-1]
        index = _binary_search(segments, offset)
        if index >= 0:
            if index > 0 and segments[index - 1] == offset:
                index -= 1
            index -= 1
        else:
            index = -(index + 1) - 1
        if index < 0:
            return SegmentFinder.DONE
        if is_start != (index % 2 == 0):
            return segments[index - 1] if index > 0 else SegmentFinder.DONE
        return segments[index]

    @staticmethod
    def _check_segments_valid(segments):
        if segments is None:
            raise _exc('java.lang.NullPointerException')
        if len(segments) % 2 != 0:
            raise _exc('java.lang.IllegalArgumentException', 'the length of segments must be even')
        last_segment_end = -2147483648
        for index in range(0, len(segments), 2):
            if segments[index] < last_segment_end:
                raise _exc('java.lang.IllegalArgumentException', "segments can't overlap")
            if segments[index] >= segments[index + 1]:
                raise _exc('java.lang.IllegalArgumentException', "the segment range can't be empty")
            last_segment_end = segments[index + 1]


SegmentFinder.PrescribedSegmentFinder = PrescribedSegmentFinder


def _int_array_string(values):
    return '[' + ', '.join(str(int(value)) for value in values) + ']'


@java_class('android.text.Highlights')
class Highlights(JavaObject):
    def __init__(self, highlights):
        self._highlights = highlights

    def getSize(self):
        return len(self._highlights)

    def _entry(self, index):
        if index < 0 or index >= len(self._highlights):
            raise _exc('java.lang.IndexOutOfBoundsException', 'Index %d out of bounds for length %d' % (index, len(self._highlights)))
        return self._highlights[index]

    def getPaint(self, index):
        return self._entry(index)[0]

    def getRanges(self, index):
        return self._entry(index)[1]


@java_class('android.text.Highlights$Builder')
class HighlightsBuilder(JavaObject):
    def __init__(self):
        self._highlights = []

    def addRange(self, paint, start, end):
        if start > end:
            raise _exc('java.lang.IllegalArgumentException', 'start must not be larger than end: %d, %d' % (start, end))
        if paint is None:
            raise _exc('java.lang.NullPointerException')
        self._highlights.append((paint, jvm.array_type('int')([start, end])))
        return self

    def addRanges(self, paint, *ranges):
        if len(ranges) == 1 and not isinstance(ranges[0], int):
            ranges = ranges[0]
        else:
            ranges = jvm.array_type('int')(list(ranges))
        if len(ranges) % 2 == 1:
            raise _exc('java.lang.IllegalArgumentException', 'Flatten ranges must have even numbered elements')
        for index in range(len(ranges) // 2):
            if ranges[index * 2] > ranges[index * 2 + 1]:
                raise _exc('java.lang.IllegalArgumentException', 'Reverse range found in the flatten range: ' + _int_array_string(ranges))
        if paint is None:
            raise _exc('java.lang.NullPointerException')
        self._highlights.append((paint, ranges))
        return self

    def build(self):
        return Highlights(list(self._highlights))


Highlights.Builder = HighlightsBuilder


_FRAMEWORK_AUTO_TEXT = {}


@java_class('android.text.AutoText')
class AutoText(JavaObject):
    def __init__(self):
        raise _exc('java.lang.IllegalAccessError', 'android.text.AutoText')

    @staticmethod
    def get(source, start, end, view):
        return _FRAMEWORK_AUTO_TEXT.get(compose(units(source)[start:end]))

    @staticmethod
    def getSize(view):
        return len(_FRAMEWORK_AUTO_TEXT)


_PACKAGE_MODULES = ('android_text_style', 'android_text_method', 'android_text_util', 'android_text_format', 'android_text_bidi', 'android_text_layout', 'android_text_static')


def _text_utils_write_to_parcel(text, parcel, flags):
    from onegram.emulation.android_os_parcel import write_char_sequence
    write_char_sequence(text, parcel, flags)


def _char_sequence_creator():
    from onegram.emulation.android_os import Parcelable

    class CharSequenceCreator(Parcelable.Creator):
        def createFromParcel(self, parcel):
            from onegram.emulation.android_os_parcel import read_char_sequence
            return read_char_sequence(parcel)

        def newArray(self, size):
            return jvm.array_type('java.lang.CharSequence')(int(size))
    return jvm.register(CharSequenceCreator, 'android.text.TextUtils$1')()


TextUtils.writeToParcel = staticmethod(_text_utils_write_to_parcel)
TextUtils.CHAR_SEQUENCE_CREATOR = _char_sequence_creator()


def __getattr__(name):
    import importlib
    if not name.startswith('_'):
        for module_name in _PACKAGE_MODULES:
            module = vars(importlib.import_module('onegram.emulation.' + module_name))
            if name in module:
                return module[name]
    raise AttributeError("module 'onegram.emulation.android_text' has no attribute %r" % (name,))
