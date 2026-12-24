import math

from onegram import jcollections, jvm
from onegram.emulation.android_graphics_color import (BlendMode, PorterDuffXfermode, _long_color_space, _long_components, _pack, _to_argb,
                                                      blend_mode_from_native, is_long_color, xfermode_mode)
from onegram.emulation.java_lang_core import Enum, Long, define_enum, float32, utf16, wrap
from onegram.jvm import JavaObject, java_class

ANTI_ALIAS_FLAG = 0x01
FILTER_BITMAP_FLAG = 0x02
DITHER_FLAG = 0x04
UNDERLINE_TEXT_FLAG = 0x08
STRIKE_THRU_TEXT_FLAG = 0x10
FAKE_BOLD_TEXT_FLAG = 0x20
LINEAR_TEXT_FLAG = 0x40
SUBPIXEL_TEXT_FLAG = 0x80
DEV_KERN_TEXT_FLAG = 0x100
LCD_RENDER_TEXT_FLAG = 0x200
EMBEDDED_BITMAP_TEXT_FLAG = 0x400
AUTO_HINTING_TEXT_FLAG = 0x800
VERTICAL_TEXT_FLAG = 0x1000
TEXT_RUN_FLAG_LEFT_EDGE = 0x2000
TEXT_RUN_FLAG_RIGHT_EDGE = 0x4000
HIDDEN_DEFAULT_PAINT_FLAGS = DEV_KERN_TEXT_FLAG | EMBEDDED_BITMAP_TEXT_FLAG | FILTER_BITMAP_FLAG
_NATIVE_FLAGS = (ANTI_ALIAS_FLAG | FILTER_BITMAP_FLAG | DITHER_FLAG | UNDERLINE_TEXT_FLAG | STRIKE_THRU_TEXT_FLAG | FAKE_BOLD_TEXT_FLAG | LINEAR_TEXT_FLAG
                 | SUBPIXEL_TEXT_FLAG | DEV_KERN_TEXT_FLAG | EMBEDDED_BITMAP_TEXT_FLAG | AUTO_HINTING_TEXT_FLAG | VERTICAL_TEXT_FLAG
                 | TEXT_RUN_FLAG_LEFT_EDGE | TEXT_RUN_FLAG_RIGHT_EDGE)
_EDGE_FLAGS = TEXT_RUN_FLAG_LEFT_EDGE | TEXT_RUN_FLAG_RIGHT_EDGE
_ELEGANT_TEXT_HEIGHT_UNSET = -1
_ELEGANT_TEXT_HEIGHT_ENABLED = 0
_ELEGANT_TEXT_HEIGHT_DISABLED = 1
_TARGET_SDK_VANILLA_ICE_CREAM = 35
_TARGET_SDK_BAKLAVA = 36
_WGHT_TAG = 0x77676874


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _npe(message=None):
    return _exc('java.lang.NullPointerException', message)


def _text_engine():
    from onegram.emulation import android_graphics_text
    return android_graphics_text


def _target_sdk():
    from onegram.emulation.android_os import Build
    return int(Build.VERSION.SDK_INT)


def _units(text):
    if isinstance(text, str):
        return utf16(text)
    if isinstance(text, (list, tuple, jvm.JavaArray)):
        return utf16(''.join(text))
    return utf16(jcollections.jstr(text))


def _is_char_array(value):
    return isinstance(value, jvm.JavaArray) and value.element.getName() == 'char' or isinstance(value, list)


def _pack_int(color):
    return Long(wrap((int(color) & 0xffffffff) << 32, 64))


def _color_long(color):
    color = wrap(int(color), 64)
    _long_color_space(color)
    return Long(color)


def _round_int(value):
    return int(math.floor(value + 0.5))


def _floor_int(value):
    return int(math.floor(value))


def _ceil_int(value):
    return int(math.ceil(value))


@java_class('android.graphics.Paint$Style')
class Style(Enum):
    pass


define_enum(Style, ('FILL', 'STROKE', 'FILL_AND_STROKE'))


@java_class('android.graphics.Paint$Cap')
class Cap(Enum):
    pass


define_enum(Cap, ('BUTT', 'ROUND', 'SQUARE'))


@java_class('android.graphics.Paint$Join')
class Join(Enum):
    pass


define_enum(Join, ('MITER', 'ROUND', 'BEVEL'))


@java_class('android.graphics.Paint$Align')
class Align(Enum):
    pass


define_enum(Align, ('LEFT', 'CENTER', 'RIGHT'))
for _enum in (Style, Cap, Join, Align):
    for _constant in _enum.values():
        _constant.nativeInt = _constant.ordinal()


def _native_int(value, kind):
    if value is None:
        raise _npe("Attempt to read from field 'int android.graphics.Paint$%s.nativeInt' on a null object reference" % kind)
    return value


@java_class('android.graphics.Paint$FontMetrics')
class FontMetrics(JavaObject):
    def __init__(self):
        self.top = 0.0
        self.ascent = 0.0
        self.descent = 0.0
        self.bottom = 0.0
        self.leading = 0.0

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, FontMetrics):
            return False
        return (other.top == self.top and other.ascent == self.ascent and other.descent == self.descent and other.bottom == self.bottom
                and other.leading == self.leading)

    def hashCode(self):
        from onegram.emulation.java_util_collections import Objects
        return Objects.hash(float32(self.top), float32(self.ascent), float32(self.descent), float32(self.bottom), float32(self.leading))

    def toString(self):
        from onegram.emulation.java_lang_core import float_string
        return 'FontMetrics{top=%s, ascent=%s, descent=%s, bottom=%s, leading=%s}' % tuple(
            float_string(value) for value in (self.top, self.ascent, self.descent, self.bottom, self.leading))


@java_class('android.graphics.Paint$FontMetricsInt')
class FontMetricsInt(JavaObject):
    def __init__(self):
        self.top = 0
        self.ascent = 0
        self.descent = 0
        self.bottom = 0
        self.leading = 0

    def set(self, other):
        if other is None:
            raise _npe()
        if isinstance(other, FontMetrics):
            self.top = _floor_int(other.top)
            self.ascent = _round_int(float32(other.ascent))
            self.descent = _round_int(float32(other.descent))
            self.bottom = _ceil_int(other.bottom)
            self.leading = _round_int(float32(other.leading))
            return
        self.top, self.ascent, self.descent, self.bottom, self.leading = other.top, other.ascent, other.descent, other.bottom, other.leading

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, FontMetricsInt):
            return False
        return (self.top, self.ascent, self.descent, self.bottom, self.leading) == (other.top, other.ascent, other.descent, other.bottom, other.leading)

    def hashCode(self):
        from onegram.emulation.java_util_collections import Objects
        return Objects.hash(self.top, self.ascent, self.descent, self.bottom, self.leading)

    def toString(self):
        return 'FontMetricsInt: top=%d ascent=%d descent=%d bottom=%d leading=%d' % (self.top, self.ascent, self.descent, self.bottom, self.leading)


@java_class('android.graphics.Paint$RunInfo')
class RunInfo(JavaObject):
    def __init__(self):
        self.mClusterCount = 0

    def getClusterCount(self):
        return self.mClusterCount

    def setClusterCount(self, cluster_count):
        self.mClusterCount = int(cluster_count)


def _default_locales():
    from onegram.emulation.android_os_extra import LocaleList
    return LocaleList.getAdjustedDefault()


def _store_metrics(target, values):
    top, ascent, descent, bottom, leading = values
    target.top, target.ascent, target.descent, target.bottom, target.leading = (float32(value) for value in (top, ascent, descent, bottom, leading))


def _store_metrics_int(target, values):
    top, ascent, descent, bottom, leading = values
    rounded_ascent = _round_int(float32(ascent))
    rounded_descent = _round_int(float32(descent))
    rounded_leading = _round_int(float32(leading))
    if target is not None:
        target.top = _floor_int(float32(top))
        target.ascent = rounded_ascent
        target.descent = rounded_descent
        target.bottom = _ceil_int(float32(bottom))
        target.leading = rounded_leading
    return rounded_descent - rounded_ascent + rounded_leading


@java_class('android.graphics.Paint')
class Paint(JavaObject):
    ANTI_ALIAS_FLAG = ANTI_ALIAS_FLAG
    FILTER_BITMAP_FLAG = FILTER_BITMAP_FLAG
    DITHER_FLAG = DITHER_FLAG
    UNDERLINE_TEXT_FLAG = UNDERLINE_TEXT_FLAG
    STRIKE_THRU_TEXT_FLAG = STRIKE_THRU_TEXT_FLAG
    FAKE_BOLD_TEXT_FLAG = FAKE_BOLD_TEXT_FLAG
    LINEAR_TEXT_FLAG = LINEAR_TEXT_FLAG
    SUBPIXEL_TEXT_FLAG = SUBPIXEL_TEXT_FLAG
    DEV_KERN_TEXT_FLAG = DEV_KERN_TEXT_FLAG
    LCD_RENDER_TEXT_FLAG = LCD_RENDER_TEXT_FLAG
    EMBEDDED_BITMAP_TEXT_FLAG = EMBEDDED_BITMAP_TEXT_FLAG
    AUTO_HINTING_TEXT_FLAG = AUTO_HINTING_TEXT_FLAG
    VERTICAL_TEXT_FLAG = VERTICAL_TEXT_FLAG
    TEXT_RUN_FLAG_LEFT_EDGE = TEXT_RUN_FLAG_LEFT_EDGE
    TEXT_RUN_FLAG_RIGHT_EDGE = TEXT_RUN_FLAG_RIGHT_EDGE
    HINTING_OFF = 0
    HINTING_ON = 1
    BIDI_LTR = 0
    BIDI_RTL = 1
    BIDI_DEFAULT_LTR = 2
    BIDI_DEFAULT_RTL = 3
    BIDI_FORCE_LTR = 4
    BIDI_FORCE_RTL = 5
    DIRECTION_LTR = 0
    DIRECTION_RTL = 1
    CURSOR_AFTER = 0
    CURSOR_AT_OR_AFTER = 1
    CURSOR_BEFORE = 2
    CURSOR_AT_OR_BEFORE = 3
    CURSOR_AT = 4
    START_HYPHEN_EDIT_NO_EDIT = 0
    START_HYPHEN_EDIT_INSERT_HYPHEN = 1
    START_HYPHEN_EDIT_INSERT_ZWJ = 2
    END_HYPHEN_EDIT_NO_EDIT = 0
    END_HYPHEN_EDIT_REPLACE_WITH_HYPHEN = 1
    END_HYPHEN_EDIT_INSERT_HYPHEN = 2
    END_HYPHEN_EDIT_INSERT_ARMENIAN_HYPHEN = 3
    END_HYPHEN_EDIT_INSERT_MAQAF = 4
    END_HYPHEN_EDIT_INSERT_UCAS_HYPHEN = 5
    END_HYPHEN_EDIT_INSERT_ZWJ_AND_HYPHEN = 6
    DEPRECATE_UI_FONT = 279646685
    DEPRECATE_UI_FONT_ENFORCE = 349519475
    NEW_FONT_VARIATION_MANAGEMENT = 361260253
    Style = Style
    Cap = Cap
    Join = Join
    Align = Align
    FontMetrics = FontMetrics
    FontMetricsInt = FontMetricsInt
    RunInfo = RunInfo

    def __init__(self, *arguments):
        if arguments and (isinstance(arguments[0], Paint) or arguments[0] is None):
            source = arguments[0]
            if source is None:
                raise _npe("Attempt to invoke virtual method 'long android.graphics.Paint.getNativeInstance()' on a null object reference")
            self.__dict__.update(source.__dict__)
            return
        flags = int(arguments[0]) if arguments else ANTI_ALIAS_FLAG
        self._native_init()
        self._native_letter_spacing = 0.0
        self._native_word_spacing = 0.0
        self._native_align = Align.LEFT
        self._native_start_hyphen = 0
        self._native_end_hyphen = 0
        self._java_defaults()
        self.setFlags(flags | HIDDEN_DEFAULT_PAINT_FLAGS)
        self._reset_elegant_text_height()

    def _native_init(self):
        self._native_flags = 0
        self._native_style = Style.FILL
        self._native_stroke_width = 0.0
        self._native_stroke_miter = 4.0
        self._native_cap = Cap.BUTT
        self._native_join = Join.MITER
        self._native_text_size = 12.0
        self._native_text_scale_x = 1.0
        self._native_text_skew_x = 0.0
        self._native_hinting = Paint.HINTING_ON
        self._native_family_variant = None
        self._native_has_looper = False

    def _java_defaults(self):
        self.mColor = _pack_int(-16777216)
        self.mColorFilter = None
        self.mMaskFilter = None
        self.mPathEffect = None
        self.mShader = None
        self.mTypeface = None
        self.mXfermode = None
        self.mHasCompatScaling = False
        self.mCompatScaling = 1.0
        self.mInvCompatScaling = 1.0
        self.mBidiFlags = Paint.BIDI_DEFAULT_LTR
        self.mLocales = None
        self.setTextLocales(_default_locales())
        self.mFontFeatureSettings = None
        self.mFontVariationSettings = None
        self.mShadowLayerRadius = 0.0
        self.mShadowLayerDx = 0.0
        self.mShadowLayerDy = 0.0
        self.mShadowLayerColor = _pack_int(0)

    def _reset_elegant_text_height(self):
        if _target_sdk() >= _TARGET_SDK_VANILLA_ICE_CREAM:
            self._native_family_variant = None
        else:
            self._native_family_variant = _ELEGANT_TEXT_HEIGHT_DISABLED

    def reset(self):
        self._native_init()
        self.setFlags(HIDDEN_DEFAULT_PAINT_FLAGS | ANTI_ALIAS_FLAG)
        self._java_defaults()
        self._reset_elegant_text_height()

    def set(self, source):
        if source is None:
            raise _npe("Attempt to read from field 'long android.graphics.Paint.mNativePaint' on a null object reference")
        if self is not source:
            self.__dict__.update(source.__dict__)

    def setCompatibilityScaling(self, factor):
        factor = float32(factor)
        if factor == 1.0:
            self.mHasCompatScaling = False
            self.mCompatScaling = self.mInvCompatScaling = 1.0
        else:
            self.mHasCompatScaling = True
            self.mCompatScaling = factor
            self.mInvCompatScaling = float32(1.0 / factor) if factor != 0 else math.copysign(math.inf, factor)

    def getNativeInstance(self):
        return id(self)

    def getBidiFlags(self):
        return self.mBidiFlags

    def setBidiFlags(self, flags):
        flags = int(flags) & 0x7
        if flags > Paint.BIDI_FORCE_RTL:
            raise _exc('java.lang.IllegalArgumentException', 'unknown bidi flag: %d' % flags)
        self.mBidiFlags = flags

    def getFlags(self):
        return self._native_flags

    def setFlags(self, flags):
        self._native_flags = jcollections._int32(flags) & _NATIVE_FLAGS

    def _flag(self, mask, value):
        self._native_flags = self._native_flags | mask if value else self._native_flags & ~mask

    def getHinting(self):
        return self._native_hinting

    def setHinting(self, mode):
        self._native_hinting = Paint.HINTING_OFF if int(mode) == 0 else Paint.HINTING_ON

    def isAntiAlias(self):
        return bool(self.getFlags() & ANTI_ALIAS_FLAG)

    def setAntiAlias(self, value):
        self._flag(ANTI_ALIAS_FLAG, value)

    def isDither(self):
        return bool(self.getFlags() & DITHER_FLAG)

    def setDither(self, value):
        self._flag(DITHER_FLAG, value)

    def isLinearText(self):
        return bool(self.getFlags() & LINEAR_TEXT_FLAG)

    def setLinearText(self, value):
        self._flag(LINEAR_TEXT_FLAG, value)

    def isSubpixelText(self):
        return bool(self.getFlags() & SUBPIXEL_TEXT_FLAG)

    def setSubpixelText(self, value):
        self._flag(SUBPIXEL_TEXT_FLAG, value)

    def isUnderlineText(self):
        return bool(self.getFlags() & UNDERLINE_TEXT_FLAG)

    def setUnderlineText(self, value):
        self._flag(UNDERLINE_TEXT_FLAG, value)

    def isStrikeThruText(self):
        return bool(self.getFlags() & STRIKE_THRU_TEXT_FLAG)

    def setStrikeThruText(self, value):
        self._flag(STRIKE_THRU_TEXT_FLAG, value)

    def isFakeBoldText(self):
        return bool(self.getFlags() & FAKE_BOLD_TEXT_FLAG)

    def setFakeBoldText(self, value):
        self._flag(FAKE_BOLD_TEXT_FLAG, value)

    def isFilterBitmap(self):
        return bool(self.getFlags() & FILTER_BITMAP_FLAG)

    def setFilterBitmap(self, value):
        self._flag(FILTER_BITMAP_FLAG, value)

    def isElegantTextHeight(self):
        return self._native_family_variant != _ELEGANT_TEXT_HEIGHT_DISABLED

    def setElegantTextHeight(self, elegant):
        if not elegant and _target_sdk() >= _TARGET_SDK_BAKLAVA:
            from onegram.emulation.android_util import Log
            Log.w('Paint', 'The elegant text height cannot be turned off.')
            return
        self._native_family_variant = _ELEGANT_TEXT_HEIGHT_ENABLED if elegant else _ELEGANT_TEXT_HEIGHT_DISABLED

    def uses_elegant_metrics(self):
        return self._native_family_variant == _ELEGANT_TEXT_HEIGHT_ENABLED and _target_sdk() < _TARGET_SDK_VANILLA_ICE_CREAM

    def getUnderlinePosition(self):
        return float32(_text_engine().decoration_metrics(self)[0])

    def getUnderlineThickness(self):
        return float32(_text_engine().decoration_metrics(self)[1])

    def getStrikeThruPosition(self):
        return float32(_text_engine().decoration_metrics(self)[2])

    def getStrikeThruThickness(self):
        return float32(_text_engine().decoration_metrics(self)[3])

    def getStyle(self):
        return self._native_style

    def setStyle(self, style):
        self._native_style = _native_int(style, 'Style')

    def getColor(self):
        return _to_argb(self.mColor)

    def getColorLong(self):
        return Long(self.mColor)

    def setColor(self, color):
        if is_long_color(color):
            self.mColor = _color_long(color)
        else:
            self.mColor = _pack_int(color)

    def getAlpha(self):
        return _round_int(float32(_long_components(self.mColor)[3] * 255.0))

    def setAlpha(self, alpha):
        red, green, blue = _long_components(self.mColor)[:3]
        self.mColor = Long(wrap(int(_pack(red, green, blue, float32(float32(int(alpha)) * float32(1.0 / 255)), _long_color_space(self.mColor))), 64))

    def setARGB(self, alpha, red, green, blue):
        self.setColor(jcollections._int32((int(alpha) << 24) | (int(red) << 16) | (int(green) << 8) | int(blue)))

    def getStrokeWidth(self):
        return self._native_stroke_width

    def setStrokeWidth(self, width):
        width = float32(width)
        if width >= 0:
            self._native_stroke_width = width

    def getStrokeMiter(self):
        return self._native_stroke_miter

    def setStrokeMiter(self, miter):
        miter = float32(miter)
        if miter >= 0:
            self._native_stroke_miter = miter

    def getStrokeCap(self):
        return self._native_cap

    def setStrokeCap(self, cap):
        self._native_cap = _native_int(cap, 'Cap')

    def getStrokeJoin(self):
        return self._native_join

    def setStrokeJoin(self, join):
        self._native_join = _native_int(join, 'Join')

    def getFillPath(self, source, destination):
        if source is None:
            raise _npe("Attempt to invoke virtual method 'long android.graphics.Path.readOnlyNI()' on a null object reference")
        if destination is None:
            raise _npe("Attempt to invoke virtual method 'long android.graphics.Path.mutateNI()' on a null object reference")
        from onegram.emulation import android_graphics_stroke
        from onegram.emulation.android_graphics_geometry import Path, StrokeRec
        rec = StrokeRec(self._native_stroke_width, self._native_style, self._native_cap)
        effective = source
        if self.mPathEffect is not None:
            filtered = Path()
            if self.mPathEffect.filter_path(filtered, source, rec):
                effective = filtered
        if rec.is_fill():
            style, width = Style.FILL.ordinal(), 0.0
        elif rec.is_hairline():
            style, width = Style.STROKE.ordinal(), 0.0
        elif rec.style == StrokeRec.STROKE_AND_FILL:
            style, width = Style.FILL_AND_STROKE.ordinal(), rec.width
        else:
            style, width = Style.STROKE.ordinal(), rec.width
        result, result_fill, is_fill = android_graphics_stroke.fill_path(list(effective.iter_segments(True)), effective.getFillType().ordinal(), style, width,
                                                                         self._native_cap.ordinal(), self._native_join.ordinal(), self._native_stroke_miter)
        destination.set_segments(result, result_fill)
        return is_fill

    def getShader(self):
        return self.mShader

    def setShader(self, shader):
        self.mShader = shader
        return shader

    def getColorFilter(self):
        return self.mColorFilter

    def setColorFilter(self, color_filter):
        self.mColorFilter = color_filter
        return color_filter

    def getXfermode(self):
        return self.mXfermode

    def getBlendMode(self):
        if not isinstance(self.mXfermode, PorterDuffXfermode):
            return None
        return blend_mode_from_native(self.mXfermode.porterDuffMode)

    def setXfermode(self, xfermode):
        self.mXfermode = xfermode
        return xfermode

    def setBlendMode(self, mode):
        self.mXfermode = mode.getXfermode() if mode is not None else None

    def native_blend(self):
        return xfermode_mode(self.mXfermode) if self.mXfermode is not None else BlendMode.SRC_OVER.ordinal()

    def getPathEffect(self):
        return self.mPathEffect

    def setPathEffect(self, effect):
        self.mPathEffect = effect
        return effect

    def getMaskFilter(self):
        return self.mMaskFilter

    def setMaskFilter(self, mask_filter):
        self.mMaskFilter = mask_filter
        return mask_filter

    def getTypeface(self):
        return self.mTypeface

    def setTypeface(self, typeface):
        self.mTypeface = typeface
        return typeface

    def getRasterizer(self):
        return None

    def setRasterizer(self, rasterizer):
        return rasterizer

    def setShadowLayer(self, radius, dx, dy, color):
        shadow = _color_long(color) if is_long_color(color) else _pack_int(color)
        radius = float32(radius)
        self._native_has_looper = not radius <= 0
        self.mShadowLayerRadius = radius
        self.mShadowLayerDx = float32(dx)
        self.mShadowLayerDy = float32(dy)
        self.mShadowLayerColor = shadow

    def clearShadowLayer(self):
        self.setShadowLayer(0, 0, 0, 0)

    def hasShadowLayer(self):
        return self._native_has_looper

    def getShadowLayerRadius(self):
        return self.mShadowLayerRadius

    def getShadowLayerDx(self):
        return self.mShadowLayerDx

    def getShadowLayerDy(self):
        return self.mShadowLayerDy

    def getShadowLayerColor(self):
        return _to_argb(self.mShadowLayerColor)

    def getShadowLayerColorLong(self):
        return Long(self.mShadowLayerColor)

    def getTextAlign(self):
        return self._native_align

    def setTextAlign(self, align):
        self._native_align = _native_int(align, 'Align')

    def getTextLocale(self):
        return self.mLocales.get(0)

    def getTextLocales(self):
        return self.mLocales

    def setTextLocale(self, locale):
        if locale is None:
            raise _exc('java.lang.IllegalArgumentException', 'locale cannot be null')
        if self.mLocales is not None and self.mLocales.size() == 1 and locale.equals(self.mLocales.get(0)):
            return
        from onegram.emulation.android_os_extra import LocaleList
        self.mLocales = LocaleList(locale)

    def setTextLocales(self, locales):
        if locales is None or locales.isEmpty():
            raise _exc('java.lang.IllegalArgumentException', 'locales cannot be null or empty')
        if locales.equals(self.mLocales):
            return
        self.mLocales = locales

    def getTextSize(self):
        return self._native_text_size

    def setTextSize(self, size):
        size = float32(size)
        if size >= 0:
            self._native_text_size = size

    def getTextScaleX(self):
        return self._native_text_scale_x

    def setTextScaleX(self, scale):
        self._native_text_scale_x = float32(scale)

    def getTextSkewX(self):
        return self._native_text_skew_x

    def setTextSkewX(self, skew):
        self._native_text_skew_x = float32(skew)

    def getLetterSpacing(self):
        return self._native_letter_spacing

    def setLetterSpacing(self, spacing):
        self._native_letter_spacing = float32(spacing)

    def getWordSpacing(self):
        return self._native_word_spacing

    def setWordSpacing(self, spacing):
        self._native_word_spacing = float32(spacing)

    def getFontFeatureSettings(self):
        return self.mFontFeatureSettings

    def setFontFeatureSettings(self, settings):
        if settings is not None and settings == '':
            settings = None
        if (settings is None and self.mFontFeatureSettings is None) or (settings is not None and settings == self.mFontFeatureSettings):
            return
        self.mFontFeatureSettings = settings

    def getFontVariationSettings(self):
        return self.mFontVariationSettings

    def setFontVariationSettings(self, settings, *weight_adjust):
        engine = _text_engine()
        settings = None if settings is None or settings == '' else settings
        if settings is self.mFontVariationSettings or (settings is not None and settings == self.mFontVariationSettings):
            return True
        if settings is None:
            self.mFontVariationSettings = None
            self.setTypeface(engine.Typeface.createFromTypefaceWithVariation(self.mTypeface, []))
            return True
        target = self.mTypeface if self.mTypeface is not None else engine.Typeface.DEFAULT
        axes = engine.FontVariationAxis.fromFontVariationSettings(settings)
        filtered = [axis for axis in axes if target.isSupportedAxes(axis.getOpenTypeTagValue())]
        if not filtered:
            return False
        self.mFontVariationSettings = settings
        self.setTypeface(engine.Typeface.createFromTypefaceWithVariation(target, filtered))
        return True

    def getStartHyphenEdit(self):
        return self._native_start_hyphen

    def getEndHyphenEdit(self):
        return self._native_end_hyphen

    def setStartHyphenEdit(self, value):
        self._native_start_hyphen = int(value) & 0xffffffff

    def setEndHyphenEdit(self, value):
        self._native_end_hyphen = int(value) & 0xffffffff

    def ascent(self):
        return float32(_text_engine().font_metrics(self)[1])

    def descent(self):
        return float32(_text_engine().font_metrics(self)[2])

    def getFontMetrics(self, *arguments):
        values = _text_engine().font_metrics(self)
        if not arguments:
            result = FontMetrics()
            _store_metrics(result, values)
            return result
        metrics = arguments[0]
        if metrics is not None:
            _store_metrics(metrics, values)
        return float32(float32(values[2]) - float32(values[1]) + float32(values[4]))

    def getFontMetricsForLocale(self, metrics):
        _store_metrics(metrics, _text_engine().font_metrics(self))

    def getFontMetricsInt(self, *arguments):
        if len(arguments) > 1:
            self._font_metrics_int_for_text(*arguments)
            return None
        values = _text_engine().font_metrics(self)
        if not arguments:
            result = FontMetricsInt()
            _store_metrics_int(result, values)
            return result
        return _store_metrics_int(arguments[0], values)

    def getFontMetricsIntForLocale(self, metrics):
        _store_metrics_int(metrics, _text_engine().font_metrics(self))

    def _font_metrics_int_for_text(self, text, start, count, context_start, context_count, is_rtl, metrics):
        if text is None:
            raise _exc('java.lang.IllegalArgumentException', 'text must not be null')
        units = _units(text)
        length = len(units)
        start, count, context_start, context_count = int(start), int(count), int(context_start), int(context_count)
        if start < 0 or start >= length:
            raise _exc('java.lang.IllegalArgumentException', 'start argument is out of bounds.')
        if count < 0 or start + count > length:
            raise _exc('java.lang.IllegalArgumentException', 'count argument is out of bounds.')
        if context_start < 0 or context_start >= length:
            raise _exc('java.lang.IllegalArgumentException', 'ctxStart argument is out of bounds.')
        if context_count < 0 or context_start + context_count > length:
            raise _exc('java.lang.IllegalArgumentException', 'ctxCount argument is out of bounds.')
        if metrics is None:
            raise _exc('java.lang.IllegalArgumentException', 'outMetrics must not be null.')
        if count == 0:
            self.getFontMetricsInt(metrics)
            return
        values = _text_engine().text_font_metrics(self, units, start, start + count, context_start, context_start + context_count, bool(is_rtl))
        _store_metrics_int(metrics, values)

    def getFontSpacing(self):
        return self.getFontMetrics(None)

    def _with_edges(self, action):
        old = self.getFlags()
        self.setFlags(old | _EDGE_FLAGS)
        try:
            return action()
        finally:
            self.setFlags(old)

    def _scaled(self, action):
        if not self.mHasCompatScaling:
            return action(), 1.0
        old = self.getTextSize()
        self.setTextSize(float32(old * self.mCompatScaling))
        try:
            return action(), self.mInvCompatScaling
        finally:
            self.setTextSize(old)

    def _measure(self, units, start, end, widths):
        engine = _text_engine()
        rtl = self.mBidiFlags

        def measure():
            values = [0.0] * (end - start) if widths is not None else None
            total = engine.advances(self, units, start, end, start, end, rtl, values, 0)
            return total, values
        (total, values), scale = self._scaled(measure)
        if widths is not None:
            for index, value in enumerate(values):
                widths[index] = float32(value * scale) if scale != 1.0 else float32(value)
        return float32(total) if scale == 1.0 else float32(float32(total) * scale)

    def measureText(self, text, *arguments):
        if text is None:
            raise _exc('java.lang.IllegalArgumentException', 'text cannot be null')
        if _is_char_array(text):
            index, count = int(arguments[0]), int(arguments[1])
            if (index | count) < 0 or index + count > len(text):
                raise _exc('java.lang.ArrayIndexOutOfBoundsException')
            if len(text) == 0 or count == 0:
                return 0.0
            units = _units(text)
            return float32(math.ceil(self._with_edges(lambda: self._measure(units, index, index + count, None))))
        units = _units(text)
        start, end = (int(arguments[0]), int(arguments[1])) if arguments else (0, len(units))
        if (start | end | (end - start) | (len(units) - end)) < 0:
            raise _exc('java.lang.IndexOutOfBoundsException')
        if len(units) == 0 or start == end:
            return 0.0
        return float32(math.ceil(self._with_edges(lambda: self._measure(units, start, end, None))))

    def _break(self, units, start, end, forwards, max_width, measured):
        engine = _text_engine()
        if not self.mHasCompatScaling:
            return engine.break_text(self, units, start, end, forwards, max_width, measured)
        old = self.getTextSize()
        self.setTextSize(float32(old * self.mCompatScaling))
        try:
            result = engine.break_text(self, units, start, end, forwards, float32(max_width * self.mCompatScaling), measured)
        finally:
            self.setTextSize(old)
        if measured is not None:
            measured[0] = float32(float(measured[0]) * self.mInvCompatScaling)
        return result

    def breakText(self, text, *arguments):
        if text is None:
            raise _exc('java.lang.IllegalArgumentException', 'text cannot be null')
        if _is_char_array(text):
            index, count, max_width, measured = int(arguments[0]), int(arguments[1]), float32(arguments[2]), arguments[3]
            if index < 0 or len(text) - index < abs(count):
                raise _exc('java.lang.ArrayIndexOutOfBoundsException')
            if len(text) == 0 or count == 0:
                return 0
            units = _units(text)
            if count < 0:
                return self._break(units, index, index - count, False, max_width, measured)
            return self._break(units, index, index + count, True, max_width, measured)
        units = _units(text)
        if len(arguments) == 3:
            forwards, max_width, measured = bool(arguments[0]), float32(arguments[1]), arguments[2]
            if len(units) == 0:
                return 0
            return self._break(units, 0, len(units), forwards, max_width, measured)
        start, end, forwards, max_width, measured = int(arguments[0]), int(arguments[1]), bool(arguments[2]), float32(arguments[3]), arguments[4]
        if (start | end | (end - start) | (len(units) - end)) < 0:
            raise _exc('java.lang.IndexOutOfBoundsException')
        if len(units) == 0 or start == end:
            return 0
        return self._break(units, start, end, forwards, max_width, measured)

    def getTextWidths(self, text, *arguments):
        if text is None:
            raise _exc('java.lang.IllegalArgumentException', 'text cannot be null')
        if _is_char_array(text):
            index, count, widths = int(arguments[0]), int(arguments[1]), arguments[2]
            if widths is None:
                raise _npe('Attempt to get length of null array')
            if (index | count) < 0 or index + count > len(text) or count > len(widths):
                raise _exc('java.lang.ArrayIndexOutOfBoundsException')
            if len(text) == 0 or count == 0:
                return 0
            units = _units(text)
            self._with_edges(lambda: self._measure(units, index, index + count, widths))
            return count
        units = _units(text)
        if len(arguments) == 1:
            start, end, widths = 0, len(units), arguments[0]
        else:
            start, end, widths = int(arguments[0]), int(arguments[1]), arguments[2]
        if (start | end | (end - start) | (len(units) - end)) < 0:
            raise _exc('java.lang.IndexOutOfBoundsException')
        if widths is None:
            raise _npe('Attempt to get length of null array')
        if end - start > len(widths):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        if len(units) == 0 or start == end:
            return 0
        self._with_edges(lambda: self._measure(units, start, end, widths))
        return end - start

    def getTextRunAdvances(self, text, index, count, context_index, context_count, is_rtl, advances, advances_index):
        if text is None:
            raise _exc('java.lang.IllegalArgumentException', 'text cannot be null')
        index, count, context_index, context_count, advances_index = (int(value) for value in (index, count, context_index, context_count, advances_index))
        if (index | count | context_index | context_count | advances_index | (index - context_index) | (context_count - count)
                | ((context_index + context_count) - (index + count)) | (len(text) - (context_index + context_count))
                | (0 if advances is None else (len(advances) - (advances_index + count)))) < 0:
            raise _exc('java.lang.IndexOutOfBoundsException')
        if len(text) == 0 or count == 0:
            return 0.0
        units = _units(text)
        engine = _text_engine()

        def measure():
            values = [0.0] * count if advances is not None else None
            total = engine.advances(self, units, index, index + count, context_index, context_index + context_count,
                                    Paint.BIDI_FORCE_RTL if is_rtl else Paint.BIDI_FORCE_LTR, values, 0)
            return total, values
        (total, values), scale = self._scaled(measure)
        if advances is not None:
            for offset, value in enumerate(values):
                advances[advances_index + offset] = float32(float32(value) * scale) if scale != 1.0 else float32(value)
        return float32(total) if scale == 1.0 else float32(float32(total) * scale)

    def getTextRunCursor(self, text, context_start, context_end, is_rtl, offset, cursor_opt):
        if text is None:
            raise _npe()
        units = _units(text)
        context_start, context_end, offset, cursor_opt = int(context_start), int(context_end), int(offset), int(cursor_opt)
        if _is_char_array(text):
            context_end = context_start + context_end
        if (context_start | context_end | offset | (context_end - context_start) | (offset - context_start) | (context_end - offset)
                | (len(units) - context_end) | cursor_opt) < 0 or cursor_opt > Paint.CURSOR_AT:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return _text_engine().run_cursor(self, units, context_start, context_end, bool(is_rtl), offset, cursor_opt)

    def getTextPath(self, text, *arguments):
        if text is None:
            raise _npe('Attempt to get length of null array')
        if _is_char_array(text):
            index, count, x, y, path = int(arguments[0]), int(arguments[1]), float32(arguments[2]), float32(arguments[3]), arguments[4]
            if (index | count) < 0 or index + count > len(text):
                raise _exc('java.lang.ArrayIndexOutOfBoundsException')
            start, end = index, index + count
        else:
            start, end, x, y, path = int(arguments[0]), int(arguments[1]), float32(arguments[2]), float32(arguments[3]), arguments[4]
            if (start | end | (end - start) | (len(_units(text)) - end)) < 0:
                raise _exc('java.lang.IndexOutOfBoundsException')
        if path is None:
            raise _npe("Attempt to invoke virtual method 'long android.graphics.Path.mutateNI()' on a null object reference")
        units = _units(text)
        segments = _text_engine().text_path(self, units, start, end, float(x), float(y), self.mBidiFlags)
        path.set_segments(segments, 0)

    def getTextBounds(self, text, *arguments):
        if text is None:
            raise _npe('Attempt to get length of null array')
        if _is_char_array(text):
            index, count, bounds = int(arguments[0]), int(arguments[1]), arguments[2]
            if (index | count) < 0 or index + count > len(text):
                raise _exc('java.lang.ArrayIndexOutOfBoundsException')
            start, end = index, index + count
        else:
            start, end, bounds = int(arguments[0]), int(arguments[1]), arguments[2]
            if (start | end | (end - start) | (len(_units(text)) - end)) < 0:
                raise _exc('java.lang.IndexOutOfBoundsException')
        if bounds is None:
            raise _npe('need bounds Rect')
        units = _units(text)
        left, top, right, bottom = _text_engine().text_bounds(self, units, start, end)
        bounds.set(left, top, right, bottom)

    def hasGlyph(self, string):
        if string is None:
            raise _npe()
        return _text_engine().has_glyph(self, utf16(string))

    def getRunAdvance(self, text, start, end, context_start, context_end, is_rtl, offset):
        if text is None:
            raise _exc('java.lang.IllegalArgumentException', 'text cannot be null')
        units = _units(text)
        start, end, context_start, context_end, offset = (int(value) for value in (start, end, context_start, context_end, offset))
        if (context_start | start | offset | end | context_end | (start - context_start) | (offset - start) | (end - offset)
                | (context_end - end) | (len(units) - context_end)) < 0:
            raise _exc('java.lang.IndexOutOfBoundsException')
        if end == start:
            return 0.0
        return float32(_text_engine().run_advance(self, units, start, end, context_start, context_end, bool(is_rtl), offset))

    def getRunCharacterAdvance(self, text, start, end, context_start, context_end, is_rtl, offset, advances, advances_index, *extra):
        draw_bounds, run_info = extra if extra else (None, None)
        if text is None:
            raise _exc('java.lang.IllegalArgumentException', 'text cannot be null')
        units = _units(text)
        start, end, context_start, context_end, offset, advances_index = (int(value) for value in (start, end, context_start, context_end, offset,
                                                                                                   advances_index))
        length = len(units)
        if context_start < 0 or context_end > length:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Invalid Context Range: %d, %d must be in 0, %d' % (context_start, context_end, length))
        if start < context_start or context_end < end:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Invalid start/end range: %d, %d must be in %d, %d' % (start, end, context_start, context_end))
        if offset < start or end < offset:
            raise _exc('java.lang.IndexOutOfBoundsException', 'Invalid offset position: %d must be in %d, %d' % (offset, start, end))
        if advances is not None and len(advances) < advances_index - start + end:
            raise _exc('java.lang.IndexOutOfBoundsException', "Given array doesn't have enough space to receive the result, advances.length: %d "
                                                              "advanceIndex: %d needed space: %d" % (len(advances), advances_index, offset - start))
        if end == start:
            if run_info is not None and _is_char_array(text):
                run_info.setClusterCount(0)
            return 0.0
        advance, bounds, clusters = _text_engine().run_character_advance(self, units, start, end, context_start, context_end, bool(is_rtl), offset,
                                                                        advances, advances_index)
        if draw_bounds is not None:
            draw_bounds.set(*bounds)
        if run_info is not None:
            run_info.setClusterCount(clusters)
        return float32(advance)

    def getOffsetForAdvance(self, text, start, end, context_start, context_end, is_rtl, advance):
        if text is None:
            raise _exc('java.lang.IllegalArgumentException', 'text cannot be null')
        units = _units(text)
        start, end, context_start, context_end = (int(value) for value in (start, end, context_start, context_end))
        if (context_start | start | end | context_end | (start - context_start) | (end - start) | (context_end - end) | (len(units) - context_end)) < 0:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return _text_engine().offset_for_advance(self, units, start, end, context_start, context_end, bool(is_rtl), float(float32(advance)))

    def equalsForTextMeasurement(self, other):
        if other is None:
            raise _npe("Attempt to read from field 'long android.graphics.Paint.mNativePaint' on a null object reference")
        if self is other:
            return True
        from onegram.emulation.android_graphics_text_typeface import resolve
        keys = ('_native_text_size', '_native_text_scale_x', '_native_text_skew_x', '_native_letter_spacing', '_native_word_spacing',
                '_native_family_variant', 'mFontFeatureSettings', 'mFontVariationSettings', '_native_start_hyphen', '_native_end_hyphen',
                '_native_hinting')
        if any(getattr(self, key) != getattr(other, key) for key in keys):
            return False
        if not resolve(self.mTypeface).equals(resolve(other.mTypeface)):
            return False
        mask = FAKE_BOLD_TEXT_FLAG | LINEAR_TEXT_FLAG | SUBPIXEL_TEXT_FLAG | EMBEDDED_BITMAP_TEXT_FLAG | ANTI_ALIAS_FLAG | AUTO_HINTING_TEXT_FLAG
        return (self.getFlags() & mask) == (other.getFlags() & mask) and self.mLocales.toLanguageTags() == other.mLocales.toLanguageTags()
