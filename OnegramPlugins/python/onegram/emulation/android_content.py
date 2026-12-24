import json
import hashlib
import os
import re
import threading
from urllib.parse import quote

from onegram import jcollections, jvm, lifecycle, scope, sink
from onegram.settings_store import write_json_atomically
from onegram.emulation import java_lang, java_lang_core
from onegram.emulation.android_os import Bundle, Parcelable, UserHandle, _ArraySet, _string
from onegram.emulation.java_lang_core import Cloneable, Comparable
from onegram.emulation.android_util_misc import AndroidException
from onegram.jvm import JavaObject, java_class, java_interface


@java_class('android.content.ActivityNotFoundException')
class ActivityNotFoundException(java_lang.RuntimeException):
    java_name = 'android.content.ActivityNotFoundException'


def open_url(url):
    from onegram.native import native_views, uikit
    result = []

    def apply():
        result.append(uikit.open_url(str(url)))
    if native_views.on_main():
        apply()
    else:
        from onegram import objc
        objc.run_on_main_sync(apply)
    return bool(result and result[0])


@java_class('android.content.res.Configuration')
class Configuration(JavaObject):
    ORIENTATION_UNDEFINED = 0
    ORIENTATION_PORTRAIT = 1
    ORIENTATION_LANDSCAPE = 2
    UI_MODE_NIGHT_MASK = 0x30
    UI_MODE_NIGHT_NO = 0x10
    UI_MODE_NIGHT_YES = 0x20
    SCREENLAYOUT_SIZE_MASK = 0x0f
    SCREENLAYOUT_SIZE_NORMAL = 2

    def __init__(self):
        from onegram.emulation import android_util, telegram_theme
        metrics = android_util.DisplayMetrics()
        self.orientation = Configuration.ORIENTATION_PORTRAIT if metrics.heightPixels >= metrics.widthPixels else Configuration.ORIENTATION_LANDSCAPE
        self.uiMode = Configuration.UI_MODE_NIGHT_YES if telegram_theme.is_dark() else Configuration.UI_MODE_NIGHT_NO
        self.screenWidthDp = int(metrics.widthPixels / metrics.density)
        self.screenHeightDp = int(metrics.heightPixels / metrics.density)
        self.smallestScreenWidthDp = min(self.screenWidthDp, self.screenHeightDp)
        self.densityDpi = metrics.densityDpi
        self.fontScale = 1.0
        self.screenLayout = Configuration.SCREENLAYOUT_SIZE_NORMAL
        from onegram.emulation.java_locale import Locale
        self.locale = Locale.getDefault()

    def getLocales(self):
        from onegram.jcollections import ArrayList
        return ArrayList([self.locale])

    def getLayoutDirection(self):
        return 0


@java_class('android.content.res.Resources')
class Resources(JavaObject):
    @java_class('android.content.res.Resources$NotFoundException')
    class NotFoundException(java_lang.RuntimeException):
        java_name = 'android.content.res.Resources$NotFoundException'

    @java_class('android.content.res.Resources$Theme')
    class Theme(JavaObject):
        def resolveAttribute(self, identifier, value, resolve_refs):
            return False

    def __init__(self):
        self._theme = Resources.Theme()

    @staticmethod
    def getSystem():
        return Resources()

    def getDisplayMetrics(self):
        from onegram.emulation.android_util import DisplayMetrics
        return DisplayMetrics()

    def getConfiguration(self):
        return Configuration()

    def getString(self, identifier, *arguments):
        from onegram.emulation import android_resources
        text = android_resources.string(identifier)
        if text is None:
            raise Resources.NotFoundException('String resource ID #0x%x' % identifier)
        if arguments:
            from onegram.emulation.java_util_formatter import format_text
            return format_text(text, *arguments)
        return text

    def getText(self, identifier, default=None):
        from onegram.emulation import android_resources
        text = android_resources.string(identifier)
        return default if text is None else text

    def getQuantityString(self, identifier, quantity, *arguments):
        from onegram.emulation import android_resources
        text = android_resources.plural(identifier, quantity)
        if text is None:
            raise Resources.NotFoundException('Plurals resource ID #0x%x' % identifier)
        if arguments:
            from onegram.emulation.java_util_formatter import format_text
            return format_text(text, *arguments)
        return text

    def getStringArray(self, identifier):
        from onegram.emulation import android_resources
        return android_resources.string_array(identifier)

    def getDrawable(self, identifier, theme=None):
        from onegram.emulation import android_resources
        drawable = android_resources.drawable(identifier)
        if drawable is None:
            raise Resources.NotFoundException('Drawable resource ID #0x%x' % identifier)
        return drawable

    def getColor(self, identifier, theme=None):
        from onegram.emulation import android_resources
        value = android_resources.color(identifier)
        if value is None:
            raise Resources.NotFoundException('Color resource ID #0x%x' % identifier)
        return value

    def getColorStateList(self, identifier, theme=None):
        from onegram.emulation.android_color_state import ColorStateList
        return ColorStateList.valueOf(self.getColor(identifier))

    def getDimension(self, identifier):
        from onegram.emulation import android_resources
        value = android_resources.dimension(identifier)
        if value is None:
            raise Resources.NotFoundException('Dimension resource ID #0x%x' % identifier)
        return float(value)

    def getDimensionPixelSize(self, identifier):
        return int(round(self.getDimension(identifier)))

    def getDimensionPixelOffset(self, identifier):
        return int(self.getDimension(identifier))

    def getInteger(self, identifier):
        return 0

    def getBoolean(self, identifier):
        return False

    def getIdentifier(self, name, kind, package=None):
        from onegram.emulation import android_resources
        return android_resources.identifier(str(name), str(kind))

    def getResourceName(self, identifier):
        from onegram.emulation import android_resources
        return android_resources.resource_name(identifier)

    def getResourceEntryName(self, identifier):
        name = self.getResourceName(identifier)
        return name.rsplit('/', 1)[-1] if name else None

    def openRawResource(self, identifier):
        from onegram.emulation import android_resources
        from onegram.emulation.java_io import ByteArrayInputStream
        data = android_resources.raw(identifier)
        if data is None:
            raise Resources.NotFoundException('Raw resource ID #0x%x' % identifier)
        return ByteArrayInputStream(data)

    def newTheme(self):
        return Resources.Theme()

    def getAssets(self):
        return AssetManager()


@java_class('android.content.res.AssetManager')
class AssetManager(JavaObject):
    def open(self, name, mode=None):
        from onegram.emulation import android_resources
        from onegram.emulation.java_io import ByteArrayInputStream, FileNotFoundException
        data = android_resources.asset(str(name))
        if data is None:
            raise FileNotFoundException(str(name))
        return ByteArrayInputStream(data)

    def list(self, path):
        return []


@java_interface('android.content.SharedPreferences$OnSharedPreferenceChangeListener')
class OnSharedPreferenceChangeListener(JavaObject):
    def onSharedPreferenceChanged(self, preferences, key):
        pass


@java_class('android.content.SharedPreferences$Editor')
class SharedPreferencesEditor(JavaObject):
    def __init__(self, preferences):
        self._preferences = preferences
        self._changes = {}
        self._clear = False

    def _put(self, key, value):
        self._changes[str(key)] = value
        return self

    def putString(self, key, value):
        return self._put(key, None if value is None else str(value))

    def putStringSet(self, key, values):
        return self._put(key, None if values is None else sorted(str(value) for value in values))

    def putInt(self, key, value):
        return self._put(key, int(value))

    def putLong(self, key, value):
        return self._put(key, int(value))

    def putFloat(self, key, value):
        return self._put(key, float(value))

    def putBoolean(self, key, value):
        return self._put(key, bool(value))

    def remove(self, key):
        return self._put(key, None)

    def clear(self):
        self._clear = True
        return self

    def commit(self):
        self._preferences._apply(self._changes, self._clear)
        self._changes = {}
        self._clear = False
        return True

    def apply(self):
        self.commit()


@java_interface('android.content.SharedPreferences')
class SharedPreferences(JavaObject):
    Editor = SharedPreferencesEditor
    OnSharedPreferenceChangeListener = OnSharedPreferenceChangeListener


class _Preferences(SharedPreferences):
    _instances = {}
    _instances_lock = threading.Lock()

    def __init__(self, path):
        self._path = path
        self._lock = threading.RLock()
        self._listeners = []
        try:
            with open(path, 'r', encoding='utf-8') as handle:
                self._values = json.load(handle)
        except (OSError, ValueError):
            self._values = {}

    @classmethod
    def named(cls, name):
        from onegram import paths
        directory = os.path.join(paths.get('data'), 'shared_prefs')
        os.makedirs(directory, exist_ok=True)
        safe = quote(str(name), safe='._-') or '%'
        if len(safe.encode('utf-8')) > 180:
            safe = safe[:80] + '-' + hashlib.sha256(str(name).encode('utf-8')).hexdigest()
        path = os.path.join(directory, safe + '.json')
        with cls._instances_lock:
            instance = cls._instances.get(path)
            if instance is None:
                instance = cls(path)
                cls._instances[path] = instance
            return instance

    def _apply(self, changes, clear):
        with self._lock:
            changed = list(self._values) if clear else []
            values = {} if clear else dict(self._values)
            for key, value in changes.items():
                if value is None:
                    values.pop(key, None)
                else:
                    values[key] = value
                changed.append(key)
            write_json_atomically(self._path, values)
            self._values = values
            listeners = list(self._listeners)
        for key in changed:
            for listener, owner in listeners:
                handler = getattr(listener, 'onSharedPreferenceChanged', listener)
                try:
                    owner.copy().run(handler, self, key)
                except Exception:
                    sink.report_exception('SharedPreferences listener %r' % listener)

    def getAll(self):
        from onegram.jcollections import HashMap
        with self._lock:
            return HashMap(dict(self._values))

    def contains(self, key):
        with self._lock:
            return str(key) in self._values

    def _get(self, key, default, cast):
        with self._lock:
            value = self._values.get(str(key))
        if value is None:
            return default
        try:
            return cast(value)
        except (TypeError, ValueError):
            raise jvm.ClassCastException('Preference %s has another type' % key)

    def getString(self, key, default=None):
        return self._get(key, default, str)

    def getStringSet(self, key, default=None):
        from onegram.jcollections import HashSet
        value = self._get(key, None, list)
        return HashSet(value) if value is not None else default

    def getInt(self, key, default=0):
        return self._get(key, default, int)

    def getLong(self, key, default=0):
        return self._get(key, default, int)

    def getFloat(self, key, default=0.0):
        return self._get(key, default, float)

    def getBoolean(self, key, default=False):
        return self._get(key, default, bool)

    def edit(self):
        return SharedPreferencesEditor(self)

    def registerOnSharedPreferenceChangeListener(self, listener):
        with self._lock:
            if all(entry[0] is not listener for entry in self._listeners):
                self._listeners.append((listener, scope.capture()))

    def unregisterOnSharedPreferenceChangeListener(self, listener):
        with self._lock:
            self._listeners[:] = [entry for entry in self._listeners if entry[0] is not listener]

    def _release(self, record):
        with self._lock:
            self._listeners[:] = [entry for entry in self._listeners if not lifecycle.owned_by(entry[1], record)]


@java_class('android.content.ClipData')
class ClipData(JavaObject):
    @java_class('android.content.ClipData$Item')
    class Item(JavaObject):
        def __init__(self, text=None, intent=None, uri=None):
            self._text = text
            self._uri = uri

        def getText(self):
            return self._text

        def getUri(self):
            return self._uri

        def coerceToText(self, context):
            return self._text if self._text is not None else (str(self._uri) if self._uri is not None else '')

    def __init__(self, label, items):
        self._label = label
        self._items = list(items)

    @staticmethod
    def newPlainText(label, text):
        return ClipData(label, [ClipData.Item(None if text is None else str(text))])

    @staticmethod
    def newRawUri(label, uri):
        return ClipData(label, [ClipData.Item(None, None, uri)])

    @staticmethod
    def newUri(resolver, label, uri):
        return ClipData.newRawUri(label, uri)

    def getItemCount(self):
        return len(self._items)

    def getItemAt(self, index):
        return self._items[index]

    def getDescription(self):
        return ClipDescription(self._label)

    def addItem(self, item):
        self._items.append(item)


@java_class('android.content.ClipDescription')
class ClipDescription(JavaObject):
    MIMETYPE_TEXT_PLAIN = 'text/plain'

    def __init__(self, label):
        self._label = label

    def getLabel(self):
        return self._label

    def hasMimeType(self, mime):
        return str(mime).startswith('text/')


@java_class('android.content.ClipboardManager')
class ClipboardManager(JavaObject):
    def __init__(self):
        self._listeners = []

    def _call(self, function):
        from onegram.native import native_views
        from onegram import objc
        if native_views.on_main():
            return function()
        return objc.run_on_main_sync(function)

    def setPrimaryClip(self, clip):
        from onegram.native import uikit
        item = clip.getItemAt(0) if clip.getItemCount() else None
        text = item.coerceToText(None) if item is not None else ''
        self._call(lambda: uikit.set_clipboard_text(text))
        for listener, owner in list(self._listeners):
            handler = getattr(listener, 'onPrimaryClipChanged', listener)
            try:
                owner.copy().run(handler)
            except Exception:
                sink.report_exception('Clipboard listener %r' % listener)

    def getPrimaryClip(self):
        from onegram.native import uikit
        text = self._call(uikit.clipboard_text)
        if text is None:
            return None
        return ClipData.newPlainText('', text)

    def hasPrimaryClip(self):
        return self.getPrimaryClip() is not None

    def getPrimaryClipDescription(self):
        clip = self.getPrimaryClip()
        return clip.getDescription() if clip is not None else None

    def clearPrimaryClip(self):
        from onegram.native import uikit
        self._call(lambda: uikit.set_clipboard_text(''))

    def setText(self, text):
        self.setPrimaryClip(ClipData.newPlainText('', text))

    def getText(self):
        clip = self.getPrimaryClip()
        return clip.getItemAt(0).getText() if clip is not None else None

    def hasText(self):
        return self.getText() not in (None, '')

    def addPrimaryClipChangedListener(self, listener):
        self._listeners.append((listener, scope.capture()))

    def removePrimaryClipChangedListener(self, listener):
        self._listeners[:] = [entry for entry in self._listeners if entry[0] is not listener]

    def _release(self, record):
        self._listeners[:] = [entry for entry in self._listeners if not lifecycle.owned_by(entry[1], record)]


_clipboard = ClipboardManager()


@lifecycle.on_release
def _release_listeners(record):
    _clipboard._release(record)
    with _Preferences._instances_lock:
        preferences = list(_Preferences._instances.values())
    for instance in preferences:
        instance._release(record)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _uri():
    from onegram.emulation.android_net import Uri
    return Uri


def _dex():
    from onegram.dex import runtime
    return runtime


def _units(text):
    return len(java_lang_core.utf16(text))


def _substring(text, begin, end=None):
    end = len(text) if end is None else end
    if begin < 0 or end > len(text) or begin > end:
        raise _exc('java.lang.StringIndexOutOfBoundsException', 'begin %d, end %d, length %d' % (begin, end, len(text)))
    return text[begin:end]


def _char_at(text, index):
    if not 0 <= index < len(text):
        raise _exc('java.lang.StringIndexOutOfBoundsException', 'index %d, length %d' % (index, len(text)))
    return text[index]


def _index_of(text, target, start):
    return text.find(target, max(0, start))


def _rect_flatten(rect):
    return '%d %d %d %d' % (rect.left, rect.top, rect.right, rect.bottom)


def _rect_short(rect):
    return '[%d,%d][%d,%d]' % (rect.left, rect.top, rect.right, rect.bottom)


_RECT_PATTERN = re.compile(r'(-?[0-9]+) (-?[0-9]+) (-?[0-9]+) (-?[0-9]+)')


def _rect_unflatten(text):
    if not text:
        return None
    match = _RECT_PATTERN.fullmatch(text)
    if match is None:
        return None
    return jvm.python_class('android.graphics.Rect')(*(java_lang_core.Integer.parseInt(match.group(index)) for index in range(1, 5)))


def _class_name_of(clazz):
    return jvm.require_class(clazz).getName()


def _clip_string(clip, redact):
    parts = []
    label = clip.getDescription().getLabel()
    if label is not None:
        text = jcollections.jstr(label)
        parts.append('hasLabel(%d)' % _units(text) if redact else '"%s"' % text)
    for index in range(clip.getItemCount()):
        item = clip.getItemAt(index)
        text = item.getText()
        uri = item.getUri()
        if text is not None:
            text = jcollections.jstr(text)
            body = 'T:' + ('{%d}' % _units(text) if redact else text)
        elif uri is not None:
            body = 'U:' + (uri.toSafeString() if redact else uri.toString())
        else:
            body = 'NULL'
        parts.append('{' + body + '}')
    return ' '.join(parts)


@java_class('android.content.ComponentName')
class ComponentName(Parcelable, Cloneable, Comparable):
    CREATOR = None

    def __init__(self, *arguments):
        if len(arguments) == 1:
            source = arguments[0]
            self._package = source.readString()
            if self._package is None:
                raise _exc('java.lang.NullPointerException', 'package name is null')
            self._class = source.readString()
            if self._class is None:
                raise _exc('java.lang.NullPointerException', 'class name is null')
            return
        package, name = arguments
        if package is None:
            raise _exc('java.lang.NullPointerException', 'package name is null')
        if name is None:
            raise _exc('java.lang.NullPointerException', 'class name is null')
        self._package = package if isinstance(package, str) else package.getPackageName()
        self._class = name if isinstance(name, str) else _class_name_of(name)

    @staticmethod
    def createRelative(package, name):
        if not name:
            raise _exc('java.lang.IllegalArgumentException', 'class name cannot be empty')
        if not isinstance(package, str):
            package = package.getPackageName()
        return ComponentName(package, package + name if name[0] == '.' else name)

    @staticmethod
    def unflattenFromString(text):
        separator = text.find('/')
        if separator < 0 or separator + 1 >= len(text):
            return None
        package = text[:separator]
        name = text[separator + 1:]
        if name and name[0] == '.':
            name = package + name
        return ComponentName(package, name)

    @staticmethod
    def appendShortString(builder, package, name):
        builder.append(package).append('/')
        builder.append(ComponentName._short_class(package, name))

    @staticmethod
    def _short_class(package, name):
        if name.startswith(package) and len(name) > len(package) and name[len(package)] == '.':
            return name[len(package):]
        return name

    def clone(self):
        return ComponentName(self._package, self._class)

    def getPackageName(self):
        return self._package

    def getClassName(self):
        return self._class

    def getShortClassName(self):
        return ComponentName._short_class(self._package, self._class)

    def flattenToString(self):
        return self._package + '/' + self._class

    def flattenToShortString(self):
        return self._package + '/' + ComponentName._short_class(self._package, self._class)

    def toShortString(self):
        return '{' + self._package + '/' + self._class + '}'

    def toString(self):
        return 'ComponentInfo{' + self._package + '/' + self._class + '}'

    def equals(self, other):
        return isinstance(other, ComponentName) and self._package == other._package and self._class == other._class

    def hashCode(self):
        return jcollections._int32(jcollections.jhash(self._package) + jcollections.jhash(self._class))

    def compareTo(self, other):
        result = java_lang_core.String.compareTo(self._package, other._package)
        if result != 0:
            return result
        return java_lang_core.String.compareTo(self._class, other._class)

    def describeContents(self):
        return 0

    def _write_component(self, out, flags):
        out.writeString(self._package)
        out.writeString(self._class)

    @staticmethod
    def _write_nullable(component, out):
        if component is not None:
            component.writeToParcel(out, 0)
        else:
            out.writeString(None)

    @staticmethod
    def readFromParcel(source):
        package = source.readString()
        if package is None:
            return None
        component = ComponentName.__new__(ComponentName)
        component._package = package
        component._class = source.readString()
        return component


class _ComponentNameCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        return ComponentName(source)

    def newArray(self, size):
        return jvm.array_type(ComponentName)(int(size))


ComponentName.CREATOR = jvm.register(_ComponentNameCreator, 'android.content.ComponentName$1')()
ComponentName.writeToParcel = jvm.StaticOrInstance(ComponentName._write_nullable, ComponentName._write_component, (2,))


_COPY_ALL = 0
_COPY_FILTER = 1


def _is_parcel(value):
    from onegram.emulation.android_os_parcel import Parcel
    return isinstance(value, Parcel)


@java_class('android.content.Intent')
class Intent(Parcelable, Cloneable):
    CREATOR = None
    ACTION_MAIN = 'android.intent.action.MAIN'
    ACTION_VIEW = 'android.intent.action.VIEW'
    ACTION_QUICK_VIEW = 'android.intent.action.QUICK_VIEW'
    ACTION_DEFAULT = ACTION_VIEW
    ACTION_ATTACH_DATA = 'android.intent.action.ATTACH_DATA'
    ACTION_EDIT = 'android.intent.action.EDIT'
    ACTION_INSERT_OR_EDIT = 'android.intent.action.INSERT_OR_EDIT'
    ACTION_PICK = 'android.intent.action.PICK'
    ACTION_CREATE_REMINDER = 'android.intent.action.CREATE_REMINDER'
    ACTION_CREATE_SHORTCUT = 'android.intent.action.CREATE_SHORTCUT'
    ACTION_CHOOSER = 'android.intent.action.CHOOSER'
    ACTION_GET_CONTENT = 'android.intent.action.GET_CONTENT'
    ACTION_DIAL = 'android.intent.action.DIAL'
    ACTION_CALL = 'android.intent.action.CALL'
    ACTION_CARRIER_SETUP = 'android.intent.action.CARRIER_SETUP'
    ACTION_SENDTO = 'android.intent.action.SENDTO'
    ACTION_SEND = 'android.intent.action.SEND'
    ACTION_SEND_MULTIPLE = 'android.intent.action.SEND_MULTIPLE'
    ACTION_ANSWER = 'android.intent.action.ANSWER'
    ACTION_INSERT = 'android.intent.action.INSERT'
    ACTION_PASTE = 'android.intent.action.PASTE'
    ACTION_DELETE = 'android.intent.action.DELETE'
    ACTION_RUN = 'android.intent.action.RUN'
    ACTION_SYNC = 'android.intent.action.SYNC'
    ACTION_PICK_ACTIVITY = 'android.intent.action.PICK_ACTIVITY'
    ACTION_SEARCH = 'android.intent.action.SEARCH'
    ACTION_SYSTEM_TUTORIAL = 'android.intent.action.SYSTEM_TUTORIAL'
    ACTION_WEB_SEARCH = 'android.intent.action.WEB_SEARCH'
    ACTION_ASSIST = 'android.intent.action.ASSIST'
    ACTION_VOICE_ASSIST = 'android.intent.action.VOICE_ASSIST'
    ACTION_ALL_APPS = 'android.intent.action.ALL_APPS'
    ACTION_SET_WALLPAPER = 'android.intent.action.SET_WALLPAPER'
    ACTION_BUG_REPORT = 'android.intent.action.BUG_REPORT'
    ACTION_FACTORY_TEST = 'android.intent.action.FACTORY_TEST'
    ACTION_CALL_BUTTON = 'android.intent.action.CALL_BUTTON'
    ACTION_VOICE_COMMAND = 'android.intent.action.VOICE_COMMAND'
    ACTION_SEARCH_LONG_PRESS = 'android.intent.action.SEARCH_LONG_PRESS'
    ACTION_APP_ERROR = 'android.intent.action.APP_ERROR'
    ACTION_POWER_USAGE_SUMMARY = 'android.intent.action.POWER_USAGE_SUMMARY'
    ACTION_MANAGE_NETWORK_USAGE = 'android.intent.action.MANAGE_NETWORK_USAGE'
    ACTION_INSTALL_PACKAGE = 'android.intent.action.INSTALL_PACKAGE'
    ACTION_INSTALL_FAILURE = 'android.intent.action.INSTALL_FAILURE'
    ACTION_UNINSTALL_PACKAGE = 'android.intent.action.UNINSTALL_PACKAGE'
    ACTION_MANAGE_UNUSED_APPS = 'android.intent.action.MANAGE_UNUSED_APPS'
    ACTION_VIEW_PERMISSION_USAGE = 'android.intent.action.VIEW_PERMISSION_USAGE'
    ACTION_VIEW_PERMISSION_USAGE_FOR_PERIOD = 'android.intent.action.VIEW_PERMISSION_USAGE_FOR_PERIOD'
    ACTION_SAFETY_CENTER = 'android.intent.action.SAFETY_CENTER'
    ACTION_VIEW_LOCUS = 'android.intent.action.VIEW_LOCUS'
    ACTION_SHOW_APP_INFO = 'android.intent.action.SHOW_APP_INFO'
    ACTION_SHOW_WORK_APPS = 'android.intent.action.SHOW_WORK_APPS'
    ACTION_CREATE_NOTE = 'android.intent.action.CREATE_NOTE'
    ACTION_OPEN_DOCUMENT = 'android.intent.action.OPEN_DOCUMENT'
    ACTION_CREATE_DOCUMENT = 'android.intent.action.CREATE_DOCUMENT'
    ACTION_OPEN_DOCUMENT_TREE = 'android.intent.action.OPEN_DOCUMENT_TREE'
    ACTION_PROCESS_TEXT = 'android.intent.action.PROCESS_TEXT'
    ACTION_TRANSLATE = 'android.intent.action.TRANSLATE'
    ACTION_DEFINE = 'android.intent.action.DEFINE'
    ACTION_QUICK_CLOCK = 'android.intent.action.QUICK_CLOCK'
    ACTION_APPLICATION_PREFERENCES = 'android.intent.action.APPLICATION_PREFERENCES'
    ACTION_SCREEN_OFF = 'android.intent.action.SCREEN_OFF'
    ACTION_SCREEN_ON = 'android.intent.action.SCREEN_ON'
    ACTION_DREAMING_STOPPED = 'android.intent.action.DREAMING_STOPPED'
    ACTION_DREAMING_STARTED = 'android.intent.action.DREAMING_STARTED'
    ACTION_USER_PRESENT = 'android.intent.action.USER_PRESENT'
    ACTION_TIME_TICK = 'android.intent.action.TIME_TICK'
    ACTION_TIME_CHANGED = 'android.intent.action.TIME_SET'
    ACTION_DATE_CHANGED = 'android.intent.action.DATE_CHANGED'
    ACTION_TIMEZONE_CHANGED = 'android.intent.action.TIMEZONE_CHANGED'
    ACTION_LOCKED_BOOT_COMPLETED = 'android.intent.action.LOCKED_BOOT_COMPLETED'
    ACTION_BOOT_COMPLETED = 'android.intent.action.BOOT_COMPLETED'
    ACTION_CLOSE_SYSTEM_DIALOGS = 'android.intent.action.CLOSE_SYSTEM_DIALOGS'
    ACTION_PACKAGE_INSTALL = 'android.intent.action.PACKAGE_INSTALL'
    ACTION_PACKAGE_ADDED = 'android.intent.action.PACKAGE_ADDED'
    ACTION_PACKAGE_REPLACED = 'android.intent.action.PACKAGE_REPLACED'
    ACTION_MY_PACKAGE_REPLACED = 'android.intent.action.MY_PACKAGE_REPLACED'
    ACTION_PACKAGE_REMOVED = 'android.intent.action.PACKAGE_REMOVED'
    ACTION_PACKAGE_FULLY_REMOVED = 'android.intent.action.PACKAGE_FULLY_REMOVED'
    ACTION_PACKAGE_CHANGED = 'android.intent.action.PACKAGE_CHANGED'
    ACTION_PACKAGE_RESTARTED = 'android.intent.action.PACKAGE_RESTARTED'
    ACTION_PACKAGE_DATA_CLEARED = 'android.intent.action.PACKAGE_DATA_CLEARED'
    ACTION_PACKAGE_FIRST_LAUNCH = 'android.intent.action.PACKAGE_FIRST_LAUNCH'
    ACTION_PACKAGE_NEEDS_VERIFICATION = 'android.intent.action.PACKAGE_NEEDS_VERIFICATION'
    ACTION_PACKAGE_VERIFIED = 'android.intent.action.PACKAGE_VERIFIED'
    ACTION_PACKAGE_UNSTOPPED = 'android.intent.action.PACKAGE_UNSTOPPED'
    ACTION_PACKAGES_SUSPENDED = 'android.intent.action.PACKAGES_SUSPENDED'
    ACTION_PACKAGES_UNSUSPENDED = 'android.intent.action.PACKAGES_UNSUSPENDED'
    ACTION_MY_PACKAGE_SUSPENDED = 'android.intent.action.MY_PACKAGE_SUSPENDED'
    ACTION_MY_PACKAGE_UNSUSPENDED = 'android.intent.action.MY_PACKAGE_UNSUSPENDED'
    ACTION_UID_REMOVED = 'android.intent.action.UID_REMOVED'
    ACTION_INTENT_FILTER_NEEDS_VERIFICATION = 'android.intent.action.INTENT_FILTER_NEEDS_VERIFICATION'
    ACTION_EXTERNAL_APPLICATIONS_AVAILABLE = 'android.intent.action.EXTERNAL_APPLICATIONS_AVAILABLE'
    ACTION_EXTERNAL_APPLICATIONS_UNAVAILABLE = 'android.intent.action.EXTERNAL_APPLICATIONS_UNAVAILABLE'
    ACTION_WALLPAPER_CHANGED = 'android.intent.action.WALLPAPER_CHANGED'
    ACTION_CONFIGURATION_CHANGED = 'android.intent.action.CONFIGURATION_CHANGED'
    ACTION_LOCALE_CHANGED = 'android.intent.action.LOCALE_CHANGED'
    ACTION_APPLICATION_LOCALE_CHANGED = 'android.intent.action.APPLICATION_LOCALE_CHANGED'
    ACTION_BATTERY_CHANGED = 'android.intent.action.BATTERY_CHANGED'
    ACTION_BATTERY_LOW = 'android.intent.action.BATTERY_LOW'
    ACTION_BATTERY_OKAY = 'android.intent.action.BATTERY_OKAY'
    ACTION_POWER_CONNECTED = 'android.intent.action.ACTION_POWER_CONNECTED'
    ACTION_POWER_DISCONNECTED = 'android.intent.action.ACTION_POWER_DISCONNECTED'
    ACTION_SHUTDOWN = 'android.intent.action.ACTION_SHUTDOWN'
    ACTION_DEVICE_STORAGE_LOW = 'android.intent.action.DEVICE_STORAGE_LOW'
    ACTION_DEVICE_STORAGE_OK = 'android.intent.action.DEVICE_STORAGE_OK'
    ACTION_MANAGE_PACKAGE_STORAGE = 'android.intent.action.MANAGE_PACKAGE_STORAGE'
    ACTION_UMS_CONNECTED = 'android.intent.action.UMS_CONNECTED'
    ACTION_UMS_DISCONNECTED = 'android.intent.action.UMS_DISCONNECTED'
    ACTION_MEDIA_REMOVED = 'android.intent.action.MEDIA_REMOVED'
    ACTION_MEDIA_UNMOUNTED = 'android.intent.action.MEDIA_UNMOUNTED'
    ACTION_MEDIA_CHECKING = 'android.intent.action.MEDIA_CHECKING'
    ACTION_MEDIA_NOFS = 'android.intent.action.MEDIA_NOFS'
    ACTION_MEDIA_MOUNTED = 'android.intent.action.MEDIA_MOUNTED'
    ACTION_MEDIA_SHARED = 'android.intent.action.MEDIA_SHARED'
    ACTION_MEDIA_BAD_REMOVAL = 'android.intent.action.MEDIA_BAD_REMOVAL'
    ACTION_MEDIA_UNMOUNTABLE = 'android.intent.action.MEDIA_UNMOUNTABLE'
    ACTION_MEDIA_EJECT = 'android.intent.action.MEDIA_EJECT'
    ACTION_MEDIA_SCANNER_STARTED = 'android.intent.action.MEDIA_SCANNER_STARTED'
    ACTION_MEDIA_SCANNER_FINISHED = 'android.intent.action.MEDIA_SCANNER_FINISHED'
    ACTION_MEDIA_SCANNER_SCAN_FILE = 'android.intent.action.MEDIA_SCANNER_SCAN_FILE'
    ACTION_MEDIA_BUTTON = 'android.intent.action.MEDIA_BUTTON'
    ACTION_CAMERA_BUTTON = 'android.intent.action.CAMERA_BUTTON'
    ACTION_GTALK_SERVICE_CONNECTED = 'android.intent.action.GTALK_CONNECTED'
    ACTION_GTALK_SERVICE_DISCONNECTED = 'android.intent.action.GTALK_DISCONNECTED'
    ACTION_INPUT_METHOD_CHANGED = 'android.intent.action.INPUT_METHOD_CHANGED'
    ACTION_AIRPLANE_MODE_CHANGED = 'android.intent.action.AIRPLANE_MODE'
    ACTION_PROVIDER_CHANGED = 'android.intent.action.PROVIDER_CHANGED'
    ACTION_HEADSET_PLUG = 'android.intent.action.HEADSET_PLUG'
    ACTION_NEW_OUTGOING_CALL = 'android.intent.action.NEW_OUTGOING_CALL'
    ACTION_REBOOT = 'android.intent.action.REBOOT'
    ACTION_DOCK_EVENT = 'android.intent.action.DOCK_EVENT'
    ACTION_USER_BACKGROUND = 'android.intent.action.USER_BACKGROUND'
    ACTION_USER_FOREGROUND = 'android.intent.action.USER_FOREGROUND'
    ACTION_USER_INITIALIZE = 'android.intent.action.USER_INITIALIZE'
    ACTION_USER_UNLOCKED = 'android.intent.action.USER_UNLOCKED'
    ACTION_MANAGED_PROFILE_ADDED = 'android.intent.action.MANAGED_PROFILE_ADDED'
    ACTION_MANAGED_PROFILE_REMOVED = 'android.intent.action.MANAGED_PROFILE_REMOVED'
    ACTION_MANAGED_PROFILE_UNLOCKED = 'android.intent.action.MANAGED_PROFILE_UNLOCKED'
    ACTION_MANAGED_PROFILE_AVAILABLE = 'android.intent.action.MANAGED_PROFILE_AVAILABLE'
    ACTION_MANAGED_PROFILE_UNAVAILABLE = 'android.intent.action.MANAGED_PROFILE_UNAVAILABLE'
    ACTION_PROFILE_ACCESSIBLE = 'android.intent.action.PROFILE_ACCESSIBLE'
    ACTION_PROFILE_INACCESSIBLE = 'android.intent.action.PROFILE_INACCESSIBLE'
    ACTION_PROFILE_ADDED = 'android.intent.action.PROFILE_ADDED'
    ACTION_PROFILE_REMOVED = 'android.intent.action.PROFILE_REMOVED'
    ACTION_APPLICATION_RESTRICTIONS_CHANGED = 'android.intent.action.APPLICATION_RESTRICTIONS_CHANGED'
    CATEGORY_DEFAULT = 'android.intent.category.DEFAULT'
    CATEGORY_BROWSABLE = 'android.intent.category.BROWSABLE'
    CATEGORY_VOICE = 'android.intent.category.VOICE'
    CATEGORY_ALTERNATIVE = 'android.intent.category.ALTERNATIVE'
    CATEGORY_SELECTED_ALTERNATIVE = 'android.intent.category.SELECTED_ALTERNATIVE'
    CATEGORY_TAB = 'android.intent.category.TAB'
    CATEGORY_LAUNCHER = 'android.intent.category.LAUNCHER'
    CATEGORY_LEANBACK_LAUNCHER = 'android.intent.category.LEANBACK_LAUNCHER'
    CATEGORY_INFO = 'android.intent.category.INFO'
    CATEGORY_HOME = 'android.intent.category.HOME'
    CATEGORY_SECONDARY_HOME = 'android.intent.category.SECONDARY_HOME'
    CATEGORY_PREFERENCE = 'android.intent.category.PREFERENCE'
    CATEGORY_DEVELOPMENT_PREFERENCE = 'android.intent.category.DEVELOPMENT_PREFERENCE'
    CATEGORY_EMBED = 'android.intent.category.EMBED'
    CATEGORY_APP_MARKET = 'android.intent.category.APP_MARKET'
    CATEGORY_MONKEY = 'android.intent.category.MONKEY'
    CATEGORY_TEST = 'android.intent.category.TEST'
    CATEGORY_UNIT_TEST = 'android.intent.category.UNIT_TEST'
    CATEGORY_SAMPLE_CODE = 'android.intent.category.SAMPLE_CODE'
    CATEGORY_OPENABLE = 'android.intent.category.OPENABLE'
    CATEGORY_TYPED_OPENABLE = 'android.intent.category.TYPED_OPENABLE'
    CATEGORY_FRAMEWORK_INSTRUMENTATION_TEST = 'android.intent.category.FRAMEWORK_INSTRUMENTATION_TEST'
    CATEGORY_CAR_DOCK = 'android.intent.category.CAR_DOCK'
    CATEGORY_DESK_DOCK = 'android.intent.category.DESK_DOCK'
    CATEGORY_LE_DESK_DOCK = 'android.intent.category.LE_DESK_DOCK'
    CATEGORY_HE_DESK_DOCK = 'android.intent.category.HE_DESK_DOCK'
    CATEGORY_CAR_MODE = 'android.intent.category.CAR_MODE'
    CATEGORY_APP_BROWSER = 'android.intent.category.APP_BROWSER'
    CATEGORY_APP_CALCULATOR = 'android.intent.category.APP_CALCULATOR'
    CATEGORY_APP_CALENDAR = 'android.intent.category.APP_CALENDAR'
    CATEGORY_APP_CONTACTS = 'android.intent.category.APP_CONTACTS'
    CATEGORY_APP_EMAIL = 'android.intent.category.APP_EMAIL'
    CATEGORY_APP_GALLERY = 'android.intent.category.APP_GALLERY'
    CATEGORY_APP_MAPS = 'android.intent.category.APP_MAPS'
    CATEGORY_APP_MESSAGING = 'android.intent.category.APP_MESSAGING'
    CATEGORY_APP_MUSIC = 'android.intent.category.APP_MUSIC'
    CATEGORY_APP_FILES = 'android.intent.category.APP_FILES'
    CATEGORY_APP_WEATHER = 'android.intent.category.APP_WEATHER'
    CATEGORY_APP_FITNESS = 'android.intent.category.APP_FITNESS'
    CATEGORY_ACCESSIBILITY_SHORTCUT_TARGET = 'android.intent.category.ACCESSIBILITY_SHORTCUT_TARGET'
    EXTRA_TEMPLATE = 'android.intent.extra.TEMPLATE'
    EXTRA_TEXT = 'android.intent.extra.TEXT'
    EXTRA_HTML_TEXT = 'android.intent.extra.HTML_TEXT'
    EXTRA_STREAM = 'android.intent.extra.STREAM'
    EXTRA_EMAIL = 'android.intent.extra.EMAIL'
    EXTRA_CC = 'android.intent.extra.CC'
    EXTRA_BCC = 'android.intent.extra.BCC'
    EXTRA_SUBJECT = 'android.intent.extra.SUBJECT'
    EXTRA_INTENT = 'android.intent.extra.INTENT'
    EXTRA_TITLE = 'android.intent.extra.TITLE'
    EXTRA_INITIAL_INTENTS = 'android.intent.extra.INITIAL_INTENTS'
    EXTRA_ALTERNATE_INTENTS = 'android.intent.extra.ALTERNATE_INTENTS'
    EXTRA_EXCLUDE_COMPONENTS = 'android.intent.extra.EXCLUDE_COMPONENTS'
    EXTRA_CHOOSER_TARGETS = 'android.intent.extra.CHOOSER_TARGETS'
    EXTRA_CHOOSER_REFINEMENT_INTENT_SENDER = 'android.intent.extra.CHOOSER_REFINEMENT_INTENT_SENDER'
    EXTRA_CHOOSER_CUSTOM_ACTIONS = 'android.intent.extra.CHOOSER_CUSTOM_ACTIONS'
    EXTRA_CHOOSER_MODIFY_SHARE_ACTION = 'android.intent.extra.CHOOSER_MODIFY_SHARE_ACTION'
    EXTRA_CONTENT_ANNOTATIONS = 'android.intent.extra.CONTENT_ANNOTATIONS'
    EXTRA_RESULT_RECEIVER = 'android.intent.extra.RESULT_RECEIVER'
    EXTRA_REPLACEMENT_EXTRAS = 'android.intent.extra.REPLACEMENT_EXTRAS'
    EXTRA_CHOSEN_COMPONENT_INTENT_SENDER = 'android.intent.extra.CHOSEN_COMPONENT_INTENT_SENDER'
    EXTRA_CHOSEN_COMPONENT = 'android.intent.extra.CHOSEN_COMPONENT'
    EXTRA_AUTO_LAUNCH_SINGLE_CHOICE = 'android.intent.extra.AUTO_LAUNCH_SINGLE_CHOICE'
    EXTRA_CONTENT_QUERY = 'android.intent.extra.CONTENT_QUERY'
    EXTRA_METADATA_TEXT = 'android.intent.extra.METADATA_TEXT'
    EXTRA_KEY_EVENT = 'android.intent.extra.KEY_EVENT'
    EXTRA_DONT_KILL_APP = 'android.intent.extra.DONT_KILL_APP'
    EXTRA_PHONE_NUMBER = 'android.intent.extra.PHONE_NUMBER'
    EXTRA_UID = 'android.intent.extra.UID'
    EXTRA_PACKAGES = 'android.intent.extra.PACKAGES'
    EXTRA_DATA_REMOVED = 'android.intent.extra.DATA_REMOVED'
    EXTRA_REPLACING = 'android.intent.extra.REPLACING'
    EXTRA_ALARM_COUNT = 'android.intent.extra.ALARM_COUNT'
    EXTRA_DOCK_STATE = 'android.intent.extra.DOCK_STATE'
    EXTRA_DOCK_STATE_UNDOCKED = 0
    EXTRA_DOCK_STATE_DESK = 1
    EXTRA_DOCK_STATE_CAR = 2
    EXTRA_DOCK_STATE_LE_DESK = 3
    EXTRA_DOCK_STATE_HE_DESK = 4
    METADATA_DOCK_HOME = 'android.dock_home'
    EXTRA_REMOTE_INTENT_TOKEN = 'android.intent.extra.remote_intent_token'
    EXTRA_CHANGED_COMPONENT_NAME = 'android.intent.extra.changed_component_name'
    EXTRA_CHANGED_COMPONENT_NAME_LIST = 'android.intent.extra.changed_component_name_list'
    EXTRA_CHANGED_PACKAGE_LIST = 'android.intent.extra.changed_package_list'
    EXTRA_CHANGED_UID_LIST = 'android.intent.extra.changed_uid_list'
    EXTRA_LOCAL_ONLY = 'android.intent.extra.LOCAL_ONLY'
    EXTRA_ALLOW_MULTIPLE = 'android.intent.extra.ALLOW_MULTIPLE'
    EXTRA_SHORTCUT_INTENT = 'android.intent.extra.shortcut.INTENT'
    EXTRA_SHORTCUT_NAME = 'android.intent.extra.shortcut.NAME'
    EXTRA_SHORTCUT_ICON = 'android.intent.extra.shortcut.ICON'
    EXTRA_SHORTCUT_ICON_RESOURCE = 'android.intent.extra.shortcut.ICON_RESOURCE'
    EXTRA_SHORTCUT_ID = 'android.intent.extra.shortcut.ID'
    EXTRA_MIME_TYPES = 'android.intent.extra.MIME_TYPES'
    EXTRA_ORIGINATING_URI = 'android.intent.extra.ORIGINATING_URI'
    EXTRA_REFERRER = 'android.intent.extra.REFERRER'
    EXTRA_REFERRER_NAME = 'android.intent.extra.REFERRER_NAME'
    EXTRA_INSTALLER_PACKAGE_NAME = 'android.intent.extra.INSTALLER_PACKAGE_NAME'
    EXTRA_NOT_UNKNOWN_SOURCE = 'android.intent.extra.NOT_UNKNOWN_SOURCE'
    EXTRA_RETURN_RESULT = 'android.intent.extra.RETURN_RESULT'
    EXTRA_ALLOW_REPLACE = 'android.intent.extra.ALLOW_REPLACE'
    EXTRA_RESTRICTIONS_LIST = 'android.intent.extra.restrictions_list'
    EXTRA_RESTRICTIONS_BUNDLE = 'android.intent.extra.restrictions_bundle'
    EXTRA_RESTRICTIONS_INTENT = 'android.intent.extra.restrictions_intent'
    EXTRA_ASSIST_PACKAGE = 'android.intent.extra.ASSIST_PACKAGE'
    EXTRA_ASSIST_UID = 'android.intent.extra.ASSIST_UID'
    EXTRA_ASSIST_CONTEXT = 'android.intent.extra.ASSIST_CONTEXT'
    EXTRA_ASSIST_INPUT_HINT_KEYBOARD = 'android.intent.extra.ASSIST_INPUT_HINT_KEYBOARD'
    EXTRA_ASSIST_INPUT_DEVICE_ID = 'android.intent.extra.ASSIST_INPUT_DEVICE_ID'
    EXTRA_QUICK_VIEW_FEATURES = 'android.intent.extra.QUICK_VIEW_FEATURES'
    EXTRA_PROCESS_TEXT = 'android.intent.extra.PROCESS_TEXT'
    EXTRA_PROCESS_TEXT_READONLY = 'android.intent.extra.PROCESS_TEXT_READONLY'
    EXTRA_FROM_STORAGE = 'android.intent.extra.FROM_STORAGE'
    EXTRA_INDEX = 'android.intent.extra.INDEX'
    EXTRA_SPLIT_NAME = 'android.intent.extra.SPLIT_NAME'
    EXTRA_COMPONENT_NAME = 'android.intent.extra.COMPONENT_NAME'
    EXTRA_PACKAGE_NAME = 'android.intent.extra.PACKAGE_NAME'
    EXTRA_SUSPENDED_PACKAGE_EXTRAS = 'android.intent.extra.SUSPENDED_PACKAGE_EXTRAS'
    EXTRA_LOCUS_ID = 'android.intent.extra.LOCUS_ID'
    EXTRA_QUIET_MODE = 'android.intent.extra.QUIET_MODE'
    EXTRA_USER = 'android.intent.extra.USER'
    EXTRA_TIMEZONE = 'time-zone'
    EXTRA_DURATION_MILLIS = 'android.intent.extra.DURATION_MILLIS'
    EXTRA_PERMISSION_GROUP_NAME = 'android.intent.extra.PERMISSION_GROUP_NAME'
    EXTRA_ATTRIBUTION_TAGS = 'android.intent.extra.ATTRIBUTION_TAGS'
    EXTRA_START_TIME = 'android.intent.extra.START_TIME'
    EXTRA_END_TIME = 'android.intent.extra.END_TIME'
    FLAG_GRANT_READ_URI_PERMISSION = 0x00000001
    FLAG_GRANT_WRITE_URI_PERMISSION = 0x00000002
    FLAG_FROM_BACKGROUND = 0x00000004
    FLAG_DEBUG_LOG_RESOLUTION = 0x00000008
    FLAG_EXCLUDE_STOPPED_PACKAGES = 0x00000010
    FLAG_INCLUDE_STOPPED_PACKAGES = 0x00000020
    FLAG_GRANT_PERSISTABLE_URI_PERMISSION = 0x00000040
    FLAG_GRANT_PREFIX_URI_PERMISSION = 0x00000080
    FLAG_DIRECT_BOOT_AUTO = 0x00000100
    FLAG_ACTIVITY_NO_HISTORY = 0x40000000
    FLAG_ACTIVITY_SINGLE_TOP = 0x20000000
    FLAG_ACTIVITY_NEW_TASK = 0x10000000
    FLAG_ACTIVITY_MULTIPLE_TASK = 0x08000000
    FLAG_ACTIVITY_CLEAR_TOP = 0x04000000
    FLAG_ACTIVITY_FORWARD_RESULT = 0x02000000
    FLAG_ACTIVITY_PREVIOUS_IS_TOP = 0x01000000
    FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS = 0x00800000
    FLAG_ACTIVITY_BROUGHT_TO_FRONT = 0x00400000
    FLAG_ACTIVITY_RESET_TASK_IF_NEEDED = 0x00200000
    FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY = 0x00100000
    FLAG_ACTIVITY_CLEAR_WHEN_TASK_RESET = 0x00080000
    FLAG_ACTIVITY_NEW_DOCUMENT = 0x00080000
    FLAG_ACTIVITY_NO_USER_ACTION = 0x00040000
    FLAG_ACTIVITY_REORDER_TO_FRONT = 0x00020000
    FLAG_ACTIVITY_NO_ANIMATION = 0x00010000
    FLAG_ACTIVITY_CLEAR_TASK = 0x00008000
    FLAG_ACTIVITY_TASK_ON_HOME = 0x00004000
    FLAG_ACTIVITY_RETAIN_IN_RECENTS = 0x00002000
    FLAG_ACTIVITY_LAUNCH_ADJACENT = 0x00001000
    FLAG_ACTIVITY_MATCH_EXTERNAL = 0x00000800
    FLAG_ACTIVITY_REQUIRE_NON_BROWSER = 0x00000400
    FLAG_ACTIVITY_REQUIRE_DEFAULT = 0x00000200
    FLAG_RECEIVER_REGISTERED_ONLY = 0x40000000
    FLAG_RECEIVER_REPLACE_PENDING = 0x20000000
    FLAG_RECEIVER_FOREGROUND = 0x10000000
    FLAG_RECEIVER_NO_ABORT = 0x08000000
    FLAG_RECEIVER_VISIBLE_TO_INSTANT_APPS = 0x00200000
    URI_INTENT_SCHEME = 1 << 0
    URI_ANDROID_APP_SCHEME = 1 << 1
    URI_ALLOW_UNSAFE = 1 << 2
    FILL_IN_ACTION = 1 << 0
    FILL_IN_DATA = 1 << 1
    FILL_IN_CATEGORIES = 1 << 2
    FILL_IN_COMPONENT = 1 << 3
    FILL_IN_PACKAGE = 1 << 4
    FILL_IN_SOURCE_BOUNDS = 1 << 5
    FILL_IN_SELECTOR = 1 << 6
    FILL_IN_CLIP_DATA = 1 << 7
    FILL_IN_IDENTIFIER = 1 << 8

    _IMMUTABLE_FLAGS = FLAG_GRANT_READ_URI_PERMISSION | FLAG_GRANT_WRITE_URI_PERMISSION | FLAG_GRANT_PERSISTABLE_URI_PERMISSION | FLAG_GRANT_PREFIX_URI_PERMISSION

    @java_class('android.content.Intent$FilterComparison')
    class FilterComparison(JavaObject):
        def __init__(self, intent):
            self._intent = intent
            self._hash = intent.filterHashCode()

        def getIntent(self):
            return self._intent

        def equals(self, other):
            return isinstance(other, Intent.FilterComparison) and self._intent.filterEquals(other._intent)

        def hashCode(self):
            return self._hash

    @java_class('android.content.Intent$ShortcutIconResource')
    class ShortcutIconResource(Parcelable):
        def __init__(self):
            self.packageName = None
            self.resourceName = None

        @staticmethod
        def fromContext(context, identifier):
            icon = Intent.ShortcutIconResource()
            icon.packageName = context.getPackageName()
            icon.resourceName = context.getResources().getResourceName(identifier)
            return icon

        def describeContents(self):
            return 0

        def toString(self):
            return self.resourceName

    def __init__(self, *arguments):
        self._action = None
        self._data = None
        self._type = None
        self._identifier = None
        self._package = None
        self._component = None
        self._flags = 0
        self._categories = _ArraySet()
        self._extras = None
        self._source_bounds = None
        self._selector = None
        self._clip_data = None
        self._content_user_hint = UserHandle.USER_CURRENT
        self._original_intent = None
        if not arguments:
            return
        first = arguments[0]
        if len(arguments) == 1:
            if isinstance(first, Intent):
                self._copy_from(first, _COPY_ALL)
            elif _is_parcel(first):
                self.readFromParcel(first)
            else:
                self._action = first
        elif len(arguments) == 2:
            if isinstance(first, Context):
                self._component = ComponentName(first, arguments[1])
            else:
                self._action = first
                self._data = arguments[1]
        elif len(arguments) == 4:
            self._action = first
            self._data = arguments[1]
            self._component = ComponentName(arguments[2], arguments[3])
        else:
            raise TypeError('No overload of android.content.Intent.<init> matches %d argument(s)' % len(arguments))

    def _copy_from(self, other, mode):
        self._action = other._action
        self._data = other._data
        self._type = other._type
        self._identifier = other._identifier
        self._package = other._package
        self._component = other._component
        self._categories = _ArraySet(other._categories)
        if mode == _COPY_FILTER:
            return
        self._flags = other._flags
        if other._source_bounds is not None:
            self._source_bounds = jvm.python_class('android.graphics.Rect')(other._source_bounds)
        if other._selector is not None:
            self._selector = Intent(other._selector)
        if other._extras is not None:
            self._extras = Bundle(other._extras)
        self._clip_data = other._clip_data

    def _bundle(self):
        if self._extras is None:
            self._extras = Bundle()
        return self._extras

    def _extra(self, name):
        return None if self._extras is None else self._extras._value(name)

    def clone(self):
        return Intent(self)

    def cloneFilter(self):
        intent = Intent()
        intent._copy_from(self, _COPY_FILTER)
        return intent

    @staticmethod
    def createChooser(target, title, *sender):
        intent = Intent(Intent.ACTION_CHOOSER)
        intent._bundle()._put_tracking(Intent.EXTRA_INTENT, target)
        if title is not None:
            intent._bundle()._put(Intent.EXTRA_TITLE, title)
        if sender and sender[0] is not None:
            intent._bundle()._put_tracking(Intent.EXTRA_CHOSEN_COMPONENT_INTENT_SENDER, sender[0])
        permissions = target.getFlags() & Intent._IMMUTABLE_FLAGS
        if permissions:
            clip = target.getClipData()
            if clip is None and target.getData() is not None:
                clip = ClipData(None, [ClipData.Item(None, None, target.getData())])
            if clip is not None:
                intent.setClipData(clip)
                intent.addFlags(permissions)
        return intent

    @staticmethod
    def makeMainActivity(component):
        intent = Intent(Intent.ACTION_MAIN)
        intent.setComponent(component)
        intent.addCategory(Intent.CATEGORY_LAUNCHER)
        return intent

    @staticmethod
    def makeMainSelectorActivity(action, category):
        intent = Intent(Intent.ACTION_MAIN)
        intent.addCategory(Intent.CATEGORY_LAUNCHER)
        selector = Intent()
        selector.setAction(action)
        selector.addCategory(category)
        intent.setSelector(selector)
        return intent

    @staticmethod
    def makeRestartActivityTask(component):
        intent = Intent.makeMainActivity(component)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK)
        return intent

    @staticmethod
    def getIntent(uri):
        return Intent.parseUri(uri, 0)

    @staticmethod
    def normalizeMimeType(kind):
        if kind is None:
            return None
        from onegram.emulation.java_locale import Locale
        kind = java_lang_core.String.toLowerCase(java_lang_core.String.trim(kind), Locale.ROOT)
        semicolon = kind.find(';')
        return kind[:semicolon] if semicolon != -1 else kind

    @staticmethod
    def parseUri(uri, flags):
        parser = _IntentUriParser(uri, int(flags))
        try:
            return parser.parse()
        except jvm.python_class('java.lang.IndexOutOfBoundsException'):
            raise _uri_syntax(uri, 'illegal Intent URI format', parser.position) from None

    def toURI(self):
        return self.toUri(0)

    def toUri(self, flags):
        flags = int(flags)
        Uri = _uri()
        builder = []
        if flags & Intent.URI_ANDROID_APP_SCHEME:
            if self._package is None:
                raise _exc('java.lang.IllegalArgumentException', 'Intent must include an explicit package name to build an android-app: ' + self.toString())
            builder.append('android-app://')
            builder.append(Uri.encode(self._package))
            scheme = None
            if self._data is not None:
                scheme = self._data.getScheme()
                if scheme is not None:
                    builder.append('/' + scheme)
                    authority = self._data.getEncodedAuthority()
                    if authority is not None:
                        builder.append('/' + authority)
                        path = self._data.getEncodedPath()
                        if path is not None:
                            builder.append(path)
                        query = self._data.getEncodedQuery()
                        if query is not None:
                            builder.append('?' + query)
                        fragment = self._data.getEncodedFragment()
                        if fragment is not None:
                            builder.append('#' + fragment)
            builder.append(self._uri_fragment(None, Intent.ACTION_MAIN if scheme is None else Intent.ACTION_VIEW, self._package, flags))
            return ''.join(builder)
        scheme = None
        if self._data is not None:
            data = self._data.toString()
            if flags & Intent.URI_INTENT_SCHEME:
                for index, character in enumerate(data):
                    if 'a' <= character <= 'z' or 'A' <= character <= 'Z' or '0' <= character <= '9' or character in '.-+':
                        continue
                    if character == ':' and index > 0:
                        scheme = data[:index]
                        builder.append('intent:')
                        data = data[index + 1:]
                    break
            builder.append(data)
        elif flags & Intent.URI_INTENT_SCHEME:
            builder.append('intent:')
        builder.append(self._uri_fragment(scheme, Intent.ACTION_VIEW, None, flags))
        return ''.join(builder)

    def _uri_fragment(self, scheme, default_action, default_package, flags):
        fragment = self._uri_inner(scheme, default_action, default_package, flags)
        if self._selector is not None:
            selector = self._selector
            fragment += 'SEL;' + selector._uri_inner(selector._data.getScheme() if selector._data is not None else None, None, None, flags)
        return '#Intent;' + fragment + 'end' if fragment else ''

    def _uri_inner(self, scheme, default_action, default_package, flags):
        Uri = _uri()
        parts = []
        if scheme is not None:
            parts.append('scheme=' + Uri.encode(scheme) + ';')
        if self._action is not None and self._action != default_action:
            parts.append('action=' + Uri.encode(self._action) + ';')
        for category in self._categories:
            parts.append('category=' + Uri.encode(category) + ';')
        if self._type is not None:
            parts.append('type=' + Uri.encode(self._type, '/') + ';')
        if self._identifier is not None:
            parts.append('identifier=' + Uri.encode(self._identifier, '/') + ';')
        if self._flags != 0:
            parts.append('launchFlags=0x%x;' % (self._flags & 0xffffffff))
        if self._package is not None and self._package != default_package:
            parts.append('package=' + Uri.encode(self._package) + ';')
        if self._component is not None:
            parts.append('component=' + Uri.encode(self._component.flattenToShortString(), '/') + ';')
        if self._source_bounds is not None:
            parts.append('sourceBounds=' + Uri.encode(_rect_flatten(self._source_bounds)) + ';')
        if self._extras is not None:
            for key in self._extras._map._iter_keys():
                value = self._extras._value(key)
                kind = _uri_extra_kind(value)
                if kind is not None:
                    parts.append('%s.%s=%s;' % (kind, Uri.encode(key), Uri.encode(_string(value))))
        return ''.join(parts)

    def getAction(self):
        return self._action

    def setAction(self, action):
        self._action = action
        return self

    def getData(self):
        return self._data

    def getDataString(self):
        return self._data.toString() if self._data is not None else None

    def getScheme(self):
        return self._data.getScheme() if self._data is not None else None

    def setData(self, data):
        self._data = data
        self._type = None
        return self

    def setDataAndNormalize(self, data):
        return self.setData(data.normalizeScheme())

    def getType(self):
        return self._type

    def setType(self, kind):
        self._data = None
        self._type = kind
        return self

    def setTypeAndNormalize(self, kind):
        return self.setType(Intent.normalizeMimeType(kind))

    def setDataAndType(self, data, kind):
        self._data = data
        self._type = kind
        return self

    def setDataAndTypeAndNormalize(self, data, kind):
        return self.setDataAndType(data.normalizeScheme(), Intent.normalizeMimeType(kind))

    def resolveType(self, source):
        resolver = source.getContentResolver() if isinstance(source, Context) else source
        if self._type is not None:
            return self._type
        if self._data is not None and self._data.getScheme() == 'content':
            return resolver.getType(self._data)
        return None

    def resolveTypeIfNeeded(self, resolver):
        if self._component is not None:
            return self._type
        return self.resolveType(resolver)

    def getIdentifier(self):
        return self._identifier

    def setIdentifier(self, identifier):
        self._identifier = identifier
        return self

    def hasCategory(self, category):
        return category in self._categories

    def getCategories(self):
        return self._categories if len(self._categories) else None

    def addCategory(self, category):
        if category is None:
            raise _exc('java.lang.NullPointerException', "Attempt to invoke virtual method 'java.lang.String java.lang.String.intern()' on a null object reference")
        self._categories.add(category)
        return self

    def removeCategory(self, category):
        self._categories.discard(category)

    def getSelector(self):
        return self._selector

    def setSelector(self, selector):
        if selector is self:
            raise _exc('java.lang.IllegalArgumentException', 'Intent being set as a selector of itself')
        if selector is not None and self._package is not None:
            raise _exc('java.lang.IllegalArgumentException', "Can't set selector when package name is already set")
        self._selector = selector

    def getClipData(self):
        return self._clip_data

    def setClipData(self, clip):
        self._clip_data = clip

    def getSourceBounds(self):
        return self._source_bounds

    def setSourceBounds(self, bounds):
        self._source_bounds = jvm.python_class('android.graphics.Rect')(bounds) if bounds is not None else None

    def getFlags(self):
        return self._flags

    def setFlags(self, flags):
        self._flags = jcollections._int32(int(flags))
        return self

    def addFlags(self, flags):
        self._flags = jcollections._int32(self._flags | int(flags))
        return self

    def removeFlags(self, flags):
        self._flags = jcollections._int32(self._flags & ~int(flags))

    def getPackage(self):
        return self._package

    def setPackage(self, package):
        if package is not None and self._selector is not None:
            raise _exc('java.lang.IllegalArgumentException', "Can't set package name when selector is already set")
        self._package = package
        return self

    def getComponent(self):
        return self._component

    def setComponent(self, component):
        self._component = component
        return self

    def setClassName(self, package, name):
        self._component = ComponentName(package, name)
        return self

    def setClass(self, context, clazz):
        self._component = ComponentName(context, clazz)
        return self

    def resolveActivity(self, manager):
        if self._component is not None:
            return self._component
        return manager.resolveActivity(self, PackageManager.MATCH_DEFAULT_ONLY)

    def hasExtra(self, name):
        return self._extras is not None and self._extras.containsKey(name)

    def hasFileDescriptors(self):
        return self._extras is not None and self._extras.hasFileDescriptors()

    def setExtrasClassLoader(self, loader):
        if self._extras is not None:
            self._extras.setClassLoader(loader)

    def putExtra(self, name, value):
        bundle = self._bundle()
        value = _extra_value(value)
        if not isinstance(value, Bundle) and (_dex().is_instance(value, Parcelable.__javaclass__) or _dex().is_instance(value, jvm.array_type(Parcelable.__javaclass__).__javaclass__)):
            bundle._put_tracking(name, value)
        else:
            bundle._put(name, value)
        return self

    def putIntegerArrayListExtra(self, name, value):
        self._bundle().putIntegerArrayList(name, value)
        return self

    def putStringArrayListExtra(self, name, value):
        self._bundle().putStringArrayList(name, value)
        return self

    def putCharSequenceArrayListExtra(self, name, value):
        self._bundle().putCharSequenceArrayList(name, value)
        return self

    def putParcelableArrayListExtra(self, name, value):
        self._bundle().putParcelableArrayList(name, value)
        return self

    def putExtras(self, source):
        if isinstance(source, Intent):
            if source._extras is not None:
                if self._extras is None:
                    self._extras = Bundle(source._extras)
                else:
                    self._extras.putAll(source._extras)
            return self
        self._bundle().putAll(source)
        return self

    def replaceExtras(self, source):
        if isinstance(source, Intent):
            source = source._extras
        self._extras = Bundle(source) if source is not None else None
        return self

    def removeExtra(self, name):
        if self._extras is not None:
            self._extras.remove(name)
            if self._extras.size() == 0:
                self._extras = None

    def getExtras(self):
        return Bundle(self._extras) if self._extras is not None else None

    def getBooleanExtra(self, name, default):
        return default if self._extras is None else self._extras.getBoolean(name, default)

    def getByteExtra(self, name, default):
        return default if self._extras is None else self._extras.getByte(name, default)

    def getShortExtra(self, name, default):
        return default if self._extras is None else self._extras.getShort(name, default)

    def getCharExtra(self, name, default):
        return default if self._extras is None else self._extras.getChar(name, default)

    def getIntExtra(self, name, default):
        return default if self._extras is None else self._extras.getInt(name, default)

    def getLongExtra(self, name, default):
        return default if self._extras is None else self._extras.getLong(name, default)

    def getFloatExtra(self, name, default):
        return default if self._extras is None else self._extras.getFloat(name, default)

    def getDoubleExtra(self, name, default):
        return default if self._extras is None else self._extras.getDouble(name, default)

    def getStringExtra(self, name):
        return None if self._extras is None else self._extras.getString(name)

    def getCharSequenceExtra(self, name):
        return None if self._extras is None else self._extras.getCharSequence(name)

    def getParcelableExtra(self, name, *clazz):
        return None if self._extras is None else self._extras.getParcelable(name, *clazz)

    def getParcelableArrayExtra(self, name, *clazz):
        return None if self._extras is None else self._extras.getParcelableArray(name, *clazz)

    def getParcelableArrayListExtra(self, name, *clazz):
        return None if self._extras is None else self._extras.getParcelableArrayList(name, *clazz)

    def getSerializableExtra(self, name, *clazz):
        return None if self._extras is None else self._extras.getSerializable(name, *clazz)

    def getIntegerArrayListExtra(self, name):
        return None if self._extras is None else self._extras.getIntegerArrayList(name)

    def getStringArrayListExtra(self, name):
        return None if self._extras is None else self._extras.getStringArrayList(name)

    def getCharSequenceArrayListExtra(self, name):
        return None if self._extras is None else self._extras.getCharSequenceArrayList(name)

    def getBooleanArrayExtra(self, name):
        return None if self._extras is None else self._extras.getBooleanArray(name)

    def getByteArrayExtra(self, name):
        return None if self._extras is None else self._extras.getByteArray(name)

    def getShortArrayExtra(self, name):
        return None if self._extras is None else self._extras.getShortArray(name)

    def getCharArrayExtra(self, name):
        return None if self._extras is None else self._extras.getCharArray(name)

    def getIntArrayExtra(self, name):
        return None if self._extras is None else self._extras.getIntArray(name)

    def getLongArrayExtra(self, name):
        return None if self._extras is None else self._extras.getLongArray(name)

    def getFloatArrayExtra(self, name):
        return None if self._extras is None else self._extras.getFloatArray(name)

    def getDoubleArrayExtra(self, name):
        return None if self._extras is None else self._extras.getDoubleArray(name)

    def getStringArrayExtra(self, name):
        return None if self._extras is None else self._extras.getStringArray(name)

    def getCharSequenceArrayExtra(self, name):
        return None if self._extras is None else self._extras.getCharSequenceArray(name)

    def getBundleExtra(self, name):
        return None if self._extras is None else self._extras.getBundle(name)

    def filterEquals(self, other):
        if other is None:
            return False
        if not (jcollections.jequals(self._action, other._action) and jcollections.jequals(self._data, other._data)
                and jcollections.jequals(self._type, other._type) and jcollections.jequals(self._identifier, other._identifier)):
            return False
        if not (self._package_equivalent() and other._package_equivalent()) and not jcollections.jequals(self._package, other._package):
            return False
        if not jcollections.jequals(self._component, other._component):
            return False
        return self._categories.equals(other._categories)

    def _package_equivalent(self):
        return self._component is not None and (self._package is None or self._package == self._component.getPackageName())

    def filterHashCode(self):
        code = 0
        for value in (self._action, self._data, self._type, self._identifier, self._package, self._component):
            if value is not None:
                code += jcollections.jhash(value)
        if len(self._categories):
            code += self._categories.hashCode()
        return jcollections._int32(code)

    def fillIn(self, other, flags):
        flags = int(flags)
        changes = 0
        if other._action is not None and (self._action is None or flags & Intent.FILL_IN_ACTION):
            self._action = other._action
            changes |= Intent.FILL_IN_ACTION
        if (other._data is not None or other._type is not None) and ((self._data is None and self._type is None) or flags & Intent.FILL_IN_DATA):
            self._data = other._data
            self._type = other._type
            changes |= Intent.FILL_IN_DATA
        if other._identifier is not None and (self._identifier is None or flags & Intent.FILL_IN_IDENTIFIER):
            self._identifier = other._identifier
            changes |= Intent.FILL_IN_IDENTIFIER
        if len(other._categories) and (not len(self._categories) or flags & Intent.FILL_IN_CATEGORIES):
            self._categories = _ArraySet(other._categories)
            changes |= Intent.FILL_IN_CATEGORIES
        if other._package is not None and (self._package is None or flags & Intent.FILL_IN_PACKAGE) and self._selector is None:
            self._package = other._package
            changes |= Intent.FILL_IN_PACKAGE
        if other._selector is not None and flags & Intent.FILL_IN_SELECTOR and self._package is None:
            self._selector = Intent(other._selector)
            self._package = None
            changes |= Intent.FILL_IN_SELECTOR
        if other._clip_data is not None and (self._clip_data is None or flags & Intent.FILL_IN_CLIP_DATA):
            self._clip_data = other._clip_data
            changes |= Intent.FILL_IN_CLIP_DATA
        if other._component is not None and flags & Intent.FILL_IN_COMPONENT:
            self._component = other._component
            changes |= Intent.FILL_IN_COMPONENT
        self._flags = jcollections._int32(self._flags | other._flags)
        if other._source_bounds is not None and (self._source_bounds is None or flags & Intent.FILL_IN_SOURCE_BOUNDS):
            self._source_bounds = jvm.python_class('android.graphics.Rect')(other._source_bounds)
            changes |= Intent.FILL_IN_SOURCE_BOUNDS
        if self._extras is None:
            if other._extras is not None:
                self._extras = Bundle(other._extras)
        elif other._extras is not None:
            merged = Bundle(other._extras)
            merged.putAll(self._extras)
            self._extras = merged
        return changes

    def describeContents(self):
        return self._extras.describeContents() if self._extras is not None else 0

    def writeToParcel(self, out, flags):
        from onegram.emulation.android_net import Uri
        out.writeString8(self._action)
        Uri.writeToParcel(out, self._data)
        out.writeString8(self._type)
        out.writeString8(self._identifier)
        out.writeInt(self._flags)
        out.writeString8(self._package)
        ComponentName.writeToParcel(self._component, out)
        if self._source_bounds is not None:
            out.writeInt(1)
            self._source_bounds.writeToParcel(out, flags)
        else:
            out.writeInt(0)
        out.writeInt(len(self._categories))
        for category in self._categories:
            out.writeString8(category)
        for nested in (self._selector, self._clip_data):
            if nested is not None:
                out.writeInt(1)
                nested.writeToParcel(out, flags)
            else:
                out.writeInt(0)
        out.writeInt(self._content_user_hint)
        out.writeBundle(self._extras)
        if self._original_intent is not None:
            out.writeInt(1)
            self._original_intent.writeToParcel(out, flags)
        else:
            out.writeInt(0)

    def readFromParcel(self, source):
        from onegram.emulation.android_net import Uri
        self.setAction(source.readString8())
        self._data = Uri.CREATOR.createFromParcel(source)
        self._type = source.readString8()
        self._identifier = source.readString8()
        self._flags = source.readInt()
        self._package = source.readString8()
        self._component = ComponentName.readFromParcel(source)
        if source.readInt() != 0:
            self._source_bounds = jvm.python_class('android.graphics.Rect').CREATOR.createFromParcel(source)
        count = source.readInt()
        self._categories = _ArraySet()
        for _index in range(max(count, 0)):
            self._categories.add(source.readString8())
        if source.readInt() != 0:
            self._selector = Intent(source)
        if source.readInt() != 0:
            self._clip_data = jvm.python_class('android.content.ClipData')(source)
        self._content_user_hint = source.readInt()
        self._extras = source.readBundle()
        if source.readInt() != 0:
            self._original_intent = Intent(source)

    def _short_string(self, secure, component, extras, clip):
        parts = []
        if self._action is not None:
            parts.append('act=' + self._action)
        if len(self._categories):
            parts.append('cat=[' + ','.join(self._categories) + ']')
        if self._data is not None:
            parts.append('dat=' + (self._data.toSafeString() if secure else self._data.toString()))
        if self._type is not None:
            parts.append('typ=' + self._type)
        if self._identifier is not None:
            parts.append('id=' + self._identifier)
        if self._flags != 0:
            parts.append('flg=0x%x' % (self._flags & 0xffffffff))
        if self._package is not None:
            parts.append('pkg=' + self._package)
        if component and self._component is not None:
            parts.append('cmp=' + self._component.flattenToShortString())
        if self._source_bounds is not None:
            parts.append('bnds=' + _rect_short(self._source_bounds))
        if self._clip_data is not None:
            parts.append('clip={' + _clip_string(self._clip_data, not clip or secure) + '}')
        if extras and self._extras is not None:
            parts.append('(has extras)')
        text = ' '.join(parts)
        if self._selector is not None:
            text += ' sel={' + self._selector._short_string(secure, component, extras, clip) + '}'
        return text

    def toString(self):
        return 'Intent { ' + self._short_string(True, True, True, False) + ' }'


class _IntentUriParser(object):
    def __init__(self, uri, flags):
        self.uri = uri
        self.flags = flags
        self.position = 0

    def parse(self):
        Uri = _uri()
        uri = self.uri
        flags = self.flags
        android_app = uri.startswith('android-app:')
        if flags & (Intent.URI_INTENT_SCHEME | Intent.URI_ANDROID_APP_SCHEME) and not uri.startswith('intent:') and not android_app:
            intent = Intent(Intent.ACTION_VIEW)
            try:
                intent.setData(Uri.parse(uri))
            except jvm.python_class('java.lang.IllegalArgumentException') as error:
                raise _uri_syntax(uri, error.getMessage()) from None
            return intent
        position = uri.rfind('#')
        self.position = position
        if position == -1:
            if not android_app:
                return Intent(Intent.ACTION_VIEW, Uri.parse(uri))
        elif not uri.startswith('#Intent;', position):
            if not android_app:
                return _parse_old_uri(uri, flags)
            position = -1
        intent = Intent(Intent.ACTION_VIEW)
        base = intent
        explicit_action = False
        in_selector = False
        scheme = None
        if position >= 0:
            data = uri[:position]
            position += 8
        else:
            data = uri
        while position >= 0 and not uri.startswith('end', position):
            self.position = position
            equals = uri.find('=', position)
            if equals < 0:
                equals = position - 1
            semicolon = uri.find(';', position)
            if semicolon < 0:
                raise _uri_syntax(uri, 'uri end not found')
            value = Uri.decode(_substring(uri, equals + 1, semicolon)) if equals < semicolon else ''
            if uri.startswith('action=', position):
                intent.setAction(value)
                if not in_selector:
                    explicit_action = True
            elif uri.startswith('category=', position):
                intent.addCategory(value)
            elif uri.startswith('type=', position):
                intent._type = value
            elif uri.startswith('identifier=', position):
                intent._identifier = value
            elif uri.startswith('launchFlags=', position):
                intent._flags = java_lang_core.Integer.decode(value).intValue()
                if not flags & Intent.URI_ALLOW_UNSAFE:
                    intent._flags &= ~Intent._IMMUTABLE_FLAGS
            elif uri.startswith('package=', position):
                intent._package = value
            elif uri.startswith('component=', position):
                intent._component = ComponentName.unflattenFromString(value)
            elif uri.startswith('scheme=', position):
                if in_selector:
                    intent._data = Uri.parse(value + ':')
                else:
                    scheme = value
            elif uri.startswith('sourceBounds=', position):
                intent._source_bounds = _rect_unflatten(value)
            elif semicolon == position + 3 and uri.startswith('SEL', position):
                intent = Intent()
                in_selector = True
            else:
                key = Uri.decode(_substring(uri, position + 2, equals))
                _put_uri_extra(intent._bundle(), uri, position, key, value)
            position = semicolon + 1
        if in_selector:
            if base._package is None:
                base.setSelector(intent)
            intent = base
        if data is not None:
            if data.startswith('intent:'):
                data = data[7:]
                if scheme is not None:
                    data = scheme + ':' + data
            elif data.startswith('android-app:'):
                data = _android_app_data(intent, data, explicit_action)
            if data:
                try:
                    intent._data = Uri.parse(data)
                except jvm.python_class('java.lang.IllegalArgumentException') as error:
                    raise _uri_syntax(uri, error.getMessage()) from None
        return intent

def _put_uri_extra(bundle, uri, position, key, value):
    core = java_lang_core
    if uri.startswith('S.', position):
        bundle.putString(key, value)
    elif uri.startswith('B.', position):
        bundle.putBoolean(key, core.Boolean.parseBoolean(value))
    elif uri.startswith('b.', position):
        bundle.putByte(key, core.Byte.parseByte(value))
    elif uri.startswith('c.', position):
        bundle.putChar(key, _char_at(value, 0))
    elif uri.startswith('d.', position):
        bundle.putDouble(key, core.Double.parseDouble(value))
    elif uri.startswith('f.', position):
        bundle.putFloat(key, core.Float.parseFloat(value))
    elif uri.startswith('i.', position):
        bundle.putInt(key, core.Integer.parseInt(value))
    elif uri.startswith('l.', position):
        bundle.putLong(key, core.Long.parseLong(value))
    elif uri.startswith('s.', position):
        bundle.putShort(key, core.Short.parseShort(value))
    else:
        raise _uri_syntax(uri, 'unknown EXTRA type', position)

def _android_app_data(intent, data, explicit_action):
    if _char_at(data, 12) != '/' or _char_at(data, 13) != '/':
        return ''
    end = data.find('/', 14)
    if end < 0:
        intent._package = data[14:]
        if not explicit_action:
            intent.setAction(Intent.ACTION_MAIN)
        return ''
    authority = None
    scheme = None
    intent._package = data[14:end]
    if end + 1 < len(data):
        following = data.find('/', end + 1)
        if following >= 0:
            scheme = data[end + 1:following]
            end = following
            following = data.find('/', end + 1)
            if following >= 0:
                authority = data[end + 1:following]
                end = following
        else:
            scheme = data[end + 1:]
    if scheme is None:
        if not explicit_action:
            intent.setAction(Intent.ACTION_MAIN)
        return ''
    if authority is None:
        return scheme + ':'
    return scheme + '://' + authority + data[end:]

def _parse_old_uri(uri, flags):
    Uri = _uri()
    core = java_lang_core
    position = uri.rfind('#')
    if position < 0:
        return Intent(Intent.ACTION_VIEW, Uri.parse(uri))
    fragment_start = position
    fragment = False
    action = None
    position += 1
    if uri.startswith('action(', position):
        fragment = True
        position += 7
        close = _index_of(uri, ')', position)
        action = _substring(uri, position, close)
        position = close + 1
    intent = Intent(action)
    if uri.startswith('categories(', position):
        fragment = True
        position += 11
        close = _index_of(uri, ')', position)
        while position < close:
            separator = _index_of(uri, '!', position)
            if separator < 0 or separator > close:
                separator = close
            if position < separator:
                intent.addCategory(_substring(uri, position, separator))
            position = separator + 1
        position = close + 1
    if uri.startswith('type(', position):
        fragment = True
        position += 5
        close = _index_of(uri, ')', position)
        intent._type = _substring(uri, position, close)
        position = close + 1
    if uri.startswith('launchFlags(', position):
        fragment = True
        position += 12
        close = _index_of(uri, ')', position)
        intent._flags = core.Integer.decode(_substring(uri, position, close)).intValue()
        if not flags & Intent.URI_ALLOW_UNSAFE:
            intent._flags &= ~Intent._IMMUTABLE_FLAGS
        position = close + 1
    if uri.startswith('component(', position):
        fragment = True
        position += 10
        close = _index_of(uri, ')', position)
        separator = _index_of(uri, '!', position)
        if 0 <= separator < close:
            intent._component = ComponentName(_substring(uri, position, separator), _substring(uri, separator + 1, close))
        position = close + 1
    if uri.startswith('extras(', position):
        fragment = True
        position += 7
        close = _index_of(uri, ')', position)
        if close == -1:
            raise _uri_syntax(uri, "EXTRA missing trailing ')'", position)
        while position < close:
            equals = _index_of(uri, '=', position)
            if equals <= position + 1 or position >= close:
                raise _uri_syntax(uri, "EXTRA missing '='", position)
            kind = _char_at(uri, position)
            position += 1
            key = _substring(uri, position, equals)
            position = equals + 1
            end = _index_of(uri, '!', position)
            if end == -1 or end >= close:
                end = close
            if position >= end:
                raise _uri_syntax(uri, "EXTRA missing '!'", position)
            value = _substring(uri, position, end)
            position = end
            bundle = intent._bundle()
            try:
                if kind == 'S':
                    bundle.putString(key, Uri.decode(value))
                elif kind == 'B':
                    bundle.putBoolean(key, core.Boolean.parseBoolean(value))
                elif kind == 'b':
                    bundle.putByte(key, core.Byte.parseByte(value))
                elif kind == 'c':
                    bundle.putChar(key, _char_at(Uri.decode(value), 0))
                elif kind == 'd':
                    bundle.putDouble(key, core.Double.parseDouble(value))
                elif kind == 'f':
                    bundle.putFloat(key, core.Float.parseFloat(value))
                elif kind == 'i':
                    bundle.putInt(key, core.Integer.parseInt(value))
                elif kind == 'l':
                    bundle.putLong(key, core.Long.parseLong(value))
                elif kind == 's':
                    bundle.putShort(key, core.Short.parseShort(value))
                else:
                    raise _uri_syntax(uri, 'EXTRA has unknown type', position)
            except jvm.python_class('java.lang.NumberFormatException'):
                raise _uri_syntax(uri, "EXTRA value can't be parsed", position) from None
            character = _char_at(uri, position)
            if character == ')':
                break
            if character != '!':
                raise _uri_syntax(uri, "EXTRA missing '!'", position)
            position += 1
    intent._data = Uri.parse(uri[:fragment_start] if fragment else uri)
    if intent._action is None:
        intent._action = Intent.ACTION_VIEW
    return intent


def _uri_syntax(uri, reason, index=-1):
    return jvm.python_class('java.net.URISyntaxException')(uri, reason, index)


_URI_EXTRA_KINDS = {'java.lang.Boolean': 'B', 'java.lang.Byte': 'b', 'java.lang.Character': 'c', 'java.lang.Double': 'd',
                    'java.lang.Float': 'f', 'java.lang.Integer': 'i', 'java.lang.Long': 'l', 'java.lang.Short': 's'}


def _uri_extra_kind(value):
    if value is None:
        return None
    if isinstance(value, str):
        return 'S'
    return _URI_EXTRA_KINDS.get(_dex().class_of(value).getName())


def _extra_value(value):
    core = java_lang_core
    kind = type(value)
    if kind is int:
        return core.Integer(value) if -0x80000000 <= value <= 0x7fffffff else core.Long(value)
    if kind is core.Float32:
        return core.Float(value)
    if kind is float:
        return core.Double(value)
    if kind in (list, tuple):
        return jcollections.ArrayList(value)
    return value


class _IntentCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        return Intent(source)

    def newArray(self, size):
        return jvm.array_type(Intent)(int(size))


Intent.CREATOR = jvm.register(_IntentCreator, 'android.content.Intent$1')()


@java_class('android.content.IntentSender')
class IntentSender(Parcelable):
    @java_class('android.content.IntentSender$SendIntentException')
    class SendIntentException(AndroidException):
        java_name = 'android.content.IntentSender$SendIntentException'

    @java_interface('android.content.IntentSender$OnFinished')
    class OnFinished(JavaObject):
        def onSendFinished(self, sender, intent, result_code, result_data, result_extras):
            raise _exc('java.lang.AbstractMethodError', 'onSendFinished')

    def __init__(self, target):
        self._target = target

    def sendIntent(self, context, code, intent, *arguments):
        executor = None
        if len(arguments) == 4 and (isinstance(arguments[0], str) or (arguments[3] is not None and not isinstance(arguments[3], Bundle))):
            permission, options, executor, finished = arguments
            handler = None
        elif 2 <= len(arguments) <= 4:
            finished, handler = arguments[0], arguments[1]
            permission = arguments[2] if len(arguments) > 2 else None
            options = arguments[3] if len(arguments) > 3 else None
        else:
            raise TypeError('No overload of android.content.IntentSender.sendIntent matches %d argument(s)' % (len(arguments) + 3))
        relay = None if finished is None else _SendFinished(self, finished, executor)
        try:
            self._target.send(context, code, intent, relay, handler, permission, options)
        except AndroidException as error:
            canceled = jvm.find_class('android.app.PendingIntent$CanceledException')
            if canceled is None or not canceled.isInstance(error):
                raise
            raise IntentSender.SendIntentException() from None

    def getTargetPackage(self):
        return self._target.getCreatorPackage()

    def getCreatorPackage(self):
        return self._target.getCreatorPackage()

    def getCreatorUid(self):
        return self._target.getCreatorUid()

    def getCreatorUserHandle(self):
        return self._target.getCreatorUserHandle()

    def equals(self, other):
        return isinstance(other, IntentSender) and jcollections.jequals(self._target, other._target)

    def hashCode(self):
        return jcollections.jhash(self._target)

    def toString(self):
        return 'IntentSender{%x: %s}' % (id(self) & 0x7fffffff, jcollections.jstr(self._target))

    def describeContents(self):
        return 0


class _SendFinished(JavaObject):
    def __init__(self, sender, finished, executor):
        self._sender = sender
        self._finished = finished
        self._executor = executor

    def onSendFinished(self, pending, intent, result_code, result_data, result_extras):
        def deliver():
            self._finished.onSendFinished(self._sender, intent, result_code, result_data, result_extras)
        if self._executor is not None:
            self._executor.execute(deliver)
        else:
            deliver()


@java_interface('android.content.ComponentCallbacks')
class ComponentCallbacks(JavaObject):
    def onConfigurationChanged(self, configuration):
        raise _exc('java.lang.AbstractMethodError', 'onConfigurationChanged')

    def onLowMemory(self):
        raise _exc('java.lang.AbstractMethodError', 'onLowMemory')


@java_interface('android.content.ComponentCallbacks2')
class ComponentCallbacks2(ComponentCallbacks):
    TRIM_MEMORY_COMPLETE = 80
    TRIM_MEMORY_MODERATE = 60
    TRIM_MEMORY_BACKGROUND = 40
    TRIM_MEMORY_UI_HIDDEN = 20
    TRIM_MEMORY_RUNNING_CRITICAL = 15
    TRIM_MEMORY_RUNNING_LOW = 10
    TRIM_MEMORY_RUNNING_MODERATE = 5

    def onTrimMemory(self, level):
        raise _exc('java.lang.AbstractMethodError', 'onTrimMemory')


def _is_application_launcher(intent):
    from onegram import runtime
    component = intent.getComponent()
    return (intent.getAction() in (None, Intent.ACTION_MAIN) and component is not None and component.getClassName() in ('Telegram', 'org.telegram.ui.LaunchActivity') and
            component.getPackageName() in (runtime.config().get('bundle_identifier') or 'org.onegram', 'org.telegram.messenger', 'com.exteragram.messenger'))


def _can_handle(intent):
    if _is_application_launcher(intent):
        return True
    action = intent.getAction()
    if action == Intent.ACTION_CHOOSER:
        target = intent._extra(Intent.EXTRA_INTENT)
        return isinstance(target, Intent) and _can_handle(target)
    if action in (Intent.ACTION_VIEW, Intent.ACTION_DIAL, Intent.ACTION_CALL, Intent.ACTION_SENDTO):
        return intent.getData() is not None
    if action in (Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE):
        return True
    return False


def start_activity(intent, source=None):
    from onegram.native import intents_bridge
    if not intents_bridge.dispatch_before(intent):
        return
    if _is_application_launcher(intent):
        from onegram import host, objc
        if host.DARWIN:
            def activate():
                application = objc.ObjCClass('UIApplication').send('sharedApplication')
                window = application.send('keyWindow')
                if window is not None:
                    window.send('makeKeyAndVisible')
            objc.run_on_main_sync(activate)
        intents_bridge.dispatch_after(intent)
        return
    action = intent.getAction()
    if action == Intent.ACTION_CHOOSER:
        target = intent._extra(Intent.EXTRA_INTENT)
        if not isinstance(target, Intent):
            raise ActivityNotFoundException('No Activity found to handle %s' % intent.toString())
        start_activity(target, source)
        return
    if action in (Intent.ACTION_VIEW, Intent.ACTION_DIAL, Intent.ACTION_CALL, Intent.ACTION_SENDTO) and intent.getData() is not None:
        uri = intent.getData()
        text = uri.toString()
        scheme = (uri.getScheme() or '').lower()
        if scheme == 'file' or (scheme == '' and text.startswith('/')):
            from onegram.emulation import telegram_core
            telegram_core.open_document(uri.getPath())
        else:
            with intents_bridge.opening(text):
                opened = open_url(text)
            if not opened:
                raise ActivityNotFoundException('No Activity found to handle %s' % intent.toString())
        intents_bridge.dispatch_after(intent)
        return
    if action in (Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE):
        from onegram.emulation import telegram_core
        text = intent._extra(Intent.EXTRA_TEXT)
        streams = intent._extra(Intent.EXTRA_STREAM)
        if streams is not None and not isinstance(streams, (list, tuple)):
            streams = [streams]
        paths = []
        for stream in streams or ():
            path = stream if isinstance(stream, str) else stream.getPath()
            if path:
                paths.append(path)
        telegram_core.share(None if text is None else jcollections.jstr(text), paths)
        intents_bridge.dispatch_after(intent)
        return
    raise ActivityNotFoundException('No Activity found to handle %s' % intent.toString())


@java_class('android.content.IntentFilter')
class IntentFilter(JavaObject):
    def __init__(self, action=None, kind=None):
        self._actions = [action] if action else []
        self._types = [kind] if kind else []
        self._categories = []
        self._schemes = []

    def addAction(self, action):
        self._actions.append(action)

    def addCategory(self, category):
        self._categories.append(category)

    def addDataScheme(self, scheme):
        self._schemes.append(scheme)

    def hasAction(self, action):
        return action in self._actions

    def countActions(self):
        return len(self._actions)

    def getAction(self, index):
        return self._actions[index]


@java_class('android.content.BroadcastReceiver')
class BroadcastReceiver(JavaObject):
    def onReceive(self, context, intent):
        pass


_receivers_lock = threading.Lock()
_receivers = []


def send_broadcast(context, intent):
    with _receivers_lock:
        receivers = [(receiver, owner) for receiver, intent_filter, owner in _receivers if intent_filter is None or intent_filter.hasAction(intent.getAction())]
    for receiver, owner in receivers:
        try:
            owner.copy().run(receiver.onReceive, context, intent)
        except Exception:
            sink.report_exception('BroadcastReceiver %r' % receiver)


@lifecycle.on_release
def _release_receivers(record):
    with _receivers_lock:
        _receivers[:] = [entry for entry in _receivers if not lifecycle.owned_by(entry[2], record)]


@java_class('android.content.Context')
class Context(JavaObject):
    MODE_PRIVATE = 0
    MODE_APPEND = 0x8000
    CLIPBOARD_SERVICE = 'clipboard'
    VIBRATOR_SERVICE = 'vibrator'
    CONNECTIVITY_SERVICE = 'connectivity'
    INPUT_METHOD_SERVICE = 'input_method'
    WINDOW_SERVICE = 'window'
    LAYOUT_INFLATER_SERVICE = 'layout_inflater'
    AUDIO_SERVICE = 'audio'
    POWER_SERVICE = 'power'
    LOCATION_SERVICE = 'location'
    NOTIFICATION_SERVICE = 'notification'
    ALARM_SERVICE = 'alarm'
    ACTIVITY_SERVICE = 'activity'
    DOWNLOAD_SERVICE = 'download'
    KEYGUARD_SERVICE = 'keyguard'
    TELEPHONY_SERVICE = 'phone'
    RECEIVER_EXPORTED = 2
    RECEIVER_NOT_EXPORTED = 4

    def __init__(self):
        self._resources = Resources()

    def getResources(self):
        return self._resources

    def getTheme(self):
        return self._resources._theme

    def getString(self, identifier, *arguments):
        return self._resources.getString(identifier, *arguments)

    def getText(self, identifier):
        return self._resources.getText(identifier)

    def getColor(self, identifier):
        return self._resources.getColor(identifier)

    def getDrawable(self, identifier):
        return self._resources.getDrawable(identifier)

    def getPackageName(self):
        from onegram import runtime
        return runtime.config().get('bundle_identifier') or 'org.onegram'

    def getOpPackageName(self):
        return self.getPackageName()

    def getApplicationContext(self):
        from onegram.emulation import telegram_core
        return telegram_core.application_context()

    def registerComponentCallbacks(self, callback):
        self.getApplicationContext().registerComponentCallbacks(callback)

    def unregisterComponentCallbacks(self, callback):
        self.getApplicationContext().unregisterComponentCallbacks(callback)

    def getApplicationInfo(self):
        return ApplicationInfo(self.getPackageName())

    def getPackageManager(self):
        return PackageManager()

    def getContentResolver(self):
        from onegram.emulation.android_content_resolver import application_resolver
        return application_resolver(self)

    def getAssets(self):
        return self._resources.getAssets()

    def getMainLooper(self):
        from onegram.emulation.android_os import Looper
        return Looper.getMainLooper()

    def getSystemService(self, name):
        if not isinstance(name, str):
            service_class = jvm.find_class(name)
            if service_class is None:
                return None
            name = {'android.content.ClipboardManager': Context.CLIPBOARD_SERVICE,
                    'android.text.ClipboardManager': Context.CLIPBOARD_SERVICE,
                    'android.os.Vibrator': Context.VIBRATOR_SERVICE,
                    'android.os.PowerManager': Context.POWER_SERVICE,
                    'android.app.ActivityManager': Context.ACTIVITY_SERVICE,
                    'android.location.LocationManager': Context.LOCATION_SERVICE,
                    'android.app.NotificationManager': Context.NOTIFICATION_SERVICE}.get(service_class.getName())
        if name == Context.NOTIFICATION_SERVICE:
            from onegram.emulation.android_notifications import manager_for_context
            return manager_for_context(self)
        if name == Context.CLIPBOARD_SERVICE:
            return _clipboard
        if name == Context.VIBRATOR_SERVICE:
            from onegram.emulation.android_os import Vibrator
            return Vibrator()
        if name == Context.POWER_SERVICE:
            from onegram.emulation.android_os import PowerManager
            return PowerManager()
        if name == Context.ACTIVITY_SERVICE:
            from onegram.emulation.android_app import ActivityManager
            return ActivityManager()
        if name == Context.CONNECTIVITY_SERVICE:
            from onegram.emulation.android_net import ConnectivityManager
            return ConnectivityManager()
        if name == Context.INPUT_METHOD_SERVICE:
            from onegram.emulation.android_view_extra import InputMethodManager
            return InputMethodManager()
        if name == Context.WINDOW_SERVICE:
            from onegram.emulation.android_view_extra import WindowManager
            return WindowManager()
        if name == Context.LOCATION_SERVICE:
            from onegram.emulation.android_location import LocationManager
            return LocationManager()
        if name == Context.LAYOUT_INFLATER_SERVICE:
            from onegram.emulation.android_view_extra import LayoutInflater
            return LayoutInflater(self)
        return None

    def _directory(self, key, child=None):
        from onegram import paths
        from onegram.emulation.java_io import File
        path = paths.get(key)
        if child:
            path = os.path.join(path, str(child))
            os.makedirs(path, exist_ok=True)
        return File(path)

    def getFilesDir(self):
        return self._directory('files')

    def getCacheDir(self):
        return self._directory('cache')

    def getExternalCacheDir(self):
        return self._directory('cache')

    def getExternalFilesDir(self, kind=None):
        return self._directory('files', kind)

    def getExternalFilesDirs(self, kind=None):
        return [self.getExternalFilesDir(kind)]

    def getDataDir(self):
        return self._directory('data')

    def getDir(self, name, mode):
        return self._directory('data', 'app_' + str(name))

    def getDatabasePath(self, name):
        from onegram.emulation.java_io import File
        name = str(name)
        if os.path.isabs(name):
            directory = os.path.dirname(name)
            os.makedirs(directory, exist_ok=True)
            return File(name)
        if os.sep in name:
            raise jcollections._exc('java.lang.IllegalArgumentException', 'File %s contains a path separator' % name)
        return File(self._directory('data', 'databases'), name)

    def openOrCreateDatabase(self, name, mode, factory, *handler):
        from onegram.emulation import android_database
        return android_database.open_context_database(self, name, mode, factory)

    def deleteDatabase(self, name):
        from onegram.emulation import android_database
        return android_database.SQLiteDatabase.deleteDatabase(self.getDatabasePath(name))

    def databaseList(self):
        directory = self._directory('data', 'databases').getPath()
        return jvm.array_type('java.lang.String')(sorted(os.listdir(directory)) if os.path.isdir(directory) else [])

    def getFileStreamPath(self, name):
        from onegram.emulation.java_io import File
        return File(self.getFilesDir(), str(name))

    def openFileInput(self, name):
        from onegram.emulation.java_io import FileInputStream
        return FileInputStream(self.getFileStreamPath(name))

    def openFileOutput(self, name, mode):
        from onegram.emulation.java_io import FileOutputStream
        return FileOutputStream(self.getFileStreamPath(name), bool(int(mode) & Context.MODE_APPEND))

    def deleteFile(self, name):
        return self.getFileStreamPath(name).delete()

    def fileList(self):
        return self.getFilesDir().list() or []

    def getSharedPreferences(self, name, mode=0):
        return _Preferences.named(name)

    def startActivity(self, intent, options=None):
        start_activity(intent, self)

    def startActivities(self, intents, options=None):
        for intent in intents:
            start_activity(intent, self)

    def sendBroadcast(self, intent, permission=None):
        send_broadcast(self, intent)

    def registerReceiver(self, receiver, intent_filter, *arguments):
        with _receivers_lock:
            _receivers.append((receiver, intent_filter, scope.capture()))
        return None

    def unregisterReceiver(self, receiver):
        with _receivers_lock:
            _receivers[:] = [entry for entry in _receivers if entry[0] is not receiver]

    def checkSelfPermission(self, permission):
        from onegram.emulation import android_permissions
        return android_permissions.check(permission)

    def checkCallingOrSelfPermission(self, permission):
        return self.checkSelfPermission(permission)

    def checkPermission(self, permission, pid, uid):
        return self.checkSelfPermission(permission)

    def obtainStyledAttributes(self, *arguments):
        return TypedArray()

    def createConfigurationContext(self, configuration):
        return self

    def getClassLoader(self):
        from onegram.emulation.java_lang import application_class_loader
        return application_class_loader()

    def getMainExecutor(self):
        from onegram.emulation.java_util_concurrent import MainExecutor
        return MainExecutor()


@java_class('android.content.res.TypedArray')
class TypedArray(JavaObject):
    def getColor(self, index, default):
        return default

    def getDimensionPixelSize(self, index, default):
        return default

    def getDrawable(self, index):
        return None

    def getResourceId(self, index, default):
        return default

    def getBoolean(self, index, default):
        return default

    def recycle(self):
        pass


@java_class('android.content.ContextWrapper')
class ContextWrapper(Context):
    def __init__(self, base=None):
        Context.__init__(self)
        self._base = base

    def getBaseContext(self):
        return self._base


@java_class('android.view.ContextThemeWrapper')
class ContextThemeWrapper(ContextWrapper):
    def __init__(self, base=None, theme=0):
        ContextWrapper.__init__(self, base)
        self._theme_resource = theme


@java_class('android.content.pm.ApplicationInfo')
class ApplicationInfo(JavaObject):
    FLAG_DEBUGGABLE = 2

    def __init__(self, package='org.onegram'):
        from onegram import paths
        from onegram.emulation.android_resources import identifier
        self.packageName = package
        self.icon = identifier('ic_launcher', 'drawable')
        self.flags = 0
        self.dataDir = paths.get('data') if paths.has('data') else ''
        self.sourceDir = ''
        self.targetSdkVersion = 35
        self.minSdkVersion = 21
        self.uid = 501
        self.nativeLibraryDir = ''


@java_class('android.content.pm.PackageInfo')
class PackageInfo(JavaObject):
    def __init__(self, package):
        from onegram import versions
        self.packageName = package
        self.versionName = versions.APP_VERSION
        self.versionCode = versions.APP_VERSION_CODE
        self.firstInstallTime = 0
        self.lastUpdateTime = 0
        self.applicationInfo = ApplicationInfo(package)

    def getLongVersionCode(self):
        return self.versionCode


@java_class('android.content.pm.PackageManager')
class PackageManager(JavaObject):
    PERMISSION_GRANTED = 0
    PERMISSION_DENIED = -1
    GET_META_DATA = 128
    MATCH_DEFAULT_ONLY = 0x10000

    @java_class('android.content.pm.PackageManager$NameNotFoundException')
    class NameNotFoundException(AndroidException):
        java_name = 'android.content.pm.PackageManager$NameNotFoundException'

    def getPackageInfo(self, package, flags=0):
        from onegram import runtime
        own = runtime.config().get('bundle_identifier') or 'org.onegram'
        if str(package) not in (own, 'org.telegram.messenger', 'com.exteragram.messenger'):
            raise PackageManager.NameNotFoundException(str(package))
        return PackageInfo(str(package))

    def getApplicationInfo(self, package, flags=0):
        return self.getPackageInfo(package).applicationInfo

    def hasSystemFeature(self, name, *arguments):
        return name in ('android.hardware.touchscreen', 'android.hardware.camera', 'android.hardware.wifi')

    def queryIntentActivities(self, intent, flags=0):
        from onegram.jcollections import ArrayList
        return ArrayList()

    def resolveActivity(self, intent, flags=0):
        return ComponentName('org.onegram', 'Telegram') if _can_handle(intent) else None

    def checkPermission(self, permission, package):
        from onegram.emulation import android_permissions
        return android_permissions.check(permission)

    def getLaunchIntentForPackage(self, package):
        try:
            self.getPackageInfo(package)
        except PackageManager.NameNotFoundException:
            return None
        return Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setPackage(package).setComponent(ComponentName(package, 'Telegram')).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
