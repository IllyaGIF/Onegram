import ctypes
import math
import threading

from onegram.emulation import android_graphics_text_outline as outline

FT_LOAD_DEFAULT = 0
FT_LOAD_NO_HINTING = 1 << 1
FT_LOAD_NO_BITMAP = 1 << 3
FT_LOAD_IGNORE_GLOBAL_ADVANCE_WIDTH = 1 << 9
FT_LOAD_NO_AUTOHINT = 1 << 15
FT_LOAD_TARGET_MONO = 2 << 16
FT_LOAD_COLOR = 1 << 20
FT_PIXEL_MODE_MONO = 1
FT_PIXEL_MODE_GRAY = 2
FT_PIXEL_MODE_BGRA = 7
HB_MEMORY_MODE_READONLY = 1
HB_DIRECTION_LTR = 4
HB_DIRECTION_RTL = 5
FC_MATCH_PATTERN = 0
FC_SLANT_ITALIC = 100
FC_SLANT_ROMAN = 0
_MAX_OUTLINE_POINTS = 30000
_lock = threading.RLock()
_state = {}


class FT_Vector(ctypes.Structure):
    _fields_ = [('x', ctypes.c_long), ('y', ctypes.c_long)]


class FT_BBox(ctypes.Structure):
    _fields_ = [('xMin', ctypes.c_long), ('yMin', ctypes.c_long), ('xMax', ctypes.c_long), ('yMax', ctypes.c_long)]


class FT_Matrix(ctypes.Structure):
    _fields_ = [('xx', ctypes.c_long), ('xy', ctypes.c_long), ('yx', ctypes.c_long), ('yy', ctypes.c_long)]


class FT_Generic(ctypes.Structure):
    _fields_ = [('data', ctypes.c_void_p), ('finalizer', ctypes.c_void_p)]


class FT_Bitmap(ctypes.Structure):
    _fields_ = [('rows', ctypes.c_uint), ('width', ctypes.c_uint), ('pitch', ctypes.c_int), ('buffer', ctypes.POINTER(ctypes.c_ubyte)),
                ('num_grays', ctypes.c_ushort), ('pixel_mode', ctypes.c_ubyte), ('palette_mode', ctypes.c_ubyte), ('palette', ctypes.c_void_p)]


class FT_Outline(ctypes.Structure):
    _fields_ = [('n_contours', ctypes.c_short), ('n_points', ctypes.c_short), ('points', ctypes.POINTER(FT_Vector)),
                ('tags', ctypes.POINTER(ctypes.c_ubyte)), ('contours', ctypes.POINTER(ctypes.c_short)), ('flags', ctypes.c_int)]


class FT_Glyph_Metrics(ctypes.Structure):
    _fields_ = [(name, ctypes.c_long) for name in ('width', 'height', 'horiBearingX', 'horiBearingY', 'horiAdvance', 'vertBearingX', 'vertBearingY',
                                                  'vertAdvance')]


class FT_GlyphSlotRec(ctypes.Structure):
    _fields_ = [('library', ctypes.c_void_p), ('face', ctypes.c_void_p), ('next', ctypes.c_void_p), ('glyph_index', ctypes.c_uint),
                ('generic', FT_Generic), ('metrics', FT_Glyph_Metrics), ('linearHoriAdvance', ctypes.c_long), ('linearVertAdvance', ctypes.c_long),
                ('advance', FT_Vector), ('format', ctypes.c_uint), ('bitmap', FT_Bitmap), ('bitmap_left', ctypes.c_int), ('bitmap_top', ctypes.c_int),
                ('outline', FT_Outline)]


class FT_FaceRec(ctypes.Structure):
    _fields_ = [('num_faces', ctypes.c_long), ('face_index', ctypes.c_long), ('face_flags', ctypes.c_long), ('style_flags', ctypes.c_long),
                ('num_glyphs', ctypes.c_long), ('family_name', ctypes.c_char_p), ('style_name', ctypes.c_char_p), ('num_fixed_sizes', ctypes.c_int),
                ('available_sizes', ctypes.c_void_p), ('num_charmaps', ctypes.c_int), ('charmaps', ctypes.c_void_p), ('generic', FT_Generic),
                ('bbox', FT_BBox), ('units_per_EM', ctypes.c_ushort), ('ascender', ctypes.c_short), ('descender', ctypes.c_short),
                ('height', ctypes.c_short), ('max_advance_width', ctypes.c_short), ('max_advance_height', ctypes.c_short),
                ('underline_position', ctypes.c_short), ('underline_thickness', ctypes.c_short), ('glyph', ctypes.POINTER(FT_GlyphSlotRec)),
                ('size', ctypes.c_void_p), ('charmap', ctypes.c_void_p)]


_MOVE = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.POINTER(FT_Vector), ctypes.c_void_p)
_CONIC = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.POINTER(FT_Vector), ctypes.POINTER(FT_Vector), ctypes.c_void_p)
_CUBIC = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.POINTER(FT_Vector), ctypes.POINTER(FT_Vector), ctypes.POINTER(FT_Vector), ctypes.c_void_p)


class FT_Outline_Funcs(ctypes.Structure):
    _fields_ = [('move_to', _MOVE), ('line_to', _MOVE), ('conic_to', _CONIC), ('cubic_to', _CUBIC), ('shift', ctypes.c_int), ('delta', ctypes.c_long)]


class hb_feature_t(ctypes.Structure):
    _fields_ = [('tag', ctypes.c_uint32), ('value', ctypes.c_uint32), ('start', ctypes.c_uint), ('end', ctypes.c_uint)]


class hb_variation_t(ctypes.Structure):
    _fields_ = [('tag', ctypes.c_uint32), ('value', ctypes.c_float)]


class hb_glyph_info_t(ctypes.Structure):
    _fields_ = [('codepoint', ctypes.c_uint32), ('mask', ctypes.c_uint32), ('cluster', ctypes.c_uint32), ('var1', ctypes.c_uint32),
                ('var2', ctypes.c_uint32)]


class hb_glyph_position_t(ctypes.Structure):
    _fields_ = [('x_advance', ctypes.c_int32), ('y_advance', ctypes.c_int32), ('x_offset', ctypes.c_int32), ('y_offset', ctypes.c_int32),
                ('var', ctypes.c_uint32)]


class hb_glyph_extents_t(ctypes.Structure):
    _fields_ = [('x_bearing', ctypes.c_int32), ('y_bearing', ctypes.c_int32), ('width', ctypes.c_int32), ('height', ctypes.c_int32)]


class FcFontSet(ctypes.Structure):
    _fields_ = [('nfont', ctypes.c_int), ('sfont', ctypes.c_int), ('fonts', ctypes.POINTER(ctypes.c_void_p))]


_SIGNATURES = {
    'freetype': {
        'FT_Init_FreeType': (ctypes.c_int, ctypes.POINTER(ctypes.c_void_p)),
        'FT_New_Memory_Face': (ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_long, ctypes.c_long, ctypes.POINTER(ctypes.c_void_p)),
        'FT_Done_Face': (ctypes.c_int, ctypes.c_void_p),
        'FT_Set_Var_Design_Coordinates': (ctypes.c_int, ctypes.c_void_p, ctypes.c_uint, ctypes.POINTER(ctypes.c_long)),
        'FT_Set_Char_Size': (ctypes.c_int, ctypes.c_void_p, ctypes.c_long, ctypes.c_long, ctypes.c_uint, ctypes.c_uint),
        'FT_Select_Size': (ctypes.c_int, ctypes.c_void_p, ctypes.c_int),
        'FT_Set_Transform': (None, ctypes.c_void_p, ctypes.POINTER(FT_Matrix), ctypes.POINTER(FT_Vector)),
        'FT_Load_Glyph': (ctypes.c_int, ctypes.c_void_p, ctypes.c_uint, ctypes.c_int32),
        'FT_Get_Advance': (ctypes.c_int, ctypes.c_void_p, ctypes.c_uint, ctypes.c_int32, ctypes.POINTER(ctypes.c_long)),
        'FT_Outline_Decompose': (ctypes.c_int, ctypes.POINTER(FT_Outline), ctypes.POINTER(FT_Outline_Funcs), ctypes.c_void_p),
        'FT_Outline_Embolden': (ctypes.c_int, ctypes.POINTER(FT_Outline), ctypes.c_long),
        'FT_Outline_Get_CBox': (None, ctypes.POINTER(FT_Outline), ctypes.POINTER(FT_BBox)),
        'FT_Outline_Get_Bitmap': (ctypes.c_int, ctypes.c_void_p, ctypes.POINTER(FT_Outline), ctypes.POINTER(FT_Bitmap)),
    },
    'harfbuzz': {
        'hb_blob_create': (ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint, ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p),
        'hb_blob_destroy': (None, ctypes.c_void_p),
        'hb_face_create': (ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint),
        'hb_face_destroy': (None, ctypes.c_void_p),
        'hb_font_create': (ctypes.c_void_p, ctypes.c_void_p),
        'hb_font_destroy': (None, ctypes.c_void_p),
        'hb_font_set_scale': (None, ctypes.c_void_p, ctypes.c_int, ctypes.c_int),
        'hb_font_set_variations': (None, ctypes.c_void_p, ctypes.POINTER(hb_variation_t), ctypes.c_uint),
        'hb_font_get_glyph_h_advance': (ctypes.c_int32, ctypes.c_void_p, ctypes.c_uint32),
        'hb_font_get_glyph_extents': (ctypes.c_int, ctypes.c_void_p, ctypes.c_uint32, ctypes.POINTER(hb_glyph_extents_t)),
        'hb_buffer_create': (ctypes.c_void_p,),
        'hb_buffer_destroy': (None, ctypes.c_void_p),
        'hb_buffer_add_utf16': (None, ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint16), ctypes.c_int, ctypes.c_uint, ctypes.c_int),
        'hb_buffer_set_direction': (None, ctypes.c_void_p, ctypes.c_int),
        'hb_buffer_set_script': (None, ctypes.c_void_p, ctypes.c_uint32),
        'hb_buffer_set_language': (None, ctypes.c_void_p, ctypes.c_void_p),
        'hb_language_from_string': (ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int),
        'hb_script_from_string': (ctypes.c_uint32, ctypes.c_char_p, ctypes.c_int),
        'hb_shape': (None, ctypes.c_void_p, ctypes.c_void_p, ctypes.POINTER(hb_feature_t), ctypes.c_uint),
        'hb_buffer_get_glyph_infos': (ctypes.POINTER(hb_glyph_info_t), ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint)),
        'hb_buffer_get_glyph_positions': (ctypes.POINTER(hb_glyph_position_t), ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint)),
    },
    'fontconfig': {
        'FcPatternCreate': (ctypes.c_void_p,),
        'FcPatternDestroy': (None, ctypes.c_void_p),
        'FcPatternAddString': (ctypes.c_int, ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p),
        'FcPatternAddInteger': (ctypes.c_int, ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int),
        'FcPatternAddBool': (ctypes.c_int, ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int),
        'FcPatternAddCharSet': (ctypes.c_int, ctypes.c_void_p, ctypes.c_char_p, ctypes.c_void_p),
        'FcPatternGetString': (ctypes.c_int, ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int, ctypes.POINTER(ctypes.c_char_p)),
        'FcPatternGetInteger': (ctypes.c_int, ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int, ctypes.POINTER(ctypes.c_int)),
        'FcPatternGetCharSet': (ctypes.c_int, ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int, ctypes.POINTER(ctypes.c_void_p)),
        'FcCharSetCreate': (ctypes.c_void_p,),
        'FcCharSetDestroy': (None, ctypes.c_void_p),
        'FcCharSetAddChar': (ctypes.c_int, ctypes.c_void_p, ctypes.c_uint32),
        'FcCharSetHasChar': (ctypes.c_int, ctypes.c_void_p, ctypes.c_uint32),
        'FcConfigSubstitute': (ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int),
        'FcDefaultSubstitute': (None, ctypes.c_void_p),
        'FcFontSort': (ctypes.POINTER(FcFontSet), ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p, ctypes.POINTER(ctypes.c_int)),
        'FcFontSetDestroy': (None, ctypes.POINTER(FcFontSet)),
        'FcWeightFromOpenType': (ctypes.c_int, ctypes.c_int),
    },
}
_LIBRARIES = {'freetype': 'libfreetype.so.6', 'harfbuzz': 'libharfbuzz.so.0', 'fontconfig': 'libfontconfig.so.1'}


class _Api(object):
    def __init__(self, kind):
        library = ctypes.CDLL(_LIBRARIES[kind])
        for name, signature in _SIGNATURES[kind].items():
            function = getattr(library, name)
            function.restype = signature[0]
            function.argtypes = list(signature[1:])
            setattr(self, name, function)


def _api(kind):
    api = _state.get(kind)
    if api is None:
        with _lock:
            api = _state.get(kind)
            if api is None:
                api = _api_create(kind)
    return api


def _api_create(kind):
    api = _Api(kind)
    if kind == 'freetype':
        library = ctypes.c_void_p()
        if api.FT_Init_FreeType(ctypes.byref(library)):
            raise OSError('FT_Init_FreeType failed')
        api.library = library
    _state[kind] = api
    return api


def _hinted_flags(antialias):
    return (FT_LOAD_DEFAULT if antialias else FT_LOAD_TARGET_MONO) | FT_LOAD_NO_AUTOHINT | FT_LOAD_IGNORE_GLOBAL_ADVANCE_WIDTH


def hb_tag(tag):
    data = tag.encode('latin-1')
    return (data[0] << 24) | (data[1] << 16) | (data[2] << 8) | data[3]


class FreeTypeFace(object):
    def __init__(self, source, variations):
        ft = _api('freetype')
        hb = _api('harfbuzz')
        sfnt = source.sfnt
        data = source.data
        self.source = source
        self.sfnt = sfnt
        self.upem = float(sfnt.upem)
        self.is_color = sfnt.has_table('CBDT') or sfnt.has_table('sbix')
        self.bitmap_only = sfnt.is_bitmap_only
        self.integer_ppem = bool(sfnt.head['flags'] & 8)
        self._lock = threading.RLock()
        self._buffer = ctypes.create_string_buffer(data, len(data))
        handle = ctypes.c_void_p()
        if ft.FT_New_Memory_Face(ft.library, self._buffer, len(data), source.index, ctypes.byref(handle)):
            raise ValueError('FreeType rejected the font data')
        self._handle = handle
        self._face = ctypes.cast(handle, ctypes.POINTER(FT_FaceRec))
        axes = sfnt.axes
        if axes:
            values = [min(max(variations.get(axis.tag, axis.default), axis.minimum), axis.maximum) for axis in axes]
            coordinates = (ctypes.c_long * len(axes))(*[int(round(value * 65536.0)) for value in values])
            ft.FT_Set_Var_Design_Coordinates(handle, len(axes), coordinates)
        blob = hb.hb_blob_create(self._buffer, len(data), HB_MEMORY_MODE_READONLY, None, None)
        hb_face = hb.hb_face_create(blob, source.index)
        hb.hb_blob_destroy(blob)
        self._font = hb.hb_font_create(hb_face)
        hb.hb_face_destroy(hb_face)
        self._scale = int(sfnt.upem) * 64
        hb.hb_font_set_scale(self._font, self._scale, self._scale)
        if axes:
            settings = (hb_variation_t * len(axes))(*[hb_variation_t(hb_tag(axis.tag), variations.get(axis.tag, axis.default)) for axis in axes])
            hb.hb_font_set_variations(self._font, settings, len(axes))
        self._size = None
        self._strike = None
        self._outlines = {}
        self._advances = {}
        self._bitmaps = {}
        self._apis = (ft, hb)

    def __del__(self):
        apis = getattr(self, '_apis', None)
        if apis is None:
            return
        ft, hb = apis
        if getattr(self, '_font', None):
            hb.hb_font_destroy(self._font)
            self._font = None
        if getattr(self, '_handle', None):
            ft.FT_Done_Face(self._handle)
            self._handle = None

    def _set_size(self, x26, y26):
        if self._size != (x26, y26):
            ft = self._apis[0]
            if ft.FT_Set_Char_Size(self._handle, x26, y26, 72, 72):
                self._size = None
                return False
            self._size = (x26, y26)
        return True

    def shape(self, units, item_start, item_end, rtl, script, language, features):
        hb = self._apis[1]
        count = len(units)
        text = (ctypes.c_uint16 * max(count, 1))(*[ord(unit) for unit in units])
        buffer = hb.hb_buffer_create()
        try:
            hb.hb_buffer_add_utf16(buffer, text, count, item_start, item_end - item_start)
            hb.hb_buffer_set_direction(buffer, HB_DIRECTION_RTL if rtl else HB_DIRECTION_LTR)
            hb.hb_buffer_set_script(buffer, hb.hb_script_from_string(script.encode('ascii'), 4))
            if language:
                hb.hb_buffer_set_language(buffer, hb.hb_language_from_string(language.encode('ascii', 'replace'), -1))
            array = (hb_feature_t * max(len(features), 1))(*[hb_feature_t(hb_tag(tag), value, 0, 0xffffffff) for tag, value in features])
            with self._lock:
                hb.hb_shape(self._font, buffer, array, len(features))
            length = ctypes.c_uint()
            infos = hb.hb_buffer_get_glyph_infos(buffer, ctypes.byref(length))
            positions = hb.hb_buffer_get_glyph_positions(buffer, None)
            scale = float(self._scale)
            return [(self, infos[index].codepoint, infos[index].cluster, positions[index].x_advance / scale, positions[index].x_offset / scale,
                     positions[index].y_offset / scale) for index in range(length.value)]
        finally:
            hb.hb_buffer_destroy(buffer)

    def advance(self, glyph):
        value = self._advances.get(glyph)
        if value is None:
            with self._lock:
                value = self._apis[1].hb_font_get_glyph_h_advance(self._font, glyph) / float(self._scale)
            self._advances[glyph] = value
        return value

    def _best_strike(self):
        if self._strike is None:
            sizes = self.sfnt.strike_sizes()
            self._strike = (len(sizes) - 1, sizes[-1]) if sizes else (0, int(self.upem))
        return self._strike

    def hinted_advance(self, glyph, x26, y26, antialias):
        ft = self._apis[0]
        advance = ctypes.c_long()
        with self._lock:
            if self.bitmap_only:
                index, ppem = self._best_strike()
                ft.FT_Select_Size(self._handle, index)
                self._size = None
                if ft.FT_Get_Advance(self._handle, glyph, FT_LOAD_DEFAULT, ctypes.byref(advance)):
                    return self.advance(glyph) * x26 / 64.0
                return advance.value / 65536.0 * x26 / 64.0 / ppem
            if not self._set_size(x26, y26):
                return self.advance(glyph) * x26 / 64.0
            if ft.FT_Get_Advance(self._handle, glyph, _hinted_flags(antialias), ctypes.byref(advance)):
                return self.advance(glyph) * x26 / 64.0
            return advance.value / 65536.0

    def _load(self, glyph, flags):
        ft = self._apis[0]
        if ft.FT_Load_Glyph(self._handle, glyph, flags):
            return None
        return self._face.contents.glyph.contents

    def outline(self, glyph):
        cached = self._outlines.get(glyph)
        if cached is not None:
            return cached
        segments = []
        if not self.bitmap_only:
            size = int(self.upem) * 64
            with self._lock:
                if self._set_size(size, size):
                    slot = self._load(glyph, FT_LOAD_NO_HINTING | FT_LOAD_NO_BITMAP)
                    if slot is not None and slot.outline.n_points > 0:
                        segments = _decompose(self._apis[0], slot.outline, 1.0 / (64.0 * self.upem))
        self._outlines[glyph] = segments
        return segments

    def glyph_cbox(self, glyph, x26, y26, shear, strength, hinting, antialias):
        ft = self._apis[0]
        with self._lock:
            if self.bitmap_only or not self._set_size(x26, y26):
                return None
            matrix = FT_Matrix(0x10000, int(round(-shear * 65536.0)), 0, 0x10000)
            ft.FT_Set_Transform(self._handle, ctypes.byref(matrix), None)
            try:
                slot = self._load(glyph, (_hinted_flags(antialias) if hinting else FT_LOAD_NO_HINTING | FT_LOAD_IGNORE_GLOBAL_ADVANCE_WIDTH)
                                  | FT_LOAD_NO_BITMAP)
                if slot is None or slot.outline.n_points <= 0:
                    return None
                if strength:
                    ft.FT_Outline_Embolden(ctypes.byref(slot.outline), int(round(strength * 64.0)))
                box = FT_BBox()
                ft.FT_Outline_Get_CBox(ctypes.byref(slot.outline), ctypes.byref(box))
                return box.xMin / 64.0, box.yMin / 64.0, box.xMax / 64.0, box.yMax / 64.0
            finally:
                ft.FT_Set_Transform(self._handle, None, None)

    def color_extents(self, glyph):
        extents = hb_glyph_extents_t()
        with self._lock:
            if not self._apis[1].hb_font_get_glyph_extents(self._font, glyph, ctypes.byref(extents)):
                return None
        scale = float(self._scale)
        return extents.x_bearing / scale, extents.y_bearing / scale, extents.width / scale, extents.height / scale

    def color_bitmap(self, glyph):
        cached = self._bitmaps.get(glyph)
        if cached is not None:
            return cached
        ft = self._apis[0]
        result = None
        with self._lock:
            index, ppem = self._best_strike()
            ft.FT_Select_Size(self._handle, index)
            self._size = None
            slot = self._load(glyph, FT_LOAD_COLOR)
            if slot is not None and slot.bitmap.pixel_mode == FT_PIXEL_MODE_BGRA and slot.bitmap.width and slot.bitmap.rows:
                bitmap = slot.bitmap
                width, rows, pitch = bitmap.width, bitmap.rows, bitmap.pitch
                raw = ctypes.string_at(bitmap.buffer, abs(pitch) * rows)
                pixels = bytearray(width * rows * 4)
                for row in range(rows):
                    line = raw[row * pitch:row * pitch + width * 4] if pitch > 0 else raw[(rows - 1 - row) * -pitch:(rows - 1 - row) * -pitch + width * 4]
                    target = row * width * 4
                    pixels[target:target + width * 4] = line
                pixels[0::4], pixels[2::4] = pixels[2::4], pixels[0::4]
                result = (bytes(pixels), width, rows, slot.bitmap_left, slot.bitmap_top, float(ppem))
        self._bitmaps[glyph] = result
        return result


def _decompose(ft, source, scale):
    segments = []
    state = {'open': False}

    def move_to(point, _user):
        if state['open']:
            segments.append(('close',))
        segments.append(('move', point.contents.x * scale, point.contents.y * scale))
        state['open'] = True
        return 0

    def line_to(point, _user):
        segments.append(('line', point.contents.x * scale, point.contents.y * scale))
        return 0

    def conic_to(control, point, _user):
        segments.append(('quad', control.contents.x * scale, control.contents.y * scale, point.contents.x * scale, point.contents.y * scale))
        return 0

    def cubic_to(first, second, point, _user):
        segments.append(('cubic', first.contents.x * scale, first.contents.y * scale, second.contents.x * scale, second.contents.y * scale,
                         point.contents.x * scale, point.contents.y * scale))
        return 0
    functions = FT_Outline_Funcs(_MOVE(move_to), _MOVE(line_to), _CONIC(conic_to), _CUBIC(cubic_to), 0, 0)
    ft.FT_Outline_Decompose(ctypes.byref(source), ctypes.byref(functions), None)
    if state['open']:
        segments.append(('close',))
    return segments


def _render_coverage(parts, left, top, width, height, antialias):
    ft = _api('freetype')
    coverage = bytearray(width * height)
    chunk = []
    count = 0
    for part in parts:
        size = len(part[0])
        if chunk and count + size > _MAX_OUTLINE_POINTS:
            _render_chunk(ft, chunk, left, top, width, height, antialias, coverage)
            chunk, count = [], 0
        chunk.append(part)
        count += size
    if chunk:
        _render_chunk(ft, chunk, left, top, width, height, antialias, coverage)
    return coverage


def _render_chunk(ft, parts, left, top, width, height, antialias, coverage):
    points = []
    tags = []
    ends = []
    tag_of = {'move': (1,), 'line': (1,), 'quad': (0, 1), 'cubic': (2, 2, 1)}
    for contour_points, operations in parts:
        first = len(points)
        for operation in operations:
            for index, tag in zip(operation[1:], tag_of[operation[0]]):
                x, y = contour_points[index]
                points.append((int(round((x - left) * 64.0)), int(round((top + height - y) * 64.0))))
                tags.append(tag)
        if len(points) - first > 1 and points[-1] == points[first] and tags[-1] == 1:
            points.pop()
            tags.pop()
        if len(points) == first:
            continue
        ends.append(len(points) - 1)
    if not points:
        return
    vectors = (FT_Vector * len(points))(*[FT_Vector(x, y) for x, y in points])
    tag_array = (ctypes.c_ubyte * len(tags))(*tags)
    end_array = (ctypes.c_short * len(ends))(*ends)
    source = FT_Outline(len(ends), len(points), vectors, tag_array, end_array, 0)
    if antialias:
        pixels = (ctypes.c_ubyte * (width * height))()
        bitmap = FT_Bitmap(height, width, width, pixels, 256, FT_PIXEL_MODE_GRAY, 0, None)
        ft.FT_Outline_Get_Bitmap(ft.library, ctypes.byref(source), ctypes.byref(bitmap))
        rendered = bytes(pixels)
    else:
        pitch = (width + 7) // 8
        pixels = (ctypes.c_ubyte * (pitch * height))()
        bitmap = FT_Bitmap(height, width, pitch, pixels, 2, FT_PIXEL_MODE_MONO, 0, None)
        ft.FT_Outline_Get_Bitmap(ft.library, ctypes.byref(source), ctypes.byref(bitmap))
        packed = bytes(pixels)
        rendered = bytearray(width * height)
        for row in range(height):
            base = row * pitch
            for column in range(width):
                if packed[base + (column >> 3)] & (0x80 >> (column & 7)):
                    rendered[row * width + column] = 255
    for index, value in enumerate(rendered):
        if value:
            current = coverage[index]
            coverage[index] = value if not current else current + value - (current * value + 127) // 255


def _device_bounds(box, clip):
    left = max(int(math.floor(box[0])), clip[0])
    top = max(int(math.floor(box[1])), clip[1])
    right = min(int(math.ceil(box[2])), clip[2])
    bottom = min(int(math.ceil(box[3])), clip[3])
    if right <= left or bottom <= top:
        return None
    return left, top, right - left, bottom - top


def _sample(pixels, width, height, x, y):
    x -= 0.5
    y -= 0.5
    x0 = int(math.floor(x))
    y0 = int(math.floor(y))
    fx = x - x0
    fy = y - y0
    result = [0.0, 0.0, 0.0, 0.0]
    for dy, wy in ((0, 1.0 - fy), (1, fy)):
        row = y0 + dy
        if wy == 0.0 or not 0 <= row < height:
            continue
        for dx, wx in ((0, 1.0 - fx), (1, fx)):
            column = x0 + dx
            weight = wx * wy
            if weight == 0.0 or not 0 <= column < width:
                continue
            base = (row * width + column) * 4
            for channel in range(4):
                result[channel] += pixels[base + channel] * weight
    return result


class Backend(object):
    name = 'freetype'

    def create_face(self, source, variations):
        return FreeTypeFace(source, variations)

    def find_fallback(self, code, selector, weight, italic, language, emoji):
        fc = _api('fontconfig')
        pattern = fc.FcPatternCreate()
        charset = fc.FcCharSetCreate()
        found = None
        try:
            fc.FcCharSetAddChar(charset, code)
            fc.FcPatternAddString(pattern, b'family', b'emoji' if emoji else b'sans-serif')
            fc.FcPatternAddCharSet(pattern, b'charset', charset)
            fc.FcPatternAddInteger(pattern, b'weight', fc.FcWeightFromOpenType(weight))
            fc.FcPatternAddInteger(pattern, b'slant', FC_SLANT_ITALIC if italic else FC_SLANT_ROMAN)
            if language:
                fc.FcPatternAddString(pattern, b'lang', language.encode('ascii', 'replace'))
            if emoji:
                fc.FcPatternAddBool(pattern, b'color', 1)
            fc.FcConfigSubstitute(None, pattern, FC_MATCH_PATTERN)
            fc.FcDefaultSubstitute(pattern)
            result = ctypes.c_int()
            fonts = fc.FcFontSort(None, pattern, 1, None, ctypes.byref(result))
            if fonts:
                try:
                    found = self._first_covering(fc, fonts.contents, code)
                finally:
                    fc.FcFontSetDestroy(fonts)
        finally:
            fc.FcCharSetDestroy(charset)
            fc.FcPatternDestroy(pattern)
        if found is None:
            return None
        from onegram.emulation.android_graphics_text_fonts import file_source
        try:
            return file_source(found[0], found[1])
        except (OSError, ValueError):
            return None

    def _first_covering(self, fc, fonts, code):
        for index in range(fonts.nfont):
            font = fonts.fonts[index]
            charset = ctypes.c_void_p()
            if fc.FcPatternGetCharSet(font, b'charset', 0, ctypes.byref(charset)) != 0 or not fc.FcCharSetHasChar(charset, code):
                continue
            path = ctypes.c_char_p()
            if fc.FcPatternGetString(font, b'file', 0, ctypes.byref(path)) != 0 or not path.value:
                continue
            face_index = ctypes.c_int()
            if fc.FcPatternGetInteger(font, b'index', 0, ctypes.byref(face_index)) != 0:
                face_index.value = 0
            return path.value.decode('utf-8', 'surrogateescape'), face_index.value & 0xffff
        return None

    def rasterize(self, run, matrix, clip):
        if run.is_color:
            return self._rasterize_color(run, matrix, clip)
        a, b, c, d, tx, ty = matrix
        parts = []
        for index in range(len(run.glyphs)):
            segments = run.glyph_outline(index)
            if not segments:
                continue
            x, y = run.positions[index]
            parts.extend(outline.contours(outline.map_segments(segments, a, b, c, d, a * x + c * y + tx, b * x + d * y + ty)))
        if not parts:
            return None
        box = outline.control_box(outline.rebuild(parts))
        region = _device_bounds(box, clip)
        if region is None:
            return None
        left, top, width, height = region
        coverage = _render_coverage(parts, left, top, width, height, run.antialias)
        return coverage, left, top, width, height, False

    def _rasterize_color(self, run, matrix, clip):
        a, b, c, d, tx, ty = matrix
        placements = []
        corners = []
        for index, glyph in enumerate(run.glyphs):
            bitmap = run.face_at(index).color_bitmap(glyph)
            if bitmap is None:
                continue
            pixels, width, height, bearing_x, bearing_y, ppem = bitmap
            scale_x = run.size_x / ppem
            scale_y = run.size_y / ppem
            x, y = run.positions[index]
            origin_x = x + bearing_x * scale_x - run.skew * bearing_y * scale_y
            origin_y = y - bearing_y * scale_y
            ox = a * origin_x + c * origin_y + tx
            oy = b * origin_x + d * origin_y + ty
            gx = (a * scale_x, b * scale_x)
            gy = (a * run.skew * scale_y + c * scale_y, b * run.skew * scale_y + d * scale_y)
            determinant = gx[0] * gy[1] - gx[1] * gy[0]
            if determinant == 0:
                continue
            placements.append((pixels, width, height, ox, oy, gx, gy, determinant))
            for u, v in ((0, 0), (width, 0), (0, height), (width, height)):
                corners.append((ox + gx[0] * u + gy[0] * v, oy + gx[1] * u + gy[1] * v))
        if not placements:
            return None
        box = (min(p[0] for p in corners), min(p[1] for p in corners), max(p[0] for p in corners), max(p[1] for p in corners))
        region = _device_bounds(box, clip)
        if region is None:
            return None
        left, top, width, height = region
        output = bytearray(width * height * 4)
        for pixels, source_width, source_height, ox, oy, gx, gy, determinant in placements:
            for row in range(height):
                py = top + row + 0.5 - oy
                for column in range(width):
                    px = left + column + 0.5 - ox
                    u = (px * gy[1] - py * gy[0]) / determinant
                    v = (py * gx[0] - px * gx[1]) / determinant
                    if u < -1 or v < -1 or u > source_width + 1 or v > source_height + 1:
                        continue
                    sample = _sample(pixels, source_width, source_height, u, v)
                    alpha = sample[3]
                    if alpha <= 0.0:
                        continue
                    base = (row * width + column) * 4
                    inverse = 1.0 - alpha / 255.0
                    for channel in range(4):
                        output[base + channel] = min(255, int(sample[channel] + output[base + channel] * inverse + 0.5))
        return output, left, top, width, height, True
