from onegram.emulation.android_graphics_drawable import Drawable
from onegram.emulation.android_graphics_geometry import Path
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.telegram_svg import SvgHelper
from onegram.jvm import JavaObject, java_class


def _instance(value, name):
    from onegram import jvm
    return isinstance(value, jvm.python_class('org.telegram.tgnet.TLRPC$' + name))


@java_class('org.telegram.messenger.SvgHelper$SvgDrawable')
class SvgDrawable(Drawable):
    def __init__(self):
        Drawable.__init__(self)
        self.width = 512
        self.height = 512
        self._path = None
        self._circle = None
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self._color_key = None
        self._provider = None
        self._color_alpha = 1.0
        self._alpha = 255

    def getIntrinsicWidth(self):
        return self.width

    def getIntrinsicHeight(self):
        return self.height

    def setAlpha(self, alpha):
        self._alpha = int(alpha)
        self.invalidateSelf()

    def getAlpha(self):
        return self._alpha

    def setColorFilter(self, *arguments):
        from onegram.emulation.android_graphics_color import PorterDuffColorFilter
        self._paint.setColorFilter(PorterDuffColorFilter(*arguments) if len(arguments) == 2 else arguments[0])
        self.invalidateSelf()

    def getOpacity(self):
        return -3

    def setupGradient(self, color_key, *arguments):
        self._provider = arguments[0] if len(arguments) == 3 else None
        self._color_key = color_key
        self._color_alpha = float(arguments[-2])
        self.invalidateSelf()

    def _color(self):
        from onegram.emulation.telegram_theme import Theme
        color = Theme.getColor(self._color_key, self._provider) if self._color_key is not None else 0xff000000
        alpha = int(((color >> 24) & 0xff) * self._color_alpha * self._alpha / 255.0)
        return (alpha << 24) | (color & 0xffffff)

    def draw(self, canvas):
        bounds = self.getBounds()
        scale = min(bounds.width() / float(self.width), bounds.height() / float(self.height))
        if scale <= 0:
            return
        self._paint.setColor(self._color())
        canvas.save()
        canvas.translate(bounds.left + (bounds.width() - self.width * scale) / 2.0, bounds.top + (bounds.height() - self.height * scale) / 2.0)
        canvas.scale(scale, scale)
        if self._circle is not None:
            canvas.drawCircle(*self._circle, self._paint)
        elif self._path is not None:
            canvas.drawPath(self._path, self._paint)
        canvas.restore()


def _drawable(path=None, circle=None, width=512, height=512):
    drawable = SvgDrawable()
    drawable._path, drawable._circle = path, circle
    drawable.width, drawable.height = int(width), int(height)
    return drawable


def _drawable_by_path(source, width, height):
    path = SvgHelper.doPath(source if isinstance(source, str) else SvgHelper.decompress(source))
    return _drawable(path, None, width, height)


SvgHelper.SvgDrawable = SvgDrawable
SvgHelper.getDrawableByPath = staticmethod(_drawable_by_path)


@java_class('org.telegram.messenger.DocumentObject')
class DocumentObject(JavaObject):
    @staticmethod
    def containsPhotoSizeType(sizes, kind):
        return kind is not None and any(str(size.type).lower() == str(kind).lower() for size in sizes.toArray() if size.type is not None)

    @staticmethod
    def _path_size(sizes):
        return next((size for size in sizes.toArray() if _instance(size, 'TL_photoPathSize')), None)

    @staticmethod
    def getSvgThumb(source, color_key, alpha, *arguments):
        if source is None:
            return None
        width = height = 512
        zoom, provider = 1.0, None
        if hasattr(source, 'thumbs'):
            sizes = source.thumbs
            if len(arguments) == 2:
                zoom, provider = float(arguments[0]), arguments[1]
            attribute = next((item for item in source.attributes.toArray()
                              if _instance(item, 'TL_documentAttributeImageSize') or _instance(item, 'TL_documentAttributeVideo')), None)
            if attribute is not None:
                width, height = attribute.w, attribute.h
        else:
            sizes = source
            if arguments and arguments[0]:
                photo = next((size for size in reversed(sizes.toArray()) if _instance(size, 'TL_photoSize')), None)
                if photo is not None:
                    width, height = photo.w, photo.h
        size = DocumentObject._path_size(sizes)
        if size is None or not width or not height:
            return None
        drawable = _drawable_by_path(size.svgPath, int(width * zoom), int(height * zoom))
        drawable.setupGradient(color_key, provider, alpha, False)
        return drawable

    @staticmethod
    def getCircleThumb(radius, color_key, *arguments):
        drawable = _drawable(None, (256.0, 256.0, float(radius) * 512))
        drawable.setupGradient(color_key, arguments[0] if len(arguments) == 2 else None, arguments[-1], False)
        return drawable

    @staticmethod
    def getSvgRectThumb(color_key, alpha):
        path = Path()
        path.addRect(0.0, 0.0, 512.0, 512.0, Path.Direction.CW)
        drawable = _drawable(path)
        drawable.setupGradient(color_key, alpha, False)
        return drawable
