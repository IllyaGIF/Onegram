import itertools
import re
import threading

from onegram import host, jcollections, jvm, package_resources
from onegram.emulation import android_graphics_text_props as props
from onegram.emulation.android_graphics_text_sfnt import SfntFont, font_count, tag_value
from onegram.emulation.java_lang_core import Float, Float32, float32, float_string
from onegram.jvm import JavaObject, java_class

SYSTEM_FONT_DIR = '/system/fonts/'
_lock = threading.RLock()
_state = {}
_ids = itertools.count(1)
_TAG_PATTERN = re.compile('[ -~]{4}')
_WEIGHTS = (100, 200, 300, 400, 500, 600, 700, 800, 900)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _io_exception(message, cause=None):
    cls = jvm.require_class('java.io.IOException')._python_class
    return cls(message, cause) if cause is not None else cls(message)


def _roboto(width):
    fonts = [('Roboto-Regular.ttf', weight, False, (('ital', 0.0), ('wdth', width), ('wght', float(weight)))) for weight in _WEIGHTS]
    fonts += [('Roboto-Italic.ttf', weight, True, (('ital', 1.0), ('wdth', width), ('wght', float(weight)))) for weight in _WEIGHTS]
    return tuple(fonts)


SYSTEM_FAMILIES = (
    ('sans-serif', _roboto(100.0)),
    ('sans-serif-condensed', _roboto(75.0)),
    ('serif', (('NotoSerif-Regular.ttf', 400, False, ()), ('NotoSerif-Bold.ttf', 700, False, ()), ('NotoSerif-Italic.ttf', 400, True, ()),
               ('NotoSerif-BoldItalic.ttf', 700, True, ()))),
    ('monospace', (('DroidSansMono.ttf', 400, False, ()),)),
    ('serif-monospace', (('CutiveMono.ttf', 400, False, ()),)),
    ('casual', (('ComingSoon.ttf', 400, False, ()),)),
    ('cursive', (('DancingScript-Regular.ttf', 400, False, (('wght', 400.0),)), ('DancingScript-Regular.ttf', 700, False, (('wght', 700.0),)))),
    ('sans-serif-smallcaps', (('CarroisGothicSC-Regular.ttf', 400, False, ()),)),
)
SYSTEM_ALIASES = (
    ('sans-serif-thin', 'sans-serif', 100),
    ('sans-serif-light', 'sans-serif', 300),
    ('sans-serif-medium', 'sans-serif', 500),
    ('sans-serif-black', 'sans-serif', 900),
    ('arial', 'sans-serif', 400),
    ('helvetica', 'sans-serif', 400),
    ('tahoma', 'sans-serif', 400),
    ('verdana', 'sans-serif', 400),
    ('sans-serif-condensed-light', 'sans-serif-condensed', 300),
    ('sans-serif-condensed-medium', 'sans-serif-condensed', 500),
    ('serif-bold', 'serif', 700),
    ('times', 'serif', 400),
    ('times new roman', 'serif', 400),
    ('palatino', 'serif', 400),
    ('georgia', 'serif', 400),
    ('baskerville', 'serif', 400),
    ('goudy', 'serif', 400),
    ('fantasy', 'serif', 400),
    ('ITC Stone Serif', 'serif', 400),
    ('sans-serif-monospace', 'monospace', 400),
    ('monaco', 'monospace', 400),
    ('courier', 'serif-monospace', 400),
    ('courier new', 'serif-monospace', 400),
)


def backend():
    cached = _state.get('backend')
    if cached is None:
        with _lock:
            cached = _state.get('backend')
            if cached is None:
                if host.DARWIN:
                    from onegram.emulation import android_graphics_text_coretext as module
                else:
                    from onegram.emulation import android_graphics_text_freetype as module
                cached = module.Backend()
                _state['backend'] = cached
    return cached


def _resource_root():
    return package_resources.root('onegram.emulation').joinpath('res').joinpath('fonts')


def _resource(parts):
    node = _resource_root()
    for part in parts:
        node = node.joinpath(part)
    return node


def asset_font_path(name):
    if name is None:
        return None
    parts = str(name).split('/')
    if not parts or any(part in ('', '.', '..') for part in parts):
        return None
    node = _resource(['assets'] + parts)
    return node if node.is_file() else None


def asset_font_bytes(name):
    node = asset_font_path(name)
    return node.read_bytes() if node is not None else None


class FontSource(object):
    def __init__(self, index, path=None, data=None, loader=None, sfnt=None, native=None):
        self.index = index
        self.path = path
        self.native = native
        self.source_id = next(_ids)
        self._data = data
        self._loader = loader
        self._sfnt = sfnt
        self._faces = {}
        self._lock = threading.Lock()

    @staticmethod
    def from_data(data, index, path=None):
        data = bytes(data)
        if not 0 <= index < max(font_count(data), 1):
            raise ValueError('ttc index out of range')
        return FontSource(index, path, data, sfnt=SfntFont.from_data(data, index))

    @property
    def data(self):
        if self._data is None and self._loader is not None:
            with self._lock:
                if self._data is None:
                    self._data = self._loader()
        return self._data

    @property
    def sfnt(self):
        if self._sfnt is None:
            parsed = SfntFont.from_data(self.data, self.index)
            with self._lock:
                if self._sfnt is None:
                    self._sfnt = parsed
        return self._sfnt

    def face(self, variations):
        key = tuple(sorted(variations.items()))
        face = self._faces.get(key)
        if face is None:
            created = backend().create_face(self, dict(key))
            with self._lock:
                face = self._faces.setdefault(key, created)
        return face


def bundled_source(name):
    key = 'bundled:' + name
    source = _state.get(key)
    if source is None:
        with _lock:
            source = _state.get(key)
            if source is None:
                node = _resource([name])
                source = FontSource(0, SYSTEM_FONT_DIR + name, loader=node.read_bytes)
                _state[key] = source
    return source


def asset_source(name):
    key = 'asset:' + name
    source = _state.get(key)
    if source is None:
        data = asset_font_bytes(name)
        if data is None:
            return None
        with _lock:
            source = _state.setdefault(key, FontSource.from_data(data, 0))
    return source


def file_source(path, index):
    key = ('file', path, index)
    source = _state.get(key)
    if source is None:
        with open(path, 'rb') as handle:
            data = handle.read()
        with _lock:
            source = _state.setdefault(key, FontSource.from_data(data, index, path))
    return source


class NativeFont(object):
    def __init__(self, source, axes, weight, italic, locale_tags='', file_path=None):
        self.source = source
        self.axes = tuple(axes)
        self.weight = max(1, min(1000, int(weight)))
        self.italic = bool(italic)
        self.locale_tags = locale_tags or ''
        self.file_path = file_path
        self.identity = next(_ids)
        variations = {}
        for tag, value in self.axes:
            variations[tag] = float(value)
        self.variations = variations

    @property
    def sfnt(self):
        return self.source.sfnt

    @property
    def coordinates(self):
        return self.source.sfnt.normalized_coordinates(self.variations)

    @property
    def face(self):
        return self.source.face(self.variations)

    @property
    def is_color(self):
        sfnt = self.source.sfnt
        return sfnt.has_table('CBDT') or sfnt.has_table('sbix')

    def has_glyph(self, code):
        return code in self.source.sfnt.cmap()

    def supported_axes(self):
        return self.source.sfnt.supported_axes()

    def with_variation(self, variations):
        merged = dict(self.variations)
        merged.update(variations)
        clone = NativeFont(self.source, tuple(variations.items()), self.weight, self.italic, self.locale_tags, self.file_path)
        clone.variations = merged
        return clone

    def match_score(self, weight, italic):
        if self.weight == weight and self.italic == italic:
            return 0
        return abs(self.weight // 100 - weight // 100) + (2 if self.italic != italic else 0)


class FakedFont(object):
    __slots__ = ('font', 'fake_bold', 'fake_italic')

    def __init__(self, font, fake_bold, fake_italic):
        self.font = font
        self.fake_bold = fake_bold
        self.fake_italic = fake_italic

    def __eq__(self, other):
        return isinstance(other, FakedFont) and other.font is self.font and other.fake_bold == self.fake_bold and other.fake_italic == self.fake_italic

    def __hash__(self):
        return hash((id(self.font), self.fake_bold, self.fake_italic))


class NativeFamily(object):
    def __init__(self, fonts, locale_tags='', variant=0, custom_fallback=False):
        self.fonts = tuple(fonts)
        self.locale_tags = locale_tags or ''
        self.variant = int(variant)
        self.custom_fallback = bool(custom_fallback)
        self.identity = next(_ids)
        self._coverage_font = self.closest_match(400, False).font
        self._supported_axes = None

    @property
    def supported_axes(self):
        if self._supported_axes is None:
            axes = set()
            for font in self.fonts:
                axes.update(font.supported_axes())
            self._supported_axes = frozenset(axes)
        return self._supported_axes

    @property
    def coverage(self):
        return self._coverage_font.source.sfnt.cmap()

    def covers(self, code):
        return code in self._coverage_font.source.sfnt.cmap()

    @property
    def is_color_emoji(self):
        return 'Zsye' in self.locale_tags

    def has_variation_glyph(self, code, selector):
        return self._coverage_font.source.sfnt.has_variation_glyph(code, selector)

    def has_variation_table(self):
        return bool(self._coverage_font.source.sfnt.variation_sequences())

    def closest_match(self, weight, italic):
        best = self.fonts[0]
        best_score = best.match_score(weight, italic)
        for font in self.fonts[1:]:
            score = font.match_score(weight, italic)
            if score < best_score:
                best, best_score = font, score
        fake_bold = weight >= 600 and weight - best.weight >= 200
        fake_italic = italic and not best.italic
        return FakedFont(best, fake_bold, fake_italic)

    def with_variation(self, variations):
        if not variations or not self.supported_axes:
            return None
        if not any(tag_value(tag) in self.supported_axes for tag in variations):
            return None
        fonts = []
        for font in self.fonts:
            supported = font.supported_axes()
            if any(tag_value(tag) in supported for tag in variations):
                fonts.append(font.with_variation(variations))
            else:
                fonts.append(font)
        return NativeFamily(fonts, self.locale_tags, self.variant, self.custom_fallback)


def system_fallback_family(source):
    key = ('fallback-family', source.source_id)
    family = _state.get(key)
    if family is None:
        weight, italic = source.sfnt.analyze_style()
        tags = 'und-Zsye' if source.sfnt.has_table('CBDT') or source.sfnt.has_table('sbix') else ''
        family = NativeFamily([NativeFont(source, (), weight, italic, '', source.path)], tags)
        with _lock:
            family = _state.setdefault(key, family)
    return family


class FontCollection(object):
    def __init__(self, families, system_fallback):
        self.families = tuple(families)
        self.system_fallback = bool(system_fallback)
        self.identity = next(_ids)
        self._supported_axes = None
        self._variations = {}
        self._fallbacks = {}
        self._lock = threading.Lock()

    @property
    def supported_axes(self):
        if self._supported_axes is None:
            axes = set()
            for family in self.families:
                axes.update(family.supported_axes)
            self._supported_axes = frozenset(axes)
        return self._supported_axes

    def with_families(self, families):
        return FontCollection(tuple(families) + self.families, self.system_fallback)

    def with_variation(self, variations):
        if not variations or not self.supported_axes:
            return None
        if not any(tag_value(tag) in self.supported_axes for tag in variations):
            return None
        key = tuple(variations.items())
        cached = self._variations.get(key)
        if cached is None:
            families = []
            for family in self.families:
                varied = family.with_variation(variations)
                families.append(varied if varied is not None else family)
            cached = FontCollection(families, self.system_fallback)
            with self._lock:
                cached = self._variations.setdefault(key, cached)
        return cached

    def base_font_faked(self, weight, italic):
        return self.families[0].closest_match(weight, italic)

    def has_variation_selector(self, code, selector):
        if any(family.has_variation_glyph(code, selector) for family in self.families):
            return True
        if self.system_fallback:
            family = self._system_family(code, selector, '', 400, False)
            return family is not None and family.has_variation_glyph(code, selector)
        return False

    def _coverage_score(self, code, selector, family, color_request):
        has_vs = selector != 0 and family.has_variation_glyph(code, selector)
        if not has_vs and not family.covers(code):
            return 0
        if (selector == 0 or has_vs) and (family is self.families[0] or family.custom_fallback):
            return None
        if selector != 0 and has_vs:
            return 3
        return 2 if color_request == family.is_color_emoji else 1

    def _color_request(self, code, selector):
        if selector == 0xFE0F:
            return True
        if selector == 0xFE0E:
            return False
        return props.is_emoji_presentation(code)

    def family_for_char(self, code, selector, language, weight, italic):
        color_request = self._color_request(code, selector)
        best = None
        best_score = 0
        for family in self.families:
            coverage = self._coverage_score(code, selector, family, color_request)
            if coverage is None:
                return family
            if coverage == 0:
                continue
            score = coverage << 29 | 1
            if score > best_score:
                best, best_score = family, score
        if self.system_fallback:
            family = self._system_family(code, selector, language, weight, italic)
            if family is not None:
                score = self._coverage_score(code, selector, family, color_request) << 29 | 1
                if score > best_score:
                    best, best_score = family, score
        if best is None:
            decomposed = props.raw_decomposition_first(code)
            if decomposed is not None and decomposed != code:
                return self.family_for_char(decomposed, selector, language, weight, italic)
            return self.families[0]
        return best

    def _system_family(self, code, selector, language, weight, italic):
        emoji = self._color_request(code, selector)
        key = (code, emoji, language, weight >= 600, italic)
        if key in self._fallbacks:
            return self._fallbacks[key]
        source = backend().find_fallback(code, selector, weight, italic, language, emoji)
        family = system_fallback_family(source) if source is not None else None
        if family is not None and not (family.covers(code) or (selector and family.has_variation_glyph(code, selector))):
            family = None
        with self._lock:
            self._fallbacks[key] = family
        return family

    def itemize(self, units, weight, italic, language):
        length = len(units)
        runs = []
        if length == 0:
            return runs
        last_family = None
        run = None
        position = 0
        next_code, read = _decode(units, 0)
        previous = 0
        while True:
            code = next_code
            start = position
            position = read
            if read < length:
                next_code, read = _decode(units, read)
                at_end = False
            else:
                at_end = True
                next_code = -1
            continue_run = False
            if props.does_not_need_font_support(code):
                continue_run = True
            elif last_family is not None and (props.is_sticky(code) or props.is_combining(code)):
                continue_run = last_family.covers(code)
            if not continue_run:
                selector = next_code if next_code >= 0 and props.is_variation_selector(next_code) else 0
                family = self.family_for_char(code, selector, language, weight, italic)
                if start == 0 or family is not last_family:
                    run_start = start
                    if (start != 0 and (props.is_combining(code) or (props.is_emoji_modifier(code) and props.is_emoji_base(previous)))
                            and family.covers(previous)):
                        width = 2 if previous > 0xFFFF else 1
                        if run is not None:
                            run[2] -= width
                            if run[1] == run[2]:
                                runs.pop()
                        run_start -= width
                    if last_family is None:
                        run_start = 0
                    run = [family, run_start, 0]
                    runs.append(run)
                    last_family = family
            previous = code
            if run is not None:
                run[2] = position
            if at_end:
                break
        if last_family is None:
            runs.append([self.families[0], 0, length])
        return [(family.closest_match(weight, italic), start, end) for family, start, end in runs]


def _decode(units, offset):
    unit = ord(units[offset])
    if 0xD800 <= unit <= 0xDBFF and offset + 1 < len(units):
        trail = ord(units[offset + 1])
        if 0xDC00 <= trail <= 0xDFFF:
            return 0x10000 + ((unit - 0xD800) << 10) + (trail - 0xDC00), offset + 2
    if 0xD800 <= unit <= 0xDFFF:
        return 0xFFFD, offset + 1
    return unit, offset + 1


def system_font_config():
    cached = _state.get('system-config')
    if cached is None:
        with _lock:
            cached = _state.get('system-config')
            if cached is None:
                families = {}
                fonts = []
                for name, entries in SYSTEM_FAMILIES:
                    members = []
                    for file_name, weight, italic, axes in entries:
                        font = NativeFont(bundled_source(file_name), tuple((tag, float32(value)) for tag, value in axes), weight, italic, '',
                                          SYSTEM_FONT_DIR + file_name)
                        members.append(font)
                        fonts.append(font)
                    families[name] = NativeFamily(members)
                cached = (families, tuple(fonts))
                _state['system-config'] = cached
    return cached


@java_class('android.graphics.fonts.FontStyle')
class FontStyle(JavaObject):
    FONT_WEIGHT_UNSPECIFIED = -1
    FONT_WEIGHT_MIN = 1
    FONT_WEIGHT_THIN = 100
    FONT_WEIGHT_EXTRA_LIGHT = 200
    FONT_WEIGHT_LIGHT = 300
    FONT_WEIGHT_NORMAL = 400
    FONT_WEIGHT_MEDIUM = 500
    FONT_WEIGHT_SEMI_BOLD = 600
    FONT_WEIGHT_BOLD = 700
    FONT_WEIGHT_EXTRA_BOLD = 800
    FONT_WEIGHT_BLACK = 900
    FONT_WEIGHT_MAX = 1000
    FONT_SLANT_UPRIGHT = 0
    FONT_SLANT_ITALIC = 1

    def __init__(self, *arguments):
        if not arguments:
            self.mWeight = FontStyle.FONT_WEIGHT_NORMAL
            self.mSlant = FontStyle.FONT_SLANT_UPRIGHT
            return
        weight, slant = int(arguments[0]), int(arguments[1])
        if not FontStyle.FONT_WEIGHT_MIN <= weight <= FontStyle.FONT_WEIGHT_MAX:
            raise _exc('java.lang.IllegalArgumentException', 'weight value must be [1, 1000]')
        if slant not in (FontStyle.FONT_SLANT_UPRIGHT, FontStyle.FONT_SLANT_ITALIC):
            raise _exc('java.lang.IllegalArgumentException', 'slant value must be FONT_SLANT_UPRIGHT or FONT_SLANT_UPRIGHT')
        self.mWeight = weight
        self.mSlant = slant

    def getWeight(self):
        return self.mWeight

    def getSlant(self):
        return self.mSlant

    def getMatchScore(self, other):
        return abs(self.getWeight() - other.getWeight()) // 100 + (0 if self.getSlant() == other.getSlant() else 2)

    def equals(self, other):
        if other is self:
            return True
        return isinstance(other, FontStyle) and other.mWeight == self.mWeight and other.mSlant == self.mSlant

    def hashCode(self):
        return jcollections._int32((31 + self.mWeight) * 31 + self.mSlant)

    def toString(self):
        return 'FontStyle { weight=%d, slant=%d}' % (self.mWeight, self.mSlant)


@java_class('android.graphics.fonts.FontVariationAxis')
class FontVariationAxis(JavaObject):
    def __init__(self, tag_string, style_value):
        if not FontVariationAxis._is_valid_tag(tag_string):
            raise _exc('java.lang.IllegalArgumentException', 'Illegal tag pattern: %s' % jcollections.jstr(tag_string))
        self.mTag = FontVariationAxis.makeTag(tag_string)
        self.mTagString = tag_string
        self.mStyleValue = Float32(float32(style_value))

    @staticmethod
    def _is_valid_tag(tag_string):
        return isinstance(tag_string, str) and _TAG_PATTERN.fullmatch(tag_string) is not None

    def getOpenTypeTagValue(self):
        return self.mTag

    def getTag(self):
        return self.mTagString

    def getStyleValue(self):
        return self.mStyleValue

    def toString(self):
        return "'" + self.mTagString + "' " + float_string(self.mStyleValue)

    @staticmethod
    def makeTag(tag_string):
        return jcollections._int32((ord(tag_string[0]) << 24) | (ord(tag_string[1]) << 16) | (ord(tag_string[2]) << 8) | ord(tag_string[3]))

    @staticmethod
    def fromFontVariationSettings(settings):
        if settings is None or settings == '':
            return None
        axes = []
        length = len(settings)
        index = 0
        while index < length:
            character = settings[index]
            if _is_java_whitespace(character):
                index += 1
                continue
            if character not in ("'", '"') or length < index + 6 or settings[index + 5] != character:
                raise _exc('java.lang.IllegalArgumentException', 'Tag should be wrapped with double or single quote: ' + settings)
            tag = settings[index + 1:index + 5]
            index += 6
            end = settings.find(',', index)
            if end == -1:
                end = length
            try:
                value = Float.parseFloat(settings[index:end])
            except jvm.require_class('java.lang.NumberFormatException')._python_class as error:
                raise _exc('java.lang.IllegalArgumentException', 'Failed to parse float string: ' + jcollections.jstr(error.getMessage()))
            axes.append(FontVariationAxis(tag, value))
            index = end + 1
        if not axes:
            return None
        return jvm.array_type('android.graphics.fonts.FontVariationAxis')(axes)

    @staticmethod
    def toFontVariationSettings(axes):
        if axes is None:
            return ''
        return ','.join(axis.toString() for axis in axes)

    def equals(self, other):
        if other is self:
            return True
        return isinstance(other, FontVariationAxis) and other.mTag == self.mTag and float(other.mStyleValue) == float(self.mStyleValue)

    def hashCode(self):
        return jcollections._int32((31 + self.mTag) * 31 + Float.floatToIntBits(self.mStyleValue))


def _is_java_whitespace(character):
    code = ord(character)
    if code in (0x00A0, 0x2007, 0x202F):
        return False
    return 0x09 <= code <= 0x0D or 0x1C <= code <= 0x1F or character.isspace()


def axes_dict(axes):
    if axes is None:
        return ()
    return tuple((axis.getTag(), float(axis.getStyleValue())) for axis in axes)


def parse_variation_settings(settings):
    axes = FontVariationAxis.fromFontVariationSettings(settings)
    return axes_dict(axes)


def _direct_buffer(data):
    from onegram.emulation.java_nio import ByteBuffer, ByteOrder, _ByteStore
    return ByteBuffer(_ByteStore(bytearray(data)), 0, len(data), 0, len(data), True, ByteOrder.BIG_ENDIAN, True)


def _buffer_bytes(buffer):
    return buffer._read(0, buffer.capacity())


@java_class('android.graphics.fonts.Font$Builder')
class FontBuilder(JavaObject):
    def __init__(self, *arguments):
        from onegram.emulation.java_io import File, FileDescriptor
        from onegram.emulation.java_nio import ByteBuffer
        self.mBuffer = None
        self.mFile = None
        self.mFont = None
        self.mLocaleList = ''
        self.mWeight = -1
        self.mItalic = -1
        self.mTtcIndex = 0
        self.mAxes = None
        self.mException = None
        self._data = None
        first = arguments[0] if arguments else None
        if isinstance(first, ByteBuffer) or (first is None and len(arguments) in (1, 3)):
            if first is None:
                raise _exc('java.lang.NullPointerException', 'buffer can not be null')
            if not first.isDirect():
                raise _exc('java.lang.IllegalArgumentException', 'Only direct buffer can be used as the source of font data.')
            self.mBuffer = first
            if len(arguments) == 3:
                self.mFile = arguments[1]
                self.mLocaleList = arguments[2]
            return
        if isinstance(first, Font):
            self.mFont = first
            self.mBuffer = first.getBuffer()
            self.mWeight = first.getStyle().getWeight()
            self.mItalic = first.getStyle().getSlant()
            self.mAxes = first.getAxes()
            self.mFile = first.getFile()
            self.mTtcIndex = first.getTtcIndex()
            return
        if isinstance(first, File) or isinstance(first, FileDescriptor):
            if isinstance(first, File):
                self.mFile = first
            self._map(first)
            if len(arguments) == 2:
                self.mLocaleList = arguments[1]
            return
        manager, path = arguments[0], arguments[1]
        is_asset = bool(arguments[2]) if len(arguments) > 2 else True
        cookie = int(arguments[3]) if len(arguments) > 3 else 0
        try:
            self.mBuffer = FontBuilder.createBuffer(manager, path, is_asset, cookie)
        except jvm.require_class('java.io.IOException')._python_class as error:
            self.mException = error

    def _map(self, target):
        from onegram.emulation.java_io import FileInputStream
        from onegram.emulation.java_nio_file import MapMode
        try:
            stream = FileInputStream(target)
            try:
                channel = stream.getChannel()
                self.mBuffer = channel.map(MapMode.READ_ONLY, 0, channel.size())
            finally:
                stream.close()
        except jvm.require_class('java.io.IOException')._python_class as error:
            self.mException = error

    @staticmethod
    def createBuffer(manager, path, is_asset, cookie):
        if manager is None:
            raise _exc('java.lang.NullPointerException', 'assetManager can not be null')
        if path is None:
            raise _exc('java.lang.NullPointerException', 'path can not be null')
        data = asset_font_bytes(path) if is_asset else None
        if data is None:
            from onegram.emulation.java_io import read_bytes
            stream = manager.open(path, 3)
            try:
                content = stream.readAllBytes()
            finally:
                stream.close()
            data = read_bytes(content, 0, len(content))
        return _direct_buffer(data)

    def setWeight(self, weight):
        weight = int(weight)
        if not FontStyle.FONT_WEIGHT_MIN <= weight <= FontStyle.FONT_WEIGHT_MAX:
            raise _exc('java.lang.IllegalArgumentException')
        self.mWeight = weight
        return self

    def setSlant(self, slant):
        self.mItalic = 0 if int(slant) == FontStyle.FONT_SLANT_UPRIGHT else 1
        return self

    def setTtcIndex(self, index):
        self.mTtcIndex = int(index)
        return self

    def setFontVariationSettings(self, settings):
        if settings is None or isinstance(settings, str):
            self.mAxes = FontVariationAxis.fromFontVariationSettings(settings)
        else:
            self.mAxes = jvm.array_type('android.graphics.fonts.FontVariationAxis')(list(settings))
        return self

    def build(self):
        if self.mException is not None:
            raise _io_exception('Failed to read font contents', self.mException)
        data = _buffer_bytes(self.mBuffer)
        if self.mWeight == -1 or self.mItalic == -1:
            packed = _analyze_style(data, self.mTtcIndex, self.mAxes)
            if packed is not None:
                if self.mWeight == -1:
                    self.mWeight = packed[0]
                if self.mItalic == -1:
                    self.mItalic = 1 if packed[1] else 0
            else:
                self.mWeight = 400
                self.mItalic = 0
        self.mWeight = max(FontStyle.FONT_WEIGHT_MIN, min(FontStyle.FONT_WEIGHT_MAX, self.mWeight))
        axes = tuple((axis.getTag(), float32(axis.getStyleValue())) for axis in self.mAxes) if self.mAxes is not None else ()
        file_path = self.mFile.getAbsolutePath() if self.mFile is not None else None
        if self.mFont is not None:
            source = self.mFont._native.source
            if self.mTtcIndex != source.index:
                source = _source_for(data, self.mTtcIndex, file_path)
            return Font(NativeFont(source, axes, self.mWeight, self.mItalic == 1, '', self.mFont._native.file_path))
        if not data:
            raise _exc('java.lang.IllegalArgumentException', 'buffer size must not be zero or negative')
        source = _source_for(data, self.mTtcIndex, file_path)
        if source is None:
            raise _exc('java.lang.IllegalArgumentException',
                       'Failed to create internal object. maybe invalid font data. filePath %s' % (file_path or ''))
        return Font(NativeFont(source, axes, self.mWeight, self.mItalic == 1, jcollections.jstr(self.mLocaleList), file_path))


def _source_for(data, index, path):
    try:
        source = FontSource.from_data(data, index, path)
    except (ValueError, IndexError, KeyError):
        return None
    if not source.sfnt.cmap() and not source.sfnt.glyph_count:
        return None
    return source


def _analyze_style(data, index, axes):
    weight = -1
    italic = -1
    if axes is not None:
        for axis in axes:
            if axis.getTag() == 'wght':
                weight = int(float(axis.getStyleValue()))
            elif axis.getTag() == 'ital':
                italic = 1 if float(axis.getStyleValue()) == 1.0 else 0
    if weight != -1 and italic != -1:
        return weight, italic == 1
    try:
        sfnt = SfntFont.from_data(data, index)
    except (ValueError, IndexError):
        return None
    if sfnt.os2 is None:
        return 400, False
    os2_weight, os2_italic = sfnt.analyze_style()
    return (os2_weight if weight == -1 else weight), (os2_italic if italic == -1 else italic == 1)


@java_class('android.graphics.fonts.Font')
class Font(JavaObject):
    Builder = FontBuilder

    def __init__(self, native):
        self._native = native
        self.mBuffer = None
        self.mFile = None
        self.mIsFileInitialized = False
        self.mFontStyle = None
        self.mAxes = None
        self.mLocaleList = None

    def getBuffer(self):
        if self.mBuffer is None:
            data = self._native.source.data
            if data is None:
                data = b''
            self.mBuffer = _direct_buffer(data).asReadOnlyBuffer()
        return self.mBuffer

    def getFile(self):
        if not self.mIsFileInitialized:
            from onegram.emulation.java_io import File
            path = self._native.file_path
            if path:
                self.mFile = File(path)
            self.mIsFileInitialized = True
        return self.mFile

    def getStyle(self):
        if self.mFontStyle is None:
            self.mFontStyle = FontStyle(self._native.weight, FontStyle.FONT_SLANT_ITALIC if self._native.italic else FontStyle.FONT_SLANT_UPRIGHT)
        return self.mFontStyle

    def getTtcIndex(self):
        return self._native.source.index

    def getAxes(self):
        if self.mAxes is None:
            self.mAxes = jvm.array_type('android.graphics.fonts.FontVariationAxis')([FontVariationAxis(tag, value) for tag, value in self._native.axes])
        return self.mAxes

    def getLocaleList(self):
        if self.mLocaleList is None:
            from onegram.emulation.android_os_extra import LocaleList
            tags = self._native.locale_tags
            self.mLocaleList = LocaleList.forLanguageTags(tags) if tags else LocaleList.getEmptyLocaleList()
        return self.mLocaleList

    def getGlyphBounds(self, glyph_id, paint, out_bounding_box):
        from onegram.emulation import android_graphics_text
        advance, bounds = android_graphics_text.font_glyph_bounds(self, int(glyph_id), paint)
        if out_bounding_box is not None:
            out_bounding_box.set(*bounds)
        return float32(advance)

    def getMetrics(self, paint, out_metrics):
        from onegram.emulation import android_graphics_text
        top, ascent, descent, bottom, leading = android_graphics_text.font_metrics_for(self, paint)
        if out_metrics is not None:
            out_metrics.top, out_metrics.ascent, out_metrics.descent, out_metrics.bottom, out_metrics.leading = (
                float32(value) for value in (top, ascent, descent, bottom, leading))

    def getNativePtr(self):
        return self._native.identity

    def getSourceIdentifier(self):
        return self._native.source.source_id

    def _same_source(self, other):
        mine, theirs = self.getBuffer(), other.getBuffer()
        if mine is theirs:
            return True
        if mine.capacity() != theirs.capacity():
            return False
        if self.getSourceIdentifier() == other.getSourceIdentifier() and mine.position() == theirs.position():
            return True
        return mine.equals(theirs)

    def paramEquals(self, other):
        return (other.getStyle().equals(self.getStyle()) and other.getTtcIndex() == self.getTtcIndex()
                and _axes_equal(other.getAxes(), self.getAxes()) and jcollections.jequals(other.getLocaleList(), self.getLocaleList())
                and jcollections.jequals(self.getFile(), other.getFile()))

    def equals(self, other):
        if other is self:
            return True
        if not isinstance(other, Font):
            return False
        if other._native is self._native:
            return True
        if not self.paramEquals(other):
            return False
        return self._same_source(other)

    def hashCode(self):
        axes_hash = 1
        for axis in self.getAxes():
            axes_hash = jcollections._int32(31 * axes_hash + axis.hashCode())
        result = 1
        for value in (self.getStyle().hashCode(), self.getTtcIndex(), axes_hash, self.getLocaleList().hashCode()):
            result = jcollections._int32(31 * result + value)
        return result

    def toString(self):
        return ('Font {path=' + jcollections.jstr(self.getFile()) + ', style=' + self.getStyle().toString() + ', ttcIndex=' + str(self.getTtcIndex())
                + ', axes=' + FontVariationAxis.toFontVariationSettings(self.getAxes()) + ', localeList=' + self.getLocaleList().toString()
                + ', buffer=' + jcollections.jstr(self.getBuffer()) + '}')

    @staticmethod
    def getAvailableFonts():
        _families, fonts = system_font_config()
        identity = jcollections.IdentityHashMap()
        for native in fonts:
            font = Font(native)
            identity.put(font, font)
        return jcollections.UnmodifiableSet(identity.keySet())


def _axes_equal(first, second):
    if len(first) != len(second):
        return False
    return all(left.equals(right) for left, right in zip(first, second))


@java_class('android.graphics.fonts.FontFamily$Builder')
class FontFamilyBuilder(JavaObject):
    def __init__(self, font):
        if font is None:
            raise _exc('java.lang.NullPointerException', 'font can not be null')
        self.mFonts = [font]
        self.mStyles = {FontFamilyBuilder._style_identifier(font)}

    @staticmethod
    def _style_identifier(font):
        return font.getStyle().getWeight() | (font.getStyle().getSlant() << 16)

    def addFont(self, font):
        if font is None:
            raise _exc('java.lang.NullPointerException', 'font can not be null')
        key = FontFamilyBuilder._style_identifier(font)
        if key in self.mStyles:
            raise _exc('java.lang.IllegalArgumentException', font.toString() + ' has already been added')
        self.mStyles.add(key)
        self.mFonts.append(font)
        return self

    def build(self, *arguments):
        if arguments:
            lang_tags, variant, custom_fallback = arguments[0], int(arguments[1]), bool(arguments[2])
        else:
            lang_tags, variant, custom_fallback = '', 0, True
        family = NativeFamily([font._native for font in self.mFonts], jcollections.jstr(lang_tags) if lang_tags is not None else '', variant,
                              custom_fallback)
        if not family.coverage:
            raise _exc('java.lang.IllegalArgumentException', 'Failed to create internal object. maybe invalid font data')
        return FontFamily(family)


@java_class('android.graphics.fonts.FontFamily')
class FontFamily(JavaObject):
    Builder = FontFamilyBuilder

    def __init__(self, native):
        self._native = native

    def getLangTags(self):
        return self._native.locale_tags or None

    def getVariant(self):
        return self._native.variant

    def getFont(self, index):
        index = int(index)
        if index < 0 or self.getSize() <= index:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return Font(self._native.fonts[index])

    def getSize(self):
        return len(self._native.fonts)

    def getNativePtr(self):
        return self._native.identity


@java_class('android.graphics.fonts.SystemFonts')
class SystemFonts(JavaObject):
    SYSTEM_FONT_DIR = SYSTEM_FONT_DIR
    _available = None

    @staticmethod
    def getAvailableFonts():
        with _lock:
            if SystemFonts._available is None:
                SystemFonts._available = Font.getAvailableFonts()
            return SystemFonts._available

    @staticmethod
    def resetAvailableFonts():
        with _lock:
            SystemFonts._available = None

