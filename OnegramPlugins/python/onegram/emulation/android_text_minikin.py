import ctypes
import math

from onegram import jcollections
from onegram.emulation import native_icu
from onegram.emulation.java_lang_core import compose, float32
from onegram.jvm import JavaObject, java_class

_CHAR_TAB = '\t'
_CHAR_NBSP = chr(0xa0)
_CHAR_SOFT_HYPHEN = 0xad
_CHAR_ZWJ = 0x200d
_NOWHERE = 0xffffffff
_TAB_BIT = 1 << 29
_SCORE_INFTY = 3.4028234663852886e38
_SCORE_OVERFULL = 1e12
_SCORE_DESPERATE = 1e10
_SCORE_FALLBACK = 1e6
_LAST_LINE_PENALTY_MULTIPLIER = 4.0
_LINE_PENALTY_MULTIPLIER = 2.0
_SHRINK_PENALTY_MULTIPLIER = 4.0
_SHRINKABILITY = 1.0 / 3.0
_LINE_BREAKING_HYPHENS = frozenset((0x002D, 0x058A, 0x05BE, 0x1400, 0x2010, 0x2013, 0x2027, 0x2E17, 0x2E40))
_UCHAR_EMOJI = 57
_UCHAR_EMOJI_MODIFIER = 59
_UCHAR_EMOJI_MODIFIER_BASE = 60


def _font_metrics_int():
    from onegram.emulation.android_graphics_paint import FontMetricsInt
    return FontMetricsInt()


def _new_rect():
    from onegram.emulation.android_graphics_rect import Rect
    return Rect()


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _check_argument(condition, message):
    if not condition:
        raise _exc('java.lang.IllegalArgumentException', message)


def _has_property(code_point, prop):
    return bool(native_icu.function('u_hasBinaryProperty', ctypes.c_int8, ctypes.c_int32, ctypes.c_int)(code_point, prop))


def is_line_end_space(unit):
    code = ord(unit)
    return (unit == '\n' or unit == ' ' or code == 0x1680 or (0x2000 <= code <= 0x200A and code != 0x2007) or code == 0x205F
            or code == 0x3000)


def _is_word_space(unit):
    return unit == ' ' or unit == _CHAR_NBSP


def _units_of(text):
    if isinstance(text, str):
        return text
    return ''.join(item if isinstance(item, str) else chr(int(item) & 0xffff) for item in text)


def _code_point_before(text, offset):
    code = ord(text[offset - 1])
    if 0xdc00 <= code <= 0xdfff and offset >= 2:
        high = ord(text[offset - 2])
        if 0xd800 <= high <= 0xdbff:
            return 0x10000 + ((high - 0xd800) << 10) + (code - 0xdc00), offset - 2
    return code, offset - 1


def _code_point_at(text, offset):
    code = ord(text[offset])
    if 0xd800 <= code <= 0xdbff and offset + 1 < len(text):
        low = ord(text[offset + 1])
        if 0xdc00 <= low <= 0xdfff:
            return 0x10000 + ((code - 0xd800) << 10) + (low - 0xdc00)
    return code


@java_class('android.graphics.text.LineBreakConfig')
class LineBreakConfig(JavaObject):
    LINE_BREAK_STYLE_NONE = 0
    LINE_BREAK_STYLE_LOOSE = 1
    LINE_BREAK_STYLE_NORMAL = 2
    LINE_BREAK_STYLE_STRICT = 3
    LINE_BREAK_WORD_STYLE_NONE = 0
    LINE_BREAK_WORD_STYLE_PHRASE = 1
    NONE = None

    def __init__(self, line_break_style, line_break_word_style, auto_phrase_breaking=False):
        self._style = int(line_break_style)
        self._word_style = int(line_break_word_style)
        self._auto_phrase_breaking = bool(auto_phrase_breaking)

    @staticmethod
    def getLineBreakConfig(line_break_style, line_break_word_style, *auto_phrase_breaking):
        return LineBreakConfig(line_break_style, line_break_word_style, bool(auto_phrase_breaking[0]) if auto_phrase_breaking else False)

    def getLineBreakStyle(self):
        return self._style

    def getLineBreakWordStyle(self):
        return self._word_style

    def getAutoPhraseBreaking(self):
        return self._auto_phrase_breaking

    def equals(self, other):
        if other is self:
            return True
        if not isinstance(other, LineBreakConfig):
            return False
        return self._style == other._style and self._word_style == other._word_style and self._auto_phrase_breaking == other._auto_phrase_breaking

    def hashCode(self):
        value = 1
        for item in (self._style, self._word_style):
            value = jcollections._int32(31 * value + item)
        return value

    def toString(self):
        return 'LineBreakConfig{mLineBreakStyle=%d, mLineBreakWordStyle=%d, mAutoPhraseBreaking=%s}' % (
            self._style, self._word_style, 'true' if self._auto_phrase_breaking else 'false')


@java_class('android.graphics.text.LineBreakConfig$Builder')
class LineBreakConfigBuilder(JavaObject):
    def __init__(self):
        self._style = LineBreakConfig.LINE_BREAK_STYLE_NONE
        self._word_style = LineBreakConfig.LINE_BREAK_WORD_STYLE_NONE
        self._auto_phrase_breaking = False

    def setLineBreakStyle(self, style):
        self._style = int(style)
        return self

    def setLineBreakWordStyle(self, style):
        self._word_style = int(style)
        return self

    def setAutoPhraseBreaking(self, value):
        self._auto_phrase_breaking = bool(value)
        return self

    def build(self):
        return LineBreakConfig(self._style, self._word_style, self._auto_phrase_breaking)


LineBreakConfig.Builder = LineBreakConfigBuilder
LineBreakConfig.NONE = LineBreakConfigBuilder().build()


def _effective_tag(locale, style, word_style):
    from onegram.emulation import java_locale
    base = 'und' if locale is None else locale.toLanguageTag()
    keywords = []
    if style == LineBreakConfig.LINE_BREAK_STYLE_LOOSE:
        keywords.append('lb-loose')
    elif style == LineBreakConfig.LINE_BREAK_STYLE_NORMAL:
        keywords.append('lb-normal')
    elif style == LineBreakConfig.LINE_BREAK_STYLE_STRICT:
        keywords.append('lb-strict')
    language = '' if locale is None else locale.getLanguage()
    if word_style == LineBreakConfig.LINE_BREAK_WORD_STYLE_PHRASE and language in ('ja', 'ko'):
        keywords.append('lw-phrase')
    if not keywords:
        return java_locale.Locale.forLanguageTag(base)
    return java_locale.Locale.forLanguageTag(base + '-u-' + '-'.join(keywords))


class WordBreaker(object):
    def __init__(self):
        self._text = ''
        self._iterators = {}
        self._iterator = None
        self._last = 0
        self._current = 0
        self._scan_offset = 0
        self._in_email_or_url = False

    def set_text(self, text):
        self._text = text
        self._iterators = {}
        self._iterator = None
        self._last = 0
        self._current = 0
        self._scan_offset = 0
        self._in_email_or_url = False

    def following_with_locale(self, locale, style, word_style, offset):
        from onegram.emulation.java_text_icu import BreakIterator
        key = (None if locale is None else locale.toLanguageTag(), style, word_style)
        iterator = self._iterators.get(key)
        if iterator is None:
            iterator = BreakIterator.getLineInstance(_effective_tag(locale, style, word_style))
            iterator.setText(compose(self._text))
            self._iterators[key] = iterator
        self._iterator = iterator
        self._last = offset
        self._current = offset
        return self.next()

    def _is_valid_break(self, position):
        if position == -1 or position == len(self._text):
            return True
        code, previous_offset = _code_point_before(self._text, position)
        if code in _LINE_BREAKING_HYPHENS or code == _CHAR_SOFT_HYPHEN:
            return False
        if code == 0x1039:
            return False
        following = _code_point_at(self._text, position)
        if code == _CHAR_ZWJ and _has_property(following, _UCHAR_EMOJI):
            return False
        if _has_property(following, _UCHAR_EMOJI_MODIFIER):
            if code == 0xFE0F and previous_offset > 0:
                code, previous_offset = _code_point_before(self._text, previous_offset)
            if _has_property(code, _UCHAR_EMOJI_MODIFIER_BASE):
                return False
        return True

    def _iterator_next(self):
        if self._current >= len(self._text):
            return len(self._text)
        result = self._iterator.following(self._current)
        while not self._is_valid_break(result):
            result = self._iterator.next()
        return len(self._text) if result == -1 else result

    def _detect_email_or_url(self):
        if self._last >= self._scan_offset:
            state = 0
            index = self._last
            text = self._text
            while index < len(text):
                code = ord(text[index])
                if not (0x20 < code <= 0x7E):
                    break
                if state == 0 and code == 0x40:
                    state = 1
                elif state == 0 and code == 0x3A:
                    state = 2
                elif state in (2, 3):
                    state = state + 1 if code == 0x2F else 0
                index += 1
            if state == 1 or state == 4:
                if index < len(text) and not self._iterator.isBoundary(index):
                    index = self._iterator.following(index)
                    if index == -1:
                        index = len(text)
                self._in_email_or_url = True
            else:
                self._in_email_or_url = False
            self._scan_offset = index

    def _find_next_break_in_email_or_url(self):
        text = self._text
        last_char = text[self._last]
        index = self._last + 1
        while index < self._scan_offset:
            if last_char in (':', '=', '&'):
                break
            if last_char == '/' and index >= self._last + 2 and text[index - 2] == '/':
                break
            this_char = text[index]
            if last_char != '-':
                if this_char in ('~', '.', ',', '-', '_', '?', '#', '%', '=', '&'):
                    break
                if this_char == '/' and last_char != '/' and not (index + 1 < self._scan_offset and text[index + 1] == '/'):
                    break
            last_char = this_char
            index += 1
        return index

    def next(self):
        self._last = self._current
        if self._current < len(self._text):
            self._detect_email_or_url()
        else:
            self._in_email_or_url = False
        if self._in_email_or_url:
            self._current = self._find_next_break_in_email_or_url()
        else:
            self._current = self._iterator_next()
        return self._current

    def break_badness(self):
        return 1 if self._in_email_or_url and self._current < self._scan_offset else 0


class _StyleRun(object):
    def __init__(self, start, end, paint, config, is_rtl):
        self.start = start
        self.end = end
        self.paint = paint
        self.config = config
        self.is_rtl = is_rtl
        self.locale = paint.getTextLocale()

    def can_break(self):
        return True

    def can_hyphenate(self):
        return True

    def line_break_style(self):
        return LineBreakConfig.LINE_BREAK_STYLE_NONE if self.config is None else self.config.getLineBreakStyle()

    def line_break_word_style(self):
        return LineBreakConfig.LINE_BREAK_WORD_STYLE_NONE if self.config is None else self.config.getLineBreakWordStyle()

    def measure(self, text, widths):
        values = [0.0] * (self.end - self.start)
        self.paint.getTextRunAdvances(text, self.start, self.end - self.start, 0, len(text), self.is_rtl, values, 0)
        widths[self.start:self.end] = [float32(value) for value in values]

    def extent(self, text, start, end):
        metrics = _font_metrics_int()
        self.paint.getFontMetricsInt(text, start, end - start, 0, len(text), self.is_rtl, metrics)
        return metrics.ascent, metrics.descent

    def bounds(self, text, start, end, widths):
        rect = _new_rect()
        self.paint.getTextBounds(text, start, end, rect)
        return rect.left, rect.top, rect.right, rect.bottom


class _ReplacementRun(object):
    def __init__(self, start, end, paint, width):
        self.start = start
        self.end = end
        self.paint = paint
        self.width = float32(width)
        self.is_rtl = False
        self.locale = paint.getTextLocale()
        self.config = None

    def can_break(self):
        return False

    def can_hyphenate(self):
        return False

    def line_break_style(self):
        return LineBreakConfig.LINE_BREAK_STYLE_NONE

    def line_break_word_style(self):
        return LineBreakConfig.LINE_BREAK_WORD_STYLE_NONE

    def measure(self, text, widths):
        widths[self.start] = self.width
        for index in range(self.start + 1, self.end):
            widths[index] = 0.0

    def extent(self, text, start, end):
        return 0, 0

    def bounds(self, text, start, end, widths):
        return 0, 0, float_sum(widths[start:end]), 0


@java_class('android.graphics.text.MeasuredText')
class MeasuredText(JavaObject):
    def __init__(self, chars, units, runs, widths, compute_hyphenation, compute_layout, compute_bounds, top, bottom):
        self._chars = chars
        self._units = units
        self._runs = runs
        self._widths = widths
        self._compute_hyphenation = compute_hyphenation
        self._compute_layout = compute_layout
        self._compute_bounds = compute_bounds
        self._top = top
        self._bottom = bottom

    def getChars(self):
        return self._chars

    def _check_range(self, start, end):
        size = len(self._units)
        _check_argument(0 <= start <= size, 'start(%d) must be 0 <= start <= %d' % (start, size))
        _check_argument(0 <= end <= size, 'end(%d) must be 0 <= end <= %d' % (end, size))
        _check_argument(start <= end, 'start(%d) is larger than end(%d)' % (start, end))

    def getWidth(self, start, end):
        self._check_range(start, end)
        return float_sum(self._widths[start:end])

    def getMemoryUsage(self):
        return 8 * len(self._widths) + 64 * len(self._runs)

    def getBounds(self, start, end, rect):
        self._check_range(start, end)
        if rect is None:
            raise _exc('java.lang.NullPointerException')
        left = top = right = bottom = 0.0
        empty = True
        advance = 0.0
        for run in self._runs:
            if run.end <= start or run.start >= end:
                if run.end <= start:
                    continue
                break
            begin = max(start, run.start)
            finish = min(end, run.end)
            run_left, run_top, run_right, run_bottom = run.bounds(self._units, begin, finish, self._widths)
            run_left += advance
            run_right += advance
            if empty:
                left, top, right, bottom = run_left, run_top, run_right, run_bottom
                empty = False
            else:
                left, top, right, bottom = min(left, run_left), min(top, run_top), max(right, run_right), max(bottom, run_bottom)
            advance += float_sum(self._widths[begin:finish])
        rect.set(int(math.floor(left)), int(math.floor(top)), int(math.ceil(right)), int(math.ceil(bottom)))

    def _extent(self, start, end):
        ascent = 0
        descent = 0
        for run in self._runs:
            if run.end <= start or run.start >= end:
                continue
            run_ascent, run_descent = run.extent(self._units, max(start, run.start), min(end, run.end))
            ascent = min(ascent, run_ascent)
            descent = max(descent, run_descent)
        return ascent, descent

    def getFontMetricsInt(self, start, end, metrics):
        self._check_range(start, end)
        if metrics is None:
            raise _exc('java.lang.NullPointerException')
        ascent, descent = self._extent(start, end)
        metrics.ascent = ascent
        metrics.descent = descent
        metrics.top = min(ascent, self._top)
        metrics.bottom = max(descent, self._bottom)

    def getCharWidthAt(self, offset):
        _check_argument(0 <= offset < len(self._units), 'offset(%d) is larger than text length %d' % (offset, len(self._units)))
        return self._widths[offset]

    def getNativePtr(self):
        return id(self)


@java_class('android.graphics.text.MeasuredText$Builder')
class MeasuredTextBuilder(JavaObject):
    HYPHENATION_MODE_NONE = 0
    HYPHENATION_MODE_NORMAL = 1
    HYPHENATION_MODE_FAST = 2

    def __init__(self, text):
        if text is None:
            raise _exc('java.lang.NullPointerException')
        self._hint = None
        self._compute_hyphenation = False
        self._compute_layout = True
        self._compute_bounds = True
        if isinstance(text, MeasuredText):
            if not text._compute_layout:
                raise _exc('java.lang.IllegalArgumentException', 'The input MeasuredText must not be created with setComputeLayout(false).')
            self._text = text._chars
            self._compute_hyphenation = text._compute_hyphenation
            self._compute_layout = text._compute_layout
            self._hint = text
        else:
            self._text = text
        self._units = _units_of(self._text)
        self._runs = []
        self._current_offset = 0
        self._top = 0
        self._bottom = 0
        self._built = False

    def appendStyleRun(self, paint, *arguments):
        if len(arguments) == 3:
            config, size, is_rtl = arguments
        else:
            config, (size, is_rtl) = None, arguments
        if paint is None:
            raise _exc('java.lang.NullPointerException')
        size = int(size)
        _check_argument(size > 0, 'length can not be negative')
        end = self._current_offset + size
        _check_argument(end <= len(self._units), 'Style exceeds the text length')
        paint_copy = type(paint)(paint)
        self._runs.append(_StyleRun(self._current_offset, end, paint_copy, config, bool(is_rtl)))
        self._current_offset = end
        metrics = _font_metrics_int()
        paint.getFontMetricsInt(metrics)
        self._top = min(self._top, metrics.top)
        self._bottom = max(self._bottom, metrics.bottom)
        return self

    def appendReplacementRun(self, paint, size, width):
        size = int(size)
        _check_argument(size > 0, 'length can not be negative')
        end = self._current_offset + size
        _check_argument(end <= len(self._units), 'Replacement exceeds the text length')
        self._runs.append(_ReplacementRun(self._current_offset, end, type(paint)(paint), width))
        self._current_offset = end
        return self

    def setComputeHyphenation(self, mode):
        if isinstance(mode, bool):
            mode = MeasuredTextBuilder.HYPHENATION_MODE_NORMAL if mode else MeasuredTextBuilder.HYPHENATION_MODE_NONE
        if mode in (MeasuredTextBuilder.HYPHENATION_MODE_NORMAL, MeasuredTextBuilder.HYPHENATION_MODE_FAST):
            self._compute_hyphenation = True
        else:
            self._compute_hyphenation = False
        return self

    def setComputeLayout(self, compute_layout):
        self._compute_layout = bool(compute_layout)
        return self

    def setComputeBounds(self, compute_bounds):
        self._compute_bounds = bool(compute_bounds)
        return self

    def build(self):
        if self._built:
            raise _exc('java.lang.IllegalStateException', 'Builder can not be reused.')
        if self._current_offset != len(self._units):
            raise _exc('java.lang.IllegalStateException', 'Style info has not been provided for all text.')
        if self._hint is not None and self._hint._compute_hyphenation != self._compute_hyphenation:
            raise _exc('java.lang.IllegalArgumentException', 'The hyphenation configuration is different from given hint MeasuredText')
        self._built = True
        widths = [0.0] * len(self._units)
        for run in self._runs:
            run.measure(self._units, widths)
        return MeasuredText(self._text, self._units, self._runs, widths, self._compute_hyphenation, self._compute_layout, self._compute_bounds,
                            self._top, self._bottom)


MeasuredText.Builder = MeasuredTextBuilder


class _LineWidth(object):
    def __init__(self, first_width, first_line_count, rest_width, indents, offset):
        self._first_width = first_width
        self._first_line_count = first_line_count
        self._rest_width = rest_width
        self._indents = indents
        self._offset = offset

    def _indent(self, line):
        if not self._indents:
            return 0.0
        index = line + self._offset
        if index < len(self._indents):
            return self._indents[index]
        return self._indents[-1]

    def get_at(self, line):
        width = self._first_width if line < self._first_line_count else self._rest_width
        return max(0.0, width - self._indent(line))

    def get_min(self):
        minimum = min(self._first_width, self._rest_width)
        for indent in self._indents:
            minimum = min(minimum, self._rest_width - indent)
        return max(0.0, minimum)


class _TabStops(object):
    def __init__(self, stops, tab_width):
        self._stops = list(stops) if stops is not None else []
        self._tab_width = tab_width

    def next_tab(self, width_so_far):
        for stop in self._stops:
            if stop > width_so_far:
                return stop
        return math.floor(width_so_far / self._tab_width + 1) * self._tab_width


class _BreakResult(object):
    def __init__(self):
        self.break_points = []
        self.widths = []
        self.ascents = []
        self.descents = []
        self.flags = []


class _TransitionTracker(object):
    def __init__(self):
        self._key = None
        self._initialized = False

    def update(self, run):
        key = (None if run.locale is None else run.locale.toLanguageTag(), run.line_break_style(), run.line_break_word_style())
        if self._initialized and key == self._key:
            return False
        self._initialized = True
        self._key = key
        return True


def float_sum(values):
    total = 0.0
    for value in values:
        total = float32(total + value)
    return total


class _GreedyLineBreaker(object):
    def __init__(self, text, measured, line_width, tab_stops):
        self._text = text
        self._measured = measured
        self._line_width_limits = line_width
        self._tab_stops = tab_stops
        self._line_number = 0
        self._line_width = 0.0
        self._sum_of_char_widths = 0.0
        self._line_width_limit = line_width.get_at(0)
        self._break_points = []
        self._prev_word_boundary_offset = _NOWHERE
        self._line_width_at_prev_word_boundary = 0.0
        self._sum_of_char_widths_at_prev_word_boundary = 0.0
        self._is_prev_word_break_in_email_or_url = False

    def _prev_line_break_offset(self):
        return self._break_points[-1][0] if self._break_points else 0

    def _update_line_width(self, unit, width):
        if unit == _CHAR_TAB:
            self._sum_of_char_widths = self._tab_stops.next_tab(self._sum_of_char_widths)
            self._line_width = self._sum_of_char_widths
        else:
            self._sum_of_char_widths += width
            if not is_line_end_space(unit):
                self._line_width = self._sum_of_char_widths

    def _break_line_at(self, offset, line_width, remaining_next_line_width, remaining_next_sum_of_char_widths):
        self._break_points.append((offset, line_width))
        self._line_number += 1
        self._line_width_limit = self._line_width_limits.get_at(self._line_number)
        self._line_width = remaining_next_line_width
        self._sum_of_char_widths = remaining_next_sum_of_char_widths
        self._prev_word_boundary_offset = _NOWHERE
        self._line_width_at_prev_word_boundary = 0.0
        self._sum_of_char_widths_at_prev_word_boundary = 0.0
        self._is_prev_word_break_in_email_or_url = False

    def _try_line_break_with_word_break(self):
        if self._prev_word_boundary_offset == _NOWHERE:
            return False
        self._break_line_at(self._prev_word_boundary_offset, self._line_width_at_prev_word_boundary,
                            self._line_width - self._sum_of_char_widths_at_prev_word_boundary,
                            self._sum_of_char_widths - self._sum_of_char_widths_at_prev_word_boundary)
        return True

    def _do_line_break_with_grapheme_bounds(self, start, end):
        widths = self._measured._widths
        width = widths[start]
        for index in range(start + 1, end):
            advance = widths[index]
            if advance == 0:
                continue
            if width + advance > self._line_width_limit:
                self._break_line_at(index, width, self._line_width - width, self._sum_of_char_widths - width)
                return False
            width += advance
        self._break_line_at(end, self._line_width, 0.0, 0.0)
        return True

    def _process_line_break(self, offset, breaker):
        while self._line_width > self._line_width_limit:
            start = self._prev_line_break_offset()
            if self._try_line_break_with_word_break():
                continue
            if self._do_line_break_with_grapheme_bounds(start, offset):
                return
        in_email_or_url = breaker.break_badness() != 0
        if self._prev_word_boundary_offset == _NOWHERE or self._is_prev_word_break_in_email_or_url or not in_email_or_url:
            self._prev_word_boundary_offset = offset
            self._line_width_at_prev_word_boundary = self._line_width
            self._sum_of_char_widths_at_prev_word_boundary = self._sum_of_char_widths
            self._is_prev_word_break_in_email_or_url = in_email_or_url

    def process(self):
        breaker = WordBreaker()
        breaker.set_text(self._text)
        tracker = _TransitionTracker()
        next_word_boundary = 0
        runs = self._measured._runs
        widths = self._measured._widths
        text = self._text
        for run_index, run in enumerate(runs):
            if tracker.update(run):
                next_word_boundary = breaker.following_with_locale(run.locale, run.line_break_style(), run.line_break_word_style(), run.start)
            can_break = run.can_break() or run_index == len(runs) - 1
            for index in range(run.start, run.end):
                self._update_line_width(text[index], widths[index])
                if index + 1 == next_word_boundary:
                    if can_break or next_word_boundary == run.end:
                        self._process_line_break(index + 1, breaker)
                    next_word_boundary = breaker.next()
        if self._prev_line_break_offset() != len(text) and self._prev_word_boundary_offset != _NOWHERE:
            self._break_line_at(self._prev_word_boundary_offset, self._line_width, 0.0, 0.0)

    def result(self):
        out = _BreakResult()
        previous = 0
        for offset, width in self._break_points:
            has_tab = _CHAR_TAB in self._text[previous:offset]
            ascent, descent = self._measured._extent(previous, offset)
            out.break_points.append(offset)
            out.widths.append(float32(width))
            out.ascents.append(float(ascent))
            out.descents.append(float(descent))
            out.flags.append(_TAB_BIT if has_tab else 0)
            previous = offset
        return out


class _Candidate(object):
    __slots__ = ('offset', 'pre_break', 'post_break', 'penalty', 'pre_space_count', 'post_space_count', 'is_rtl')

    def __init__(self, offset, pre_break, post_break, penalty, pre_space_count, post_space_count, is_rtl):
        self.offset = offset
        self.pre_break = pre_break
        self.post_break = post_break
        self.penalty = penalty
        self.pre_space_count = pre_space_count
        self.post_space_count = post_space_count
        self.is_rtl = is_rtl


class _CharProcessor(object):
    def __init__(self, text):
        self.raw_space_count = 0
        self.effective_space_count = 0
        self.sum_of_char_widths = 0.0
        self.effective_width = 0.0
        self.sum_of_char_widths_at_prev_word_break = 0.0
        self.next_word_break = 0
        self.prev_word_break = 0
        self.space_width = 0.0
        self.breaker = WordBreaker()
        self.breaker.set_text(text)
        self._tracker = _TransitionTracker()

    def update_locale_if_necessary(self, run):
        if self._tracker.update(run):
            self.next_word_break = self.breaker.following_with_locale(run.locale, run.line_break_style(), run.line_break_word_style(), run.start)

    def feed_char(self, index, unit, width, can_break_here):
        if index == self.next_word_break:
            if can_break_here:
                self.prev_word_break = self.next_word_break
                self.sum_of_char_widths_at_prev_word_break = self.sum_of_char_widths
            self.next_word_break = self.breaker.next()
        if _is_word_space(unit):
            self.raw_space_count += 1
            self.space_width = width
        self.sum_of_char_widths += width
        if not is_line_end_space(unit):
            self.effective_space_count = self.raw_space_count
            self.effective_width = self.sum_of_char_widths

    def width_from_last_word_break(self):
        return self.effective_width - self.sum_of_char_widths_at_prev_word_break

    def word_break_penalty(self):
        return self.breaker.break_badness()


def _compute_penalties(run, line_width, frequency, justified):
    line_penalty = 0.0
    paint = run.paint
    hyphen_penalty = 0.5 * paint.getTextSize() * paint.getTextScaleX() * line_width.get_at(0)
    if frequency == LineBreaker.HYPHENATION_FREQUENCY_NORMAL:
        hyphen_penalty *= 4.0
    if justified:
        hyphen_penalty *= 0.25
    else:
        line_penalty = hyphen_penalty * _LINE_PENALTY_MULTIPLIER
    return hyphen_penalty, line_penalty


def _populate_desperate_points(text, measured, start, end, run):
    out = []
    breaker = WordBreaker()
    breaker.set_text(text)
    following = breaker.following_with_locale(run.locale, run.line_break_style(), LineBreakConfig.LINE_BREAK_WORD_STYLE_NONE, start)
    calculate_fallback = start <= following < end
    widths = measured._widths
    width = widths[start]
    for index in range(start + 1, end):
        advance = widths[index]
        if advance == 0:
            continue
        if calculate_fallback and index == following:
            out.append((index, width, _SCORE_FALLBACK))
            following = breaker.next()
            if not (start <= following < end):
                break
        else:
            out.append((index, width, _SCORE_DESPERATE))
        width += advance
    return out


def _populate_candidates(text, measured, line_width, frequency, justified):
    min_line_width = line_width.get_min()
    processor = _CharProcessor(text)
    candidates = [_Candidate(0, 0.0, 0.0, 0.0, 0, 0, False)]
    line_penalty = 0.0
    widths = measured._widths
    for run in measured._runs:
        is_rtl = run.is_rtl
        hyphen_penalty = 0.0
        if run.can_break():
            hyphen_penalty, penalty = _compute_penalties(run, line_width, frequency, justified)
            line_penalty = max(penalty, line_penalty)
        processor.update_locale_if_necessary(run)
        for index in range(run.start, run.end):
            can_break = run.can_break() or index + 1 == run.end
            processor.feed_char(index, text[index], widths[index], can_break)
            next_offset = index + 1
            if next_offset != processor.next_word_break:
                continue
            if processor.width_from_last_word_break() > min_line_width:
                for offset, sum_of_chars, score in _populate_desperate_points(text, measured, processor.prev_word_break, processor.next_word_break, run):
                    position = processor.sum_of_char_widths_at_prev_word_break + sum_of_chars
                    candidates.append(_Candidate(offset, position, position, score, processor.effective_space_count,
                                                 processor.effective_space_count, is_rtl))
            if next_offset == run.end or widths[next_offset] > 0:
                penalty = hyphen_penalty * processor.word_break_penalty()
                candidates.append(_Candidate(next_offset, processor.sum_of_char_widths, processor.effective_width, penalty,
                                             processor.raw_space_count, processor.effective_space_count, is_rtl))
    return candidates, line_penalty, processor.space_width


def _break_line_optimal(text, measured, line_width, strategy, frequency, justified):
    out = _BreakResult()
    if len(text) == 0:
        return out
    candidates, line_penalty, space_width = _populate_candidates(text, measured, line_width, frequency, justified)
    active = 0
    count = len(candidates)
    max_shrink = _SHRINKABILITY * space_width if justified else 0.0
    scores = [0.0]
    previous = [0]
    line_numbers = [0]
    for i in range(1, count):
        at_end = i == count - 1
        best = _SCORE_INFTY
        best_previous = 0
        line_number_last = line_numbers[active]
        width = line_width.get_at(line_number_last)
        left_edge = candidates[i].post_break - width
        best_hope = 0.0
        for j in range(active, i):
            line_number = line_numbers[j]
            if line_number != line_number_last:
                width_new = line_width.get_at(line_number)
                if width_new != width:
                    left_edge = candidates[i].post_break - width
                    best_hope = 0.0
                    width = width_new
                line_number_last = line_number
            j_score = scores[j]
            if j_score + best_hope >= best:
                continue
            delta = candidates[j].pre_break - left_edge
            width_score = 0.0
            additional_penalty = 0.0
            if (at_end or not justified) and delta < 0:
                width_score = _SCORE_OVERFULL
            elif at_end and strategy != LineBreaker.BREAK_STRATEGY_BALANCED:
                additional_penalty = _LAST_LINE_PENALTY_MULTIPLIER * candidates[j].penalty
            else:
                width_score = delta * delta
                if delta < 0:
                    if -delta < max_shrink * (candidates[i].post_space_count - candidates[j].pre_space_count):
                        width_score *= _SHRINK_PENALTY_MULTIPLIER
                    else:
                        width_score = _SCORE_OVERFULL
            if delta < 0:
                active = j + 1
            else:
                best_hope = width_score
            score = j_score + width_score + additional_penalty
            if score <= best:
                best = score
                best_previous = j
        scores.append(best + candidates[i].penalty + line_penalty)
        previous.append(best_previous)
        line_numbers.append(line_numbers[best_previous] + 1)
    lines = []
    index = count - 1
    while index > 0:
        prior = previous[index]
        candidate = candidates[index]
        prior_candidate = candidates[prior]
        ascent, descent = measured._extent(prior_candidate.offset, candidate.offset)
        lines.append((candidate.offset, float32(candidate.post_break - prior_candidate.pre_break), float(ascent), float(descent)))
        index = prior
    for offset, width, ascent, descent in reversed(lines):
        out.break_points.append(offset)
        out.widths.append(width)
        out.ascents.append(ascent)
        out.descents.append(descent)
        out.flags.append(0)
    return out


@java_class('android.graphics.text.LineBreaker$ParagraphConstraints')
class ParagraphConstraints(JavaObject):
    def __init__(self):
        self._width = 0.0
        self._first_width = 0.0
        self._first_width_line_count = 0
        self._variable_tab_stops = None
        self._default_tab_stop = 0.0

    def setWidth(self, width):
        self._width = float32(width)

    def setIndent(self, first_width, first_width_line_count):
        self._first_width = float32(first_width)
        self._first_width_line_count = int(first_width_line_count)

    def setTabStops(self, tab_stops, default_tab_stop):
        self._variable_tab_stops = tab_stops
        self._default_tab_stop = float32(default_tab_stop)

    def getWidth(self):
        return self._width

    def getFirstWidth(self):
        return self._first_width

    def getFirstWidthLineCount(self):
        return self._first_width_line_count

    def getTabStops(self):
        return self._variable_tab_stops

    def getDefaultTabStop(self):
        return self._default_tab_stop


@java_class('android.graphics.text.LineBreaker$Result')
class LineBreakerResult(JavaObject):
    _TAB_MASK = 0x20000000
    _START_HYPHEN_MASK = 0x18
    _END_HYPHEN_MASK = 0x7
    _START_HYPHEN_BITS_SHIFT = 3

    def __init__(self, result):
        self._result = result

    def getLineCount(self):
        return len(self._result.break_points)

    def getLineBreakOffset(self, line):
        return self._result.break_points[line]

    def getLineWidth(self, line):
        return self._result.widths[line]

    def getLineAscent(self, line):
        return self._result.ascents[line]

    def getLineDescent(self, line):
        return self._result.descents[line]

    def hasLineTab(self, line):
        return (self._result.flags[line] & LineBreakerResult._TAB_MASK) != 0

    def getStartLineHyphenEdit(self, line):
        return (self._result.flags[line] & LineBreakerResult._START_HYPHEN_MASK) >> LineBreakerResult._START_HYPHEN_BITS_SHIFT

    def getEndLineHyphenEdit(self, line):
        return self._result.flags[line] & LineBreakerResult._END_HYPHEN_MASK


@java_class('android.graphics.text.LineBreaker')
class LineBreaker(JavaObject):
    BREAK_STRATEGY_SIMPLE = 0
    BREAK_STRATEGY_HIGH_QUALITY = 1
    BREAK_STRATEGY_BALANCED = 2
    HYPHENATION_FREQUENCY_NONE = 0
    HYPHENATION_FREQUENCY_NORMAL = 1
    HYPHENATION_FREQUENCY_FULL = 2
    JUSTIFICATION_MODE_NONE = 0
    JUSTIFICATION_MODE_INTER_WORD = 1
    JUSTIFICATION_MODE_INTER_CHARACTER = 2
    ParagraphConstraints = ParagraphConstraints
    Result = LineBreakerResult

    def __init__(self, break_strategy, hyphenation_frequency, justification_mode, indents):
        self._break_strategy = break_strategy
        self._hyphenation_frequency = hyphenation_frequency
        self._justified = justification_mode == LineBreaker.JUSTIFICATION_MODE_INTER_WORD
        self._indents = [float(value) for value in indents] if indents is not None else []

    def computeLineBreaks(self, measured, constraints, line_number):
        text = measured._units
        line_width = _LineWidth(constraints._first_width, constraints._first_width_line_count, constraints._width, self._indents, int(line_number))
        tab_stops = _TabStops(constraints._variable_tab_stops, constraints._default_tab_stop)
        if self._break_strategy == LineBreaker.BREAK_STRATEGY_SIMPLE or _CHAR_TAB in text:
            breaker = _GreedyLineBreaker(text, measured, line_width, tab_stops)
            breaker.process()
            return LineBreakerResult(breaker.result())
        return LineBreakerResult(_break_line_optimal(text, measured, line_width, self._break_strategy, self._hyphenation_frequency, self._justified))


@java_class('android.graphics.text.LineBreaker$Builder')
class LineBreakerBuilder(JavaObject):
    def __init__(self):
        self._break_strategy = LineBreaker.BREAK_STRATEGY_SIMPLE
        self._hyphenation_frequency = LineBreaker.HYPHENATION_FREQUENCY_NONE
        self._justification_mode = LineBreaker.JUSTIFICATION_MODE_NONE
        self._indents = None

    def setBreakStrategy(self, strategy):
        self._break_strategy = int(strategy)
        return self

    def setHyphenationFrequency(self, frequency):
        self._hyphenation_frequency = int(frequency)
        return self

    def setJustificationMode(self, mode):
        self._justification_mode = int(mode)
        return self

    def setIndents(self, indents):
        self._indents = indents
        return self

    def build(self):
        return LineBreaker(self._break_strategy, self._hyphenation_frequency, self._justification_mode, self._indents)


LineBreaker.Builder = LineBreakerBuilder
