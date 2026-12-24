import bisect
import unicodedata

from onegram.emulation import android_graphics_text_unicode as data

GCB_OTHER = 0
GCB_CONTROL = 1
GCB_CR = 2
GCB_EXTEND = 3
GCB_L = 4
GCB_LF = 5
GCB_LV = 6
GCB_LVT = 7
GCB_T = 8
GCB_V = 9
GCB_SPACING_MARK = 10
GCB_PREPEND = 11
GCB_REGIONAL_INDICATOR = 12
GCB_E_BASE = 13
GCB_E_BASE_GAZ = 14
GCB_E_MODIFIER = 15
GCB_GLUE_AFTER_ZWJ = 16
GCB_ZWJ = 17
_EMOJI = 1
_EMOJI_PRESENTATION = 2
_EMOJI_MODIFIER = 4
_EMOJI_MODIFIER_BASE = 8
_PURE_KILLERS = frozenset((0x0E3A, 0x0E4E, 0x0F84, 0x103A, 0x1714, 0x1734, 0x17D1, 0x1BAA, 0x1BF2, 0x1BF3, 0xA806, 0xA953, 0xABED, 0x11134,
                           0x112EA, 0x1172B))
_NOT_LETTER_SPACED = frozenset(('Arab', 'Nkoo', 'Phlp', 'Mand', 'Mong', 'Phag', 'Deva', 'Beng', 'Guru', 'Modi', 'Shrd', 'Sylo', 'Tirh', 'Ogam'))
_STICKY = frozenset((0x21, 0x2C, 0x2D, 0x2E, 0x3A, 0x3B, 0x3F, 0x00A0, 0x2010, 0x2011, 0x202F, 0x2640, 0x2642, 0x2695))


def script(code):
    index = bisect.bisect_right(data.SCRIPT_STARTS, code) - 1
    return data.SCRIPT_VALUES[index * 4:index * 4 + 4]


def grapheme_break(code):
    return ord(data.GRAPHEME_VALUES[bisect.bisect_right(data.GRAPHEME_STARTS, code) - 1]) - 0x41


def _emoji(code):
    return ord(data.EMOJI_VALUES[bisect.bisect_right(data.EMOJI_STARTS, code) - 1]) - 0x41


def is_emoji(code):
    return bool(_emoji(code) & _EMOJI)


def is_emoji_presentation(code):
    return bool(_emoji(code) & _EMOJI_PRESENTATION)


def is_emoji_modifier(code):
    return bool(_emoji(code) & _EMOJI_MODIFIER)


def is_emoji_base(code):
    if code in (0x1F91D, 0x1F93C):
        return True
    return bool(_emoji(code) & _EMOJI_MODIFIER_BASE)


def is_variation_selector(code):
    return 0xFE00 <= code <= 0xFE0F or 0xE0100 <= code <= 0xE01EF


def is_combining(code):
    return unicodedata.category(chr(code))[0] == 'M'


def is_sticky(code):
    return code in _STICKY


def does_not_need_font_support(code):
    return (code in (0x00AD, 0x034F, 0x061C, 0xFEFF) or 0x200C <= code <= 0x200F or 0x202A <= code <= 0x202E or 0x2066 <= code <= 0x2069
            or is_variation_selector(code))


def raw_decomposition_first(code):
    decomposition = unicodedata.decomposition(chr(code))
    if not decomposition or decomposition.startswith('<'):
        return None
    return int(decomposition.split()[0], 16)


def letter_spacing_allowed(script_tag):
    return script_tag not in _NOT_LETTER_SPACED


def is_word_space(unit):
    return unit == 0x20 or unit == 0xA0


def is_word_break_after(unit):
    return (unit == 0x20 or 0x2000 <= unit <= 0x200A or unit == 0x3000 or 0x2066 <= unit <= 0x2069 or 0x202A <= unit <= 0x202E
            or unit in (0x200E, 0x200F))


def is_word_break_before(unit):
    return is_word_break_after(unit) or 0x3400 <= unit <= 0x9FFF


def _tailored_break(code):
    if (code in (0x00AD, 0x061C, 0x180E, 0x200B, 0x200E, 0x200F, 0xFEFF) or 0x202A <= code <= 0x202E or (code | 0xF) == 0x206F
            or (code | 0x7F) == 0xE007F):
        return GCB_EXTEND
    if code == 0x0E33:
        return GCB_OTHER
    return grapheme_break(code)


def _previous(units, start, offset):
    unit = ord(units[offset - 1])
    if 0xDC00 <= unit <= 0xDFFF and offset - 2 >= start:
        lead = ord(units[offset - 2])
        if 0xD800 <= lead <= 0xDBFF:
            return 0x10000 + ((lead - 0xD800) << 10) + (unit - 0xDC00), offset - 2
    return unit, offset - 1


def _next(units, offset, limit):
    unit = ord(units[offset])
    if 0xD800 <= unit <= 0xDBFF and offset + 1 < limit:
        trail = ord(units[offset + 1])
        if 0xDC00 <= trail <= 0xDFFF:
            return 0x10000 + ((unit - 0xD800) << 10) + (trail - 0xDC00), offset + 2
    return unit, offset + 1


def is_grapheme_break(advances, units, start, count, offset):
    if offset <= start or offset >= start + count:
        return True
    unit = ord(units[offset])
    if 0xDC00 <= unit <= 0xDFFF:
        return not 0xD800 <= ord(units[offset - 1]) <= 0xDBFF
    c1, offset_back = _previous(units, start, offset)
    c2, _offset_forward = _next(units, offset, start + count)
    p1 = _tailored_break(c1)
    p2 = _tailored_break(c2)
    if p1 == GCB_CR and p2 == GCB_LF:
        return False
    if p1 in (GCB_CONTROL, GCB_CR, GCB_LF):
        return True
    if p2 in (GCB_CONTROL, GCB_CR, GCB_LF):
        return True
    if p1 == GCB_L and p2 in (GCB_L, GCB_V, GCB_LV, GCB_LVT):
        return False
    if p1 in (GCB_LV, GCB_V) and p2 in (GCB_V, GCB_T):
        return False
    if p1 in (GCB_LVT, GCB_T) and p2 == GCB_T:
        return False
    if p2 in (GCB_EXTEND, GCB_ZWJ, GCB_SPACING_MARK) or p1 == GCB_PREPEND:
        return False
    if advances is not None and advances[offset - start] != 0.0:
        return True
    if is_emoji_modifier(c2):
        c0, p0, back = c1, p1, offset_back
        if p0 == GCB_EXTEND and back > start:
            c0, back = _previous(units, start, back)
        if is_emoji_base(c0):
            return False
    if p1 == GCB_ZWJ and is_emoji(c2) and offset_back > start:
        c0, back = _previous(units, start, offset_back)
        if c0 == 0xFE0F and back > start:
            c0, back = _previous(units, start, back)
        if is_emoji(c0):
            return False
    if p1 == GCB_REGIONAL_INDICATOR and p2 == GCB_REGIONAL_INDICATOR:
        if advances is not None:
            return False
        barrier = max(start, offset_back - 1000)
        back = offset_back
        while back > barrier:
            c0, previous = _previous(units, barrier, back)
            if _tailored_break(c0) != GCB_REGIONAL_INDICATOR:
                break
            back = previous
        return (offset - back) % 4 == 0
    if unicodedata.combining(chr(c1)) == 9 and c1 not in _PURE_KILLERS and unicodedata.category(chr(c2)) == 'Lo':
        return False
    return True
