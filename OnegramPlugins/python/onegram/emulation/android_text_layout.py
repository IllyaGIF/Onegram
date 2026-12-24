import math

from onegram import jcollections, jvm
from onegram.emulation.android_graphics_paint import FontMetricsInt, Paint
from onegram.emulation.android_text import (ELLIPSIS_FILLER, GetChars, SpannableString, SpannableStringBuilder, Spanned, TextUtils, _TextUnits,
                                            get_chars, java_kind, length, object_class, typed_array, units)
from onegram.emulation.android_text_bidi import TextDirectionHeuristics
from onegram.emulation.android_text_style import (AlignmentSpan, CharacterStyle, LeadingMarginSpan, LeadingMarginSpan2, LineBackgroundSpan,
                                                  MetricAffectingSpan, ParagraphStyle, ReplacementSpan, TabStopSpan)
from onegram.emulation.java_lang_core import Enum, compose, define_enum, float32
from onegram.jvm import JavaObject, java_class

DIR_LEFT_TO_RIGHT = 1
DIR_RIGHT_TO_LEFT = -1
DIR_REQUEST_LTR = 1
DIR_REQUEST_RTL = -1
DIR_REQUEST_DEFAULT_LTR = 2
DIR_REQUEST_DEFAULT_RTL = -2
RUN_LENGTH_MASK = 0x03ffffff
RUN_LEVEL_SHIFT = 26
RUN_LEVEL_MASK = 0x3f
RUN_RTL_FLAG = 1 << RUN_LEVEL_SHIFT
TAB_INCREMENT = 20
_TAB = '\t'
_OBJECT_REPLACEMENT = chr(0xfffc)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _rect():
    from onegram.emulation.android_graphics_rect import Rect
    return Rect()


def _fill_style():
    from onegram.emulation.android_graphics_paint import Style
    return Style.FILL


def unit_slice(text, start, end):
    if isinstance(text, Ellipsizer):
        return text._unit_slice(start, end)
    return units(text)[start:end]


def paragraph_spans(text, start, end, kind):
    java = kind.__javaclass__ if isinstance(kind, type) else java_kind(kind)
    if start == end and start > 0:
        return typed_array(java, ())
    if isinstance(text, SpannableStringBuilder):
        return text.getSpans(start, end, java, False)
    return text.getSpans(start, end, java)


@java_class('android.text.TextPaint')
class TextPaint(Paint):
    def __init__(self, *arguments):
        Paint.__init__(self, *arguments)
        self.bgColor = 0
        self.baselineShift = 0
        self.linkColor = 0
        self.drawableState = None
        self.density = 1.0
        self.underlineColor = 0
        self.underlineThickness = 0.0

    def set(self, source):
        Paint.set(self, source)
        if isinstance(source, TextPaint):
            self.bgColor = source.bgColor
            self.baselineShift = source.baselineShift
            self.linkColor = source.linkColor
            self.drawableState = source.drawableState
            self.density = source.density
            self.underlineColor = source.underlineColor
            self.underlineThickness = source.underlineThickness

    def setUnderlineText(self, *arguments):
        if len(arguments) == 2:
            self.underlineColor = jcollections._int32(int(arguments[0]))
            self.underlineThickness = float32(arguments[1])
            return
        Paint.setUnderlineText(self, arguments[0])

    def getUnderlineThickness(self):
        if self.underlineColor != 0:
            return self.underlineThickness
        return Paint.getUnderlineThickness(self)


@java_class('android.text.Layout$Alignment')
class Alignment(Enum):
    pass


define_enum(Alignment, ('ALIGN_NORMAL', 'ALIGN_OPPOSITE', 'ALIGN_CENTER', 'ALIGN_LEFT', 'ALIGN_RIGHT'))


@java_class('android.text.Layout$Directions')
class Directions(JavaObject):
    def __init__(self, directions):
        self.mDirections = directions

    def getRunCount(self):
        return len(self.mDirections) // 2

    def getRunStart(self, run_index):
        return self.mDirections[run_index * 2]

    def getRunLength(self, run_index):
        return self.mDirections[run_index * 2 + 1] & RUN_LENGTH_MASK

    def getRunLevel(self, run_index):
        return (self.mDirections[run_index * 2 + 1] >> RUN_LEVEL_SHIFT) & RUN_LEVEL_MASK

    def isRunRtl(self, run_index):
        return (self.mDirections[run_index * 2 + 1] & RUN_RTL_FLAG) != 0


DIRS_ALL_LEFT_TO_RIGHT = Directions([0, RUN_LENGTH_MASK])
DIRS_ALL_RIGHT_TO_LEFT = Directions([0, RUN_LENGTH_MASK | RUN_RTL_FLAG])


@java_class('android.text.Layout$TabStops')
class TabStops(JavaObject):
    def __init__(self, increment, spans):
        self._stops = []
        self._increment = 0.0
        self.reset(increment, spans)

    def reset(self, increment, spans):
        self._increment = float32(increment)
        stops = []
        if spans is not None:
            for span in spans:
                if isinstance(span, TabStopSpan):
                    stops.append(float(span.getTabStop()))
            stops.sort()
        self._stops = stops

    def nextTab(self, horizontal):
        for stop in self._stops:
            if stop > horizontal:
                return stop
        return TabStops.nextDefaultStop(horizontal, self._increment)

    @staticmethod
    def nextDefaultStop(horizontal, increment):
        return float32(int((horizontal + increment) / increment) * increment)


class SpanSet(object):
    def __init__(self, kind):
        self._kind = kind.__javaclass__
        self.numberOfSpans = 0
        self.spans = []
        self.spanStarts = []
        self.spanEnds = []
        self.spanFlags = []

    def init(self, spanned, start, limit):
        found = spanned.getSpans(start, limit, self._kind)
        self.spans = []
        self.spanStarts = []
        self.spanEnds = []
        self.spanFlags = []
        for span in found:
            span_start = spanned.getSpanStart(span)
            span_end = spanned.getSpanEnd(span)
            if span_start == span_end:
                continue
            self.spans.append(span)
            self.spanStarts.append(span_start)
            self.spanEnds.append(span_end)
            self.spanFlags.append(spanned.getSpanFlags(span))
        self.numberOfSpans = len(self.spans)

    def hasSpansIntersecting(self, start, end):
        for index in range(self.numberOfSpans):
            if self.spanStarts[index] >= end or self.spanEnds[index] <= start:
                continue
            return True
        return False

    def getNextTransition(self, start, limit):
        for index in range(self.numberOfSpans):
            span_start = self.spanStarts[index]
            span_end = self.spanEnds[index]
            if start < span_start < limit:
                limit = span_start
            if start < span_end < limit:
                limit = span_end
        return limit

    def recycle(self):
        self.spans = []
        self.spanStarts = []
        self.spanEnds = []
        self.spanFlags = []
        self.numberOfSpans = 0


jvm.register(SpanSet, 'android.text.SpanSet')


@java_class('android.text.AndroidBidi')
class AndroidBidi(JavaObject):
    @staticmethod
    def bidi(direction, chars, levels):
        from onegram.emulation.java_text_icu import Bidi
        if chars is None or levels is None:
            raise _exc('java.lang.NullPointerException')
        size = len(chars)
        if len(levels) < size:
            raise _exc('java.lang.IndexOutOfBoundsException')
        if direction == DIR_REQUEST_RTL:
            request = Bidi.DIRECTION_RIGHT_TO_LEFT
        elif direction == DIR_REQUEST_DEFAULT_LTR:
            request = Bidi.DIRECTION_DEFAULT_LEFT_TO_RIGHT
        elif direction == DIR_REQUEST_DEFAULT_RTL:
            request = Bidi.DIRECTION_DEFAULT_RIGHT_TO_LEFT
        else:
            request = Bidi.DIRECTION_LEFT_TO_RIGHT
        bidi = Bidi(''.join(chars), 0, None, 0, size, request)
        for index in range(size):
            levels[index] = bidi.getLevelAt(index)
        return DIR_LEFT_TO_RIGHT if (bidi.getBaseLevel() & 1) == 0 else DIR_RIGHT_TO_LEFT

    @staticmethod
    def directions(direction, levels, level_start, chars, char_start, size):
        if size == 0:
            return DIRS_ALL_LEFT_TO_RIGHT
        base_level = 0 if direction == DIR_LEFT_TO_RIGHT else 1
        current_level = levels[level_start]
        min_level = current_level
        run_count = 1
        for index in range(level_start + 1, level_start + size):
            level = levels[index]
            if level != current_level:
                current_level = level
                run_count += 1
        visible_length = size
        if (current_level & 1) != (base_level & 1):
            visible_length -= 1
            while visible_length >= 0:
                character = chars[char_start + visible_length]
                if character == '\n':
                    visible_length -= 1
                    break
                if character != ' ' and character != '\t':
                    break
                visible_length -= 1
            visible_length += 1
            if visible_length != size:
                run_count += 1
        if run_count == 1 and min_level == base_level:
            if min_level & 1:
                return DIRS_ALL_RIGHT_TO_LEFT
            return DIRS_ALL_LEFT_TO_RIGHT
        runs = [0] * (run_count * 2)
        max_level = min_level
        level_bits = min_level << RUN_LEVEL_SHIFT
        position = 1
        previous = level_start
        current_level = min_level
        for index in range(level_start, level_start + visible_length):
            level = levels[index]
            if level != current_level:
                current_level = level
                if level > max_level:
                    max_level = level
                elif level < min_level:
                    min_level = level
                runs[position] = (index - previous) | level_bits
                position += 1
                runs[position] = index - level_start
                position += 1
                level_bits = current_level << RUN_LEVEL_SHIFT
                previous = index
        runs[position] = (level_start + visible_length - previous) | level_bits
        if visible_length < size:
            position += 1
            runs[position] = visible_length
            position += 1
            runs[position] = (size - visible_length) | (base_level << RUN_LEVEL_SHIFT)
        if (min_level & 1) == base_level:
            min_level += 1
            swap = max_level > min_level
        else:
            swap = run_count > 1
        if swap:
            for level in range(max_level - 1, min_level - 1, -1):
                index = 0
                while index < len(runs):
                    if levels[runs[index]] >= level:
                        end = index + 2
                        while end < len(runs) and levels[runs[end]] >= level:
                            end += 2
                        low = index
                        high = end - 2
                        while low < high:
                            runs[low], runs[high] = runs[high], runs[low]
                            runs[low + 1], runs[high + 1] = runs[high + 1], runs[low + 1]
                            low += 2
                            high -= 2
                        index = end + 2
                    else:
                        index += 2
        return Directions(runs)


class _AutoGrowArray(object):
    def __init__(self, default):
        self._values = []
        self._default = default

    def clear(self):
        self._values = []

    def clearWithReleasingLargeArray(self):
        self._values = []

    def resize(self, size):
        if size > len(self._values):
            self._values.extend([self._default] * (size - len(self._values)))
        else:
            del self._values[size:]

    def append(self, value):
        self._values.append(value)

    def get(self, index):
        return self._values[index]

    def set(self, index, value):
        self._values[index] = value

    def size(self):
        return len(self._values)

    def getRawArray(self):
        return self._values


@java_class('android.text.MeasuredParagraph')
class MeasuredParagraph(JavaObject):
    def __init__(self):
        self._spanned = None
        self._text_start = 0
        self._text_length = 0
        self._copied_buffer = None
        self._paragraph_direction = DIR_LEFT_TO_RIGHT
        self._ltr_without_bidi = False
        self._levels = _AutoGrowArray(0)
        self._whole_width = 0.0
        self._widths = _AutoGrowArray(0.0)
        self._span_end_cache = _AutoGrowArray(0)
        self._font_metrics = _AutoGrowArray(0)
        self._measured_text = None
        self._cached_paint = TextPaint()
        self._cached_metrics = None

    def recycle(self):
        self.release()

    def release(self):
        self._reset()

    def _reset(self):
        self._spanned = None
        self._copied_buffer = None
        self._whole_width = 0.0
        self._levels.clear()
        self._widths.clear()
        self._font_metrics.clear()
        self._span_end_cache.clear()
        self._measured_text = None

    def getTextLength(self):
        return self._text_length

    def getChars(self):
        return self._copied_buffer

    def getParagraphDir(self):
        return self._paragraph_direction

    def getDirections(self, start, end):
        if self._ltr_without_bidi:
            return DIRS_ALL_LEFT_TO_RIGHT
        return AndroidBidi.directions(self._paragraph_direction, self._levels.getRawArray(), start, self._copied_buffer, start, end - start)

    def getWholeWidth(self):
        return self._whole_width

    def getWidths(self):
        return self._widths

    def getSpanEndCache(self):
        return self._span_end_cache

    def getFontMetrics(self):
        return self._font_metrics

    def getMeasuredText(self):
        return self._measured_text

    def getWidth(self, start, end):
        if self._measured_text is None:
            total = 0.0
            for value in self._widths.getRawArray()[start:end]:
                total = float32(total + value)
            return total
        return self._measured_text.getWidth(start, end)

    def getBounds(self, start, end, bounds):
        self._measured_text.getBounds(start, end, bounds)

    def getFontMetricsInt(self, start, end, metrics):
        self._measured_text.getFontMetricsInt(start, end, metrics)

    def getCharWidthAt(self, offset):
        return self._measured_text.getCharWidthAt(offset)

    @staticmethod
    def buildForBidi(text, start, end, text_direction, recycle):
        measured = MeasuredParagraph() if recycle is None else recycle
        measured._reset_and_analyze_bidi(text, start, end, text_direction)
        return measured

    @staticmethod
    def buildForMeasurement(paint, text, start, end, text_direction, recycle):
        measured = MeasuredParagraph() if recycle is None else recycle
        measured._reset_and_analyze_bidi(text, start, end, text_direction)
        measured._widths.resize(measured._text_length)
        if measured._text_length == 0:
            return measured
        if measured._spanned is None:
            measured._apply_metrics_affecting_span(paint, None, None, start, end, None)
        else:
            span_start = start
            while span_start < end:
                span_end = measured._spanned.nextSpanTransition(span_start, end, MetricAffectingSpan.__javaclass__)
                spans = measured._spanned.getSpans(span_start, span_end, MetricAffectingSpan.__javaclass__)
                spans = TextUtils.removeEmptySpans(spans, measured._spanned, MetricAffectingSpan.__javaclass__)
                measured._apply_metrics_affecting_span(paint, None, spans, span_start, span_end, None)
                span_start = span_end
        return measured

    @staticmethod
    def buildForStaticLayout(paint, line_break_config, text, start, end, text_direction, hyphenation_mode, compute_layout, *arguments):
        from onegram.emulation.android_text_minikin import MeasuredTextBuilder
        if len(arguments) == 3:
            compute_bounds, hint, recycle = arguments
        else:
            compute_bounds = True
            hint, recycle = arguments
        measured = MeasuredParagraph() if recycle is None else recycle
        measured._reset_and_analyze_bidi(text, start, end, text_direction)
        if hint is None:
            builder = MeasuredTextBuilder(measured._copied_buffer).setComputeHyphenation(hyphenation_mode).setComputeLayout(
                compute_layout).setComputeBounds(compute_bounds)
        else:
            builder = MeasuredTextBuilder(hint._measured_text)
        if measured._text_length == 0:
            measured._measured_text = builder.build()
            return measured
        if measured._spanned is None:
            measured._apply_metrics_affecting_span(paint, line_break_config, None, start, end, builder)
            measured._span_end_cache.append(end)
        else:
            span_start = start
            while span_start < end:
                span_end = measured._spanned.nextSpanTransition(span_start, end, MetricAffectingSpan.__javaclass__)
                spans = measured._spanned.getSpans(span_start, span_end, MetricAffectingSpan.__javaclass__)
                spans = TextUtils.removeEmptySpans(spans, measured._spanned, MetricAffectingSpan.__javaclass__)
                measured._apply_metrics_affecting_span(paint, line_break_config, spans, span_start, span_end, builder)
                measured._span_end_cache.append(span_end)
                span_start = span_end
        measured._measured_text = builder.build()
        return measured

    def _reset_and_analyze_bidi(self, text, start, end, text_direction):
        self._reset()
        self._spanned = text if isinstance(text, Spanned) else None
        self._text_start = start
        self._text_length = end - start
        buffer = jvm.array_type('char')([''] * self._text_length)
        get_chars(text, start, end, buffer, 0)
        self._copied_buffer = buffer
        if self._spanned is not None:
            for span in self._spanned.getSpans(start, end, ReplacementSpan.__javaclass__):
                span_start = max(self._spanned.getSpanStart(span) - start, 0)
                span_end = min(self._spanned.getSpanEnd(span) - start, self._text_length)
                for index in range(span_start, span_end):
                    buffer[index] = _OBJECT_REPLACEMENT
        if ((text_direction is TextDirectionHeuristics.LTR or text_direction is TextDirectionHeuristics.FIRSTSTRONG_LTR
             or text_direction is TextDirectionHeuristics.ANYRTL_LTR) and TextUtils.doesNotNeedBidi(buffer, 0, self._text_length)):
            self._levels.clear()
            self._paragraph_direction = DIR_LEFT_TO_RIGHT
            self._ltr_without_bidi = True
            return
        if text_direction is TextDirectionHeuristics.LTR:
            request = DIR_REQUEST_LTR
        elif text_direction is TextDirectionHeuristics.RTL:
            request = DIR_REQUEST_RTL
        elif text_direction is TextDirectionHeuristics.FIRSTSTRONG_LTR:
            request = DIR_REQUEST_DEFAULT_LTR
        elif text_direction is TextDirectionHeuristics.FIRSTSTRONG_RTL:
            request = DIR_REQUEST_DEFAULT_RTL
        else:
            request = DIR_REQUEST_RTL if text_direction.isRtl(buffer, 0, self._text_length) else DIR_REQUEST_LTR
        self._levels.resize(self._text_length)
        self._paragraph_direction = AndroidBidi.bidi(request, buffer, self._levels.getRawArray())
        self._ltr_without_bidi = False

    def _apply_replacement_run(self, replacement, start, end, paint, builder):
        width = replacement.getSize(paint, self._spanned, start + self._text_start, end + self._text_start, self._cached_metrics)
        if builder is None:
            self._widths.set(start, float32(width))
            for index in range(start + 1, end):
                self._widths.set(index, 0.0)
            self._whole_width = float32(self._whole_width + width)
        else:
            builder.appendReplacementRun(paint, end - start, width)

    def _apply_style_run(self, start, end, paint, config, builder):
        if self._ltr_without_bidi:
            if builder is None:
                self._whole_width = float32(self._whole_width + paint.getTextRunAdvances(self._copied_buffer, start, end - start, start, end - start,
                                                                                         False, self._widths.getRawArray(), start))
            else:
                builder.appendStyleRun(paint, config, end - start, False)
            return
        levels = self._levels.getRawArray()
        level = levels[start]
        level_start = start
        level_end = start + 1
        while True:
            if level_end == end or levels[level_end] != level:
                is_rtl = (level & 1) != 0
                if builder is None:
                    level_length = level_end - level_start
                    self._whole_width = float32(self._whole_width + paint.getTextRunAdvances(
                        self._copied_buffer, level_start, level_length, level_start, level_length, is_rtl, self._widths.getRawArray(), level_start))
                else:
                    builder.appendStyleRun(paint, config, level_end - level_start, is_rtl)
                if level_end == end:
                    break
                level_start = level_end
                level = levels[level_end]
            level_end += 1

    def _apply_metrics_affecting_span(self, paint, config, spans, start, end, builder):
        self._cached_paint.set(paint)
        self._cached_paint.baselineShift = 0
        need_font_metrics = builder is not None
        if need_font_metrics and self._cached_metrics is None:
            self._cached_metrics = FontMetricsInt()
        replacement = None
        if spans is not None:
            for span in spans:
                if isinstance(span, ReplacementSpan):
                    replacement = span
                else:
                    span.updateMeasureState(self._cached_paint)
        start_in_buffer = start - self._text_start
        end_in_buffer = end - self._text_start
        if builder is not None:
            self._cached_paint.getFontMetricsInt(self._cached_metrics)
        if replacement is not None:
            self._apply_replacement_run(replacement, start_in_buffer, end_in_buffer, self._cached_paint, builder)
        else:
            self._apply_style_run(start_in_buffer, end_in_buffer, self._cached_paint, config, builder)
        if need_font_metrics:
            metrics = self._cached_metrics
            if self._cached_paint.baselineShift < 0:
                metrics.ascent += self._cached_paint.baselineShift
                metrics.top += self._cached_paint.baselineShift
            else:
                metrics.descent += self._cached_paint.baselineShift
                metrics.bottom += self._cached_paint.baselineShift
            self._font_metrics.append(metrics.top)
            self._font_metrics.append(metrics.bottom)
            self._font_metrics.append(metrics.ascent)
            self._font_metrics.append(metrics.descent)

    def breakText(self, limit, forwards, width):
        widths = self._widths.getRawArray()
        if forwards:
            index = 0
            while index < limit:
                width -= widths[index]
                if width < 0.0:
                    break
                index += 1
            while index > 0 and self._copied_buffer[index - 1] == ' ':
                index -= 1
            return index
        index = limit - 1
        while index >= 0:
            width -= widths[index]
            if width < 0.0:
                break
            index -= 1
        while index < limit - 1 and (self._copied_buffer[index + 1] == ' ' or widths[index + 1] == 0.0):
            index += 1
        return limit - index - 1

    def measure(self, start, limit):
        width = 0.0
        for value in self._widths.getRawArray()[start:limit]:
            width = float32(width + value)
        return width

    def getMemoryUsage(self):
        return self._measured_text.getMemoryUsage()


class _DecorationInfo(object):
    __slots__ = ('is_strike_thru_text', 'is_underline_text', 'underline_color', 'underline_thickness', 'start', 'end')

    def __init__(self):
        self.is_strike_thru_text = False
        self.is_underline_text = False
        self.underline_color = 0
        self.underline_thickness = 0.0
        self.start = -1
        self.end = -1

    def has_decoration(self):
        return self.is_strike_thru_text or self.is_underline_text or self.underline_color != 0

    def copy_info(self):
        copy = _DecorationInfo()
        copy.is_strike_thru_text = self.is_strike_thru_text
        copy.is_underline_text = self.is_underline_text
        copy.underline_color = self.underline_color
        copy.underline_thickness = self.underline_thickness
        return copy


def is_line_end_space(character):
    code = ord(character)
    return character == ' ' or character == '\t' or code == 0x1680 or (0x2000 <= code <= 0x200A and code != 0x2007) or code == 0x205F or code == 0x3000


def _equal_attributes(left, right):
    return (left.getColorFilter() is right.getColorFilter() and left.getMaskFilter() is right.getMaskFilter() and left.getShader() is right.getShader()
            and left.getTypeface() is right.getTypeface() and left.getXfermode() is right.getXfermode()
            and left.getTextLocales().equals(right.getTextLocales())
            and TextUtils.equals(left.getFontFeatureSettings(), right.getFontFeatureSettings())
            and TextUtils.equals(left.getFontVariationSettings(), right.getFontVariationSettings())
            and left.getShadowLayerRadius() == right.getShadowLayerRadius() and left.getShadowLayerDx() == right.getShadowLayerDx()
            and left.getShadowLayerDy() == right.getShadowLayerDy() and left.getShadowLayerColor() == right.getShadowLayerColor()
            and left.getFlags() == right.getFlags() and left.getHinting() == right.getHinting() and left.getStyle() is right.getStyle()
            and left.getColor() == right.getColor() and left.getStrokeWidth() == right.getStrokeWidth()
            and left.getStrokeMiter() == right.getStrokeMiter() and left.getStrokeCap() is right.getStrokeCap()
            and left.getStrokeJoin() is right.getStrokeJoin() and left.getTextAlign() is right.getTextAlign()
            and left.isElegantTextHeight() == right.isElegantTextHeight() and left.getTextSize() == right.getTextSize()
            and left.getTextScaleX() == right.getTextScaleX() and left.getTextSkewX() == right.getTextSkewX()
            and left.getLetterSpacing() == right.getLetterSpacing() and left.getWordSpacing() == right.getWordSpacing()
            and left.getStartHyphenEdit() == right.getStartHyphenEdit() and left.getEndHyphenEdit() == right.getEndHyphenEdit()
            and left.bgColor == right.bgColor and left.baselineShift == right.baselineShift and left.linkColor == right.linkColor
            and left.drawableState is right.drawableState and left.density == right.density and left.underlineColor == right.underlineColor
            and left.underlineThickness == right.underlineThickness)


def _update_metrics(metrics, previous_top, previous_ascent, previous_descent, previous_bottom, previous_leading):
    metrics.top = min(metrics.top, previous_top)
    metrics.ascent = min(metrics.ascent, previous_ascent)
    metrics.descent = max(metrics.descent, previous_descent)
    metrics.bottom = max(metrics.bottom, previous_bottom)
    metrics.leading = max(metrics.leading, previous_leading)


def _expand_metrics_from_paint(metrics, paint):
    previous = (metrics.top, metrics.ascent, metrics.descent, metrics.bottom, metrics.leading)
    paint.getFontMetricsInt(metrics)
    _update_metrics(metrics, *previous)


def _draw_stroke(paint, canvas, color, position, thickness, left, right, baseline):
    stroke_top = baseline + paint.baselineShift + position
    previous_color = paint.getColor()
    previous_style = paint.getStyle()
    previous_anti_alias = paint.isAntiAlias()
    paint.setStyle(_fill_style())
    paint.setAntiAlias(True)
    paint.setColor(color)
    canvas.drawRect(left, stroke_top, right, stroke_top + thickness, paint)
    paint.setStyle(previous_style)
    paint.setColor(previous_color)
    paint.setAntiAlias(previous_anti_alias)


def _run_character_advance(paint, text, start, end, context_start, context_end, is_rtl, offset, advances, advances_index):
    if advances is not None and end > start:
        values = [0.0] * (end - start)
        paint.getTextRunAdvances(text, start, end - start, context_start, context_end - context_start, is_rtl, values, 0)
        for index, value in enumerate(values):
            advances[advances_index + index] = value
    if end == start:
        return 0.0
    return paint.getRunAdvance(text, start, end, context_start, context_end, is_rtl, offset)


@java_class('android.text.TextLine')
class TextLine(JavaObject):
    _cached = [None, None, None]

    def __init__(self):
        self._paint = None
        self._text = None
        self._start = 0
        self._len = 0
        self._dir = DIR_LEFT_TO_RIGHT
        self._directions = None
        self._has_tabs = False
        self._tabs = None
        self._chars = ''
        self._chars_valid = False
        self._spanned = None
        self._computed = None
        self._use_fallback_extent = False
        self._ellipsis_start = 0
        self._ellipsis_end = 0
        self._added_width_for_justify = 0.0
        self._is_justifying = False
        self._work_paint = TextPaint()
        self._active_paint = TextPaint()
        self._metric_affecting_spans = SpanSet(MetricAffectingSpan)
        self._character_style_spans = SpanSet(CharacterStyle)
        self._replacement_spans = SpanSet(ReplacementSpan)
        self._decoration_info = _DecorationInfo()
        self._decorations = []

    @staticmethod
    def obtain():
        cached = TextLine._cached
        for index in range(len(cached) - 1, -1, -1):
            if cached[index] is not None:
                line = cached[index]
                cached[index] = None
                return line
        return TextLine()

    @staticmethod
    def recycle(line):
        line._text = None
        line._paint = None
        line._directions = None
        line._spanned = None
        line._tabs = None
        line._chars = ''
        line._computed = None
        line._use_fallback_extent = False
        line._metric_affecting_spans.recycle()
        line._character_style_spans.recycle()
        line._replacement_spans.recycle()
        cached = TextLine._cached
        for index in range(len(cached)):
            if cached[index] is None:
                cached[index] = line
                break
        return None

    def set(self, paint, text, start, limit, direction, directions, has_tabs, tab_stops, ellipsis_start, ellipsis_end, use_fallback_line_spacing):
        from onegram.emulation.android_text_static import PrecomputedText
        self._paint = paint
        self._text = text
        self._start = start
        self._len = limit - start
        self._dir = direction
        self._directions = directions
        self._use_fallback_extent = bool(use_fallback_line_spacing)
        if self._directions is None:
            raise _exc('java.lang.IllegalArgumentException', 'Directions cannot be null')
        self._has_tabs = bool(has_tabs)
        self._spanned = None
        has_replacement = False
        if isinstance(text, Spanned):
            self._spanned = text
            self._replacement_spans.init(text, start, limit)
            has_replacement = self._replacement_spans.numberOfSpans > 0
        self._computed = None
        if isinstance(text, PrecomputedText):
            self._computed = text
            if not self._computed.getParams().getTextPaint().equalsForTextMeasurement(paint):
                self._computed = None
        self._chars_valid = has_replacement
        chars = unit_slice(text, start, limit)
        if has_replacement:
            buffer = list(chars)
            index = start
            while index < limit:
                following = self._replacement_spans.getNextTransition(index, limit)
                if self._replacement_spans.hasSpansIntersecting(index, following) and (index - start >= ellipsis_end or following - start <= ellipsis_start):
                    buffer[index - start] = _OBJECT_REPLACEMENT
                    for position in range(index - start + 1, following - start):
                        buffer[position] = ELLIPSIS_FILLER
                index = following
            chars = ''.join(buffer)
        self._chars = chars
        self._tabs = tab_stops
        self._added_width_for_justify = 0.0
        self._is_justifying = False
        self._ellipsis_start = ellipsis_start if ellipsis_start != ellipsis_end else 0
        self._ellipsis_end = ellipsis_end if ellipsis_start != ellipsis_end else 0

    def _char_at(self, index):
        return self._chars[index]

    def justify(self, *arguments):
        justify_width = float(arguments[-1])
        end = self._len
        while end > 0 and is_line_end_space(self._chars[end - 1]):
            end -= 1
        spaces = self._count_stretchable_spaces(0, end)
        if spaces == 0:
            return
        width = abs(self.measure(end, False, None))
        self._added_width_for_justify = float32((justify_width - width) / spaces)
        self._is_justifying = True

    def draw(self, canvas, x, top, y, bottom):
        horizontal = 0.0
        run_count = self._directions.getRunCount()
        for run_index in range(run_count):
            run_start = self._directions.getRunStart(run_index)
            if run_start > self._len:
                break
            run_limit = min(run_start + self._directions.getRunLength(run_index), self._len)
            run_is_rtl = self._directions.isRunRtl(run_index)
            segment_start = run_start
            position = run_start if self._has_tabs else run_limit
            while position <= run_limit:
                if position == run_limit or self._chars[position] == _TAB:
                    horizontal += self._draw_run(canvas, segment_start, position, run_is_rtl, x + horizontal, top, y, bottom,
                                                 run_index != run_count - 1 or position != self._len)
                    if position != run_limit:
                        horizontal = self._dir * self.nextTab(horizontal * self._dir)
                    segment_start = position + 1
                position += 1

    def metrics(self, metrics, *arguments):
        return self.measure(self._len, False, metrics)

    def measure(self, offset, trailing, metrics, *arguments):
        if offset > self._len:
            raise _exc('java.lang.IndexOutOfBoundsException', 'offset(%d) should be less than line limit(%d)' % (offset, self._len))
        target = offset - 1 if trailing else offset
        if target < 0:
            return 0.0
        horizontal = 0.0
        run_count = self._directions.getRunCount()
        for run_index in range(run_count):
            run_start = self._directions.getRunStart(run_index)
            if run_start > self._len:
                break
            run_limit = min(run_start + self._directions.getRunLength(run_index), self._len)
            run_is_rtl = self._directions.isRunRtl(run_index)
            segment_start = run_start
            position = run_start if self._has_tabs else run_limit
            while position <= run_limit:
                if position == run_limit or self._chars[position] == _TAB:
                    in_segment = segment_start <= target < position
                    same_direction = (self._dir == DIR_RIGHT_TO_LEFT) == run_is_rtl
                    if in_segment and same_direction:
                        return horizontal + self._measure_run(segment_start, offset, position, run_is_rtl, metrics, None, 0)
                    width = self._measure_run(segment_start, position, position, run_is_rtl, metrics, None, 0)
                    horizontal += width if same_direction else -width
                    if in_segment:
                        return horizontal + self._measure_run(segment_start, offset, position, run_is_rtl, None, None, 0)
                    if position != run_limit:
                        if offset == position:
                            return horizontal
                        horizontal = self._dir * self.nextTab(horizontal * self._dir)
                        if target == position:
                            return horizontal
                    segment_start = position + 1
                position += 1
        return horizontal

    def measureAllBounds(self, bounds, advances):
        if bounds is None:
            raise _exc('java.lang.IllegalArgumentException', "bounds can't be null")
        if len(bounds) < 2 * self._len:
            raise _exc('java.lang.IndexOutOfBoundsException', "bounds doesn't have enough space to receive the result, needed: %d had: %d"
                       % (2 * self._len, len(bounds)))
        if advances is None:
            advances = [0.0] * self._len
        if len(advances) < self._len:
            raise _exc('java.lang.IndexOutOfBoundsException', "advance doesn't have enough space to receive the result, needed: %d had: %d"
                       % (self._len, len(advances)))
        horizontal = 0.0
        run_count = self._directions.getRunCount()
        for run_index in range(run_count):
            run_start = self._directions.getRunStart(run_index)
            if run_start > self._len:
                break
            run_limit = min(run_start + self._directions.getRunLength(run_index), self._len)
            run_is_rtl = self._directions.isRunRtl(run_index)
            segment_start = run_start
            position = run_start if self._has_tabs else run_limit
            while position <= run_limit:
                if position == run_limit or self._chars[position] == _TAB:
                    same_direction = (self._dir == DIR_RIGHT_TO_LEFT) == run_is_rtl
                    width = self._measure_run(segment_start, position, position, run_is_rtl, None, advances, segment_start)
                    old_horizontal = horizontal
                    horizontal += width if same_direction else -width
                    current = old_horizontal if same_direction else horizontal
                    offset = segment_start
                    while offset < position and offset < self._len:
                        if run_is_rtl:
                            bounds[2 * offset + 1] = current
                            current -= advances[offset]
                            bounds[2 * offset] = current
                        else:
                            bounds[2 * offset] = current
                            current += advances[offset]
                            bounds[2 * offset + 1] = current
                        offset += 1
                    if position != run_limit:
                        if run_is_rtl:
                            right_x = horizontal
                            horizontal = self._dir * self.nextTab(horizontal * self._dir)
                            left_x = horizontal
                        else:
                            left_x = horizontal
                            horizontal = self._dir * self.nextTab(horizontal * self._dir)
                            right_x = horizontal
                        bounds[2 * position] = left_x
                        bounds[2 * position + 1] = right_x
                        advances[position] = right_x - left_x
                    segment_start = position + 1
                position += 1

    def measureAllOffsets(self, trailing, metrics):
        measurement = [0.0] * (self._len + 1)
        horizontal = 0.0
        run_count = self._directions.getRunCount()
        for run_index in range(run_count):
            run_start = self._directions.getRunStart(run_index)
            if run_start > self._len:
                break
            run_limit = min(run_start + self._directions.getRunLength(run_index), self._len)
            run_is_rtl = self._directions.isRunRtl(run_index)
            segment_start = run_start
            position = run_start if self._has_tabs else run_limit
            while position <= run_limit:
                if position == run_limit or self._chars[position] == _TAB:
                    old_horizontal = horizontal
                    same_direction = (self._dir == DIR_RIGHT_TO_LEFT) == run_is_rtl
                    previous_segment_end = measurement[segment_start]
                    width = self._measure_run(segment_start, position, position, run_is_rtl, metrics, measurement, segment_start)
                    horizontal += width if same_direction else -width
                    current = old_horizontal if same_direction else horizontal
                    segment_limit = min(position, self._len)
                    for offset in range(segment_start, segment_limit + 1):
                        advance = 0.0
                        if offset < segment_limit:
                            advance = -measurement[offset] if run_is_rtl else measurement[offset]
                        if offset == segment_start and trailing[offset]:
                            measurement[offset] = previous_segment_end
                        elif offset != segment_limit or trailing[offset]:
                            measurement[offset] = current
                        current += advance
                    if position != run_limit:
                        if not trailing[position]:
                            measurement[position] = horizontal
                        horizontal = self._dir * self.nextTab(horizontal * self._dir)
                        if trailing[position + 1]:
                            measurement[position + 1] = horizontal
                    segment_start = position + 1
                position += 1
        if not trailing[self._len]:
            measurement[self._len] = horizontal
        return measurement

    def _draw_run(self, canvas, start, limit, run_is_rtl, x, top, y, bottom, need_width):
        if (self._dir == DIR_LEFT_TO_RIGHT) == run_is_rtl:
            width = -self._measure_run(start, limit, limit, run_is_rtl, None, None, 0)
            self._handle_run(start, limit, limit, run_is_rtl, canvas, x + width, top, y, bottom, None, False, None, 0)
            return width
        return self._handle_run(start, limit, limit, run_is_rtl, canvas, x, top, y, bottom, None, need_width, None, 0)

    def _measure_run(self, start, offset, limit, run_is_rtl, metrics, advances, advances_index):
        return self._handle_run(start, offset, limit, run_is_rtl, None, 0.0, 0, 0, 0, metrics, True, advances, advances_index)

    def getOffsetToLeftRightOf(self, cursor, to_left):
        line_start = 0
        line_end = self._len
        paragraph_is_rtl = self._dir == -1
        runs = self._directions.mDirections
        run_level = 0
        run_start = line_start
        run_limit = line_end
        new_caret = -1
        trailing = False
        if cursor == line_start:
            run_index = -2
        elif cursor == line_end:
            run_index = len(runs)
        else:
            run_index = 0
            while run_index < len(runs):
                run_start = line_start + runs[run_index]
                if cursor >= run_start:
                    run_limit = min(run_start + (runs[run_index + 1] & RUN_LENGTH_MASK), line_end)
                    if cursor < run_limit:
                        run_level = (runs[run_index + 1] >> RUN_LEVEL_SHIFT) & RUN_LEVEL_MASK
                        if cursor == run_start:
                            position = cursor - 1
                            previous_index = 0
                            while previous_index < len(runs):
                                previous_start = line_start + runs[previous_index]
                                if position >= previous_start:
                                    previous_limit = min(previous_start + (runs[previous_index + 1] & RUN_LENGTH_MASK), line_end)
                                    if position < previous_limit:
                                        previous_level = (runs[previous_index + 1] >> RUN_LEVEL_SHIFT) & RUN_LEVEL_MASK
                                        if previous_level < run_level:
                                            run_index = previous_index
                                            run_level = previous_level
                                            run_start = previous_start
                                            run_limit = previous_limit
                                            trailing = True
                                            break
                                previous_index += 2
                        break
                run_index += 2
            if run_index != len(runs):
                run_is_rtl = (run_level & 1) != 0
                advance = to_left == run_is_rtl
                if cursor != (run_limit if advance else run_start) or advance != trailing:
                    new_caret = self._get_offset_before_after(run_index, run_start, run_limit, run_is_rtl, cursor, advance)
                    if new_caret != (run_limit if advance else run_start):
                        return new_caret
        while True:
            advance = to_left == paragraph_is_rtl
            other_index = run_index + (2 if advance else -2)
            if 0 <= other_index < len(runs):
                other_start = line_start + runs[other_index]
                other_limit = min(other_start + (runs[other_index + 1] & RUN_LENGTH_MASK), line_end)
                other_level = (runs[other_index + 1] >> RUN_LEVEL_SHIFT) & RUN_LEVEL_MASK
                other_is_rtl = (other_level & 1) != 0
                advance = to_left == other_is_rtl
                if new_caret == -1:
                    new_caret = self._get_offset_before_after(other_index, other_start, other_limit, other_is_rtl,
                                                              other_start if advance else other_limit, advance)
                    if new_caret == (other_limit if advance else other_start):
                        run_index = other_index
                        run_level = other_level
                        continue
                    break
                if other_level < run_level:
                    new_caret = other_start if advance else other_limit
                break
            if new_caret == -1:
                new_caret = self._len + 1 if advance else -1
                break
            if new_caret <= line_end:
                new_caret = line_end if advance else line_start
            break
        return new_caret

    def _get_offset_before_after(self, run_index, run_start, run_limit, run_is_rtl, offset, after):
        if run_index < 0 or offset == (self._len if after else 0):
            if after:
                return TextUtils.getOffsetAfter(self._text, offset + self._start) - self._start
            return TextUtils.getOffsetBefore(self._text, offset + self._start) - self._start
        paint = self._work_paint
        paint.set(self._paint)
        if self._is_justifying:
            paint.setWordSpacing(self._added_width_for_justify)
        span_start = run_start
        if self._spanned is None or run_start == run_limit:
            span_limit = run_limit
        else:
            target = offset + 1 if after else offset
            limit = self._start + run_limit
            while True:
                span_limit = self._spanned.nextSpanTransition(self._start + span_start, limit, MetricAffectingSpan.__javaclass__) - self._start
                if span_limit >= target:
                    break
                span_start = span_limit
            spans = self._spanned.getSpans(self._start + span_start, self._start + span_limit, MetricAffectingSpan.__javaclass__)
            spans = TextUtils.removeEmptySpans(spans, self._spanned, MetricAffectingSpan.__javaclass__)
            if len(spans) > 0:
                replacement = None
                for span in spans:
                    if isinstance(span, ReplacementSpan):
                        replacement = span
                    else:
                        span.updateMeasureState(paint)
                if replacement is not None:
                    return span_limit if after else span_start
        cursor_option = Paint.CURSOR_AFTER if after else Paint.CURSOR_BEFORE
        return paint.getTextRunCursor(self._chars, span_start, span_limit, run_is_rtl, offset, cursor_option)

    def _expand_metrics_for_text(self, paint, start, end, context_start, context_end, run_is_rtl, metrics):
        previous = (metrics.top, metrics.ascent, metrics.descent, metrics.bottom, metrics.leading)
        if self._chars_valid or self._computed is None:
            paint.getFontMetricsInt(self._chars, start, end - start, context_start, context_end - context_start, run_is_rtl, metrics)
        else:
            self._computed.getFontMetricsInt(self._start + start, self._start + end, metrics)
        _update_metrics(metrics, *previous)

    def _get_run_advance(self, paint, start, end, context_start, context_end, run_is_rtl, offset, advances, advances_index):
        if self._chars_valid or self._computed is None or advances is not None:
            return _run_character_advance(paint, self._chars, start, end, context_start, context_end, run_is_rtl, offset, advances, advances_index)
        return self._computed.getWidth(start + self._start, end + self._start)

    def _handle_text(self, paint, start, end, context_start, context_end, run_is_rtl, canvas, x, top, y, bottom, metrics, need_width, offset,
                     decorations, advances, advances_index):
        if self._is_justifying:
            paint.setWordSpacing(self._added_width_for_justify)
        if metrics is not None:
            _expand_metrics_from_paint(metrics, paint)
        if end == start:
            return 0.0
        total_width = 0.0
        decoration_count = 0 if decorations is None else len(decorations)
        if need_width or (canvas is not None and (paint.bgColor != 0 or decoration_count != 0 or run_is_rtl)):
            total_width = self._get_run_advance(paint, start, end, context_start, context_end, run_is_rtl, offset, advances, advances_index)
        if run_is_rtl:
            left_x = x - total_width
            right_x = x
        else:
            left_x = x
            right_x = x + total_width
        if self._use_fallback_extent and metrics is not None:
            self._expand_metrics_for_text(paint, start, end, context_start, context_end, run_is_rtl, metrics)
        if canvas is not None:
            if paint.bgColor != 0:
                previous_color = paint.getColor()
                previous_style = paint.getStyle()
                paint.setColor(paint.bgColor)
                paint.setStyle(_fill_style())
                canvas.drawRect(left_x, top, right_x, bottom, paint)
                paint.setStyle(previous_style)
                paint.setColor(previous_color)
            canvas.drawTextRun(self._chars, start, end, context_start, context_end, left_x, y + paint.baselineShift, run_is_rtl, paint)
            for info in decorations or ():
                decoration_start = max(info.start, start)
                decoration_end = min(info.end, offset)
                start_advance = self._get_run_advance(paint, start, end, context_start, context_end, run_is_rtl, decoration_start, None, 0)
                end_advance = self._get_run_advance(paint, start, end, context_start, context_end, run_is_rtl, decoration_end, None, 0)
                if run_is_rtl:
                    decoration_left = right_x - end_advance
                    decoration_right = right_x - start_advance
                else:
                    decoration_left = left_x + start_advance
                    decoration_right = left_x + end_advance
                if info.underline_color != 0:
                    _draw_stroke(paint, canvas, info.underline_color, paint.getUnderlinePosition(), info.underline_thickness, decoration_left,
                                 decoration_right, y)
                if info.is_underline_text:
                    thickness = max(paint.getUnderlineThickness(), 1.0)
                    _draw_stroke(paint, canvas, paint.getColor(), paint.getUnderlinePosition(), thickness, decoration_left, decoration_right, y)
                if info.is_strike_thru_text:
                    thickness = max(paint.getStrikeThruThickness(), 1.0)
                    _draw_stroke(paint, canvas, paint.getColor(), paint.getStrikeThruPosition(), thickness, decoration_left, decoration_right, y)
        return -total_width if run_is_rtl else total_width

    def _handle_replacement(self, replacement, paint, start, limit, run_is_rtl, canvas, x, top, y, bottom, metrics, need_width):
        result = 0.0
        text_start = self._start + start
        text_limit = self._start + limit
        if need_width or (canvas is not None and run_is_rtl):
            previous = None
            if metrics is not None:
                previous = (metrics.top, metrics.ascent, metrics.descent, metrics.bottom, metrics.leading)
            result = replacement.getSize(paint, self._text, text_start, text_limit, metrics)
            if previous is not None:
                _update_metrics(metrics, *previous)
        if canvas is not None:
            if run_is_rtl:
                x -= result
            replacement.draw(canvas, self._text, text_start, text_limit, x, top, y, bottom, paint)
        return -result if run_is_rtl else result

    def _adjust_start_hyphen_edit(self, start, edit):
        return Paint.START_HYPHEN_EDIT_NO_EDIT if start > 0 else edit

    def _adjust_end_hyphen_edit(self, limit, edit):
        return Paint.END_HYPHEN_EDIT_NO_EDIT if limit < self._len else edit

    def _extract_decoration_info(self, paint, info):
        info.is_strike_thru_text = paint.isStrikeThruText()
        if info.is_strike_thru_text:
            paint.setStrikeThruText(False)
        info.is_underline_text = paint.isUnderlineText()
        if info.is_underline_text:
            paint.setUnderlineText(False)
        info.underline_color = paint.underlineColor
        info.underline_thickness = paint.underlineThickness
        paint.setUnderlineText(0, 0.0)

    def _handle_run(self, start, measure_limit, limit, run_is_rtl, canvas, x, top, y, bottom, metrics, need_width, advances, advances_index):
        if measure_limit < start or measure_limit > limit:
            raise _exc('java.lang.IndexOutOfBoundsException', 'measureLimit (%d) is out of start (%d) and limit (%d) bounds'
                       % (measure_limit, start, limit))
        if advances is not None and len(advances) - advances_index < measure_limit - start:
            raise _exc('java.lang.IndexOutOfBoundsException', "advances doesn't have enough space to receive the result")
        if start == measure_limit:
            paint = self._work_paint
            paint.set(self._paint)
            if metrics is not None:
                _expand_metrics_from_paint(metrics, paint)
            return 0.0
        if self._spanned is None:
            needs_span_measurement = False
        else:
            self._metric_affecting_spans.init(self._spanned, self._start + start, self._start + limit)
            self._character_style_spans.init(self._spanned, self._start + start, self._start + limit)
            needs_span_measurement = self._metric_affecting_spans.numberOfSpans != 0 or self._character_style_spans.numberOfSpans != 0
        if not needs_span_measurement:
            paint = self._work_paint
            paint.set(self._paint)
            paint.setStartHyphenEdit(self._adjust_start_hyphen_edit(start, paint.getStartHyphenEdit()))
            paint.setEndHyphenEdit(self._adjust_end_hyphen_edit(limit, paint.getEndHyphenEdit()))
            return self._handle_text(paint, start, limit, start, limit, run_is_rtl, canvas, x, top, y, bottom, metrics, need_width, measure_limit,
                                     None, advances, advances_index)
        original_x = x
        metric_spans = self._metric_affecting_spans
        style_spans = self._character_style_spans
        index = start
        while index < measure_limit:
            paint = self._work_paint
            paint.set(self._paint)
            following = metric_spans.getNextTransition(self._start + index, self._start + limit) - self._start
            measure_end = min(following, measure_limit)
            replacement = None
            for position in range(metric_spans.numberOfSpans):
                if metric_spans.spanStarts[position] >= self._start + measure_end or metric_spans.spanEnds[position] <= self._start + index:
                    continue
                inside_ellipsis = (self._start + self._ellipsis_start <= metric_spans.spanStarts[position]
                                   and metric_spans.spanEnds[position] <= self._start + self._ellipsis_end)
                span = metric_spans.spans[position]
                if isinstance(span, ReplacementSpan):
                    replacement = span if not inside_ellipsis else None
                else:
                    span.updateDrawState(paint)
            if replacement is not None:
                width = self._handle_replacement(replacement, paint, index, measure_end, run_is_rtl, canvas, x, top, y, bottom, metrics,
                                                 need_width or measure_end < measure_limit)
                x += width
                if advances is not None:
                    advances[advances_index + index - start] = -width if run_is_rtl else width
                    for position in range(index + 1, measure_end):
                        advances[advances_index + position - start] = 0.0
                index = following
                continue
            active = self._active_paint
            active.set(self._paint)
            active_start = index
            active_end = measure_end
            info = self._decoration_info
            self._decorations = []
            position = index
            while position < measure_end:
                next_position = style_spans.getNextTransition(self._start + position, self._start + following) - self._start
                offset = min(next_position, measure_end)
                paint.set(self._paint)
                for style_index in range(style_spans.numberOfSpans):
                    if style_spans.spanStarts[style_index] >= self._start + offset or style_spans.spanEnds[style_index] <= self._start + position:
                        continue
                    style_spans.spans[style_index].updateDrawState(paint)
                self._extract_decoration_info(paint, info)
                if position == index:
                    active.set(paint)
                elif not _equal_attributes(paint, active):
                    active.setStartHyphenEdit(self._adjust_start_hyphen_edit(active_start, self._paint.getStartHyphenEdit()))
                    active.setEndHyphenEdit(self._adjust_end_hyphen_edit(active_end, self._paint.getEndHyphenEdit()))
                    x += self._handle_text(active, active_start, active_end, index, following, run_is_rtl, canvas, x, top, y, bottom, metrics,
                                           need_width or active_end < measure_limit, min(active_end, measure_end), self._decorations, advances,
                                           advances_index + active_start - start)
                    active_start = position
                    active.set(paint)
                    self._decorations = []
                active_end = next_position
                if info.has_decoration():
                    copy = info.copy_info()
                    copy.start = position
                    copy.end = next_position
                    self._decorations.append(copy)
                position = next_position
            active.setStartHyphenEdit(self._adjust_start_hyphen_edit(active_start, self._paint.getStartHyphenEdit()))
            active.setEndHyphenEdit(self._adjust_end_hyphen_edit(active_end, self._paint.getEndHyphenEdit()))
            x += self._handle_text(active, active_start, active_end, index, following, run_is_rtl, canvas, x, top, y, bottom, metrics,
                                   need_width or active_end < measure_limit, min(active_end, measure_end), self._decorations, advances,
                                   advances_index + active_start - start)
            index = following
        return x - original_x

    def nextTab(self, horizontal):
        if self._tabs is not None:
            return self._tabs.nextTab(horizontal)
        return TabStops.nextDefaultStop(horizontal, TAB_INCREMENT)

    def _count_stretchable_spaces(self, start, end):
        return self._chars[start:end].count(' ')

    @staticmethod
    def isLineEndSpace(character):
        return is_line_end_space(character)


def _line_horizontal_setup(layout, line):
    start = layout.getLineStart(line)
    end = layout.getLineEnd(line)
    tab_stops = None
    if layout.getLineContainsTab(line) and isinstance(layout._text, Spanned):
        tabs = paragraph_spans(layout._text, start, end, TabStopSpan)
        if len(tabs) > 0:
            tab_stops = TabStops(TAB_INCREMENT, tabs)
    line_object = TextLine.obtain()
    line_object.set(layout._paint, layout._text, start, end, layout.getParagraphDirection(line), layout.getLineDirections(line),
                    layout.getLineContainsTab(line), tab_stops, layout.getEllipsisStart(line),
                    layout.getEllipsisStart(line) + layout.getEllipsisCount(line), layout.isFallbackLineSpacingEnabled())
    return line_object


class _HorizontalMeasurementProvider(object):
    def __init__(self, layout, line, primary):
        self._layout = layout
        self._line = line
        self._primary = primary
        self._horizontals = None
        self._line_start = 0
        if layout.getLineDirections(line) is not DIRS_ALL_LEFT_TO_RIGHT:
            self._horizontals = layout._get_line_horizontals(line, False, primary)
            self._line_start = layout.getLineStart(line)

    def get(self, offset):
        index = offset - self._line_start
        if self._horizontals is None or index < 0 or index >= len(self._horizontals):
            if self._primary:
                return self._layout.getPrimaryHorizontal(offset)
            return self._layout.getSecondaryHorizontal(offset)
        return self._horizontals[index]


def _alignment_for_direction(alignment, direction):
    if alignment is Alignment.ALIGN_LEFT:
        return Alignment.ALIGN_NORMAL if direction == DIR_LEFT_TO_RIGHT else Alignment.ALIGN_OPPOSITE
    if alignment is Alignment.ALIGN_RIGHT:
        return Alignment.ALIGN_OPPOSITE if direction == DIR_LEFT_TO_RIGHT else Alignment.ALIGN_NORMAL
    return alignment


@java_class('android.text.Layout')
class Layout(JavaObject):
    BREAK_STRATEGY_SIMPLE = 0
    BREAK_STRATEGY_HIGH_QUALITY = 1
    BREAK_STRATEGY_BALANCED = 2
    HYPHENATION_FREQUENCY_NONE = 0
    HYPHENATION_FREQUENCY_NORMAL = 1
    HYPHENATION_FREQUENCY_FULL = 2
    HYPHENATION_FREQUENCY_NORMAL_FAST = 3
    HYPHENATION_FREQUENCY_FULL_FAST = 4
    JUSTIFICATION_MODE_NONE = 0
    JUSTIFICATION_MODE_INTER_WORD = 1
    DEFAULT_LINESPACING_MULTIPLIER = 1.0
    DEFAULT_LINESPACING_ADDITION = 0.0
    DIR_LEFT_TO_RIGHT = DIR_LEFT_TO_RIGHT
    DIR_RIGHT_TO_LEFT = DIR_RIGHT_TO_LEFT
    TEXT_SELECTION_LAYOUT_RIGHT_TO_LEFT = 0
    TEXT_SELECTION_LAYOUT_LEFT_TO_RIGHT = 1
    Alignment = Alignment
    Directions = Directions
    TabStops = TabStops
    DIRS_ALL_LEFT_TO_RIGHT = DIRS_ALL_LEFT_TO_RIGHT
    DIRS_ALL_RIGHT_TO_LEFT = DIRS_ALL_RIGHT_TO_LEFT

    def __init__(self, text, paint, width, alignment, *arguments):
        if len(arguments) == 2:
            self._init_layout(text, paint, width, alignment, TextDirectionHeuristics.FIRSTSTRONG_LTR, arguments[0], arguments[1], False, False, 0,
                              None, 2147483647, 0, 0, None, None, 0, None)
        elif len(arguments) == 3:
            self._init_layout(text, paint, width, alignment, arguments[0], arguments[1], arguments[2], False, False, 0, None, 2147483647, 0, 0, None,
                              None, 0, None)
        else:
            self._init_layout(text, paint, width, alignment, *arguments)

    def _init_layout(self, text, paint, width, alignment, text_direction, spacing_multiplier, spacing_addition, include_pad, fallback_line_spacing,
                     ellipsized_width, ellipsize, max_lines, break_strategy, hyphenation_frequency, left_indents, right_indents, justification_mode,
                     line_break_config):
        if width < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Layout: %d < 0' % width)
        if paint is not None:
            paint.bgColor = 0
            paint.baselineShift = 0
        self._text = text
        self._paint = paint
        self._width = int(width)
        self._alignment = alignment
        self._spacing_multiplier = float32(spacing_multiplier)
        self._spacing_addition = float32(spacing_addition)
        self._spanned_text = isinstance(text, Spanned)
        self._text_direction = text_direction
        self._include_pad = include_pad
        self._fallback_line_spacing = fallback_line_spacing
        self._ellipsized_width = width if ellipsize is None else ellipsized_width
        self._ellipsize = ellipsize
        self._max_lines = max_lines
        self._break_strategy = break_strategy
        self._hyphenation_frequency = hyphenation_frequency
        self._left_indents_layout = left_indents
        self._right_indents_layout = right_indents
        self._justification_mode = justification_mode
        self._line_break_config = line_break_config
        self._work_paint = TextPaint()
        self._line_background_spans = None

    def _replace_with(self, text, paint, width, alignment, spacing_multiplier, spacing_addition):
        if width < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Layout: %d < 0' % width)
        self._text = text
        self._paint = paint
        self._width = int(width)
        self._alignment = alignment
        self._spacing_multiplier = float32(spacing_multiplier)
        self._spacing_addition = float32(spacing_addition)
        self._spanned_text = isinstance(text, Spanned)

    @staticmethod
    def getDesiredWidth(source, *arguments):
        if len(arguments) == 1:
            return Layout.getDesiredWidth(source, 0, length(source), arguments[0])
        start, end, paint = arguments[0], arguments[1], arguments[2]
        text_direction = arguments[3] if len(arguments) > 3 else TextDirectionHeuristics.FIRSTSTRONG_LTR
        return Layout.getDesiredWidthWithLimit(source, start, end, paint, text_direction, 3.4028234663852886e38)

    @staticmethod
    def getDesiredWidthWithLimit(source, start, end, paint, text_direction, upper_limit, *arguments):
        need = 0.0
        index = start
        while index <= end:
            following = TextUtils.indexOf(source, '\n', index, end)
            if following < 0:
                following = end
            width = _measure_paragraph(paint, source, index, following, text_direction)
            if width > upper_limit:
                return upper_limit
            if width > need:
                need = width
            index = following + 1
        return need

    def draw(self, canvas, *arguments):
        if not arguments:
            self._draw(canvas, None, None, None, None, 0)
        elif len(arguments) == 3:
            self._draw(canvas, None, None, arguments[0], arguments[1], arguments[2])
        else:
            self._draw(canvas, *arguments)

    def _draw(self, canvas, highlight_paths, highlight_paints, selection_path, selection_paint, cursor_offset_vertical):
        line_range = self.getLineRangeForDraw(canvas)
        first_line = TextUtils.unpackRangeStartFromLong(line_range)
        last_line = TextUtils.unpackRangeEndFromLong(line_range)
        if last_line < 0:
            return
        self.drawWithoutText(canvas, highlight_paths, highlight_paints, selection_path, selection_paint, cursor_offset_vertical, first_line, last_line)
        self.drawText(canvas, first_line, last_line)

    def drawText(self, canvas, *lines):
        if not lines:
            line_range = self.getLineRangeForDraw(canvas)
            first_line = TextUtils.unpackRangeStartFromLong(line_range)
            last_line = TextUtils.unpackRangeEndFromLong(line_range)
            if last_line < 0:
                return
        else:
            first_line, last_line = lines
        self._draw_text(canvas, first_line, last_line)

    def drawBackground(self, canvas, *lines):
        if not lines:
            line_range = self.getLineRangeForDraw(canvas)
            first_line = TextUtils.unpackRangeStartFromLong(line_range)
            last_line = TextUtils.unpackRangeEndFromLong(line_range)
            if last_line < 0:
                return
        else:
            first_line, last_line = lines
        self._draw_background(canvas, first_line, last_line)

    def drawWithoutText(self, canvas, highlight_paths, highlight_paints, selection_path, selection_paint, cursor_offset_vertical, first_line, last_line):
        self._draw_background(canvas, first_line, last_line)
        self.drawHighlights(canvas, highlight_paths, highlight_paints, selection_path, selection_paint, cursor_offset_vertical, first_line, last_line)

    def drawHighlights(self, canvas, highlight_paths, highlight_paints, selection_path, selection_paint, cursor_offset_vertical, first_line, last_line):
        if highlight_paths is None and highlight_paints is None:
            return
        if cursor_offset_vertical != 0:
            canvas.translate(0, cursor_offset_vertical)
        try:
            if highlight_paths is not None:
                if highlight_paints is None:
                    raise _exc('java.lang.IllegalArgumentException', 'if highlight is specified, highlightPaint must be specified.')
                paths = list(jcollections._source_items(highlight_paths))
                paints = list(jcollections._source_items(highlight_paints))
                if len(paints) != len(paths):
                    raise _exc('java.lang.IllegalArgumentException', 'The highlight path size is different from the size of highlight paints')
                for path, paint in zip(paths, paints):
                    if path is not None:
                        canvas.drawPath(path, paint)
            if selection_path is not None:
                canvas.drawPath(selection_path, selection_paint)
        finally:
            if cursor_offset_vertical != 0:
                canvas.translate(0, -cursor_offset_vertical)

    def _is_justification_required(self, line):
        if self._justification_mode == Layout.JUSTIFICATION_MODE_NONE:
            return False
        line_end = self.getLineEnd(line)
        return line_end < length(self._text) and unit_slice(self._text, line_end - 1, line_end) != '\n'

    def _get_justify_width(self, line):
        paragraph_alignment = self._alignment
        left = 0
        right = self._width
        direction = self.getParagraphDirection(line)
        spans = ()
        if self._spanned_text:
            spanned = self._text
            start = self.getLineStart(line)
            first_paragraph_line = start == 0 or spanned.charAt(start - 1) == '\n'
            if first_paragraph_line:
                span_end = spanned.nextSpanTransition(start, length(spanned), ParagraphStyle.__javaclass__)
                spans = paragraph_spans(spanned, start, span_end, ParagraphStyle)
                for span in reversed(list(spans)):
                    if isinstance(span, AlignmentSpan):
                        paragraph_alignment = span.getAlignment()
                        break
            use_first_line_margin = first_paragraph_line
            for span in spans:
                if isinstance(span, LeadingMarginSpan2):
                    count = span.getLeadingMarginLineCount()
                    start_line = self.getLineForOffset(spanned.getSpanStart(span))
                    if line < start_line + count:
                        use_first_line_margin = True
                        break
            for span in spans:
                if isinstance(span, LeadingMarginSpan):
                    if direction == DIR_RIGHT_TO_LEFT:
                        right -= span.getLeadingMargin(use_first_line_margin)
                    else:
                        left += span.getLeadingMargin(use_first_line_margin)
        alignment = _alignment_for_direction(paragraph_alignment, direction)
        if alignment is Alignment.ALIGN_NORMAL:
            if direction == DIR_LEFT_TO_RIGHT:
                indent_width = self.getIndentAdjust(line, Alignment.ALIGN_LEFT)
            else:
                indent_width = -self.getIndentAdjust(line, Alignment.ALIGN_RIGHT)
        elif alignment is Alignment.ALIGN_OPPOSITE:
            if direction == DIR_LEFT_TO_RIGHT:
                indent_width = -self.getIndentAdjust(line, Alignment.ALIGN_RIGHT)
            else:
                indent_width = self.getIndentAdjust(line, Alignment.ALIGN_LEFT)
        else:
            indent_width = self.getIndentAdjust(line, Alignment.ALIGN_CENTER)
        return right - left - indent_width

    def _draw_text(self, canvas, first_line, last_line):
        previous_line_bottom = self.getLineTop(first_line)
        previous_line_end = self.getLineStart(first_line)
        spans = ()
        span_end = 0
        paint = self._work_paint
        paint.set(self._paint)
        text = self._text
        paragraph_alignment = self._alignment
        tab_stops = None
        tab_stops_initialized = False
        text_line = TextLine.obtain()
        try:
            for line in range(first_line, last_line + 1):
                start = previous_line_end
                previous_line_end = self.getLineStart(line + 1)
                justify = self._is_justification_required(line)
                end = self._get_line_visible_end(line, start, previous_line_end, True)
                paint.setStartHyphenEdit(self.getStartHyphenEdit(line))
                paint.setEndHyphenEdit(self.getEndHyphenEdit(line))
                line_top = previous_line_bottom
                line_bottom = self.getLineTop(line + 1)
                previous_line_bottom = line_bottom
                line_baseline = line_bottom - self.getLineDescent(line)
                direction = self.getParagraphDirection(line)
                left = 0
                right = self._width
                if self._spanned_text:
                    text_length = length(text)
                    first_paragraph_line = start == 0 or text.charAt(start - 1) == '\n'
                    if start >= span_end and (line == first_line or first_paragraph_line):
                        span_end = text.nextSpanTransition(start, text_length, ParagraphStyle.__javaclass__)
                        spans = paragraph_spans(text, start, span_end, ParagraphStyle)
                        paragraph_alignment = self._alignment
                        for span in reversed(list(spans)):
                            if isinstance(span, AlignmentSpan):
                                paragraph_alignment = span.getAlignment()
                                break
                        tab_stops_initialized = False
                    use_first_line_margin = first_paragraph_line
                    for span in spans:
                        if isinstance(span, LeadingMarginSpan2):
                            count = span.getLeadingMarginLineCount()
                            start_line = self.getLineForOffset(text.getSpanStart(span))
                            if line < start_line + count:
                                use_first_line_margin = True
                                break
                    for span in spans:
                        if isinstance(span, LeadingMarginSpan):
                            if direction == DIR_RIGHT_TO_LEFT:
                                span.drawLeadingMargin(canvas, paint, right, direction, line_top, line_baseline, line_bottom, text, start, end,
                                                       first_paragraph_line, self)
                                right -= span.getLeadingMargin(use_first_line_margin)
                            else:
                                span.drawLeadingMargin(canvas, paint, left, direction, line_top, line_baseline, line_bottom, text, start, end,
                                                       first_paragraph_line, self)
                                left += span.getLeadingMargin(use_first_line_margin)
                has_tab = self.getLineContainsTab(line)
                if has_tab and not tab_stops_initialized:
                    if tab_stops is None:
                        tab_stops = TabStops(TAB_INCREMENT, spans)
                    else:
                        tab_stops.reset(TAB_INCREMENT, spans)
                    tab_stops_initialized = True
                alignment = _alignment_for_direction(paragraph_alignment, direction)
                if alignment is Alignment.ALIGN_NORMAL:
                    if direction == DIR_LEFT_TO_RIGHT:
                        indent_width = self.getIndentAdjust(line, Alignment.ALIGN_LEFT)
                        x = left + indent_width
                    else:
                        indent_width = -self.getIndentAdjust(line, Alignment.ALIGN_RIGHT)
                        x = right - indent_width
                else:
                    maximum = int(self._get_line_extent(line, tab_stops, False))
                    if alignment is Alignment.ALIGN_OPPOSITE:
                        if direction == DIR_LEFT_TO_RIGHT:
                            indent_width = -self.getIndentAdjust(line, Alignment.ALIGN_RIGHT)
                            x = right - maximum - indent_width
                        else:
                            indent_width = self.getIndentAdjust(line, Alignment.ALIGN_LEFT)
                            x = left - maximum + indent_width
                    else:
                        indent_width = self.getIndentAdjust(line, Alignment.ALIGN_CENTER)
                        maximum = maximum & ~1
                        x = ((right + left - maximum) >> 1) + indent_width
                directions = self.getLineDirections(line)
                if directions is DIRS_ALL_LEFT_TO_RIGHT and not self._spanned_text and not has_tab and not justify:
                    canvas.drawText(text, start, end, x, line_baseline, paint)
                else:
                    text_line.set(paint, text, start, end, direction, directions, has_tab, tab_stops, self.getEllipsisStart(line),
                                  self.getEllipsisStart(line) + self.getEllipsisCount(line), self.isFallbackLineSpacingEnabled())
                    if justify:
                        text_line.justify(right - left - indent_width)
                    text_line.draw(canvas, x, line_top, line_baseline, line_bottom)
        finally:
            TextLine.recycle(text_line)

    def _draw_background(self, canvas, first_line, last_line):
        if not self._spanned_text:
            return
        if self._line_background_spans is None:
            self._line_background_spans = SpanSet(LineBackgroundSpan)
        buffer = self._text
        text_length = length(buffer)
        background_spans = self._line_background_spans
        background_spans.init(buffer, 0, text_length)
        if background_spans.numberOfSpans > 0:
            previous_line_bottom = self.getLineTop(first_line)
            previous_line_end = self.getLineStart(first_line)
            spans = []
            paint = self._paint
            span_end = 0
            width = self._width
            for line in range(first_line, last_line + 1):
                start = previous_line_end
                end = self.getLineStart(line + 1)
                previous_line_end = end
                line_top = previous_line_bottom
                line_bottom = self.getLineTop(line + 1)
                previous_line_bottom = line_bottom
                line_baseline = line_bottom - self.getLineDescent(line)
                if end >= span_end:
                    span_end = background_spans.getNextTransition(start, text_length)
                    spans = []
                    if start != end or start == 0:
                        for index in range(background_spans.numberOfSpans):
                            if background_spans.spanStarts[index] >= end or background_spans.spanEnds[index] <= start:
                                continue
                            spans.append(background_spans.spans[index])
                for span in spans:
                    span.drawBackground(canvas, paint, 0, width, line_top, line_baseline, line_bottom, buffer, start, end, line)
        background_spans.recycle()

    def getLineRangeForDraw(self, canvas):
        bounds = _rect()
        if not canvas.getClipBounds(bounds):
            return TextUtils.packRangeInLong(0, -1)
        top = max(bounds.top, 0)
        bottom = min(self.getLineTop(self.getLineCount()), bounds.bottom)
        if top >= bottom:
            return TextUtils.packRangeInLong(0, -1)
        return TextUtils.packRangeInLong(self.getLineForVertical(top), self.getLineForVertical(bottom))

    def _get_line_start_position(self, line, left, right):
        alignment = _alignment_for_direction(self.getParagraphAlignment(line), self.getParagraphDirection(line))
        direction = self.getParagraphDirection(line)
        if alignment is Alignment.ALIGN_NORMAL:
            if direction == DIR_LEFT_TO_RIGHT:
                return left + self.getIndentAdjust(line, Alignment.ALIGN_LEFT)
            return right + self.getIndentAdjust(line, Alignment.ALIGN_RIGHT)
        tab_stops = None
        if self._spanned_text and self.getLineContainsTab(line):
            spanned = self._text
            start = self.getLineStart(line)
            span_end = spanned.nextSpanTransition(start, length(spanned), TabStopSpan.__javaclass__)
            tab_spans = paragraph_spans(spanned, start, span_end, TabStopSpan)
            if len(tab_spans) > 0:
                tab_stops = TabStops(TAB_INCREMENT, tab_spans)
        maximum = int(self._get_line_extent(line, tab_stops, False))
        if alignment is Alignment.ALIGN_OPPOSITE:
            if direction == DIR_LEFT_TO_RIGHT:
                return right - maximum + self.getIndentAdjust(line, Alignment.ALIGN_RIGHT)
            return left - maximum + self.getIndentAdjust(line, Alignment.ALIGN_LEFT)
        maximum = maximum & ~1
        return (left + right - maximum) >> (1 + self.getIndentAdjust(line, Alignment.ALIGN_CENTER))

    def increaseWidthTo(self, width):
        if width < self._width:
            raise _exc('java.lang.RuntimeException', 'attempted to reduce Layout width')
        self._width = int(width)

    def getHeight(self, *cap):
        return self.getLineTop(self.getLineCount())

    def getLineCount(self):
        raise _exc('java.lang.AbstractMethodError', 'getLineCount')

    def getLineBounds(self, line, bounds):
        if bounds is not None:
            bounds.left = 0
            bounds.top = self.getLineTop(line)
            bounds.right = self._width
            bounds.bottom = self.getLineTop(line + 1)
        return self.getLineBaseline(line)

    def getLineTop(self, line):
        raise _exc('java.lang.AbstractMethodError', 'getLineTop')

    def getLineDescent(self, line):
        raise _exc('java.lang.AbstractMethodError', 'getLineDescent')

    def getLineStart(self, line):
        raise _exc('java.lang.AbstractMethodError', 'getLineStart')

    def getParagraphDirection(self, line):
        raise _exc('java.lang.AbstractMethodError', 'getParagraphDirection')

    def getLineContainsTab(self, line):
        raise _exc('java.lang.AbstractMethodError', 'getLineContainsTab')

    def getLineDirections(self, line):
        raise _exc('java.lang.AbstractMethodError', 'getLineDirections')

    def getTopPadding(self):
        raise _exc('java.lang.AbstractMethodError', 'getTopPadding')

    def getBottomPadding(self):
        raise _exc('java.lang.AbstractMethodError', 'getBottomPadding')

    def getEllipsisStart(self, line):
        raise _exc('java.lang.AbstractMethodError', 'getEllipsisStart')

    def getEllipsisCount(self, line):
        raise _exc('java.lang.AbstractMethodError', 'getEllipsisCount')

    def getStartHyphenEdit(self, line):
        return Paint.START_HYPHEN_EDIT_NO_EDIT

    def getEndHyphenEdit(self, line):
        return Paint.END_HYPHEN_EDIT_NO_EDIT

    def getIndentAdjust(self, line, alignment):
        return 0

    def isLevelBoundary(self, offset):
        line = self.getLineForOffset(offset)
        directions = self.getLineDirections(line)
        if directions is DIRS_ALL_LEFT_TO_RIGHT or directions is DIRS_ALL_RIGHT_TO_LEFT:
            return False
        runs = directions.mDirections
        line_start = self.getLineStart(line)
        line_end = self.getLineEnd(line)
        if offset == line_start or offset == line_end:
            paragraph_level = 0 if self.getParagraphDirection(line) == 1 else 1
            run_index = 0 if offset == line_start else len(runs) - 2
            return ((runs[run_index + 1] >> RUN_LEVEL_SHIFT) & RUN_LEVEL_MASK) != paragraph_level
        offset -= line_start
        for index in range(0, len(runs), 2):
            if offset == runs[index]:
                return True
        return False

    def isRtlCharAt(self, offset):
        line = self.getLineForOffset(offset)
        directions = self.getLineDirections(line)
        if directions is DIRS_ALL_LEFT_TO_RIGHT:
            return False
        if directions is DIRS_ALL_RIGHT_TO_LEFT:
            return True
        runs = directions.mDirections
        line_start = self.getLineStart(line)
        for index in range(0, len(runs), 2):
            start = line_start + runs[index]
            limit = start + (runs[index + 1] & RUN_LENGTH_MASK)
            if start <= offset < limit:
                return (((runs[index + 1] >> RUN_LEVEL_SHIFT) & RUN_LEVEL_MASK) & 1) != 0
        return False

    def getRunRange(self, offset):
        line = self.getLineForOffset(offset)
        directions = self.getLineDirections(line)
        if directions is DIRS_ALL_LEFT_TO_RIGHT or directions is DIRS_ALL_RIGHT_TO_LEFT:
            return TextUtils.packRangeInLong(0, self.getLineEnd(line))
        runs = directions.mDirections
        line_start = self.getLineStart(line)
        for index in range(0, len(runs), 2):
            start = line_start + runs[index]
            limit = start + (runs[index + 1] & RUN_LENGTH_MASK)
            if start <= offset < limit:
                return TextUtils.packRangeInLong(start, limit)
        return TextUtils.packRangeInLong(0, self.getLineEnd(line))

    def primaryIsTrailingPrevious(self, offset):
        line = self.getLineForOffset(offset)
        line_start = self.getLineStart(line)
        line_end = self.getLineEnd(line)
        runs = self.getLineDirections(line).mDirections
        level_at = -1
        for index in range(0, len(runs), 2):
            start = line_start + runs[index]
            limit = min(start + (runs[index + 1] & RUN_LENGTH_MASK), line_end)
            if start <= offset < limit:
                if offset > start:
                    return False
                level_at = (runs[index + 1] >> RUN_LEVEL_SHIFT) & RUN_LEVEL_MASK
                break
        if level_at == -1:
            level_at = 0 if self.getParagraphDirection(line) == 1 else 1
        level_before = -1
        if offset == line_start:
            level_before = 0 if self.getParagraphDirection(line) == 1 else 1
        else:
            offset -= 1
            for index in range(0, len(runs), 2):
                start = line_start + runs[index]
                limit = min(start + (runs[index + 1] & RUN_LENGTH_MASK), line_end)
                if start <= offset < limit:
                    level_before = (runs[index + 1] >> RUN_LEVEL_SHIFT) & RUN_LEVEL_MASK
                    break
        return level_before < level_at

    def primaryIsTrailingPreviousAllLineOffsets(self, line):
        line_start = self.getLineStart(line)
        line_end = self.getLineEnd(line)
        runs = self.getLineDirections(line).mDirections
        trailing = [False] * (line_end - line_start + 1)
        level = [0] * (line_end - line_start + 1)
        for index in range(0, len(runs), 2):
            start = line_start + runs[index]
            limit = min(start + (runs[index + 1] & RUN_LENGTH_MASK), line_end)
            if limit == start:
                continue
            level[limit - line_start - 1] = (runs[index + 1] >> RUN_LEVEL_SHIFT) & RUN_LEVEL_MASK
        for index in range(0, len(runs), 2):
            start = line_start + runs[index]
            current_level = (runs[index + 1] >> RUN_LEVEL_SHIFT) & RUN_LEVEL_MASK
            previous_level = (0 if self.getParagraphDirection(line) == 1 else 1) if start == line_start else level[start - line_start - 1]
            trailing[start - line_start] = current_level > previous_level
        return trailing

    def getPrimaryHorizontal(self, offset, *clamped):
        trailing = self.primaryIsTrailingPrevious(offset)
        return self._get_horizontal(offset, trailing, self.getLineForOffset(offset), bool(clamped[0]) if clamped else False)

    def getSecondaryHorizontal(self, offset, *clamped):
        trailing = self.primaryIsTrailingPrevious(offset)
        return self._get_horizontal(offset, not trailing, self.getLineForOffset(offset), bool(clamped[0]) if clamped else False)

    def _get_horizontal(self, offset, trailing, line, clamped):
        start = self.getLineStart(line)
        text_line = _line_horizontal_setup(self, line)
        width = text_line.measure(offset - start, trailing, None)
        TextLine.recycle(text_line)
        if clamped and width > self._width:
            width = self._width
        left = self.getParagraphLeft(line)
        right = self.getParagraphRight(line)
        return float32(self._get_line_start_position(line, left, right) + width)

    def _get_line_horizontals(self, line, clamped, primary):
        start = self.getLineStart(line)
        end = self.getLineEnd(line)
        text_line = _line_horizontal_setup(self, line)
        trailings = self.primaryIsTrailingPreviousAllLineOffsets(line)
        if not primary:
            trailings = [not value for value in trailings]
        widths = text_line.measureAllOffsets(trailings, None)
        TextLine.recycle(text_line)
        if clamped:
            widths = [min(value, self._width) for value in widths]
        line_start_position = self._get_line_start_position(line, self.getParagraphLeft(line), self.getParagraphRight(line))
        return [float32(line_start_position + widths[offset]) for offset in range(end - start + 1)]

    def _fill_horizontal_bounds_for_line(self, line, horizontal_bounds):
        text_line = _line_horizontal_setup(self, line)
        text_line.measureAllBounds(horizontal_bounds, None)
        TextLine.recycle(text_line)

    def fillCharacterBounds(self, start, end, bounds, bounds_start):
        if start < 0 or end < start or end > length(self._text):
            raise _exc('java.lang.IndexOutOfBoundsException', 'given range: %d, %d is out of the text range: 0, %d' % (start, end, length(self._text)))
        if bounds is None:
            raise _exc('java.lang.IllegalArgumentException', "bounds can't be null.")
        needed = 4 * (end - start)
        if needed > len(bounds) - bounds_start:
            raise _exc('java.lang.IndexOutOfBoundsException', "bounds doesn't have enough space to store the result, needed: %d had: %d"
                       % (needed, len(bounds) - bounds_start))
        if start == end:
            return
        start_line = self.getLineForOffset(start)
        end_line = self.getLineForOffset(end - 1)
        for line in range(start_line, end_line + 1):
            line_start = self.getLineStart(line)
            line_end = self.getLineEnd(line)
            horizontal_bounds = [0.0] * (2 * (line_end - line_start))
            self._fill_horizontal_bounds_for_line(line, horizontal_bounds)
            line_start_position = self._get_line_start_position(line, self.getParagraphLeft(line), self.getParagraphRight(line))
            line_top = self.getLineTop(line)
            line_bottom = self.getLineBottom(line)
            for index in range(max(start, line_start), min(end, line_end)):
                offset = index - line_start
                position = bounds_start + 4 * (index - start)
                bounds[position] = float32(horizontal_bounds[offset * 2] + line_start_position)
                bounds[position + 1] = float(line_top)
                bounds[position + 2] = float32(horizontal_bounds[offset * 2 + 1] + line_start_position)
                bounds[position + 3] = float(line_bottom)

    def _result_alignment(self, line):
        direction = self.getParagraphDirection(line)
        alignment = self.getParagraphAlignment(line)
        if alignment is None:
            alignment = Alignment.ALIGN_CENTER
        if alignment is Alignment.ALIGN_NORMAL:
            return Alignment.ALIGN_RIGHT if direction == DIR_RIGHT_TO_LEFT else Alignment.ALIGN_LEFT
        if alignment is Alignment.ALIGN_OPPOSITE:
            return Alignment.ALIGN_LEFT if direction == DIR_RIGHT_TO_LEFT else Alignment.ALIGN_RIGHT
        if alignment is Alignment.ALIGN_CENTER:
            return Alignment.ALIGN_CENTER
        if alignment is Alignment.ALIGN_RIGHT:
            return Alignment.ALIGN_RIGHT
        return Alignment.ALIGN_LEFT

    def getLineLeft(self, line):
        alignment = self._result_alignment(line)
        if alignment is Alignment.ALIGN_CENTER:
            left = self.getParagraphLeft(line)
            maximum = self.getLineMax(line)
            return float32(math.floor(left + (self._width - maximum) / 2))
        if alignment is Alignment.ALIGN_RIGHT:
            return float32(self._width - self.getLineMax(line))
        return 0.0

    def getLineRight(self, line):
        alignment = self._result_alignment(line)
        if alignment is Alignment.ALIGN_CENTER:
            right = self.getParagraphRight(line)
            maximum = self.getLineMax(line)
            return float32(math.ceil(right - (self._width - maximum) / 2))
        if alignment is Alignment.ALIGN_RIGHT:
            return float(self._width)
        return self.getLineMax(line)

    def getLineMax(self, line):
        margin = self._get_paragraph_leading_margin(line)
        extent = self._get_line_extent(line, None, False, True)
        return float32(margin + abs(extent))

    def getLineWidth(self, line):
        margin = self._get_paragraph_leading_margin(line)
        extent = self._get_line_extent(line, None, True, True)
        return float32(margin + abs(extent))

    def _get_line_extent(self, line, tab_stops, full, find_tabs=False):
        start = self.getLineStart(line)
        end = self.getLineEnd(line) if full else self.getLineVisibleEnd(line)
        has_tabs = self.getLineContainsTab(line)
        if find_tabs:
            tab_stops = None
            if has_tabs and isinstance(self._text, Spanned):
                tabs = paragraph_spans(self._text, start, end, TabStopSpan)
                if len(tabs) > 0:
                    tab_stops = TabStops(TAB_INCREMENT, tabs)
        directions = self.getLineDirections(line)
        if directions is None:
            return 0.0
        paint = self._work_paint
        paint.set(self._paint)
        paint.setStartHyphenEdit(self.getStartHyphenEdit(line))
        paint.setEndHyphenEdit(self.getEndHyphenEdit(line))
        text_line = TextLine.obtain()
        text_line.set(paint, self._text, start, end, self.getParagraphDirection(line), directions, has_tabs, tab_stops, self.getEllipsisStart(line),
                      self.getEllipsisStart(line) + self.getEllipsisCount(line), self.isFallbackLineSpacingEnabled())
        if self._is_justification_required(line):
            text_line.justify(self._get_justify_width(line))
        width = text_line.metrics(None)
        TextLine.recycle(text_line)
        return width

    def getLineForVertical(self, vertical):
        high = self.getLineCount()
        low = -1
        while high - low > 1:
            guess = (high + low) // 2
            if self.getLineTop(guess) > vertical:
                high = guess
            else:
                low = guess
        return 0 if low < 0 else low

    def getLineForOffset(self, offset):
        high = self.getLineCount()
        low = -1
        while high - low > 1:
            guess = (high + low) // 2
            if self.getLineStart(guess) > offset:
                high = guess
            else:
                low = guess
        return 0 if low < 0 else low

    def getOffsetForHorizontal(self, line, horizontal, *primary):
        primary = bool(primary[0]) if primary else True
        line_end_offset = self.getLineEnd(line)
        line_start_offset = self.getLineStart(line)
        directions = self.getLineDirections(line)
        text_line = TextLine.obtain()
        text_line.set(self._paint, self._text, line_start_offset, line_end_offset, self.getParagraphDirection(line), directions, False, None,
                      self.getEllipsisStart(line), self.getEllipsisStart(line) + self.getEllipsisCount(line), self.isFallbackLineSpacingEnabled())
        measurement = _HorizontalMeasurementProvider(self, line, primary)
        if line == self.getLineCount() - 1:
            maximum = line_end_offset
        else:
            maximum = text_line.getOffsetToLeftRightOf(line_end_offset - line_start_offset, not self.isRtlCharAt(line_end_offset - 1)) + line_start_offset
        best = line_start_offset
        best_distance = abs(measurement.get(line_start_offset) - horizontal)
        runs = directions.mDirections
        for index in range(0, len(runs), 2):
            here = line_start_offset + runs[index]
            there = here + (runs[index + 1] & RUN_LENGTH_MASK)
            is_rtl = (runs[index + 1] & RUN_RTL_FLAG) != 0
            swap = -1 if is_rtl else 1
            if there > maximum:
                there = maximum
            high = there - 1 + 1
            low = here + 1 - 1
            while high - low > 1:
                guess = (high + low) // 2
                adjusted = self._get_offset_at_start_of(guess)
                if measurement.get(adjusted) * swap >= horizontal * swap:
                    high = guess
                else:
                    low = guess
            if low < here + 1:
                low = here + 1
            if low < there:
                after = text_line.getOffsetToLeftRightOf(low - line_start_offset, is_rtl) + line_start_offset
                low = text_line.getOffsetToLeftRightOf(after - line_start_offset, not is_rtl) + line_start_offset
                if here <= low < there:
                    distance = abs(measurement.get(low) - horizontal)
                    if after < there:
                        other = abs(measurement.get(after) - horizontal)
                        if other < distance:
                            distance = other
                            low = after
                    if distance < best_distance:
                        best_distance = distance
                        best = low
            distance = abs(measurement.get(here) - horizontal)
            if distance < best_distance:
                best_distance = distance
                best = here
        distance = abs(measurement.get(maximum) - horizontal)
        if distance <= best_distance:
            best = maximum
        TextLine.recycle(text_line)
        return best

    def getLineEnd(self, line):
        return self.getLineStart(line + 1)

    def getLineVisibleEnd(self, line):
        return self._get_line_visible_end(line, self.getLineStart(line), self.getLineStart(line + 1), True)

    def _get_line_visible_end(self, line, start, end, trailing_space_at_last_line_is_visible):
        if trailing_space_at_last_line_is_visible and line == self.getLineCount() - 1:
            return end
        data = unit_slice(self._text, start, end)
        while end > start:
            character = data[end - 1 - start]
            if character == '\n':
                return end - 1
            if not is_line_end_space(character):
                break
            end -= 1
        return end

    def getLineBottom(self, line, *include_line_spacing):
        if not include_line_spacing or include_line_spacing[0]:
            return self.getLineTop(line + 1)
        return self.getLineTop(line + 1) - self.getLineExtra(line)

    def getLineBottomWithoutSpacing(self, line):
        return self.getLineTop(line + 1) - self.getLineExtra(line)

    def getLineBaseline(self, line):
        return self.getLineTop(line + 1) - self.getLineDescent(line)

    def getLineAscent(self, line):
        return self.getLineTop(line) - (self.getLineTop(line + 1) - self.getLineDescent(line))

    def getLineExtra(self, line):
        return 0

    def getOffsetToLeftOf(self, offset):
        return self._get_offset_to_left_right_of(offset, True)

    def getOffsetToRightOf(self, offset):
        return self._get_offset_to_left_right_of(offset, False)

    def _get_offset_to_left_right_of(self, caret, to_left):
        line = self.getLineForOffset(caret)
        line_start = self.getLineStart(line)
        line_end = self.getLineEnd(line)
        line_direction = self.getParagraphDirection(line)
        line_changed = False
        advance = to_left == (line_direction == DIR_RIGHT_TO_LEFT)
        if advance:
            if caret == line_end:
                if line < self.getLineCount() - 1:
                    line_changed = True
                    line += 1
                else:
                    return caret
        elif caret == line_start:
            if line > 0:
                line_changed = True
                line -= 1
            else:
                return caret
        if line_changed:
            line_start = self.getLineStart(line)
            line_end = self.getLineEnd(line)
            new_direction = self.getParagraphDirection(line)
            if new_direction != line_direction:
                to_left = not to_left
                line_direction = new_direction
        text_line = TextLine.obtain()
        text_line.set(self._paint, self._text, line_start, line_end, line_direction, self.getLineDirections(line), False, None, self.getEllipsisStart(line),
                      self.getEllipsisStart(line) + self.getEllipsisCount(line), self.isFallbackLineSpacingEnabled())
        caret = line_start + text_line.getOffsetToLeftRightOf(caret - line_start, to_left)
        TextLine.recycle(text_line)
        return caret

    def _get_offset_at_start_of(self, offset):
        if offset == 0:
            return 0
        text = self._text
        data = unit_slice(text, offset - 1, offset + 1)
        if 0xdc00 <= ord(data[1]) <= 0xdfff and 0xd800 <= ord(data[0]) <= 0xdbff:
            offset -= 1
        if self._spanned_text:
            for span in text.getSpans(offset, offset, ReplacementSpan.__javaclass__):
                start = text.getSpanStart(span)
                end = text.getSpanEnd(span)
                if start < offset < end:
                    offset = start
        return offset

    def shouldClampCursor(self, line):
        alignment = self.getParagraphAlignment(line)
        if alignment is Alignment.ALIGN_LEFT:
            return True
        if alignment is Alignment.ALIGN_NORMAL:
            return self.getParagraphDirection(line) > 0
        return False

    def getCursorPath(self, point, destination, editing_buffer):
        from onegram.emulation.android_text_method import MetaKeyKeyListener
        destination.reset()
        line = self.getLineForOffset(point)
        top = self.getLineTop(line)
        bottom = self.getLineBottom(line, False)
        clamped = self.shouldClampCursor(line)
        horizontal = float32(self.getPrimaryHorizontal(point, clamped) - 0.5)
        caps = MetaKeyKeyListener.getMetaState(editing_buffer, MetaKeyKeyListener.META_SHIFT_ON) | MetaKeyKeyListener.getMetaState(
            editing_buffer, MetaKeyKeyListener.META_SELECTING)
        function = MetaKeyKeyListener.getMetaState(editing_buffer, MetaKeyKeyListener.META_ALT_ON)
        distance = 0
        if caps != 0 or function != 0:
            distance = (bottom - top) >> 2
            if function != 0:
                top += distance
            if caps != 0:
                bottom -= distance
        if horizontal < 0.5:
            horizontal = 0.5
        destination.moveTo(horizontal, top)
        destination.lineTo(horizontal, bottom)
        if caps == 2:
            destination.moveTo(horizontal, bottom)
            destination.lineTo(horizontal - distance, bottom + distance)
            destination.lineTo(horizontal, bottom)
            destination.lineTo(horizontal + distance, bottom + distance)
        elif caps == 1:
            destination.moveTo(horizontal, bottom)
            destination.lineTo(horizontal - distance, bottom + distance)
            destination.moveTo(horizontal - distance, bottom + distance - 0.5)
            destination.lineTo(horizontal + distance, bottom + distance - 0.5)
            destination.moveTo(horizontal + distance, bottom + distance)
            destination.lineTo(horizontal, bottom)
        if function == 2:
            destination.moveTo(horizontal, top)
            destination.lineTo(horizontal - distance, top - distance)
            destination.lineTo(horizontal, top)
            destination.lineTo(horizontal + distance, top - distance)
        elif function == 1:
            destination.moveTo(horizontal, top)
            destination.lineTo(horizontal - distance, top - distance)
            destination.moveTo(horizontal - distance, top - distance + 0.5)
            destination.lineTo(horizontal + distance, top - distance + 0.5)
            destination.moveTo(horizontal + distance, top - distance)
            destination.lineTo(horizontal, top)

    def _add_selection(self, line, start, end, top, bottom, consumer):
        line_start = self.getLineStart(line)
        line_end = self.getLineEnd(line)
        directions = self.getLineDirections(line)
        if line_end > line_start and unit_slice(self._text, line_end - 1, line_end) == '\n':
            line_end -= 1
        runs = directions.mDirections
        for index in range(0, len(runs), 2):
            here = line_start + runs[index]
            there = min(here + (runs[index + 1] & RUN_LENGTH_MASK), line_end)
            if start <= there and end >= here:
                selection_start = max(start, here)
                selection_end = min(end, there)
                if selection_start != selection_end:
                    first = self._get_horizontal(selection_start, False, line, False)
                    second = self._get_horizontal(selection_end, True, line, False)
                    left = min(first, second)
                    right = max(first, second)
                    layout = Layout.TEXT_SELECTION_LAYOUT_RIGHT_TO_LEFT if (runs[index + 1] & RUN_RTL_FLAG) != 0 else Layout.TEXT_SELECTION_LAYOUT_LEFT_TO_RIGHT
                    consumer(left, top, right, bottom, layout)

    def getSelectionPath(self, start, end, destination):
        destination.reset()
        from onegram.emulation.android_graphics_geometry import Path
        direction = Path.Direction.CW
        self._get_selection(start, end, lambda left, top, right, bottom, kind: destination.addRect(left, top, right, bottom, direction))

    def getSelection(self, start, end, consumer):
        self._get_selection(start, end, lambda left, top, right, bottom, kind: consumer.accept(left, top, right, bottom, kind))

    def _get_selection(self, start, end, consumer):
        if start == end:
            return
        if end < start:
            start, end = end, start
        start_line = self.getLineForOffset(start)
        end_line = self.getLineForOffset(end)
        top = self.getLineTop(start_line)
        bottom = self.getLineBottom(end_line, False)
        if start_line == end_line:
            self._add_selection(start_line, start, end, top, bottom, consumer)
            return
        width = float(self._width)
        self._add_selection(start_line, start, self.getLineEnd(start_line), top, self.getLineBottom(start_line), consumer)
        if self.getParagraphDirection(start_line) == DIR_RIGHT_TO_LEFT:
            consumer(self.getLineLeft(start_line), top, 0.0, self.getLineBottom(start_line), Layout.TEXT_SELECTION_LAYOUT_RIGHT_TO_LEFT)
        else:
            consumer(self.getLineRight(start_line), top, width, self.getLineBottom(start_line), Layout.TEXT_SELECTION_LAYOUT_LEFT_TO_RIGHT)
        for line in range(start_line + 1, end_line):
            top = self.getLineTop(line)
            bottom = self.getLineBottom(line)
            if self.getParagraphDirection(line) == DIR_RIGHT_TO_LEFT:
                consumer(0.0, top, width, bottom, Layout.TEXT_SELECTION_LAYOUT_RIGHT_TO_LEFT)
            else:
                consumer(0.0, top, width, bottom, Layout.TEXT_SELECTION_LAYOUT_LEFT_TO_RIGHT)
        top = self.getLineTop(end_line)
        bottom = self.getLineBottom(end_line, False)
        self._add_selection(end_line, self.getLineStart(end_line), end, top, bottom, consumer)
        if self.getParagraphDirection(end_line) == DIR_RIGHT_TO_LEFT:
            consumer(width, top, self.getLineRight(end_line), bottom, Layout.TEXT_SELECTION_LAYOUT_RIGHT_TO_LEFT)
        else:
            consumer(0.0, top, self.getLineLeft(end_line), bottom, Layout.TEXT_SELECTION_LAYOUT_LEFT_TO_RIGHT)

    def getParagraphAlignment(self, line):
        alignment = self._alignment
        if self._spanned_text:
            spans = paragraph_spans(self._text, self.getLineStart(line), self.getLineEnd(line), AlignmentSpan)
            if len(spans) > 0:
                alignment = spans[len(spans) - 1].getAlignment()
        return alignment

    def getParagraphLeft(self, line):
        direction = self.getParagraphDirection(line)
        if direction == DIR_RIGHT_TO_LEFT or not self._spanned_text:
            return 0
        return self._get_paragraph_leading_margin(line)

    def getParagraphRight(self, line):
        direction = self.getParagraphDirection(line)
        if direction == DIR_LEFT_TO_RIGHT or not self._spanned_text:
            return self._width
        return self._width - self._get_paragraph_leading_margin(line)

    def _get_paragraph_leading_margin(self, line):
        if not self._spanned_text:
            return 0
        spanned = self._text
        line_start = self.getLineStart(line)
        line_end = self.getLineEnd(line)
        span_end = spanned.nextSpanTransition(line_start, line_end, LeadingMarginSpan.__javaclass__)
        spans = paragraph_spans(spanned, line_start, span_end, LeadingMarginSpan)
        if len(spans) == 0:
            return 0
        margin = 0
        use_first_line_margin = line_start == 0 or spanned.charAt(line_start - 1) == '\n'
        for span in spans:
            if isinstance(span, LeadingMarginSpan2):
                span_line = self.getLineForOffset(spanned.getSpanStart(span))
                use_first_line_margin = use_first_line_margin or line < span_line + span.getLeadingMarginLineCount()
        for span in spans:
            margin += span.getLeadingMargin(use_first_line_margin)
        return margin

    def isSpanned(self):
        return self._spanned_text

    def _ellipsize(self, start, end, line, destination, destination_offset, method):
        ellipsis_count = self.getEllipsisCount(line)
        if ellipsis_count == 0:
            return
        ellipsis_start = self.getEllipsisStart(line)
        line_start = self.getLineStart(line)
        ellipsis = TextUtils.getEllipsisString(method)
        use_ellipsis = ellipsis_count >= len(ellipsis)
        minimum = max(0, start - ellipsis_start - line_start)
        maximum = min(ellipsis_count, end - ellipsis_start - line_start)
        for index in range(minimum, maximum):
            character = ellipsis[index] if use_ellipsis and index < len(ellipsis) else ELLIPSIS_FILLER
            position = index + ellipsis_start + line_start
            destination[destination_offset + position - start] = character

    def getText(self):
        return self._text

    def getPaint(self):
        return self._paint

    def getWidth(self):
        return self._width

    def getAlignment(self):
        return self._alignment

    def getTextDirectionHeuristic(self):
        return self._text_direction

    def getSpacingMultiplier(self):
        return self._spacing_multiplier

    def getLineSpacingMultiplier(self):
        return self._spacing_multiplier

    def getSpacingAdd(self):
        return self._spacing_addition

    def getLineSpacingAmount(self):
        return self._spacing_addition

    def isFontPaddingIncluded(self):
        return self._include_pad

    def isFallbackLineSpacingEnabled(self):
        return self._fallback_line_spacing

    def getEllipsizedWidth(self):
        return self._ellipsized_width

    def getEllipsize(self):
        return self._ellipsize

    def getMaxLines(self):
        return self._max_lines

    def getBreakStrategy(self):
        return self._break_strategy

    def getHyphenationFrequency(self):
        return self._hyphenation_frequency

    def getJustificationMode(self):
        return self._justification_mode

    def getLineBreakConfig(self):
        return self._line_break_config


def _measure_paragraph(paint, text, start, end, text_direction):
    measured = MeasuredParagraph.buildForBidi(text, start, end, text_direction, None)
    text_line = TextLine.obtain()
    try:
        chars = measured.getChars()
        size = len(chars)
        directions = measured.getDirections(0, size)
        direction = measured.getParagraphDir()
        has_tabs = False
        tab_stops = None
        margin = 0
        if isinstance(text, Spanned):
            for span in paragraph_spans(text, start, end, LeadingMarginSpan):
                margin += span.getLeadingMargin(True)
        for index in range(size):
            if chars[index] == _TAB:
                has_tabs = True
                if isinstance(text, Spanned):
                    span_end = text.nextSpanTransition(start, end, TabStopSpan.__javaclass__)
                    spans = paragraph_spans(text, start, span_end, TabStopSpan)
                    if len(spans) > 0:
                        tab_stops = TabStops(TAB_INCREMENT, spans)
                break
        text_line.set(paint, text, start, end, direction, directions, has_tabs, tab_stops, 0, 0, False)
        return float32(margin + abs(text_line.metrics(None)))
    finally:
        TextLine.recycle(text_line)
        measured.recycle()


@java_class('android.text.Layout$Ellipsizer')
class Ellipsizer(_TextUnits, GetChars):
    def __init__(self, source):
        self.mText = source
        self.mLayout = None
        self.mWidth = 0
        self.mMethod = None

    def _unit_slice(self, start, end):
        buffer = list(units(self.mText)[start:end])
        if self.mLayout is not None:
            first = self.mLayout.getLineForOffset(start)
            last = self.mLayout.getLineForOffset(end)
            for line in range(first, last + 1):
                self.mLayout._ellipsize(start, end, line, buffer, 0, self.mMethod)
        return ''.join(buffer)

    def _unit_string(self):
        return self._unit_slice(0, length(self.mText))

    def charAt(self, offset):
        return self._unit_slice(offset, offset + 1)

    def getChars(self, start, end, destination, destination_offset):
        for index, unit in enumerate(self._unit_slice(start, end)):
            destination[destination_offset + index] = unit

    def length(self):
        return length(self.mText)

    def subSequence(self, start, end):
        return compose(self._unit_slice(start, end))

    def toString(self):
        return compose(self._unit_string())


@java_class('android.text.Layout$SpannedEllipsizer')
class SpannedEllipsizer(Ellipsizer, Spanned):
    def __init__(self, display):
        Ellipsizer.__init__(self, display)
        self._spanned = display

    def getSpans(self, start, end, kind):
        return self._spanned.getSpans(start, end, kind)

    def getSpanStart(self, tag):
        return self._spanned.getSpanStart(tag)

    def getSpanEnd(self, tag):
        return self._spanned.getSpanEnd(tag)

    def getSpanFlags(self, tag):
        return self._spanned.getSpanFlags(tag)

    def nextSpanTransition(self, start, limit, kind):
        return self._spanned.nextSpanTransition(start, limit, kind)

    def subSequence(self, start, end):
        spannable = SpannableString(compose(self._unit_slice(start, end)))
        TextUtils.copySpansFrom(self._spanned, start, end, object_class(), spannable, 0)
        return spannable


Layout.Ellipsizer = Ellipsizer
Layout.SpannedEllipsizer = SpannedEllipsizer
