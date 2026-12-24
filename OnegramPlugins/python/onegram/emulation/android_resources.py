import collections
import gzip
import json
import os
import re
import struct
import threading

from onegram import jvm, package_resources
from onegram.jvm import JavaObject, java_class

PACKAGE = 'org.telegram.messenger'
_vector_cache = collections.OrderedDict()
_vector_cache_lock = threading.Lock()
_BASES = {
    'anim': 0x7f010000,
    'attr': 0x7f040000,
    'color': 0x7f060000,
    'dimen': 0x7f070000,
    'drawable': 0x7f080000,
    'id': 0x7f0a0000,
    'layout': 0x7f0d0000,
    'raw': 0x7f120000,
    'string': 0x7f130000,
    'style': 0x7f140000,
}
_SOLAR_SUFFIX = '_solar'
_DRAWABLE_ALIASES = {
    'ic_menu_delete': 'msg_delete',
    'ic_delete': 'msg_delete',
    'ic_menu_edit': 'msg_edit',
    'ic_menu_share': 'msg_share',
    'ic_menu_search': 'msg_search',
    'ic_menu_add': 'msg_add',
    'ic_input_add': 'msg_add',
    'ic_menu_info_details': 'msg_info',
    'ic_dialog_info': 'msg_info',
    'ic_dialog_alert': 'msg_report',
    'ic_menu_more': 'ic_ab_other',
    'ic_menu_send': 'msg_send',
    'ic_menu_close_clear_cancel': 'ic_close_white',
    'ic_menu_save': 'msg_download',
    'ic_menu_set_as': 'msg_customize',
    'ic_menu_preferences': 'msg_settings',
    'ic_menu_manage': 'msg_settings',
    'ic_menu_view': 'msg_view_file',
    'ic_menu_camera': 'msg_camera',
    'ic_menu_gallery': 'msg_gallery',
    'ic_menu_call': 'msg_calls',
    'ic_menu_revert': 'msg_reset',
    'ic_menu_rotate': 'msg_photo_rotate',
    'ic_menu_recent_history': 'msg_recent',
    'ic_menu_upload': 'msg_upload',
    'ic_menu_help': 'msg_help',
    'ic_menu_mylocation': 'msg_location',
    'ic_menu_myplaces': 'msg_location',
    'ic_menu_agenda': 'msg_calendar',
    'ic_menu_today': 'msg_calendar',
    'ic_lock_lock': 'msg_secret',
    'ic_lock_idle_lock': 'msg_secret',
    'ic_media_play': 'msg_play',
    'ic_media_pause': 'msg_pause',
    'ic_btn_speak_now': 'msg_voicechat',
    'star_on': 'msg_fave',
    'star_big_on': 'msg_fave',
    'btn_star_big_on': 'msg_fave',
    'ic_menu_copy': 'msg_copy',
}
_ANDROID_ATTR = {
    'progressBarStyle': 16842871,
    'progressBarStyleHorizontal': 16842872,
    'progressBarStyleSmall': 16842873,
    'progressBarStyleLarge': 16842874,
    'state_pressed': 16842919,
    'state_focused': 16842908,
    'state_selected': 16842913,
    'state_enabled': 16842910,
    'state_checked': 16842912,
    'state_checkable': 16842911,
    'state_activated': 16843518,
    'state_window_focused': 16842909,
    'state_hovered': 16843623,
    'textColorPrimary': 16842806,
    'textColorSecondary': 16842808,
    'textColor': 16842904,
    'colorAccent': 16843829,
    'colorPrimary': 16843827,
    'colorBackground': 16842801,
    'selectableItemBackground': 16843534,
    'selectableItemBackgroundBorderless': 16843868,
    'actionBarSize': 16843499,
    'listPreferredItemHeight': 16842829,
    'windowBackground': 16842836,
}
_ANDROID_ID = {
    'background': 16908288,
    'checkbox': 16908289,
    'content': 16908290,
    'edit': 16908291,
    'empty': 16908292,
    'hint': 16908293,
    'icon': 16908294,
    'icon1': 16908295,
    'icon2': 16908296,
    'input': 16908297,
    'list': 16908298,
    'message': 16908299,
    'primary': 16908300,
    'progress': 16908301,
    'selectedIcon': 16908302,
    'secondaryProgress': 16908303,
    'summary': 16908304,
    'tabcontent': 16908305,
    'tabhost': 16908306,
    'tabs': 16908307,
    'text1': 16908308,
    'text2': 16908309,
    'title': 16908310,
    'toggle': 16908311,
    'widget_frame': 16908312,
    'button1': 16908313,
    'button2': 16908314,
    'button3': 16908315,
    'selectAll': 16908319,
    'cut': 16908320,
    'copy': 16908321,
    'paste': 16908322,
    'copyUrl': 16908323,
    'switchInputMethod': 16908324,
    'inputExtractEditText': 16908325,
    'keyboardView': 16908326,
    'closeButton': 16908327,
    'home': 16908332,
    'shareText': 16908338,
}
_ANDROID_STRING = {
    'cancel': ('Cancel', 17039360),
    'copy': ('Copy', 17039361),
    'copyUrl': ('CopyLink', 17039362),
    'cut': ('Cut', 17039363),
    'defaultVoiceMailAlphaTag': (None, 17039364),
    'emptyPhoneNumber': (None, 17039365),
    'httpErrorBadUrl': (None, 17039367),
    'no': ('No', 17039369),
    'ok': ('OK', 17039370),
    'paste': ('Paste', 17039371),
    'search_go': ('Search', 17039372),
    'selectAll': ('SelectAll', 17039373),
    'unknownName': ('NumberUnknown', 17039374),
    'untitled': (None, 17039375),
    'yes': ('Yes', 17039379),
    'dialog_alert_title': ('AppName', 17039380),
    'VideoView_error_button': ('OK', 17039376),
}
_lock = threading.RLock()
_state = {}


def _read(name):
    return package_resources.root('onegram.res').joinpath(name).read_bytes()


def _names():
    names = _state.get('names')
    if names is None:
        with _lock:
            names = _state.get('names')
            if names is None:
                names = json.loads(_read('names.json').decode('utf-8'))
                names['string'] = sorted(_bundled('en')['strings'])
                names['drawable'] = sorted(set(names.get('drawable', ())) | set(_bundled_drawables()))
                _state['names'] = names
    return names


def _bundled_drawables():
    cached = _state.get('bundled_drawables')
    if cached is None:
        directory = package_resources.root('onegram.res').joinpath('drawable')
        cached = frozenset(entry.name[:-4] for entry in directory.iterdir() if entry.name.endswith(('.png', '.xml')))
        _state['bundled_drawables'] = cached
    return cached


def _bundled(locale):
    key = 'strings_' + locale
    value = _state.get(key)
    if value is None:
        with _lock:
            value = _state.get(key)
            if value is None:
                try:
                    value = json.loads(gzip.decompress(_read('strings_%s.json.gz' % locale)).decode('utf-8'))
                except FileNotFoundError:
                    value = {'strings': {}, 'arrays': {}}
                _state[key] = value
    return value


def _index(kind):
    cache = _state.setdefault('index', {})
    tables = cache.get(kind)
    if tables is None:
        forward = {name: _BASES[kind] + position for position, name in enumerate(_names().get(kind, ()))}
        tables = (forward, {value: name for name, value in forward.items()})
        cache[kind] = tables
    return tables


def identifier(name, kind):
    name = str(name)
    if ':' in name:
        name = name.split(':', 1)[1]
    if '/' in name:
        kind, name = name.split('/', 1)
    if kind not in _BASES:
        if kind == 'attr' and name in _ANDROID_ATTR:
            return _ANDROID_ATTR[name]
        return 0
    if kind == 'id':
        return id_for(name)
    names = _index(kind)[0]
    if kind == 'drawable':
        name = _outline_name(name, names)
    return names.get(name, 0)


def _outline_name(name, names):
    base = name.removesuffix(_SOLAR_SUFFIX)
    return base if name not in names and base in names else name


def resource_name(value):
    value = int(value)
    for kind, base in _BASES.items():
        if base <= value < base + 0x10000:
            if kind == 'id':
                name = _state.get('ids_reverse', {}).get(value)
            else:
                name = _index(kind)[1].get(value)
            if name is not None:
                return '%s:%s/%s' % (PACKAGE, kind, name)
    return None


def name_of(value, kind):
    if isinstance(value, str):
        return value
    value = int(value)
    if value in _ANDROID_RESOURCE_NAMES:
        mapped_kind, mapped = _ANDROID_RESOURCE_NAMES[value]
        return mapped if mapped_kind == kind else None
    return _index(kind)[1].get(value)


def id_for(name):
    with _lock:
        ids = _state.setdefault('ids', {})
        value = ids.get(name)
        if value is None:
            value = _BASES['id'] + len(ids) + 1
            ids[name] = value
            _state.setdefault('ids_reverse', {})[value] = name
        return value


def string(value):
    if isinstance(value, int) and value in _ANDROID_STRINGS_BY_ID:
        key = _ANDROID_STRINGS_BY_ID[value]
        return _localized(key) if key else None
    key = name_of(value, 'string')
    if key is None:
        return None
    return _localized(key)


def plural(value, quantity):
    key = name_of(value, 'string')
    if key is None:
        return None
    from onegram.emulation import telegram_locale
    return telegram_locale.plural(key, int(quantity))


def _localized(key):
    from onegram.emulation import telegram_locale
    return telegram_locale.get(key)


def bundled_string(locale, key):
    value = _bundled(locale)['strings'].get(key)
    if value is None and locale != 'en':
        return None
    return value


def bundled_strings(locale):
    return _bundled(locale)['strings']


def bundled_locales():
    cached = _state.get('locales')
    if cached is None:
        directory = package_resources.root('onegram.res')
        cached = tuple(sorted(entry.name[8:-8] for entry in directory.iterdir() if entry.name.startswith('strings_') and entry.name.endswith('.json.gz')))
        _state['locales'] = cached
    return cached


def string_array(value):
    key = name_of(value, 'string')
    return list(_bundled('en')['arrays'].get(key, [])) if key else []


def drawable_data(value):
    name = name_of(value, 'drawable')
    if name is None:
        return None
    name = _outline_name(name, _index('drawable')[0])
    name = _DRAWABLE_ALIASES.get(name, name)
    if name in _bundled_drawables():
        resource = package_resources.root('onegram.res').joinpath('drawable/%s.png' % name)
        return resource.read_bytes() if resource.is_file() else None
    return _application_drawable(name)


_APPLICATION_DRAWABLE = re.compile(r'[a-z0-9_]+\Z')


def _application_drawable(name):
    from onegram import runtime
    directory = runtime.config().get('resources')
    if not directory or not _APPLICATION_DRAWABLE.match(name) or name not in _names().get('drawable', ()):
        return None
    try:
        with open(os.path.join(directory, name + '.png'), 'rb') as stream:
            return stream.read()
    except OSError:
        return None


def has_drawable(value):
    return name_of(value, 'drawable') in _bundled_drawables() or drawable_data(value) is not None


def _png_size(data):
    if len(data) >= 24 and data[:8] == b'\x89PNG\r\n\x1a\n' and data[12:16] == b'IHDR':
        return struct.unpack('>II', data[16:24])
    return 0, 0


def _density_scale():
    from onegram.native import native_views, uikit
    return uikit.screen_scale() / 2.0 if native_views.available() else 1.0


def drawable_bitmap(value):
    from onegram.emulation.android_graphics_bitmap import Bitmap
    from onegram.emulation.android_graphics_factory import BitmapFactory
    name = name_of(value, 'drawable')
    if name is None:
        return None
    data = drawable_data(name)
    if data is None:
        return None
    width, height = _png_size(data)
    factor = _density_scale()
    bitmap = BitmapFactory.decodeByteArray(data, 0, len(data))
    if bitmap is None:
        return None
    if abs(factor - 1.0) > 0.01:
        bitmap = Bitmap.createScaledBitmap(bitmap, max(1, int(round(width * factor))), max(1, int(round(height * factor))))
    bitmap.setDensity(int(320 * factor))
    return bitmap


def drawable_image(value):
    bitmap = drawable_bitmap(value)
    from onegram.emulation.uikit_graphics import bitmap_image
    return bitmap_image(bitmap) if bitmap is not None else None


def drawable(value):
    from onegram.emulation.android_content import Resources
    from onegram.emulation.android_graphics_drawable_bitmap import BitmapDrawable
    name = name_of(value, 'drawable')
    resource = package_resources.root('onegram.res').joinpath('drawable/%s.xml' % name) if name in _bundled_drawables() else None
    if resource is not None and resource.is_file():
        from onegram.emulation.android_graphics_drawable_vector import VectorDrawable, VectorDrawableState
        with _vector_cache_lock:
            cached = _vector_cache.get(name)
            if cached is not None:
                _vector_cache.move_to_end(name)
        if cached is not None:
            return cached.newDrawable(Resources.getSystem())
        from onegram.emulation.android_util_xml import Xml, XmlPullAttributes
        from onegram.emulation.java_io import StringReader
        from onegram.emulation.xmlpull import END_DOCUMENT, START_TAG
        parser = Xml.newPullParser()
        parser.setInput(StringReader(resource.read_text(encoding='utf-8')))
        while parser.next() not in (START_TAG, END_DOCUMENT):
            pass
        class ResourceAttributes(XmlPullAttributes):
            def getAttributeResourceValue(self, *arguments):
                *location, default_value = arguments
                value = self.getAttributeValue(*location)
                if value is None or not value.startswith('@'):
                    return default_value
                reference = value[1:]
                if '/' in reference:
                    kind, name = reference.split('/', 1)
                    package, separator, kind = kind.rpartition(':')
                    if package == 'android':
                        return _ANDROID_KINDS[kind].get(name, default_value) if kind in _ANDROID_KINDS else default_value
                    return identifier(name, kind)
                return int(reference, 0)
        vector = VectorDrawable()
        vector.inflate(Resources.getSystem(), parser, ResourceAttributes(parser))
        state = VectorDrawableState(vector.getConstantState())
        if not state.canApplyTheme():
            with _vector_cache_lock:
                _vector_cache[name] = state
                if len(_vector_cache) > 64:
                    _vector_cache.popitem(last=False)
        return vector
    bitmap = drawable_bitmap(value)
    return BitmapDrawable(Resources.getSystem(), bitmap) if bitmap is not None else None


def color(value):
    if isinstance(value, int) and value in _ANDROID_COLORS:
        return _ANDROID_COLORS[value]
    return None


def dimension(value):
    return None


def raw(value):
    return None


def asset(name):
    return None


_ANDROID_COLORS = {
    17170443: -1,
    17170444: -16777216,
    17170445: 0,
    17170432: -7829368,
    17170433: -3355444,
    17170434: -12303292,
}
_ANDROID_STRINGS_BY_ID = {identifier_value: key for _name, (key, identifier_value) in _ANDROID_STRING.items()}
_ANDROID_RESOURCE_NAMES = {}


def _android_drawables():
    base = 0x01080000
    result = {}
    for position, name in enumerate(sorted(_DRAWABLE_ALIASES)):
        result[name] = base + position
        _ANDROID_RESOURCE_NAMES[base + position] = ('drawable', name)
    return result


def _nested(name, values):
    return type(name, (JavaObject,), dict(values, __module__=__name__))


class _LazyNames(type(JavaObject)):
    def __getattr__(cls, name):
        if name.startswith('__'):
            raise AttributeError(name)
        kind = cls.__dict__.get('_kind')
        if kind is None:
            raise AttributeError(name)
        if kind == 'id':
            value = id_for(name)
        else:
            value = _index(kind)[0].get(name)
            if value is None:
                raise AttributeError("%s.R.%s has no resource '%s'" % (PACKAGE, kind, name))
        type.__setattr__(cls, name, value)
        return value


_KINDS = ('anim', 'attr', 'color', 'dimen', 'drawable', 'id', 'layout', 'raw', 'string', 'style')


@java_class('org.telegram.messenger.R')
class R(JavaObject):
    pass


for _kind in _KINDS:
    _resources = {name: id_for(name) for name in _names().get('id', ())} if _kind == 'id' else _index(_kind)[0]
    _values = dict(_resources, _kind=_kind, __module__=__name__)
    setattr(R, _kind, jvm.register(_LazyNames(_kind, (JavaObject,), _values), 'org.telegram.messenger.R$' + _kind))


@java_class('android.R')
class AndroidR(JavaObject):
    pass


_ANDROID_KINDS = {
    'attr': _ANDROID_ATTR,
    'id': _ANDROID_ID,
    'string': {name: value for name, (_key, value) in _ANDROID_STRING.items()},
    'drawable': _android_drawables(),
    'color': {'white': 17170443, 'black': 17170444, 'transparent': 17170445, 'darker_gray': 17170432, 'background_light': 17170433, 'background_dark': 17170434},
    'style': {'Theme_DeviceDefault': 16974120, 'Theme_DeviceDefault_Light': 16974123, 'Theme_Material': 16974372, 'Theme_Material_Light': 16974391},
    'anim': {'fade_in': 17432576, 'fade_out': 17432577, 'slide_in_left': 17432578, 'slide_out_right': 17432579},
    'integer': {'config_shortAnimTime': 17694720, 'config_mediumAnimTime': 17694721, 'config_longAnimTime': 17694722},
    'dimen': {'app_icon_size': 17104896},
}
for _kind, _values in _ANDROID_KINDS.items():
    setattr(AndroidR, _kind, jvm.register(_nested(_kind, _values), 'android.R$' + _kind))
