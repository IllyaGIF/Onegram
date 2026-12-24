import threading
import weakref

from onegram import jcollections, jvm
from onegram.emulation.android_graphics_paint import FontMetricsInt, Paint
from onegram.emulation.android_text import (SpanWatcher, Spannable, SpannableString, Spanned, TextUtils, TextWatcher, TruncateAt, _TextUnits,
                                            grow_size, length, units)
from onegram.emulation.android_text_bidi import TextDirectionHeuristics
from onegram.emulation.android_text_layout import (DIR_LEFT_TO_RIGHT, DIRS_ALL_LEFT_TO_RIGHT, Alignment, Ellipsizer, Layout, MeasuredParagraph,
                                                   SpannedEllipsizer, TextLine, paragraph_spans, unit_slice)
from onegram.emulation.android_text_minikin import LineBreakConfig, LineBreaker, MeasuredTextBuilder, ParagraphConstraints
from onegram.emulation.android_text_style import (LeadingMarginSpan, LeadingMarginSpan2, LineHeightSpan, LineHeightSpanWithDensity, MetricAffectingSpan,
                                                  ParagraphStyle, ReplacementSpan, TabStopSpan, UpdateLayout, WrapTogetherSpan)
from onegram.emulation.java_lang_core import float32
from onegram.jvm import JavaObject, java_class

_INT_MAX = 2147483647


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _check_argument(condition, message):
    if not condition:
        raise _exc('java.lang.IllegalArgumentException', message)


@java_class('android.text.PrecomputedText$Params')
class PrecomputedTextParams(JavaObject):
    UNUSABLE = 0
    NEED_RECOMPUTE = 1
    USABLE = 2

    def __init__(self, paint, line_break_config, text_direction, strategy, frequency):
        self._paint = paint
        self._text_direction = text_direction
        self._break_strategy = int(strategy)
        self._hyphenation_frequency = int(frequency)
        self._line_break_config = line_break_config

    def getTextPaint(self):
        return self._paint

    def getTextDirection(self):
        return self._text_direction

    def getBreakStrategy(self):
        return self._break_strategy

    def getHyphenationFrequency(self):
        return self._hyphenation_frequency

    def getLineBreakConfig(self):
        return self._line_break_config

    def checkResultUsable(self, paint, text_direction, strategy, frequency, line_break_config):
        if (self._break_strategy == strategy and self._hyphenation_frequency == frequency and self._line_break_config.equals(line_break_config)
                and self._paint.equalsForTextMeasurement(paint)):
            return PrecomputedTextParams.USABLE if self._text_direction is text_direction else PrecomputedTextParams.NEED_RECOMPUTE
        return PrecomputedTextParams.UNUSABLE

    def equals(self, other):
        if other is self:
            return True
        if not isinstance(other, PrecomputedTextParams):
            return False
        return self.checkResultUsable(other._paint, other._text_direction, other._break_strategy, other._hyphenation_frequency,
                                      other._line_break_config) == PrecomputedTextParams.USABLE

    def hashCode(self):
        value = 1
        paint = self._paint
        for item in (paint.getTextSize(), paint.getTextScaleX(), paint.getTextSkewX(), paint.getLetterSpacing(), paint.getWordSpacing(), paint.getFlags(),
                     paint.getTextLocales(), paint.getTypeface(), paint.getFontVariationSettings(), paint.isElegantTextHeight(), self._text_direction,
                     self._break_strategy, self._hyphenation_frequency, self._line_break_config.getLineBreakStyle(),
                     self._line_break_config.getLineBreakWordStyle()):
            value = jcollections._int32(31 * value + jcollections.jhash(item))
        return value

    def toString(self):
        paint = self._paint
        return ('{textSize=%s, textScaleX=%s, textSkewX=%s, letterSpacing=%s, textLocale=%s, typeface=%s, variationSettings=%s, '
                'elegantTextHeight=%s, textDir=%s, breakStrategy=%d, hyphenationFrequency=%d, lineBreakStyle=%d, lineBreakWordStyle=%d}') % (
            jcollections.jstr(jvm.Float32(paint.getTextSize())), jcollections.jstr(jvm.Float32(paint.getTextScaleX())),
            jcollections.jstr(jvm.Float32(paint.getTextSkewX())), jcollections.jstr(jvm.Float32(paint.getLetterSpacing())),
            jcollections.jstr(paint.getTextLocales()), jcollections.jstr(paint.getTypeface()), jcollections.jstr(paint.getFontVariationSettings()),
            'true' if paint.isElegantTextHeight() else 'false', jcollections.jstr(self._text_direction), self._break_strategy,
            self._hyphenation_frequency, self._line_break_config.getLineBreakStyle(), self._line_break_config.getLineBreakWordStyle())


@java_class('android.text.PrecomputedText$Params$Builder')
class PrecomputedTextParamsBuilder(JavaObject):
    def __init__(self, source):
        if isinstance(source, PrecomputedTextParams):
            self._paint = source._paint
            self._text_direction = source._text_direction
            self._break_strategy = source._break_strategy
            self._hyphenation_frequency = source._hyphenation_frequency
            self._line_break_config = source._line_break_config
        else:
            self._paint = source
            self._text_direction = TextDirectionHeuristics.FIRSTSTRONG_LTR
            self._break_strategy = Layout.BREAK_STRATEGY_HIGH_QUALITY
            self._hyphenation_frequency = Layout.HYPHENATION_FREQUENCY_NORMAL
            self._line_break_config = LineBreakConfig.NONE

    def setBreakStrategy(self, strategy):
        self._break_strategy = int(strategy)
        return self

    def setHyphenationFrequency(self, frequency):
        self._hyphenation_frequency = int(frequency)
        return self

    def setTextDirection(self, text_direction):
        self._text_direction = text_direction
        return self

    def setLineBreakConfig(self, config):
        self._line_break_config = config
        return self

    def build(self):
        return PrecomputedTextParams(self._paint, self._line_break_config, self._text_direction, self._break_strategy, self._hyphenation_frequency)


PrecomputedTextParams.Builder = PrecomputedTextParamsBuilder


@java_class('android.text.PrecomputedText$ParagraphInfo')
class ParagraphInfo(JavaObject):
    def __init__(self, paragraph_end, measured):
        self.paragraphEnd = paragraph_end
        self.measured = measured


def _is_fast_hyphenation(frequency):
    return frequency in (Layout.HYPHENATION_FREQUENCY_FULL_FAST, Layout.HYPHENATION_FREQUENCY_NORMAL_FAST)


def _hyphenation_mode(params):
    if params.getBreakStrategy() != Layout.BREAK_STRATEGY_SIMPLE and params.getHyphenationFrequency() != Layout.HYPHENATION_FREQUENCY_NONE:
        if _is_fast_hyphenation(params.getHyphenationFrequency()):
            return MeasuredTextBuilder.HYPHENATION_MODE_FAST
        return MeasuredTextBuilder.HYPHENATION_MODE_NORMAL
    return MeasuredTextBuilder.HYPHENATION_MODE_NONE


@java_class('android.text.PrecomputedText')
class PrecomputedText(_TextUnits, Spannable):
    Params = PrecomputedTextParams
    ParagraphInfo = ParagraphInfo

    def __init__(self, text, start, end, params, paragraph_info):
        self._text = SpannableString(text, True)
        self._start = start
        self._end = end
        self._params = params
        self._paragraph_info = paragraph_info

    def _unit_string(self):
        return self._text._unit_string()

    @staticmethod
    def create(text, params):
        paragraph_info = None
        if isinstance(text, PrecomputedText):
            hint_params = text.getParams()
            result = hint_params.checkResultUsable(params._paint, params._text_direction, params._break_strategy, params._hyphenation_frequency,
                                                   params._line_break_config)
            if result == PrecomputedTextParams.USABLE:
                return text
            if result == PrecomputedTextParams.NEED_RECOMPUTE:
                if params.getBreakStrategy() == hint_params.getBreakStrategy() and params.getHyphenationFrequency() == hint_params.getHyphenationFrequency():
                    paragraph_info = PrecomputedText._create_measured_paragraphs_from_precomputed_text(text, params, True)
        if paragraph_info is None:
            paragraph_info = PrecomputedText.createMeasuredParagraphs(text, params, 0, length(text), True)
        return PrecomputedText(text, 0, length(text), params, paragraph_info)

    @staticmethod
    def _create_measured_paragraphs_from_precomputed_text(precomputed, params, compute_layout):
        mode = _hyphenation_mode(params)
        result = []
        for index in range(precomputed.getParagraphCount()):
            paragraph_start = precomputed.getParagraphStart(index)
            paragraph_end = precomputed.getParagraphEnd(index)
            result.append(ParagraphInfo(paragraph_end, MeasuredParagraph.buildForStaticLayout(
                params.getTextPaint(), params.getLineBreakConfig(), precomputed, paragraph_start, paragraph_end, params.getTextDirection(), mode,
                compute_layout, True, precomputed.getMeasuredParagraph(index), None)))
        return jvm.array_type(ParagraphInfo.__javaclass__)(result)

    @staticmethod
    def createMeasuredParagraphs(text, params, start, end, compute_layout, *compute_bounds):
        if text is None or params is None:
            raise _exc('java.lang.NullPointerException')
        bounds = bool(compute_bounds[0]) if compute_bounds else True
        mode = _hyphenation_mode(params)
        config = params.getLineBreakConfig()
        result = []
        paragraph_start = start
        while paragraph_start < end:
            paragraph_end = TextUtils.indexOf(text, '\n', paragraph_start, end)
            if paragraph_end < 0:
                paragraph_end = end
            else:
                paragraph_end += 1
            result.append(ParagraphInfo(paragraph_end, MeasuredParagraph.buildForStaticLayout(
                params.getTextPaint(), config, text, paragraph_start, paragraph_end, params.getTextDirection(), mode, compute_layout, bounds, None,
                None)))
            paragraph_start = paragraph_end
        return jvm.array_type(ParagraphInfo.__javaclass__)(result)

    def getText(self):
        return self._text

    def getStart(self):
        return self._start

    def getEnd(self):
        return self._end

    def getParams(self):
        return self._params

    def getParagraphCount(self):
        return len(self._paragraph_info)

    def _check_paragraph_index(self, index):
        if index < 0 or index >= len(self._paragraph_info):
            raise _exc('java.lang.IllegalArgumentException', 'paraIndex is out of range [0, %d] (too high)' % len(self._paragraph_info))

    def getParagraphStart(self, index):
        self._check_paragraph_index(index)
        return self._start if index == 0 else self.getParagraphEnd(index - 1)

    def getParagraphEnd(self, index):
        self._check_paragraph_index(index)
        return self._paragraph_info[index].paragraphEnd

    def getMeasuredParagraph(self, index):
        return self._paragraph_info[index].measured

    def getParagraphInfo(self):
        return self._paragraph_info

    def checkResultUsable(self, start, end, text_direction, paint, strategy, frequency, line_break_config):
        if self._start != start or self._end != end:
            return PrecomputedTextParams.UNUSABLE
        return self._params.checkResultUsable(paint, text_direction, strategy, frequency, line_break_config)

    def findParaIndex(self, position):
        for index, info in enumerate(self._paragraph_info):
            if position < info.paragraphEnd:
                return index
        raise _exc('java.lang.IndexOutOfBoundsException', 'pos must be less than %d, gave %d' % (self._paragraph_info[-1].paragraphEnd, position))

    def _locate(self, start, end):
        _check_argument(0 <= start <= self._text.length(), 'invalid start offset')
        _check_argument(0 <= end <= self._text.length(), 'invalid end offset')
        _check_argument(start <= end, 'start offset can not be larger than end offset')

    def _paragraph_for_range(self, start, end):
        index = self.findParaIndex(start)
        paragraph_start = self.getParagraphStart(index)
        paragraph_end = self.getParagraphEnd(index)
        if start < paragraph_start or paragraph_end < end:
            raise _exc('java.lang.IllegalArgumentException', 'Cannot measured across the paragraph:para: (%d, %d), request: (%d, %d)'
                       % (paragraph_start, paragraph_end, start, end))
        return index, paragraph_start

    def getWidth(self, start, end):
        self._locate(start, end)
        if start == end:
            return 0.0
        index, paragraph_start = self._paragraph_for_range(start, end)
        return self.getMeasuredParagraph(index).getWidth(start - paragraph_start, end - paragraph_start)

    def getBounds(self, start, end, bounds):
        self._locate(start, end)
        if bounds is None:
            raise _exc('java.lang.NullPointerException')
        if start == end:
            bounds.set(0, 0, 0, 0)
            return
        index, paragraph_start = self._paragraph_for_range(start, end)
        self.getMeasuredParagraph(index).getBounds(start - paragraph_start, end - paragraph_start, bounds)

    def getFontMetricsInt(self, start, end, metrics):
        self._locate(start, end)
        if metrics is None:
            raise _exc('java.lang.NullPointerException')
        if start == end:
            self._params.getTextPaint().getFontMetricsInt(metrics)
            return
        index, paragraph_start = self._paragraph_for_range(start, end)
        self.getMeasuredParagraph(index).getFontMetricsInt(start - paragraph_start, end - paragraph_start, metrics)

    def getCharWidthAt(self, offset):
        _check_argument(0 <= offset < self._text.length(), 'invalid offset')
        index = self.findParaIndex(offset)
        return self.getMeasuredParagraph(index).getCharWidthAt(offset - self.getParagraphStart(index))

    def getMemoryUsage(self):
        return sum(self.getMeasuredParagraph(index).getMemoryUsage() for index in range(self.getParagraphCount()))

    def setSpan(self, what, start, end, flags):
        if isinstance(what, MetricAffectingSpan):
            raise _exc('java.lang.IllegalArgumentException', 'MetricAffectingSpan can not be set to PrecomputedText.')
        self._text.setSpan(what, start, end, flags)

    def removeSpan(self, what, *flags):
        if isinstance(what, MetricAffectingSpan):
            raise _exc('java.lang.IllegalArgumentException', 'MetricAffectingSpan can not be removed from PrecomputedText.')
        self._text.removeSpan(what)

    def getSpans(self, start, end, kind):
        return self._text.getSpans(start, end, kind)

    def getSpanStart(self, tag):
        return self._text.getSpanStart(tag)

    def getSpanEnd(self, tag):
        return self._text.getSpanEnd(tag)

    def getSpanFlags(self, tag):
        return self._text.getSpanFlags(tag)

    def nextSpanTransition(self, start, limit, kind):
        return self._text.nextSpanTransition(start, limit, kind)

    def length(self):
        return self._text.length()

    def __len__(self):
        return self._text.length()

    def charAt(self, index):
        return self._text.charAt(index)

    def subSequence(self, start, end):
        return PrecomputedText.create(self._text.subSequence(start, end), self._params)

    def toString(self):
        return self._text.toString()


_COLUMNS_NORMAL = 5
_COLUMNS_ELLIPSIZE = 7
_START = 0
_DIR = 0
_TAB = 0
_TOP = 1
_DESCENT = 2
_EXTRA = 3
_HYPHEN = 4
_ELLIPSIS_START = 5
_ELLIPSIS_COUNT = 6
_START_MASK = 0x1FFFFFFF
_DIR_SHIFT = 30
_TAB_MASK = 0x20000000
_HYPHEN_MASK = 0xFF
_START_HYPHEN_BITS_SHIFT = 3
_START_HYPHEN_MASK = 0x18
_END_HYPHEN_MASK = 0x7
_TAB_INCREMENT = 20.0
_EXTRA_ROUNDING = 0.5
_DEFAULT_MAX_LINE_HEIGHT = -1


def _int32(value):
    return jcollections._int32(value)


def pack_hyphen_edit(start, end):
    return (start << _START_HYPHEN_BITS_SHIFT) | end


def unpack_start_hyphen_edit(packed):
    return (packed & _START_HYPHEN_MASK) >> _START_HYPHEN_BITS_SHIFT


def unpack_end_hyphen_edit(packed):
    return packed & _END_HYPHEN_MASK


def _base_hyphenation_frequency(frequency):
    if frequency in (Layout.HYPHENATION_FREQUENCY_FULL, Layout.HYPHENATION_FREQUENCY_FULL_FAST):
        return LineBreaker.HYPHENATION_FREQUENCY_FULL
    if frequency in (Layout.HYPHENATION_FREQUENCY_NORMAL, Layout.HYPHENATION_FREQUENCY_NORMAL_FAST):
        return LineBreaker.HYPHENATION_FREQUENCY_NORMAL
    return LineBreaker.HYPHENATION_FREQUENCY_NONE


@java_class('android.text.StaticLayout$Builder')
class StaticLayoutBuilder(JavaObject):
    _pool = []

    def __init__(self):
        self._reset_fields()

    def _reset_fields(self):
        self._text = None
        self._start = 0
        self._end = 0
        self._paint = None
        self._width = 0
        self._alignment = Alignment.ALIGN_NORMAL
        self._text_direction = TextDirectionHeuristics.FIRSTSTRONG_LTR
        self._spacing_multiplier = 1.0
        self._spacing_addition = 0.0
        self._include_pad = True
        self._fallback_line_spacing = False
        self._ellipsized_width = 0
        self._ellipsize = None
        self._max_lines = _INT_MAX
        self._break_strategy = Layout.BREAK_STRATEGY_SIMPLE
        self._hyphenation_frequency = Layout.HYPHENATION_FREQUENCY_NONE
        self._left_indents = None
        self._right_indents = None
        self._justification_mode = Layout.JUSTIFICATION_MODE_NONE
        self._add_last_line_line_spacing = False
        self._line_break_config = LineBreakConfig.NONE
        self._font_metrics = FontMetricsInt()

    @staticmethod
    def obtain(source, start, end, paint, width):
        builder = StaticLayoutBuilder._pool.pop() if StaticLayoutBuilder._pool else StaticLayoutBuilder()
        builder._reset_fields()
        builder._text = source
        builder._start = int(start)
        builder._end = int(end)
        builder._paint = paint
        builder._width = int(width)
        builder._ellipsized_width = int(width)
        return builder

    @staticmethod
    def _recycle(builder):
        builder._paint = None
        builder._text = None
        builder._left_indents = None
        builder._right_indents = None
        if len(StaticLayoutBuilder._pool) < 3:
            StaticLayoutBuilder._pool.append(builder)

    def _finish(self):
        self._text = None
        self._paint = None
        self._left_indents = None
        self._right_indents = None

    def setText(self, source, *range_arguments):
        self._text = source
        if range_arguments:
            self._start, self._end = int(range_arguments[0]), int(range_arguments[1])
        else:
            self._start, self._end = 0, length(source)
        return self

    def setPaint(self, paint):
        self._paint = paint
        return self

    def setWidth(self, width):
        self._width = int(width)
        if self._ellipsize is None:
            self._ellipsized_width = int(width)
        return self

    def setAlignment(self, alignment):
        self._alignment = alignment
        return self

    def setTextDirection(self, text_direction):
        self._text_direction = text_direction
        return self

    def setLineSpacing(self, spacing_addition, spacing_multiplier):
        self._spacing_addition = float32(spacing_addition)
        self._spacing_multiplier = float32(spacing_multiplier)
        return self

    def setIncludePad(self, include_pad):
        self._include_pad = bool(include_pad)
        return self

    def setUseLineSpacingFromFallbacks(self, value):
        self._fallback_line_spacing = bool(value)
        return self

    def setEllipsizedWidth(self, width):
        self._ellipsized_width = int(width)
        return self

    def setEllipsize(self, ellipsize):
        self._ellipsize = ellipsize
        return self

    def setMaxLines(self, max_lines):
        self._max_lines = int(max_lines)
        return self

    def setBreakStrategy(self, strategy):
        self._break_strategy = int(strategy)
        return self

    def setHyphenationFrequency(self, frequency):
        self._hyphenation_frequency = int(frequency)
        return self

    def setIndents(self, left_indents, right_indents):
        self._left_indents = left_indents
        self._right_indents = right_indents
        return self

    def setJustificationMode(self, mode):
        self._justification_mode = int(mode)
        return self

    def setAddLastLineLineSpacing(self, value):
        self._add_last_line_line_spacing = bool(value)
        return self

    def setLineBreakConfig(self, config):
        self._line_break_config = config
        return self

    def build(self):
        result = StaticLayout(self, self._include_pad, _COLUMNS_ELLIPSIZE if self._ellipsize is not None else _COLUMNS_NORMAL)
        StaticLayoutBuilder._recycle(self)
        return result

    def _build_partial_for_dynamic_layout(self, track_padding, recycle):
        if recycle is None:
            recycle = StaticLayout()
        recycle._generate(self, self._include_pad, track_padding)
        return recycle


@java_class('android.text.StaticLayout')
class StaticLayout(Layout):
    Builder = StaticLayoutBuilder

    def __init__(self, *arguments):
        if not arguments:
            self._init_layout(None, None, 0, None, None, 1, 0, False, False, 0, None, 1, Layout.BREAK_STRATEGY_SIMPLE,
                              Layout.HYPHENATION_FREQUENCY_NONE, None, None, Layout.JUSTIFICATION_MODE_NONE, None)
            self._init_state(_COLUMNS_ELLIPSIZE)
            return
        if len(arguments) == 3 and isinstance(arguments[0], StaticLayoutBuilder):
            self._init_from_builder(*arguments)
            return
        if len(arguments) == 7:
            source, paint, width, alignment, multiplier, addition, include_pad = arguments
            arguments = (source, 0, length(source), paint, width, alignment, multiplier, addition, include_pad)
        if len(arguments) == 9:
            arguments = tuple(arguments) + (None, 0)
        if len(arguments) == 11:
            source, start, end, paint, width, alignment, multiplier, addition, include_pad, ellipsize, ellipsized_width = arguments
            arguments = (source, start, end, paint, width, alignment, TextDirectionHeuristics.FIRSTSTRONG_LTR, multiplier, addition, include_pad,
                         ellipsize, ellipsized_width, _INT_MAX)
        source, start, end, paint, width, alignment, text_direction, multiplier, addition, include_pad, ellipsize, ellipsized_width, max_lines = arguments
        builder = (StaticLayoutBuilder.obtain(source, start, end, paint, width).setAlignment(alignment).setTextDirection(text_direction)
                   .setLineSpacing(addition, multiplier).setIncludePad(include_pad).setEllipsize(ellipsize).setEllipsizedWidth(ellipsized_width)
                   .setMaxLines(max_lines))
        self._init_from_builder(builder, include_pad, _COLUMNS_ELLIPSIZE if ellipsize is not None else _COLUMNS_NORMAL)

    def _init_state(self, columns):
        self._columns = columns
        self._line_directions = [None, None]
        self._lines = [0] * (2 * columns)
        self._maximum_visible_line_count = _INT_MAX
        self._left_indents = None
        self._right_indents = None
        self._line_count = 0
        self._top_padding = 0
        self._bottom_padding = 0
        self._ellipsized = False
        self._max_line_height = _DEFAULT_MAX_LINE_HEIGHT

    def _init_from_builder(self, builder, track_padding, columns):
        if builder._ellipsize is None:
            text = builder._text
        elif isinstance(builder._text, Spanned):
            text = SpannedEllipsizer(builder._text)
        else:
            text = Ellipsizer(builder._text)
        self._init_layout(text, builder._paint, builder._width, builder._alignment, builder._text_direction, builder._spacing_multiplier,
                          builder._spacing_addition, builder._include_pad, builder._fallback_line_spacing, builder._ellipsized_width,
                          builder._ellipsize, builder._max_lines, builder._break_strategy, builder._hyphenation_frequency, builder._left_indents,
                          builder._right_indents, builder._justification_mode, builder._line_break_config)
        self._init_state(columns)
        if builder._ellipsize is not None:
            ellipsizer = self.getText()
            ellipsizer.mLayout = self
            ellipsizer.mWidth = builder._ellipsized_width
            ellipsizer.mMethod = builder._ellipsize
        self._maximum_visible_line_count = builder._max_lines
        self._left_indents = builder._left_indents
        self._right_indents = builder._right_indents
        self._generate(builder, builder._include_pad, track_padding)

    def _generate(self, builder, include_pad, track_pad):
        source = builder._text
        buffer_start = builder._start
        buffer_end = builder._end
        paint = builder._paint
        outer_width = builder._width
        text_direction = builder._text_direction
        spacing_multiplier = builder._spacing_multiplier
        spacing_addition = builder._spacing_addition
        ellipsized_width = float(builder._ellipsized_width)
        ellipsize = builder._ellipsize
        add_last_line_spacing = builder._add_last_line_line_spacing
        self._line_count = 0
        self._ellipsized = False
        self._max_line_height = 0 if self._maximum_visible_line_count < 1 else _DEFAULT_MAX_LINE_HEIGHT
        fallback_line_spacing = builder._fallback_line_spacing
        v = 0
        need_multiply = spacing_multiplier != 1 or spacing_addition != 0
        fm = builder._font_metrics
        if self._left_indents is not None or self._right_indents is not None:
            left = list(self._left_indents) if self._left_indents is not None else []
            right = list(self._right_indents) if self._right_indents is not None else []
            indents = [0] * max(len(left), len(right))
            for index, value in enumerate(left):
                indents[index] = value
            for index, value in enumerate(right):
                indents[index] += value
        else:
            indents = None
        line_breaker = (LineBreaker.Builder().setBreakStrategy(builder._break_strategy)
                        .setHyphenationFrequency(_base_hyphenation_frequency(builder._hyphenation_frequency))
                        .setJustificationMode(builder._justification_mode).setIndents(indents).build())
        constraints = ParagraphConstraints()
        paragraph_info = None
        spanned = source if isinstance(source, Spanned) else None
        if isinstance(source, PrecomputedText):
            precomputed = source
            result = precomputed.checkResultUsable(buffer_start, buffer_end, text_direction, paint, builder._break_strategy,
                                                   builder._hyphenation_frequency, builder._line_break_config)
            if result == PrecomputedTextParams.NEED_RECOMPUTE:
                params = (PrecomputedTextParams.Builder(paint).setBreakStrategy(builder._break_strategy)
                          .setHyphenationFrequency(builder._hyphenation_frequency).setTextDirection(text_direction)
                          .setLineBreakConfig(builder._line_break_config).build())
                precomputed = PrecomputedText.create(precomputed, params)
                paragraph_info = precomputed.getParagraphInfo()
            elif result == PrecomputedTextParams.USABLE:
                paragraph_info = precomputed.getParagraphInfo()
        if paragraph_info is None:
            params = PrecomputedTextParams(paint, builder._line_break_config, text_direction, builder._break_strategy, builder._hyphenation_frequency)
            paragraph_info = PrecomputedText.createMeasuredParagraphs(source, params, buffer_start, buffer_end, False)
        choose_heights_v = []
        for paragraph_index in range(len(paragraph_info)):
            paragraph_start = buffer_start if paragraph_index == 0 else paragraph_info[paragraph_index - 1].paragraphEnd
            paragraph_end = paragraph_info[paragraph_index].paragraphEnd
            first_width_line_count = 1
            first_width = outer_width
            rest_width = outer_width
            choose_heights = None
            if spanned is not None:
                for span in paragraph_spans(spanned, paragraph_start, paragraph_end, LeadingMarginSpan):
                    first_width -= span.getLeadingMargin(True)
                    rest_width -= span.getLeadingMargin(False)
                    if isinstance(span, LeadingMarginSpan2):
                        first_width_line_count = max(first_width_line_count, span.getLeadingMarginLineCount())
                choose_heights = list(paragraph_spans(spanned, paragraph_start, paragraph_end, LineHeightSpan))
                if not choose_heights:
                    choose_heights = None
                else:
                    choose_heights_v = []
                    for span in choose_heights:
                        offset = spanned.getSpanStart(span)
                        if offset < paragraph_start:
                            choose_heights_v.append(self.getLineTop(self.getLineForOffset(offset)))
                        else:
                            choose_heights_v.append(v)
            variable_tab_stops = None
            if spanned is not None:
                tab_spans = paragraph_spans(spanned, paragraph_start, paragraph_end, TabStopSpan)
                if len(tab_spans) > 0:
                    variable_tab_stops = sorted(float(span.getTabStop()) for span in tab_spans)
            measured = paragraph_info[paragraph_index].measured
            chars = measured.getChars()
            span_end_cache = measured.getSpanEndCache().getRawArray()
            font_metrics_cache = measured.getFontMetrics().getRawArray()
            constraints.setWidth(rest_width)
            constraints.setIndent(first_width, first_width_line_count)
            constraints.setTabStops(variable_tab_stops, _TAB_INCREMENT)
            result = line_breaker.computeLineBreaks(measured.getMeasuredText(), constraints, self._line_count)
            break_count = result.getLineCount()
            breaks = [result.getLineBreakOffset(index) for index in range(break_count)]
            line_widths = [result.getLineWidth(index) for index in range(break_count)]
            ascents = [result.getLineAscent(index) for index in range(break_count)]
            descents = [result.getLineDescent(index) for index in range(break_count)]
            has_tabs = [result.hasLineTab(index) for index in range(break_count)]
            hyphen_edits = [pack_hyphen_edit(result.getStartLineHyphenEdit(index), result.getEndLineHyphenEdit(index)) for index in range(break_count)]
            remaining_line_count = self._maximum_visible_line_count - self._line_count
            ellipsis_may_be_applied = ellipsize is not None and (ellipsize is TruncateAt.END or (
                self._maximum_visible_line_count == 1 and ellipsize is not TruncateAt.MARQUEE))
            if 0 < remaining_line_count < break_count and ellipsis_may_be_applied:
                width = 0.0
                has_tab = False
                for index in range(remaining_line_count - 1, break_count):
                    if index == break_count - 1:
                        width += line_widths[index]
                    else:
                        for position in range(0 if index == 0 else breaks[index - 1], breaks[index]):
                            width += measured.getCharWidthAt(position)
                    has_tab = has_tab or has_tabs[index]
                breaks[remaining_line_count - 1] = breaks[break_count - 1]
                line_widths[remaining_line_count - 1] = float32(width)
                has_tabs[remaining_line_count - 1] = has_tab
                break_count = remaining_line_count
            here = paragraph_start
            font_top = font_bottom = font_ascent = font_descent = 0
            cache_index = 0
            span_end_index = 0
            break_index = 0
            span_start = paragraph_start
            while span_start < paragraph_end:
                span_end = span_end_cache[span_end_index]
                span_end_index += 1
                fm.top = font_metrics_cache[cache_index * 4]
                fm.bottom = font_metrics_cache[cache_index * 4 + 1]
                fm.ascent = font_metrics_cache[cache_index * 4 + 2]
                fm.descent = font_metrics_cache[cache_index * 4 + 3]
                cache_index += 1
                font_top = min(font_top, fm.top)
                font_ascent = min(font_ascent, fm.ascent)
                font_descent = max(font_descent, fm.descent)
                font_bottom = max(font_bottom, fm.bottom)
                while break_index < break_count and paragraph_start + breaks[break_index] < span_start:
                    break_index += 1
                while break_index < break_count and paragraph_start + breaks[break_index] <= span_end:
                    end_position = paragraph_start + breaks[break_index]
                    more_chars = end_position < buffer_end
                    ascent = min(font_ascent, _round(ascents[break_index])) if fallback_line_spacing else font_ascent
                    descent = max(font_descent, _round(descents[break_index])) if fallback_line_spacing else font_descent
                    if fallback_line_spacing:
                        if ascent < font_top:
                            font_top = ascent
                        if descent > font_bottom:
                            font_bottom = descent
                    v = self._out(source, here, end_position, ascent, descent, font_top, font_bottom, v, spacing_multiplier, spacing_addition,
                                  choose_heights, choose_heights_v, fm, has_tabs[break_index], hyphen_edits[break_index], need_multiply, measured,
                                  buffer_end, include_pad, track_pad, add_last_line_spacing, chars, paragraph_start, ellipsize, ellipsized_width,
                                  line_widths[break_index], paint, more_chars)
                    if end_position < span_end:
                        font_top = fm.top
                        font_bottom = fm.bottom
                        font_ascent = fm.ascent
                        font_descent = fm.descent
                    else:
                        font_top = font_bottom = font_ascent = font_descent = 0
                    here = end_position
                    break_index += 1
                    if self._line_count >= self._maximum_visible_line_count and self._ellipsized:
                        return
                span_start = span_end
            if paragraph_end == buffer_end:
                break
        if (buffer_end == buffer_start or unit_slice(source, buffer_end - 1, buffer_end) == '\n') and self._line_count < self._maximum_visible_line_count:
            measured = MeasuredParagraph.buildForBidi(source, buffer_end, buffer_end, text_direction, None)
            paint.getFontMetricsInt(fm)
            v = self._out(source, buffer_end, buffer_end, fm.ascent, fm.descent, fm.top, fm.bottom, v, spacing_multiplier, spacing_addition, None,
                          None, fm, False, 0, need_multiply, measured, buffer_end, include_pad, track_pad, add_last_line_spacing, None, buffer_start,
                          ellipsize, ellipsized_width, 0.0, paint, False)

    def _out(self, text, start, end, above, below, top, bottom, v, spacing_multiplier, spacing_addition, choose_heights, choose_heights_v, fm,
             has_tab, hyphen_edit, need_multiply, measured, buffer_end, include_pad, track_pad, add_last_line_line_spacing, chars, width_start,
             ellipsize, ellipsis_width, text_width, paint, more_chars):
        line = self._line_count
        offset = line * self._columns
        want = offset + self._columns + _TOP
        lines = self._lines
        direction = measured.getParagraphDir()
        if want >= len(lines):
            lines.extend([0] * (grow_size(want) - len(lines)))
        if line >= len(self._line_directions):
            self._line_directions.extend([None] * (grow_size(line) - len(self._line_directions)))
        if choose_heights is not None:
            fm.ascent = above
            fm.descent = below
            fm.top = top
            fm.bottom = bottom
            for index, span in enumerate(choose_heights):
                if isinstance(span, LineHeightSpanWithDensity):
                    span.chooseHeight(text, start, end, choose_heights_v[index], v, fm, paint)
                else:
                    span.chooseHeight(text, start, end, choose_heights_v[index], v, fm)
            above = fm.ascent
            below = fm.descent
            top = fm.top
            bottom = fm.bottom
        first_line = line == 0
        current_line_is_last_visible = line + 1 == self._maximum_visible_line_count
        if ellipsize is not None:
            force_ellipsis = more_chars and self._line_count + 1 == self._maximum_visible_line_count
            do_ellipsis = ((((self._maximum_visible_line_count == 1 and more_chars) or (first_line and not more_chars)) and ellipsize is not TruncateAt.MARQUEE)
                           or (not first_line and (current_line_is_last_visible or not more_chars) and ellipsize is TruncateAt.END))
            if do_ellipsis:
                self._calculate_ellipsis(start, end, measured, width_start, ellipsis_width, ellipsize, line, text_width, paint, force_ellipsis)
            else:
                lines[self._columns * line + _ELLIPSIS_START] = 0
                lines[self._columns * line + _ELLIPSIS_COUNT] = 0
        if self._ellipsized:
            last_line = True
        else:
            last_char_is_new_line = width_start != buffer_end and buffer_end > 0 and unit_slice(text, buffer_end - 1, buffer_end) == '\n'
            if end == buffer_end and not last_char_is_new_line:
                last_line = True
            elif start == buffer_end and last_char_is_new_line:
                last_line = True
            else:
                last_line = False
        if first_line:
            if track_pad:
                self._top_padding = top - above
            if include_pad:
                above = top
        if last_line:
            if track_pad:
                self._bottom_padding = bottom - below
            if include_pad:
                below = bottom
        if need_multiply and (add_last_line_line_spacing or not last_line):
            extra_value = (below - above) * (float(spacing_multiplier) - 1) + float(spacing_addition)
            if extra_value >= 0:
                extra = int(extra_value + _EXTRA_ROUNDING)
            else:
                extra = -int(-extra_value + _EXTRA_ROUNDING)
        else:
            extra = 0
        lines[offset + _START] = start
        lines[offset + _TOP] = v
        lines[offset + _DESCENT] = below + extra
        lines[offset + _EXTRA] = extra
        if not self._ellipsized and current_line_is_last_visible:
            maximum_line_below = bottom if include_pad else below
            self._max_line_height = v + (maximum_line_below - above)
        v += (below - above) + extra
        lines[offset + self._columns + _START] = end
        lines[offset + self._columns + _TOP] = v
        lines[offset + _TAB] |= _TAB_MASK if has_tab else 0
        if self._ellipsized:
            if ellipsize is TruncateAt.START:
                lines[offset + _HYPHEN] = pack_hyphen_edit(Paint.START_HYPHEN_EDIT_NO_EDIT, unpack_end_hyphen_edit(hyphen_edit))
            elif ellipsize is TruncateAt.END:
                lines[offset + _HYPHEN] = pack_hyphen_edit(unpack_start_hyphen_edit(hyphen_edit), Paint.END_HYPHEN_EDIT_NO_EDIT)
            else:
                lines[offset + _HYPHEN] = pack_hyphen_edit(Paint.START_HYPHEN_EDIT_NO_EDIT, Paint.END_HYPHEN_EDIT_NO_EDIT)
        else:
            lines[offset + _HYPHEN] = hyphen_edit
        lines[offset + _DIR] = _int32(lines[offset + _DIR] | (direction << _DIR_SHIFT))
        self._line_directions[line] = measured.getDirections(start - width_start, end - width_start)
        self._line_count += 1
        return v

    def _calculate_ellipsis(self, line_start, line_end, measured, width_start, avail, where, line, text_width, paint, force_ellipsis):
        avail -= self._get_total_insets(line)
        if text_width <= avail and not force_ellipsis:
            self._lines[self._columns * line + _ELLIPSIS_START] = 0
            self._lines[self._columns * line + _ELLIPSIS_COUNT] = 0
            return
        ellipsis_width = paint.measureText(TextUtils.getEllipsisString(where))
        ellipsis_start = 0
        ellipsis_count = 0
        size = line_end - line_start
        log = jvm.python_class('android.util.Log')
        if where is TruncateAt.START:
            if self._maximum_visible_line_count == 1:
                total = 0.0
                index = size
                while index > 0:
                    width = measured.getCharWidthAt(index - 1 + line_start - width_start)
                    if width + total + ellipsis_width > avail:
                        while index < size and measured.getCharWidthAt(index + line_start - width_start) == 0.0:
                            index += 1
                        break
                    total += width
                    index -= 1
                ellipsis_start = 0
                ellipsis_count = index
            elif log.isLoggable('StaticLayout', log.WARN):
                log.w('StaticLayout', 'Start Ellipsis only supported with one line')
        elif where is TruncateAt.END or where is TruncateAt.MARQUEE or where is TruncateAt.END_SMALL:
            total = 0.0
            index = 0
            while index < size:
                width = measured.getCharWidthAt(index + line_start - width_start)
                if width + total + ellipsis_width > avail:
                    break
                total += width
                index += 1
            ellipsis_start = index
            ellipsis_count = size - index
            if force_ellipsis and ellipsis_count == 0 and size > 0:
                ellipsis_start = size - 1
                ellipsis_count = 1
        elif self._maximum_visible_line_count == 1:
            left_sum = 0.0
            right_sum = 0.0
            right_avail = (avail - ellipsis_width) / 2
            right = size
            while right > 0:
                width = measured.getCharWidthAt(right - 1 + line_start - width_start)
                if width + right_sum > right_avail:
                    while right < size and measured.getCharWidthAt(right + line_start - width_start) == 0.0:
                        right += 1
                    break
                right_sum += width
                right -= 1
            left_avail = avail - ellipsis_width - right_sum
            left = 0
            while left < right:
                width = measured.getCharWidthAt(left + line_start - width_start)
                if width + left_sum > left_avail:
                    break
                left_sum += width
                left += 1
            ellipsis_start = left
            ellipsis_count = right - left
        elif log.isLoggable('StaticLayout', log.WARN):
            log.w('StaticLayout', 'Middle Ellipsis only supported with one line')
        self._ellipsized = True
        self._lines[self._columns * line + _ELLIPSIS_START] = ellipsis_start
        self._lines[self._columns * line + _ELLIPSIS_COUNT] = ellipsis_count

    def _get_total_insets(self, line):
        total = 0
        if self._left_indents is not None:
            total = self._left_indents[min(line, len(self._left_indents) - 1)]
        if self._right_indents is not None:
            total += self._right_indents[min(line, len(self._right_indents) - 1)]
        return total

    def getLineForVertical(self, vertical):
        high = self._line_count
        low = -1
        lines = self._lines
        while high - low > 1:
            guess = (high + low) >> 1
            if lines[self._columns * guess + _TOP] > vertical:
                high = guess
            else:
                low = guess
        return 0 if low < 0 else low

    def getLineCount(self):
        return self._line_count

    def getLineTop(self, line):
        return self._lines[self._columns * line + _TOP]

    def getLineExtra(self, line):
        return self._lines[self._columns * line + _EXTRA]

    def getLineDescent(self, line):
        return self._lines[self._columns * line + _DESCENT]

    def getLineStart(self, line):
        return self._lines[self._columns * line + _START] & _START_MASK

    def getParagraphDirection(self, line):
        return self._lines[self._columns * line + _DIR] >> _DIR_SHIFT

    def getLineContainsTab(self, line):
        return (self._lines[self._columns * line + _TAB] & _TAB_MASK) != 0

    def getLineDirections(self, line):
        if line > self.getLineCount():
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        return self._line_directions[line]

    def getTopPadding(self):
        return self._top_padding

    def getBottomPadding(self):
        return self._bottom_padding

    def getStartHyphenEdit(self, line):
        return unpack_start_hyphen_edit(self._lines[self._columns * line + _HYPHEN] & _HYPHEN_MASK)

    def getEndHyphenEdit(self, line):
        return unpack_end_hyphen_edit(self._lines[self._columns * line + _HYPHEN] & _HYPHEN_MASK)

    def getIndentAdjust(self, line, alignment):
        if alignment is Alignment.ALIGN_LEFT:
            if self._left_indents is None:
                return 0
            return self._left_indents[min(line, len(self._left_indents) - 1)]
        if alignment is Alignment.ALIGN_RIGHT:
            if self._right_indents is None:
                return 0
            return -self._right_indents[min(line, len(self._right_indents) - 1)]
        if alignment is Alignment.ALIGN_CENTER:
            left = 0
            if self._left_indents is not None:
                left = self._left_indents[min(line, len(self._left_indents) - 1)]
            right = 0
            if self._right_indents is not None:
                right = self._right_indents[min(line, len(self._right_indents) - 1)]
            return (left - right) >> 1
        raise _exc('java.lang.AssertionError', 'unhandled alignment ' + jcollections.jstr(alignment))

    def getEllipsisCount(self, line):
        if self._columns < _COLUMNS_ELLIPSIZE:
            return 0
        return self._lines[self._columns * line + _ELLIPSIS_COUNT]

    def getEllipsisStart(self, line):
        if self._columns < _COLUMNS_ELLIPSIZE:
            return 0
        return self._lines[self._columns * line + _ELLIPSIS_START]

    def getHeight(self, *cap):
        capped = bool(cap[0]) if cap else False
        if capped and self._line_count > self._maximum_visible_line_count and self._max_line_height == -1:
            log = jvm.python_class('android.util.Log')
            if log.isLoggable('StaticLayout', log.WARN):
                log.w('StaticLayout', 'maxLineHeight should not be -1.  maxLines:%d lineCount:%d' % (self._maximum_visible_line_count, self._line_count))
        if capped and self._line_count > self._maximum_visible_line_count and self._max_line_height != -1:
            return self._max_line_height
        return Layout.getHeight(self)


def _round(value):
    import math
    return int(math.floor(value + 0.5))


@java_class('android.text.BoringLayout$Metrics')
class BoringLayoutMetrics(FontMetricsInt):
    def __init__(self):
        FontMetricsInt.__init__(self)
        self.width = 0

    def _reset(self):
        self.top = 0
        self.bottom = 0
        self.ascent = 0
        self.descent = 0
        self.width = 0
        self.leading = 0

    def toString(self):
        return FontMetricsInt.toString(self) + ' width=%d' % self.width


def _has_any_interesting_chars(text, size):
    for unit in units(text)[:size]:
        if unit == '\n' or unit == '\t' or TextUtils.couldAffectRtl(unit):
            return True
    return False


@java_class('android.text.BoringLayout')
class BoringLayout(Layout, TextUtils.EllipsizeCallback):
    Metrics = BoringLayoutMetrics

    def __init__(self, source, paint, outer_width, alignment, *arguments):
        if len(arguments) == 4:
            spacing_multiplier, spacing_addition, metrics, include_pad = arguments
            self._init_layout(source, paint, outer_width, alignment, TextDirectionHeuristics.LTR, spacing_multiplier, spacing_addition, include_pad,
                              False, outer_width, None, 1, Layout.BREAK_STRATEGY_SIMPLE, Layout.HYPHENATION_FREQUENCY_NONE, None, None,
                              Layout.JUSTIFICATION_MODE_NONE, LineBreakConfig.NONE)
            self._init_fields()
            self._ellipsized_width_value = int(outer_width)
            self._use_fallback_line_spacing = False
            self._init(source, paint, alignment, metrics, include_pad, True, False)
            return
        spacing_multiplier, spacing_addition, metrics, include_pad, ellipsize, ellipsized_width = arguments[:6]
        fallback = bool(arguments[6]) if len(arguments) > 6 else False
        self._init_layout(source, paint, outer_width, alignment, TextDirectionHeuristics.LTR, spacing_multiplier, spacing_addition, include_pad,
                          fallback, ellipsized_width, ellipsize, 1, Layout.BREAK_STRATEGY_SIMPLE, Layout.HYPHENATION_FREQUENCY_NONE, None, None,
                          Layout.JUSTIFICATION_MODE_NONE, LineBreakConfig.NONE)
        self._init_fields()
        self._init_ellipsized(source, paint, outer_width, alignment, spacing_multiplier, spacing_addition, metrics, include_pad, ellipsize,
                              ellipsized_width, fallback)

    def _init_fields(self):
        self._direct = None
        self._boring_paint = None
        self._use_fallback_line_spacing = False
        self.mBottom = 0
        self.mDesc = 0
        self._top_padding = 0
        self._bottom_padding = 0
        self._max = 0.0
        self._ellipsized_width_value = 0
        self._ellipsized_start = 0
        self._ellipsized_count = 0

    def _init_ellipsized(self, source, paint, outer_width, alignment, spacing_multiplier, spacing_addition, metrics, include_pad, ellipsize,
                         ellipsized_width, fallback):
        if ellipsize is None or ellipsize is TruncateAt.MARQUEE:
            self._replace_with(source, paint, outer_width, alignment, spacing_multiplier, spacing_addition)
            self._ellipsized_width_value = int(outer_width)
            self._ellipsized_start = 0
            self._ellipsized_count = 0
            trust = True
        else:
            self._replace_with(TextUtils.ellipsize(source, paint, ellipsized_width, ellipsize, True, self), paint, outer_width, alignment,
                               spacing_multiplier, spacing_addition)
            self._ellipsized_width_value = int(ellipsized_width)
            trust = False
        self._use_fallback_line_spacing = fallback
        self._init(self.getText(), paint, alignment, metrics, include_pad, trust, fallback)

    @staticmethod
    def make(source, paint, outer_width, alignment, *arguments):
        if len(arguments) == 5:
            metrics, include_pad, ellipsize, ellipsized_width, fallback = arguments
            return BoringLayout(source, paint, outer_width, alignment, 1.0, 0.0, metrics, include_pad, ellipsize, ellipsized_width, fallback)
        return BoringLayout(source, paint, outer_width, alignment, *arguments)

    def replaceOrMake(self, source, paint, outer_width, alignment, *arguments):
        if len(arguments) == 4:
            spacing_multiplier, spacing_addition, metrics, include_pad = arguments
            self._replace_with(source, paint, outer_width, alignment, spacing_multiplier, spacing_addition)
            self._ellipsized_width_value = int(outer_width)
            self._ellipsized_start = 0
            self._ellipsized_count = 0
            self._use_fallback_line_spacing = False
            self._init(source, paint, alignment, metrics, include_pad, True, False)
            return self
        if len(arguments) == 5:
            metrics, include_pad, ellipsize, ellipsized_width, fallback = arguments
            spacing_multiplier, spacing_addition = 1.0, 0.0
        else:
            spacing_multiplier, spacing_addition, metrics, include_pad, ellipsize, ellipsized_width = arguments
            fallback = False
        self._init_ellipsized(source, paint, outer_width, alignment, spacing_multiplier, spacing_addition, metrics, include_pad, ellipsize,
                              ellipsized_width, fallback)
        return self

    def _init(self, source, paint, alignment, metrics, include_pad, trust_width, use_fallback_line_spacing):
        self._direct = source if isinstance(source, str) and alignment is Alignment.ALIGN_NORMAL else None
        self._boring_paint = paint
        if include_pad:
            spacing = metrics.bottom - metrics.top
            self.mDesc = metrics.bottom
        else:
            spacing = metrics.descent - metrics.ascent
            self.mDesc = metrics.descent
        self.mBottom = spacing
        if trust_width:
            self._max = float(metrics.width)
        else:
            line = TextLine.obtain()
            line.set(paint, source, 0, length(source), DIR_LEFT_TO_RIGHT, DIRS_ALL_LEFT_TO_RIGHT, False, None, self._ellipsized_start,
                     self._ellipsized_start + self._ellipsized_count, use_fallback_line_spacing)
            import math
            self._max = float(int(math.ceil(line.metrics(None))))
            TextLine.recycle(line)
        if include_pad:
            self._top_padding = metrics.top - metrics.ascent
            self._bottom_padding = metrics.bottom - metrics.descent

    @staticmethod
    def isBoring(text, paint, *arguments):
        text_direction = TextDirectionHeuristics.FIRSTSTRONG_LTR
        fallback = False
        metrics = None
        if len(arguments) == 1:
            metrics = arguments[0]
        elif len(arguments) == 2:
            text_direction, metrics = arguments
        elif len(arguments) == 3:
            text_direction, fallback, metrics = arguments
        size = length(text)
        if _has_any_interesting_chars(text, size):
            return None
        if text_direction is not None and text_direction.isRtl(text, 0, size):
            return None
        if isinstance(text, Spanned):
            if len(text.getSpans(0, size, ParagraphStyle.__javaclass__)) > 0:
                return None
        result = metrics
        if result is None:
            result = BoringLayoutMetrics()
        else:
            result._reset()
        line = TextLine.obtain()
        line.set(paint, text, 0, size, DIR_LEFT_TO_RIGHT, DIRS_ALL_LEFT_TO_RIGHT, False, None, 0, 0, bool(fallback))
        import math
        result.width = int(math.ceil(line.metrics(result)))
        TextLine.recycle(line)
        return result

    def getHeight(self, *cap):
        return self.mBottom

    def getLineCount(self):
        return 1

    def getLineTop(self, line):
        return 0 if line == 0 else self.mBottom

    def getLineDescent(self, line):
        return self.mDesc

    def getLineStart(self, line):
        return 0 if line == 0 else length(self.getText())

    def getParagraphDirection(self, line):
        return DIR_LEFT_TO_RIGHT

    def getLineContainsTab(self, line):
        return False

    def getLineMax(self, line):
        return float32(self._max)

    def getLineWidth(self, line):
        return float32(self._max) if line == 0 else 0.0

    def getLineDirections(self, line):
        return DIRS_ALL_LEFT_TO_RIGHT

    def getTopPadding(self):
        return self._top_padding

    def getBottomPadding(self):
        return self._bottom_padding

    def getEllipsisCount(self, line):
        return self._ellipsized_count

    def getEllipsisStart(self, line):
        return self._ellipsized_start

    def getEllipsizedWidth(self):
        return self._ellipsized_width_value

    def isFallbackLineSpacingEnabled(self):
        return self._use_fallback_line_spacing

    def draw(self, canvas, *arguments):
        if not arguments or len(arguments) == 3:
            highlight = arguments[0] if arguments else None
            if self._direct is not None and highlight is None:
                canvas.drawText(self._direct, 0, self.mBottom - self.mDesc, self._boring_paint)
                return
            if not arguments:
                Layout.draw(self, canvas, None, None, 0)
                return
        Layout.draw(self, canvas, *arguments)

    def ellipsized(self, start, end):
        self._ellipsized_start = start
        self._ellipsized_count = end - start


class PackedIntVector(object):
    def __init__(self, columns):
        self._columns = columns
        self._rows = []

    def getValue(self, row, column):
        if row < 0 or row >= len(self._rows) or column < 0 or column >= self._columns:
            raise _exc('java.lang.IndexOutOfBoundsException', '%d, %d' % (row, column))
        return self._rows[row][column]

    def setValue(self, row, column, value):
        if row < 0 or row >= len(self._rows) or column < 0 or column >= self._columns:
            raise _exc('java.lang.IndexOutOfBoundsException', '%d, %d' % (row, column))
        self._rows[row][column] = value

    def adjustValuesBelow(self, start_row, column, delta):
        if start_row < 0 or start_row > len(self._rows) or column < 0 or column >= self._columns:
            raise _exc('java.lang.IndexOutOfBoundsException', '%d' % start_row)
        for row in range(start_row, len(self._rows)):
            self._rows[row][column] = _int32(self._rows[row][column] + delta)

    def insertAt(self, row, values):
        if row < 0 or row > len(self._rows):
            raise _exc('java.lang.IndexOutOfBoundsException', 'row %d' % row)
        if values is not None and len(values) < self._columns:
            raise _exc('java.lang.IndexOutOfBoundsException', 'value count %d' % len(values))
        self._rows.insert(row, list(values[:self._columns]) if values is not None else [0] * self._columns)

    def deleteAt(self, row, count):
        if (row | count) < 0 or row + count > len(self._rows):
            raise _exc('java.lang.IndexOutOfBoundsException', '%d, %d' % (row, count))
        del self._rows[row:row + count]

    def size(self):
        return len(self._rows)

    def width(self):
        return self._columns


jvm.register(PackedIntVector, 'android.text.PackedIntVector')


class PackedObjectVector(object):
    def __init__(self, columns):
        self._columns = columns
        self._rows = []

    def getValue(self, row, column):
        return self._rows[row][column]

    def setValue(self, row, column, value):
        self._rows[row][column] = value

    def insertAt(self, row, values):
        self._rows.insert(row, list(values[:self._columns]) if values is not None else [None] * self._columns)

    def deleteAt(self, row, count):
        del self._rows[row:row + count]

    def size(self):
        return len(self._rows)

    def width(self):
        return self._columns


jvm.register(PackedObjectVector, 'android.text.PackedObjectVector')


_DYNAMIC_PRIORITY = 128
_BLOCK_MINIMUM_CHARACTER_LENGTH = 400
_MAY_PROTRUDE_FROM_TOP_OR_BOTTOM = _HYPHEN
_MAY_PROTRUDE_FROM_TOP_OR_BOTTOM_MASK = 0x100
_ELLIPSIS_UNDEFINED = jcollections._int32(0x80000000)
_reflow_lock = threading.Lock()
_reflow_cache = {'layout': None, 'builder': None}


@java_class('android.text.DynamicLayout$Builder')
class DynamicLayoutBuilder(JavaObject):
    def __init__(self):
        self._base = None
        self._display = None
        self._paint = None
        self._width = 0
        self._alignment = Alignment.ALIGN_NORMAL
        self._text_direction = TextDirectionHeuristics.FIRSTSTRONG_LTR
        self._spacing_multiplier = 1.0
        self._spacing_addition = 0.0
        self._include_pad = True
        self._fallback_line_spacing = False
        self._ellipsized_width = 0
        self._ellipsize = None
        self._break_strategy = Layout.BREAK_STRATEGY_SIMPLE
        self._hyphenation_frequency = Layout.HYPHENATION_FREQUENCY_NONE
        self._justification_mode = Layout.JUSTIFICATION_MODE_NONE
        self._line_break_config = LineBreakConfig.NONE
        self._font_metrics = FontMetricsInt()

    @staticmethod
    def obtain(base, paint, width):
        builder = DynamicLayoutBuilder()
        builder._base = base
        builder._display = base
        builder._paint = paint
        builder._width = int(width)
        builder._ellipsized_width = int(width)
        return builder

    def setDisplayText(self, display):
        self._display = display
        return self

    def setAlignment(self, alignment):
        self._alignment = alignment
        return self

    def setTextDirection(self, text_direction):
        self._text_direction = text_direction
        return self

    def setLineSpacing(self, spacing_addition, spacing_multiplier):
        self._spacing_addition = float32(spacing_addition)
        self._spacing_multiplier = float32(spacing_multiplier)
        return self

    def setIncludePad(self, include_pad):
        self._include_pad = bool(include_pad)
        return self

    def setUseLineSpacingFromFallbacks(self, value):
        self._fallback_line_spacing = bool(value)
        return self

    def setEllipsizedWidth(self, width):
        self._ellipsized_width = int(width)
        return self

    def setEllipsize(self, ellipsize):
        self._ellipsize = ellipsize
        return self

    def setBreakStrategy(self, strategy):
        self._break_strategy = int(strategy)
        return self

    def setHyphenationFrequency(self, frequency):
        self._hyphenation_frequency = int(frequency)
        return self

    def setJustificationMode(self, mode):
        self._justification_mode = int(mode)
        return self

    def setLineBreakConfig(self, config):
        self._line_break_config = config
        return self

    def build(self):
        return DynamicLayout(self)


@java_class('android.text.DynamicLayout$ChangeWatcher')
class _ChangeWatcher(TextWatcher, SpanWatcher):
    def __init__(self, layout):
        self._layout = weakref.ref(layout)

    def _reflow(self, text, where, before, after):
        layout = self._layout()
        if layout is not None:
            layout.reflow(text, where, before, after)
        elif isinstance(text, Spannable):
            text.removeSpan(self)

    def beforeTextChanged(self, text, where, before, after):
        pass

    def onTextChanged(self, text, where, before, after):
        self._reflow(text, where, before, after)

    def afterTextChanged(self, editable):
        pass

    def onSpanAdded(self, text, what, start, end):
        if isinstance(what, UpdateLayout):
            self._reflow(text, start, end - start, end - start)

    def onSpanRemoved(self, text, what, start, end):
        if isinstance(what, UpdateLayout):
            self._reflow(text, start, end - start, end - start)

    def onSpanChanged(self, text, what, start, end, new_start, new_end):
        if isinstance(what, UpdateLayout):
            if start > end:
                start = 0
            self._reflow(text, start, end - start, end - start)
            self._reflow(text, new_start, new_end - new_start, new_end - new_start)


def _create_ellipsizer(ellipsize, display):
    if ellipsize is None:
        return display
    if isinstance(display, Spanned):
        return SpannedEllipsizer(display)
    return Ellipsizer(display)


@java_class('android.text.DynamicLayout')
class DynamicLayout(Layout):
    INVALID_BLOCK_INDEX = -1
    Builder = DynamicLayoutBuilder

    def __init__(self, *arguments):
        if len(arguments) == 1:
            builder = arguments[0]
        else:
            if isinstance(arguments[1], Paint):
                arguments = (arguments[0],) + tuple(arguments)
            if len(arguments) == 8:
                arguments = tuple(arguments) + (None, 0)
            if len(arguments) == 10:
                base, display, paint, width, alignment, multiplier, addition, include_pad, ellipsize, ellipsized_width = arguments
                arguments = (base, display, paint, width, alignment, TextDirectionHeuristics.FIRSTSTRONG_LTR, multiplier, addition, include_pad,
                             Layout.BREAK_STRATEGY_SIMPLE, Layout.HYPHENATION_FREQUENCY_NONE, Layout.JUSTIFICATION_MODE_NONE, ellipsize,
                             ellipsized_width)
            (base, display, paint, width, alignment, text_direction, multiplier, addition, include_pad, strategy, frequency, justification, ellipsize,
             ellipsized_width) = arguments
            builder = (DynamicLayoutBuilder.obtain(base, paint, width).setDisplayText(display).setAlignment(alignment)
                       .setTextDirection(text_direction).setLineSpacing(addition, multiplier).setIncludePad(include_pad)
                       .setEllipsizedWidth(ellipsized_width).setEllipsize(ellipsize).setBreakStrategy(strategy)
                       .setHyphenationFrequency(frequency).setJustificationMode(justification))
        self._init_layout(_create_ellipsizer(builder._ellipsize, builder._display), builder._paint, builder._width, builder._alignment,
                          builder._text_direction, builder._spacing_multiplier, builder._spacing_addition, builder._include_pad,
                          builder._fallback_line_spacing, builder._ellipsized_width, builder._ellipsize, _INT_MAX, builder._break_strategy,
                          builder._hyphenation_frequency, None, None, builder._justification_mode, builder._line_break_config)
        self._display = builder._display
        self._include_pad_value = builder._include_pad
        self._watcher = None
        self._block_end_lines = None
        self._block_indices = None
        self._blocks_always_need_to_be_redrawn = None
        self._number_of_blocks = 0
        self._index_first_changed_block = 0
        self._top_padding = 0
        self._bottom_padding = 0
        self._ellipsize_flag = False
        self._generate(builder)

    def _generate(self, builder):
        self._base = builder._base
        if builder._ellipsize is not None:
            self._ints = PackedIntVector(_COLUMNS_ELLIPSIZE)
            self._dynamic_ellipsized_width = builder._ellipsized_width
            self._ellipsize_at = builder._ellipsize
            ellipsizer = self.getText()
            ellipsizer.mLayout = self
            ellipsizer.mWidth = builder._ellipsized_width
            ellipsizer.mMethod = builder._ellipsize
            self._ellipsize_flag = True
        else:
            self._ints = PackedIntVector(_COLUMNS_NORMAL)
            self._dynamic_ellipsized_width = builder._width
            self._ellipsize_at = None
        self._objects = PackedObjectVector(1)
        if builder._ellipsize is not None:
            start = [0] * _COLUMNS_ELLIPSIZE
            start[_ELLIPSIS_START] = _ELLIPSIS_UNDEFINED
        else:
            start = [0] * _COLUMNS_NORMAL
        directions = [DIRS_ALL_LEFT_TO_RIGHT]
        fm = builder._font_metrics
        builder._paint.getFontMetricsInt(fm)
        ascent = fm.ascent
        descent = fm.descent
        start[_DIR] = DIR_LEFT_TO_RIGHT << _DIR_SHIFT
        start[_TOP] = 0
        start[_DESCENT] = descent
        self._ints.insertAt(0, start)
        start[_TOP] = descent - ascent
        self._ints.insertAt(1, start)
        self._objects.insertAt(0, directions)
        self.reflow(self._base, 0, 0, length(self._display))
        if isinstance(self._base, Spannable):
            if self._watcher is None:
                self._watcher = _ChangeWatcher(self)
            spannable = self._base
            base_length = length(self._base)
            for span in spannable.getSpans(0, base_length, _ChangeWatcher.__javaclass__):
                spannable.removeSpan(span)
            spannable.setSpan(self._watcher, 0, base_length, Spanned.SPAN_INCLUSIVE_INCLUSIVE | (_DYNAMIC_PRIORITY << Spanned.SPAN_PRIORITY_SHIFT))

    def reflow(self, text, where, before, after):
        if text is not self._base:
            return
        display = self._display
        size = length(display)
        found = TextUtils.lastIndexOf(display, '\n', where - 1)
        found = 0 if found < 0 else found + 1
        difference = where - found
        before += difference
        after += difference
        where -= difference
        look = TextUtils.indexOf(display, '\n', where + after)
        look = size if look < 0 else look + 1
        change = look - (where + after)
        before += change
        after += change
        if isinstance(display, Spanned):
            again = True
            while again:
                again = False
                for span in display.getSpans(where, where + after, WrapTogetherSpan.__javaclass__):
                    span_start = display.getSpanStart(span)
                    span_end = display.getSpanEnd(span)
                    if span_start < where:
                        again = True
                        difference = where - span_start
                        before += difference
                        after += difference
                        where -= difference
                    if span_end > where + after:
                        again = True
                        difference = span_end - (where + after)
                        before += difference
                        after += difference
        start_line = self.getLineForOffset(where)
        start_v = self.getLineTop(start_line)
        end_line = self.getLineForOffset(where + before)
        if where + after == size:
            end_line = self.getLineCount()
        end_v = self.getLineTop(end_line)
        is_last = end_line == self.getLineCount()
        with _reflow_lock:
            reflowed = _reflow_cache['layout']
            builder = _reflow_cache['builder']
            _reflow_cache['layout'] = None
            _reflow_cache['builder'] = None
        if builder is None:
            builder = StaticLayoutBuilder.obtain(display, where, where + after, self.getPaint(), self.getWidth())
        (builder.setText(display, where, where + after).setPaint(self.getPaint()).setWidth(self.getWidth())
         .setTextDirection(self.getTextDirectionHeuristic()).setLineSpacing(self.getSpacingAdd(), self.getSpacingMultiplier())
         .setUseLineSpacingFromFallbacks(self._fallback_line_spacing).setEllipsizedWidth(self._dynamic_ellipsized_width)
         .setEllipsize(self._ellipsize_at).setBreakStrategy(self._break_strategy).setHyphenationFrequency(self._hyphenation_frequency)
         .setJustificationMode(self._justification_mode).setLineBreakConfig(self._line_break_config).setAddLastLineLineSpacing(not is_last)
         .setIncludePad(False))
        reflowed = builder._build_partial_for_dynamic_layout(True, reflowed)
        count = reflowed.getLineCount()
        if where + after != size and reflowed.getLineStart(count - 1) == where + after:
            count -= 1
        self._ints.deleteAt(start_line, end_line - start_line)
        self._objects.deleteAt(start_line, end_line - start_line)
        height = reflowed.getLineTop(count)
        top_pad = 0
        bottom_pad = 0
        if self._include_pad_value and start_line == 0:
            top_pad = reflowed.getTopPadding()
            self._top_padding = top_pad
            height -= top_pad
        if self._include_pad_value and is_last:
            bottom_pad = reflowed.getBottomPadding()
            self._bottom_padding = bottom_pad
            height += bottom_pad
        self._ints.adjustValuesBelow(start_line, _START, after - before)
        self._ints.adjustValuesBelow(start_line, _TOP, start_v - end_v + height)
        if self._ellipsize_flag:
            values = [0] * _COLUMNS_ELLIPSIZE
            values[_ELLIPSIS_START] = _ELLIPSIS_UNDEFINED
        else:
            values = [0] * _COLUMNS_NORMAL
        objects = [None]
        for index in range(count):
            start = reflowed.getLineStart(index)
            values[_START] = start
            values[_DIR] = _int32(values[_DIR] | (reflowed.getParagraphDirection(index) << _DIR_SHIFT))
            values[_TAB] |= _TAB_MASK if reflowed.getLineContainsTab(index) else 0
            top = reflowed.getLineTop(index) + start_v
            if index > 0:
                top -= top_pad
            values[_TOP] = top
            descent = reflowed.getLineDescent(index)
            if index == count - 1:
                descent += bottom_pad
            values[_DESCENT] = descent
            values[_EXTRA] = reflowed.getLineExtra(index)
            objects[0] = reflowed.getLineDirections(index)
            end = where + after if index == count - 1 else reflowed.getLineStart(index + 1)
            values[_HYPHEN] = pack_hyphen_edit(reflowed.getStartHyphenEdit(index), reflowed.getEndHyphenEdit(index))
            values[_MAY_PROTRUDE_FROM_TOP_OR_BOTTOM] |= _MAY_PROTRUDE_FROM_TOP_OR_BOTTOM_MASK if self._content_may_protrude(display, start, end) else 0
            if self._ellipsize_flag:
                values[_ELLIPSIS_START] = reflowed.getEllipsisStart(index)
                values[_ELLIPSIS_COUNT] = reflowed.getEllipsisCount(index)
            self._ints.insertAt(start_line + index, values)
            self._objects.insertAt(start_line + index, objects)
        self.updateBlocks(start_line, end_line - 1, count)
        builder._finish()
        with _reflow_lock:
            _reflow_cache['layout'] = reflowed
            _reflow_cache['builder'] = builder

    def _content_may_protrude(self, text, start, end):
        if isinstance(text, Spanned):
            if len(text.getSpans(start, end, ReplacementSpan.__javaclass__)) > 0:
                return True
        paint = self.getPaint()
        rect = _new_rect()
        if isinstance(text, PrecomputedText):
            text.getBounds(start, end, rect)
        elif end > start:
            paint.getTextBounds(unit_slice(text, start, end), 0, end - start, rect)
        else:
            rect.set(0, 0, 0, 0)
        metrics = paint.getFontMetricsInt()
        return rect.top < metrics.top or rect.bottom > metrics.bottom

    def _create_blocks(self):
        offset = _BLOCK_MINIMUM_CHARACTER_LENGTH
        self._number_of_blocks = 0
        text = self._display
        while True:
            offset = TextUtils.indexOf(text, '\n', offset)
            if offset < 0:
                self._add_block_at_offset(length(text))
                break
            self._add_block_at_offset(offset)
            offset += _BLOCK_MINIMUM_CHARACTER_LENGTH
        self._block_indices = [DynamicLayout.INVALID_BLOCK_INDEX] * len(self._block_end_lines)

    def getBlocksAlwaysNeedToBeRedrawn(self):
        return self._blocks_always_need_to_be_redrawn

    def _update_always_needs_to_be_redrawn(self, block_index):
        start_line = 0 if block_index == 0 else self._block_end_lines[block_index - 1] + 1
        end_line = self._block_end_lines[block_index]
        for line in range(start_line, end_line + 1):
            if self._get_content_may_protrude(line):
                if self._blocks_always_need_to_be_redrawn is None:
                    self._blocks_always_need_to_be_redrawn = set()
                self._blocks_always_need_to_be_redrawn.add(block_index)
                return
        if self._blocks_always_need_to_be_redrawn is not None:
            self._blocks_always_need_to_be_redrawn.discard(block_index)

    def _add_block_at_offset(self, offset):
        line = self.getLineForOffset(offset)
        if self._block_end_lines is None:
            self._block_end_lines = [line]
            self._update_always_needs_to_be_redrawn(self._number_of_blocks)
            self._number_of_blocks += 1
            return
        if line > self._block_end_lines[self._number_of_blocks - 1]:
            del self._block_end_lines[self._number_of_blocks:]
            self._block_end_lines.append(line)
            self._update_always_needs_to_be_redrawn(self._number_of_blocks)
            self._number_of_blocks += 1

    def updateBlocks(self, start_line, end_line, new_line_count):
        if self._block_end_lines is None:
            self._create_blocks()
            return
        first_block = -1
        last_block = -1
        for index in range(self._number_of_blocks):
            if self._block_end_lines[index] >= start_line:
                first_block = index
                break
        for index in range(first_block, self._number_of_blocks):
            if self._block_end_lines[index] >= end_line:
                last_block = index
                break
        last_block_end_line = self._block_end_lines[last_block]
        create_block_before = start_line > (0 if first_block == 0 else self._block_end_lines[first_block - 1] + 1)
        create_block = new_line_count > 0
        create_block_after = end_line < self._block_end_lines[last_block]
        added = int(create_block_before) + int(create_block) + int(create_block_after)
        removed = last_block - first_block + 1
        new_number = self._number_of_blocks + added - removed
        if new_number == 0:
            self._block_end_lines[0] = 0
            self._block_indices[0] = DynamicLayout.INVALID_BLOCK_INDEX
            self._number_of_blocks = 1
            return
        tail_ends = self._block_end_lines[last_block + 1:self._number_of_blocks]
        tail_indices = self._block_indices[last_block + 1:self._number_of_blocks]
        self._block_end_lines = self._block_end_lines[:first_block] + [0] * added + tail_ends
        self._block_indices = self._block_indices[:first_block] + [DynamicLayout.INVALID_BLOCK_INDEX] * added + tail_indices
        if added + removed != 0 and self._blocks_always_need_to_be_redrawn is not None:
            changed = added - removed
            updated = set()
            for block in self._blocks_always_need_to_be_redrawn:
                if block < first_block:
                    updated.add(block)
                if block > last_block:
                    updated.add(block + changed)
            self._blocks_always_need_to_be_redrawn = updated
        self._number_of_blocks = new_number
        delta_lines = new_line_count - (end_line - start_line + 1)
        if delta_lines != 0:
            new_first_changed = first_block + added
            for index in range(new_first_changed, self._number_of_blocks):
                self._block_end_lines[index] += delta_lines
        else:
            new_first_changed = self._number_of_blocks
        self._index_first_changed_block = min(self._index_first_changed_block, new_first_changed)
        block_index = first_block
        if create_block_before:
            self._block_end_lines[block_index] = start_line - 1
            self._update_always_needs_to_be_redrawn(block_index)
            self._block_indices[block_index] = DynamicLayout.INVALID_BLOCK_INDEX
            block_index += 1
        if create_block:
            self._block_end_lines[block_index] = start_line + new_line_count - 1
            self._update_always_needs_to_be_redrawn(block_index)
            self._block_indices[block_index] = DynamicLayout.INVALID_BLOCK_INDEX
            block_index += 1
        if create_block_after:
            self._block_end_lines[block_index] = last_block_end_line + delta_lines
            self._update_always_needs_to_be_redrawn(block_index)
            self._block_indices[block_index] = DynamicLayout.INVALID_BLOCK_INDEX

    def getBlockEndLines(self):
        return jvm.array_type('int')(self._block_end_lines)

    def getBlockIndices(self):
        return jvm.array_type('int')(self._block_indices)

    def getBlockIndex(self, index):
        return self._block_indices[index]

    def setBlockIndex(self, index, block_index):
        self._block_indices[index] = int(block_index)

    def getNumberOfBlocks(self):
        return self._number_of_blocks

    def getIndexFirstChangedBlock(self):
        return self._index_first_changed_block

    def setIndexFirstChangedBlock(self, index):
        self._index_first_changed_block = int(index)

    def getLineCount(self):
        return self._ints.size() - 1

    def getLineTop(self, line):
        return self._ints.getValue(line, _TOP)

    def getLineDescent(self, line):
        return self._ints.getValue(line, _DESCENT)

    def getLineExtra(self, line):
        return self._ints.getValue(line, _EXTRA)

    def getLineStart(self, line):
        return self._ints.getValue(line, _START) & _START_MASK

    def getLineContainsTab(self, line):
        return (self._ints.getValue(line, _TAB) & _TAB_MASK) != 0

    def getParagraphDirection(self, line):
        return self._ints.getValue(line, _DIR) >> _DIR_SHIFT

    def getLineDirections(self, line):
        return self._objects.getValue(line, 0)

    def getTopPadding(self):
        return self._top_padding

    def getBottomPadding(self):
        return self._bottom_padding

    def getStartHyphenEdit(self, line):
        return unpack_start_hyphen_edit(self._ints.getValue(line, _HYPHEN) & _HYPHEN_MASK)

    def getEndHyphenEdit(self, line):
        return unpack_end_hyphen_edit(self._ints.getValue(line, _HYPHEN) & _HYPHEN_MASK)

    def _get_content_may_protrude(self, line):
        return (self._ints.getValue(line, _MAY_PROTRUDE_FROM_TOP_OR_BOTTOM) & _MAY_PROTRUDE_FROM_TOP_OR_BOTTOM_MASK) != 0

    def getEllipsizedWidth(self):
        return self._dynamic_ellipsized_width

    def getEllipsisStart(self, line):
        if self._ellipsize_at is None:
            return 0
        return self._ints.getValue(line, _ELLIPSIS_START)

    def getEllipsisCount(self, line):
        if self._ellipsize_at is None:
            return 0
        return self._ints.getValue(line, _ELLIPSIS_COUNT)


def _new_rect():
    from onegram.emulation.android_graphics_rect import Rect
    return Rect()
