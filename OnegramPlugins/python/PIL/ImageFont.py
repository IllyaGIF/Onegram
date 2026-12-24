import enum
import math
import os
import threading

from PIL import Image

MAX_STRING_LENGTH = 1_000_000
_SYSTEM_DIRECTORY = '/system/fonts/'
_WEIGHTS = {'thin': 100, 'extralight': 200, 'light': 300, 'regular': 400, 'medium': 500, 'semibold': 600, 'bold': 700, 'extrabold': 800, 'black': 900}
_lock = threading.RLock()


class Layout(enum.IntEnum):
    BASIC = 0
    RAQM = 1


LAYOUT_BASIC = Layout.BASIC
LAYOUT_RAQM = Layout.RAQM


def _system_typeface(name):
    from onegram.emulation import android_graphics_text_fonts as fonts
    from onegram.emulation.android_graphics_text_typeface import Typeface
    stem = os.path.splitext(name)[0]
    family, _, style = stem.partition('-')
    style = style.lower()
    italic = 'italic' in style
    weight = _WEIGHTS.get(style.replace('italic', '') or 'regular')
    if family in ('Roboto', 'RobotoStatic', 'RobotoFlex', 'RobotoCondensed') and weight is not None:
        return Typeface.create(Typeface.create('sans-serif-condensed' if family == 'RobotoCondensed' else 'sans-serif', 0), weight, italic)
    if name in {entry[0] for _family, entries in fonts.SYSTEM_FAMILIES for entry in entries}:
        return _typeface(fonts.bundled_source(name))
    return None


def _typeface(source):
    from onegram.emulation import android_graphics_text_fonts as fonts
    from onegram.emulation import android_graphics_text_typeface as typefaces
    weight, italic = source.sfnt.analyze_style()
    family = fonts.NativeFamily([fonts.NativeFont(source, (), weight, italic, '', source.path)], '', 0, True)
    fallback = typefaces.Typeface.create('sans-serif', 0)
    return typefaces.Typeface(typefaces.create_from_families([family], weight, 1 if italic else 0, fallback._native, True))


class _Face:
    def __init__(self, typeface):
        self.typeface = typeface
        font = typeface._native.collection.base_font_faked(typeface._native.weight, typeface._native.italic).font
        self.sfnt = font.sfnt
        self.family = self.sfnt.family_name
        self.style = self.sfnt.name(17) or self.sfnt.name(2) or 'Regular'


class TransposedFont:
    def __init__(self, font, orientation=None):
        self.font = font
        self.orientation = orientation

    def getmask(self, text, mode='', *arguments, **options):
        mask = self.font.getmask(text, mode, *arguments, **options)
        return mask if self.orientation is None else mask.transpose(self.orientation)

    def getbbox(self, text, *arguments, **options):
        left, top, right, bottom = self.font.getbbox(text, *arguments, **options)
        width, height = right - left, bottom - top
        return (0, 0, height, width) if self.orientation in (Image.Transpose.ROTATE_90, Image.Transpose.ROTATE_270) else (0, 0, width, height)

    def getlength(self, text, *arguments, **options):
        if self.orientation in (Image.Transpose.ROTATE_90, Image.Transpose.ROTATE_270):
            raise ValueError('text length is undefined for text rotated by 90 or 270 degrees')
        return self.font.getlength(text, *arguments, **options)


class FreeTypeFont:
    def __init__(self, font=None, size=10, index=0, encoding='', layout_engine=None):
        if size <= 0:
            raise ValueError('font size must be greater than 0, not %s' % size)
        self.path = os.fsdecode(font) if isinstance(font, (str, bytes, os.PathLike)) else font
        self.size = size
        self.index = index
        self.encoding = encoding
        self.layout_engine = Layout.BASIC if layout_engine is None else layout_engine
        self._axes = {}
        self._paint = None
        self.font = self._open(font)

    def _open(self, font):
        from onegram.emulation import android_graphics_text_fonts as fonts
        if font is None:
            from onegram.emulation.android_graphics_text_typeface import Typeface
            return _Face(Typeface.create('sans-serif', 0))
        try:
            if hasattr(font, 'read'):
                return _Face(_typeface(fonts.FontSource.from_data(font.read(), self.index)))
            if os.path.isfile(self.path):
                return _Face(_typeface(fonts.file_source(self.path, self.index)))
        except (ValueError, IndexError, KeyError) as error:
            raise OSError('unknown file format') from error
        directory, name = os.path.split(self.path)
        typeface = _system_typeface(name) if directory in ('', _SYSTEM_DIRECTORY.rstrip('/')) else None
        if typeface is None:
            raise OSError('cannot open resource')
        return _Face(typeface)

    def _configured_paint(self, features=None, stroke_width=0):
        from onegram.emulation.android_graphics_paint import Paint, Style
        with _lock:
            if self._paint is None:
                paint = Paint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG | Paint.LINEAR_TEXT_FLAG)
                paint.setHinting(Paint.HINTING_OFF)
                paint.setTypeface(self.font.typeface)
                paint.setTextSize(float(self.size))
                if self._axes:
                    paint.setFontVariationSettings(', '.join("'%s' %s" % (tag, value) for tag, value in self._axes.items()))
                self._paint = paint
            if not features and not stroke_width:
                return self._paint
            paint = Paint(self._paint)
        if features:
            paint.setFontFeatureSettings(', '.join('"%s" %d' % (item.lstrip('+-'), 0 if item.startswith('-') else 1) if '=' not in item else
                                                   '"%s" %s' % tuple(item.split('=', 1)) for item in features))
        if stroke_width:
            paint.setStyle(Style.FILL_AND_STROKE)
            paint.setStrokeWidth(float(stroke_width) * 2.0)
        return paint

    @staticmethod
    def _text(text):
        if len(text) > MAX_STRING_LENGTH:
            raise ValueError('too many characters in string')
        return text.decode('latin-1') if isinstance(text, (bytes, bytearray)) else str(text)

    def _measure(self, text, features=None):
        from onegram.emulation import android_graphics_text as engine
        from onegram.emulation.java_lang_core import utf16
        units = utf16(self._text(text))
        if not units:
            return 0.0, None
        paint = self._configured_paint(features)
        advance = engine.advances(paint, units, 0, len(units), 0, len(units), paint.getBidiFlags(), None, 0)
        bounds = engine.text_bounds(paint, units, 0, len(units))
        return float(advance), None if bounds == (0, 0, 0, 0) else bounds

    def getname(self):
        return self.font.family, self.font.style

    def getmetrics(self):
        metrics = self._configured_paint().getFontMetrics()
        return int(math.ceil(-metrics.ascent)), int(math.ceil(metrics.descent))

    def getlength(self, text, mode='', direction=None, features=None, language=None):
        return round(self._measure(text, features)[0] * 64.0) / 64.0

    def _origin(self, anchor, advance, bounds):
        if len(anchor) != 2 or anchor[0] not in 'lmr' or anchor[1] not in 'atmsbd':
            raise ValueError('bad anchor specified')
        ascent, descent = self.getmetrics()
        x = {'l': 0.0, 'm': -advance / 2.0, 'r': -advance}[anchor[0]]
        top, bottom = (bounds[1], bounds[3]) if bounds else (0, 0)
        y = {'a': ascent, 't': -top, 'm': (ascent - descent) / 2.0, 's': 0, 'b': -bottom, 'd': -descent}[anchor[1]]
        return x, y

    def getbbox(self, text, mode='', direction=None, features=None, language=None, stroke_width=0, anchor=None):
        advance, bounds = self._measure(text, features)
        x, y = self._origin(anchor or 'la', advance, bounds)
        left, top, right, bottom = bounds or (0, 0, 0, 0)
        right = max(right, int(math.floor(advance + 0.5)))
        stroke = int(math.ceil(stroke_width))
        return (int(math.floor(x + left)) - stroke, int(math.floor(y + top)) - stroke, int(math.ceil(x + right)) + stroke, int(math.ceil(y + bottom)) + stroke)

    def _render(self, text, x, y, box, features=None, stroke_width=0, color=(255, 255, 255)):
        from onegram.emulation.android_graphics_bitmap import Bitmap, Config
        from onegram.emulation.android_graphics_canvas import Canvas
        width, height = box[2] - box[0], box[3] - box[1]
        if width <= 0 or height <= 0:
            return None
        bitmap = Bitmap.createBitmap(width, height, Config.ARGB_8888)
        paint = self._configured_paint(features, stroke_width)
        if paint is self._paint:
            from onegram.emulation.android_graphics_paint import Paint
            paint = Paint(paint)
        paint.setColor((0xff000000 | color[0] << 16 | color[1] << 8 | color[2]) - 0x100000000)
        Canvas(bitmap).drawText(self._text(text), float(x - box[0]), float(y - box[1]), paint)
        pixels = bytearray(bitmap._pixels[:width * height * 4])
        bitmap.recycle()
        return Image.Image._create('RGBA', (width, height), pixels)

    def getmask2(self, text, mode='', direction=None, features=None, language=None, stroke_width=0, anchor=None, ink=0, start=None, *arguments, **options):
        box = self.getbbox(text, mode, direction, features, language, stroke_width, anchor)
        advance, bounds = self._measure(text, features)
        x, y = self._origin(anchor or 'la', advance, bounds)
        start = start or (0, 0)
        rendered = self._render(text, x + start[0], y + start[1], (box[0], box[1], box[2] + math.ceil(start[0]), box[3] + math.ceil(start[1])), features, stroke_width,
                                ink if mode == 'RGBA' and isinstance(ink, tuple) else (255, 255, 255))
        if rendered is None:
            return Image.new('L', (0, 0)), (box[0], box[1])
        if mode == 'RGBA':
            return rendered, (box[0], box[1])
        mask = rendered.getchannel('A')
        return (mask.point([255 if value >= 128 else 0 for value in range(256)]) if mode == '1' else mask), (box[0], box[1])

    def getmask(self, text, mode='', direction=None, features=None, language=None, stroke_width=0, anchor=None, ink=0, start=None):
        return self.getmask2(text, mode, direction, features, language, stroke_width, anchor, ink, start)[0]

    def getsize(self, text, direction=None, features=None, language=None, stroke_width=0):
        left, top, right, bottom = self.getbbox(text, '', direction, features, language, stroke_width)
        return right - left, bottom

    def getsize_multiline(self, text, direction=None, spacing=4, features=None, language=None, stroke_width=0):
        lines = text.split('\n')
        height = self.getsize('A', stroke_width=stroke_width)[1] + spacing
        return max(self.getsize(line, direction, features, language, stroke_width)[0] for line in lines), len(lines) * height - spacing

    def getoffset(self, text):
        return self.getbbox(text)[:2]

    def font_variant(self, font=None, size=None, index=None, encoding=None, layout_engine=None):
        if font is None and hasattr(self.path, 'seek'):
            self.path.seek(0)
        result = FreeTypeFont(self.path if font is None else font, self.size if size is None else size, self.index if index is None else index,
                              self.encoding if encoding is None else encoding, layout_engine or self.layout_engine)
        return result

    def get_variation_axes(self):
        axes = self.font.sfnt.axes
        if not axes:
            raise OSError('not a variable font')
        return [{'minimum': axis.minimum, 'default': axis.default, 'maximum': axis.maximum, 'name': axis.name} for axis in axes]

    def set_variation_by_axes(self, axes):
        known = self.font.sfnt.axes
        if not known:
            raise OSError('not a variable font')
        self._axes = {axis.tag: float(value) for axis, value in zip(known, axes)}
        self._paint = None

    def get_variation_names(self):
        if not self.font.sfnt.axes:
            raise OSError('not a variable font')
        return [name.title().encode() for name in _WEIGHTS]

    def set_variation_by_name(self, name):
        name = name.decode() if isinstance(name, bytes) else name
        weight = _WEIGHTS.get(name.lower().replace(' ', '').replace('-', ''))
        if weight is None or not self.font.sfnt.axes:
            raise ValueError('unknown variation name' if weight is None else 'not a variable font')
        self._axes = dict(self._axes, wght=float(weight))
        self._paint = None


class ImageFont(FreeTypeFont):
    pass


def truetype(font, size=10, index=0, encoding='', layout_engine=None):
    return FreeTypeFont(font, size, index, encoding, layout_engine)


def load_default(size=None):
    return ImageFont(None, 10 if size is None else size)


def load(filename):
    return FreeTypeFont(filename)


load_path = load
