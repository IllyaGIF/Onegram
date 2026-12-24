import ctypes
import unicodedata

from onegram import jcollections, jvm
from onegram.emulation import native_icu
from onegram.emulation.android_text import SpannableStringBuilder, TextUtils, length, to_string, units
from onegram.emulation.java_lang_core import Character
from onegram.jvm import JavaObject, java_class, java_interface

DIRECTIONALITY_UNDEFINED = -1
DIRECTIONALITY_LEFT_TO_RIGHT = 0
DIRECTIONALITY_RIGHT_TO_LEFT = 1
DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC = 2
DIRECTIONALITY_EUROPEAN_NUMBER = 3
DIRECTIONALITY_EUROPEAN_NUMBER_SEPARATOR = 4
DIRECTIONALITY_EUROPEAN_NUMBER_TERMINATOR = 5
DIRECTIONALITY_ARABIC_NUMBER = 6
DIRECTIONALITY_COMMON_NUMBER_SEPARATOR = 7
DIRECTIONALITY_NONSPACING_MARK = 8
DIRECTIONALITY_BOUNDARY_NEUTRAL = 9
DIRECTIONALITY_PARAGRAPH_SEPARATOR = 10
DIRECTIONALITY_SEGMENT_SEPARATOR = 11
DIRECTIONALITY_WHITESPACE = 12
DIRECTIONALITY_OTHER_NEUTRALS = 13
DIRECTIONALITY_LEFT_TO_RIGHT_EMBEDDING = 14
DIRECTIONALITY_LEFT_TO_RIGHT_OVERRIDE = 15
DIRECTIONALITY_RIGHT_TO_LEFT_EMBEDDING = 16
DIRECTIONALITY_RIGHT_TO_LEFT_OVERRIDE = 17
DIRECTIONALITY_POP_DIRECTIONAL_FORMAT = 18
DIRECTIONALITY_LEFT_TO_RIGHT_ISOLATE = 19
DIRECTIONALITY_RIGHT_TO_LEFT_ISOLATE = 20
DIRECTIONALITY_FIRST_STRONG_ISOLATE = 21
DIRECTIONALITY_POP_DIRECTIONAL_ISOLATE = 22

_ICU_TO_JAVA = (DIRECTIONALITY_LEFT_TO_RIGHT, DIRECTIONALITY_RIGHT_TO_LEFT, DIRECTIONALITY_EUROPEAN_NUMBER, DIRECTIONALITY_EUROPEAN_NUMBER_SEPARATOR,
                DIRECTIONALITY_EUROPEAN_NUMBER_TERMINATOR, DIRECTIONALITY_ARABIC_NUMBER, DIRECTIONALITY_COMMON_NUMBER_SEPARATOR,
                DIRECTIONALITY_PARAGRAPH_SEPARATOR, DIRECTIONALITY_SEGMENT_SEPARATOR, DIRECTIONALITY_WHITESPACE, DIRECTIONALITY_OTHER_NEUTRALS,
                DIRECTIONALITY_LEFT_TO_RIGHT_EMBEDDING, DIRECTIONALITY_LEFT_TO_RIGHT_OVERRIDE, DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC,
                DIRECTIONALITY_RIGHT_TO_LEFT_EMBEDDING, DIRECTIONALITY_RIGHT_TO_LEFT_OVERRIDE, DIRECTIONALITY_POP_DIRECTIONAL_FORMAT,
                DIRECTIONALITY_NONSPACING_MARK, DIRECTIONALITY_BOUNDARY_NEUTRAL, DIRECTIONALITY_FIRST_STRONG_ISOLATE,
                DIRECTIONALITY_LEFT_TO_RIGHT_ISOLATE, DIRECTIONALITY_RIGHT_TO_LEFT_ISOLATE, DIRECTIONALITY_POP_DIRECTIONAL_ISOLATE)

_EAST_ASIAN = {'N': 0, 'A': 1, 'H': 2, 'F': 3, 'Na': 4, 'W': 5}
_DIRECTION_CACHE = {}


def _icu_direction(code_point):
    return native_icu.function('u_charDirection', ctypes.c_int, ctypes.c_int32)(code_point)


def _icu_mirror(code_point):
    return native_icu.function('u_charMirror', ctypes.c_int32, ctypes.c_int32)(code_point)


def directionality(code_point):
    cached = _DIRECTION_CACHE.get(code_point)
    if cached is not None:
        return cached
    if Character.getType(code_point) == Character.UNASSIGNED:
        value = DIRECTIONALITY_UNDEFINED
    else:
        icu = _icu_direction(code_point)
        value = _ICU_TO_JAVA[icu] if 0 <= icu < len(_ICU_TO_JAVA) else DIRECTIONALITY_UNDEFINED
    if code_point < 0x10000:
        _DIRECTION_CACHE[code_point] = value
    return value


def _code(value):
    if isinstance(value, str):
        return ord(value)
    return int(value)


@java_class('android.text.AndroidCharacter')
class AndroidCharacter(JavaObject):
    EAST_ASIAN_WIDTH_NEUTRAL = 0
    EAST_ASIAN_WIDTH_AMBIGUOUS = 1
    EAST_ASIAN_WIDTH_HALF_WIDTH = 2
    EAST_ASIAN_WIDTH_FULL_WIDTH = 3
    EAST_ASIAN_WIDTH_NARROW = 4
    EAST_ASIAN_WIDTH_WIDE = 5

    @staticmethod
    def getDirectionalities(source, destination, count):
        if source is None or destination is None:
            raise jcollections._exc('java.lang.NullPointerException')
        if count < 0 or count > len(source) or count > len(destination):
            raise jcollections._exc('java.lang.ArrayIndexOutOfBoundsException')
        index = 0
        while index < count:
            code = _code(source[index])
            if 0xd800 <= code <= 0xdbff and index + 1 < count and 0xdc00 <= _code(source[index + 1]) <= 0xdfff:
                combined = 0x10000 + ((code - 0xd800) << 10) + (_code(source[index + 1]) - 0xdc00)
                value = _ICU_TO_JAVA[_icu_direction(combined)]
                destination[index] = value
                destination[index + 1] = value
                index += 2
                continue
            destination[index] = _ICU_TO_JAVA[_icu_direction(code)]
            index += 1

    @staticmethod
    def getEastAsianWidth(character):
        return _EAST_ASIAN.get(unicodedata.east_asian_width(chr(_code(character))), 0)

    @staticmethod
    def getEastAsianWidths(source, start, count, destination):
        if source is None or destination is None:
            raise jcollections._exc('java.lang.NullPointerException')
        if start < 0 or count < 0 or start + count > len(source) or count > len(destination):
            raise jcollections._exc('java.lang.ArrayIndexOutOfBoundsException')
        for index in range(count):
            code = _code(source[start + index])
            if 0xd800 <= code <= 0xdbff and index + 1 < count and 0xdc00 <= _code(source[start + index + 1]) <= 0xdfff:
                combined = 0x10000 + ((code - 0xd800) << 10) + (_code(source[start + index + 1]) - 0xdc00)
                destination[index] = _EAST_ASIAN.get(unicodedata.east_asian_width(chr(combined)), 0)
            elif 0xdc00 <= code <= 0xdfff and index > 0 and 0xd800 <= _code(source[start + index - 1]) <= 0xdbff:
                destination[index] = destination[index - 1]
            else:
                destination[index] = _EAST_ASIAN.get(unicodedata.east_asian_width(chr(code)), 0)

    @staticmethod
    def mirror(text, start, count):
        if text is None:
            raise jcollections._exc('java.lang.NullPointerException')
        if start < 0 or count < 0 or start + count > len(text):
            raise jcollections._exc('java.lang.ArrayIndexOutOfBoundsException')
        changed = False
        for index in range(start, start + count):
            code = _code(text[index])
            if unicodedata.mirrored(chr(code)):
                mirrored = _icu_mirror(code)
                if mirrored != code and mirrored < 0x10000:
                    text[index] = chr(mirrored) if isinstance(text[index], str) else mirrored
                    changed = True
        return changed

    @staticmethod
    def getMirror(character):
        code = _code(character)
        mirrored = _icu_mirror(code)
        return chr(mirrored if mirrored < 0x10000 else code)


_STATE_TRUE = 0
_STATE_FALSE = 1
_STATE_UNKNOWN = 2


def _is_rtl_code_point(code_point):
    value = directionality(code_point)
    if value == DIRECTIONALITY_LEFT_TO_RIGHT:
        return _STATE_FALSE
    if value in (DIRECTIONALITY_RIGHT_TO_LEFT, DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC):
        return _STATE_TRUE
    if value == DIRECTIONALITY_UNDEFINED:
        if (0x0590 <= code_point <= 0x08FF or 0xFB1D <= code_point <= 0xFDCF or 0xFDF0 <= code_point <= 0xFDFF or 0xFE70 <= code_point <= 0xFEFF
                or 0x10800 <= code_point <= 0x10FFF or 0x1E800 <= code_point <= 0x1EFFF):
            return _STATE_TRUE
        if (0x2065 <= code_point <= 0x2069 or 0xFFF0 <= code_point <= 0xFFF8 or 0xE0000 <= code_point <= 0xE0FFF or 0xFDD0 <= code_point <= 0xFDEF
                or (code_point & 0xFFFE) == 0xFFFE or 0x20A0 <= code_point <= 0x20CF or 0xD800 <= code_point <= 0xDFFF):
            return _STATE_UNKNOWN
        return _STATE_FALSE
    return _STATE_UNKNOWN


class _FirstStrong(object):
    def check_rtl(self, text, start, count):
        result = _STATE_UNKNOWN
        open_isolates = 0
        index = start
        end = start + count
        while index < end and result == _STATE_UNKNOWN:
            code = Character.codePointAt(text, index)
            if 0x2066 <= code <= 0x2068:
                open_isolates += 1
            elif code == 0x2069:
                if open_isolates > 0:
                    open_isolates -= 1
            elif open_isolates == 0:
                result = _is_rtl_code_point(code)
            index += Character.charCount(code)
        return result


class _AnyStrong(object):
    def __init__(self, look_for_rtl):
        self._look_for_rtl = look_for_rtl

    def check_rtl(self, text, start, count):
        have_unlooked_for = False
        open_isolates = 0
        index = start
        end = start + count
        while index < end:
            code = Character.codePointAt(text, index)
            if 0x2066 <= code <= 0x2068:
                open_isolates += 1
            elif code == 0x2069:
                if open_isolates > 0:
                    open_isolates -= 1
            elif open_isolates == 0:
                state = _is_rtl_code_point(code)
                if state == _STATE_TRUE:
                    if self._look_for_rtl:
                        return _STATE_TRUE
                    have_unlooked_for = True
                elif state == _STATE_FALSE:
                    if not self._look_for_rtl:
                        return _STATE_FALSE
                    have_unlooked_for = True
            index += Character.charCount(code)
        if have_unlooked_for:
            return _STATE_FALSE if self._look_for_rtl else _STATE_TRUE
        return _STATE_UNKNOWN


_FIRST_STRONG = _FirstStrong()
_ANY_STRONG_RTL = _AnyStrong(True)
_ANY_STRONG_LTR = _AnyStrong(False)


@java_interface('android.text.TextDirectionHeuristic')
class TextDirectionHeuristic(JavaObject):
    def isRtl(self, text, start, count):
        raise jcollections._exc('java.lang.AbstractMethodError', 'isRtl')


class _TextDirectionHeuristicImpl(TextDirectionHeuristic):
    def __init__(self, algorithm):
        self._algorithm = algorithm

    def _default_is_rtl(self):
        raise NotImplementedError

    def isRtl(self, text, start, count):
        data = units(text) if not isinstance(text, (list, jvm.JavaArray)) else ''.join(text)
        if text is None or start < 0 or count < 0 or len(data) - count < start:
            raise jcollections._exc('java.lang.IllegalArgumentException')
        if self._algorithm is None:
            return self._default_is_rtl()
        state = self._algorithm.check_rtl(data, start, count)
        if state == _STATE_TRUE:
            return True
        if state == _STATE_FALSE:
            return False
        return self._default_is_rtl()


@java_class('android.text.TextDirectionHeuristics$TextDirectionHeuristicInternal')
class _TextDirectionHeuristicInternal(_TextDirectionHeuristicImpl):
    def __init__(self, algorithm, default_is_rtl):
        _TextDirectionHeuristicImpl.__init__(self, algorithm)
        self._default = default_is_rtl

    def _default_is_rtl(self):
        return self._default


@java_class('android.text.TextDirectionHeuristics$TextDirectionHeuristicLocale')
class _TextDirectionHeuristicLocale(_TextDirectionHeuristicImpl):
    def __init__(self):
        _TextDirectionHeuristicImpl.__init__(self, None)

    def _default_is_rtl(self):
        from onegram.emulation import java_locale
        return TextUtils.getLayoutDirectionFromLocale(java_locale.Locale.getDefault()) == 1


@java_class('android.text.TextDirectionHeuristics')
class TextDirectionHeuristics(JavaObject):
    LTR = _TextDirectionHeuristicInternal(None, False)
    RTL = _TextDirectionHeuristicInternal(None, True)
    FIRSTSTRONG_LTR = _TextDirectionHeuristicInternal(_FIRST_STRONG, False)
    FIRSTSTRONG_RTL = _TextDirectionHeuristicInternal(_FIRST_STRONG, True)
    ANYRTL_LTR = _TextDirectionHeuristicInternal(_ANY_STRONG_RTL, False)
    LOCALE = _TextDirectionHeuristicLocale()


@java_interface('androidx.core.text.TextDirectionHeuristicCompat')
class TextDirectionHeuristicCompat(JavaObject):
    def isRtl(self, text, start, count):
        raise jcollections._exc('java.lang.AbstractMethodError', 'isRtl')


@java_class('androidx.core.text.TextDirectionHeuristicsCompat$TextDirectionHeuristicInternal')
class _CompatHeuristic(_TextDirectionHeuristicInternal, TextDirectionHeuristicCompat):
    pass


@java_class('androidx.core.text.TextDirectionHeuristicsCompat$TextDirectionHeuristicLocale')
class _CompatLocaleHeuristic(_TextDirectionHeuristicLocale, TextDirectionHeuristicCompat):
    pass


@java_class('androidx.core.text.TextDirectionHeuristicsCompat')
class TextDirectionHeuristicsCompat(JavaObject):
    LTR = _CompatHeuristic(None, False)
    RTL = _CompatHeuristic(None, True)
    FIRSTSTRONG_LTR = _CompatHeuristic(_FIRST_STRONG, False)
    FIRSTSTRONG_RTL = _CompatHeuristic(_FIRST_STRONG, True)
    ANYRTL_LTR = _CompatHeuristic(_ANY_STRONG_RTL, False)
    LOCALE = _CompatLocaleHeuristic()


_DIR_LTR = -1
_DIR_UNKNOWN = 0
_DIR_RTL = 1
_LRE = chr(0x202A)
_RLE = chr(0x202B)
_PDF = chr(0x202C)
_LRM = chr(0x200E)
_RLM = chr(0x200F)
_FLAG_STEREO_RESET = 2
_DEFAULT_FLAGS = _FLAG_STEREO_RESET


@java_class('android.text.BidiFormatter$DirectionalityEstimator')
class DirectionalityEstimator(JavaObject):
    def __init__(self, text, is_html):
        self._text = units(text)
        self._is_html = bool(is_html)
        self._length = len(self._text)
        self._index = 0
        self._last = ''

    @staticmethod
    def getDirectionality(code_point):
        return directionality(code_point)

    def get_entry_dir(self):
        self._index = 0
        level = 0
        level_dir = _DIR_UNKNOWN
        first_non_empty = 0
        while self._index < self._length and first_non_empty == 0:
            kind = self._forward()
            if kind in (DIRECTIONALITY_LEFT_TO_RIGHT_EMBEDDING, DIRECTIONALITY_LEFT_TO_RIGHT_OVERRIDE):
                level += 1
                level_dir = _DIR_LTR
            elif kind in (DIRECTIONALITY_RIGHT_TO_LEFT_EMBEDDING, DIRECTIONALITY_RIGHT_TO_LEFT_OVERRIDE):
                level += 1
                level_dir = _DIR_RTL
            elif kind == DIRECTIONALITY_POP_DIRECTIONAL_FORMAT:
                level -= 1
                level_dir = _DIR_UNKNOWN
            elif kind == DIRECTIONALITY_BOUNDARY_NEUTRAL:
                pass
            elif kind == DIRECTIONALITY_LEFT_TO_RIGHT:
                if level == 0:
                    return _DIR_LTR
                first_non_empty = level
            elif kind in (DIRECTIONALITY_RIGHT_TO_LEFT, DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC):
                if level == 0:
                    return _DIR_RTL
                first_non_empty = level
            else:
                first_non_empty = level
        if first_non_empty == 0:
            return _DIR_UNKNOWN
        if level_dir != _DIR_UNKNOWN:
            return level_dir
        while self._index > 0:
            kind = self._backward()
            if kind in (DIRECTIONALITY_LEFT_TO_RIGHT_EMBEDDING, DIRECTIONALITY_LEFT_TO_RIGHT_OVERRIDE):
                if first_non_empty == level:
                    return _DIR_LTR
                level -= 1
            elif kind in (DIRECTIONALITY_RIGHT_TO_LEFT_EMBEDDING, DIRECTIONALITY_RIGHT_TO_LEFT_OVERRIDE):
                if first_non_empty == level:
                    return _DIR_RTL
                level -= 1
            elif kind == DIRECTIONALITY_POP_DIRECTIONAL_FORMAT:
                level += 1
        return _DIR_UNKNOWN

    def get_exit_dir(self):
        self._index = self._length
        level = 0
        last_non_empty = 0
        while self._index > 0:
            kind = self._backward()
            if kind == DIRECTIONALITY_LEFT_TO_RIGHT:
                if level == 0:
                    return _DIR_LTR
                if last_non_empty == 0:
                    last_non_empty = level
            elif kind in (DIRECTIONALITY_LEFT_TO_RIGHT_EMBEDDING, DIRECTIONALITY_LEFT_TO_RIGHT_OVERRIDE):
                if last_non_empty == level:
                    return _DIR_LTR
                level -= 1
            elif kind in (DIRECTIONALITY_RIGHT_TO_LEFT, DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC):
                if level == 0:
                    return _DIR_RTL
                if last_non_empty == 0:
                    last_non_empty = level
            elif kind in (DIRECTIONALITY_RIGHT_TO_LEFT_EMBEDDING, DIRECTIONALITY_RIGHT_TO_LEFT_OVERRIDE):
                if last_non_empty == level:
                    return _DIR_RTL
                level -= 1
            elif kind == DIRECTIONALITY_POP_DIRECTIONAL_FORMAT:
                level += 1
            elif kind == DIRECTIONALITY_BOUNDARY_NEUTRAL:
                pass
            elif last_non_empty == 0:
                last_non_empty = level
        return _DIR_UNKNOWN

    def _forward(self):
        self._last = self._text[self._index]
        if Character.isHighSurrogate(self._last):
            code = Character.codePointAt(self._text, self._index)
            self._index += Character.charCount(code)
            return directionality(code)
        self._index += 1
        kind = directionality(ord(self._last))
        if self._is_html:
            if self._last == '<':
                kind = self._skip_tag_forward()
            elif self._last == '&':
                kind = self._skip_entity_forward()
        return kind

    def _backward(self):
        self._last = self._text[self._index - 1]
        if Character.isLowSurrogate(self._last):
            code = Character.codePointBefore(self._text, self._index)
            self._index -= Character.charCount(code)
            return directionality(code)
        self._index -= 1
        kind = directionality(ord(self._last))
        if self._is_html:
            if self._last == '>':
                kind = self._skip_tag_backward()
            elif self._last == ';':
                kind = self._skip_entity_backward()
        return kind

    def _skip_tag_forward(self):
        initial = self._index
        while self._index < self._length:
            self._last = self._text[self._index]
            self._index += 1
            if self._last == '>':
                return DIRECTIONALITY_WHITESPACE
            if self._last in ('"', "'"):
                quote = self._last
                while self._index < self._length:
                    self._last = self._text[self._index]
                    self._index += 1
                    if self._last == quote:
                        break
        self._index = initial
        self._last = '<'
        return DIRECTIONALITY_OTHER_NEUTRALS

    def _skip_tag_backward(self):
        initial = self._index
        while self._index > 0:
            self._index -= 1
            self._last = self._text[self._index]
            if self._last == '<':
                return DIRECTIONALITY_WHITESPACE
            if self._last == '>':
                break
            if self._last in ('"', "'"):
                quote = self._last
                while self._index > 0:
                    self._index -= 1
                    self._last = self._text[self._index]
                    if self._last == quote:
                        break
        self._index = initial
        self._last = '>'
        return DIRECTIONALITY_OTHER_NEUTRALS

    def _skip_entity_forward(self):
        while self._index < self._length:
            self._last = self._text[self._index]
            self._index += 1
            if self._last == ';':
                break
        return DIRECTIONALITY_WHITESPACE

    def _skip_entity_backward(self):
        initial = self._index
        while self._index > 0:
            self._index -= 1
            self._last = self._text[self._index]
            if self._last == '&':
                return DIRECTIONALITY_WHITESPACE
            if self._last == ';':
                break
        self._index = initial
        self._last = ';'
        return DIRECTIONALITY_OTHER_NEUTRALS


def _is_rtl_locale(locale):
    return TextUtils.getLayoutDirectionFromLocale(locale) == 1


def _default_locale():
    from onegram.emulation import java_locale
    return java_locale.Locale.getDefault()


class _BidiFormatterBase(JavaObject):
    _HEURISTICS = TextDirectionHeuristics

    def __init__(self, is_rtl_context, flags, heuristic):
        self._is_rtl_context = is_rtl_context
        self._flags = flags
        self._default_heuristic = heuristic

    @classmethod
    def _default_instance(cls, is_rtl_context):
        return cls._DEFAULT_RTL if is_rtl_context else cls._DEFAULT_LTR

    def isRtlContext(self):
        return self._is_rtl_context

    def getStereoReset(self):
        return (self._flags & _FLAG_STEREO_RESET) != 0

    def _mark_after(self, text, heuristic):
        is_rtl = heuristic.isRtl(text, 0, length(text))
        exit_dir = DirectionalityEstimator(text, False).get_exit_dir()
        if not self._is_rtl_context and (is_rtl or exit_dir == _DIR_RTL):
            return _LRM
        if self._is_rtl_context and (not is_rtl or exit_dir == _DIR_LTR):
            return _RLM
        return ''

    def _mark_before(self, text, heuristic):
        is_rtl = heuristic.isRtl(text, 0, length(text))
        entry_dir = DirectionalityEstimator(text, False).get_entry_dir()
        if not self._is_rtl_context and (is_rtl or entry_dir == _DIR_RTL):
            return _LRM
        if self._is_rtl_context and (not is_rtl or entry_dir == _DIR_LTR):
            return _RLM
        return ''

    def markAfter(self, text, heuristic):
        return self._mark_after(text, heuristic)

    def markBefore(self, text, heuristic):
        return self._mark_before(text, heuristic)

    def isRtl(self, text):
        return self._default_heuristic.isRtl(text, 0, length(text))

    def _wrap(self, text, heuristic, isolate):
        is_rtl = heuristic.isRtl(text, 0, length(text))
        result = SpannableStringBuilder()
        if self.getStereoReset() and isolate:
            result.append(self._mark_before(text, self._HEURISTICS.RTL if is_rtl else self._HEURISTICS.LTR))
        if is_rtl != self._is_rtl_context:
            result.append(_RLE if is_rtl else _LRE)
            result.append(text)
            result.append(_PDF)
        else:
            result.append(text)
        if isolate:
            result.append(self._mark_after(text, self._HEURISTICS.RTL if is_rtl else self._HEURISTICS.LTR))
        return result

    def unicodeWrap(self, text, *arguments):
        if text is None:
            return None
        heuristic = self._default_heuristic
        isolate = True
        if len(arguments) == 2:
            heuristic, isolate = arguments[0], bool(arguments[1])
        elif len(arguments) == 1:
            if isinstance(arguments[0], bool):
                isolate = arguments[0]
            else:
                heuristic = arguments[0]
        wrapped = self._wrap(text, heuristic, isolate)
        if isinstance(text, str):
            return to_string(wrapped)
        return wrapped


def _get_instance(formatter, arguments):
    if not arguments:
        return formatter._default_instance(_is_rtl_locale(_default_locale()))
    if isinstance(arguments[0], bool):
        return formatter._default_instance(arguments[0])
    return formatter._default_instance(_is_rtl_locale(arguments[0]))


class _BidiFormatterBuilderBase(JavaObject):
    _FORMATTER = None

    def __init__(self, *arguments):
        if not arguments:
            context = _is_rtl_locale(_default_locale())
        elif isinstance(arguments[0], bool):
            context = arguments[0]
        else:
            context = _is_rtl_locale(arguments[0])
        self._is_rtl_context = context
        self._heuristic = self._FORMATTER._HEURISTICS.FIRSTSTRONG_LTR
        self._flags = _DEFAULT_FLAGS

    def stereoReset(self, stereo_reset):
        if stereo_reset:
            self._flags |= _FLAG_STEREO_RESET
        else:
            self._flags &= ~_FLAG_STEREO_RESET
        return self

    def setTextDirectionHeuristic(self, heuristic):
        self._heuristic = heuristic
        return self

    def build(self):
        formatter = self._FORMATTER
        if self._flags == _DEFAULT_FLAGS and self._heuristic is formatter._HEURISTICS.FIRSTSTRONG_LTR:
            return formatter._default_instance(self._is_rtl_context)
        return formatter(self._is_rtl_context, self._flags, self._heuristic)


@java_class('android.text.BidiFormatter')
class BidiFormatter(_BidiFormatterBase):
    _HEURISTICS = TextDirectionHeuristics
    DirectionalityEstimator = DirectionalityEstimator

    @staticmethod
    def getInstance(*arguments):
        return _get_instance(BidiFormatter, arguments)


@java_class('android.text.BidiFormatter$Builder')
class BidiFormatterBuilder(_BidiFormatterBuilderBase):
    _FORMATTER = BidiFormatter


BidiFormatter.Builder = BidiFormatterBuilder
BidiFormatter._DEFAULT_LTR = BidiFormatter(False, _DEFAULT_FLAGS, TextDirectionHeuristics.FIRSTSTRONG_LTR)
BidiFormatter._DEFAULT_RTL = BidiFormatter(True, _DEFAULT_FLAGS, TextDirectionHeuristics.FIRSTSTRONG_LTR)


@java_class('androidx.core.text.BidiFormatter')
class BidiFormatterCompat(_BidiFormatterBase):
    _HEURISTICS = TextDirectionHeuristicsCompat

    @staticmethod
    def getInstance(*arguments):
        return _get_instance(BidiFormatterCompat, arguments)


@java_class('androidx.core.text.BidiFormatter$Builder')
class BidiFormatterCompatBuilder(_BidiFormatterBuilderBase):
    _FORMATTER = BidiFormatterCompat


BidiFormatterCompat.Builder = BidiFormatterCompatBuilder
BidiFormatterCompat._DEFAULT_LTR = BidiFormatterCompat(False, _DEFAULT_FLAGS, TextDirectionHeuristicsCompat.FIRSTSTRONG_LTR)
BidiFormatterCompat._DEFAULT_RTL = BidiFormatterCompat(True, _DEFAULT_FLAGS, TextDirectionHeuristicsCompat.FIRSTSTRONG_LTR)

