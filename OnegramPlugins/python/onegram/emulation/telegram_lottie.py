import itertools
import threading

from onegram import lifecycle, objc
from onegram.emulation.android_graphics_bitmap import Bitmap, Config
from onegram.emulation.android_graphics_drawable import Drawable
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.java_lang import IllegalArgumentException, UnsupportedOperationException
from onegram.jvm import JavaObject, java_class

_handles = {}
_handle_lock = threading.RLock()
_handle_numbers = itertools.count(1)


def _path(value):
    return str(value.getAbsolutePath()) if hasattr(value, 'getAbsolutePath') else str(value)


def _info(path, width, height):
    if not objc.available():
        raise UnsupportedOperationException('RLottie requires the native Onegram TGS renderer')
    try:
        result = objc.ObjCClass('OGPluginCompatLottie').send('infoForPath:width:height:', path, width, height)
        return objc.to_python(result) if result is not None else None
    except objc.ObjCError as error:
        raise UnsupportedOperationException('Onegram TGS renderer is unavailable: %s' % error)


def _frame(path, width, height, index, bitmap):
    if bitmap is None or bitmap.getWidth() != width or bitmap.getHeight() != height or bitmap.getConfig() is not Config.ARGB_8888:
        return False
    try:
        result = objc.ObjCClass('OGPluginCompatLottie').send('frameForPath:width:height:index:', path, width, height, index)
        pixels = objc.to_python(result) if result is not None else None
    except objc.ObjCError:
        return False
    if not isinstance(pixels, bytes) or len(pixels) != width * height * 4:
        return False
    bitmap._store_raw(pixels)
    bitmap.mark_modified()
    return True


def _release_handles(record):
    with _handle_lock:
        for handle in tuple(_handles):
            if lifecycle.belongs(_handles[handle][4], record):
                del _handles[handle]


lifecycle.on_release(_release_handles)


@java_class('org.telegram.ui.Components.RLottieNative')
class RLottieNative(JavaObject):
    @staticmethod
    def create(path, json, width, height, metadata, *arguments):
        width, height = int(width), int(height)
        if width < 1 or height < 1 or width > 1024 or height > 1024:
            raise IllegalArgumentException('RLottie dimensions must be in the range 1..1024')
        source = _path(path)
        info = _info(source, width, height)
        if not info:
            return 0
        count, fps = int(info['frames']), float(info['fps'])
        if metadata is not None and len(metadata) >= 2:
            metadata[0], metadata[1] = count, int(round(fps))
        with _handle_lock:
            handle = next(_handle_numbers)
            _handles[handle] = (source, width, height, count, lifecycle.capture())
        return handle

    @staticmethod
    def getFrame(handle, frame, bitmap, *arguments):
        with _handle_lock:
            entry = _handles.get(int(handle))
        if entry is None or not lifecycle.active(entry[4]):
            return -5
        path, width, height, count, _ = entry
        return 0 if _frame(path, width, height, int(frame) % count, bitmap) else -5

    @staticmethod
    def destroy(handle):
        with _handle_lock:
            _handles.pop(int(handle), None)


@java_class('org.telegram.ui.Components.RLottieDrawable')
class RLottieDrawable(Drawable):
    def __init__(self, file, *arguments):
        Drawable.__init__(self)
        parameters = arguments[1:] if arguments and isinstance(arguments[0], str) else arguments
        if len(parameters) < 2:
            raise IllegalArgumentException('RLottieDrawable requires width and height')
        self._path = _path(file)
        self._width = int(parameters[0])
        self._height = int(parameters[1])
        if self._width < 1 or self._height < 1 or self._width > 1024 or self._height > 1024:
            raise IllegalArgumentException('RLottie dimensions must be in the range 1..1024')
        self._info = _info(self._path, self._width, self._height)
        self._current = 0
        self._bitmap = None
        self._decoded = -1
        self._invalidate_on_progress = False

    def getFramesCount(self):
        return int(self._info['frames']) if self._info else 0

    def getDuration(self):
        count = self.getFramesCount()
        return int(round(count * 1000.0 / float(self._info['fps']))) if count else 0

    def setCurrentFrame(self, frame, *arguments):
        count = self.getFramesCount()
        self._current = int(frame) % count if count else 0
        if self._invalidate_on_progress:
            self.invalidateSelf()

    def setInvalidateOnProgressSet(self, enabled):
        self._invalidate_on_progress = bool(enabled)

    def setAllowDecodeSingleFrame(self, enabled):
        self._allow_single_frame = bool(enabled)

    def getAnimatedBitmap(self):
        if not self._info:
            return None
        if self._bitmap is None or self._bitmap.isRecycled():
            self._bitmap = Bitmap.createBitmap(self._width, self._height, Config.ARGB_8888)
            self._decoded = -1
        if self._decoded != self._current:
            if not _frame(self._path, self._width, self._height, self._current, self._bitmap):
                return None
            self._decoded = self._current
        return self._bitmap

    def getFirstFrame(self, bitmap):
        return True if _frame(self._path, self._width, self._height, 0, bitmap) else None

    def getIntrinsicWidth(self):
        return self._width

    def getIntrinsicHeight(self):
        return self._height

    def draw(self, canvas):
        bitmap = self.getAnimatedBitmap()
        if bitmap is None:
            return
        bounds = self.getBounds()
        if bounds.isEmpty():
            canvas.drawBitmap(bitmap, 0.0, 0.0, Paint())
        else:
            canvas.drawBitmap(bitmap, None, bounds, Paint())
