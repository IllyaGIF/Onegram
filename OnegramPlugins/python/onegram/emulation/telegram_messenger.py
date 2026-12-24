import hashlib
import math
import os
import random as _random
import threading
import time

from onegram import jvm, lifecycle, scope, sink
from onegram.emulation import java_lang
from onegram.emulation import telegram_notifications_data as _notifications
from onegram.jcollections import ArrayList, HashMap
from onegram.jvm import JavaObject, java_class, java_interface, signature, variants


def _call(target, method, *arguments):
    if target is None:
        return None
    handler = getattr(target, method, None)
    if handler is not None:
        return handler(*arguments)
    if callable(target):
        return target(*arguments)
    raise jvm.require_class('java.lang.ClassCastException')._python_class('%r does not implement %s' % (target, method))


def _metrics():
    from onegram.native import native_views, uikit
    if native_views.available():
        density = uikit.screen_scale()
        width, height = uikit.screen_size_points()
        application = uikit.cls('UIApplication').sharedApplication()
        frame = application.send('statusBarFrame')
        status = min(frame.size.width, frame.size.height)
    else:
        density, width, height, status = 2.0, 320.0, 480.0, 20.0
    return density, int(round(width * density)), int(round(height * density)), int(math.ceil(status * density))


@java_class('org.telegram.messenger.BuildConfig')
class BuildConfig(JavaObject):
    DEBUG = False
    APPLICATION_ID = 'com.exteragram.messenger'
    BUILD_TYPE = 'release'
    DEBUG_VERSION = False
    DEBUG_PRIVATE_VERSION = False
    BUNDLE = False
    BETA_URL = ''


@java_class('org.telegram.messenger.BuildVars')
class BuildVars(JavaObject):
    DEBUG_VERSION = False
    LOGS_ENABLED = False
    DEBUG_PRIVATE_VERSION = False
    USE_CLOUD_STRINGS = True
    CHECK_UPDATES = False
    NO_SCOPED_STORAGE = False
    APP_ID = 4
    APP_HASH = ''
    IS_BILLING_UNAVAILABLE = True
    SUPPORTS_PASSKEYS = False

    @staticmethod
    def useInvoiceBilling():
        return True

    @staticmethod
    def isBetaApp():
        return False

    @staticmethod
    def isHuaweiStoreApp():
        return False

    @staticmethod
    def isStandaloneApp():
        return True

    @staticmethod
    def getSmsHash():
        return ''


def _configure_build_vars():
    from onegram import versions
    BuildVars.BUILD_VERSION_STRING = versions.APP_VERSION
    BuildVars.BUILD_VERSION = versions.APP_VERSION_CODE
    BuildConfig.BUILD_VERSION_STRING = versions.APP_VERSION
    BuildConfig.VERSION_NAME = versions.APP_VERSION
    BuildConfig.VERSION_CODE = versions.APP_VERSION_CODE
    BuildVars.LOGS_ENABLED = _developer_mode()
    BuildVars.DEBUG_VERSION = BuildVars.LOGS_ENABLED


def _developer_mode():
    try:
        from onegram import plugins
        return bool(plugins.manager().developer_mode)
    except Exception:
        return False


@java_class('org.telegram.messenger.FileLog')
class FileLog(JavaObject):
    @staticmethod
    def _write(priority, message, error=None):
        text = ''
        if isinstance(message, BaseException):
            message, error = None, message
        if message is not None:
            text = str(message)
        if error is not None:
            import traceback
            text = (text + '\n' if text else '') + ''.join(traceback.format_exception(type(error), error, error.__traceback__))
        sink.write(priority, 'tmessages', text)

    @staticmethod
    def d(message):
        FileLog._write(3, message)

    @staticmethod
    def w(message, error=None):
        FileLog._write(5, message, error)

    @staticmethod
    def e(message, error=None):
        FileLog._write(6, message, error)

    @staticmethod
    def fatal(error, *arguments):
        FileLog._write(7, None, error if isinstance(error, BaseException) else None)

    @staticmethod
    def dump(*arguments):
        FileLog._write(3, ' '.join(str(argument) for argument in arguments))

    @staticmethod
    def getNetworkLogPath():
        return ''

    @staticmethod
    def isDebugEnabled():
        return BuildVars.LOGS_ENABLED


@java_class('org.telegram.messenger.DispatchQueue')
class DispatchQueue(java_lang.Thread):
    def __init__(self, name='queue', start=True, priority=None):
        java_lang.Thread.__init__(self, str(name))
        self._handler = None
        self._ready = threading.Condition(threading.Lock())
        self._last_task_time = 0
        self._process_priority = priority
        if start:
            self.start()

    def run(self):
        from onegram.emulation.android_os import Handler, Looper, Process, SystemClock
        looper = Looper.prepare()
        if self._process_priority is not None:
            Process.setThreadPriority(int(self._process_priority))
        queue = self

        class _QueueHandler(Handler):
            def dispatchMessage(self, message):
                Handler.dispatchMessage(self, message)
                queue._last_task_time = SystemClock.uptimeMillis()

            def handleMessage(self, message):
                queue.handleMessage(message)
        with self._ready:
            self._handler = _QueueHandler(looper)
            self._ready.notify_all()
        Looper.loop()

    def _await_handler(self):
        from onegram import jthreads
        if self._handler is None:
            jthreads.wait_on(self._ready, None, lambda: self._handler is not None or not self.isAlive())
        return self._handler

    def isReady(self):
        return self._handler is not None

    def getHandler(self):
        return self._await_handler()

    def handleMessage(self, message):
        pass

    def getLastTaskTime(self):
        return self._last_task_time

    def sendMessage(self, message, delay=0):
        handler = self._await_handler()
        if handler is None:
            return False
        return handler.sendMessageDelayed(message, delay) if delay > 0 else handler.sendMessage(message)

    def postRunnable(self, runnable, delay=0):
        handler = self._await_handler()
        if handler is None:
            return False
        return handler.postDelayed(runnable, delay) if delay > 0 else handler.post(runnable)

    def postToFrontRunnable(self, runnable):
        handler = self._await_handler()
        return handler is not None and handler.postAtFrontOfQueue(runnable)

    def cancelRunnable(self, runnable):
        handler = self._await_handler()
        if handler is not None:
            handler.removeCallbacks(runnable)

    def cancelRunnables(self, runnables):
        handler = self._await_handler()
        if handler is not None:
            for runnable in runnables:
                handler.removeCallbacks(runnable)

    def cleanupQueue(self):
        handler = self._await_handler()
        if handler is not None:
            handler.removeCallbacksAndMessages(None)

    def isEmpty(self):
        handler = self._await_handler()
        return handler is None or not handler.hasMessagesOrCallbacks()

    def recycle(self):
        handler = self._await_handler()
        if handler is not None:
            handler.getLooper().quit()


_queue_names = frozenset(('stageQueue', 'globalQueue', 'cacheClearQueue', 'searchQueue', 'phoneBookQueue',
                          'themeQueue', 'externalNetworkQueue', 'videoPlayerQueue'))
_queue_lock = threading.Lock()


class _UtilitiesType(jvm.JavaType):
    def __getattr__(cls, name):
        if name in _queue_names:
            with _queue_lock:
                queue = cls.__dict__.get(name)
                if queue is None:
                    queue = DispatchQueue(name)
                    type.__setattr__(cls, name, queue)
                return queue
        return super().__getattr__(name)


@java_class('org.telegram.messenger.Utilities')
class Utilities(JavaObject, metaclass=_UtilitiesType):
    random = _random.SystemRandom()
    fastRandom = _random.Random()

    @java_interface('org.telegram.messenger.Utilities$Callback')
    class Callback(JavaObject):
        def run(self, argument):
            pass

    @java_interface('org.telegram.messenger.Utilities$Callback0Return')
    class Callback0Return(JavaObject):
        def run(self):
            return None

    @java_interface('org.telegram.messenger.Utilities$Callback2')
    class Callback2(JavaObject):
        def run(self, first, second):
            pass

    @java_interface('org.telegram.messenger.Utilities$Callback3')
    class Callback3(JavaObject):
        def run(self, first, second, third):
            pass

    @java_interface('org.telegram.messenger.Utilities$Callback4')
    class Callback4(JavaObject):
        def run(self, first, second, third, fourth):
            pass

    @java_interface('org.telegram.messenger.Utilities$CallbackReturn')
    class CallbackReturn(JavaObject):
        def run(self, argument):
            return None

    @java_interface('org.telegram.messenger.Utilities$Callback2Return')
    class Callback2Return(JavaObject):
        def run(self, first, second):
            return None

    @java_interface('org.telegram.messenger.Utilities$CallbackVoidReturn')
    class CallbackVoidReturn(JavaObject):
        def run(self):
            return None

    @java_interface('org.telegram.messenger.Utilities$Callback3Return')
    class Callback3Return(JavaObject):
        def run(self, first, second, third):
            return None

    @java_interface('org.telegram.messenger.Utilities$Callback4Return')
    class Callback4Return(JavaObject):
        def run(self, first, second, third, fourth):
            return None

    @java_interface('org.telegram.messenger.Utilities$Callback5')
    class Callback5(JavaObject):
        def run(self, first, second, third, fourth, fifth):
            pass

    @java_interface('org.telegram.messenger.Utilities$Callback5Return')
    class Callback5Return(JavaObject):
        def run(self, first, second, third, fourth, fifth):
            return None

    @java_interface('org.telegram.messenger.Utilities$IndexedConsumer')
    class IndexedConsumer(JavaObject):
        def accept(self, value, index):
            pass

    @staticmethod
    def clamp(value, maximum, minimum):
        return max(min(value, maximum), minimum)

    @staticmethod
    def parseInt(text):
        import re
        if text is None:
            return 0
        match = re.search(r'-?\d+', str(text))
        if match is None:
            return 0
        value = int(match.group(0))
        return max(-2147483648, min(2147483647, value))

    @staticmethod
    def parseLong(text):
        import re
        if text is None:
            return 0
        match = re.search(r'-?\d+', str(text))
        return int(match.group(0)) if match else 0

    @staticmethod
    def parseDouble(text):
        try:
            return float(str(text))
        except (TypeError, ValueError):
            return 0.0

    @staticmethod
    def bytesToHex(data):
        return ''.join('%02X' % (value & 0xff) for value in data) if data is not None else ''

    @staticmethod
    def hexToBytes(text):
        return bytes.fromhex(str(text)) if text else None

    @staticmethod
    def MD5(text):
        if text is None:
            return None
        return hashlib.md5(str(text).encode('utf-8')).hexdigest()

    @staticmethod
    def computeSHA1(data, offset=0, length=None):
        payload = bytes(data)[offset:None if length is None else offset + length]
        return hashlib.sha1(payload).digest()

    @staticmethod
    def computeSHA256(*arguments):
        digest = hashlib.sha256()
        for argument in arguments:
            if isinstance(argument, (bytes, bytearray, list)):
                digest.update(bytes(bytearray(value & 0xff for value in argument)) if isinstance(argument, list) else bytes(argument))
        return digest.digest()

    @staticmethod
    def computeSHA512(*arguments):
        digest = hashlib.sha512()
        for argument in arguments:
            if isinstance(argument, (bytes, bytearray)):
                digest.update(bytes(argument))
        return digest.digest()

    @staticmethod
    def bytesToLong(data):
        data = bytes(data)
        return int.from_bytes(data[:8], 'big', signed=True)

    @staticmethod
    def stackBlurBitmap(bitmap, radius):
        import _onegram_graphics as native
        bitmap.check_recycled("Can't blur a recycled bitmap")
        native.stack_blur(bitmap.pixel_buffer(), bitmap.row_bytes(), bitmap.getWidth(), bitmap.getHeight(), int(radius))
        bitmap.mark_modified()

    @staticmethod
    def blurBitmap(bitmap, radius, *arguments):
        Utilities.stackBlurBitmap(bitmap, radius)

    @staticmethod
    def stackBlurBitmapMax(bitmap, *arguments):
        from onegram.emulation.android_graphics_bitmap import Bitmap
        result = Bitmap.createBitmap(bitmap)
        Utilities.stackBlurBitmap(result, 10)
        return result

    @staticmethod
    def stackBlurBitmapWithScaleFactor(bitmap, factor):
        from onegram.emulation.android_graphics_bitmap import Bitmap
        width = max(1, int(bitmap.getWidth() / float(factor)))
        height = max(1, int(bitmap.getHeight() / float(factor)))
        result = Bitmap.createScaledBitmap(bitmap, width, height, True)
        Utilities.stackBlurBitmap(result, max(7, int(max(width, height) / 180.0)))
        return result

    @staticmethod
    def doCallbacks(*callbacks):
        def run_next(index):
            if index < len(callbacks):
                _call(callbacks[index], 'run', lambda: run_next(index + 1))
        run_next(0)

    @staticmethod
    def raceCallbacks(done, *callbacks):
        state = {'finished': False}

        def finish():
            if not state['finished']:
                state['finished'] = True
                _call(done, 'run')
        for callback in callbacks:
            _call(callback, 'run', finish)

    @staticmethod
    def getOrDefault(mapping, key, default):
        value = mapping.get(key) if mapping is not None else None
        return default if value is None else value

    @staticmethod
    def isNullOrEmpty(collection):
        return collection is None or len(collection) == 0



class _UICallbacks(object):
    def __init__(self):
        self._lock = threading.Lock()
        self._tokens = {}

    def post(self, runnable, delay):
        from onegram.native import native_views
        token = object()
        key = id(runnable)
        with self._lock:
            self._tokens.setdefault(key, []).append((token, runnable))

        def run():
            with self._lock:
                entries = self._tokens.get(key)
                if not entries or all(entry[0] is not token for entry in entries):
                    return
                entries[:] = [entry for entry in entries if entry[0] is not token]
                if not entries:
                    self._tokens.pop(key, None)
            _call(runnable, 'run')
        native_views.post(run, max(0, int(delay)) / 1000.0)

    def cancel(self, runnable):
        with self._lock:
            self._tokens.pop(id(runnable), None)


_ui_callbacks = _UICallbacks()


@java_class('org.telegram.messenger.AndroidUtilities')
class AndroidUtilities(JavaObject):
    FLAG_TAG_BR = 1
    FLAG_TAG_BOLD = 2
    FLAG_TAG_COLOR = 4
    FLAG_TAG_URL = 8
    FLAG_TAG_ALL = 11
    REPLACING_TAG_TYPE_LINK = 0
    REPLACING_TAG_TYPE_BOLD = 1
    REPLACING_TAG_TYPE_LINKBOLD = 2
    REPLACING_TAG_TYPE_UNDERLINE = 3
    STICKERS_PLACEHOLDER_PACK_NAME = 'tg_placeholders_android'
    TYPEFACE_ROBOTO_MEDIUM = 'fonts/rmedium.ttf'
    TYPEFACE_ROBOTO_MEDIUM_ITALIC = 'fonts/rmediumitalic.ttf'
    TYPEFACE_ROBOTO_MONO = 'fonts/rmono.ttf'
    TYPEFACE_MERRIWEATHER_BOLD = 'fonts/mw_bold.ttf'
    TYPEFACE_COURIER_NEW_BOLD = 'fonts/courier_new_bold.ttf'
    numbersSignatureArray = ['', 'K', 'M', 'B', 'T', 'P']
    density = 2.0
    statusBarHeight = 40
    navigationBarHeight = 0
    roundMessageSize = 0
    roundPlayingMessageSize = 0
    roundMessageInset = 0
    leftBaseline = 72
    usingHardwareInput = False
    isInMultiwindow = False
    incorrectDisplaySizeFix = False
    firstConfigurationWas = True
    screenRefreshRate = 60.0
    screenMaxRefreshRate = 60.0
    screenRefreshTime = 1000.0 / 60.0
    touchSlop = 16.0
    photoSize = None
    highQualityPhotoSize = None
    mediumTypeface = None
    accelerateInterpolator = None
    decelerateInterpolator = None
    overshootInterpolator = None

    @staticmethod
    def dp(value):
        value = float(value)
        if value == 0:
            return 0
        return int(math.ceil(AndroidUtilities.density * value))

    @staticmethod
    def dpr(value):
        value = float(value)
        if value == 0:
            return 0
        return int(round(AndroidUtilities.density * value))

    @staticmethod
    def dp2(value):
        value = float(value)
        if value == 0:
            return 0
        return int(math.floor(AndroidUtilities.density * value))

    @staticmethod
    def dpf2(value):
        value = float(value)
        if value == 0:
            return 0.0
        return AndroidUtilities.density * value

    @staticmethod
    def sp(value):
        return AndroidUtilities.dp(value)

    @staticmethod
    def compare(left, right):
        return (left > right) - (left < right)

    @staticmethod
    def runOnUIThread(runnable, delay=0):
        if runnable is None:
            return
        _ui_callbacks.post(runnable, delay)

    @staticmethod
    def cancelRunOnUIThread(runnable):
        if runnable is not None:
            _ui_callbacks.cancel(runnable)

    @staticmethod
    def executeOnUIThread(runnable):
        AndroidUtilities.runOnUIThread(runnable)

    @staticmethod
    def bold():
        from onegram.emulation.android_graphics_text_typeface import Typeface
        return Typeface.DEFAULT_BOLD

    @staticmethod
    def getTypeface(asset_path):
        from onegram.emulation.android_graphics_text_typeface import Typeface
        path = str(asset_path or '')
        if 'mono' in path:
            return Typeface.MONOSPACE
        if 'italic' in path and 'medium' in path:
            return Typeface.create(Typeface.DEFAULT_BOLD, Typeface.BOLD_ITALIC)
        if 'italic' in path:
            return Typeface.create(Typeface.DEFAULT, Typeface.ITALIC)
        if 'medium' in path or 'bold' in path:
            return Typeface.DEFAULT_BOLD
        if os.path.isfile(path):
            return Typeface.createFromFile(path)
        return Typeface.DEFAULT

    @staticmethod
    def _proxy_url(intent):
        from onegram.emulation.android_content import Intent
        data = intent.getData() if intent is not None and intent.getAction() == Intent.ACTION_VIEW else None
        address = data.toString() if data is not None else ''
        prefix = address.split('?', 1)[0].rstrip('/').lower()
        kind = prefix.rsplit('/', 1)[-1].rsplit(':', 1)[-1]
        known = prefix.startswith('tg:') or any(prefix.endswith('//%s/%s' % (host, kind)) for host in ('t.me', 'telegram.me', 'telegram.dog'))
        return address if known and kind in ('proxy', 'socks') and '?' in address else None

    @signature('android.app.Activity', 'android.content.Intent', returns='boolean')
    def handleProxyIntent(activity, intent):
        from onegram.emulation import telegram_core
        address = AndroidUtilities._proxy_url(intent)
        return address is not None and bool(telegram_core.open_url(address))

    handleProxyIntent = staticmethod(handleProxyIntent)

    @staticmethod
    def addToClipboard(text, html=None):
        from onegram.emulation.android_content import ClipData, Context
        from onegram.emulation import telegram_core
        try:
            manager = telegram_core.application_context().getSystemService(Context.CLIPBOARD_SERVICE)
            manager.setPrimaryClip(ClipData.newPlainText('label', '' if text is None else str(text)))
            return True
        except Exception as error:
            FileLog.e(error)
            return False

    @staticmethod
    def shouldShowClipboardToast():
        return True

    @staticmethod
    def showKeyboard(view):
        if view is None:
            return False
        view.requestFocus()
        from onegram.native import native_views
        return native_views.show_keyboard(view)

    @staticmethod
    def hideKeyboard(view):
        if view is None:
            return
        from onegram.native import native_views
        native_views.hide_keyboard(view)

    @staticmethod
    def isKeyboardShowed(view):
        from onegram.native import native_views
        return native_views.keyboard_visible()

    @staticmethod
    def getStatusBarHeight(context=None):
        return AndroidUtilities.statusBarHeight

    @staticmethod
    def fillStatusBarHeight(context, force=False):
        _refresh_metrics()

    @staticmethod
    def checkDisplaySize(context=None, configuration=None):
        _refresh_metrics()

    @staticmethod
    def getRealScreenSize():
        from onegram.emulation.android_graphics_rect import Point
        return Point(AndroidUtilities.displaySize.x, AndroidUtilities.displaySize.y + AndroidUtilities.statusBarHeight)

    @staticmethod
    def getPhotoSize(high_quality=False):
        return 2560 if high_quality else 1280

    @staticmethod
    def getMinTabletSide():
        return min(AndroidUtilities.displaySize.x, AndroidUtilities.displaySize.y)

    @staticmethod
    def isTablet():
        from onegram.native import native_views, uikit
        if not native_views.available():
            return False
        device = uikit.cls('UIDevice').currentDevice()
        return device.responds('userInterfaceIdiom') and int(device.send('userInterfaceIdiom')) == 1

    @staticmethod
    def isSmallTablet():
        return AndroidUtilities.isTablet() and min(AndroidUtilities.displaySize.x, AndroidUtilities.displaySize.y) / AndroidUtilities.density <= 690

    @staticmethod
    def isSmallScreen():
        return max(AndroidUtilities.displaySize.x, AndroidUtilities.displaySize.y) / AndroidUtilities.density <= 650

    @staticmethod
    def isRTL(text):
        if text is None:
            return False
        from onegram.emulation import telegram_locale
        for character in str(text):
            import unicodedata
            direction = unicodedata.bidirectional(character)
            if direction in ('R', 'AL'):
                return True
            if direction == 'L':
                return False
        return telegram_locale.is_rtl()

    @staticmethod
    def isAccessibilityScreenReaderEnabled():
        return False

    @staticmethod
    def isAccessibilityTouchExplorationEnabled():
        return False

    @staticmethod
    def shouldEnableAnimation():
        return True

    @staticmethod
    def getShadowHeight():
        density = AndroidUtilities.density
        if density >= 4.0:
            return 3
        if density >= 2.0:
            return 2
        return 1

    @staticmethod
    def getPixelsInCM(centimeters, is_x):
        return centimeters / 2.54 * 163.0 * AndroidUtilities.density

    @staticmethod
    def lerp(*arguments):
        if len(arguments) == 3 and isinstance(arguments[0], (list, tuple)):
            first, second, factor = arguments
            return [first[index] + (second[index] - first[index]) * factor for index in range(len(first))]
        start, end, factor = arguments[:3]
        if isinstance(start, int) and isinstance(end, int) and not isinstance(start, bool):
            return int(start + float(factor) * (end - start))
        return start + float(factor) * (end - start)

    @staticmethod
    def ilerp(value, start, end):
        if end == start:
            return 0.0
        return (float(value) - start) / (end - start)

    @staticmethod
    def lerpAngle(start, end, factor):
        delta = ((end - start + 360 + 180) % 360) - 180
        return (start + delta * factor + 360) % 360

    @staticmethod
    def lerpColor(start, end, factor):
        from onegram.emulation.android_graphics_color import Color
        factor = max(0.0, min(1.0, float(factor)))
        return Color.argb(
            int(Color.alpha(start) + (Color.alpha(end) - Color.alpha(start)) * factor),
            int(Color.red(start) + (Color.red(end) - Color.red(start)) * factor),
            int(Color.green(start) + (Color.green(end) - Color.green(start)) * factor),
            int(Color.blue(start) + (Color.blue(end) - Color.blue(start)) * factor))

    @staticmethod
    def multiplyAlphaComponent(color, factor):
        from onegram.emulation.android_graphics_color import Color
        return Color.argb(int(Color.alpha(color) * float(factor)), Color.red(color), Color.green(color), Color.blue(color))

    @staticmethod
    def computePerceivedBrightness(color):
        from onegram.emulation.android_graphics_color import Color
        return (Color.red(color) * 0.2126 + Color.green(color) * 0.7152 + Color.blue(color) * 0.0722) / 255.0

    @staticmethod
    def isDarkColor(color):
        return AndroidUtilities.computePerceivedBrightness(color) < 0.721

    @staticmethod
    def getColorDistance(first, second):
        from onegram.emulation.android_graphics_color import Color
        red_mean = (Color.red(first) + Color.red(second)) / 2.0
        red = Color.red(first) - Color.red(second)
        green = Color.green(first) - Color.green(second)
        blue = Color.blue(first) - Color.blue(second)
        return (((512 + red_mean) * red * red) / 256.0) + 4 * green * green + (((767 - red_mean) * blue * blue) / 256.0)

    @staticmethod
    def RGBtoHSB(red, green, blue):
        import colorsys
        hue, saturation, value = colorsys.rgb_to_hsv(red / 255.0, green / 255.0, blue / 255.0)
        return [hue, saturation, value]

    @staticmethod
    def HSBtoRGB(hue, saturation, brightness):
        import colorsys
        red, green, blue = colorsys.hsv_to_rgb(float(hue) % 1.0, float(saturation), float(brightness))
        return (0xff << 24 | int(red * 255 + 0.5) << 16 | int(green * 255 + 0.5) << 8 | int(blue * 255 + 0.5)) - 0x100000000

    @staticmethod
    def rgbToHsv(red, green=None, blue=None):
        if green is None:
            from onegram.emulation.android_graphics_color import Color
            red, green, blue = Color.red(red), Color.green(red), Color.blue(red)
        import colorsys
        hue, saturation, value = colorsys.rgb_to_hsv(red / 255.0, green / 255.0, blue / 255.0)
        return [hue, saturation, value]

    @staticmethod
    def hsvToColor(hue, saturation, value):
        return AndroidUtilities.HSBtoRGB(hue, saturation, value)

    @staticmethod
    def getAverageColor(first, second):
        from onegram.emulation.android_graphics_color import Color
        return Color.argb(255, (Color.red(first) + Color.red(second)) // 2, (Color.green(first) + Color.green(second)) // 2, (Color.blue(first) + Color.blue(second)) // 2)

    @staticmethod
    def getOffsetColor(first, second, offset, alpha):
        from onegram.emulation.android_graphics_color import Color
        offset = float(offset)
        return Color.argb(int((Color.alpha(first) + (Color.alpha(second) - Color.alpha(first)) * offset) * float(alpha)),
                          int(Color.red(first) + (Color.red(second) - Color.red(first)) * offset),
                          int(Color.green(first) + (Color.green(second) - Color.green(first)) * offset),
                          int(Color.blue(first) + (Color.blue(second) - Color.blue(first)) * offset))

    @staticmethod
    def formatFileSize(size, remove_zero=False, make_short=False):
        size = int(size)
        if size == 0:
            return '0 KB'
        if size < 1024:
            return '%d B' % size
        if size < 1024 * 1024:
            value = size / 1024.0
            return '%d KB' % int(value) if remove_zero and (value - int(value)) * 10 < 1 else '%.1f KB' % value
        if size < 1000 * 1024 * 1024:
            value = size / 1024.0 / 1024.0
            return '%d MB' % int(value) if remove_zero and (value - int(value)) * 10 < 1 else '%.1f MB' % value
        value = size / 1024.0 / 1024.0 / 1024.0
        return '%d GB' % int(value) if remove_zero and (value - int(value)) * 10 < 1 else '%.1f GB' % value

    @staticmethod
    def formatCount(count):
        count = int(count)
        if count < 1000:
            return str(count)
        result = []
        while count != 0:
            remainder = count % 1000
            count //= 1000
            result.insert(0, ('%03d' % remainder) if count > 0 else str(remainder))
        return ','.join(result)

    @staticmethod
    def formatWholeNumber(value, minimum):
        value = int(value)
        if value == 0:
            return '0'
        number = float(value)
        if minimum == 0:
            minimum = value
        if minimum < 1000:
            return AndroidUtilities.formatCount(value)
        count = 0
        while minimum >= 1000 and count < len(AndroidUtilities.numbersSignatureArray) - 1:
            minimum /= 1000
            number /= 1000
            count += 1
        if number < 0.1:
            return '0'
        if number * 10 == int(number * 10):
            return '%s%s' % (AndroidUtilities.formatCount(int(number)) if number == int(number) else ('%.1f' % number), AndroidUtilities.numbersSignatureArray[count])
        return '%.1f%s' % (int(number * 10) / 10.0, AndroidUtilities.numbersSignatureArray[count])

    @staticmethod
    def formatShortDuration(duration):
        return AndroidUtilities.formatDuration(duration, False)

    @staticmethod
    def formatLongDuration(duration):
        return AndroidUtilities.formatDuration(duration, True)

    @staticmethod
    def formatDuration(duration, is_long=False):
        duration = int(duration)
        hours = duration // 3600
        minutes = duration // 60 % 60
        seconds = duration % 60
        if hours == 0:
            return '%02d:%02d' % (minutes, seconds) if is_long else '%d:%02d' % (minutes, seconds)
        return '%d:%02d:%02d' % (hours, minutes, seconds)

    @staticmethod
    def formatFullDuration(duration):
        return AndroidUtilities.formatDuration(duration, True)

    @staticmethod
    def formatDurationNoHours(duration, is_long=False):
        duration = int(duration)
        minutes = duration // 60
        seconds = duration % 60
        return '%02d:%02d' % (minutes, seconds) if is_long else '%d:%02d' % (minutes, seconds)

    @staticmethod
    def formatVideoDuration(position, duration):
        return '%s / %s' % (AndroidUtilities.formatShortDuration(position), AndroidUtilities.formatShortDuration(duration))

    @staticmethod
    def formatTimestamp(seconds):
        return AndroidUtilities.formatShortDuration(seconds)

    @staticmethod
    def generateFileName(kind, extension):
        stamp = time.strftime('%Y%m%d_%H%M%S')
        prefix = {0: 'IMG', 1: 'VID'}.get(int(kind), 'FILE')
        return '%s_%s_%d.%s' % (prefix, stamp, _random.randint(0, 9999), extension or 'dat')

    @staticmethod
    def getCacheDir():
        from onegram import paths
        from onegram.emulation.java_io import File
        return File(paths.get('cache'))

    @staticmethod
    def getLogsDir():
        from onegram import paths
        from onegram.emulation.java_io import File
        return File(paths.get('logs'))

    @staticmethod
    def getSharingDirectory():
        from onegram import paths
        from onegram.emulation.java_io import File
        directory = os.path.join(paths.get('cache'), 'sharing')
        os.makedirs(directory, exist_ok=True)
        return File(directory)

    @staticmethod
    def readRes(*arguments):
        target = arguments[-1]
        from onegram.emulation import android_resources
        if isinstance(target, int):
            data = android_resources.raw(target)
            return data.decode('utf-8') if data is not None else None
        path = target.getAbsolutePath() if hasattr(target, 'getAbsolutePath') else str(target)
        try:
            with open(path, 'r', encoding='utf-8') as handle:
                return handle.read()
        except OSError:
            return None

    @staticmethod
    def copyFile(source, destination):
        import shutil
        source_path = source.getAbsolutePath() if hasattr(source, 'getAbsolutePath') else None
        destination_path = destination.getAbsolutePath() if hasattr(destination, 'getAbsolutePath') else str(destination)
        try:
            if source_path is not None:
                shutil.copyfile(source_path, destination_path)
            else:
                with open(destination_path, 'wb') as handle:
                    handle.write(bytes(source.readAllBytes()) if hasattr(source, 'readAllBytes') else source.read())
            return True
        except OSError as error:
            FileLog.e(error)
            return False

    @staticmethod
    def getStringBytes(text):
        return str(text).encode('utf-8')

    @staticmethod
    def getTrimmedString(text):
        return str(text).strip() if text is not None else text

    @staticmethod
    def trim(text, *arguments):
        return str(text).strip() if text is not None else None

    @staticmethod
    def superTrim(text):
        return ' '.join(str(text).split()) if text is not None else None

    @staticmethod
    def isNumeric(text):
        return text is not None and str(text).isdigit()

    @staticmethod
    def isWhitespace(character):
        return str(character).isspace()

    @staticmethod
    def isPunctuationCharacter(character):
        import unicodedata
        return unicodedata.category(str(character)[:1] or ' ').startswith('P')

    @staticmethod
    def removeDiacritics(text):
        import unicodedata
        if text is None:
            return None
        return ''.join(character for character in unicodedata.normalize('NFD', str(text)) if unicodedata.category(character) != 'Mn')

    @staticmethod
    def translitSafe(text):
        from onegram.emulation import telegram_translit
        return telegram_translit.translit(text)

    @staticmethod
    def escape(text):
        import html
        return html.escape(str(text), quote=False) if text is not None else None

    @staticmethod
    def indexOfIgnoreCase(text, search):
        return str(text).lower().find(str(search).lower())

    @staticmethod
    def charSequenceContains(text, search):
        return text is not None and search is not None and str(search) in str(text)

    @staticmethod
    def charSequenceIndexOf(text, search, start=0):
        return str(text).find(str(search), int(start))

    @staticmethod
    def concat(*parts):
        from onegram.emulation.android_text import SpannableStringBuilder
        builder = SpannableStringBuilder()
        for part in parts:
            if part is not None:
                builder.append(part)
        return builder

    @staticmethod
    def replaceTags(text, flags=11, *arguments):
        from onegram.emulation import telegram_text
        return telegram_text.replace_tags(text, flags)

    @staticmethod
    def replaceSingleTag(text, *arguments):
        from onegram.emulation import telegram_text
        return telegram_text.replace_single_tag(text, *arguments)

    @staticmethod
    def replaceSingleLink(text, color, *arguments):
        from onegram.emulation import telegram_text
        return telegram_text.replace_single_link(text, color, *arguments)

    @staticmethod
    def replaceCharSequence(what, source, replacement):
        from onegram.emulation import telegram_text
        return telegram_text.replace_char_sequence(what, source, replacement)

    @staticmethod
    def replaceMultipleCharSequence(what, source, replacement):
        from onegram.emulation import telegram_text
        return telegram_text.replace_char_sequence(what, source, replacement, every=True)

    @staticmethod
    def replaceNewLines(text):
        return str(text).replace('\n', ' ') if text is not None else None

    @staticmethod
    def replaceTwoNewLinesToOne(text):
        import re
        return re.sub(r'\n{2,}', '\n', str(text)) if text is not None else None

    @staticmethod
    def premiumText(text, runnable):
        from onegram.emulation import telegram_text
        return telegram_text.replace_single_link(text, None, runnable)

    @staticmethod
    def removeFromParent(view):
        if view is not None and view.getParent() is not None:
            view.getParent().removeView(view)

    @staticmethod
    def setViewLayoutMargins(view, left, top, right, bottom):
        params = view.getLayoutParams()
        if params is not None and hasattr(params, 'setMargins'):
            params.setMargins(int(left), int(top), int(right), int(bottom))
            view.setLayoutParams(params)

    @staticmethod
    def updateViewVisibilityAnimated(view, show, scale=1.0, animated=True):
        from onegram.emulation.android_view import View
        if view is None:
            return
        if not animated:
            view.animate().cancel()
            view.setVisibility(View.VISIBLE if show else View.GONE)
            view.setAlpha(1.0 if show else 0.0)
            view.setScaleX(1.0)
            view.setScaleY(1.0)
            return
        if show:
            if view.getVisibility() != View.VISIBLE:
                view.setVisibility(View.VISIBLE)
                view.setAlpha(0.0)
                view.setScaleX(scale)
                view.setScaleY(scale)
            view.animate().alpha(1.0).scaleX(1.0).scaleY(1.0).setDuration(150).start()
        else:
            view.animate().alpha(0.0).scaleY(scale).scaleX(scale).setDuration(150).withEndAction(lambda: view.setVisibility(View.GONE)).start()

    @staticmethod
    def updateViewShow(view, show, scale=True, animated=True, *arguments):
        AndroidUtilities.updateViewVisibilityAnimated(view, show, 0.5 if scale else 1.0, animated)

    @staticmethod
    def shakeView(view, *arguments):
        AndroidUtilities.shakeViewSpring(view)

    @staticmethod
    def shakeViewSpring(view, *arguments):
        if view is None:
            return
        offset = float(arguments[0]) if arguments and isinstance(arguments[0], (int, float)) else 10.0
        distance = AndroidUtilities.dp(offset)
        finish = arguments[-1] if arguments and not isinstance(arguments[-1], (int, float)) else None
        sequence = [distance, -distance, distance * 0.6, -distance * 0.6, distance * 0.3, 0]
        animator = view.animate()

        def step(index):
            if index >= len(sequence):
                if finish is not None:
                    _call(finish, 'run')
                return
            view.animate().translationX(sequence[index]).setDuration(60).withEndAction(lambda: step(index + 1)).start()
        animator.cancel()
        step(0)
        from onegram.native import native_views
        native_views.haptic(1)

    @staticmethod
    def vibrateCursor(view):
        from onegram.native import native_views
        native_views.haptic(9)

    @staticmethod
    def doOnLayout(view, runnable):
        if view.isLaidOut() if hasattr(view, 'isLaidOut') else False:
            _call(runnable, 'run')
            return

        class _Listener(object):
            def onLayoutChange(self, target, *rest):
                target.removeOnLayoutChangeListener(self)
                _call(runnable, 'run')
        view.addOnLayoutChangeListener(_Listener())

    @staticmethod
    def doOnPreDraw(view, runnable):
        view.post(runnable)

    @staticmethod
    def getHostAuthority(address, remove_www=False):
        from urllib.parse import urlsplit
        if address is None:
            return None
        try:
            parts = urlsplit(str(address))
            host, port = parts.hostname, parts.port
        except ValueError:
            return None
        if not host:
            return None
        if remove_www and host.startswith('www.'):
            host = host[4:]
        return host if port is None else '%s:%d' % (host, port)

    @staticmethod
    def allGlobalViews():
        from onegram.emulation import android_window
        return ArrayList([overlay.root for overlay in android_window.overlays()])

    @staticmethod
    def findActivity(context):
        from onegram.emulation import android_app
        return android_app.find_activity(context)

    @staticmethod
    def getActivity():
        from onegram.emulation import android_app
        return android_app.current_activity()

    @staticmethod
    def isActivityRunning(activity):
        return activity is not None

    @signature('java.io.File', 'java.lang.String', 'java.lang.String', 'android.app.Activity', 'org.telegram.ui.ActionBar.Theme$ResourcesProvider', 'boolean', returns='boolean')
    def _open_file_for_view(file, file_name, mime_type, activity, resources_provider, restrict):
        from onegram.emulation import telegram_core
        return telegram_core.open_document(file.getAbsolutePath()) if file is not None and file.exists() else False

    @signature('org.telegram.messenger.MessageObject', 'android.app.Activity', 'org.telegram.ui.ActionBar.Theme$ResourcesProvider', 'boolean', returns='boolean')
    def _open_message_for_view(message, activity, resources_provider, restrict):
        from onegram.emulation.telegram_media import FileLoader
        file = FileLoader.getInstance(message.currentAccount).getPathToMessage(message.messageOwner)
        return AndroidUtilities.openForView(file, message.getFileName(), message.getMimeType(), activity, resources_provider, restrict)

    @signature('org.telegram.tgnet.TLRPC$Document', 'boolean', 'android.app.Activity', returns='boolean')
    def _open_document_for_view(document, force_cache, activity):
        from onegram.emulation.telegram_media import FileLoader
        from onegram.emulation.telegram_core import selected_account
        file = FileLoader.getInstance(selected_account()).getPathToAttach(document, True)
        return AndroidUtilities.openForView(file, FileLoader.getAttachFileName(document), document.mime_type, activity, None, False)

    openForView = staticmethod(variants(_open_file_for_view, _open_message_for_view, _open_document_for_view))

    @staticmethod
    def openDocument(message_object, activity, fragment):
        from onegram.emulation import telegram_core
        path = message_object.getFilePath() if hasattr(message_object, 'getFilePath') else None
        return telegram_core.open_document(path) if path else False

    @staticmethod
    def openSharing(fragment, url):
        from onegram.emulation import telegram_core
        telegram_core.share(str(url), [])

    @staticmethod
    def setLightStatusBar(window, enabled, *arguments):
        from onegram.native import native_views
        native_views.set_light_status_bar(bool(enabled))

    _adjust_owner = 0

    @staticmethod
    def setLightNavigationBar(target, enabled):
        from onegram.emulation.android_view import View
        view = target.getDecorView() if hasattr(target, 'getDecorView') else target
        if view is None:
            return
        flags = view.getSystemUiVisibility()
        if enabled:
            flags |= View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        else:
            flags &= ~View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        view.setSystemUiVisibility(flags)

    @staticmethod
    def setNavigationBarColor(window, color, *arguments):
        if window is None:
            return
        window.setNavigationBarColor(int(color))
        callback = arguments[1] if len(arguments) > 1 else None
        if callback is not None:
            _call(callback, 'run', int(color))

    @staticmethod
    def _soft_input(activity, mode):
        window = activity.getWindow() if activity is not None and hasattr(activity, 'getWindow') else None
        if window is not None:
            window.setSoftInputMode(mode)

    @staticmethod
    def requestAdjustResize(activity, class_guid):
        AndroidUtilities._adjust_owner = int(class_guid)
        AndroidUtilities._soft_input(activity, 0x10)

    @staticmethod
    def requestAdjustNothing(activity, class_guid):
        AndroidUtilities._adjust_owner = int(class_guid)
        AndroidUtilities._soft_input(activity, 0x30)

    @staticmethod
    def removeAdjustResize(activity, class_guid):
        if AndroidUtilities._adjust_owner == int(class_guid):
            AndroidUtilities._adjust_owner = 0
            AndroidUtilities._soft_input(activity, 0x20)

    @staticmethod
    def lockOrientation(*arguments):
        from onegram.native import native_views
        native_views.lock_orientation(True)

    @staticmethod
    def unlockOrientation(*arguments):
        from onegram.native import native_views
        native_views.lock_orientation(False)

    @staticmethod
    def setPreferredMaxRefreshRate(*arguments):
        window = arguments[0] if arguments and hasattr(arguments[0], 'getAttributes') else None
        if window is None:
            return
        attributes = window.getAttributes()
        attributes.preferredMaxDisplayRefreshRate = float(AndroidUtilities.screenMaxRefreshRate)
        window.setAttributes(attributes)

    @staticmethod
    def makeAccessibilityAnnouncement(text):
        from onegram.native import native_views
        native_views.accessibility_announcement('' if text is None else str(text))

    @staticmethod
    def recycleBitmap(bitmap):
        if bitmap is not None:
            bitmap.recycle()

    @staticmethod
    def recycleBitmaps(bitmaps):
        for bitmap in bitmaps or ():
            AndroidUtilities.recycleBitmap(bitmap)

    @staticmethod
    def getScaledBitmap(max_width, max_height, path, *arguments):
        from onegram.emulation.android_graphics_bitmap import Bitmap
        from onegram.emulation.android_graphics_factory import BitmapFactory
        bitmap = BitmapFactory.decodeFile(path)
        if bitmap is None:
            return None
        factor = min(float(max_width) / bitmap.getWidth(), float(max_height) / bitmap.getHeight(), 1.0)
        if factor >= 1.0:
            return bitmap
        return Bitmap.createScaledBitmap(bitmap, max(1, int(bitmap.getWidth() * factor)), max(1, int(bitmap.getHeight() * factor)), True)

    @staticmethod
    def calcBitmapColor(bitmap):
        from onegram.emulation.uikit_graphics import average_color
        return average_color(bitmap)

    @staticmethod
    def calcDrawableColor(drawable):
        from onegram.emulation.uikit_graphics import average_drawable_color
        color = average_drawable_color(drawable)
        return [color, color, color, color]

    @staticmethod
    def getDominantColor(bitmap):
        from onegram.emulation.uikit_graphics import average_color
        return average_color(bitmap)

    @staticmethod
    def randomOf(*values):
        return _random.choice(values) if values else None

    @staticmethod
    def quietSleep(milliseconds):
        time.sleep(max(0, int(milliseconds)) / 1000.0)

    @staticmethod
    def distance(x1, y1, x2, y2):
        return math.hypot(float(x2) - float(x1), float(y2) - float(y1))

    @staticmethod
    def scaleRect(rect, factor, *arguments):
        center_x, center_y = (rect.centerX(), rect.centerY()) if len(arguments) < 2 else (arguments[0], arguments[1])
        rect.set(center_x - (center_x - rect.left) * factor, center_y - (center_y - rect.top) * factor,
                 center_x + (rect.right - center_x) * factor, center_y + (rect.bottom - center_y) * factor)

    @staticmethod
    def cancelRunOnUIThreads(*runnables):
        for runnable in runnables:
            AndroidUtilities.cancelRunOnUIThread(runnable)

    @staticmethod
    def getCurrentKeyboardLanguage():
        from onegram.native import native_views
        return native_views.keyboard_languages()

    @staticmethod
    def needShowPasscode(*arguments):
        from onegram.emulation import telegram_core
        return telegram_core.passcode_locked()

    @staticmethod
    def isSafeToShow(context):
        return True

    @staticmethod
    def hasDialogOnTop(fragment):
        return False

    @staticmethod
    def getVibrator():
        from onegram.emulation.android_os import Vibrator
        return Vibrator()

    @staticmethod
    def vibrate(view):
        from onegram.native import native_views
        native_views.haptic(0)

    @staticmethod
    def allowScreenCapture():
        return True

    @staticmethod
    def logFlagSecure():
        FileLog.d('flagSecure: %d window(s) requested FLAG_SECURE' % AndroidUtilities._flag_secure_count())

    @staticmethod
    def _flag_secure_count():
        from onegram.emulation import android_app
        from onegram.emulation.android_view_extra import WindowManager
        count = 0
        for activity in android_app.activities():
            if activity.getWindow().getFlags() & WindowManager.LayoutParams.FLAG_SECURE:
                count += 1
        return count

    @staticmethod
    def getRootView(view=None):
        return view.getRootView() if view is not None else None

    @staticmethod
    def findChildViewUnder(parent, x, y):
        for index in range(parent.getChildCount() - 1, -1, -1):
            child = parent.getChildAt(index)
            if child.getVisibility() == 0 and child.getLeft() <= x <= child.getRight() and child.getTop() <= y <= child.getBottom():
                return child
        return None

    @staticmethod
    def getViewPositionInParent(view, parent, position):
        x = y = 0.0
        current = view
        while current is not None and current is not parent:
            x += current.getX()
            y += current.getY()
            current = current.getParent()
        position[0] = x
        position[1] = y
        return position

    @staticmethod
    def forEachViews(parent, consumer):
        from onegram.emulation.android_view import ViewGroup
        if isinstance(parent, ViewGroup):
            for index in range(parent.getChildCount()):
                child = parent.getChildAt(index)
                _call(consumer, 'accept', child)
                AndroidUtilities.forEachViews(child, consumer)

    @staticmethod
    def notifyDataSetChanged(view):
        adapter = view.getAdapter() if hasattr(view, 'getAdapter') else None
        if adapter is not None:
            adapter.notifyDataSetChanged()

    @staticmethod
    def updateVisibleRows(list_view):
        AndroidUtilities.notifyDataSetChanged(list_view)

    @staticmethod
    def getWallpaperRotation(angle, inverted):
        return int(angle) + (180 if inverted else 0)

    @staticmethod
    def doSafe(runnable):
        try:
            _call(runnable, 'run')
        except Exception as error:
            FileLog.e(error)

    @staticmethod
    def printStackTrace(*arguments):
        import traceback
        sink.write(3, 'tmessages', ''.join(traceback.format_stack()))

    @staticmethod
    def appCenterLog(error):
        FileLog.e(error)


def _refresh_metrics():
    from onegram.emulation.android_graphics_rect import Point, Rect, RectF
    density, width, height, status = _metrics()
    AndroidUtilities.density = density
    AndroidUtilities.statusBarHeight = status
    AndroidUtilities.navigationBarHeight = 0
    if not isinstance(getattr(AndroidUtilities, 'displaySize', None), Point):
        AndroidUtilities.displaySize = Point()
    AndroidUtilities.displaySize.set(width, height - status)
    AndroidUtilities.displayMetrics = None
    AndroidUtilities.roundMessageSize = int(min(width, height) * 0.6)
    AndroidUtilities.roundPlayingMessageSize = int(min(width, height) - AndroidUtilities.dp(28))
    AndroidUtilities.roundMessageInset = AndroidUtilities.dp(2)
    AndroidUtilities.touchSlop = 8.0 * density
    AndroidUtilities.leftBaseline = 72
    if not isinstance(getattr(AndroidUtilities, 'rectTmp', None), RectF):
        AndroidUtilities.rectTmp = RectF()
        AndroidUtilities.rectTmp2 = Rect()
        AndroidUtilities.pointTmp2 = [0, 0]


def _configure_android_utilities():
    from onegram.emulation import android_util, android_view_animation
    _refresh_metrics()
    AndroidUtilities.displayMetrics = android_util.DisplayMetrics()
    AndroidUtilities.accelerateInterpolator = android_view_animation.AccelerateInterpolator(1.0)
    AndroidUtilities.decelerateInterpolator = android_view_animation.DecelerateInterpolator()
    AndroidUtilities.overshootInterpolator = android_view_animation.OvershootInterpolator()
    from onegram.emulation.android_graphics_text_typeface import Typeface
    AndroidUtilities.mediumTypeface = Typeface.DEFAULT_BOLD


def _application_base():
    from onegram.emulation.android_app import Application
    return Application


@java_class('org.telegram.messenger.ApplicationLoader')
class ApplicationLoader(_application_base()):
    applicationLoaderInstance = None
    applicationContext = None
    applicationHandler = None
    mainInterfacePaused = False
    mainInterfacePausedStageQueue = False
    externalInterfacePaused = False
    mainInterfaceStopped = False
    canDrawOverlays = False
    startTime = int(time.time() * 1000)
    isScreenOn = True
    hasPlayServices = False

    @staticmethod
    def getFilesDirFixed():
        from onegram import paths
        from onegram.emulation.java_io import File
        return File(paths.get('files'))

    @staticmethod
    def getApplicationId():
        from onegram import runtime
        return runtime.config().get('bundle_identifier') or 'org.onegram'

    @staticmethod
    def isNetworkOnline():
        from onegram.emulation import telegram_core
        return telegram_core.network_available()

    @staticmethod
    def isNetworkOnlineFast():
        return ApplicationLoader.isNetworkOnline()

    @staticmethod
    def isConnectedOrConnectingToWiFi():
        return ApplicationLoader.isConnectedToWiFi()

    @staticmethod
    def isConnectedToWiFi():
        from onegram.native import native_views
        return native_views.wifi_connected()

    @staticmethod
    def isRoaming():
        return False

    @staticmethod
    def getAutodownloadNetworkType():
        return 1 if ApplicationLoader.isConnectedToWiFi() else 0

    @staticmethod
    def getCurrentNetworkType():
        return ApplicationLoader.getAutodownloadNetworkType()

    applicationInited = False

    @staticmethod
    def postInitApplication():
        ApplicationLoader.applicationInited = True

    @staticmethod
    def startPushService():
        from onegram.emulation import telegram_core
        telegram_core.register_push()

    @staticmethod
    def isStandaloneBuild():
        return ApplicationLoader.applicationLoaderInstance.isStandalone()

    @staticmethod
    def isBetaBuild():
        return ApplicationLoader.applicationLoaderInstance.isBeta()

    @staticmethod
    def isHuaweiStoreBuild():
        return ApplicationLoader.applicationLoaderInstance.isHuaweiBuild()

    @staticmethod
    def isAndroidTestEnvironment():
        return ApplicationLoader.applicationLoaderInstance.isAndroidTestEnv()

    def isHuaweiBuild(self):
        return False

    def isStandalone(self):
        return False

    def isBeta(self):
        return False

    def isAndroidTestEnv(self):
        return False

    def parseTLUpdate(self, constructor):
        return None

    def processUpdate(self, account, update):
        pass

    @staticmethod
    def appCenterLog(error):
        FileLog.e(error)

    @staticmethod
    def logDualCamera(success, vendor=False):
        FileLog.d('dual camera: success=%s vendor=%s' % (bool(success), bool(vendor)))


@java_class('org.telegram.messenger.ApplicationLoaderImpl')
class ApplicationLoaderImpl(ApplicationLoader):
    def isStandalone(self):
        return True


def _configure_application_loader():
    from onegram.emulation import telegram_core
    from onegram.emulation.android_os import Handler, Looper
    ApplicationLoader.applicationContext = telegram_core.application_context()
    ApplicationLoader.applicationLoaderInstance = ApplicationLoader.applicationContext
    ApplicationLoader.applicationHandler = Handler(Looper.getMainLooper())


@java_class('org.telegram.messenger.LocaleController$LocaleInfo')
class LocaleInfo(JavaObject):
    def __init__(self, short_name='en', name='English', name_english='English'):
        self.shortName = short_name
        self.name = name
        self.nameEnglish = name_english
        self.pluralLangCode = short_name.split('_')[0].split('-')[0]
        self.baseLangCode = None
        self.pathToFile = None
        self.version = 0
        self.baseVersion = 0
        self.serverIndex = 0
        self.builtIn = short_name == 'en'
        self.isRtl = False

    def getKey(self):
        return self.shortName

    def getLangCode(self):
        return self.shortName.replace('_', '-')

    def isLocal(self):
        return False

    def isUnofficial(self):
        return False

    def hasBaseLang(self):
        return False

    def isBuiltIn(self):
        return self.builtIn


_LANGUAGE_NAMES = {
    'en': ('English', 'English'), 'ru': ('Русский', 'Russian'), 'uk': ('Українська', 'Ukrainian'), 'be': ('Беларуская', 'Belarusian'),
    'de': ('Deutsch', 'German'), 'es': ('Español', 'Spanish'), 'fr': ('Français', 'French'), 'it': ('Italiano', 'Italian'),
    'pt-br': ('Português (Brasil)', 'Portuguese (Brazil)'), 'pl': ('Polski', 'Polish'), 'tr': ('Türkçe', 'Turkish'), 'ar': ('العربية', 'Arabic'),
    'fa': ('فارسی', 'Persian'), 'he': ('עברית', 'Hebrew'), 'id': ('Bahasa Indonesia', 'Indonesian'), 'ko': ('한국어', 'Korean'),
    'ja': ('日本語', 'Japanese'), 'zh-hans': ('简体中文', 'Chinese (Simplified)'), 'zh-hant': ('正體中文', 'Chinese (Traditional)'),
    'uz': ('O‘zbek', 'Uzbek'), 'kk': ('Қазақша', 'Kazakh'), 'nl': ('Nederlands', 'Dutch'), 'ms': ('Bahasa Melayu', 'Malay'),
    'ca': ('Català', 'Catalan'), 'hr': ('Hrvatski', 'Croatian'), 'cs': ('Čeština', 'Czech'), 'fi': ('Suomi', 'Finnish'),
    'hu': ('Magyar', 'Hungarian'), 'sr': ('Српски', 'Serbian'), 'sk': ('Slovenčina', 'Slovak'), 'sv': ('Svenska', 'Swedish'),
}


def _format_string(text, arguments):
    from onegram.emulation.java_util_formatter import format_text
    return format_text(text, *arguments)


def _string_key(arguments):
    key = None
    resource = None
    for argument in arguments:
        if isinstance(argument, str) and key is None:
            key = argument
        elif isinstance(argument, int) and not isinstance(argument, bool) and resource is None:
            resource = argument
    if resource:
        from onegram.emulation import android_resources
        name = android_resources.name_of(resource, 'string')
        if name is not None:
            key = name
    return key


_HOUR_FORMATTERS = {
    'formatterDay': 'formatterDay',
    'formatterDayWithSeconds': 'formatterDayWithSeconds',
    'formatterConstDay': 'formatterDay',
    'formatterStats': 'formatterStats',
    'formatterBannedUntil': 'formatterBannedUntil',
    'formatterBannedUntilThisYear': 'formatterBannedUntilThisYear',
}
_DATE_FORMATTERS = {
    'formatterYear': 'formatterYear',
    'formatterYearMax': 'formatterYearMax',
    'formatterWeek': 'formatterWeek',
    'formatterWeekLong': 'formatterWeekLong',
    'formatterMonth': 'formatterMonth',
    'formatterMonthYear': 'formatterMonthYear',
    'formatterMonthOnly': 'formatterMonthOnly',
    'formatterDayMonth': 'formatterMonth',
    'formatterBoostExpired': 'formatterBoostExpired',
    'formatterGiveawayCard': 'formatterGiveawayCard',
    'formatterGiveawayMonthDay': 'formatterGiveawayMonthDay',
    'formatterGiveawayMonthDayYear': 'formatterGiveawayMonthDayYear',
    'chatDate': 'chatDate',
    'chatFullDate': 'chatFullDate',
    'formatterScheduleDay': 'chatDate',
    'formatterScheduleYear': 'chatFullDate',
}


def _formatter_getter(name):
    @signature(returns='org.telegram.messenger.time.FastDateFormat')
    def getter(self):
        return self._named_formatter(name)
    getter.__name__ = 'get' + name[0].upper() + name[1:]
    return getter


@java_class('org.telegram.messenger.LocaleController')
class LocaleController(JavaObject):
    isRTL = False
    nameDisplayOrder = 1
    is24HourFormat = True
    LocaleInfo = LocaleInfo
    __java_instance_fields__ = dict.fromkeys((*_HOUR_FORMATTERS, *_DATE_FORMATTERS), 'org.telegram.messenger.time.FastDateFormat')
    _instance = None

    def __init__(self):
        from onegram.emulation.java_locale import Locale
        self.currentLocale = Locale.getDefault()
        self._formatters = {}
        self.currentPluralRules = True

    @staticmethod
    def getInstance():
        if LocaleController._instance is None:
            LocaleController._instance = LocaleController()
        return LocaleController._instance

    def _reset(self):
        from onegram.emulation import telegram_locale
        from onegram.emulation.java_locale import Locale
        self.currentLocale = Locale.getDefault()
        self._formatters = {}
        LocaleController.isRTL = telegram_locale.is_rtl()
        LocaleController.nameDisplayOrder = 2 if telegram_locale.base_code() == 'ko' else 1

    def getCurrentLocale(self):
        return self.currentLocale

    def getCurrentLocaleInfo(self):
        from onegram.emulation import telegram_locale
        code = telegram_locale.code()
        name, english = _LANGUAGE_NAMES.get(code, _LANGUAGE_NAMES.get(telegram_locale.base_code(), (code, code)))
        info = LocaleInfo(code.replace('-', '_'), name, english)
        info.isRtl = telegram_locale.is_rtl()
        return info

    def getLanguageOverride(self):
        return None

    def getSystemLocaleStringIso639(self):
        return LocaleController.getLocaleStringIso639()

    def isCurrentLocalLocale(self):
        return False

    def getTranslitString(self, text, *arguments):
        from onegram.emulation import telegram_translit
        return telegram_translit.translit(text)

    def _formatter(self, key, pattern_key):
        formatter_instance = self._formatters.get(key)
        if formatter_instance is None:
            from onegram.emulation.telegram_time_format import FastDateFormat
            formatter_instance = FastDateFormat.getInstance(LocaleController.getString(pattern_key), self.currentLocale)
            self._formatters[key] = formatter_instance
        return formatter_instance

    def _named_formatter(self, name):
        pattern = _DATE_FORMATTERS.get(name)
        if pattern is None:
            pattern = _HOUR_FORMATTERS[name] + ('24H' if LocaleController.is24HourFormat else '12H')
        return self._formatter(name, pattern)

    for _name in (*_HOUR_FORMATTERS, *_DATE_FORMATTERS):
        locals()['get' + _name[0].upper() + _name[1:]] = _formatter_getter(_name)
    del _name

    def __getattr__(self, name):
        if name in _HOUR_FORMATTERS or name in _DATE_FORMATTERS:
            return self._named_formatter(name)
        return jvm.java_getattr(self, name)

    @staticmethod
    def getString(*arguments):
        from onegram.emulation import telegram_locale
        key = _string_key(arguments)
        if not key:
            return 'LOC_ERR:%s' % (key,)
        fallback = arguments[1] if len(arguments) > 1 and isinstance(arguments[1], str) else None
        value = telegram_locale.get(key)
        if value is None and fallback:
            value = telegram_locale.get(fallback) or fallback
        return value if value is not None else 'LOC_ERR:' + key

    @staticmethod
    def getServerString(key):
        return LocaleController.getString(key)

    @staticmethod
    def nullable(value):
        if value is None or str(value).startswith('LOC_ERR'):
            return None
        return value

    @staticmethod
    def formatString(*arguments):
        from onegram.emulation import telegram_locale
        if not arguments:
            return 'LOC_ERR: None'
        if isinstance(arguments[0], int) and not isinstance(arguments[0], bool):
            key = _string_key(arguments[:1])
            values = arguments[1:]
        elif len(arguments) > 1 and isinstance(arguments[1], int) and not isinstance(arguments[1], bool):
            key = _string_key(arguments[:2])
            values = arguments[2:]
        else:
            key = arguments[0]
            values = arguments[1:]
        if len(values) == 1 and isinstance(values[0], (list, tuple)):
            values = tuple(values[0])
        value = telegram_locale.get(key) if key else None
        if value is None:
            return 'LOC_ERR: %s' % key
        try:
            return _format_string(value, values)
        except Exception as error:
            FileLog.e(error)
            return 'LOC_ERR: %s' % key

    @staticmethod
    def formatSpannable(*arguments):
        from onegram.emulation.android_text import SpannableStringBuilder
        if isinstance(arguments[0], int):
            key, values = _string_key(arguments[:1]), arguments[1:]
        elif len(arguments) > 1 and isinstance(arguments[1], int):
            key, values = _string_key(arguments[:2]), arguments[2:]
        else:
            key, values = arguments[0], arguments[1:]
        from onegram.emulation import telegram_locale
        value = telegram_locale.get(key)
        if value is None:
            return 'LOC_ERR: %s' % key
        builder = SpannableStringBuilder(value)
        for index, argument in enumerate(values):
            kind = 'd' if isinstance(argument, int) and not isinstance(argument, bool) else 's'
            replacement = 'null' if argument is None else (argument if hasattr(argument, 'getSpans') else str(argument))
            text = builder.toString()
            placeholder = '%%%d$%s' % (index + 1, kind)
            start = text.find(placeholder)
            if start < 0:
                placeholder = '%' + kind
                start = text.find(placeholder)
            if start >= 0:
                builder.replace(start, start + len(placeholder), replacement)
        return builder

    @staticmethod
    def getStringParamForNumber(number):
        from onegram.emulation import telegram_locale
        return telegram_locale.quantity_name(number)

    @staticmethod
    def getPluralString(key, count):
        from onegram.emulation import telegram_locale
        value = telegram_locale.plural(key, count)
        return value if value is not None else 'LOC_ERR:%s' % key

    @staticmethod
    def formatPluralString(key, count, *arguments):
        from onegram.emulation import telegram_locale
        value = telegram_locale.plural(key, count)
        if value is None:
            return 'LOC_ERR:%s' % key
        return _format_string(value, (count,) + tuple(arguments))

    @staticmethod
    def formatPluralSpannable(key, count, *arguments):
        from onegram.emulation import telegram_locale
        name = '%s_%s' % (key, telegram_locale.quantity_name(count))
        if telegram_locale.get(name) is None:
            name = key + '_other'
        return LocaleController.formatSpannable(name, count, *arguments)

    @staticmethod
    def formatPluralStringComma(key, count, *arguments):
        symbol = ','
        if arguments and isinstance(arguments[0], str) and len(arguments[0]) == 1:
            symbol, arguments = arguments[0], arguments[1:]
        from onegram.emulation import telegram_locale
        value = telegram_locale.plural(key, count)
        if value is None:
            return 'LOC_ERR:%s' % key
        value = value.replace('%1$d', '%1$s').replace('%d', '%1$s')
        return _format_string(value, (LocaleController.formatNumber(count, symbol),) + tuple(arguments))

    @staticmethod
    def formatPluralStringSpaced(key, count, *arguments):
        return LocaleController.formatPluralStringComma(key, count, ' ', *arguments)

    @staticmethod
    def formatNumber(count, symbol=','):
        count = int(count)
        if count < 0:
            return '-' + LocaleController.formatNumber(-count, symbol)
        text = str(count)
        groups = []
        while len(text) > 3:
            groups.insert(0, text[-3:])
            text = text[:-3]
        groups.insert(0, text)
        return str(symbol).join(groups)

    @staticmethod
    def formatShortNumber(number, rounded=None):
        number = int(number)
        builder = ''
        last_decimal = 0
        while number // 1000 > 0:
            builder += 'K'
            last_decimal = (number % 1000) // 100
            number //= 1000
        if rounded is not None:
            value = number + last_decimal / 10.0
            for _ in range(len(builder)):
                value *= 1000
            rounded[0] = int(value)
        if last_decimal != 0 and builder:
            return '%d.%d%s' % (number, last_decimal, builder)
        return '%d%s' % (number, builder)

    @staticmethod
    def getLocaleStringIso639():
        from onegram.emulation import telegram_locale
        return telegram_locale.code().replace('_', '-')

    @staticmethod
    def getLocaleAlias(code):
        return None

    @staticmethod
    def isRTLCharacter(character):
        import unicodedata
        return unicodedata.bidirectional(str(character)[:1] or ' ') in ('R', 'AL', 'RLE', 'RLO')

    @staticmethod
    def fixNumbers(text):
        return str(text) if text is not None else None

    @staticmethod
    def addNbsp(text):
        return str(text).replace(' ', ' ') if text is not None else None

    @staticmethod
    def formatTTLString(ttl):
        ttl = int(ttl)
        if ttl < 60:
            return LocaleController.formatPluralString('Seconds', ttl)
        if ttl < 3600:
            return LocaleController.formatPluralString('Minutes', ttl // 60)
        if ttl < 86400:
            return LocaleController.formatPluralString('Hours', ttl // 3600)
        if ttl < 604800:
            return LocaleController.formatPluralString('Days', ttl // 86400)
        if ttl >= 2678400 and ttl <= 2678400 * 12:
            return LocaleController.formatPluralString('Months', ttl // 2678400)
        days = ttl // 86400
        if ttl % 7 == 0:
            return LocaleController.formatPluralString('Weeks', days // 7)
        return '%s %s' % (LocaleController.formatPluralString('Weeks', days // 7), LocaleController.formatPluralString('Days', days % 7))

    @staticmethod
    def formatDuration(duration):
        duration = int(duration)
        if duration <= 0:
            return LocaleController.formatPluralString('Seconds', 0)
        parts = []
        hours, minutes, seconds = duration // 3600, duration // 60 % 60, duration % 60
        if hours:
            parts.append(LocaleController.formatPluralString('Hours', hours))
        if minutes:
            parts.append(LocaleController.formatPluralString('Minutes', minutes))
        if seconds:
            parts.append(LocaleController.formatPluralString('Seconds', seconds))
        return ' '.join(parts)

    @staticmethod
    def formatCallDuration(duration):
        duration = int(duration)
        if duration > 3600:
            result = LocaleController.formatPluralString('Hours', duration // 3600)
            minutes = duration % 3600 // 60
            if minutes > 0:
                result += ', ' + LocaleController.formatPluralString('Minutes', minutes)
            return result
        if duration > 60:
            return LocaleController.formatPluralString('Minutes', duration // 60)
        return LocaleController.formatPluralString('Seconds', duration)

    @staticmethod
    def formatShortDuration(duration):
        return AndroidUtilities.formatDuration(duration, False)

    @staticmethod
    def _days(date):
        import datetime
        moment = datetime.datetime.fromtimestamp(int(date))
        today = datetime.date.today()
        return moment, (today - moment.date()).days, moment.year == today.year

    @staticmethod
    def formatDateChat(date, check_year=True):
        moment, delta, same_year = LocaleController._days(date)
        instance = LocaleController.getInstance()
        if not check_year or same_year:
            return instance.chatDate.format(int(date) * 1000)
        return instance.chatFullDate.format(int(date) * 1000)

    @staticmethod
    def formatDate(date, with_today=True):
        moment, delta, same_year = LocaleController._days(date)
        instance = LocaleController.getInstance()
        milliseconds = int(date) * 1000
        if delta == 0 and with_today:
            return instance.formatterDay.format(milliseconds)
        if delta == 1:
            return LocaleController.getString('Yesterday')
        if same_year:
            return instance.formatterDayMonth.format(milliseconds)
        return instance.formatterYear.format(milliseconds)

    @staticmethod
    def formatDateAudio(date, short_format=False):
        moment, delta, same_year = LocaleController._days(date)
        instance = LocaleController.getInstance()
        milliseconds = int(date) * 1000
        if delta == 0:
            if short_format:
                return instance.formatterDay.format(milliseconds)
            return LocaleController.formatString('TodayAtFormatted', instance.formatterDay.format(milliseconds))
        if delta == 1:
            return LocaleController.formatString('YesterdayAtFormatted', instance.formatterDay.format(milliseconds))
        target = instance.formatterDayMonth if same_year else instance.formatterYear
        return LocaleController.formatString('formatDateAtTime', target.format(milliseconds), instance.formatterDay.format(milliseconds))

    @staticmethod
    def formatDateForBan(date):
        return LocaleController.formatDateTime(date, False)

    @staticmethod
    def formatDateTime(date, use_today=True):
        moment, delta, same_year = LocaleController._days(date)
        instance = LocaleController.getInstance()
        milliseconds = int(date) * 1000
        if delta == 0 and use_today:
            return LocaleController.formatString('TodayAtFormattedWithToday', instance.formatterDay.format(milliseconds))
        if delta == 1:
            return LocaleController.formatString('YesterdayAtFormatted', instance.formatterDay.format(milliseconds))
        target = instance.chatDate if same_year else instance.chatFullDate
        return LocaleController.formatString('formatDateAtTime', target.format(milliseconds), instance.formatterDay.format(milliseconds))

    @staticmethod
    def formatSeenDate(date):
        moment, delta, same_year = LocaleController._days(date)
        instance = LocaleController.getInstance()
        milliseconds = int(date) * 1000
        if delta == 0:
            return LocaleController.formatString('TodayAtFormatted', instance.formatterDay.format(milliseconds))
        if delta == 1:
            return LocaleController.formatString('YesterdayAtFormatted', instance.formatterDay.format(milliseconds))
        target = instance.formatterDayMonth if same_year else instance.formatterYear
        return LocaleController.formatString('formatDateAtTime', target.format(milliseconds), instance.formatterDay.format(milliseconds))

    @staticmethod
    def formatDateOnline(date, made_shorter=None):
        moment, delta, same_year = LocaleController._days(date)
        instance = LocaleController.getInstance()
        milliseconds = int(date) * 1000
        time_text = instance.formatterDay.format(milliseconds)
        if delta == 0:
            return LocaleController.formatString('LastSeenFormatted', LocaleController.formatString('TodayAtFormatted', time_text))
        if delta == 1:
            return LocaleController.formatString('LastSeenFormatted', LocaleController.formatString('YesterdayAtFormatted', time_text))
        target = instance.formatterDayMonth if same_year else instance.formatterYear
        return LocaleController.formatString('LastSeenDateFormatted', LocaleController.formatString('formatDateAtTime', target.format(milliseconds), time_text))

    @staticmethod
    def formatJoined(date):
        instance = LocaleController.getInstance()
        milliseconds = int(date) * 1000
        return LocaleController.formatString('ChannelOtherSubscriberJoined', LocaleController.formatString('formatDateAtTime', instance.formatterYear.format(milliseconds), instance.formatterDay.format(milliseconds)))

    @staticmethod
    def formatSectionDate(date):
        import datetime
        moment = datetime.datetime.fromtimestamp(int(date))
        months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']
        name = LocaleController.getString(months[moment.month - 1])
        if moment.year == datetime.date.today().year:
            return name
        return '%s %d' % (name, moment.year)

    @staticmethod
    def stringForMessageListDate(date):
        moment, delta, same_year = LocaleController._days(date)
        instance = LocaleController.getInstance()
        milliseconds = int(date) * 1000
        if delta == 0:
            return instance.formatterDay.format(milliseconds)
        if abs(delta) < 7:
            return instance.formatterWeek.format(milliseconds)
        if same_year:
            return instance.formatterDayMonth.format(milliseconds)
        return instance.formatterYear.format(milliseconds)

    @staticmethod
    def formatUserStatus(account, user, is_online=None, made_shorter=None):
        from onegram.emulation import telegram_core
        status = getattr(user, 'status', None)
        if user is not None and getattr(user, 'id', 0) == UserConfig.getInstance(account).getClientUserId():
            return LocaleController.getString('Online')
        if user is None or status is None:
            return LocaleController.getString('ALongTimeAgo')
        name = type(status).__name__
        now = int(telegram_core.global_time())
        if name == 'TL_userStatusOnline' and getattr(status, 'expires', 0) > now:
            if is_online is not None:
                is_online[0] = True
            return LocaleController.getString('Online')
        if name == 'TL_userStatusRecently':
            return LocaleController.getString('Lately')
        if name == 'TL_userStatusLastWeek':
            return LocaleController.getString('WithinAWeek')
        if name == 'TL_userStatusLastMonth':
            return LocaleController.getString('WithinAMonth')
        expires = getattr(status, 'was_online', 0) or getattr(status, 'expires', 0)
        if expires <= 0:
            return LocaleController.getString('ALongTimeAgo')
        return LocaleController.formatDateOnline(expires, made_shorter)

    @staticmethod
    def formatDistance(distance, kind, use_imperial=None):
        distance = float(distance)
        if use_imperial:
            feet = distance * 3.28084
            if feet < 1000:
                return '%d ft' % int(max(1, feet))
            return '%.2f mi' % (distance / 1609.34)
        if distance < 1000:
            return '%d m' % int(max(1, distance))
        return '%.2f km' % (distance / 1000.0)

    @staticmethod
    def formatLocationLeftTime(seconds):
        seconds = int(seconds)
        hours = seconds // 3600
        if hours > 0:
            return '%dh' % hours
        minutes = seconds // 60
        return '%d' % minutes if minutes > 0 else '%d' % seconds

    @staticmethod
    def bold(text):
        from onegram.emulation.android_text import SpannableStringBuilder, Spanned, TypefaceSpan
        builder = SpannableStringBuilder(text)
        builder.setSpan(TypefaceSpan(AndroidUtilities.bold()), 0, builder.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        return builder


def _locale_changed():
    LocaleController.getInstance()._reset()


@java_interface('org.telegram.messenger.NotificationCenter$NotificationCenterDelegate')
class NotificationCenterDelegate(JavaObject):
    def didReceivedNotification(self, identifier, account, *arguments):
        pass


@java_class('org.telegram.messenger.NotificationCenter')
class NotificationCenter(JavaObject):
    NotificationCenterDelegate = NotificationCenterDelegate
    _instances = {}
    _global = None
    _lock = threading.RLock()
    _listeners = []

    def __init__(self, account):
        self.currentAccount = account
        self._observers = {}
        self._animation_pointer = 0
        self._animations = {}
        self._delayed = []
        self._delayed_runnables = []
        self._heavy_counter = 0
        self._heavy_flags = 0
        self._expiry_scheduled = False

    @staticmethod
    def getInstance(account):
        with NotificationCenter._lock:
            instance = NotificationCenter._instances.get(int(account))
            if instance is None:
                instance = NotificationCenter(int(account))
                NotificationCenter._instances[int(account)] = instance
            return instance

    @staticmethod
    def getGlobalInstance():
        with NotificationCenter._lock:
            if NotificationCenter._global is None:
                NotificationCenter._global = NotificationCenter(-1)
            return NotificationCenter._global

    @staticmethod
    def add_listener(listener):
        NotificationCenter._listeners.append(listener)

    def addObserver(self, observer, identifier):
        identifier = int(identifier)
        with NotificationCenter._lock:
            observers = self._observers.setdefault(identifier, [])
            if not any(item[0] is observer for item in observers):
                observers.append((observer, scope.capture()))
        for listener in NotificationCenter._listeners:
            listener(self, identifier, True)

    def removeObserver(self, observer, identifier):
        identifier = int(identifier)
        with NotificationCenter._lock:
            observers = self._observers.get(identifier)
            if observers:
                observers[:] = [item for item in observers if item[0] is not observer]
                if not observers:
                    self._observers.pop(identifier, None)
        for listener in NotificationCenter._listeners:
            listener(self, identifier, False)

    def hasObservers(self, identifier):
        with NotificationCenter._lock:
            return bool(self._observers.get(int(identifier)))

    def observed_ids(self):
        with NotificationCenter._lock:
            return set(self._observers)

    def remove_owner(self, record):
        emptied = []
        with NotificationCenter._lock:
            for identifier in list(self._observers):
                kept = [item for item in self._observers[identifier] if not lifecycle.owned_by(item[1], record)]
                if kept:
                    self._observers[identifier] = kept
                else:
                    self._observers.pop(identifier)
                    emptied.append(identifier)
        for identifier in emptied:
            for listener in NotificationCenter._listeners:
                listener(self, identifier, False)

    @staticmethod
    def _release(record):
        with NotificationCenter._lock:
            centers = list(NotificationCenter._instances.values())
            if NotificationCenter._global is not None:
                centers.append(NotificationCenter._global)
        for center in centers:
            center.remove_owner(record)

    _EXPIRE_MS = 5017

    def _always_allowed(self, identifier):
        return identifier in (NotificationCenter.startAllHeavyOperations, NotificationCenter.stopAllHeavyOperations,
                              NotificationCenter.didReplacedPhotoInMemCache, NotificationCenter.closeChats,
                              NotificationCenter.invalidateMotionBackground, NotificationCenter.needCheckSystemBarColors)

    def postNotificationName(self, identifier, *arguments):
        from onegram.native import native_views
        if native_views.available() and not native_views.on_main():
            native_views.post(lambda: self.postNotificationName(identifier, *arguments))
            return
        identifier = int(identifier)
        allow = self._always_allowed(identifier)
        if not allow and self._animations:
            allow = all(entry[0] is not None and identifier in entry[0] for entry in self._animations.values())
        if identifier in (NotificationCenter.startAllHeavyOperations, NotificationCenter.stopAllHeavyOperations) and arguments:
            flags = int(arguments[0])
            if identifier == NotificationCenter.startAllHeavyOperations:
                self._heavy_flags &= ~flags
            else:
                self._heavy_flags |= flags
        self.postNotificationNameInternal(identifier, allow, *arguments)

    def postNotificationNameOnUIThread(self, identifier, *arguments):
        self.postNotificationName(identifier, *arguments)

    def postNotificationNameInternal(self, identifier, allow_during_animation, *arguments):
        identifier = int(identifier)
        if len(arguments) == 1 and isinstance(arguments[0], (list, tuple)) and not isinstance(arguments[0], ArrayList):
            arguments = tuple(arguments[0])
        if not allow_during_animation and self.isAnimationInProgress():
            self._delayed.append((identifier, arguments))
            return
        with NotificationCenter._lock:
            observers = list(self._observers.get(identifier, ()))
        for observer, context in observers:
            try:
                context.copy().run(_call, observer, 'didReceivedNotification', identifier, self.currentAccount, *arguments)
            except Exception:
                import traceback
                sink.write(6, 'pysdk', 'NotificationCenter observer failed\n' + traceback.format_exc())

    def setAnimationInProgress(self, old_index, allowed=None, stop_heavy=True):
        self.onAnimationFinish(old_index)
        if self._heavy_counter == 0 and stop_heavy:
            NotificationCenter.getGlobalInstance().postNotificationName(NotificationCenter.stopAllHeavyOperations, 512)
        self._animation_pointer += 1
        if stop_heavy:
            self._heavy_counter += 1
        allowed_ids = set(int(value) for value in allowed) if allowed is not None else None
        self._animations[self._animation_pointer] = [allowed_ids, bool(stop_heavy), int(time.monotonic() * 1000)]
        self._schedule_expiry()
        return self._animation_pointer

    def _schedule_expiry(self):
        if self._expiry_scheduled:
            return
        self._expiry_scheduled = True
        from onegram.native import native_views
        native_views.post(self._check_expired, NotificationCenter._EXPIRE_MS / 1000.0)

    def _check_expired(self):
        self._expiry_scheduled = False
        now = int(time.monotonic() * 1000)
        for index in [index for index, entry in self._animations.items() if now - entry[2] > NotificationCenter._EXPIRE_MS]:
            self.onAnimationFinish(index)
        if self._animations:
            self._schedule_expiry()

    def onAnimationFinish(self, index):
        entry = self._animations.pop(int(index), None)
        if entry is None:
            return
        if entry[1]:
            self._heavy_counter -= 1
            if self._heavy_counter == 0:
                NotificationCenter.getGlobalInstance().postNotificationName(NotificationCenter.startAllHeavyOperations, 512)
        if not self._animations:
            self._run_delayed()

    def _run_delayed(self):
        posts, self._delayed = self._delayed, []
        for identifier, arguments in posts:
            self.postNotificationNameInternal(identifier, True, *arguments)
        runnables, self._delayed_runnables = self._delayed_runnables, []
        for runnable in runnables:
            _call(runnable, 'run')

    def isAnimationInProgress(self):
        if self._animations:
            now = int(time.monotonic() * 1000)
            if any(now - entry[2] > NotificationCenter._EXPIRE_MS for entry in self._animations.values()):
                self._check_expired()
        return bool(self._animations)

    def getCurrentHeavyOperationFlags(self):
        return self._heavy_flags

    def setAllowedNotificationsDutingAnimation(self, notifications):
        entry = self._animations.get(self._animation_pointer)
        if entry is not None:
            entry[0] = set(int(value) for value in notifications) if notifications is not None else None

    def updateAllowedNotifications(self, index, notifications):
        entry = self._animations.get(int(index))
        if entry is not None:
            entry[0] = set(int(value) for value in notifications) if notifications is not None else None

    def doOnIdle(self, runnable):
        if self.isAnimationInProgress():
            self._delayed_runnables.append(runnable)
        else:
            _call(runnable, 'run')

    def removeDelayed(self, runnable):
        self._delayed_runnables = [item for item in self._delayed_runnables if item is not runnable]

    def listen(self, view, identifier, callback):
        center = self

        class _Delegate(NotificationCenterDelegate):
            def didReceivedNotification(self, received, account, *arguments):
                if received == identifier:
                    _call(callback, 'run', list(arguments))

        delegate = _Delegate()
        if view is not None and hasattr(view, 'addOnAttachStateChangeListener'):
            class _Attach(object):
                def onViewAttachedToWindow(self, target):
                    center.addObserver(delegate, identifier)

                def onViewDetachedFromWindow(self, target):
                    center.removeObserver(delegate, identifier)
            view.addOnAttachStateChangeListener(_Attach())
            if view.isAttachedToWindow():
                center.addObserver(delegate, identifier)
        else:
            center.addObserver(delegate, identifier)
        return lambda: center.removeObserver(delegate, identifier)

    def listenGlobal(self, view, identifier, callback):
        return NotificationCenter.getGlobalInstance().listen(view, identifier, callback)


for _index, _name in enumerate(_notifications.EVENTS + ('pillStackSettingsChanged', 'pillStackLayoutChanged')):
    setattr(NotificationCenter, _name, _index + 1)
NotificationCenter.totalEvents = len(_notifications.EVENTS) + 3
for _name, _value in _notifications.CONSTANTS.items():
    setattr(NotificationCenter, _name, _value)


class _SelectedAccount(object):
    def __get__(self, instance, owner):
        from onegram import accounts
        return accounts.selected_account()

    def __set__(self, instance, value):
        raise AttributeError('UserConfig.selectedAccount is managed by the application')


class _UserConfigType(type(JavaObject)):
    selectedAccount = _SelectedAccount()


@java_class('org.telegram.messenger.UserConfig')
class UserConfig(JavaObject, metaclass=_UserConfigType):
    MAX_ACCOUNT_COUNT = 16
    FOLDER_ID_ARCHIVE = 1
    _instances = {}

    def __init__(self, account=0):
        self.currentAccount = int(account)
        self.lastContactsSyncTime = 0
        self.lastHintsSyncTime = 0
        self.draftsLoaded = True
        self.unreadDialogsLoaded = True
        self.syncContacts = True
        self.suggestContacts = True
        self.hasSecureData = False
        self.contactsSavedCount = 0
        self.migrateOffsetId = -1
        self.filtersLoaded = True
        self.ratingLoadTime = 0
        self.isBot = False
        self._loaded = False

    _PERSISTED = (('lastContactsSyncTime', 'Int'), ('lastHintsSyncTime', 'Int'), ('draftsLoaded', 'Boolean'),
                  ('unreadDialogsLoaded', 'Boolean'), ('syncContacts', 'Boolean'), ('suggestContacts', 'Boolean'),
                  ('hasSecureData', 'Boolean'), ('contactsSavedCount', 'Int'), ('migrateOffsetId', 'Int'),
                  ('filtersLoaded', 'Boolean'), ('ratingLoadTime', 'Long'))

    @staticmethod
    def getInstance(account):
        account = int(account)
        instance = UserConfig._instances.get(account)
        if instance is None:
            instance = UserConfig(account)
            UserConfig._instances[account] = instance
            instance.loadConfig()
        return instance

    def loadConfig(self):
        preferences = self.getPreferences()
        for name, kind in UserConfig._PERSISTED:
            setattr(self, name, getattr(preferences, 'get' + kind)(name, getattr(self, name)))
        self._loaded = True

    def getClientUserId(self):
        from onegram import accounts
        return accounts.client_user_id(self.currentAccount)

    def isClientActivated(self):
        return self.getClientUserId() != 0

    def getCurrentUser(self):
        from onegram.emulation import telegram_messages
        return telegram_messages.MessagesController.getInstance(self.currentAccount).getUser(self.getClientUserId())

    def getClientPhone(self):
        from onegram import accounts
        for item in accounts.accounts():
            if int(item.get('index') or 0) == self.currentAccount:
                return item.get('phone') or ''
        return ''

    def isPremium(self):
        user = self.getCurrentUser()
        return bool(getattr(user, 'premium', False))

    def getNewMessageId(self):
        with UserConfig._lock:
            UserConfig._local_id -= 1
            return UserConfig._local_id

    def saveConfig(self, *arguments):
        editor = self.getPreferences().edit()
        for name, kind in UserConfig._PERSISTED:
            getattr(editor, 'put' + kind)(name, getattr(self, name))
        editor.apply()

    def getEmojiStatus(self):
        user = self.getCurrentUser()
        return getattr(user, 'emoji_status', None)

    def getGlobalTTl(self):
        return 0

    def getMaxAccountCount(self):
        return UserConfig.MAX_ACCOUNT_COUNT

    def getPreferences(self):
        from onegram.emulation.android_content import Context
        from onegram.emulation import telegram_core
        name = 'userconfing' if self.currentAccount == 0 else 'userconfig%d' % self.currentAccount
        return telegram_core.application_context().getSharedPreferences(name, Context.MODE_PRIVATE)

    @staticmethod
    def getActivatedAccountsCount():
        from onegram import accounts
        return len(accounts.accounts()) or 1

    @staticmethod
    def hasPremiumOnAccounts():
        from onegram import accounts
        return any(UserConfig.getInstance(int(item.get('index') or 0)).isPremium() for item in accounts.accounts())

    @staticmethod
    def isValidAccount(account):
        from onegram import accounts
        return any(int(item.get('index') or 0) == int(account) for item in accounts.accounts())

    @staticmethod
    def getMaxAccountCountStatic():
        return UserConfig.MAX_ACCOUNT_COUNT


UserConfig._lock = threading.Lock()
UserConfig._local_id = -210000


@java_class('org.telegram.messenger.AccountInstance')
class AccountInstance(JavaObject):
    _instances = {}

    def __init__(self, account):
        self.currentAccount = int(account)

    @staticmethod
    def getInstance(account):
        account = int(account)
        instance = AccountInstance._instances.get(account)
        if instance is None:
            instance = AccountInstance(account)
            AccountInstance._instances[account] = instance
        return instance

    def getCurrentAccount(self):
        return self.currentAccount

    def getUserConfig(self):
        return UserConfig.getInstance(self.currentAccount)

    def getNotificationCenter(self):
        return NotificationCenter.getInstance(self.currentAccount)

    def getConnectionsManager(self):
        from onegram.emulation.telegram_tgnet import ConnectionsManager
        return ConnectionsManager.getInstance(self.currentAccount)

    def getSendMessagesHelper(self):
        return SendMessagesHelper.getInstance(self.currentAccount)

    def __getattr__(self, name):
        if name.startswith('get') and len(name) > 3:
            from onegram import jvm as _jvm
            target = _jvm.find_class('org.telegram.messenger.' + name[3:])
            if target is not None and hasattr(target._python_class, 'getInstance'):
                return lambda: target._python_class.getInstance(self.currentAccount)
        return jvm.java_getattr(self, name)


@java_class('org.telegram.messenger.SharedConfig')
class SharedConfig(JavaObject):
    PERFORMANCE_CLASS_LOW = 0
    PERFORMANCE_CLASS_AVERAGE = 1
    PERFORMANCE_CLASS_HIGH = 2
    PASSCODE_TYPE_PIN = 0
    PASSCODE_TYPE_PASSWORD = 1
    SAVE_TO_GALLERY_FLAG_PEER = 1
    SAVE_TO_GALLERY_FLAG_GROUP = 2
    SAVE_TO_GALLERY_FLAG_CHANNELS = 4
    _DEFAULTS = {
        'saveToGalleryFlags': 0, 'passcodeType': 0, 'passcodeHash': '', 'appLocked': False, 'autoLockIn': 3600,
        'saveIncomingPhotos': False, 'allowScreenCapture': False, 'useFingerprintLock': True, 'suggestStickers': 0,
        'suggestAnimatedEmoji': True, 'keepMedia': 2, 'textSelectionHintShows': 0, 'searchMessagesAsListUsed': False,
        'stickersReorderingHintUsed': False, 'disableVoiceAudioEffects': False, 'updateStickersOrderOnSend': True,
        'mapPreviewType': 2, 'searchEngineType': 0, 'chatBubbles': False, 'raiseToSpeak': False, 'raiseToListen': True,
        'nextMediaTap': True, 'recordViaSco': False, 'onlyLocalInstantView': False, 'directShare': True,
        'inappCamera': True, 'roundCamera16to9': True, 'noSoundHintShowed': False, 'streamMedia': True,
        'streamAllVideo': False, 'streamMkv': False, 'saveStreamMedia': True, 'pauseMusicOnRecord': False,
        'pauseMusicOnMedia': False, 'noiseSupression': False, 'debugWebView': False, 'sortContactsByName': False,
        'sortFilesByName': False, 'shuffleMusic': False, 'playOrderReversed': False, 'hasCameraCache': False,
        'showNotificationsForAllAccounts': True, 'repeatMode': 0, 'allowBigEmoji': True, 'useSystemEmoji': False,
        'useSystemBoldFont': False, 'fontSize': 16, 'fontSizeIsDefault': True, 'bubbleRadius': 17, 'ivFontSize': 16,
        'proxyRotationEnabled': False, 'proxyRotationTimeout': 5, 'messageSeenHintCount': 3, 'emojiInteractionsHintCount': 3,
        'dayNightThemeSwitchHintCount': 3, 'shadowsInSections': False, 'photoHighQualityDefault': False,
        'drawDialogIcons': True, 'useThreeLinesLayout': False, 'archiveHidden': False, 'distanceSystemType': 0,
        'mediaColumnsCount': 3, 'storiesColumnsCount': 3, 'fastScrollHintCount': 3, 'dontAskManageStorage': False,
        'drawActionBarShadow': True, 'forceForumTabs': False, 'useNewBlur': True, 'photoViewerBlur': True,
        'payByInvoice': False, 'stealthModeSendMessageConfirm': 2, 'bigCameraForRound': False, 'useSurfaceInStories': False,
        'storyReactionsLongPressHint': False, 'storiesIntroShown': False, 'forceDisableTabletMode': False,
        'adaptableColorInBrowser': True, 'translateChats': True, 'isFloatingDebugActive': False,
        'pushString': '', 'pushStringStatus': '', 'pushType': 2, 'lastPauseTime': 0, 'badPasscodeTries': 0,
        'isWaitingForPasscodeEnter': False, 'scheduledOrNoSoundHintShows': 0, 'lockRecordAudioVideoHint': 0,
        'dayNightWallpaperSwitchHint': 0, 'passportConfigHash': 0, 'storageCacheDir': None, 'directShareHash': None,
        'emojiCacheSize': 0, 'multipleReactionsPromoShowed': False, 'debugViewMetrics': False,
    }
    _performance_override = None

    @staticmethod
    def _preferences():
        from onegram.emulation import telegram_core
        return telegram_core.application_context().getSharedPreferences('mainconfig', 0)

    @staticmethod
    def getDevicePerformanceClass():
        if SharedConfig._performance_override is not None:
            return SharedConfig._performance_override
        import platform
        machine = platform.machine().lower()
        return SharedConfig.PERFORMANCE_CLASS_AVERAGE if 'arm64' in machine or 'aarch64' in machine else SharedConfig.PERFORMANCE_CLASS_LOW

    @staticmethod
    def measureDevicePerformanceClass():
        return SharedConfig.getDevicePerformanceClass()

    @staticmethod
    def overrideDevicePerformanceClass(value):
        SharedConfig._performance_override = None if int(value) == -1 else int(value)

    @staticmethod
    def getLegacyDevicePerformanceClass():
        return SharedConfig.getDevicePerformanceClass()

    @staticmethod
    def deviceIsLow():
        return SharedConfig.getDevicePerformanceClass() == SharedConfig.PERFORMANCE_CLASS_LOW

    @staticmethod
    def deviceIsAboveAverage():
        return SharedConfig.getDevicePerformanceClass() >= SharedConfig.PERFORMANCE_CLASS_AVERAGE

    @staticmethod
    def deviceIsHigh():
        return SharedConfig.getDevicePerformanceClass() >= SharedConfig.PERFORMANCE_CLASS_HIGH

    @staticmethod
    def deviceIsAverage():
        return SharedConfig.getDevicePerformanceClass() <= SharedConfig.PERFORMANCE_CLASS_AVERAGE

    @staticmethod
    def animationsEnabled():
        return True

    @staticmethod
    def getChatSwipeAction(account):
        return 0

    @staticmethod
    def isPassportConfigLoaded():
        return False

    @staticmethod
    def saveConfig():
        editor = SharedConfig._preferences().edit()
        for name, default in SharedConfig._DEFAULTS.items():
            value = getattr(SharedConfig, name, default)
            if isinstance(default, bool):
                editor.putBoolean(name, bool(value))
            elif isinstance(default, int):
                editor.putLong(name, int(value))
            elif isinstance(default, float):
                editor.putFloat(name, float(value))
            else:
                editor.putString(name, None if value is None else str(value))
        editor.apply()

    @staticmethod
    def loadConfig():
        preferences = SharedConfig._preferences()
        values = preferences.getAll()
        for name, default in SharedConfig._DEFAULTS.items():
            setattr(SharedConfig, name, values.get(name) if preferences.contains(name) else default)

    @staticmethod
    def getLiteMode():
        from onegram.emulation import telegram_media
        return telegram_media.LiteMode.instance()

    @staticmethod
    def _toggle(name):
        value = not getattr(SharedConfig, name)
        setattr(SharedConfig, name, value)
        SharedConfig._preferences().edit().putBoolean(name, value).apply()
        return value


def _configure_shared_config():
    from onegram import paths
    if paths.has('data'):
        SharedConfig.loadConfig()
    else:
        for name, default in SharedConfig._DEFAULTS.items():
            setattr(SharedConfig, name, default)
    for name, default in SharedConfig._DEFAULTS.items():
        if isinstance(default, bool):
            setattr(SharedConfig, 'toggle' + name[:1].upper() + name[1:], staticmethod(lambda name=name: SharedConfig._toggle(name)))


@java_class('org.telegram.messenger.SendMessagesHelper$SendingMediaInfo')
class SendingMediaInfo(JavaObject):
    def __init__(self):
        self.uri = None
        self.path = None
        self.caption = None
        self.thumbPath = None
        self.coverPath = None
        self.paintPath = None
        self.ttl = 0
        self.entities = None
        self.masks = None
        self.videoEditedInfo = None
        self.searchImage = None
        self.inlineResult = None
        self.params = None
        self.isVideo = False
        self.canDeleteAfter = False
        self.forceImage = False
        self.updateStickersOrder = False
        self.hasMediaSpoilers = False
        self.emojiMarkup = None
        self.stars = 0
        self.highQuality = False


@java_class('org.telegram.messenger.SendMessagesHelper')
class SendMessagesHelper(JavaObject):
    SendingMediaInfo = SendingMediaInfo
    _instances = {}

    def __init__(self, account=0):
        self.currentAccount = int(account)

    @staticmethod
    def getInstance(account):
        account = int(account)
        instance = SendMessagesHelper._instances.get(account)
        if instance is None:
            instance = SendMessagesHelper(account)
            SendMessagesHelper._instances[account] = instance
        return instance

    @staticmethod
    def generatePhotoSizes(*arguments):
        if len(arguments) == 2:
            photo = None
            path, uri = arguments
        elif len(arguments) == 3:
            photo, path, uri = arguments
        else:
            raise TypeError('generatePhotoSizes expects (path, uri) or (photo, path, uri)')
        from onegram.emulation.android_graphics_factory import BitmapFactory
        from onegram import tl
        options = BitmapFactory.Options()
        options.inJustDecodeBounds = True
        try:
            if path is not None:
                BitmapFactory.decodeFile(str(path), options)
            elif uri is not None:
                scheme = uri.getScheme()
                if scheme is None or scheme == 'file':
                    BitmapFactory.decodeFile(uri.getPath(), options)
                else:
                    context = ApplicationLoader.applicationContext
                    if context is None:
                        return None
                    stream = context.getContentResolver().openInputStream(uri)
                    try:
                        BitmapFactory.decodeStream(stream, None, options)
                    finally:
                        if stream is not None:
                            stream.close()
            else:
                return None
        except (OSError, ValueError, java_lang.Exception):
            return None
        if options.outWidth <= 0 or options.outHeight <= 0:
            return None
        containers = tl.containers()['TLRPC']
        if photo is None:
            photo = containers['TL_photo']()
        size = containers['TL_photoSize']()
        size.type = 'x'
        size.w = options.outWidth
        size.h = options.outHeight
        if path is not None and os.path.isfile(str(path)):
            size.size = os.path.getsize(str(path))
        photo.sizes = ArrayList([size])
        return photo

    @java_class('org.telegram.messenger.SendMessagesHelper$SendMessageParams')
    class SendMessageParams(JavaObject):
        def __init__(self):
            self.message = None
            self.caption = None
            self.location = None
            self.photo = None
            self.videoEditedInfo = None
            self.user = None
            self.document = None
            self.game = None
            self.poll = None
            self.invoice = None
            self.mediaWebPage = None
            self.peer = 0
            self.path = None
            self.replyToMsg = None
            self.replyToTopMsg = None
            self.webPage = None
            self.searchLinks = True
            self.retryMessageObject = None
            self.entities = ArrayList()
            self.replyMarkup = None
            self.params = HashMap()
            self.notify = True
            self.scheduleDate = 0
            self.scheduleRepeatPeriod = 0
            self.ttl = 0
            self.parentObject = None
            self.sendAnimationData = None
            self.updateStickersOrder = False
            self.hasMediaSpoilers = False
            self.replyToStoryItem = None
            self.sendingStory = None
            self.replyQuote = None
            self.invert_media = False
            self.quick_reply_shortcut = None
            self.quick_reply_shortcut_id = 0
            self.effect_id = 0
            self.stars = 0
            self.payStars = 0
            self.monoForumPeer = 0
            self.sendingHighQuality = False

        @staticmethod
        def of(*arguments):
            params = SendMessagesHelper.SendMessageParams()
            if not arguments:
                return params
            first = arguments[0]
            if first is None or isinstance(first, str) or hasattr(first, 'getSpans'):
                params.message = None if first is None else str(first)
                if len(arguments) > 1:
                    params.peer = int(arguments[1])
                if len(arguments) > 2:
                    params.replyToMsg = arguments[2]
                if len(arguments) > 3:
                    params.replyToTopMsg = arguments[3]
                if len(arguments) > 4:
                    params.webPage = arguments[4]
                if len(arguments) > 5:
                    params.searchLinks = bool(arguments[5])
                if len(arguments) > 6 and arguments[6] is not None:
                    params.entities = arguments[6]
                if len(arguments) > 7:
                    params.replyMarkup = arguments[7]
                if len(arguments) > 8 and arguments[8] is not None:
                    params.params = arguments[8]
                if len(arguments) > 9:
                    params.notify = bool(arguments[9])
                if len(arguments) > 10:
                    params.scheduleDate = int(arguments[10])
                return params
            return params

    def sendMessage(self, params):
        from onegram.emulation import telegram_sending
        return telegram_sending.send(self.currentAccount, params)

    def sendSticker(self, document, query, peer, reply_to, reply_top, *arguments):
        params = SendMessagesHelper.SendMessageParams()
        params.document = document
        params.peer = int(peer)
        params.replyToMsg = reply_to
        params.replyToTopMsg = reply_top
        return self.sendMessage(params)

    @staticmethod
    def prepareSendingText(account_instance, text, dialog_id, *arguments):
        params = SendMessagesHelper.SendMessageParams.of(str(text), dialog_id)
        notify = True
        schedule = 0
        for argument in arguments:
            if isinstance(argument, bool):
                notify = argument
            elif isinstance(argument, int):
                schedule = argument
        params.notify = notify
        params.scheduleDate = schedule
        return SendMessagesHelper.getInstance(account_instance.getCurrentAccount()).sendMessage(params)

    @staticmethod
    def prepareSendingDocument(account_instance, path, original_path, uri, caption, mime, dialog_id, reply_to, reply_top, *arguments):
        from onegram.emulation import telegram_sending
        return telegram_sending.send_file(account_instance.getCurrentAccount(), 'document', path, caption, int(dialog_id), reply_to, reply_top, mime)

    @staticmethod
    def prepareSendingDocuments(account_instance, paths, original_paths, uris, caption, mime, dialog_id, reply_to, reply_top, *arguments):
        from onegram.emulation import telegram_sending
        from onegram.emulation.java_lang import IllegalArgumentException
        files = [path for path in paths or () if path]
        for uri in uris or ():
            if uri.getScheme() not in (None, 'file'):
                raise IllegalArgumentException('Only file addresses can be sent as documents: ' + str(uri))
            files.append(uri.getPath())
        mimes = None if mime is None or isinstance(mime, str) else list(mime)
        for index, path in enumerate(files):
            kind = mime if mimes is None else (mimes[index] if index < len(mimes) else None)
            telegram_sending.send_file(account_instance.getCurrentAccount(), 'document', path, caption if index == 0 else None,
                                       int(dialog_id), reply_to, reply_top, kind)

    @staticmethod
    def _media_path(info):
        from onegram.emulation.java_lang import IllegalArgumentException
        if info.path:
            return str(info.path)
        uri = info.uri
        if uri is None or uri.getScheme() not in (None, 'file'):
            raise IllegalArgumentException('Only file addresses can be sent as media: ' + str(uri))
        return uri.getPath()

    @staticmethod
    def prepareSendingMedia(account_instance, media, dialog_id, reply_to, reply_top, story=None, quote=None, force_document=False, *arguments):
        from onegram.emulation import telegram_sending
        for info in media:
            path = SendMessagesHelper._media_path(info)
            kind = 'document' if force_document else 'video' if info.isVideo else telegram_sending.file_kind(path)
            telegram_sending.send_file(account_instance.getCurrentAccount(), kind, path, info.caption, int(dialog_id), reply_to, reply_top, None,
                                       spoiler=bool(info.hasMediaSpoilers), high_quality=bool(info.highQuality))

    @staticmethod
    def prepareSendingAudioDocuments(account_instance, messages, caption, dialog_id, reply_to, reply_top, *arguments):
        from onegram.emulation import telegram_sending
        for message_object in messages or ():
            telegram_sending.forward(account_instance.getCurrentAccount(), message_object, int(dialog_id))

    @staticmethod
    def prepareSendingPhoto(account_instance, path, uri, dialog_id, reply_to, reply_top, *arguments):
        from onegram.emulation import telegram_sending
        caption = None
        for argument in arguments:
            if isinstance(argument, str):
                caption = argument
                break
        return telegram_sending.send_file(account_instance.getCurrentAccount(), 'photo', path, caption, int(dialog_id), reply_to, reply_top, None)

    @staticmethod
    def prepareSendingVideo(account_instance, path, info, dialog_id, reply_to, reply_top, caption=None, *arguments):
        from onegram.emulation import telegram_sending
        return telegram_sending.send_file(account_instance.getCurrentAccount(), 'video', path, caption if isinstance(caption, str) else None, int(dialog_id), reply_to, reply_top, None)

    def sendMessageWithParams(self, *arguments):
        return self.sendMessage(arguments[0])

    def editMessage(self, message_object, text, search_links, fragment, entities, schedule_date, *arguments):
        from onegram.emulation import telegram_sending
        return telegram_sending.edit(self.currentAccount, message_object, text, entities, bool(search_links))

    def sendReaction(self, message_object, reactions, *arguments):
        from onegram.emulation import telegram_sending
        return telegram_sending.react(self.currentAccount, message_object, reactions)

    def sendCallback(self, cache, message_object, button, *arguments):
        from onegram.emulation import telegram_sending
        return telegram_sending.press_button(self.currentAccount, message_object, button)

    def isSendingMessage(self, message_id):
        return self.isSendingMessageIdDialog(message_id, 0)

    def isSendingMessageIdDialog(self, message_id, dialog_id):
        from onegram.emulation import telegram_core
        if not telegram_core.available():
            return False
        peer = telegram_core.peer_id_for_dialog(int(dialog_id)) if dialog_id else 0
        return bool(telegram_core.host().send('isSendingMessageId:peerId:', int(message_id), int(peer)))

    def cancelSendingMessage(self, target):
        from onegram.emulation import telegram_core
        if not telegram_core.available():
            return
        items = list(target) if isinstance(target, (list, tuple, ArrayList)) else [target]
        for message_object in items:
            peer = telegram_core.peer_id_for_dialog(int(message_object.getDialogId()))
            telegram_core.host().send('cancelSendingMessageId:peerId:', int(message_object.getId()), int(peer))


def _configure():
    _configure_build_vars()
    _configure_android_utilities()
    _configure_application_loader()
    _configure_shared_config()
    from onegram.emulation import telegram_locale
    telegram_locale.add_listener(_locale_changed)
    _locale_changed()


_configure()
lifecycle.on_release(NotificationCenter._release)

from onegram import ui_bridge
ui_bridge.register_interest_class(SendMessagesHelper, ui_bridge.INTEREST_SEND_MESSAGES)
ui_bridge.register_interest_members(AndroidUtilities, ('openForView',), ui_bridge.INTEREST_DOCUMENTS)


def _install_bridges():
    from onegram.emulation import telegram_events
    telegram_events.install()


_install_bridges()
