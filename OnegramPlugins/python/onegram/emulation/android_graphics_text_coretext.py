import ctypes
import math
import threading

from onegram.emulation import android_graphics_text_outline as outline
from onegram.emulation.android_graphics_text_sfnt import SfntFont, tag_value

COREFOUNDATION = '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation'
COREGRAPHICS = '/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics'
CORETEXT = '/System/Library/Frameworks/CoreText.framework/CoreText'
CGFloat = ctypes.c_double if ctypes.sizeof(ctypes.c_void_p) == 8 else ctypes.c_float
CFIndex = ctypes.c_long
CGGlyph = ctypes.c_uint16
UniChar = ctypes.c_uint16
K_CF_NUMBER_SINT32 = 3
K_CF_NUMBER_FLOAT64 = 6
K_CF_STRING_ENCODING_UTF8 = 0x08000100
K_CG_IMAGE_ALPHA_ONLY = 7
K_CG_IMAGE_ALPHA_PREMULTIPLIED_LAST = 1
K_CG_TEXT_FILL = 0
K_CG_TEXT_FILL_STROKE = 2
K_CT_FONT_DEFAULT_ORIENTATION = 0
K_CT_PARAGRAPH_STYLE_BASE_WRITING_DIRECTION = 13
K_CT_WRITING_DIRECTION_LTR = 0
K_CT_WRITING_DIRECTION_RTL = 1
K_CG_PATH_MOVE = 0
K_CG_PATH_LINE = 1
K_CG_PATH_QUAD = 2
K_CG_PATH_CURVE = 3
K_CG_PATH_CLOSE = 4
_AAT_FEATURES = {
    'liga': (1, 2, 3), 'dlig': (1, 4, 5), 'clig': (1, 18, 19), 'hlig': (1, 20, 21),
    'smcp': (37, 1, 0), 'c2sc': (38, 1, 0), 'onum': (21, 0, 1), 'lnum': (21, 1, 0), 'tnum': (6, 0, 1), 'pnum': (6, 1, 0),
    'frac': (11, 2, 0), 'sups': (10, 1, 0), 'subs': (10, 2, 0), 'zero': (14, 4, 5), 'swsh': (36, 2, 3), 'calt': (36, 0, 1), 'case': (33, 0, 1),
}
_lock = threading.RLock()
_state = {}


class CGPoint(ctypes.Structure):
    _fields_ = [('x', CGFloat), ('y', CGFloat)]


class CGSize(ctypes.Structure):
    _fields_ = [('width', CGFloat), ('height', CGFloat)]


class CGRect(ctypes.Structure):
    _fields_ = [('origin', CGPoint), ('size', CGSize)]


class CGAffineTransform(ctypes.Structure):
    _fields_ = [('a', CGFloat), ('b', CGFloat), ('c', CGFloat), ('d', CGFloat), ('tx', CGFloat), ('ty', CGFloat)]


class CFRange(ctypes.Structure):
    _fields_ = [('location', CFIndex), ('length', CFIndex)]


class CGPathElement(ctypes.Structure):
    _fields_ = [('type', ctypes.c_int32), ('points', ctypes.POINTER(CGPoint))]


class CTParagraphStyleSetting(ctypes.Structure):
    _fields_ = [('spec', ctypes.c_uint32), ('valueSize', ctypes.c_size_t), ('value', ctypes.c_void_p)]


_PATH_APPLIER = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.POINTER(CGPathElement))
_VOID = ctypes.c_void_p
_SIGNATURES = {
    COREFOUNDATION: {
        'CFRelease': (None, _VOID),
        'CFRetain': (_VOID, _VOID),
        'CFEqual': (ctypes.c_bool, _VOID, _VOID),
        'CFDataCreate': (_VOID, _VOID, ctypes.c_char_p, CFIndex),
        'CFDataGetLength': (CFIndex, _VOID),
        'CFDataGetBytePtr': (_VOID, _VOID),
        'CFStringCreateWithCharacters': (_VOID, _VOID, ctypes.POINTER(UniChar), CFIndex),
        'CFStringCreateWithCString': (_VOID, _VOID, ctypes.c_char_p, ctypes.c_uint32),
        'CFStringGetLength': (CFIndex, _VOID),
        'CFStringGetCharacters': (None, _VOID, CFRange, ctypes.POINTER(UniChar)),
        'CFNumberCreate': (_VOID, _VOID, CFIndex, _VOID),
        'CFArrayCreate': (_VOID, _VOID, ctypes.POINTER(_VOID), CFIndex, _VOID),
        'CFArrayGetCount': (CFIndex, _VOID),
        'CFArrayGetValueAtIndex': (_VOID, _VOID, CFIndex),
        'CFDictionaryCreate': (_VOID, _VOID, ctypes.POINTER(_VOID), ctypes.POINTER(_VOID), CFIndex, _VOID, _VOID),
        'CFDictionaryGetValue': (_VOID, _VOID, _VOID),
        'CFAttributedStringCreate': (_VOID, _VOID, _VOID, _VOID),
    },
    COREGRAPHICS: {
        'CGDataProviderCreateWithCFData': (_VOID, _VOID),
        'CGDataProviderRelease': (None, _VOID),
        'CGFontCreateWithDataProvider': (_VOID, _VOID),
        'CGFontRelease': (None, _VOID),
        'CGFontCopyVariationAxes': (_VOID, _VOID),
        'CGFontCreateCopyWithVariations': (_VOID, _VOID, _VOID),
        'CGColorSpaceCreateDeviceRGB': (_VOID,),
        'CGColorSpaceRelease': (None, _VOID),
        'CGBitmapContextCreate': (_VOID, _VOID, ctypes.c_size_t, ctypes.c_size_t, ctypes.c_size_t, ctypes.c_size_t, _VOID, ctypes.c_uint32),
        'CGContextRelease': (None, _VOID),
        'CGContextSaveGState': (None, _VOID),
        'CGContextRestoreGState': (None, _VOID),
        'CGContextConcatCTM': (None, _VOID, CGAffineTransform),
        'CGContextSetShouldAntialias': (None, _VOID, ctypes.c_bool),
        'CGContextSetGrayFillColor': (None, _VOID, CGFloat, CGFloat),
        'CGContextSetGrayStrokeColor': (None, _VOID, CGFloat, CGFloat),
        'CGContextSetFont': (None, _VOID, _VOID),
        'CGContextSetFontSize': (None, _VOID, CGFloat),
        'CGContextSetTextMatrix': (None, _VOID, CGAffineTransform),
        'CGContextSetTextDrawingMode': (None, _VOID, ctypes.c_int32),
        'CGContextSetLineWidth': (None, _VOID, CGFloat),
        'CGContextShowGlyphsAtPositions': (None, _VOID, ctypes.POINTER(CGGlyph), ctypes.POINTER(CGPoint), ctypes.c_size_t),
        'CGPathApply': (None, _VOID, _VOID, _PATH_APPLIER),
        'CGPathRelease': (None, _VOID),
    },
    CORETEXT: {
        'CTFontCreateWithGraphicsFont': (_VOID, _VOID, CGFloat, ctypes.POINTER(CGAffineTransform), _VOID),
        'CTFontCreateWithName': (_VOID, _VOID, CGFloat, ctypes.POINTER(CGAffineTransform)),
        'CTFontCreateForString': (_VOID, _VOID, _VOID, CFRange),
        'CTFontCopyGraphicsFont': (_VOID, _VOID, _VOID),
        'CTFontCopyTable': (_VOID, _VOID, ctypes.c_uint32, ctypes.c_uint32),
        'CTFontCopyPostScriptName': (_VOID, _VOID),
        'CTFontGetGlyphsForCharacters': (ctypes.c_bool, _VOID, ctypes.POINTER(UniChar), ctypes.POINTER(CGGlyph), CFIndex),
        'CTFontGetAdvancesForGlyphs': (ctypes.c_double, _VOID, ctypes.c_uint32, ctypes.POINTER(CGGlyph), ctypes.POINTER(CGSize), CFIndex),
        'CTFontGetBoundingRectsForGlyphs': (CGRect, _VOID, ctypes.c_uint32, ctypes.POINTER(CGGlyph), ctypes.POINTER(CGRect), CFIndex),
        'CTFontCreatePathForGlyph': (_VOID, _VOID, CGGlyph, ctypes.POINTER(CGAffineTransform)),
        'CTFontDrawGlyphs': (None, _VOID, ctypes.POINTER(CGGlyph), ctypes.POINTER(CGPoint), ctypes.c_size_t, _VOID),
        'CTFontDescriptorCreateWithAttributes': (_VOID, _VOID),
        'CTParagraphStyleCreate': (_VOID, ctypes.POINTER(CTParagraphStyleSetting), CFIndex),
        'CTLineCreateWithAttributedString': (_VOID, _VOID),
        'CTLineGetGlyphRuns': (_VOID, _VOID),
        'CTRunGetGlyphCount': (CFIndex, _VOID),
        'CTRunGetAttributes': (_VOID, _VOID),
        'CTRunGetGlyphs': (None, _VOID, CFRange, ctypes.POINTER(CGGlyph)),
        'CTRunGetPositions': (None, _VOID, CFRange, ctypes.POINTER(CGPoint)),
        'CTRunGetAdvances': (None, _VOID, CFRange, ctypes.POINTER(CGSize)),
        'CTRunGetStringIndices': (None, _VOID, CFRange, ctypes.POINTER(CFIndex)),
    },
}
_CONSTANTS = {
    COREFOUNDATION: ('kCFTypeDictionaryKeyCallBacks', 'kCFTypeDictionaryValueCallBacks', 'kCFTypeArrayCallBacks'),
    COREGRAPHICS: ('kCGFontVariationAxisName',),
    CORETEXT: ('kCTFontAttributeName', 'kCTLigatureAttributeName', 'kCTKernAttributeName', 'kCTParagraphStyleAttributeName',
               'kCTFontFeatureSettingsAttribute', 'kCTFontFeatureTypeIdentifierKey', 'kCTFontFeatureSelectorIdentifierKey'),
}
_ADDRESS_CONSTANTS = ('kCFTypeDictionaryKeyCallBacks', 'kCFTypeDictionaryValueCallBacks', 'kCFTypeArrayCallBacks')


class _Api(object):
    def __init__(self):
        for path, functions in _SIGNATURES.items():
            library = ctypes.CDLL(path)
            for name, signature in functions.items():
                function = getattr(library, name)
                function.restype = signature[0]
                function.argtypes = list(signature[1:])
                setattr(self, name, function)
            for name in _CONSTANTS.get(path, ()):
                if name in _ADDRESS_CONSTANTS:
                    setattr(self, name, ctypes.cast(getattr(library, name), _VOID).value)
                else:
                    setattr(self, name, _VOID.in_dll(library, name).value)


def _api():
    api = _state.get('api')
    if api is None:
        with _lock:
            api = _state.get('api')
            if api is None:
                api = _state.setdefault('api', _Api())
    return api


def _release(api, value):
    if value:
        api.CFRelease(value)


def _cf_string(api, text):
    units = text.encode('utf-16-le', 'surrogatepass')
    count = len(units) // 2
    buffer = (UniChar * max(count, 1)).from_buffer_copy(units.ljust(max(count, 1) * 2, b'\0'))
    return api.CFStringCreateWithCharacters(None, buffer, count)


def _postscript_name(api, font):
    value = api.CTFontCopyPostScriptName(font)
    if not value:
        return ''
    try:
        count = api.CFStringGetLength(value)
        buffer = (UniChar * max(count, 1))()
        api.CFStringGetCharacters(value, CFRange(0, count), buffer)
        return bytes(buffer)[:count * 2].decode('utf-16-le', 'surrogatepass')
    finally:
        api.CFRelease(value)


def _cf_number_int(api, value):
    number = ctypes.c_int32(value)
    return api.CFNumberCreate(None, K_CF_NUMBER_SINT32, ctypes.byref(number))


def _cf_number_float(api, value):
    number = ctypes.c_double(value)
    return api.CFNumberCreate(None, K_CF_NUMBER_FLOAT64, ctypes.byref(number))


def _cf_dictionary(api, pairs):
    keys = (_VOID * max(len(pairs), 1))(*[key for key, _value in pairs])
    values = (_VOID * max(len(pairs), 1))(*[value for _key, value in pairs])
    return api.CFDictionaryCreate(None, keys, values, len(pairs), api.kCFTypeDictionaryKeyCallBacks, api.kCFTypeDictionaryValueCallBacks)


def _cf_array(api, items):
    values = (_VOID * max(len(items), 1))(*items)
    return api.CFArrayCreate(None, values, len(items), api.kCFTypeArrayCallBacks)


def _table_reader(font):
    def reader(tag):
        api = _api()
        data = api.CTFontCopyTable(font, tag_value(tag), 0)
        if not data:
            return None
        try:
            length = api.CFDataGetLength(data)
            return ctypes.string_at(api.CFDataGetBytePtr(data), length)
        finally:
            api.CFRelease(data)
    return reader


def _graphics_font_from_data(api, data):
    payload = api.CFDataCreate(None, data, len(data))
    provider = api.CGDataProviderCreateWithCFData(payload)
    api.CFRelease(payload)
    font = api.CGFontCreateWithDataProvider(provider)
    api.CGDataProviderRelease(provider)
    if not font:
        raise ValueError('CoreGraphics rejected the font data')
    return font


def _apply_variations(api, graphics_font, sfnt, variations):
    axes = sfnt.axes
    if not axes:
        return None
    descriptions = api.CGFontCopyVariationAxes(graphics_font)
    if not descriptions:
        return None
    pairs = []
    try:
        for index in range(min(api.CFArrayGetCount(descriptions), len(axes))):
            axis = axes[index]
            value = min(max(variations.get(axis.tag, axis.default), axis.minimum), axis.maximum)
            name = api.CFDictionaryGetValue(api.CFArrayGetValueAtIndex(descriptions, index), api.kCGFontVariationAxisName)
            if name:
                pairs.append((name, _cf_number_float(api, value)))
        if not pairs:
            return None
        dictionary = _cf_dictionary(api, pairs)
        varied = api.CGFontCreateCopyWithVariations(graphics_font, dictionary)
        api.CFRelease(dictionary)
    finally:
        for _name, number in pairs:
            api.CFRelease(number)
        api.CFRelease(descriptions)
    return varied or None


class CoreTextFace(object):
    def __init__(self, source, variations, native_font=None):
        api = _api()
        self.source = source
        self.sfnt = source.sfnt
        self.upem = float(self.sfnt.upem)
        self.is_color = self.sfnt.has_table('CBDT') or self.sfnt.has_table('sbix')
        self.integer_ppem = bool(self.sfnt.head['flags'] & 8)
        self._api = api
        if native_font is not None:
            graphics_font = api.CTFontCopyGraphicsFont(native_font, None)
        else:
            graphics_font = _graphics_font_from_data(api, source.data)
        varied = _apply_variations(api, graphics_font, self.sfnt, variations)
        self._base_graphics_font = graphics_font if varied else None
        self._graphics_font = varied or graphics_font
        self._font = api.CTFontCreateWithGraphicsFont(self._graphics_font, self.upem, None, None)
        self._featured = {(): self._font}
        self._advances = {}
        self._outlines = {}
        self._lock = threading.RLock()

    def __del__(self):
        api = getattr(self, '_api', None)
        if api is None:
            return
        for font in getattr(self, '_featured', {}).values():
            api.CFRelease(font)
        self._featured = {}
        if getattr(self, '_graphics_font', None):
            api.CGFontRelease(self._graphics_font)
            self._graphics_font = None
        if getattr(self, '_base_graphics_font', None):
            api.CGFontRelease(self._base_graphics_font)
            self._base_graphics_font = None

    def _font_for(self, features):
        key = tuple((tag, value) for tag, value in features if tag in _AAT_FEATURES or (tag.startswith('ss') and tag[2:].isdigit()))
        font = self._featured.get(key)
        if font is not None:
            return font
        api = self._api
        settings = []
        owned = []
        for tag, value in key:
            if tag in _AAT_FEATURES:
                feature_type, on, off = _AAT_FEATURES[tag]
                selector = on if value else off
            else:
                feature_type = 35
                selector = 2 * int(tag[2:]) + (0 if value else 1)
            number_type = _cf_number_int(api, feature_type)
            number_selector = _cf_number_int(api, selector)
            owned.extend((number_type, number_selector))
            entry = _cf_dictionary(api, [(api.kCTFontFeatureTypeIdentifierKey, number_type), (api.kCTFontFeatureSelectorIdentifierKey, number_selector)])
            owned.append(entry)
            settings.append(entry)
        array = _cf_array(api, settings)
        attributes = _cf_dictionary(api, [(api.kCTFontFeatureSettingsAttribute, array)])
        descriptor = api.CTFontDescriptorCreateWithAttributes(attributes)
        font = api.CTFontCreateWithGraphicsFont(self._graphics_font, self.upem, None, descriptor)
        for value in owned + [array, attributes, descriptor]:
            api.CFRelease(value)
        with self._lock:
            self._featured[key] = font
        return font

    def shape(self, units, item_start, item_end, rtl, script, language, features):
        api = self._api
        text = units[item_start:item_end]
        if not text:
            return []
        string = _cf_string(api, text)
        font = self._font_for(features)
        disabled = {tag for tag, value in features if not value}
        direction = ctypes.c_uint8(K_CT_WRITING_DIRECTION_RTL if rtl else K_CT_WRITING_DIRECTION_LTR)
        setting = CTParagraphStyleSetting(K_CT_PARAGRAPH_STYLE_BASE_WRITING_DIRECTION, ctypes.sizeof(direction),
                                          ctypes.cast(ctypes.byref(direction), _VOID))
        paragraph = api.CTParagraphStyleCreate(ctypes.byref(setting), 1)
        pairs = [(api.kCTFontAttributeName, font), (api.kCTParagraphStyleAttributeName, paragraph)]
        owned = [paragraph]
        if 'liga' in disabled and 'clig' in disabled:
            ligatures = _cf_number_int(api, 0)
            owned.append(ligatures)
            pairs.append((api.kCTLigatureAttributeName, ligatures))
        if 'kern' in disabled:
            kerning = _cf_number_float(api, 0.0)
            owned.append(kerning)
            pairs.append((api.kCTKernAttributeName, kerning))
        attributes = _cf_dictionary(api, pairs)
        attributed = api.CFAttributedStringCreate(None, string, attributes)
        line = api.CTLineCreateWithAttributedString(attributed)
        result = []
        try:
            runs = api.CTLineGetGlyphRuns(line)
            for run_index in range(api.CFArrayGetCount(runs)):
                run = api.CFArrayGetValueAtIndex(runs, run_index)
                count = api.CTRunGetGlyphCount(run)
                if count <= 0:
                    continue
                run_font = api.CFDictionaryGetValue(api.CTRunGetAttributes(run), api.kCTFontAttributeName)
                face = self if not run_font or api.CFEqual(run_font, font) else _native_face(run_font)
                scale = self.upem
                glyphs = (CGGlyph * count)()
                positions = (CGPoint * count)()
                advances = (CGSize * count)()
                indices = (CFIndex * count)()
                whole = CFRange(0, 0)
                api.CTRunGetGlyphs(run, whole, glyphs)
                api.CTRunGetPositions(run, whole, positions)
                api.CTRunGetAdvances(run, whole, advances)
                api.CTRunGetStringIndices(run, whole, indices)
                pen = positions[0].x
                for index in range(count):
                    if glyphs[index] == 0xFFFF:
                        pen += advances[index].width
                        continue
                    result.append((face, glyphs[index], item_start + indices[index], advances[index].width / scale,
                                   (positions[index].x - pen) / scale, positions[index].y / scale))
                    pen += advances[index].width
        finally:
            for value in (line, attributed, attributes, string):
                _release(api, value)
            for value in owned:
                api.CFRelease(value)
        return result

    def advance(self, glyph):
        value = self._advances.get(glyph)
        if value is None:
            glyphs = (CGGlyph * 1)(glyph)
            size = (CGSize * 1)()
            with self._lock:
                self._api.CTFontGetAdvancesForGlyphs(self._font, K_CT_FONT_DEFAULT_ORIENTATION, glyphs, size, 1)
            value = size[0].width / self.upem
            self._advances[glyph] = value
        return value

    def hinted_advance(self, glyph, x26, y26, antialias):
        upem = int(self.upem)
        units = int(round(self.advance(glyph) * upem))
        if self.integer_ppem:
            x26 = (x26 + 32) & ~63
        scale = ((x26 << 16) + upem // 2) // upem
        product = units * scale
        scaled = (product + 0x8000) >> 16 if product >= 0 else -((-product + 0x8000) >> 16)
        return ((scaled + 32) & ~63) / 64.0

    def outline(self, glyph):
        cached = self._outlines.get(glyph)
        if cached is not None:
            return cached
        api = self._api
        segments = []
        scale = 1.0 / self.upem
        with self._lock:
            path = api.CTFontCreatePathForGlyph(self._font, glyph, None)
        if path:
            state = {'open': False}

            def apply(_info, element):
                kind = element.contents.type
                points = element.contents.points
                if kind == K_CG_PATH_MOVE:
                    if state['open']:
                        segments.append(('close',))
                    segments.append(('move', points[0].x * scale, points[0].y * scale))
                    state['open'] = True
                elif kind == K_CG_PATH_LINE:
                    segments.append(('line', points[0].x * scale, points[0].y * scale))
                elif kind == K_CG_PATH_QUAD:
                    segments.append(('quad', points[0].x * scale, points[0].y * scale, points[1].x * scale, points[1].y * scale))
                elif kind == K_CG_PATH_CURVE:
                    segments.append(('cubic', points[0].x * scale, points[0].y * scale, points[1].x * scale, points[1].y * scale,
                                     points[2].x * scale, points[2].y * scale))
                elif kind == K_CG_PATH_CLOSE and state['open']:
                    segments.append(('close',))
                    state['open'] = False
            api.CGPathApply(path, None, _PATH_APPLIER(apply))
            api.CGPathRelease(path)
            if state['open']:
                segments.append(('close',))
        self._outlines[glyph] = segments
        return segments

    def glyph_cbox(self, glyph, x26, y26, shear, strength, hinting, antialias):
        segments = self.outline(glyph)
        if not segments:
            return None
        return outline.control_box(outline.glyph_space(segments, x26 / 64.0, y26 / 64.0, shear, strength))

    def color_extents(self, glyph):
        glyphs = (CGGlyph * 1)(glyph)
        rects = (CGRect * 1)()
        with self._lock:
            self._api.CTFontGetBoundingRectsForGlyphs(self._font, K_CT_FONT_DEFAULT_ORIENTATION, glyphs, rects, 1)
        rect = rects[0]
        return (rect.origin.x / self.upem, (rect.origin.y + rect.size.height) / self.upem, rect.size.width / self.upem,
                -rect.size.height / self.upem)

    def bounding_box(self, glyphs):
        count = len(glyphs)
        array = (CGGlyph * count)(*glyphs)
        rects = (CGRect * count)()
        with self._lock:
            self._api.CTFontGetBoundingRectsForGlyphs(self._font, K_CT_FONT_DEFAULT_ORIENTATION, array, rects, count)
        return [(rect.origin.x / self.upem, rect.origin.y / self.upem, (rect.origin.x + rect.size.width) / self.upem,
                 (rect.origin.y + rect.size.height) / self.upem) for rect in rects]


def _native_face(font):
    api = _api()
    name = _postscript_name(api, font)
    key = ('native-face', name)
    face = _state.get(key)
    if face is None:
        source = _native_source(font, name)
        face = source.face({})
        with _lock:
            face = _state.setdefault(key, face)
    return face


def _native_source(font, name):
    from onegram.emulation.android_graphics_text_fonts import FontSource
    key = ('native-source', name)
    source = _state.get(key)
    if source is None:
        api = _api()
        api.CFRetain(font)
        source = FontSource(0, None, sfnt=SfntFont(_table_reader(font)), native=font)
        with _lock:
            source = _state.setdefault(key, source)
    return source


def _transform(a, b, c, d, tx, ty):
    return CGAffineTransform(a, b, c, d, tx, ty)


class Backend(object):
    name = 'coretext'

    def create_face(self, source, variations):
        return CoreTextFace(source, variations, source.native)

    def _base_font(self):
        font = _state.get('base-font')
        if font is None:
            api = _api()
            name = api.CFStringCreateWithCString(None, b'Helvetica', K_CF_STRING_ENCODING_UTF8)
            font = api.CTFontCreateWithName(name, 64.0, None)
            api.CFRelease(name)
            with _lock:
                font = _state.setdefault('base-font', font)
        return font

    def _covering(self, api, font, text):
        units = text.encode('utf-16-le', 'surrogatepass')
        count = len(units) // 2
        characters = (UniChar * count).from_buffer_copy(units)
        glyphs = (CGGlyph * count)()
        return api.CTFontGetGlyphsForCharacters(font, characters, glyphs, count) and glyphs[0] != 0

    def find_fallback(self, code, selector, weight, italic, language, emoji):
        api = _api()
        text = chr(code)
        if emoji:
            name = api.CFStringCreateWithCString(None, b'AppleColorEmoji', K_CF_STRING_ENCODING_UTF8)
            font = api.CTFontCreateWithName(name, 64.0, None)
            api.CFRelease(name)
            if font:
                try:
                    if self._covering(api, font, text):
                        return _native_source(font, 'AppleColorEmoji')
                finally:
                    api.CFRelease(font)
        string = _cf_string(api, text)
        units = len(text.encode('utf-16-le', 'surrogatepass')) // 2
        font = api.CTFontCreateForString(self._base_font(), string, CFRange(0, units))
        api.CFRelease(string)
        if not font:
            return None
        try:
            if not self._covering(api, font, text):
                return None
            return _native_source(font, _postscript_name(api, font))
        finally:
            api.CFRelease(font)

    def rasterize(self, run, matrix, clip):
        face = run.face
        api = _api()
        a, b, c, d, tx, ty = matrix
        boxes = face.bounding_box(list(run.glyphs))
        corners = []
        margin = run.strength + 1.0
        for (x, y), (x_min, y_min, x_max, y_max) in zip(run.positions, boxes):
            if x_max <= x_min or y_max <= y_min:
                continue
            for u, v in ((x_min, y_min), (x_max, y_min), (x_min, y_max), (x_max, y_max)):
                px = x + u * run.size_x - run.skew * v * run.size_y
                py = y - v * run.size_y
                corners.append((a * px + c * py + tx, b * px + d * py + ty))
        if not corners:
            return None
        left = max(int(math.floor(min(point[0] for point in corners) - margin)), clip[0])
        top = max(int(math.floor(min(point[1] for point in corners) - margin)), clip[1])
        right = min(int(math.ceil(max(point[0] for point in corners) + margin)), clip[2])
        bottom = min(int(math.ceil(max(point[1] for point in corners) + margin)), clip[3])
        if right <= left or bottom <= top:
            return None
        width, height = right - left, bottom - top
        channels = 4 if run.is_color else 1
        pixels = (ctypes.c_ubyte * (width * height * channels))()
        if run.is_color:
            space = api.CGColorSpaceCreateDeviceRGB()
            context = api.CGBitmapContextCreate(pixels, width, height, 8, width * 4, space, K_CG_IMAGE_ALPHA_PREMULTIPLIED_LAST)
            api.CGColorSpaceRelease(space)
        else:
            context = api.CGBitmapContextCreate(pixels, width, height, 8, width, None, K_CG_IMAGE_ALPHA_ONLY)
        if not context:
            return None
        try:
            self._draw(api, context, run, face, matrix, left, top, height)
        finally:
            api.CGContextRelease(context)
        return bytearray(pixels), left, top, width, height, run.is_color

    def _draw(self, api, context, run, face, matrix, left, top, height):
        a, b, c, d, tx, ty = matrix
        api.CGContextSetShouldAntialias(context, bool(run.antialias))
        api.CGContextSetGrayFillColor(context, 1.0, 1.0)
        api.CGContextSetGrayStrokeColor(context, 1.0, 1.0)
        api.CGContextConcatCTM(context, _transform(1.0, 0.0, 0.0, -1.0, -float(left), float(top + height)))
        api.CGContextConcatCTM(context, _transform(a, b, c, d, tx, ty))
        api.CGContextSetFont(context, face._graphics_font)
        api.CGContextSetFontSize(context, face.upem)
        api.CGContextSetTextMatrix(context, _transform(1.0, 0.0, 0.0, 1.0, 0.0, 0.0))
        ratio_x = run.size_x / face.upem
        ratio_y = run.size_y / face.upem
        if run.strength:
            api.CGContextSetTextDrawingMode(context, K_CG_TEXT_FILL_STROKE)
            api.CGContextSetLineWidth(context, run.strength / ratio_y)
        else:
            api.CGContextSetTextDrawingMode(context, K_CG_TEXT_FILL)
        glyph = (CGGlyph * 1)()
        origin = (CGPoint * 1)()
        for index, (x, y) in enumerate(run.positions):
            glyph[0] = run.glyphs[index]
            api.CGContextSaveGState(context)
            api.CGContextConcatCTM(context, _transform(1.0, 0.0, 0.0, 1.0, x + run.strength / 2.0, y - run.strength / 2.0))
            api.CGContextConcatCTM(context, _transform(ratio_x, 0.0, -run.skew * ratio_y, -ratio_y, 0.0, 0.0))
            if run.is_color:
                api.CTFontDrawGlyphs(face._font, glyph, origin, 1, context)
            else:
                api.CGContextShowGlyphsAtPositions(context, glyph, origin, 1)
            api.CGContextRestoreGState(context)
