import os
import threading

from onegram.emulation.android_graphics_drawable import Animatable, Drawable
from onegram.emulation.android_graphics_drawable_bitmap import BitmapDrawable
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_rect import RectF
from onegram.emulation.android_graphics_shader import LinearGradient, TileMode
from onegram.emulation.android_view import View
from onegram.emulation.java_lang_core import utf16
from onegram.jvm import JavaObject, array_type, java_class, java_interface


def _theme():
    from onegram.emulation.telegram_theme import Theme
    return Theme


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


def _with_alpha(color, alpha):
    return (int(color) & 0x00ffffff) | ((int(alpha) & 0xff) << 24)


def _is_tl(value, name):
    from onegram import tl
    cls = tl.containers()['TLRPC'].get(name)
    return cls is not None and isinstance(value, cls)


def _take_first_character(text):
    if not text:
        return ''
    if len(text) > 1 and 0xd800 <= ord(text[0]) <= 0xdbff:
        return text[:2]
    return text[:1]


@java_class('org.telegram.ui.Components.AvatarDrawable')
class AvatarDrawable(Drawable):
    AVATAR_TYPE_NORMAL = 0
    AVATAR_TYPE_SAVED = 1
    AVATAR_TYPE_ARCHIVED = 2
    AVATAR_TYPE_SHARES = 3
    AVATAR_TYPE_REPLIES = 12

    def __init__(self, *arguments):
        Drawable.__init__(self)
        self.resourcesProvider = arguments[-1] if arguments and not _is_tl(arguments[-1], 'User') and not _is_tl(arguments[-1], 'Chat') else None
        self.namePaint = Paint(Paint.ANTI_ALIAS_FLAG)
        self.namePaint.setTypeface(_bold())
        self.namePaint.setTextSize(_dp(18))
        self.backgroundPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        self.color = 0
        self.color2 = 0
        self.hasGradient = True
        self.avatarType = AvatarDrawable.AVATAR_TYPE_NORMAL
        self.drawDeleted = False
        self.drawAvatarBackground = True
        self.roundRadius = -1
        self.alpha = 255
        self.scaleSize = 1.0
        self.stringBuilder = ''
        self._gradient = None
        self._gradient_key = None
        self._custom_icon = None
        if arguments and (_is_tl(arguments[0], 'User') or _is_tl(arguments[0], 'Chat')):
            self.setInfo(arguments[0])

    def getThemedColor(self, color_key):
        return _theme().getColor(color_key, self.resourcesProvider)

    @staticmethod
    def getColorIndex(identifier):
        return abs(int(identifier)) % len(_theme().keys_avatar_background)

    @staticmethod
    def getColorForId(identifier):
        return _theme().getColor(_theme().keys_avatar_background[AvatarDrawable.getColorIndex(identifier)])

    @staticmethod
    def getAvatarSymbols(first_name, last_name, custom, result=None):
        text = ''
        if custom is not None:
            text = custom
        else:
            if first_name:
                text += _take_first_character(first_name)
            if last_name:
                word = last_name
                index = word.rfind(' ')
                if index >= 0:
                    word = word[index + 1:]
                text += '‌' + _take_first_character(word)
            elif first_name:
                for position in range(len(first_name) - 1, -1, -1):
                    if first_name[position] == ' ' and position != len(first_name) - 1 and first_name[position + 1] != ' ':
                        index = len(text)
                        text += '‌' + _take_first_character(first_name[index:])
                        break
        if result is not None:
            result.setLength(0)
            result.append(text)
        return text

    def _apply_palette(self, identifier):
        index = AvatarDrawable.getColorIndex(identifier)
        theme = _theme()
        self.color = self.getThemedColor(theme.keys_avatar_background[index])
        self.color2 = self.getThemedColor(theme.keys_avatar_background2[index])

    def setInfo(self, *arguments):
        if arguments and isinstance(arguments[0], int) and not isinstance(arguments[0], bool) and len(arguments) >= 2 and \
                not isinstance(arguments[1], str) and arguments[1] is not None:
            arguments = arguments[1:]
        if len(arguments) == 1:
            value = arguments[0]
            if _is_tl(value, 'User'):
                from onegram.emulation.telegram_messages import UserObject
                self._set_info(value.id, value.first_name, value.last_name, None)
                self.drawDeleted = bool(UserObject.isDeleted(value))
            elif _is_tl(value, 'Chat'):
                self._set_info(value.id, value.title, None, None)
            elif _is_tl(value, 'ChatInvite'):
                self._set_info(0, value.title, None, None)
            elif isinstance(value, int):
                self.hasGradient = True
                self._apply_palette(value)
                self.avatarType = AvatarDrawable.AVATAR_TYPE_NORMAL
                self.drawDeleted = False
                self.stringBuilder = AvatarDrawable.getAvatarSymbols('', '', '')
            return
        self._set_info(*arguments[:4])

    def _set_info(self, identifier, first_name, last_name, custom):
        self.hasGradient = True
        self._apply_palette(identifier)
        self.avatarType = AvatarDrawable.AVATAR_TYPE_NORMAL
        self.drawDeleted = False
        if not first_name:
            first_name, last_name = last_name, None
        self.stringBuilder = AvatarDrawable.getAvatarSymbols(first_name, last_name, custom)

    def setText(self, text):
        self.avatarType = AvatarDrawable.AVATAR_TYPE_NORMAL
        self.drawDeleted = False
        self.stringBuilder = AvatarDrawable.getAvatarSymbols(text, None, None)

    def setColor(self, color, color2=None):
        self.hasGradient = color2 is not None
        self.color = int(color)
        self.color2 = int(color2) if color2 is not None else int(color)

    def getColor(self):
        return self.color

    def getColor2(self):
        return self.color2

    def setAvatarType(self, value):
        self.avatarType = int(value)

    def setScaleSize(self, value):
        self.scaleSize = float(value)

    def setRoundRadius(self, value):
        self.roundRadius = int(value)

    def setDrawAvatarBackground(self, value):
        self.drawAvatarBackground = bool(value)

    def setCustomIcon(self, drawable):
        self._custom_icon = drawable

    def getCustomIcon(self):
        return self._custom_icon

    def setTextSize(self, size):
        self.namePaint.setTextSize(size)

    def setAlpha(self, alpha):
        self.alpha = int(alpha)

    def getAlpha(self):
        return self.alpha

    def setColorFilter(self, color_filter):
        pass

    def getOpacity(self):
        return -3

    def getIntrinsicWidth(self):
        return 0

    def getIntrinsicHeight(self):
        return 0

    def draw(self, canvas):
        bounds = self.getBounds()
        size = bounds.width()
        if size <= 0:
            return
        self.namePaint.setColor(_with_alpha(self.getThemedColor(_theme().key_avatar_text), self.alpha))
        paint = self.backgroundPaint
        if self.hasGradient:
            first, second = _with_alpha(self.color, self.alpha), _with_alpha(self.color2, self.alpha)
            key = (bounds.height(), first, second)
            if self._gradient is None or self._gradient_key != key:
                self._gradient = LinearGradient(0.0, 0.0, 0.0, float(bounds.height()), first, second, TileMode.CLAMP)
                self._gradient_key = key
            paint.setShader(self._gradient)
            paint.setAlpha(self.alpha)
        else:
            paint.setShader(None)
            paint.setColor(_with_alpha(self.color, self.alpha))
        canvas.save()
        canvas.translate(bounds.left, bounds.top)
        if self.drawAvatarBackground:
            if self.roundRadius > 0:
                canvas.drawRoundRect(RectF(0.0, 0.0, size, size), self.roundRadius, self.roundRadius, paint)
            else:
                canvas.drawCircle(size / 2.0, size / 2.0, size / 2.0, paint)
        if self._custom_icon is not None:
            width, height = self._custom_icon.getIntrinsicWidth(), self._custom_icon.getIntrinsicHeight()
            left, top = (size - width) // 2, (size - height) // 2
            self._custom_icon.setBounds(left, top, left + width, top + height)
            self._custom_icon.draw(canvas)
        elif self.stringBuilder:
            text = utf16(self.stringBuilder.upper())
            width = self.namePaint.measureText(text)
            metrics = self.namePaint.getFontMetrics()
            height = metrics.descent - metrics.ascent
            canvas.drawText(text, (size - width) / 2.0, (size - height) / 2.0 - metrics.ascent, self.namePaint)
        canvas.restore()


def _bold():
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.bold()


@java_interface('org.telegram.messenger.ImageReceiver$ImageReceiverDelegate')
class ImageReceiverDelegate(JavaObject):
    def didSetImage(self, image_receiver, set_image, thumb, memory):
        pass

    def onAnimationReady(self, image_receiver):
        pass


_decode_lock = threading.Lock()


@java_class('org.telegram.messenger.ImageReceiver')
class ImageReceiver(JavaObject):
    ImageReceiverDelegate = ImageReceiverDelegate

    def __init__(self, parent_view=None):
        self.parentView = parent_view
        self.currentAccount = 0
        self.imageX = 0.0
        self.imageY = 0.0
        self.imageW = 0.0
        self.imageH = 0.0
        self.roundRadius = array_type('int')(4)
        self.currentAlpha = 1.0
        self.overrideAlpha = 1.0
        self.visible = True
        self.attached = False
        self.autoRepeat = 1
        self.allowStartAnimation = True
        self.allowLoadingOnAttachedOnly = False
        self.crossfadeWithOldImage = False
        self.delegate = None
        self.currentImageLocation = None
        self.currentImageFilter = None
        self.currentImageKey = None
        self.currentThumbDrawable = None
        self.currentParentObject = None
        self.currentExt = None
        self.currentCacheType = 0
        self.currentSize = 0
        self._drawable = None
        self._color_filter = None
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG)
        self._generation = 0

    def setParentView(self, view):
        self.parentView = view

    def getParentView(self):
        return self.parentView

    def setCurrentAccount(self, account):
        self.currentAccount = int(account)

    def setDelegate(self, delegate):
        self.delegate = delegate

    def setImageCoords(self, x, y=None, width=None, height=None):
        if y is None:
            x, y, width, height = x.left, x.top, x.width(), x.height()
        self.imageX, self.imageY, self.imageW, self.imageH = float(x), float(y), float(width), float(height)

    def setImageX(self, value):
        self.imageX = float(value)

    def setImageY(self, value):
        self.imageY = float(value)

    def setImageWidth(self, value):
        self.imageW = float(value)

    def setImageHeight(self, value):
        self.imageH = float(value)

    def getImageX(self):
        return self.imageX

    def getImageY(self):
        return self.imageY

    def getImageWidth(self):
        return self.imageW

    def getImageHeight(self):
        return self.imageH

    def getCenterX(self):
        return self.imageX + self.imageW / 2.0

    def getCenterY(self):
        return self.imageY + self.imageH / 2.0

    def setRoundRadius(self, *values):
        if len(values) == 1 and not isinstance(values[0], int):
            values = tuple(values[0])
        if len(values) == 1:
            values = values * 4
        for index in range(4):
            self.roundRadius[index] = int(values[index])

    def getRoundRadius(self, *arguments):
        return self.roundRadius

    def setAlpha(self, value):
        self.overrideAlpha = float(value)

    def getAlpha(self):
        return self.overrideAlpha

    def setVisible(self, value, invalidate=True):
        self.visible = bool(value)
        if invalidate:
            self.invalidate()

    def getVisible(self):
        return self.visible

    def setColorFilter(self, color_filter):
        self._color_filter = color_filter

    def setAutoRepeat(self, value):
        self.autoRepeat = int(value)

    def setAllowStartAnimation(self, value):
        self.allowStartAnimation = bool(value)

    def setAllowLoadingOnAttachedOnly(self, value):
        self.allowLoadingOnAttachedOnly = bool(value)

    def setCrossfadeWithOldImage(self, value):
        self.crossfadeWithOldImage = bool(value)

    def startAnimation(self, *arguments):
        drawable = self._drawable
        if isinstance(drawable, Animatable) and self.allowStartAnimation:
            drawable.start()

    def stopAnimation(self):
        drawable = self._drawable
        if isinstance(drawable, Animatable):
            drawable.stop()

    def invalidate(self):
        if self.parentView is not None:
            self.parentView.invalidate()

    def onAttachedToWindow(self):
        self.attached = True
        if self.allowLoadingOnAttachedOnly and self.currentImageLocation is not None and self._drawable is None:
            self._load(self.currentImageLocation, self._generation)
        return True

    def onDetachedFromWindow(self):
        self.attached = False

    def isAttachedToWindow(self):
        return self.attached

    def getDrawable(self):
        return self._drawable if self._drawable is not None else self.currentThumbDrawable

    def getBitmap(self):
        drawable = self._drawable
        return drawable.getBitmap() if isinstance(drawable, BitmapDrawable) else None

    def hasImageSet(self):
        return self._drawable is not None or self.currentThumbDrawable is not None or self.currentImageLocation is not None

    def hasBitmapImage(self):
        return isinstance(self._drawable, BitmapDrawable)

    def hasNotThumb(self):
        return self._drawable is not None

    def getImageLocation(self):
        return self.currentImageLocation

    def getImageKey(self):
        return self.currentImageKey

    def getParentObject(self):
        return self.currentParentObject

    def clearImage(self):
        self._generation += 1
        self._drawable = None
        self.currentThumbDrawable = None
        self.currentImageLocation = None
        self.currentImageKey = None
        self.invalidate()

    def setImageBitmap(self, value):
        self._generation += 1
        self.currentImageLocation = None
        self.currentImageKey = None
        if value is None or isinstance(value, Drawable):
            self._drawable = value
        else:
            self._drawable = BitmapDrawable(None, value)
        self.invalidate()
        self._did_set(True, False, True)

    def setImage(self, image_location, image_filter, *arguments):
        from onegram.emulation.telegram_media import ImageLocation
        self._generation += 1
        generation = self._generation
        thumb = next((argument for argument in arguments if isinstance(argument, Drawable)), None)
        strings = [argument for argument in arguments if isinstance(argument, str)]
        self.currentExt = strings[-1] if strings else None
        self.currentParentObject = next((argument for argument in arguments
                                         if argument is not None and not isinstance(argument, (str, int, float, Drawable, ImageLocation))), None)
        self.currentImageLocation = image_location
        self.currentImageFilter = image_filter
        self.currentThumbDrawable = thumb
        self._drawable = None
        if image_location is None:
            self.currentImageKey = None
            self.invalidate()
            self._did_set(False, thumb is not None, False)
            return
        self.currentImageKey = image_location.getKey(None, None, False) + ('@' + image_filter if image_filter else '')
        from onegram.emulation.telegram_media import ImageLoader
        cached = ImageLoader.getInstance().getImageFromMemory(self.currentImageKey)
        if cached is not None:
            self._drawable = cached
            self.invalidate()
            self._did_set(True, False, True)
            return
        self.invalidate()
        if self.allowLoadingOnAttachedOnly and not self.attached:
            return
        self._load(image_location, generation)

    def setForUserOrChat(self, value, avatar_drawable, *arguments):
        from onegram.emulation.telegram_media import ImageLocation
        location = ImageLocation.getForUserOrChat(value, ImageLocation.TYPE_SMALL) if value is not None else None
        self.setImage(location, '50_50', avatar_drawable, value, 0)

    def _did_set(self, set_image, thumb, memory):
        if self.delegate is not None:
            from onegram.emulation.android_app import _call
            _call(self.delegate, 'didSetImage', self, set_image, thumb, memory)

    def _apply(self, generation, path):
        if generation != self._generation or path is None:
            return
        from onegram.emulation.android_graphics_factory import BitmapFactory
        with _decode_lock:
            bitmap = BitmapFactory.decodeFile(path)
        if bitmap is None:
            return
        drawable = BitmapDrawable(None, bitmap)
        from onegram.emulation.telegram_media import ImageLoader
        ImageLoader.getInstance().putImageToCache(drawable, self.currentImageKey)
        self._drawable = drawable
        self.invalidate()
        self._did_set(True, False, False)

    def _load(self, location, generation):
        from onegram.native import native_views
        if location.path is not None:
            if os.path.exists(location.path):
                self._apply(generation, location.path)
            return
        target = location.document if location.document is not None else location.photo
        if target is None:
            return
        from onegram.emulation.telegram_media import FileLoader
        loader = FileLoader.getInstance(self.currentAccount)
        existing = loader.getPathToAttach(target, True)
        if existing is not None and os.path.exists(str(existing)):
            self._apply(generation, str(existing))
            return
        from onegram.emulation import telegram_core

        def finished(path, error):
            native_views.post(lambda: self._apply(generation, path))
        telegram_core.download(target, str(existing), lambda loaded, total: None, finished)

    def draw(self, canvas):
        if not self.visible or self.imageW <= 0 or self.imageH <= 0:
            return False
        drawable = self._drawable if self._drawable is not None else self.currentThumbDrawable
        if drawable is None:
            return False
        alpha = int(255 * self.currentAlpha * self.overrideAlpha)
        left, top = int(self.imageX), int(self.imageY)
        right, bottom = int(self.imageX + self.imageW), int(self.imageY + self.imageH)
        radius = max(self.roundRadius)
        canvas.save()
        if radius > 0:
            from onegram.emulation.android_graphics_geometry import Path
            clip = Path()
            radii = [float(self.roundRadius[0])] * 2 + [float(self.roundRadius[1])] * 2 + [float(self.roundRadius[2])] * 2 + \
                [float(self.roundRadius[3])] * 2
            clip.addRoundRect(RectF(left, top, right, bottom), radii, Path.Direction.CW)
            canvas.clipPath(clip)
        if isinstance(drawable, BitmapDrawable) and drawable.getBitmap() is not None:
            bitmap = drawable.getBitmap()
            from onegram.emulation.android_graphics_rect import Rect
            source = _center_crop(bitmap.getWidth(), bitmap.getHeight(), right - left, bottom - top)
            self._paint.setAlpha(alpha)
            self._paint.setColorFilter(self._color_filter)
            canvas.drawBitmap(bitmap, Rect(*source), Rect(left, top, right, bottom), self._paint)
        else:
            drawable.setBounds(left, top, right, bottom)
            drawable.setAlpha(alpha)
            drawable.draw(canvas)
        canvas.restore()
        return True


def _center_crop(width, height, target_width, target_height):
    if width <= 0 or height <= 0 or target_width <= 0 or target_height <= 0:
        return 0, 0, width, height
    scale = max(target_width / float(width), target_height / float(height))
    crop_width, crop_height = target_width / scale, target_height / scale
    left = (width - crop_width) / 2.0
    top = (height - crop_height) / 2.0
    return int(left), int(top), int(left + crop_width), int(top + crop_height)


@java_class('org.telegram.ui.Components.BackupImageView')
class BackupImageView(View):
    def __init__(self, context, *arguments):
        View.__init__(self, context)
        self.imageReceiver = ImageReceiver(self)
        self.imageReceiver.setAllowLoadingOnAttachedOnly(True)
        self.width = -1
        self.height = -1
        self.avatarDrawable = None
        self.blurAllowed = False

    def getImageReceiver(self):
        return self.imageReceiver

    def getAvatarDrawable(self):
        if self.avatarDrawable is None:
            self.avatarDrawable = AvatarDrawable()
        return self.avatarDrawable

    def setImage(self, location, image_filter, *arguments):
        self.imageReceiver.setImage(location, image_filter, *arguments)

    def setForUserOrChat(self, value, avatar_drawable, *arguments):
        self.imageReceiver.setForUserOrChat(value, avatar_drawable, *arguments)

    def setImageBitmap(self, bitmap):
        self.imageReceiver.setImageBitmap(bitmap)

    def setImageResource(self, resource, *arguments):
        from onegram.emulation import android_resources
        drawable = android_resources.drawable(resource) if resource else None
        if drawable is not None and arguments:
            from onegram.emulation.android_graphics_color import PorterDuff, PorterDuffColorFilter
            drawable.setColorFilter(PorterDuffColorFilter(int(arguments[0]), PorterDuff.Mode.MULTIPLY))
        self.imageReceiver.setImageBitmap(drawable)
        self.invalidate()

    def setImageDrawable(self, drawable):
        previous = getattr(self, '_animated_emoji', None)
        if previous is not None:
            previous.removeView(self)
        self._animated_emoji = None
        self.imageReceiver.setImageBitmap(drawable)
        self.invalidate()

    def setAnimatedEmojiDrawable(self, drawable):
        self.setImageDrawable(drawable)
        if drawable is not None:
            self._animated_emoji = drawable
            drawable.addView(self)

    def setRoundRadius(self, *values):
        self.imageReceiver.setRoundRadius(*values)
        self.invalidate()

    def getRoundRadius(self):
        return self.imageReceiver.getRoundRadius()

    def setAspectFit(self, value):
        self._aspect_fit = bool(value)

    def setSize(self, width, height):
        self.width = int(width)
        self.height = int(height)
        self.invalidate()

    def setHasBlur(self, value):
        self.blurAllowed = bool(value)

    def setColorFilter(self, color_filter):
        self.imageReceiver.setColorFilter(color_filter)
        self.invalidate()

    def onAttachedToWindow(self):
        View.onAttachedToWindow(self)
        self.imageReceiver.onAttachedToWindow()

    def onDetachedFromWindow(self):
        View.onDetachedFromWindow(self)
        self.imageReceiver.onDetachedFromWindow()
        animated = getattr(self, '_animated_emoji', None)
        if animated is not None:
            animated.removeView(self)

    def onDraw(self, canvas):
        receiver = self.imageReceiver
        if self.width != -1 and self.height != -1:
            receiver.setImageCoords((self.getWidth() - self.width) / 2.0, (self.getHeight() - self.height) / 2.0, self.width, self.height)
        else:
            receiver.setImageCoords(0, 0, self.getWidth(), self.getHeight())
        receiver.draw(canvas)
