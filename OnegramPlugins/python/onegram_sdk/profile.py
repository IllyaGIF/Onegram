import math
import os
import re
from collections.abc import Mapping
from dataclasses import asdict, dataclass, field
import threading


_COLOR = re.compile(r'^#[0-9a-fA-F]{6}$')


@dataclass(frozen=True)
class Surface:
    mode: str = 'none'
    color: str = '#20242A'
    image: str = ''
    gradient_type: str = 'linear'
    gradient_colors: tuple = ('#374151', '#111827')
    direction: int = 0
    angle: float = 90.0
    radius: float = 0.7
    center_x: float = 0.5
    center_y: float = 0.5
    opacity: float = 1.0
    fade: str = 'none'
    fade_angle: float = 90.0
    fade_radius: float = 0.75
    fade_center_x: float = 0.5
    fade_center_y: float = 0.5
    dim: float = 0.0


@dataclass(frozen=True)
class Avatar:
    shape: str = 'circle'
    radius: float = 14.0
    opacity: float = 1.0
    fade: bool = False
    fade_radius: float = 0.75


@dataclass(frozen=True)
class Blocks:
    enabled: bool = False
    color: str = '#20242A'
    opacity: float = 1.0
    blur: float = 0.0
    depth: float = 0.0


@dataclass(frozen=True)
class EmojiStatus:
    enabled: bool = True
    text: str = ''


@dataclass(frozen=True)
class Style:
    banner: Surface = field(default_factory=Surface)
    background: Surface = field(default_factory=Surface)
    avatar: Avatar = field(default_factory=Avatar)
    blocks: Blocks = field(default_factory=Blocks)
    emoji_status: EmojiStatus = field(default_factory=EmojiStatus)


_GROUPS = {'banner': Surface, 'background': Surface, 'avatar': Avatar,
           'blocks': Blocks, 'emoji_status': EmojiStatus}
_CHOICES = {'mode': {'none', 'color', 'gradient', 'image'},
            'gradient_type': {'linear', 'radial'},
            'fade': {'none', 'linear', 'radial'},
            'shape': {'circle', 'rounded', 'square', 'custom'}}
_UNIT = {'opacity', 'center_x', 'center_y', 'fade_radius', 'fade_center_x', 'fade_center_y', 'dim'}
_RANGES = {'radius': (0.0, 256.0), 'angle': (-360.0, 360.0),
           'fade_angle': (-360.0, 360.0), 'blur': (0.0, 16.0),
           'depth': (0.0, 1.0), 'direction': (0.0, 7.0)}


def normalize(value):
    if isinstance(value, Style):
        value = asdict(value)
    if not isinstance(value, Mapping):
        raise TypeError('Profile style must be a Style or mapping')
    if set(value) - set(_GROUPS):
        raise ValueError('Unknown profile styling group')
    result = {}
    for group, definition in _GROUPS.items():
        raw = value.get(group, {})
        if isinstance(raw, definition):
            raw = asdict(raw)
        if not isinstance(raw, Mapping):
            raise TypeError('Profile styling group must be a mapping')
        defaults = asdict(definition())
        if set(raw) - set(defaults):
            raise ValueError('Unknown %s styling option' % group)
        defaults.update(raw)
        for key, item in defaults.items():
            if key == 'fade' and group == 'avatar':
                if not isinstance(item, bool):
                    raise ValueError('Invalid avatar fade flag')
            elif key in _CHOICES:
                if not isinstance(item, str) or item not in _CHOICES[key]:
                    raise ValueError('Invalid %s.%s' % (group, key))
            elif key in ('color',):
                if not isinstance(item, str) or not _COLOR.fullmatch(item):
                    raise ValueError('Invalid %s.%s' % (group, key))
            elif key == 'gradient_colors':
                if not isinstance(item, (list, tuple)) or len(item) not in (2, 3) or not all(isinstance(c, str) and _COLOR.fullmatch(c) for c in item):
                    raise ValueError('Gradient requires two or three RGB colors')
                item = list(item)
            elif key == 'image':
                if not isinstance(item, str) or (item and (not os.path.isabs(item) or len(item) > 2048)):
                    raise ValueError('Image must be an absolute local file path')
            elif key == 'enabled':
                if not isinstance(item, bool):
                    raise ValueError('Invalid profile enable flag')
            elif key in ('text',):
                if not isinstance(item, str) or len(item) > 32:
                    raise ValueError('Emoji status must be at most 32 characters')
            elif key in _UNIT or key in _RANGES:
                if isinstance(item, bool) or not isinstance(item, (int, float)) or not math.isfinite(item):
                    raise ValueError('Invalid numeric profile style option')
                if key == 'direction' and int(item) != item:
                    raise ValueError('Gradient direction must be an integer')
                minimum, maximum = (0.0, 1.0) if key in _UNIT else _RANGES[key]
                if not minimum <= item <= maximum:
                    raise ValueError('Profile style option out of range')
                item = float(item)
            defaults[key] = item
        result[group] = defaults
    return result


def decorate(handler):
    from onegram_sdk import ui
    if not callable(handler):
        raise TypeError('Profile decoration handler must be callable')

    def decorate_peer(peer):
        appearance = handler(peer)
        if appearance is None:
            return ui.ProfileDecoration()
        return ui.ProfileDecoration(style=normalize(appearance))

    return ui.decorate_profile(decorate_peer)


def refresh():
    from onegram_sdk.ui._decorations import refresh_profiles
    refresh_profiles()


_ROW_ID = re.compile(r'^[a-z][a-z0-9_-]{0,63}$')
_ROW_ANCHORS = frozenset(('header', 'phone', 'bio', 'username', 'workshop', 'birthday',
                          'channel', 'business_hours', 'business_location', 'location',
                          'id_dc', 'note', 'now_playing', 'shared_media', 'end'))


def row(identifier, title='', *, subtitle='', height=52, scene=None, anchor='username',
        owner_only=False, media_path='', media_format='', scenes=None, placement='after'):
    if not isinstance(identifier, str) or not _ROW_ID.fullmatch(identifier):
        raise ValueError('Invalid profile row identifier')
    if not isinstance(title, str) or len(title) > 128 or '\x00' in title:
        raise ValueError('Invalid profile row title')
    if not isinstance(subtitle, str) or len(subtitle) > 512 or '\x00' in subtitle:
        raise ValueError('Invalid profile row subtitle')
    if isinstance(height, bool) or not isinstance(height, (int, float)) or not math.isfinite(height) or not 12 <= height <= 1600:
        raise ValueError('Profile row height must be between 12 and 1600')
    if not isinstance(anchor, str) or (anchor not in _ROW_ANCHORS and not (
            anchor.startswith('custom:') and _ROW_ID.fullmatch(anchor[7:]))):
        raise ValueError('Unknown profile row anchor')
    if placement not in ('before', 'after'):
        raise ValueError('Profile row placement must be before or after')
    if not isinstance(owner_only, bool):
        raise TypeError('owner_only must be a boolean')
    result = {'id': identifier, 'title': title, 'subtitle': subtitle, 'height': float(height),
              'anchor': anchor, 'placement': placement, 'owner_only': owner_only}
    if scene is not None and scenes is not None:
        raise ValueError('Use scene or scenes, not both')
    if scene is not None:
        from onegram_sdk.ui import Scene
        result['scene'] = scene.description if isinstance(scene, Scene) else Scene(scene).description
    if scenes is not None:
        from onegram_sdk.ui import Scene
        if not isinstance(scenes, (list, tuple)) or not 1 <= len(scenes) <= 16:
            raise ValueError('Expected 1–16 profile row scene planes')
        result['scenes'] = [item.description if isinstance(item, Scene) else Scene(item).description for item in scenes]
    if media_path:
        if not isinstance(media_path, str) or not os.path.isabs(media_path) or '..' in media_path.split(os.sep):
            raise ValueError('Profile row media path must be a normalized absolute path')
        if media_format not in ('png', 'jpg', 'jpeg', 'webp', 'apng', 'gif', 'tgs', 'webm'):
            raise ValueError('Unsupported profile row media format')
        result['media_path'] = media_path
        result['media_format'] = media_format
    return result


def normalize_rows(items):
    if not isinstance(items, (list, tuple)) or len(items) > 64:
        raise ValueError('Profile rows must be a sequence of up to 64 rows')
    result = []
    seen = set()
    for item in items:
        if not isinstance(item, Mapping):
            raise TypeError('Profile rows must be data objects')
        if set(item) - {'id', 'title', 'subtitle', 'height', 'scene', 'scenes', 'anchor', 'placement', 'owner_only', 'media_path', 'media_format'}:
            raise ValueError('Unknown profile row field')
        description = row(item.get('id'), item.get('title', ''), subtitle=item.get('subtitle', ''),
                          height=item.get('height', 52), scene=item.get('scene'),
                          anchor=item.get('anchor', 'username'), placement=item.get('placement', 'after'),
                          owner_only=item.get('owner_only', False),
                          media_path=item.get('media_path', ''), media_format=item.get('media_format', ''),
                          scenes=item.get('scenes'))
        if description['id'] in seen:
            raise ValueError('Duplicate profile row identifier')
        result.append(description)
        seen.add(description['id'])
    return result


def normalize_row_metadata(order, hidden):
    if not isinstance(order, (list, tuple)) or len(order) > 128:
        raise ValueError('Profile row order must contain up to 128 identifiers')
    if not isinstance(hidden, (list, tuple)) or len(hidden) > 32:
        raise ValueError('Profile hidden sections must contain up to 32 identifiers')
    for item in order:
        if not isinstance(item, str) or (item not in _ROW_ANCHORS and not (
                item.startswith('custom:') and _ROW_ID.fullmatch(item[7:]))):
            raise ValueError('Invalid profile row order identifier')
    for item in hidden:
        if not isinstance(item, str) or item not in _ROW_ANCHORS or item in ('header', 'end'):
            raise ValueError('Invalid hidden profile section')
    return list(dict.fromkeys(order)), list(dict.fromkeys(hidden))


def register_rows(handler):
    if not callable(handler):
        raise TypeError('Profile row provider must be callable')
    from onegram import sdk_ui
    from onegram_sdk import ui

    def render(peer):
        return ui.ProfileDecoration(rows=normalize_rows(handler(peer)))

    handle = ui.decorate_profile(render)
    sdk_ui.retain_interest(sdk_ui.INTEREST_SDK_PROFILE_ROWS)
    return handle


def on_row(handler):
    if not callable(handler):
        raise TypeError('Profile row action handler must be callable')

    def receive(payload):
        identifier = payload.get('id')
        if isinstance(identifier, str) and identifier.startswith('row:'):
            handler(dict(payload, id=identifier[4:]))

    return on_action(receive)


_action_lock = threading.RLock()
_action_handlers = []


def normalize_fields(value):
    if value is None:
        return {}
    if not isinstance(value, Mapping) or set(value) - {'name', 'avatar', 'status', 'bio', 'gifts'}:
        raise ValueError('Unsupported profile field override')
    result = {}
    for key in ('name', 'status', 'bio'):
        if key in value:
            item = value[key]
            limit = 128 if key == 'name' else 256 if key == 'status' else 4096
            if not isinstance(item, str) or len(item) > limit or '\x00' in item:
                raise ValueError('Invalid profile %s' % key)
            result[key] = item
    if 'avatar' in value:
        path = value['avatar']
        if not isinstance(path, str) or not os.path.isabs(path) or '..' in path.split(os.sep) or len(path) > 2048:
            raise ValueError('Avatar override requires a normalized absolute path')
        result['avatar'] = path
    if 'gifts' in value:
        gifts = value['gifts']
        if not isinstance(gifts, (list, tuple)) or len(gifts) > 8 or any(not isinstance(item, str) or
                len(item) > 48 or '\x00' in item for item in gifts):
            raise ValueError('Gifts require up to eight short labels')
        result['gifts'] = list(gifts)
    return result


def override_fields(handler):
    if not callable(handler):
        raise TypeError('Field override handler must be callable')
    from onegram_sdk import ui

    def decorate_peer(peer):
        return ui.ProfileDecoration(fields=normalize_fields(handler(peer)))

    return ui.decorate_profile(decorate_peer)


ACTION_ICONS = frozenset(('heart', 'bolt'))


def action_button(identifier, title, *, count=None, selected=False, icon='bolt'):
    if not isinstance(identifier, str) or not re.fullmatch(r'[a-z][a-z0-9_-]{0,47}', identifier):
        raise ValueError('Invalid profile action identifier')
    if not isinstance(title, str) or not 1 <= len(title) <= 64:
        raise ValueError('Invalid profile action title')
    if count is not None and (not isinstance(count, int) or isinstance(count, bool) or count < 0):
        raise ValueError('Invalid action count')
    if icon not in ACTION_ICONS:
        raise ValueError('Unknown profile action icon')
    return {'id': identifier, 'title': title, 'count': count, 'selected': bool(selected), 'icon': icon}


class ProfileActionHandle:
    def __init__(self, callback, record, token):
        self.callback = callback
        self.record = record
        self.token = token

    def remove(self):
        with _action_lock:
            if self not in _action_handlers:
                return False
            _action_handlers.remove(self)
            if not _action_handlers:
                from onegram import sdk_ui
                sdk_ui.set_sdk_observer('sdk_profile_action', None)
            return True


def _dispatch_action(payload):
    from onegram import lifecycle, scope
    from onegram_sdk import _core
    with _action_lock:
        handlers = tuple(_action_handlers)
    for entry in handlers:
        if not lifecycle.active(entry.token):
            continue
        with scope.plugin(entry.record):
            _core.run_in_background(entry.callback, dict(payload))


def on_action(handler):
    if not callable(handler):
        raise TypeError('Profile action handler must be callable')
    from onegram import lifecycle, sdk_ui
    from onegram_sdk import _core
    record = _core.current_plugin()
    handle = ProfileActionHandle(handler, record, lifecycle.capture())
    with _action_lock:
        if not _action_handlers:
            sdk_ui.set_sdk_observer('sdk_profile_action', _dispatch_action)
        _action_handlers.append(handle)
    sdk_ui.retain_interest(sdk_ui.INTEREST_SDK_PROFILE_ACTION)
    _core.add_cleanup(handle.remove)
    return handle


def card_view(peer):
    from onegram import objc
    peer = int(peer)
    if peer <= 0:
        raise ValueError('A positive peer identifier is required')
    return objc.run_on_main_sync(lambda: objc.ObjCClass('OGPluginProfile').send('cardViewForPeer:', peer))


_edit_lock = threading.RLock()
_edit_handlers = []


class ProfileEditHandle:
    def __init__(self, callback, record, token):
        self.callback = callback
        self.record = record
        self.token = token

    def remove(self):
        with _edit_lock:
            if self not in _edit_handlers:
                return False
            _edit_handlers.remove(self)
            if not _edit_handlers:
                from onegram import sdk_ui
                sdk_ui.set_sdk_observer('sdk_profile_edit', None)
            return True


def _dispatch_edit(payload):
    from onegram import lifecycle, scope
    from onegram_sdk import _core
    with _edit_lock:
        handlers = tuple(_edit_handlers)
    for entry in handlers:
        if lifecycle.active(entry.token):
            with scope.plugin(entry.record):
                _core.run_in_background(entry.callback, dict(payload))


def on_inplace_edit(handler):
    if not callable(handler):
        raise TypeError('Profile edit handler must be callable')
    from onegram import lifecycle, sdk_ui
    from onegram_sdk import _core
    handle = ProfileEditHandle(handler, _core.current_plugin(), lifecycle.capture())
    with _edit_lock:
        if not _edit_handlers:
            sdk_ui.set_sdk_observer('sdk_profile_edit', _dispatch_edit)
        _edit_handlers.append(handle)
    sdk_ui.retain_interest(sdk_ui.INTEREST_SDK_PROFILE_EDIT)
    _core.add_cleanup(handle.remove)
    return handle
