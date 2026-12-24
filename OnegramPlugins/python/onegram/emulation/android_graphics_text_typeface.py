import itertools
import threading
from collections import OrderedDict

from onegram import jcollections, jvm
from onegram.emulation import android_graphics_text_fonts as fonts
from onegram.emulation.android_graphics_text_fonts import Font, FontCollection, FontFamily, FontStyle
from onegram.emulation.java_lang_core import float_string
from onegram.jvm import JavaObject, java_class

NORMAL = 0
BOLD = 1
ITALIC = 2
BOLD_ITALIC = 3
STYLE_MASK = 0x03
RESOLVE_BY_FONT_TABLE = -1
DEFAULT_FAMILY = 'sans-serif'
MAX_CUSTOM_FALLBACK = 64
_ids = itertools.count(0x7a5c0000, 0x40)
_system_lock = threading.RLock()
_styled_lock = threading.Lock()
_weight_lock = threading.Lock()
_dynamic_lock = threading.Lock()
_styled_cache = {}
_weight_cache = {}
_dynamic_cache = OrderedDict()
_DYNAMIC_CACHE_SIZE = 16
_LAZY_STATICS = ('DEFAULT', 'DEFAULT_BOLD', 'SANS_SERIF', 'SERIF', 'MONOSPACE', 'sDefaults', 'sDefaultTypeface', 'sSystemFontMap')


def _exc(name, message=None):
    return jcollections._exc(name, message)


class NativeTypeface(object):
    __slots__ = ('collection', 'base_weight', 'api_style', 'weight', 'italic', 'identity')

    def __init__(self, collection, base_weight, api_style, weight, italic):
        self.collection = collection
        self.base_weight = base_weight
        self.api_style = api_style
        self.weight = max(1, min(1000, weight))
        self.italic = bool(italic)
        self.identity = next(_ids)


def _api_style(weight, italic):
    if weight >= 600:
        return BOLD_ITALIC if italic else BOLD
    return ITALIC if italic else NORMAL


def _relative(base_weight, style):
    weight = base_weight + (300 if style & BOLD else 0)
    return weight, bool(style & ITALIC)


def create_relative(source, style):
    weight, italic = _relative(source.base_weight, style)
    return NativeTypeface(source.collection, source.base_weight, style, weight, italic)


def create_absolute(base, weight, italic):
    return NativeTypeface(base.collection, base.base_weight, _api_style(weight, italic), weight, italic)


def create_with_variation(source, variations):
    collection = source.collection.with_variation(variations) or source.collection
    return NativeTypeface(collection, source.base_weight, source.api_style, source.weight, source.italic)


def create_with_base_weight(source, weight):
    resolved_weight, italic = _relative(weight, source.api_style)
    return NativeTypeface(source.collection, weight, source.api_style, resolved_weight, italic)


def create_from_families(families, weight, italic, fallback, system_fallback):
    if fallback is None:
        collection = FontCollection(families, system_fallback)
    else:
        collection = fallback.collection.with_families(families)
    if weight == RESOLVE_BY_FONT_TABLE or italic == RESOLVE_BY_FONT_TABLE:
        if families:
            font = families[0].closest_match(400, False).font
            font_weight, font_italic = font.source.sfnt.analyze_style()
        else:
            font_weight, font_italic = 400, False
        if weight == RESOLVE_BY_FONT_TABLE:
            weight = font_weight
        if italic == RESOLVE_BY_FONT_TABLE:
            italic = 1 if font_italic else 0
    if weight < 0:
        weight = 400
    return NativeTypeface(collection, weight, _api_style(weight, italic == 1), weight, italic == 1)


class _TypefaceType(type(JavaObject)):
    def __getattr__(cls, name):
        if name in _LAZY_STATICS:
            _ensure_system_font_map()
            return type.__getattribute__(cls, name)
        raise AttributeError(name)


def _ensure_system_font_map():
    if 'DEFAULT' in Typeface.__dict__:
        return
    with _system_lock:
        if 'DEFAULT' not in Typeface.__dict__:
            Typeface.loadPreinstalledSystemFontMap()


@java_class('android.graphics.Typeface$Builder')
class TypefaceBuilder(JavaObject):
    NORMAL_WEIGHT = 400
    BOLD_WEIGHT = 700

    def __init__(self, *arguments):
        from onegram.emulation.java_io import File, FileDescriptor
        self.mFallbackFamilyName = None
        self.mWeight = RESOLVE_BY_FONT_TABLE
        self.mItalic = RESOLVE_BY_FONT_TABLE
        self.mAssetManager = None
        self.mPath = None
        first = arguments[0]
        if len(arguments) == 1:
            if isinstance(first, FileDescriptor):
                self.mFontBuilder = Font.Builder(first)
                return
            if isinstance(first, str):
                first = File(first)
            self.mFontBuilder = Font.Builder(first)
            return
        manager, path = arguments[0], arguments[1]
        is_asset = bool(arguments[2]) if len(arguments) > 2 else True
        cookie = int(arguments[3]) if len(arguments) > 3 else 0
        self.mFontBuilder = Font.Builder(manager, path, is_asset, cookie)
        self.mAssetManager = manager
        self.mPath = path

    def _builder(self):
        if self.mFontBuilder is None:
            raise _exc('java.lang.NullPointerException')
        return self.mFontBuilder

    def setWeight(self, weight):
        self.mWeight = int(weight)
        self._builder().setWeight(weight)
        return self

    def setItalic(self, italic):
        self.mItalic = FontStyle.FONT_SLANT_ITALIC if italic else FontStyle.FONT_SLANT_UPRIGHT
        self._builder().setSlant(self.mItalic)
        return self

    def setTtcIndex(self, index):
        self._builder().setTtcIndex(index)
        return self

    def setFontVariationSettings(self, settings):
        self._builder().setFontVariationSettings(settings)
        return self

    def setFallback(self, family_name):
        self.mFallbackFamilyName = family_name
        return self

    @staticmethod
    def _create_asset_uid(manager, path, ttc_index, axes, weight, italic, fallback):
        from onegram.emulation import android_resources
        parts = ['android-', android_resources.PACKAGE, '-', jcollections.jstr(path), '-', str(int(ttc_index)), '-', str(int(weight)), '-',
                 str(int(italic)), '--', jcollections.jstr(fallback), '--']
        if axes is not None:
            for axis in axes:
                parts.append(axis.getTag())
                parts.append('-')
                parts.append(float_string(axis.getStyleValue()))
        return ''.join(parts)

    def _resolve_fallback_typeface(self):
        if self.mFallbackFamilyName is None:
            return None
        base = _system_default_typeface(self.mFallbackFamilyName)
        if self.mWeight == RESOLVE_BY_FONT_TABLE and self.mItalic == RESOLVE_BY_FONT_TABLE:
            return base
        weight = base.mWeight if self.mWeight == RESOLVE_BY_FONT_TABLE else self.mWeight
        italic = bool(base.mStyle & ITALIC) if self.mItalic == RESOLVE_BY_FONT_TABLE else self.mItalic == 1
        return Typeface._create_weight_style(base, weight, italic)

    def build(self):
        if self.mFontBuilder is None:
            return self._resolve_fallback_typeface()
        failures = (jvm.require_class('java.io.IOException')._python_class, jvm.require_class('java.lang.IllegalArgumentException')._python_class)
        try:
            font = self.mFontBuilder.build()
            key = None
            if self.mAssetManager is not None:
                key = TypefaceBuilder._create_asset_uid(self.mAssetManager, self.mPath, font.getTtcIndex(), font.getAxes(), self.mWeight, self.mItalic,
                                                        DEFAULT_FAMILY if self.mFallbackFamilyName is None else self.mFallbackFamilyName)
                with _dynamic_lock:
                    cached = _dynamic_cache.get(key)
                    if cached is not None:
                        _dynamic_cache.move_to_end(key)
                        return cached
            family = FontFamily.Builder(font).build()
            weight = font.getStyle().getWeight() if self.mWeight == RESOLVE_BY_FONT_TABLE else self.mWeight
            slant = font.getStyle().getSlant() if self.mItalic == RESOLVE_BY_FONT_TABLE else self.mItalic
            builder = CustomFallbackBuilder(family).setStyle(FontStyle(weight, slant))
            if self.mFallbackFamilyName is not None:
                builder.setSystemFallback(self.mFallbackFamilyName)
            typeface = builder.build()
            if key is not None:
                _dynamic_put(key, typeface)
            return typeface
        except failures:
            return self._resolve_fallback_typeface()


def _dynamic_put(key, typeface):
    with _dynamic_lock:
        _dynamic_cache[key] = typeface
        _dynamic_cache.move_to_end(key)
        while len(_dynamic_cache) > _DYNAMIC_CACHE_SIZE:
            _dynamic_cache.popitem(last=False)


@java_class('android.graphics.Typeface$CustomFallbackBuilder')
class CustomFallbackBuilder(JavaObject):
    def __init__(self, family):
        if family is None:
            raise _exc('java.lang.NullPointerException')
        self.mFamilies = [family]
        self.mFallbackName = None
        self.mStyle = None

    @staticmethod
    def getMaxCustomFallbackCount():
        return MAX_CUSTOM_FALLBACK

    def setSystemFallback(self, family_name):
        if family_name is None:
            raise _exc('java.lang.NullPointerException')
        self.mFallbackName = family_name
        return self

    def setStyle(self, style):
        self.mStyle = style
        return self

    def addCustomFallback(self, family):
        if family is None:
            raise _exc('java.lang.NullPointerException')
        if len(self.mFamilies) >= MAX_CUSTOM_FALLBACK:
            raise _exc('java.lang.IllegalArgumentException', 'Custom fallback limit exceeded(%d)' % MAX_CUSTOM_FALLBACK)
        self.mFamilies.append(family)
        return self

    def build(self):
        fallback = _system_default_typeface(self.mFallbackName)
        weight = 400 if self.mStyle is None else self.mStyle.getWeight()
        italic = 0 if self.mStyle is None or self.mStyle.getSlant() == FontStyle.FONT_SLANT_UPRIGHT else 1
        return Typeface(create_from_families([family._native for family in self.mFamilies], weight, italic, fallback._native, False), None)


def _system_default_typeface(family_name):
    typeface = Typeface.sSystemFontMap.get(family_name)
    return Typeface.DEFAULT if typeface is None else typeface


@java_class('android.graphics.Typeface')
class Typeface(JavaObject, metaclass=_TypefaceType):
    NORMAL = NORMAL
    BOLD = BOLD
    ITALIC = ITALIC
    BOLD_ITALIC = BOLD_ITALIC
    RESOLVE_BY_FONT_TABLE = RESOLVE_BY_FONT_TABLE
    DEFAULT_FAMILY = DEFAULT_FAMILY
    Builder = TypefaceBuilder
    CustomFallbackBuilder = CustomFallbackBuilder

    def __init__(self, native, system_font_family_name=None):
        if native is None:
            raise _exc('java.lang.RuntimeException', 'native typeface cannot be made')
        self._native = native
        self.mStyle = native.api_style
        self.mWeight = native.weight
        self.mSystemFontFamilyName = system_font_family_name
        self._supported_axes = None

    @property
    def native_instance(self):
        return self._native.identity

    def getWeight(self):
        return self.mWeight

    def getStyle(self):
        return self.mStyle

    def isBold(self):
        return (self.mStyle & BOLD) != 0

    def isItalic(self):
        return (self.mStyle & ITALIC) != 0

    def getSystemFontFamilyName(self):
        return self.mSystemFontFamilyName

    def equals(self, other):
        if other is self:
            return True
        if other is None or type(other) is not type(self):
            return False
        return self.mStyle == other.mStyle and self._native is other._native

    def hashCode(self):
        instance = self._native.identity
        result = 31 * 17 + jcollections._int32(instance ^ (instance >> 32))
        return jcollections._int32(31 * result + self.mStyle)

    def isSupportedAxes(self, axis):
        if self._supported_axes is None:
            self._supported_axes = frozenset(jcollections._int32(tag) for tag in self._native.collection.supported_axes)
        return jcollections._int32(int(axis)) in self._supported_axes

    @staticmethod
    def create(*arguments):
        if len(arguments) == 3:
            family, weight, italic = arguments
            weight = int(weight)
            if weight < 0:
                raise _exc('java.lang.IllegalArgumentException', 'weight is out of range of [0, 1000] (too low)')
            if weight > 1000:
                raise _exc('java.lang.IllegalArgumentException', 'weight is out of range of [0, 1000] (too high)')
            if family is None:
                family = Typeface.sDefaultTypeface
            return Typeface._create_weight_style(family, weight, bool(italic))
        family, style = arguments
        if isinstance(family, str) or family is None:
            family = _system_default_typeface(family)
        return Typeface._create_styled(family, int(style))

    @staticmethod
    def _create_styled(family, style):
        if (style & ~STYLE_MASK) != 0:
            style = NORMAL
        if family is None:
            family = Typeface.sDefaultTypeface
        if family.mStyle == style:
            return family
        key = family._native.identity
        with _styled_lock:
            styles = _styled_cache.setdefault(key, {})
            typeface = styles.get(style)
            if typeface is None:
                typeface = Typeface(create_relative(family._native, style), family.getSystemFontFamilyName())
                styles[style] = typeface
        return typeface

    @staticmethod
    def _create_weight_style(base, weight, italic):
        key = (weight << 1) | (1 if italic else 0)
        with _weight_lock:
            inner = _weight_cache.setdefault(base._native.identity, {})
            typeface = inner.get(key)
            if typeface is None:
                typeface = Typeface(create_absolute(base._native, weight, italic), base.getSystemFontFamilyName())
                inner[key] = typeface
        return typeface

    @staticmethod
    def createFromTypefaceWithVariation(family, axes):
        base = Typeface.DEFAULT if family is None else family
        variations = {axis.getTag(): float(axis.getStyleValue()) for axis in axes}
        return Typeface(create_with_variation(base._native, variations), base.getSystemFontFamilyName())

    @staticmethod
    def defaultFromStyle(style):
        return Typeface.sDefaults[int(style)]

    @staticmethod
    def findFromCache(manager, path):
        key = TypefaceBuilder._create_asset_uid(manager, path, 0, None, RESOLVE_BY_FONT_TABLE, RESOLVE_BY_FONT_TABLE, DEFAULT_FAMILY)
        with _dynamic_lock:
            typeface = _dynamic_cache.get(key)
            if typeface is not None:
                _dynamic_cache.move_to_end(key)
            return typeface

    @staticmethod
    def createFromAsset(manager, path):
        if path is None or manager is None:
            raise _exc('java.lang.NullPointerException')
        typeface = TypefaceBuilder(manager, path).build()
        if typeface is not None:
            return typeface
        try:
            stream = manager.open(path)
            stream.close()
        except jvm.require_class('java.io.IOException')._python_class:
            raise _exc('java.lang.RuntimeException', 'Font asset not found ' + jcollections.jstr(path))
        return Typeface.DEFAULT

    @staticmethod
    def createFromFile(target):
        from onegram.emulation.java_io import File
        if target is None:
            raise _exc('java.lang.NullPointerException')
        if isinstance(target, str):
            target = File(target)
        typeface = TypefaceBuilder(target).build()
        if typeface is not None:
            return typeface
        if not target.exists():
            raise _exc('java.lang.RuntimeException', 'Font asset not found ' + target.getAbsolutePath())
        return Typeface.DEFAULT

    @staticmethod
    def getSystemFontMap():
        return Typeface.sSystemFontMap

    @staticmethod
    def setSystemFontMap(system_font_map):
        with _system_lock:
            font_map = jcollections.HashMap()
            for name in system_font_map.keySet():
                font_map.put(name, system_font_map.get(name))
            type.__setattr__(Typeface, 'sSystemFontMap', font_map)
            if font_map.containsKey(DEFAULT_FAMILY):
                type.__setattr__(Typeface, 'sDefaultTypeface', font_map.get(DEFAULT_FAMILY))
            default = Typeface.sDefaultTypeface
            values = {
                'DEFAULT': Typeface._create_styled(default, NORMAL),
                'DEFAULT_BOLD': Typeface._create_styled(default, BOLD),
                'SANS_SERIF': Typeface.create('sans-serif', NORMAL),
                'SERIF': Typeface.create('serif', NORMAL),
                'MONOSPACE': Typeface.create('monospace', NORMAL),
            }
            type.__setattr__(Typeface, 'sDefaults', jvm.array_type('android.graphics.Typeface')(
                [values['DEFAULT'], values['DEFAULT_BOLD'], Typeface._create_styled(default, ITALIC), Typeface._create_styled(default, BOLD_ITALIC)]))
            for name, value in values.items():
                type.__setattr__(Typeface, name, value)

    @staticmethod
    def loadPreinstalledSystemFontMap():
        families, _all_fonts = fonts.system_font_config()
        font_map = jcollections.HashMap()
        for name, family in families.items():
            font_map.put(name, Typeface(create_from_families([family], RESOLVE_BY_FONT_TABLE, RESOLVE_BY_FONT_TABLE, None, True), name))
        for name, original, weight in fonts.SYSTEM_ALIASES:
            if font_map.containsKey(name):
                continue
            base = font_map.get(original)
            if base is None:
                continue
            font_map.put(name, base if weight == 400 else Typeface(create_with_base_weight(base._native, weight), name))
        Typeface.setSystemFontMap(font_map)


def resolve(typeface):
    return Typeface.DEFAULT if typeface is None else typeface


def supports_axes(typeface, axes):
    target = resolve(typeface)
    return any(target.isSupportedAxes(axis.getOpenTypeTagValue()) for axis in axes or ())

