import math
import re
import threading
import unicodedata
import weakref
from collections import OrderedDict

from onegram.emulation import android_graphics_text_outline as outline
from onegram.emulation import android_graphics_text_props as props
from onegram.emulation import android_graphics_text_typeface as typefaces
from onegram.emulation.android_graphics_text_fonts import (Font, FontFamily, FontStyle, FontVariationAxis, SystemFonts, asset_font_path, backend,
                                                           parse_variation_settings)
from onegram.emulation.android_graphics_text_sfnt import tag_value
from onegram.emulation.android_graphics_text_typeface import Typeface

ANTI_ALIAS_FLAG = 0x01
FAKE_BOLD_TEXT_FLAG = 0x20
LINEAR_TEXT_FLAG = 0x40
BIDI_LTR = 0
BIDI_RTL = 1
BIDI_DEFAULT_LTR = 2
BIDI_DEFAULT_RTL = 3
BIDI_FORCE_LTR = 4
BIDI_FORCE_RTL = 5
CURSOR_AFTER = 0
CURSOR_AT_OR_AFTER = 1
CURSOR_BEFORE = 2
CURSOR_AT_OR_BEFORE = 3
CURSOR_AT = 4
START_HYPHEN_EDIT_INSERT_HYPHEN = 1
START_HYPHEN_EDIT_INSERT_ZWJ = 2
END_HYPHEN_EDIT_REPLACE_WITH_HYPHEN = 1
END_HYPHEN_EDIT_INSERT_HYPHEN = 2
END_HYPHEN_EDIT_INSERT_ARMENIAN_HYPHEN = 3
END_HYPHEN_EDIT_INSERT_MAQAF = 4
END_HYPHEN_EDIT_INSERT_UCAS_HYPHEN = 5
END_HYPHEN_EDIT_INSERT_ZWJ_AND_HYPHEN = 6
STD_UNDERLINE_OFFSET = 1.0 / 9.0
STD_UNDERLINE_THICKNESS = 1.0 / 18.0
STD_UNDERLINE_TOP = STD_UNDERLINE_OFFSET - 0.5 * STD_UNDERLINE_THICKNESS
STD_STRIKE_THRU_OFFSET = -6.0 / 21.0
STD_STRIKE_THRU_THICKNESS = STD_UNDERLINE_THICKNESS
STD_STRIKE_THRU_TOP = STD_STRIKE_THRU_OFFSET - 0.5 * STD_STRIKE_THRU_THICKNESS
ELEGANT_TOP = 2500
ELEGANT_BOTTOM = -1000
ELEGANT_ASCENT = 1900
ELEGANT_DESCENT = -500
ELEGANT_LEADING = 0
CANONICAL_TEXT_SIZE_FOR_PATHS = 64.0
OUTLINE_EMBOLDEN_DIVISOR = 34
HB_FIXED_ONE = 256.0
TOO_BIG_FOR_CACHE = 256.0
SPACE_GLYPH_ID = 3
HYPHEN = 0x2010
HYPHEN_MINUS = 0x2D
ARMENIAN_HYPHEN = 0x058A
MAQAF = 0x05BE
UCAS_HYPHEN = 0x1400
ZWJ = 0x200D
ZZ_FLAG = '\ud83c\uddff\ud83c\uddff'
_PIECE_CACHE_SIZE = 5000
_FEATURE = re.compile(r'\s*([+-]?)\s*(?:([\'"])([^\'"]{4})\2|([^ =\[\'"]{1,4}))\s*(\[\s*(\d*)\s*(?:([:;])\s*(\d*)\s*)?\])?\s*(=?)\s*'
                      r'(\d+|[oO][nN]|[oO][fF][fF])?\s*$')
_cache_lock = threading.Lock()
_pieces = OrderedDict()
_metrics = {}
__all__ = ('Font', 'FontFamily', 'FontStyle', 'FontVariationAxis', 'SystemFonts', 'Typeface', 'asset_font_path')


def _fdot6(value):
    return int(value * 64.0)


def _c_round(value):
    return math.floor(value + 0.5) if value >= 0 else -math.floor(-value + 0.5)


def _too_big(size, scale_x, skew):
    limit = TOO_BIG_FOR_CACHE * TOO_BIG_FOR_CACHE
    return (size * scale_x) ** 2 > limit or (size * skew) ** 2 + size * size > limit


def _parse_features(settings, letter_spacing):
    features = []
    if abs(letter_spacing) > 0.03:
        features.append(('liga', 0))
        features.append(('clig', 0))
    enable_chws = True
    if settings:
        for text in settings.split(','):
            match = _FEATURE.match(text)
            if match is None:
                continue
            sign, _quote, quoted, bare, bracket, start, separator, end, equal, value = match.groups()
            if bracket is not None:
                first = int(start) if start else 0
                if separator is not None:
                    last = int(end) if end else -1
                else:
                    last = first + 1 if start else -1
                if first != 0 or last != -1:
                    continue
            if equal and value is None:
                continue
            tag = (quoted if quoted is not None else bare).ljust(4)
            if value is None:
                number = 0 if sign == '-' else 1
            elif value.lower() == 'on':
                number = 1
            elif value.lower() == 'off':
                number = 0
            else:
                number = int(value) & 0xffffffff
            if tag == 'chws' or (number and tag in ('halt', 'palt')):
                enable_chws = False
            features.append((tag, number))
    if enable_chws:
        features.append(('chws', 1))
    return tuple(features)


class _Params(object):
    __slots__ = ('typeface', 'collection', 'weight', 'italic', 'text_size', 'size', 'linear', 'scale_x', 'skew', 'fake_bold', 'letter_spacing',
                 'word_spacing', 'features', 'language', 'elegant', 'hinting', 'antialias', 'start_hyphen', 'end_hyphen', 'key')

    def __init__(self, paint):
        typeface = typefaces.resolve(paint.getTypeface())
        native = typeface._native
        collection = native.collection
        settings = paint.getFontVariationSettings()
        if settings:
            variations = {tag: value for tag, value in parse_variation_settings(settings) if tag_value(tag) in collection.supported_axes}
            if variations:
                collection = collection.with_variation(variations) or collection
        flags = int(paint.getFlags())
        self.typeface = typeface
        self.collection = collection
        self.weight = native.weight
        self.italic = native.italic
        self.text_size = float(paint.getTextSize())
        self.linear = bool(flags & LINEAR_TEXT_FLAG)
        self.size = self.text_size if self.linear else float(int(self.text_size))
        self.scale_x = float(paint.getTextScaleX())
        self.skew = float(paint.getTextSkewX())
        self.fake_bold = bool(flags & FAKE_BOLD_TEXT_FLAG)
        self.letter_spacing = float(paint.getLetterSpacing())
        self.word_spacing = float(paint.getWordSpacing())
        self.features = _parse_features(paint.getFontFeatureSettings(), self.letter_spacing)
        locales = paint.getTextLocales()
        self.language = locales.get(0).toLanguageTag() if locales is not None and not locales.isEmpty() else ''
        self.elegant = bool(paint.uses_elegant_metrics())
        self.hinting = int(paint.getHinting()) != 0
        self.antialias = bool(flags & ANTI_ALIAS_FLAG)
        self.start_hyphen = int(paint.getStartHyphenEdit())
        self.end_hyphen = int(paint.getEndHyphenEdit())
        self.key = (collection.identity, self.weight, self.italic, self.size, self.linear, self.scale_x, self.skew, self.fake_bold, self.letter_spacing,
                    self.features, self.language, self.hinting, self.antialias)


def _fdot6_strength(size):
    return (_fdot6(size) // OUTLINE_EMBOLDEN_DIVISOR) / 64.0


def _hb_fixed(value):
    return int(value * HB_FIXED_ONE)


def _hb_round(value):
    return _c_round(value * HB_FIXED_ONE) / HB_FIXED_ONE


def _is_cntrl(code):
    return unicodedata.category(chr(code)) in ('Cc', 'Cf', 'Zl', 'Zp')


def _is_ascii_or_bidi_control(unit):
    return unit <= 0x1F or unit in (0x061C, 0x200E, 0x200F) or 0x202A <= unit <= 0x202E or 0x2066 <= unit <= 0x2069


def _font_metrics(font, size):
    key = (font.identity, size)
    cached = _metrics.get(key)
    if cached is None:
        metrics = font.sfnt.face_metrics(font.coordinates)
        cached = (metrics, size)
        with _cache_lock:
            _metrics[key] = cached
    return cached[0]


def _scaled_metrics(font, size):
    metrics = _font_metrics(font, size)
    return (metrics.top * size, metrics.ascent * size, metrics.descent * size, metrics.bottom * size, metrics.leading * size, metrics)


def skia_advance(face, glyph, size, scale_x, skew, linear, hinting, antialias):
    if linear or not hinting or _too_big(size, scale_x, skew):
        return face.advance(glyph) * size * scale_x
    return face.hinted_advance(glyph, _fdot6(size * scale_x), _fdot6(size), antialias)


def skia_bounds(face, glyph, size, scale_x, skew, embolden, hinting, antialias):
    if face.is_color:
        extents = face.color_extents(glyph)
        if extents is None:
            return None
        x_bearing, y_bearing, width, height = extents
        left = x_bearing * size * scale_x
        top = -y_bearing * size
        return left, top, left + width * size * scale_x, top - height * size
    if _too_big(size, scale_x, skew):
        canonical = CANONICAL_TEXT_SIZE_FOR_PATHS
        strength = _fdot6_strength(canonical) if embolden else 0.0
        box = face.glyph_cbox(glyph, _fdot6(canonical * scale_x), _fdot6(canonical), skew, strength, False, antialias)
        ratio = size / canonical
    else:
        strength = _fdot6_strength(size) if embolden else 0.0
        box = face.glyph_cbox(glyph, _fdot6(size * scale_x), _fdot6(size), skew, strength, hinting, antialias)
        ratio = 1.0
    if box is None:
        return None
    x_min, y_min, x_max, y_max = box
    if x_max <= x_min and y_max <= y_min:
        return None
    return math.floor(x_min) * ratio, -math.ceil(y_max) * ratio, math.ceil(x_max) * ratio, -math.floor(y_min) * ratio


def _join(bounds, other, dx, dy):
    if other is None or other[0] == other[2] or other[1] == other[3]:
        return bounds
    shifted = (other[0] + dx, other[1] + dy, other[2] + dx, other[3] + dy)
    if bounds is None:
        return shifted
    return min(bounds[0], shifted[0]), min(bounds[1], shifted[1]), max(bounds[2], shifted[2]), max(bounds[3], shifted[3])


def _script_runs(units, start, end):
    runs = []
    position = start
    while position < end:
        code, index = _decode(units, position, end)
        current = props.script(code)
        run_end = index
        while index < end:
            previous = index
            code, index = _decode(units, index, end)
            value = props.script(code)
            if value != current:
                if current in ('Zinh', 'Zyyy'):
                    current = value
                elif value in ('Zinh', 'Zyyy'):
                    run_end = index
                    continue
                else:
                    index = previous
                    break
            run_end = index
        if current == 'Zinh':
            current = 'Zyyy'
        runs.append((position, run_end, current))
        position = run_end
    return runs


def _decode(units, offset, limit):
    unit = ord(units[offset])
    if 0xD800 <= unit <= 0xDBFF and offset + 1 < limit:
        trail = ord(units[offset + 1])
        if 0xDC00 <= trail <= 0xDFFF:
            return 0x10000 + ((unit - 0xD800) << 10) + (trail - 0xDC00), offset + 2
    return unit, offset + 1


def _hyphen_char(preferred, font):
    if preferred in (ARMENIAN_HYPHEN, MAQAF, UCAS_HYPHEN):
        if font.has_glyph(preferred):
            return preferred
        preferred = HYPHEN
    if preferred == HYPHEN and not font.has_glyph(HYPHEN):
        return HYPHEN_MINUS
    return preferred


def _start_hyphen_chars(edit, font):
    if edit == START_HYPHEN_EDIT_INSERT_HYPHEN:
        return chr(_hyphen_char(HYPHEN, font))
    if edit == START_HYPHEN_EDIT_INSERT_ZWJ:
        return chr(ZWJ)
    return ''


def _end_hyphen_chars(edit, font):
    if edit in (END_HYPHEN_EDIT_REPLACE_WITH_HYPHEN, END_HYPHEN_EDIT_INSERT_HYPHEN):
        sequence = (HYPHEN,)
    elif edit == END_HYPHEN_EDIT_INSERT_ARMENIAN_HYPHEN:
        sequence = (ARMENIAN_HYPHEN,)
    elif edit == END_HYPHEN_EDIT_INSERT_MAQAF:
        sequence = (MAQAF,)
    elif edit == END_HYPHEN_EDIT_INSERT_UCAS_HYPHEN:
        sequence = (UCAS_HYPHEN,)
    elif edit == END_HYPHEN_EDIT_INSERT_ZWJ_AND_HYPHEN:
        sequence = (ZWJ, HYPHEN)
    else:
        return ''
    return ''.join(chr(_hyphen_char(code, font)) for code in sequence)


class _Piece(object):
    __slots__ = ('advances', 'glyphs', 'advance', 'bounds', 'extent')

    def __init__(self, advances, glyphs, advance, bounds, extent):
        self.advances = advances
        self.glyphs = glyphs
        self.advance = advance
        self.bounds = bounds
        self.extent = extent


class _Glyph(object):
    __slots__ = ('faked', 'face', 'glyph', 'x', 'y', 'advance', 'cluster')

    def __init__(self, faked, face, glyph, x, y, advance, cluster):
        self.faked = faked
        self.cluster = cluster
        self.face = face
        self.glyph = glyph
        self.x = x
        self.y = y
        self.advance = advance


def _shape_piece(context, piece_start, piece_end, rtl, params, start_hyphen, end_hyphen):
    count = piece_end - piece_start
    advances = [0.0] * count
    glyphs = []
    piece = context[piece_start:piece_end]
    items = params.collection.itemize(piece, params.weight, params.italic, params.language)
    size = params.size
    size_x = size * params.scale_x
    x = 0.0
    bounds = None
    ascent = 0.0
    descent = 0.0
    for faked, run_start, run_end in (reversed(items) if rtl else items):
        font = faked.font
        face = font.face
        metrics = _font_metrics(font, size)
        ascent = min(ascent, metrics.ascent * size)
        descent = max(descent, metrics.descent * size)
        embolden = params.fake_bold or faked.fake_bold
        glyph_skew = params.skew - (0.25 if faked.fake_italic else 0.0)
        for script_start, script_end, script in _script_runs(piece, run_start, run_end):
            letter_space = 0.0
            letter_half = 0.0
            if params.letter_spacing != 0.0 and props.letter_spacing_allowed(script):
                letter_space = params.letter_spacing * size * params.scale_x
                letter_half = letter_space * 0.5
            shaped = _shape_script_run(context, piece_start, count, script_start, script_end, script, rtl, params, font, face, start_hyphen,
                                       end_hyphen)
            if not shaped:
                continue
            if letter_space != 0.0 and not _is_cntrl(_decode(context, piece_start + shaped[0][2], len(context))[0]):
                advances[shaped[0][2]] += letter_half
                x += letter_half
            previous_cluster = None
            for glyph_face, glyph, cluster, x_advance, x_offset, y_offset in shaped:
                if letter_space != 0.0 and previous_cluster is not None and previous_cluster != cluster:
                    previous_control = _is_cntrl(_decode(context, piece_start + previous_cluster, len(context))[0])
                    control = _is_cntrl(_decode(context, piece_start + cluster, len(context))[0])
                    if not previous_control:
                        advances[previous_cluster] += letter_half
                    if not control:
                        advances[cluster] += letter_half
                    if not control and not previous_control:
                        x += letter_space
                    elif not control or not previous_control:
                        x += letter_half
                previous_cluster = cluster
                x_offset_px = _hb_round(x_offset * size_x)
                y_offset_px = -_hb_round(y_offset * size)
                x_offset_px += y_offset_px * params.skew
                advance = _hb_advance(glyph_face, glyph, x_advance, size, size_x, params, glyph_skew)
                glyph_bounds = skia_bounds(glyph_face, glyph, size, params.scale_x, glyph_skew, embolden, params.hinting, params.antialias)
                if glyph_bounds is not None and glyph_face.is_color:
                    glyph_bounds = tuple(float(_c_round(value)) for value in glyph_bounds)
                bounds = _join(bounds, glyph_bounds, x + x_offset_px, y_offset_px)
                glyphs.append(_Glyph(faked, glyph_face, glyph, x + x_offset_px, y_offset_px, advance, cluster))
                if cluster < count:
                    advances[cluster] += advance
                x += advance
            if letter_space != 0.0 and not _is_cntrl(_decode(context, piece_start + shaped[-1][2], len(context))[0]):
                advances[shaped[-1][2]] += letter_half
                x += letter_half
    return _Piece(advances, glyphs, x, bounds, (ascent, descent))


def _hb_advance(face, glyph, x_advance, size, size_x, params, skew):
    if face.sfnt.has_table('CBDT'):
        return _hb_round(x_advance * size_x)
    if x_advance == 0.0:
        return 0.0
    nominal = face.advance(glyph)
    skia = skia_advance(face, glyph, size, params.scale_x, skew, params.linear, params.hinting, params.antialias)
    return (int(HB_FIXED_ONE * skia + 0.5) + _c_round((x_advance - nominal) * size_x * HB_FIXED_ONE)) / HB_FIXED_ONE


def _shape_script_run(context, piece_start, count, script_start, script_end, script, rtl, params, font, face, start_hyphen, end_hyphen):
    item_start = piece_start + script_start
    item_end = piece_start + script_end
    start_edit = start_hyphen if script_start == 0 else 0
    end_edit = end_hyphen if script_end == count else 0
    replace = end_edit == END_HYPHEN_EDIT_REPLACE_WITH_HYPHEN
    start_chars = _start_hyphen_chars(start_edit, font)
    end_chars = _end_hyphen_chars(end_edit, font)
    core_end = item_end - (1 if replace else 0)
    prefix = '' if start_edit else context[:item_start]
    suffix = '' if end_edit else context[item_end:]
    core = context[item_start:core_end]
    text = prefix + start_chars + core + end_chars + suffix
    offset = len(prefix)
    core_offset = offset + len(start_chars)
    end_offset = core_offset + len(core)
    if replace:
        hyphen_cluster = script_end - 1
    elif core:
        last = len(core) - 1
        if last > 0 and 0xDC00 <= ord(core[last]) <= 0xDFFF and 0xD800 <= ord(core[last - 1]) <= 0xDBFF:
            last -= 1
        hyphen_cluster = script_start + last
    else:
        hyphen_cluster = script_start
    shaped = face.shape(text, offset, end_offset + len(end_chars), rtl, script, params.language, params.features)
    result = []
    for glyph_face, glyph, cluster, x_advance, x_offset, y_offset in shaped:
        if cluster < core_offset:
            mapped = script_start
        elif cluster < end_offset:
            mapped = script_start + cluster - core_offset
        else:
            mapped = hyphen_cluster
        result.append((glyph_face, glyph, mapped, x_advance, x_offset, y_offset))
    return result


def _piece(context, piece_start, piece_end, rtl, params, start_hyphen, end_hyphen):
    key = (context, piece_start, piece_end, rtl, params.key, start_hyphen, end_hyphen)
    with _cache_lock:
        cached = _pieces.get(key)
        if cached is not None:
            _pieces.move_to_end(key)
            return cached
    piece = _shape_piece(context, piece_start, piece_end, rtl, params, start_hyphen, end_hyphen)
    with _cache_lock:
        _pieces[key] = piece
        while len(_pieces) > _PIECE_CACHE_SIZE:
            _pieces.popitem(last=False)
    return piece


def _previous_word_break(units, offset):
    if offset == 0:
        return 0
    offset = min(offset, len(units))
    if props.is_word_break_before(ord(units[offset - 1])):
        return offset - 1
    for index in range(offset - 1, 0, -1):
        if props.is_word_break_before(ord(units[index])) or props.is_word_break_after(ord(units[index - 1])):
            return index
    return 0


def _next_word_break(units, offset):
    length = len(units)
    if offset >= length:
        return length
    if props.is_word_break_after(ord(units[offset])):
        return offset + 1
    for index in range(offset + 1, length):
        if props.is_word_break_before(ord(units[index])):
            return index
    return length


def _split(units, start, end, rtl):
    pieces = []
    if rtl:
        position = end
        while position > start:
            piece_end = position
            position = _previous_word_break(units, position)
            pieces.append((position, _next_word_break(units, piece_end), max(position, start), piece_end))
    else:
        position = start
        while position < end:
            piece_start = position
            context_start = _previous_word_break(units, position)
            position = _next_word_break(units, position)
            pieces.append((context_start, position, piece_start, min(position, end)))
    return pieces


def _bidi_runs(text, start, end, bidi_flags):
    from onegram.emulation.java_text_icu import Bidi
    if end <= start:
        return []
    bidi_flags = int(bidi_flags)
    if bidi_flags in (BIDI_FORCE_LTR, BIDI_FORCE_RTL):
        return [(start, end, bidi_flags == BIDI_FORCE_RTL)]
    direction = {BIDI_LTR: Bidi.DIRECTION_LEFT_TO_RIGHT, BIDI_RTL: Bidi.DIRECTION_RIGHT_TO_LEFT, BIDI_DEFAULT_LTR: Bidi.DIRECTION_DEFAULT_LEFT_TO_RIGHT,
                 BIDI_DEFAULT_RTL: Bidi.DIRECTION_DEFAULT_RIGHT_TO_LEFT}[bidi_flags]
    bidi = Bidi(text, direction)
    count = bidi.getRunCount()
    if count <= 1:
        return [(start, end, bool(bidi.getLevelAt(start) & 1))]
    runs = [(bidi.getRunStart(index), bidi.getRunLimit(index), bidi.getRunLevel(index)) for index in range(count)]
    levels = [run[2] for run in runs]
    order = list(range(count))
    highest = max(levels)
    lowest_odd = min(level for level in levels if level & 1) if any(level & 1 for level in levels) else highest + 1
    level = highest
    while level >= lowest_odd:
        index = 0
        while index < count:
            if levels[order[index]] >= level:
                limit = index
                while limit < count and levels[order[limit]] >= level:
                    limit += 1
                order[index:limit] = reversed(order[index:limit])
                index = limit
            else:
                index += 1
        level -= 1
    result = []
    for index in order:
        run_start, run_end, run_level = runs[index]
        clipped_start = max(run_start, start)
        clipped_end = min(run_end, end)
        if clipped_end > clipped_start:
            result.append((clipped_start, clipped_end, bool(run_level & 1)))
    return result


class _Layout(object):
    __slots__ = ('glyphs', 'advances', 'advance', 'bounds', 'extent')

    def __init__(self):
        self.glyphs = []
        self.advances = []
        self.advance = 0.0
        self.bounds = None
        self.extent = (0.0, 0.0)


def _forced(rtl):
    return BIDI_FORCE_RTL if rtl else BIDI_FORCE_LTR


def _layout(paint, units, start, end, context_start, context_end, bidi_flags, params=None):
    params = params or _Params(paint)
    text = units[context_start:context_end]
    range_start = start - context_start
    range_end = end - context_start
    layout = _Layout()
    layout.advances = [0.0] * (range_end - range_start)
    ascent = descent = 0.0
    for run_start, run_end, run_rtl in _bidi_runs(text, range_start, range_end, bidi_flags):
        for piece_context_start, piece_context_end, piece_start, piece_end in _split(text, run_start, run_end, run_rtl):
            start_hyphen = params.start_hyphen if piece_start == run_start else 0
            end_hyphen = params.end_hyphen if piece_end == run_end else 0
            context = text[piece_context_start:piece_context_end]
            piece = _piece(context, piece_start - piece_context_start, piece_end - piece_context_start, run_rtl, params, start_hyphen, end_hyphen)
            word_spacing = params.word_spacing if piece_end - piece_start == 1 and props.is_word_space(ord(text[piece_start])) else 0.0
            ascent = min(ascent, piece.extent[0])
            descent = max(descent, piece.extent[1])
            base = piece_start - range_start
            for glyph in piece.glyphs:
                layout.glyphs.append(_Glyph(glyph.faked, glyph.face, glyph.glyph, layout.advance + glyph.x, glyph.y, glyph.advance, base + glyph.cluster))
            layout.bounds = _join(layout.bounds, piece.bounds, layout.advance, 0.0)
            for index, value in enumerate(piece.advances):
                layout.advances[base + index] = value
            layout.advances[base] += word_spacing
            layout.advance += piece.advance + word_spacing
    layout.extent = (ascent, descent)
    return layout


def advances(paint, text, start, end, context_start, context_end, rtl, widths, widths_offset):
    if end <= start:
        return 0.0
    layout = _layout(paint, text, start, end, context_start, context_end, rtl)
    if widths is not None:
        for index, value in enumerate(layout.advances):
            widths[widths_offset + index] = value
    return layout.advance


def _run_advance(values, units, layout_start, start, count, offset):
    advance = 0.0
    last_cluster = start
    cluster_width = 0.0
    for index in range(start, offset):
        value = values[index - layout_start]
        if value != 0.0:
            advance += value
            last_cluster = index
            cluster_width = value
    if offset < start + count and not _is_ascii_or_bidi_control(ord(units[offset])) and values[offset - layout_start] == 0.0:
        next_cluster = offset + 1
        while (next_cluster < start + count and values[next_cluster - layout_start] == 0.0
               and not _is_ascii_or_bidi_control(ord(units[next_cluster]))):
            next_cluster += 1
        clusters = 0
        clusters_after = 0
        window = values[start - layout_start:]
        for index in range(last_cluster, next_cluster):
            if props.is_grapheme_break(window, units, start, count, index):
                clusters += 1
                if index >= offset:
                    clusters_after += 1
        if clusters > 0:
            advance -= cluster_width * clusters_after / clusters
    return advance


def run_advance(paint, text, start, end, context_start, context_end, rtl, offset):
    layout = _layout(paint, text, start, end, context_start, context_end, _forced(rtl))
    if offset == end:
        return layout.advance
    buffer = text[context_start:context_end]
    first = start - context_start
    return _run_advance(layout.advances, buffer, first, first, end - start, offset - context_start)


def distribute_advances(values, units, start, count):
    cluster_start = start
    while cluster_start < start + count:
        cluster_advance = values[cluster_start - start]
        cluster_end = cluster_start + 1
        while cluster_end < start + count and values[cluster_end - start] == 0.0 and not _is_ascii_or_bidi_control(ord(units[cluster_end])):
            cluster_end += 1
        breaks = [index for index in range(cluster_start, cluster_end) if props.is_grapheme_break(values, units, start, count, index)]
        if len(breaks) > 1:
            for index in breaks:
                values[index - start] = cluster_advance / len(breaks)
        cluster_start = cluster_end


def run_character_advance(paint, text, start, end, context_start, context_end, rtl, offset, widths, widths_offset):
    layout = _layout(paint, text, start, end, context_start, context_end, _forced(rtl))
    buffer = text[context_start:context_end]
    first = start - context_start
    count = end - start
    values = list(layout.advances)
    if offset == end:
        advance = layout.advance
    else:
        advance = _run_advance(values, buffer, first, first, count, offset - context_start)
    if widths is not None:
        distribute_advances(values, buffer, first, count)
        for index, value in enumerate(values):
            widths[widths_offset + index] = value
    clusters = len({glyph.cluster for glyph in layout.glyphs})
    return advance, layout.bounds if layout.bounds is not None else (0.0, 0.0, 0.0, 0.0), clusters


def offset_for_advance(paint, text, start, end, context_start, context_end, rtl, advance):
    buffer = text[context_start:context_end]
    first = start - context_start
    count = end - start
    values = _layout(paint, text, start, end, context_start, context_end, _forced(rtl)).advances if count else []
    x = 0.0
    last_cluster_x = 0.0
    search_x = 0.0
    last_cluster = first
    search_start = first
    for index in range(first, first + count):
        if props.is_grapheme_break(values, buffer, first, count, index):
            search_start = last_cluster
            search_x = last_cluster_x
        width = values[index - first]
        if width != 0.0:
            last_cluster = index
            last_cluster_x = x
            x += width
            if x > advance:
                break
    best = search_start
    best_distance = math.inf
    for index in range(search_start, first + count + 1):
        if props.is_grapheme_break(values, buffer, first, count, index):
            delta = _run_advance(values, buffer, first, search_start, count - search_start, index) + search_x - advance
            if abs(delta) < best_distance:
                best_distance = abs(delta)
                best = index
            if delta >= 0.0:
                break
    return best + context_start


def run_cursor(paint, text, context_start, context_end, rtl, offset, cursor_opt):
    count = context_end - context_start
    values = _layout(paint, text, context_start, context_end, 0, context_end, _forced(rtl)).advances if count else []

    def is_break(position):
        return props.is_grapheme_break(values, text, context_start, count, position)
    if cursor_opt in (CURSOR_AFTER, CURSOR_AT_OR_AFTER):
        if cursor_opt == CURSOR_AFTER and offset < context_start + count:
            offset += 1
        while not is_break(offset):
            offset += 1
    elif cursor_opt in (CURSOR_BEFORE, CURSOR_AT_OR_BEFORE):
        if cursor_opt == CURSOR_BEFORE and offset > context_start:
            offset -= 1
        while not is_break(offset):
            offset -= 1
    elif not is_break(offset):
        offset = -1
    return offset


def text_bounds(paint, text, start, end):
    if end <= start:
        return 0, 0, 0, 0
    layout = _layout(paint, text, start, end, start, end, paint.getBidiFlags())
    if layout.bounds is None:
        return 0, 0, 0, 0
    left, top, right, bottom = layout.bounds
    return int(math.floor(left)), int(math.floor(top)), int(math.ceil(right)), int(math.ceil(bottom))


def _base_metrics(paint, params):
    faked = params.collection.base_font_faked(params.weight, params.italic)
    size = params.text_size
    top, ascent, descent, bottom, leading, metrics = _scaled_metrics(faked.font, size)
    if params.elegant:
        top = -size * ELEGANT_TOP / 2048
        bottom = -size * ELEGANT_BOTTOM / 2048
        ascent = -size * ELEGANT_ASCENT / 2048
        descent = -size * ELEGANT_DESCENT / 2048
        leading = size * ELEGANT_LEADING / 2048
    return top, ascent, descent, bottom, leading, metrics


def font_metrics(paint):
    return _base_metrics(paint, _Params(paint))[:5]


def text_font_metrics(paint, text, start, end, context_start, context_end, rtl):
    params = _Params(paint)
    top, _ascent, _descent, bottom, leading, _metrics_value = _base_metrics(paint, params)
    ascent, descent = _layout(paint, text, start, end, context_start, context_end, _forced(rtl), params).extent if end > start else (0.0, 0.0)
    return min(ascent, top), ascent, descent, max(descent, bottom), leading


def decoration_metrics(paint):
    params = _Params(paint)
    size = params.text_size
    metrics = _base_metrics(paint, params)[5]
    if metrics.underline_valid:
        underline_position = metrics.underline_position * size
        underline_thickness = metrics.underline_thickness * size
    else:
        underline_position = STD_UNDERLINE_TOP * size
        underline_thickness = STD_UNDERLINE_THICKNESS * size
    return underline_position, underline_thickness, STD_STRIKE_THRU_TOP * size, STD_STRIKE_THRU_THICKNESS * size


def supports_axes(typeface, axes):
    return typefaces.supports_axes(typeface, axes)


def has_glyph(paint, string):
    params = _Params(paint)
    length = len(string)
    characters = 0
    previous = None
    index = 0
    while index < length:
        unit = ord(string[index])
        code = unit
        if 0xDC00 <= unit <= 0xDFFF:
            return False
        if 0xD800 <= unit <= 0xDBFF:
            if index + 1 == length:
                return False
            index += 1
            trail = ord(string[index])
            if not 0xDC00 <= trail <= 0xDFFF:
                return False
            code = 0x10000 + ((unit - 0xD800) << 10) + (trail - 0xDC00)
        if previous is not None and props.is_variation_selector(code):
            if not params.collection.has_variation_selector(previous, code):
                return False
            if characters == 1 and index + 1 == length:
                return True
        characters += 1
        previous = code
        index += 1
    bidi_flags = paint.getBidiFlags()
    layout = _layout(paint, string, 0, length, 0, length, bidi_flags, params)
    glyph_count = sum(1 for position, glyph in enumerate(layout.glyphs)
                      if glyph.glyph != SPACE_GLYPH_ID or (layout.advances[position] if position < len(layout.advances) else 0.0) != 0.0)
    if glyph_count != 1 and characters > 1:
        return False
    if glyph_count == 0 or any(glyph.glyph == 0 for glyph in layout.glyphs):
        return False
    if characters == 2 and _is_flag(string):
        reference = _layout(paint, ZZ_FLAG, 0, 4, 0, 4, bidi_flags, params)
        if len(reference.glyphs) != 1 or any(glyph.glyph == 0 for glyph in reference.glyphs):
            return True
        return reference.glyphs[0].glyph != layout.glyphs[0].glyph
    return True


def _is_flag(string):
    if len(string) != 4 or string[0] != '\ud83c' or string[2] != '\ud83c':
        return False
    return 0xDDE6 <= ord(string[1]) <= 0xDDFF and 0xDDE6 <= ord(string[3]) <= 0xDDFF


def break_text(paint, text, start, end, forwards, max_width, measured):
    values = _layout(paint, text, start, end, start, end, paint.getBidiFlags()).advances
    count = end - start
    measured_count = 0
    total = 0.0
    for position in range(count):
        index = position if forwards else count - position - 1
        width = values[index]
        if total + width > max_width:
            break
        if forwards or width != 0.0:
            measured_count = position + 1
        total += width
    if measured is not None and len(measured) > 0:
        measured[0] = total
    return measured_count


_rasters = OrderedDict()
_raster_bytes = 0
_RASTER_LIMIT = 1024 * 1024


def trim_raster_cache():
    global _raster_bytes
    with _cache_lock:
        _rasters.clear()
        _raster_bytes = 0


class GlyphRun(object):
    def __init__(self, face, glyphs, positions, glyph_advances, size, scale_x, skew, embolden, antialias):
        self.face = face
        self.glyphs = tuple(glyphs)
        self.positions = tuple(positions)
        self._advances = tuple(glyph_advances)
        self.size = size
        self.scale_x = scale_x
        self.size_x = size * scale_x
        self.size_y = size
        self.skew = skew
        self.strength = _fdot6_strength(size) if embolden else 0.0
        self.antialias = antialias
        self.is_color = bool(face.is_color)

    def face_at(self, index):
        return self.face

    def advance(self, index):
        return self._advances[index]

    def glyph_outline(self, index):
        segments = self.face.outline(self.glyphs[index])
        if not segments:
            return []
        return outline.to_paint(outline.glyph_space(segments, self.size_x, self.size_y, self.skew, self.strength))

    def outline_segments(self):
        result = []
        for index, (x, y) in enumerate(self.positions):
            segments = self.glyph_outline(index)
            if segments:
                result.extend(outline.map_segments(segments, 1.0, 0.0, 0.0, 1.0, x, y))
        return result

    def rasterize(self, matrix, clip):
        global _raster_bytes
        rasterizer = backend()
        key = (rasterizer, weakref.ref(self.face), self.glyphs, tuple(tuple(position) for position in self.positions), self.size_x, self.size_y,
               self.skew, self.strength, self.antialias, self.is_color, tuple(matrix), tuple(clip))
        with _cache_lock:
            cached = _rasters.get(key)
            if cached is not None:
                _rasters.move_to_end(key)
                return cached[0]
        raster = rasterizer.rasterize(self, matrix, clip)
        if raster is None:
            return None
        data, left, top, width, height, is_color = raster
        result = (bytes(data), left, top, width, height, is_color)
        cost = len(result[0]) + len(self.glyphs) * 64 + 512
        if cost <= _RASTER_LIMIT:
            with _cache_lock:
                previous = _rasters.pop(key, None)
                if previous is not None:
                    _raster_bytes -= previous[1]
                while _rasters and (_raster_bytes + cost > _RASTER_LIMIT or len(_rasters) >= 256):
                    _, previous = _rasters.popitem(last=False)
                    _raster_bytes -= previous[1]
                _rasters[key] = (result, cost)
                _raster_bytes += cost
        return result


def _runs_from_layout(layout, params, x, y):
    runs = []
    current = None
    for glyph in layout.glyphs:
        if current is None or glyph.face is not current[0]:
            current = (glyph.face, glyph.faked, [], [], [])
            runs.append(current)
        current[2].append(glyph.glyph)
        current[3].append((x + glyph.x, y + glyph.y))
        current[4].append(glyph.advance)
    result = []
    for face, faked, glyph_ids, positions, glyph_advances in runs:
        skew = params.skew - (0.25 if faked.fake_italic else 0.0)
        result.append(GlyphRun(face, glyph_ids, positions, glyph_advances, params.text_size, params.scale_x, skew, params.fake_bold or faked.fake_bold,
                               params.antialias))
    return result


def layout_runs(paint, text, start, end, context_start, context_end, x, y, rtl):
    if end <= start:
        return []
    params = _Params(paint)
    layout = _layout(paint, text, start, end, context_start, context_end, rtl, params)
    return _runs_from_layout(layout, params, x, y)


def text_path(paint, text, start, end, x, y, rtl):
    if end <= start:
        return []
    params = _Params(paint)
    layout = _layout(paint, text, start, end, start, end, rtl, params)
    align = paint.getTextAlign()
    name = align.name() if align is not None else 'LEFT'
    if name == 'CENTER':
        x -= layout.advance * 0.5
    elif name == 'RIGHT':
        x -= layout.advance
    segments = []
    for run in _runs_from_layout(layout, params, x, y):
        segments.extend(run.outline_segments())
    return segments


def glyph_run(font, paint, glyph_ids, positions):
    params = _Params(paint)
    face = font._native.face
    advances_list = [skia_advance(face, glyph, params.text_size, params.scale_x, params.skew, params.linear, params.hinting, params.antialias)
                     for glyph in glyph_ids]
    return GlyphRun(face, glyph_ids, positions, advances_list, params.text_size, params.scale_x, params.skew, params.fake_bold, params.antialias)


def font_glyph_bounds(font, glyph, paint):
    params = _Params(paint)
    face = font._native.face
    advance = skia_advance(face, glyph, params.text_size, params.scale_x, params.skew, params.linear, params.hinting, params.antialias)
    bounds = skia_bounds(face, glyph, params.text_size, params.scale_x, params.skew, params.fake_bold, params.hinting, params.antialias)
    return advance, (bounds if bounds is not None else (0.0, 0.0, 0.0, 0.0))


def font_metrics_for(font, paint):
    return _scaled_metrics(font._native, float(paint.getTextSize()))[:5]
