import itertools
import math
import weakref

from onegram import jcollections, jvm
from onegram.emulation.android_text import ParcelableSpan, TextUtils
from onegram.emulation.java_lang_core import float_string, float32
from onegram.jvm import JavaObject, java_class, java_interface

_FONT_WEIGHT_ADJUSTMENT_UNDEFINED = 2147483647
_FONT_WEIGHT_MIN = 1
_FONT_WEIGHT_MAX = 1000
_FONT_WEIGHT_UNSPECIFIED = -1


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _typeface():
    from onegram.emulation.android_graphics_text_typeface import Typeface
    return Typeface


def _is_parcel(value):
    if value is None or isinstance(value, (int, float, str)):
        return False
    parcel = jvm.find_class('android.os.Parcel')
    return parcel is not None and parcel.isInstance(value)


def _hex8(value):
    return '%08X' % (int(value) & 0xffffffff)


class _ParcelableSpanBase(ParcelableSpan):
    def getSpanTypeId(self):
        return self.getSpanTypeIdInternal()

    def describeContents(self):
        return 0

    def writeToParcel(self, destination, flags):
        self.writeToParcelInternal(destination, flags)


@java_interface('android.text.style.UpdateAppearance')
class UpdateAppearance(JavaObject):
    pass


@java_interface('android.text.style.UpdateLayout')
class UpdateLayout(UpdateAppearance):
    pass


@java_interface('android.text.style.ParagraphStyle')
class ParagraphStyle(JavaObject):
    pass


@java_interface('android.text.style.WrapTogetherSpan')
class WrapTogetherSpan(ParagraphStyle):
    pass


@java_class('android.text.style.CharacterStyle')
class CharacterStyle(JavaObject):
    def updateDrawState(self, paint):
        raise _exc('java.lang.AbstractMethodError', 'updateDrawState')

    @staticmethod
    def wrap(style):
        if isinstance(style, MetricAffectingSpan):
            return _MetricAffectingPassthrough(style)
        return _CharacterStylePassthrough(style)

    def getUnderlying(self):
        return self


@java_class('android.text.style.CharacterStyle$Passthrough')
class _CharacterStylePassthrough(CharacterStyle):
    def __init__(self, style):
        self._style = style

    def updateDrawState(self, paint):
        self._style.updateDrawState(paint)

    def getUnderlying(self):
        return self._style.getUnderlying()


@java_class('android.text.style.MetricAffectingSpan')
class MetricAffectingSpan(CharacterStyle, UpdateLayout):
    def updateMeasureState(self, paint):
        raise _exc('java.lang.AbstractMethodError', 'updateMeasureState')

    def getUnderlying(self):
        return self


@java_class('android.text.style.MetricAffectingSpan$Passthrough')
class _MetricAffectingPassthrough(MetricAffectingSpan):
    def __init__(self, style):
        self._style = style

    def updateDrawState(self, paint):
        self._style.updateDrawState(paint)

    def updateMeasureState(self, paint):
        self._style.updateMeasureState(paint)

    def getUnderlying(self):
        return self._style.getUnderlying()


MetricAffectingSpan.Passthrough = _MetricAffectingPassthrough


@java_class('android.text.style.ForegroundColorSpan')
class ForegroundColorSpan(CharacterStyle, UpdateAppearance, _ParcelableSpanBase):
    def __init__(self, source):
        self._color = jcollections._int32(source.readInt() if _is_parcel(source) else int(source))

    def getSpanTypeIdInternal(self):
        return TextUtils.FOREGROUND_COLOR_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(self._color)

    def getForegroundColor(self):
        return self._color

    def updateDrawState(self, paint):
        paint.setColor(self._color)

    def toString(self):
        return 'ForegroundColorSpan{color=#' + _hex8(self._color) + '}'


@java_class('android.text.style.BackgroundColorSpan')
class BackgroundColorSpan(CharacterStyle, UpdateAppearance, _ParcelableSpanBase):
    def __init__(self, source):
        self._color = jcollections._int32(source.readInt() if _is_parcel(source) else int(source))

    def getSpanTypeIdInternal(self):
        return TextUtils.BACKGROUND_COLOR_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(self._color)

    def getBackgroundColor(self):
        return self._color

    def updateDrawState(self, paint):
        paint.bgColor = self._color

    def toString(self):
        return 'BackgroundColorSpan{color=#' + _hex8(self._color) + '}'


def _apply_style(paint, style, weight_adjustment):
    typeface_class = _typeface()
    old = paint.getTypeface()
    old_style = 0 if old is None else old.getStyle()
    want = old_style | style
    typeface = typeface_class.defaultFromStyle(want) if old is None else typeface_class.create(old, want)
    if style & typeface_class.BOLD:
        if weight_adjustment != 0 and weight_adjustment != _FONT_WEIGHT_ADJUSTMENT_UNDEFINED:
            weight = min(max(typeface.getWeight() + weight_adjustment, _FONT_WEIGHT_MIN), _FONT_WEIGHT_MAX)
            typeface = typeface_class.create(typeface, weight, (want & typeface_class.ITALIC) != 0)
    fake = want & ~typeface.getStyle()
    if fake & typeface_class.BOLD:
        paint.setFakeBoldText(True)
    if fake & typeface_class.ITALIC:
        paint.setTextSkewX(-0.25)
    paint.setTypeface(typeface)


@java_class('android.text.style.StyleSpan')
class StyleSpan(MetricAffectingSpan, _ParcelableSpanBase):
    def __init__(self, *arguments):
        if len(arguments) == 1 and _is_parcel(arguments[0]):
            self._style = arguments[0].readInt()
            self._weight_adjustment = arguments[0].readInt()
        else:
            self._style = int(arguments[0])
            self._weight_adjustment = int(arguments[1]) if len(arguments) > 1 else _FONT_WEIGHT_ADJUSTMENT_UNDEFINED

    def getSpanTypeIdInternal(self):
        return TextUtils.STYLE_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(self._style)
        destination.writeInt(self._weight_adjustment)

    def getStyle(self):
        return self._style

    def getFontWeightAdjustment(self):
        return self._weight_adjustment

    def updateDrawState(self, paint):
        _apply_style(paint, self._style, self._weight_adjustment)

    def updateMeasureState(self, paint):
        _apply_style(paint, self._style, self._weight_adjustment)

    def toString(self):
        return 'StyleSpan{style=%d, fontWeightAdjustment=%d}' % (self._style, self._weight_adjustment)


@java_class('android.text.style.TypefaceSpan')
class TypefaceSpan(MetricAffectingSpan, _ParcelableSpanBase):
    def __init__(self, source):
        if _is_parcel(source):
            self._family = source.readString()
            self._typeface = None
        elif source is None or isinstance(source, str):
            self._family = source
            self._typeface = None
        else:
            self._family = None
            self._typeface = source

    def getSpanTypeIdInternal(self):
        return TextUtils.TYPEFACE_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeString(self._family)

    def getFamily(self):
        return self._family

    def getTypeface(self):
        return self._typeface

    def updateDrawState(self, paint):
        self._update_typeface(paint)

    def updateMeasureState(self, paint):
        self._update_typeface(paint)

    def _update_typeface(self, paint):
        if self._typeface is not None:
            paint.setTypeface(self._typeface)
        elif self._family is not None:
            typeface_class = _typeface()
            old = paint.getTypeface()
            style = typeface_class.NORMAL if old is None else old.getStyle()
            styled = typeface_class.create(self._family, style)
            fake = style & ~styled.getStyle()
            if fake & typeface_class.BOLD:
                paint.setFakeBoldText(True)
            if fake & typeface_class.ITALIC:
                paint.setTextSkewX(-0.25)
            paint.setTypeface(styled)

    def toString(self):
        return "TypefaceSpan{family='%s', typeface=%s}" % (jcollections.jstr(self._family), jcollections.jstr(self._typeface))


@java_class('android.text.style.RelativeSizeSpan')
class RelativeSizeSpan(MetricAffectingSpan, _ParcelableSpanBase):
    def __init__(self, source):
        self._proportion = float32(source.readFloat() if _is_parcel(source) else source)

    def getSpanTypeIdInternal(self):
        return TextUtils.RELATIVE_SIZE_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeFloat(self._proportion)

    def getSizeChange(self):
        return self._proportion

    def updateDrawState(self, paint):
        paint.setTextSize(float32(paint.getTextSize() * self._proportion))

    def updateMeasureState(self, paint):
        paint.setTextSize(float32(paint.getTextSize() * self._proportion))

    def toString(self):
        return 'RelativeSizeSpan{proportion=' + float_string(self._proportion) + '}'


@java_class('android.text.style.AbsoluteSizeSpan')
class AbsoluteSizeSpan(MetricAffectingSpan, _ParcelableSpanBase):
    def __init__(self, source, *dip):
        if _is_parcel(source):
            self._size = source.readInt()
            self._dip = source.readInt() != 0
        else:
            self._size = int(source)
            self._dip = bool(dip[0]) if dip else False

    def getSpanTypeIdInternal(self):
        return TextUtils.ABSOLUTE_SIZE_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(self._size)
        destination.writeInt(1 if self._dip else 0)

    def getSize(self):
        return self._size

    def getDip(self):
        return self._dip

    def _apply(self, paint):
        if self._dip:
            paint.setTextSize(float32(self._size * paint.density))
        else:
            paint.setTextSize(self._size)

    def updateDrawState(self, paint):
        self._apply(paint)

    def updateMeasureState(self, paint):
        self._apply(paint)

    def toString(self):
        return 'AbsoluteSizeSpan{size=%d, isDip=%s}' % (self._size, 'true' if self._dip else 'false')


@java_class('android.text.style.ScaleXSpan')
class ScaleXSpan(MetricAffectingSpan, _ParcelableSpanBase):
    def __init__(self, source):
        self._proportion = float32(source.readFloat() if _is_parcel(source) else source)

    def getSpanTypeIdInternal(self):
        return TextUtils.SCALE_X_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeFloat(self._proportion)

    def getScaleX(self):
        return self._proportion

    def updateDrawState(self, paint):
        paint.setTextScaleX(float32(paint.getTextScaleX() * self._proportion))

    def updateMeasureState(self, paint):
        paint.setTextScaleX(float32(paint.getTextScaleX() * self._proportion))

    def toString(self):
        return 'ScaleXSpan{scaleX=' + float_string(self._proportion) + '}'


@java_class('android.text.style.UnderlineSpan')
class UnderlineSpan(CharacterStyle, UpdateAppearance, _ParcelableSpanBase):
    def __init__(self, *source):
        pass

    def getSpanTypeIdInternal(self):
        return TextUtils.UNDERLINE_SPAN

    def writeToParcelInternal(self, destination, flags):
        pass

    def updateDrawState(self, paint):
        paint.setUnderlineText(True)

    def toString(self):
        return 'UnderlineSpan{}'


@java_class('android.text.style.StrikethroughSpan')
class StrikethroughSpan(CharacterStyle, UpdateAppearance, _ParcelableSpanBase):
    def __init__(self, *source):
        pass

    def getSpanTypeIdInternal(self):
        return TextUtils.STRIKETHROUGH_SPAN

    def writeToParcelInternal(self, destination, flags):
        pass

    def updateDrawState(self, paint):
        paint.setStrikeThruText(True)

    def toString(self):
        return 'StrikethroughSpan{}'


@java_class('android.text.style.SuperscriptSpan')
class SuperscriptSpan(MetricAffectingSpan, _ParcelableSpanBase):
    def __init__(self, *source):
        pass

    def getSpanTypeIdInternal(self):
        return TextUtils.SUPERSCRIPT_SPAN

    def writeToParcelInternal(self, destination, flags):
        pass

    def updateDrawState(self, paint):
        paint.baselineShift += int(paint.ascent() / 2)

    def updateMeasureState(self, paint):
        paint.baselineShift += int(paint.ascent() / 2)

    def toString(self):
        return 'SuperscriptSpan{}'


@java_class('android.text.style.SubscriptSpan')
class SubscriptSpan(MetricAffectingSpan, _ParcelableSpanBase):
    def __init__(self, *source):
        pass

    def getSpanTypeIdInternal(self):
        return TextUtils.SUBSCRIPT_SPAN

    def writeToParcelInternal(self, destination, flags):
        pass

    def updateDrawState(self, paint):
        paint.baselineShift -= int(paint.ascent() / 2)

    def updateMeasureState(self, paint):
        paint.baselineShift -= int(paint.ascent() / 2)

    def toString(self):
        return 'SubscriptSpan{}'


_CLICKABLE_IDS = itertools.count()


@java_class('android.text.style.ClickableSpan')
class ClickableSpan(CharacterStyle, UpdateAppearance):
    _id = None

    def __init__(self, *arguments):
        self._id = next(_CLICKABLE_IDS)

    def onClick(self, widget):
        raise _exc('java.lang.AbstractMethodError', 'onClick')

    def updateDrawState(self, paint):
        paint.setColor(paint.linkColor)
        paint.setUnderlineText(True)

    def getId(self):
        if self._id is None:
            self._id = next(_CLICKABLE_IDS)
        return self._id

    def toString(self):
        return 'ClickableSpan{}'


@java_class('android.text.style.URLSpan')
class URLSpan(ClickableSpan, _ParcelableSpanBase):
    def __init__(self, source):
        ClickableSpan.__init__(self)
        self._url = source.readString() if _is_parcel(source) else source

    def getSpanTypeIdInternal(self):
        return TextUtils.URL_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeString(self._url)

    def getURL(self):
        return self._url

    def onClick(self, widget):
        uri = jvm.python_class('android.net.Uri').parse(self.getURL())
        context = widget.getContext()
        intent_class = jvm.python_class('android.content.Intent')
        intent = intent_class(intent_class.ACTION_VIEW, uri)
        intent.putExtra('com.android.browser.application_id', context.getPackageName())
        try:
            context.startActivity(intent)
        except jvm.python_class('android.content.ActivityNotFoundException'):
            jvm.python_class('android.util.Log').w('URLSpan', 'Activity was not found for intent, ' + intent.toString())

    def toString(self):
        return "URLSpan{URL='%s'}" % jcollections.jstr(self._url)


@java_class('android.text.style.ReplacementSpan')
class ReplacementSpan(MetricAffectingSpan):
    _content_description = None

    def __init__(self, *arguments):
        self._content_description = None

    def getSize(self, paint, text, start, end, metrics):
        raise _exc('java.lang.AbstractMethodError', 'getSize')

    def draw(self, canvas, text, start, end, x, top, y, bottom, paint):
        raise _exc('java.lang.AbstractMethodError', 'draw')

    def getContentDescription(self):
        return self._content_description

    def setContentDescription(self, description):
        self._content_description = description

    def updateMeasureState(self, paint):
        pass

    def updateDrawState(self, paint):
        pass


@java_class('android.text.style.DynamicDrawableSpan')
class DynamicDrawableSpan(ReplacementSpan):
    ALIGN_BOTTOM = 0
    ALIGN_BASELINE = 1
    ALIGN_CENTER = 2
    mVerticalAlignment = ALIGN_BOTTOM
    _drawable_reference = None

    def __init__(self, *alignment):
        ReplacementSpan.__init__(self)
        self.mVerticalAlignment = int(alignment[0]) if alignment else DynamicDrawableSpan.ALIGN_BOTTOM
        self._drawable_reference = None

    def getVerticalAlignment(self):
        return self.mVerticalAlignment

    def getDrawable(self):
        raise _exc('java.lang.AbstractMethodError', 'getDrawable')

    def getSize(self, paint, text, start, end, metrics):
        drawable = self._get_cached_drawable()
        rect = drawable.getBounds()
        if metrics is not None:
            metrics.ascent = -rect.bottom
            metrics.descent = 0
            metrics.top = metrics.ascent
            metrics.bottom = 0
        return rect.right

    def draw(self, canvas, text, start, end, x, top, y, bottom, paint):
        drawable = self._get_cached_drawable()
        canvas.save()
        translate_y = bottom - drawable.getBounds().bottom
        if self.mVerticalAlignment == DynamicDrawableSpan.ALIGN_BASELINE:
            translate_y -= paint.getFontMetricsInt().descent
        elif self.mVerticalAlignment == DynamicDrawableSpan.ALIGN_CENTER:
            translate_y = top + _java_div(bottom - top, 2) - _java_div(drawable.getBounds().height(), 2)
        canvas.translate(x, translate_y)
        drawable.draw(canvas)
        canvas.restore()

    def _get_cached_drawable(self):
        reference = self._drawable_reference
        drawable = reference() if reference is not None else None
        if drawable is None:
            drawable = self.getDrawable()
            self._drawable_reference = weakref.ref(drawable) if drawable is not None else None
        return drawable

    def toString(self):
        return 'DynamicDrawableSpan{verticalAlignment=%d, drawable=%s}' % (self.getVerticalAlignment(), jcollections.jstr(self.getDrawable()))


def _java_div(value, divisor):
    return int(value / divisor)


@java_class('android.text.style.ImageSpan')
class ImageSpan(DynamicDrawableSpan):
    def __init__(self, *arguments):
        from onegram.emulation.android_graphics_bitmap import Bitmap
        from onegram.emulation.android_graphics_drawable import Drawable
        bitmap_class = Bitmap.__javaclass__
        drawable_class = Drawable.__javaclass__
        uri_class = jvm.require_class('android.net.Uri')
        self._drawable = None
        self._content_uri = None
        self._resource_id = 0
        self._context = None
        self._source = None
        first = arguments[0]
        if bitmap_class.isInstance(first):
            alignment = int(arguments[1]) if len(arguments) > 1 else DynamicDrawableSpan.ALIGN_BOTTOM
            self._init_bitmap(None, first, alignment)
        elif drawable_class.isInstance(first):
            if len(arguments) > 1 and isinstance(arguments[1], str):
                DynamicDrawableSpan.__init__(self, int(arguments[2]) if len(arguments) > 2 else DynamicDrawableSpan.ALIGN_BOTTOM)
                self._source = arguments[1]
            else:
                DynamicDrawableSpan.__init__(self, int(arguments[1]) if len(arguments) > 1 else DynamicDrawableSpan.ALIGN_BOTTOM)
            self._drawable = first
        else:
            second = arguments[1]
            alignment = int(arguments[2]) if len(arguments) > 2 else DynamicDrawableSpan.ALIGN_BOTTOM
            if bitmap_class.isInstance(second):
                self._init_bitmap(first, second, alignment)
            elif uri_class.isInstance(second):
                DynamicDrawableSpan.__init__(self, alignment)
                self._context = first
                self._content_uri = second
                self._source = second.toString()
            else:
                DynamicDrawableSpan.__init__(self, alignment)
                self._context = first
                self._resource_id = int(second)

    def _init_bitmap(self, context, bitmap, alignment):
        DynamicDrawableSpan.__init__(self, alignment)
        self._context = context
        bitmap_drawable = jvm.python_class('android.graphics.drawable.BitmapDrawable')
        self._drawable = bitmap_drawable(context.getResources(), bitmap) if context is not None else bitmap_drawable(bitmap)
        width = self._drawable.getIntrinsicWidth()
        height = self._drawable.getIntrinsicHeight()
        self._drawable.setBounds(0, 0, width if width > 0 else 0, height if height > 0 else 0)

    def getDrawable(self):
        drawable = None
        log = jvm.python_class('android.util.Log')
        if self._drawable is not None:
            drawable = self._drawable
        elif self._content_uri is not None:
            try:
                stream = self._context.getContentResolver().openInputStream(self._content_uri)
                bitmap = jvm.python_class('android.graphics.BitmapFactory').decodeStream(stream)
                drawable = jvm.python_class('android.graphics.drawable.BitmapDrawable')(self._context.getResources(), bitmap)
                drawable.setBounds(0, 0, drawable.getIntrinsicWidth(), drawable.getIntrinsicHeight())
                stream.close()
            except Exception as error:
                log.e('ImageSpan', 'Failed to loaded content ' + jcollections.jstr(self._content_uri), error)
        else:
            try:
                drawable = self._context.getDrawable(self._resource_id)
                drawable.setBounds(0, 0, drawable.getIntrinsicWidth(), drawable.getIntrinsicHeight())
            except Exception:
                log.e('ImageSpan', 'Unable to find resource: %d' % self._resource_id)
        return drawable

    def getSource(self):
        return self._source

    def toString(self):
        return "ImageSpan{drawable=%s, source='%s', verticalAlignment=%d}" % (jcollections.jstr(self.getDrawable()), jcollections.jstr(self._source),
                                                                             self.getVerticalAlignment())


@java_interface('android.text.style.LeadingMarginSpan')
class LeadingMarginSpan(ParagraphStyle):
    def getLeadingMargin(self, first):
        raise _exc('java.lang.AbstractMethodError', 'getLeadingMargin')

    def drawLeadingMargin(self, canvas, paint, x, direction, top, baseline, bottom, text, start, end, first, layout):
        raise _exc('java.lang.AbstractMethodError', 'drawLeadingMargin')


@java_interface('android.text.style.LeadingMarginSpan$LeadingMarginSpan2')
class LeadingMarginSpan2(LeadingMarginSpan, WrapTogetherSpan):
    def getLeadingMarginLineCount(self):
        raise _exc('java.lang.AbstractMethodError', 'getLeadingMarginLineCount')


@java_class('android.text.style.LeadingMarginSpan$Standard')
class LeadingMarginSpanStandard(LeadingMarginSpan, _ParcelableSpanBase):
    def __init__(self, first, *rest):
        if _is_parcel(first):
            self._first = first.readInt()
            self._rest = first.readInt()
        else:
            self._first = int(first)
            self._rest = int(rest[0]) if rest else int(first)

    def getSpanTypeIdInternal(self):
        return TextUtils.LEADING_MARGIN_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(self._first)
        destination.writeInt(self._rest)

    def getLeadingMargin(self, first):
        return self._first if first else self._rest

    def drawLeadingMargin(self, canvas, paint, x, direction, top, baseline, bottom, text, start, end, first, layout):
        pass


LeadingMarginSpan.LeadingMarginSpan2 = LeadingMarginSpan2
LeadingMarginSpan.Standard = LeadingMarginSpanStandard


def _fill():
    return jvm.python_class('android.graphics.Paint$Style').FILL


@java_class('android.text.style.QuoteSpan')
class QuoteSpan(LeadingMarginSpan, _ParcelableSpanBase):
    STANDARD_STRIPE_WIDTH_PX = 2
    STANDARD_GAP_WIDTH_PX = 2
    STANDARD_COLOR = jcollections._int32(0xff0000ff)

    def __init__(self, *arguments):
        if len(arguments) == 1 and _is_parcel(arguments[0]):
            source = arguments[0]
            self._color = source.readInt()
            self._stripe_width = source.readInt()
            self._gap_width = source.readInt()
            return
        self._color = jcollections._int32(int(arguments[0])) if arguments else QuoteSpan.STANDARD_COLOR
        self._stripe_width = int(arguments[1]) if len(arguments) > 1 else QuoteSpan.STANDARD_STRIPE_WIDTH_PX
        self._gap_width = int(arguments[2]) if len(arguments) > 2 else QuoteSpan.STANDARD_GAP_WIDTH_PX
        if self._stripe_width < 0 or self._gap_width < 0:
            raise _exc('java.lang.IllegalArgumentException')

    def getSpanTypeIdInternal(self):
        return TextUtils.QUOTE_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(self._color)
        destination.writeInt(self._stripe_width)
        destination.writeInt(self._gap_width)

    def getColor(self):
        return self._color

    def getStripeWidth(self):
        return self._stripe_width

    def getGapWidth(self):
        return self._gap_width

    def getLeadingMargin(self, first):
        return self._stripe_width + self._gap_width

    def drawLeadingMargin(self, canvas, paint, x, direction, top, baseline, bottom, text, start, end, first, layout):
        style = paint.getStyle()
        color = paint.getColor()
        paint.setStyle(_fill())
        paint.setColor(self._color)
        canvas.drawRect(x, top, x + direction * self._stripe_width, bottom, paint)
        paint.setStyle(style)
        paint.setColor(color)

    def toString(self):
        return 'QuoteSpan{color=#%s, stripeWidth=%d, gapWidth=%d}' % (_hex8(self._color), self._stripe_width, self._gap_width)


@java_class('android.text.style.BulletSpan')
class BulletSpan(LeadingMarginSpan, _ParcelableSpanBase):
    STANDARD_GAP_WIDTH = 2
    _STANDARD_BULLET_RADIUS = 4

    def __init__(self, *arguments):
        if len(arguments) == 1 and _is_parcel(arguments[0]):
            source = arguments[0]
            self._gap_width = source.readInt()
            self._want_color = source.readInt() != 0
            self._color = source.readInt()
            self._bullet_radius = source.readInt()
            return
        self._gap_width = int(arguments[0]) if arguments else BulletSpan.STANDARD_GAP_WIDTH
        self._color = jcollections._int32(int(arguments[1])) if len(arguments) > 1 else 0
        self._want_color = len(arguments) > 1
        self._bullet_radius = int(arguments[2]) if len(arguments) > 2 else BulletSpan._STANDARD_BULLET_RADIUS
        if self._bullet_radius < 0:
            raise _exc('java.lang.IllegalArgumentException')

    def getSpanTypeIdInternal(self):
        return TextUtils.BULLET_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(self._gap_width)
        destination.writeInt(1 if self._want_color else 0)
        destination.writeInt(self._color)
        destination.writeInt(self._bullet_radius)

    def getLeadingMargin(self, first):
        return 2 * self._bullet_radius + self._gap_width

    def getGapWidth(self):
        return self._gap_width

    def getBulletRadius(self):
        return self._bullet_radius

    def getColor(self):
        return self._color

    def drawLeadingMargin(self, canvas, paint, x, direction, top, baseline, bottom, text, start, end, first, layout):
        if text.getSpanStart(self) == start:
            style = paint.getStyle()
            old_color = 0
            if self._want_color:
                old_color = paint.getColor()
                paint.setColor(self._color)
            paint.setStyle(_fill())
            if layout is not None:
                line = layout.getLineForOffset(start)
                bottom = bottom - layout.getLineExtra(line)
            y_position = float32((top + bottom) / 2.0)
            x_position = float32(x + direction * self._bullet_radius)
            canvas.drawCircle(x_position, y_position, self._bullet_radius, paint)
            if self._want_color:
                paint.setColor(old_color)
            paint.setStyle(style)

    def toString(self):
        return 'BulletSpan{gapWidth=%d, bulletRadius=%d, color=%s}' % (self._gap_width, self._bullet_radius, _hex8(self._color))


@java_interface('android.text.style.LineHeightSpan')
class LineHeightSpan(WrapTogetherSpan, ParagraphStyle):
    def chooseHeight(self, text, start, end, span_start_v, line_height, metrics, *paint):
        raise _exc('java.lang.AbstractMethodError', 'chooseHeight')


@java_interface('android.text.style.LineHeightSpan$WithDensity')
class LineHeightSpanWithDensity(LineHeightSpan):
    pass


@java_class('android.text.style.LineHeightSpan$Standard')
class LineHeightSpanStandard(LineHeightSpan, _ParcelableSpanBase):
    def __init__(self, height):
        if _is_parcel(height):
            self._height = height.readInt()
            return
        if int(height) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Height: %d must be positive' % int(height))
        self._height = int(height)

    def getHeight(self):
        return self._height

    def getSpanTypeIdInternal(self):
        return TextUtils.LINE_HEIGHT_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(self._height)

    def chooseHeight(self, text, start, end, span_start_v, line_height, metrics, *paint):
        origin_height = metrics.descent - metrics.ascent
        if origin_height <= 0:
            return
        ratio = float32(self._height * 1.0 / origin_height)
        metrics.descent = int(math.floor(float32(metrics.descent * ratio) + 0.5))
        metrics.ascent = metrics.descent - self._height


LineHeightSpan.WithDensity = LineHeightSpanWithDensity
LineHeightSpan.Standard = LineHeightSpanStandard


@java_interface('android.text.style.LineBackgroundSpan')
class LineBackgroundSpan(ParagraphStyle):
    def drawBackground(self, canvas, paint, left, right, top, baseline, bottom, text, start, end, line_number):
        raise _exc('java.lang.AbstractMethodError', 'drawBackground')


@java_class('android.text.style.LineBackgroundSpan$Standard')
class LineBackgroundSpanStandard(LineBackgroundSpan, _ParcelableSpanBase):
    def __init__(self, color):
        self._color = color.readInt() if _is_parcel(color) else jcollections._int32(int(color))

    def getSpanTypeIdInternal(self):
        return TextUtils.LINE_BACKGROUND_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(self._color)

    def getColor(self):
        return self._color

    def drawBackground(self, canvas, paint, left, right, top, baseline, bottom, text, start, end, line_number):
        origin_color = paint.getColor()
        paint.setColor(self._color)
        canvas.drawRect(left, top, right, bottom, paint)
        paint.setColor(origin_color)


LineBackgroundSpan.Standard = LineBackgroundSpanStandard


@java_interface('android.text.style.AlignmentSpan')
class AlignmentSpan(ParagraphStyle):
    def getAlignment(self):
        raise _exc('java.lang.AbstractMethodError', 'getAlignment')


@java_class('android.text.style.AlignmentSpan$Standard')
class AlignmentSpanStandard(AlignmentSpan, _ParcelableSpanBase):
    def __init__(self, alignment):
        if _is_parcel(alignment):
            from onegram.emulation.android_text_layout import Alignment
            self._alignment = Alignment.valueOf(alignment.readString())
        else:
            self._alignment = alignment

    def getSpanTypeIdInternal(self):
        return TextUtils.ALIGNMENT_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeString(self._alignment.name())

    def getAlignment(self):
        return self._alignment

    def toString(self):
        return 'AlignmentSpan.Standard{alignment=%s}' % jcollections.jstr(self._alignment)


AlignmentSpan.Standard = AlignmentSpanStandard


@java_interface('android.text.style.TabStopSpan')
class TabStopSpan(ParagraphStyle):
    def getTabStop(self):
        raise _exc('java.lang.AbstractMethodError', 'getTabStop')


@java_class('android.text.style.TabStopSpan$Standard')
class TabStopSpanStandard(TabStopSpan):
    def __init__(self, offset):
        self._offset = int(offset)

    def getTabStop(self):
        return self._offset

    def toString(self):
        return 'TabStopSpan.Standard{tabOffset=%d}' % self._offset


TabStopSpan.Standard = TabStopSpanStandard


@java_class('android.text.style.IconMarginSpan')
class IconMarginSpan(LeadingMarginSpan, LineHeightSpan):
    def __init__(self, bitmap, *pad):
        self._bitmap = bitmap
        self._pad = int(pad[0]) if pad else 0

    def getLeadingMargin(self, first):
        return self._bitmap.getWidth() + self._pad

    def drawLeadingMargin(self, canvas, paint, x, direction, top, baseline, bottom, text, start, end, first, layout):
        span_start = text.getSpanStart(self)
        icon_top = layout.getLineTop(layout.getLineForOffset(span_start))
        if direction < 0:
            x -= self._bitmap.getWidth()
        canvas.drawBitmap(self._bitmap, x, icon_top, paint)

    def chooseHeight(self, text, start, end, span_start_v, line_height, metrics, *paint):
        if end == text.getSpanEnd(self):
            height = self._bitmap.getHeight()
            need = height - (line_height + metrics.descent - metrics.ascent - span_start_v)
            if need > 0:
                metrics.descent += need
            need = height - (line_height + metrics.bottom - metrics.top - span_start_v)
            if need > 0:
                metrics.bottom += need

    def getBitmap(self):
        return self._bitmap

    def getPadding(self):
        return self._pad

    def toString(self):
        return 'IconMarginSpan{bitmap=%s, padding=%d}' % (jcollections.jstr(self._bitmap), self._pad)


@java_class('android.text.style.DrawableMarginSpan')
class DrawableMarginSpan(LeadingMarginSpan, LineHeightSpan):
    def __init__(self, drawable, *pad):
        self._drawable = drawable
        self._pad = int(pad[0]) if pad else 0

    def getLeadingMargin(self, first):
        return self._drawable.getIntrinsicWidth() + self._pad

    def drawLeadingMargin(self, canvas, paint, x, direction, top, baseline, bottom, text, start, end, first, layout):
        span_start = text.getSpanStart(self)
        left = int(x)
        icon_top = int(layout.getLineTop(layout.getLineForOffset(span_start)))
        width = self._drawable.getIntrinsicWidth()
        height = self._drawable.getIntrinsicHeight()
        self._drawable.setBounds(left, icon_top, left + width, icon_top + height)
        self._drawable.draw(canvas)

    def chooseHeight(self, text, start, end, span_start_v, line_height, metrics, *paint):
        if end == text.getSpanEnd(self):
            height = self._drawable.getIntrinsicHeight()
            need = height - (line_height + metrics.descent - metrics.ascent - span_start_v)
            if need > 0:
                metrics.descent += need
            need = height - (line_height + metrics.bottom - metrics.top - span_start_v)
            if need > 0:
                metrics.bottom += need

    def getDrawable(self):
        return self._drawable

    def getPadding(self):
        return self._pad

    def toString(self):
        return 'DrawableMarginSpan{drawable=%s, padding=%d}' % (jcollections.jstr(self._drawable), self._pad)


def _locale_list():
    return jvm.python_class('android.os.LocaleList')


@java_class('android.text.style.LocaleSpan')
class LocaleSpan(MetricAffectingSpan, _ParcelableSpanBase):
    def __init__(self, source):
        locale_list = _locale_list()
        if source is None:
            self._locales = locale_list.getEmptyLocaleList()
        elif isinstance(source, locale_list):
            self._locales = source
        elif _is_parcel(source):
            self._locales = locale_list.forLanguageTags(source.readString())
        else:
            self._locales = locale_list(source)

    def getSpanTypeIdInternal(self):
        return TextUtils.LOCALE_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeString(self._locales.toLanguageTags())

    def getLocale(self):
        return self._locales.get(0)

    def getLocales(self):
        return self._locales

    def updateDrawState(self, paint):
        paint.setTextLocales(self._locales)

    def updateMeasureState(self, paint):
        paint.setTextLocales(self._locales)

    def toString(self):
        return 'LocaleSpan{locales=%s}' % jcollections.jstr(self._locales)


@java_class('android.text.style.MaskFilterSpan')
class MaskFilterSpan(CharacterStyle, UpdateAppearance):
    def __init__(self, mask_filter):
        self._filter = mask_filter

    def getMaskFilter(self):
        return self._filter

    def updateDrawState(self, paint):
        paint.setMaskFilter(self._filter)

    def toString(self):
        return 'MaskFilterSpan{filter=%s}' % jcollections.jstr(self._filter)


@java_class('android.text.style.EasyEditSpan')
class EasyEditSpan(_ParcelableSpanBase):
    EXTRA_TEXT_CHANGED_TYPE = 'android.text.style.EXTRA_TEXT_CHANGED_TYPE'
    TEXT_DELETED = 1
    TEXT_MODIFIED = 2

    def __init__(self, *arguments):
        if arguments and _is_parcel(arguments[0]):
            self._pending_intent = arguments[0].readParcelable(None)
            self._delete_enabled = arguments[0].readByte() == 1
            return
        self._pending_intent = arguments[0] if arguments else None
        self._delete_enabled = True

    def getSpanTypeIdInternal(self):
        return TextUtils.EASY_EDIT_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeParcelable(self._pending_intent, 0)
        destination.writeByte(1 if self._delete_enabled else 0)

    def isDeleteEnabled(self):
        return self._delete_enabled

    def setDeleteEnabled(self, value):
        self._delete_enabled = bool(value)

    def getPendingIntent(self):
        return self._pending_intent


_ATTR_TEXT_SIZE = 0x01010095
_ATTR_TYPEFACE = 0x01010096
_ATTR_TEXT_STYLE = 0x01010097
_ATTR_TEXT_COLOR = 0x01010098
_ATTR_TEXT_COLOR_LINK = 0x01010099
_ATTR_SHADOW_COLOR = 0x01010161
_ATTR_SHADOW_DX = 0x01010162
_ATTR_SHADOW_DY = 0x01010163
_ATTR_SHADOW_RADIUS = 0x01010164
_ATTR_FONT_FAMILY = 0x010103ac
_ATTR_ELEGANT_TEXT_HEIGHT = 0x0101045d
_ATTR_LETTER_SPACING = 0x010104b6
_ATTR_FONT_FEATURE_SETTINGS = 0x010104b7
_ATTR_FONT_VARIATION_SETTINGS = 0x01010571
_ATTR_TEXT_FONT_WEIGHT = 0x0101057a
_ATTR_TEXT_LOCALE = 0x01010593
_TEXT_APPEARANCE_ATTRS = (_ATTR_TEXT_SIZE, _ATTR_TYPEFACE, _ATTR_TEXT_STYLE, _ATTR_TEXT_COLOR, _ATTR_TEXT_COLOR_LINK, _ATTR_SHADOW_COLOR,
                          _ATTR_SHADOW_DX, _ATTR_SHADOW_DY, _ATTR_SHADOW_RADIUS, _ATTR_FONT_FAMILY, _ATTR_ELEGANT_TEXT_HEIGHT,
                          _ATTR_LETTER_SPACING, _ATTR_FONT_FEATURE_SETTINGS, _ATTR_FONT_VARIATION_SETTINGS, _ATTR_TEXT_FONT_WEIGHT,
                          _ATTR_TEXT_LOCALE)


def _attr(attribute):
    return _TEXT_APPEARANCE_ATTRS.index(attribute)


@java_class('android.text.style.TextAppearanceSpan')
class TextAppearanceSpan(MetricAffectingSpan, _ParcelableSpanBase):
    def __init__(self, *arguments):
        self._typeface = None
        self._text_font_weight = _FONT_WEIGHT_UNSPECIFIED
        self._text_locales = None
        self._shadow_radius = 0.0
        self._shadow_dx = 0.0
        self._shadow_dy = 0.0
        self._shadow_color = 0
        self._has_elegant_text_height = False
        self._elegant_text_height = False
        self._has_letter_spacing = False
        self._letter_spacing = 0.0
        self._font_feature_settings = None
        self._font_variation_settings = None
        if len(arguments) == 5:
            self._family_name, self._style, self._text_size, self._text_color, self._text_color_link = arguments
            self._style = int(self._style)
            self._text_size = int(self._text_size)
            return
        self._init_from_context(arguments[0], int(arguments[1]), int(arguments[2]) if len(arguments) > 2 else -1)

    def _init_from_context(self, context, appearance, color_list):
        attributes = jvm.array_type('int')(list(_TEXT_APPEARANCE_ATTRS))
        typed = context.obtainStyledAttributes(appearance, attributes)
        text_color = typed.getColorStateList(_attr(_ATTR_TEXT_COLOR))
        self._text_color_link = typed.getColorStateList(_attr(_ATTR_TEXT_COLOR_LINK))
        self._text_size = typed.getDimensionPixelSize(_attr(_ATTR_TEXT_SIZE), -1)
        self._style = typed.getInt(_attr(_ATTR_TEXT_STYLE), 0)
        self._typeface = typed.getFont(_attr(_ATTR_FONT_FAMILY)) if not context.isRestricted() else None
        if self._typeface is not None:
            self._family_name = None
        else:
            family = typed.getString(_attr(_ATTR_FONT_FAMILY))
            if family is not None:
                self._family_name = family
            else:
                self._family_name = {1: 'sans', 2: 'serif', 3: 'monospace'}.get(typed.getInt(_attr(_ATTR_TYPEFACE), 0))
        self._text_font_weight = typed.getInt(_attr(_ATTR_TEXT_FONT_WEIGHT), _FONT_WEIGHT_UNSPECIFIED)
        locale_string = typed.getString(_attr(_ATTR_TEXT_LOCALE))
        if locale_string is not None:
            locales = _locale_list().forLanguageTags(locale_string)
            self._text_locales = None if locales.isEmpty() else locales
        self._shadow_radius = typed.getFloat(_attr(_ATTR_SHADOW_RADIUS), 0.0)
        self._shadow_dx = typed.getFloat(_attr(_ATTR_SHADOW_DX), 0.0)
        self._shadow_dy = typed.getFloat(_attr(_ATTR_SHADOW_DY), 0.0)
        self._shadow_color = typed.getInt(_attr(_ATTR_SHADOW_COLOR), 0)
        self._has_elegant_text_height = typed.hasValue(_attr(_ATTR_ELEGANT_TEXT_HEIGHT))
        self._elegant_text_height = typed.getBoolean(_attr(_ATTR_ELEGANT_TEXT_HEIGHT), False)
        self._has_letter_spacing = typed.hasValue(_attr(_ATTR_LETTER_SPACING))
        self._letter_spacing = typed.getFloat(_attr(_ATTR_LETTER_SPACING), 0.0)
        self._font_feature_settings = typed.getString(_attr(_ATTR_FONT_FEATURE_SETTINGS))
        self._font_variation_settings = typed.getString(_attr(_ATTR_FONT_VARIATION_SETTINGS))
        typed.recycle()
        if color_list >= 0:
            typed = context.obtainStyledAttributes(0x01030005, jvm.array_type('int')([color_list]))
            text_color = typed.getColorStateList(0)
            typed.recycle()
        self._text_color = text_color

    def getSpanTypeIdInternal(self):
        return TextUtils.TEXT_APPEARANCE_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeString(self._family_name)
        destination.writeInt(self._style)
        destination.writeInt(self._text_size)
        for color in (self._text_color, self._text_color_link):
            if color is not None:
                destination.writeInt(1)
                color.writeToParcel(destination, flags)
            else:
                destination.writeInt(0)
        destination.writeInt(self._text_font_weight)
        destination.writeFloat(self._shadow_radius)
        destination.writeFloat(self._shadow_dx)
        destination.writeFloat(self._shadow_dy)
        destination.writeInt(self._shadow_color)
        destination.writeBoolean(self._has_elegant_text_height)
        destination.writeBoolean(self._elegant_text_height)
        destination.writeBoolean(self._has_letter_spacing)
        destination.writeFloat(self._letter_spacing)
        destination.writeString(self._font_feature_settings)
        destination.writeString(self._font_variation_settings)

    def getFamily(self):
        return self._family_name

    def getTextColor(self):
        return self._text_color

    def getLinkTextColor(self):
        return self._text_color_link

    def getTextSize(self):
        return self._text_size

    def getTextStyle(self):
        return self._style

    def getTextFontWeight(self):
        return self._text_font_weight

    def getTextLocales(self):
        return self._text_locales

    def getTypeface(self):
        return self._typeface

    def getShadowColor(self):
        return self._shadow_color

    def getShadowDx(self):
        return self._shadow_dx

    def getShadowDy(self):
        return self._shadow_dy

    def getShadowRadius(self):
        return self._shadow_radius

    def getFontFeatureSettings(self):
        return self._font_feature_settings

    def getFontVariationSettings(self):
        return self._font_variation_settings

    def isElegantTextHeight(self):
        return self._elegant_text_height

    def getLetterSpacing(self):
        return self._letter_spacing

    def updateDrawState(self, paint):
        self.updateMeasureState(paint)
        if self._text_color is not None:
            paint.setColor(self._text_color.getColorForState(paint.drawableState, 0))
        if self._text_color_link is not None:
            paint.linkColor = self._text_color_link.getColorForState(paint.drawableState, 0)
        if self._shadow_color != 0:
            paint.setShadowLayer(self._shadow_radius, self._shadow_dx, self._shadow_dy, self._shadow_color)

    def updateMeasureState(self, paint):
        typeface_class = _typeface()
        style = 0
        if self._typeface is not None:
            style = self._style
            styled = typeface_class.create(self._typeface, style)
        elif self._family_name is not None or self._style != 0:
            current = paint.getTypeface()
            if current is not None:
                style = current.getStyle()
            style |= self._style
            if self._family_name is not None:
                styled = typeface_class.create(self._family_name, style)
            elif current is None:
                styled = typeface_class.defaultFromStyle(style)
            else:
                styled = typeface_class.create(current, style)
        else:
            styled = None
        if styled is not None:
            if self._text_font_weight >= 0:
                weight = min(_FONT_WEIGHT_MAX, self._text_font_weight)
                ready = paint.setTypeface(typeface_class.create(styled, weight, (style & typeface_class.ITALIC) != 0))
            else:
                ready = styled
            fake = style & ~ready.getStyle()
            if fake & typeface_class.BOLD:
                paint.setFakeBoldText(True)
            if fake & typeface_class.ITALIC:
                paint.setTextSkewX(-0.25)
            paint.setTypeface(ready)
        if self._text_size > 0:
            paint.setTextSize(self._text_size)
        if self._text_locales is not None:
            paint.setTextLocales(self._text_locales)
        if self._has_elegant_text_height:
            paint.setElegantTextHeight(self._elegant_text_height)
        if self._has_letter_spacing:
            paint.setLetterSpacing(self._letter_spacing)
        if self._font_feature_settings is not None:
            paint.setFontFeatureSettings(self._font_feature_settings)
        if self._font_variation_settings is not None:
            paint.setFontVariationSettings(self._font_variation_settings)

    def toString(self):
        return ("TextAppearanceSpan{familyName='%s', style=%d, textSize=%d, textColor=%s, textColorLink=%s, typeface=%s, textFontWeight=%d, "
                "textLocales=%s, shadowRadius=%s, shadowDx=%s, shadowDy=%s, shadowColor=#%s, elegantTextHeight=%s, letterSpacing=%s, "
                "fontFeatureSettings='%s', fontVariationSettings='%s'}") % (
            jcollections.jstr(self._family_name), self._style, self._text_size, jcollections.jstr(self._text_color),
            jcollections.jstr(self._text_color_link), jcollections.jstr(self._typeface), self._text_font_weight, jcollections.jstr(self._text_locales),
            float_string(self._shadow_radius), float_string(self._shadow_dx), float_string(self._shadow_dy), _hex8(self._shadow_color),
            'true' if self._elegant_text_height else 'false', float_string(self._letter_spacing), jcollections.jstr(self._font_feature_settings),
            jcollections.jstr(self._font_variation_settings))


@java_class('android.text.style.SuggestionSpan')
class SuggestionSpan(CharacterStyle, _ParcelableSpanBase):
    FLAG_EASY_CORRECT = 0x0001
    FLAG_MISSPELLED = 0x0002
    FLAG_AUTO_CORRECTION = 0x0004
    FLAG_GRAMMAR_ERROR = 0x0008
    ACTION_SUGGESTION_PICKED = 'android.text.style.SUGGESTION_PICKED'
    SUGGESTION_SPAN_PICKED_AFTER = 'after'
    SUGGESTION_SPAN_PICKED_BEFORE = 'before'
    SUGGESTION_SPAN_PICKED_HASHCODE = 'hashcode'
    SUGGESTIONS_MAX_SIZE = 5
    _BLACK = jcollections._int32(0xff000000)

    def __init__(self, *arguments):
        if len(arguments) == 1:
            source = arguments[0]
            self._suggestions = source.readStringArray()
            self._flags = source.readInt()
            self._locale_string = source.readString()
            self._language_tag = source.readString()
            self._hash = source.readInt()
            self._easy_color = source.readInt()
            self._easy_thickness = source.readFloat()
            self._misspelled_color = source.readInt()
            self._misspelled_thickness = source.readFloat()
            self._auto_color = source.readInt()
            self._auto_thickness = source.readFloat()
            self._grammar_color = source.readInt()
            self._grammar_thickness = source.readFloat()
            return
        locale_class = jvm.require_class('java.util.Locale')
        if len(arguments) == 3:
            if locale_class.isInstance(arguments[0]):
                context, locale = None, arguments[0]
            else:
                context, locale = arguments[0], None
            suggestions, flags = arguments[1], arguments[2]
        else:
            context, locale, suggestions, flags = arguments[0], arguments[1], arguments[2], arguments[3]
        count = min(SuggestionSpan.SUGGESTIONS_MAX_SIZE, len(suggestions))
        self._suggestions = jvm.array_type('java.lang.String')(list(suggestions)[:count])
        self._flags = int(flags)
        if locale is not None:
            source_locale = locale
        elif context is not None:
            source_locale = context.getResources().getConfiguration().locale
        else:
            jvm.python_class('android.util.Log').e('SuggestionSpan', 'No locale or context specified in SuggestionSpan constructor')
            source_locale = None
        self._locale_string = '' if source_locale is None else source_locale.toString()
        self._language_tag = '' if source_locale is None else source_locale.toLanguageTag()
        uptime = jvm.python_class('android.os.SystemClock').uptimeMillis()
        value = 1
        for element in (uptime, self._suggestions, self._language_tag, self._locale_string):
            value = jcollections._int32(31 * value + jcollections.jhash(element))
        self._hash = value
        self._easy_thickness = self._misspelled_thickness = self._auto_thickness = self._grammar_thickness = 0.0
        self._easy_color = self._misspelled_color = self._auto_color = self._grammar_color = SuggestionSpan._BLACK

    def getSuggestions(self):
        return self._suggestions

    def getLocale(self):
        return self._locale_string

    def getLocaleObject(self):
        if not self._language_tag:
            return None
        return jvm.python_class('java.util.Locale').forLanguageTag(self._language_tag)

    def getNotificationTargetClassName(self):
        return None

    def getFlags(self):
        return self._flags

    def setFlags(self, flags):
        self._flags = int(flags)

    def writeToParcelInternal(self, destination, flags):
        destination.writeStringArray(self._suggestions)
        destination.writeInt(self._flags)
        destination.writeString(self._locale_string)
        destination.writeString(self._language_tag)
        destination.writeInt(self._hash)
        destination.writeInt(self._easy_color)
        destination.writeFloat(self._easy_thickness)
        destination.writeInt(self._misspelled_color)
        destination.writeFloat(self._misspelled_thickness)
        destination.writeInt(self._auto_color)
        destination.writeFloat(self._auto_thickness)
        destination.writeInt(self._grammar_color)
        destination.writeFloat(self._grammar_thickness)

    def getSpanTypeIdInternal(self):
        return TextUtils.SUGGESTION_SPAN

    def equals(self, other):
        return isinstance(other, SuggestionSpan) and other.hashCode() == self._hash

    def hashCode(self):
        return self._hash

    def updateDrawState(self, paint):
        misspelled = (self._flags & SuggestionSpan.FLAG_MISSPELLED) != 0
        easy = (self._flags & SuggestionSpan.FLAG_EASY_CORRECT) != 0
        auto = (self._flags & SuggestionSpan.FLAG_AUTO_CORRECTION) != 0
        grammar = (self._flags & SuggestionSpan.FLAG_GRAMMAR_ERROR) != 0
        if easy:
            if not misspelled and not grammar:
                paint.setUnderlineText(self._easy_color, self._easy_thickness)
            elif paint.underlineColor == 0:
                if grammar:
                    paint.setUnderlineText(self._grammar_color, self._grammar_thickness)
                else:
                    paint.setUnderlineText(self._misspelled_color, self._misspelled_thickness)
        elif auto:
            paint.setUnderlineText(self._auto_color, self._auto_thickness)
        elif misspelled:
            paint.setUnderlineText(self._misspelled_color, self._misspelled_thickness)
        elif grammar:
            paint.setUnderlineText(self._grammar_color, self._grammar_thickness)

    def getUnderlineColor(self):
        misspelled = (self._flags & SuggestionSpan.FLAG_MISSPELLED) != 0
        easy = (self._flags & SuggestionSpan.FLAG_EASY_CORRECT) != 0
        auto = (self._flags & SuggestionSpan.FLAG_AUTO_CORRECTION) != 0
        grammar = (self._flags & SuggestionSpan.FLAG_GRAMMAR_ERROR) != 0
        if easy:
            if grammar:
                return self._grammar_color
            if misspelled:
                return self._misspelled_color
            return self._easy_color
        if auto:
            return self._auto_color
        if misspelled:
            return self._misspelled_color
        if grammar:
            return self._grammar_color
        return 0

    def notifySelection(self, context, original, index):
        jvm.python_class('android.util.Log').w('SuggestionSpan', 'notifySelection() is deprecated.  Does nothing.')


@java_class('android.text.style.TtsSpan')
class TtsSpan(_ParcelableSpanBase):
    TYPE_TEXT = 'android.type.text'
    TYPE_CARDINAL = 'android.type.cardinal'
    TYPE_ORDINAL = 'android.type.ordinal'
    TYPE_DECIMAL = 'android.type.decimal'
    TYPE_FRACTION = 'android.type.fraction'
    TYPE_MEASURE = 'android.type.measure'
    TYPE_TIME = 'android.type.time'
    TYPE_DATE = 'android.type.date'
    TYPE_TELEPHONE = 'android.type.telephone'
    TYPE_ELECTRONIC = 'android.type.electronic'
    TYPE_MONEY = 'android.type.money'
    TYPE_DIGITS = 'android.type.digits'
    TYPE_VERBATIM = 'android.type.verbatim'
    ARG_GENDER = 'android.arg.gender'
    GENDER_NEUTRAL = 'android.neutral'
    GENDER_MALE = 'android.male'
    GENDER_FEMALE = 'android.female'
    ARG_ANIMACY = 'android.arg.animacy'
    ANIMACY_ANIMATE = 'android.animate'
    ANIMACY_INANIMATE = 'android.inanimate'
    ARG_MULTIPLICITY = 'android.arg.multiplicity'
    MULTIPLICITY_SINGLE = 'android.single'
    MULTIPLICITY_DUAL = 'android.dual'
    MULTIPLICITY_PLURAL = 'android.plural'
    ARG_CASE = 'android.arg.case'
    CASE_NOMINATIVE = 'android.nominative'
    CASE_ACCUSATIVE = 'android.accusative'
    CASE_DATIVE = 'android.dative'
    CASE_ABLATIVE = 'android.ablative'
    CASE_GENITIVE = 'android.genitive'
    CASE_VOCATIVE = 'android.vocative'
    CASE_LOCATIVE = 'android.locative'
    CASE_INSTRUMENTAL = 'android.instrumental'
    ARG_TEXT = 'android.arg.text'
    ARG_NUMBER = 'android.arg.number'
    ARG_INTEGER_PART = 'android.arg.integer_part'
    ARG_FRACTIONAL_PART = 'android.arg.fractional_part'
    ARG_QUANTITY = 'android.arg.quantity'
    ARG_NUMERATOR = 'android.arg.numerator'
    ARG_DENOMINATOR = 'android.arg.denominator'
    ARG_UNIT = 'android.arg.unit'
    ARG_HOURS = 'android.arg.hours'
    ARG_MINUTES = 'android.arg.minutes'
    ARG_WEEKDAY = 'android.arg.weekday'
    WEEKDAY_SUNDAY = 1
    WEEKDAY_MONDAY = 2
    WEEKDAY_TUESDAY = 3
    WEEKDAY_WEDNESDAY = 4
    WEEKDAY_THURSDAY = 5
    WEEKDAY_FRIDAY = 6
    WEEKDAY_SATURDAY = 7
    ARG_DAY = 'android.arg.day'
    ARG_MONTH = 'android.arg.month'
    MONTH_JANUARY = 0
    MONTH_FEBRUARY = 1
    MONTH_MARCH = 2
    MONTH_APRIL = 3
    MONTH_MAY = 4
    MONTH_JUNE = 5
    MONTH_JULY = 6
    MONTH_AUGUST = 7
    MONTH_SEPTEMBER = 8
    MONTH_OCTOBER = 9
    MONTH_NOVEMBER = 10
    MONTH_DECEMBER = 11
    ARG_YEAR = 'android.arg.year'
    ARG_COUNTRY_CODE = 'android.arg.country_code'
    ARG_NUMBER_PARTS = 'android.arg.number_parts'
    ARG_EXTENSION = 'android.arg.extension'
    ARG_PROTOCOL = 'android.arg.protocol'
    ARG_USERNAME = 'android.arg.username'
    ARG_PASSWORD = 'android.arg.password'
    ARG_DOMAIN = 'android.arg.domain'
    ARG_PORT = 'android.arg.port'
    ARG_PATH = 'android.arg.path'
    ARG_QUERY_STRING = 'android.arg.query_string'
    ARG_FRAGMENT_ID = 'android.arg.fragment_id'
    ARG_CURRENCY = 'android.arg.money'
    ARG_DIGITS = 'android.arg.digits'
    ARG_VERBATIM = 'android.arg.verbatim'

    def __init__(self, *arguments):
        if len(arguments) == 1:
            self._type = arguments[0].readString()
            self._args = arguments[0].readPersistableBundle()
        else:
            self._type, self._args = arguments

    def getType(self):
        return self._type

    def getArgs(self):
        return self._args

    def getSpanTypeIdInternal(self):
        return TextUtils.TTS_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeString(self._type)
        destination.writePersistableBundle(self._args)


@java_class('android.text.style.TtsSpan$Builder')
class TtsSpanBuilder(JavaObject):
    def __init__(self, kind):
        self._type = kind
        self._args = jvm.python_class('android.os.PersistableBundle')()

    def build(self):
        return TtsSpan(self._type, self._args)

    def setStringArgument(self, argument, value):
        self._args.putString(argument, value)
        return self

    def setIntArgument(self, argument, value):
        self._args.putInt(argument, value)
        return self

    def setLongArgument(self, argument, value):
        self._args.putLong(argument, value)
        return self


@java_class('android.text.style.TtsSpan$SemioticClassBuilder')
class TtsSemioticClassBuilder(TtsSpanBuilder):
    def setGender(self, gender):
        return self.setStringArgument(TtsSpan.ARG_GENDER, gender)

    def setAnimacy(self, animacy):
        return self.setStringArgument(TtsSpan.ARG_ANIMACY, animacy)

    def setMultiplicity(self, multiplicity):
        return self.setStringArgument(TtsSpan.ARG_MULTIPLICITY, multiplicity)

    def setCase(self, grammatical_case):
        return self.setStringArgument(TtsSpan.ARG_CASE, grammatical_case)


@java_class('android.text.style.TtsSpan$TextBuilder')
class TtsTextBuilder(TtsSemioticClassBuilder):
    def __init__(self, *text):
        TtsSemioticClassBuilder.__init__(self, TtsSpan.TYPE_TEXT)
        if text:
            self.setText(text[0])

    def setText(self, text):
        return self.setStringArgument(TtsSpan.ARG_TEXT, text)


class _TtsNumberBuilder(TtsSemioticClassBuilder):
    _KIND = None

    def __init__(self, *number):
        TtsSemioticClassBuilder.__init__(self, self._KIND)
        if number:
            self.setNumber(number[0])

    def setNumber(self, number):
        return self.setStringArgument(TtsSpan.ARG_NUMBER, number if isinstance(number, str) else str(int(number)))


@java_class('android.text.style.TtsSpan$CardinalBuilder')
class TtsCardinalBuilder(_TtsNumberBuilder):
    _KIND = TtsSpan.TYPE_CARDINAL


@java_class('android.text.style.TtsSpan$OrdinalBuilder')
class TtsOrdinalBuilder(_TtsNumberBuilder):
    _KIND = TtsSpan.TYPE_ORDINAL


TtsSpan.Builder = TtsSpanBuilder
TtsSpan.SemioticClassBuilder = TtsSemioticClassBuilder
TtsSpan.TextBuilder = TtsTextBuilder
TtsSpan.CardinalBuilder = TtsCardinalBuilder
TtsSpan.OrdinalBuilder = TtsOrdinalBuilder


@java_class('android.text.style.SpellCheckSpan')
class SpellCheckSpan(_ParcelableSpanBase):
    def __init__(self, *source):
        self._spell_check_in_progress = source[0].readInt() != 0 if source else False

    def setSpellCheckInProgress(self, in_progress):
        self._spell_check_in_progress = bool(in_progress)

    def isSpellCheckInProgress(self):
        return self._spell_check_in_progress

    def getSpanTypeIdInternal(self):
        return TextUtils.SPELL_CHECK_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(1 if self._spell_check_in_progress else 0)


@java_class('android.text.style.SuggestionRangeSpan')
class SuggestionRangeSpan(CharacterStyle, _ParcelableSpanBase):
    def __init__(self, *source):
        self._background_color = source[0].readInt() if source else 0

    def getSpanTypeIdInternal(self):
        return TextUtils.SUGGESTION_RANGE_SPAN

    def writeToParcelInternal(self, destination, flags):
        destination.writeInt(self._background_color)

    def setBackgroundColor(self, color):
        self._background_color = jcollections._int32(int(color))

    def getBackgroundColor(self):
        return self._background_color

    def updateDrawState(self, paint):
        paint.bgColor = self._background_color

