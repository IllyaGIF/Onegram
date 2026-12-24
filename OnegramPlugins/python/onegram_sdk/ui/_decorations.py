import itertools
import math
import os
import sys
import threading
import time
from collections import OrderedDict
from dataclasses import asdict, dataclass, field, is_dataclass

from onegram import lifecycle, scope, sdk_ui as ui_bridge
from onegram_sdk import _core


@dataclass
class MessageDecoration:
    badge: str = None
    name_color: str = None
    background: str = None
    signature: str = None
    hidden: bool = None
    collapsed: bool = None
    alpha: float = None
    bubble: dict = None
    bubble_font: dict = None
    incoming: dict = None
    outgoing: dict = None
    senders: dict = None
    text_color: str = None
    link_color: str = None
    name_gradient: list = None
    avatar_frame: dict = None
    name_effect: dict = None
    name_glow: dict = None
    name_shadow: dict = None
    name_font: dict = None
    name_scale: float = None
    avatar_shape: dict = None
    avatar_ring: dict = None
    badge_image: dict = None
    clan_tag: dict = None


@dataclass
class DialogDecoration:
    badge: str = None
    name_color: str = None
    subtitle: str = None
    name_gradient: list = None
    name_emoji: object = None
    avatar_frame: object = None
    background_image: str = None
    background_scene: object = None
    name_effect: dict = None
    name_glow: dict = None
    name_shadow: dict = None
    name_font: dict = None
    name_scale: float = None
    avatar_shape: dict = None
    avatar_ring: dict = None
    badge_image: dict = None
    clan_tag: dict = None


@dataclass
class ProfileDecoration:
    rows: list = field(default_factory=list)
    profile_order: list = field(default_factory=list)
    hidden_sections: list = field(default_factory=list)
    buttons: list = field(default_factory=list)
    fields: dict = None
    style: dict = field(default_factory=dict)
    name_color: str = None
    name_gradient: list = None
    name_emoji: object = None
    avatar_frame: object = None
    name_effect: dict = None
    name_glow: dict = None
    name_shadow: dict = None
    name_font: dict = None
    name_scale: float = None
    avatar_shape: dict = None
    avatar_ring: dict = None
    badge_image: dict = None
    clan_tag: dict = None


def _memory_tier():
    memory = 0
    try:
        import ctypes
        value = ctypes.c_uint64()
        size = ctypes.c_size_t(ctypes.sizeof(value))
        if ctypes.CDLL(None).sysctlbyname(b'hw.memsize', ctypes.byref(value),
                                         ctypes.byref(size), None, 0) == 0:
            memory = value.value
    except (AttributeError, OSError, TypeError, ValueError):
        pass
    if not memory:
        try:
            memory = os.sysconf('SC_PHYS_PAGES') * os.sysconf('SC_PAGE_SIZE')
        except (AttributeError, OSError, ValueError):
            pass
    if not memory or memory <= 768 * 1024 * 1024 or (os.cpu_count() or 1) <= 1:
        return 0
    if memory <= 2 * 1024 * 1024 * 1024 or (os.cpu_count() or 1) <= 2:
        return 1
    return 2


def _cache_entry_bytes(value, depth=0, seen=None):
    if seen is None:
        seen = set()
    identity = id(value)
    if identity in seen:
        return 0
    seen.add(identity)
    size = sys.getsizeof(value, 0)
    if depth < 4:
        if isinstance(value, dict):
            for key, item in itertools.islice(value.items(), 128):
                size += _cache_entry_bytes(key, depth + 1, seen)
                size += _cache_entry_bytes(item, depth + 1, seen)
        elif isinstance(value, (tuple, list, set, frozenset)):
            for item in itertools.islice(value, 128):
                size += _cache_entry_bytes(item, depth + 1, seen)
    return size


class _BudgetedCache(OrderedDict):
    def __init__(self, budget, limit):
        super().__init__()
        self.budget = budget
        self.limit = limit
        self.bytes = 0
        self._costs = {}

    def __setitem__(self, key, value):
        cost = _cache_entry_bytes((key, value))
        if cost > self.budget:
            self.pop(key, None)
            return
        if key in self:
            self.bytes -= self._costs.pop(key, 0)
        super().__setitem__(key, value)
        self._costs[key] = cost
        self.bytes += cost
        self.trim_to(self.budget, self.limit)

    def pop(self, key, default=None):
        if key in self:
            self.bytes -= self._costs.pop(key, 0)
        return super().pop(key, default)

    def popitem(self, last=True):
        key, value = super().popitem(last=last)
        self.bytes -= self._costs.pop(key, 0)
        return key, value

    def clear(self):
        super().clear()
        self._costs.clear()
        self.bytes = 0

    def trim_to(self, budget, limit):
        while self and (self.bytes > budget or len(self) > limit):
            self.popitem(last=False)


_decoration_tier = _memory_tier()
_lock = threading.RLock()
_counter = itertools.count(1)
_handlers = {'message_cell': [], 'dialog': [], 'profile': []}
_states = {}
_dialog_cache = _BudgetedCache((512 * 1024, 2 * 1024 * 1024, 4 * 1024 * 1024)[_decoration_tier], 256)
_dialog_pending = set()
_dialog_versions = {}
_dialog_cache_limit = 256
_emoji_refresh_pending = set()
_message_cache = _BudgetedCache((1024 * 1024, 3 * 1024 * 1024, 6 * 1024 * 1024)[_decoration_tier], 384)
_message_pending = {}
_message_epoch = 0
_player_themes = {}
_player_theme_versions = {}
_player_track_handlers = []
_chat_tag_handlers = []


def _message_identity(message, payload, entry):
    from onegram_sdk import telegram
    account = telegram.current().id
    peer = int(payload.get('peerId') or getattr(message, 'peer', 0) or 0)
    mid = int(payload.get('messageId') or getattr(message, 'id', 0) or 0)
    return (entry.identifier, account, peer, mid, entry.revision, _message_epoch)


def _resolve_message_style(description, message):
    result = dict(description)
    raw = message.get('raw', message) if isinstance(message, dict) else getattr(message, 'raw', None)
    sender = message.get('sender_id') if isinstance(message, dict) else None
    outgoing = message.get('outgoing') if isinstance(message, dict) else None
    if raw is not None and hasattr(raw, 'send'):
        try:
            sender = raw.send('fromUid')
            outgoing = raw.send('outgoing')
        except Exception:
            pass
    elif raw is not None:
        sender = getattr(raw, 'fromUid', sender)
        outgoing = getattr(raw, 'outgoing', outgoing)
    selected = result.pop('outgoing', None) if outgoing else result.pop('incoming', None)
    result.pop('incoming', None)
    result.pop('outgoing', None)
    senders = result.pop('senders', None)
    if isinstance(selected, dict):
        result.update(selected)
    if isinstance(senders, dict) and sender is not None:
        override = senders.get(str(sender), senders.get(sender))
        if isinstance(override, dict):
            result.update(override)
    _validate_message_style(result)
    return _resolve_clan_emoji(result)


def _validate_message_style(style):
    def color(value):
        if not isinstance(value, str) or len(value) != 7 or not value.startswith('#'):
            raise ValueError('expected a #RRGGBB color')
        int(value[1:], 16)

    for key in ('text_color', 'link_color', 'name_color', 'background'):
        if key in style:
            color(style[key])
    if 'name_gradient' in style:
        values = style['name_gradient']
        if not isinstance(values, (list, tuple)) or not 2 <= len(values) <= 4:
            raise ValueError('name_gradient requires 2–4 colors')
        for value in values:
            color(value)
    if 'bubble' in style:
        bubble = style['bubble']
        if not isinstance(bubble, dict) or not set(bubble) <= {'color', 'gradient', 'angle'}:
            raise ValueError('invalid bubble style')
        if 'color' in bubble:
            color(bubble['color'])
        if 'gradient' in bubble:
            values = bubble['gradient']
            if not isinstance(values, (list, tuple)) or not 2 <= len(values) <= 4:
                raise ValueError('bubble gradient requires 2–4 colors')
            for value in values:
                color(value)
        if 'angle' in bubble:
            bubble['angle'] = _chat_number(bubble['angle'], -math.inf, math.inf)
    if 'bubble_font' in style:
        font = style['bubble_font']
        if not isinstance(font, dict) or not set(font) <= {'path', 'preset', 'size'}:
            raise ValueError('Invalid bubble font')
        if ('path' in font) == ('preset' in font):
            raise ValueError('Bubble font requires a path or preset')
        if 'path' in font:
            path = font['path']
            if not isinstance(path, str) or not path.lower().endswith(('.ttf', '.otf')):
                raise ValueError('Bubble font requires a TTF or OTF file')
            font['path'] = _image(path)
        elif isinstance(font['preset'], bool) or not isinstance(font['preset'], int) or not 1 <= font['preset'] <= 5:
            raise ValueError('Unknown bubble font preset')
        font['size'] = _chat_number(font.get('size', 16), 9, 32)
    if 'avatar_frame' in style:
        frame = dict(style['avatar_frame']) if isinstance(style['avatar_frame'], dict) else style['avatar_frame']
        if not isinstance(frame, dict) or not set(frame) <= {'image', 'scene'}:
            raise ValueError('invalid avatar frame')
        style['avatar_frame'] = frame
        if 'image' in frame and (not isinstance(frame['image'], str) or not frame['image'].startswith('/')):
            raise ValueError('avatar image must be an absolute path')
        if 'scene' in frame:
            from onegram_sdk.ui._scene import Scene
            scene = frame['scene']
            frame['scene'] = (scene if isinstance(scene, Scene) else Scene(scene)).description
    _validate_chat_visuals(style)


class DecorationHandle:
    def __init__(self, kind, record, token, callback, revision=0):
        self.kind = kind
        self.record = record
        self.token = token
        self.callback = callback
        self.identifier = next(_counter)
        self.revision = revision

    def remove(self):
        with _lock:
            entries = _handlers[self.kind]
            if self not in entries:
                return False
            entries.remove(self)
            if self.kind == 'message_cell':
                for key in list(_message_cache):
                    if key[0] == self.identifier:
                        _message_cache.pop(key, None)
            states = list(_states.items())
            for key, state in states:
                state['results'].pop(self.identifier, None)
            for key in list(_dialog_cache):
                if key[0] == self.identifier:
                    _dialog_cache.pop(key, None)
            if not entries:
                ui_bridge.set_sdk_observer(self.kind, None)
                for key, state in states:
                    if key[0] == self.kind:
                        _states.pop(key, None)
                        state['bound'] = False
        for key, state in states:
            if key[0] == self.kind:
                _post_state(key, state)
        return True


def _register(kind, handler, interest=None, revision=0):
    if not callable(handler):
        raise TypeError('Decoration handler must be callable')
    record = _core.current_plugin()
    handle = DecorationHandle(kind, record, lifecycle.capture(), handler, revision)
    with _lock:
        if not _handlers[kind]:
            ui_bridge.set_sdk_observer(kind, lambda payload, kind=kind: _event(kind, payload))
        _handlers[kind].append(handle)
    if interest is not None:
        ui_bridge.retain_interest(interest)
    _core.add_cleanup(handle.remove)
    return handle


def decorate_message(handler, revision=0):
    return _register('message_cell', handler, ui_bridge.INTEREST_MESSAGE_CELLS, revision)


def decorate_dialog(handler):
    return _register('dialog', handler, ui_bridge.INTEREST_SDK_DIALOG)


def decorate_profile(handler):
    return _register('profile', handler, ui_bridge.INTEREST_SDK_PROFILE)


class ChatTagHandle:
    def __init__(self, callback, record, token):
        self.callback = callback
        self.record = record
        self.token = token

    def remove(self):
        with _lock:
            if self not in _chat_tag_handlers:
                return False
            _chat_tag_handlers.remove(self)
            if not _chat_tag_handlers:
                ui_bridge.set_sdk_observer('chat_tag', None)
        return True


def observe_chat_tags(callback):
    if not callable(callback):
        raise TypeError('Chat tag observer must be callable')
    handle = ChatTagHandle(callback, _core.current_plugin(), lifecycle.capture())
    with _lock:
        if not _chat_tag_handlers:
            ui_bridge.set_sdk_observer('chat_tag', _chat_tag_event)
        _chat_tag_handlers.append(handle)
    _core.add_cleanup(handle.remove)
    return handle


def _chat_tag_event(payload):
    if not isinstance(payload, dict):
        return
    if (not isinstance(payload.get('chat'), int) or isinstance(payload['chat'], bool) or
            not 0 < payload['chat'] < 1 << 63 or not isinstance(payload.get('text'), str) or
            not 1 <= len(payload['text']) <= 32 or
            not isinstance(payload.get('rank'), int) or isinstance(payload['rank'], bool) or
            not 0 <= payload['rank'] < 1 << 63):
        return
    with _lock:
        handlers = tuple(_chat_tag_handlers)
    for handle in handlers:
        if lifecycle.active(handle.token):
            try:
                with scope.plugin(handle.record):
                    handle.callback(payload)
            except Exception:
                from onegram import sink
                sink.report_exception('Chat tag tap')


def _description(value, kind):
    expected = {'message_cell': MessageDecoration, 'dialog': DialogDecoration, 'profile': ProfileDecoration}[kind]
    if value is None:
        return {}
    if isinstance(value, expected):
        result = asdict(value)
    elif is_dataclass(value):
        raise TypeError('A different decoration type was returned')
    elif isinstance(value, dict):
        result = dict(value)
    else:
        raise TypeError('Decoration must be a data object or dictionary')
    fields = set(expected.__dataclass_fields__)
    result = {key: value for key, value in result.items() if key in fields and value is not None}
    if kind == 'message_cell':
        for key in ('bubble', 'incoming', 'outgoing'):
            if key in result and not isinstance(result[key], dict):
                raise TypeError('%s must be a dictionary' % key)
        if 'senders' in result and not isinstance(result['senders'], dict):
            raise TypeError('senders must be a dictionary')
    if kind in ('dialog', 'profile'):
        _validate_visuals(result)
    if kind == 'profile' and 'rows' in result:
        from onegram_sdk.profile import normalize_rows
        if not (isinstance(result['rows'], (list, tuple)) and
                all(isinstance(item, str) for item in result['rows'])):
            result['rows'] = normalize_rows(result['rows'])
    if kind == 'profile' and ('profile_order' in result or 'hidden_sections' in result):
        from onegram_sdk.profile import normalize_row_metadata
        order, hidden = normalize_row_metadata(result.get('profile_order', []), result.get('hidden_sections', []))
        result['profile_order'] = order
        result['hidden_sections'] = hidden
    ui_bridge.validate_native_description(result)
    return result


def _hex(value):
    if not isinstance(value, str) or len(value) != 7 or value[0] != '#':
        raise ValueError('Expected a #RRGGBB color')
    int(value[1:], 16)
    return value.upper()


def _scene(value):
    from onegram_sdk.ui._scene import Scene
    if isinstance(value, Scene):
        return value.description
    return Scene(value).description


def _image(value):
    if not isinstance(value, str) or not os.path.isabs(value) or '..' in value.split(os.sep):
        raise ValueError('Expected a normalized absolute image path')
    return value


def _validate_visuals(result):
    if 'name_color' in result:
        result['name_color'] = _hex(result['name_color'])
    if 'name_gradient' in result:
        colors = result['name_gradient']
        if not isinstance(colors, (list, tuple)) or not 2 <= len(colors) <= 8:
            raise ValueError('Name gradient requires 2–8 colors')
        result['name_gradient'] = [_hex(item) for item in colors]
    if 'background_image' in result:
        result['background_image'] = _image(result['background_image'])
    if 'background_scene' in result:
        result['background_scene'] = _scene(result['background_scene'])
    if 'avatar_frame' in result:
        frame = result['avatar_frame']
        if not isinstance(frame, dict) or set(frame) not in ({'image'}, {'scene'}):
            raise ValueError('Avatar frame requires exactly one image or scene')
        result['avatar_frame'] = {'image': _image(frame['image'])} if 'image' in frame else {'scene': _scene(frame['scene'])}
    if 'name_emoji' in result:
        emoji = result['name_emoji']
        if isinstance(emoji, int) and not isinstance(emoji, bool):
            emoji = {'document_id': emoji}
        if not isinstance(emoji, dict) or not isinstance(emoji.get('document_id'), int) or isinstance(emoji['document_id'], bool) or emoji['document_id'] <= 0 or set(emoji) - {'document_id', 'path', 'format'}:
            raise ValueError('Name emoji requires a positive Telegram document ID')
        if 'path' in emoji:
            _image(emoji['path'])
            if emoji.get('format') not in ('tgs', 'webm', 'png', 'jpg', 'jpeg', 'webp'):
                raise ValueError('Unsupported name emoji media format')
        elif 'format' in emoji:
            raise ValueError('Name emoji format requires a local media path')
        result['name_emoji'] = dict(emoji)
    _validate_chat_visuals(result)


def _chat_number(value, low, high):
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError('Expected a finite decoration number')
    try:
        value = float(value)
    except (OverflowError, ValueError):
        raise ValueError('Expected a finite decoration number')
    if not math.isfinite(value):
        raise ValueError('Expected a finite decoration number')
    if not low <= value <= high:
        raise ValueError('Decoration number is out of range')
    return value


def _chat_fields(value, fields):
    if not isinstance(value, dict) or set(value) - set(fields):
        raise ValueError('Invalid chat decoration fields')
    return dict(value)


def _validate_chat_visuals(style):
    if 'name_effect' in style:
        effect = _chat_fields(style['name_effect'], ('mode', 'kind', 'colors', 'duration', 'angle'))
        if effect.get('mode') not in ('pulse', 'shimmer', 'rainbow'):
            raise ValueError('Unsupported name effect')
        if 'kind' in effect:
            if type(effect['kind']) is not int or not 1 <= effect['kind'] <= 7:
                raise ValueError('Unsupported name effect kind')
        if 'angle' in effect and (isinstance(effect['angle'], bool) or
                                  not isinstance(effect['angle'], (int, float))):
            raise ValueError('Invalid name effect angle')
        effect['angle'] = _chat_number(effect.get('angle', 0), 0, 360)
        colors = effect.get('colors', ('#FFFFFF', '#80DFFF'))
        if not isinstance(colors, (list, tuple)) or not 2 <= len(colors) <= 7:
            raise ValueError('Name effect needs 2–7 colors')
        effect['colors'] = [_hex(value) for value in colors]
        effect['duration'] = _chat_number(effect.get('duration', 3), 0.6, 30)
        style['name_effect'] = effect
    for field in ('name_glow', 'name_shadow'):
        if field not in style:
            continue
        value = _chat_fields(style[field], ('color', 'radius', 'opacity', 'dx', 'dy'))
        value['color'] = _hex(value.get('color', '#FFFFFF'))
        value['radius'] = _chat_number(value.get('radius', 3), 0, 12)
        value['opacity'] = _chat_number(value.get('opacity', 0.7), 0, 1)
        for coordinate in ('dx', 'dy'):
            value[coordinate] = _chat_number(value.get(coordinate, 0), -8, 8)
        style[field] = value
    if 'name_font' in style:
        font = _chat_fields(style['name_font'], ('path', 'size'))
        if not isinstance(font.get('path'), str) or not font['path'].lower().endswith(('.ttf', '.otf')):
            raise ValueError('Name font needs a local TTF or OTF file')
        font['path'] = _image(font['path'])
        font['size'] = _chat_number(font.get('size', 16), 9, 32)
        style['name_font'] = font
    if 'name_scale' in style:
        style['name_scale'] = _chat_number(style['name_scale'], .5, 2)
    if 'avatar_shape' in style:
        shape = _chat_fields(style['avatar_shape'], ('kind', 'radius', 'points'))
        if shape.get('kind') not in ('circle', 'rounded', 'hexagon', 'star', 'polygon'):
            raise ValueError('Unsupported avatar shape')
        shape['radius'] = _chat_number(shape.get('radius', .25), 0, .5)
        if shape['kind'] == 'polygon':
            points = shape.get('points')
            if not isinstance(points, (list, tuple)) or not 3 <= len(points) <= 32:
                raise ValueError('Avatar polygon needs 3–32 points')
            shape['points'] = [[_chat_number(part, 0, 1) for part in point]
                               for point in points if isinstance(point, (list, tuple)) and len(point) == 2]
            if len(shape['points']) != len(points):
                raise ValueError('Invalid avatar polygon point')
        elif 'points' in shape:
            raise ValueError('Only polygon avatar shapes accept points')
        style['avatar_shape'] = shape
    if 'avatar_ring' in style:
        ring = _chat_fields(style['avatar_ring'], ('color', 'width', 'opacity', 'pulse'))
        ring['color'] = _hex(ring.get('color', '#FFFFFF'))
        ring['width'] = _chat_number(ring.get('width', 2), .5, 6)
        ring['opacity'] = _chat_number(ring.get('opacity', 1), 0, 1)
        if not isinstance(ring.get('pulse', False), bool):
            raise ValueError('Ring pulse must be boolean')
        ring['pulse'] = ring.get('pulse', False)
        style['avatar_ring'] = ring
    if 'badge_image' in style:
        badge = _chat_fields(style['badge_image'], ('path', 'width', 'alpha', 'fade', 'x', 'y'))
        if 'path' not in badge or not str(badge['path']).lower().endswith(('.png', '.jpg', '.jpeg', '.webp', '.tgs', '.webm')):
            raise ValueError('Badge image requires a supported local file')
        badge['path'] = _image(badge['path'])
        for field, minimum, maximum, default in (
                ('width', 12, 100, 32), ('alpha', 0, 1, 1), ('fade', 0.15, 1, 1),
                ('x', 0, 1, .5), ('y', 0, 1, .5)):
            badge[field] = _chat_number(badge.get(field, default), minimum, maximum)
        style['badge_image'] = badge
    if 'clan_tag' in style:
        tag = _chat_fields(style['clan_tag'], ('text', 'chat', 'rank', 'color', 'emoji', 'emoji_image'))
        if not isinstance(tag.get('text'), str) or not 1 <= len(tag['text']) <= 32:
            raise ValueError('Clan tag must contain 1–32 characters')
        if any(character.isspace() or ord(character) < 32 or 127 <= ord(character) <= 159
               for character in tag['text']):
            raise ValueError('Invalid clan tag text')
        for key in ('chat', 'rank'):
            if isinstance(tag.get(key), bool) or not isinstance(tag.get(key), int) or not 0 <= tag[key] < 1 << 63:
                raise ValueError('Invalid clan tag identity or rank')
        if 'emoji' in tag and (isinstance(tag['emoji'], bool) or not isinstance(tag['emoji'], int) or
                               not 0 < tag['emoji'] < 1 << 63):
            raise ValueError('Invalid clan tag emoji')
        if 'emoji_image' in tag:
            tag['emoji_image'] = _image(tag['emoji_image'])
        tag['color'] = _hex(tag.get('color', '#E9B64A'))
        style['clan_tag'] = tag


def _emoji_downloaded(key, task):
    try:
        task.result()
    except Exception:
        successful = False
    else:
        successful = True
    with _lock:
        _emoji_refresh_pending.discard(key)
    if successful and _dialog_account() == key[0]:
        refresh_dialogs()
        refresh_profiles()
        refresh_messages()


def _resolve_clan_emoji(result):
    tag = result.get('clan_tag')
    if not isinstance(tag, dict) or not tag.get('emoji') or 'emoji_image' in tag:
        return result
    from onegram_sdk import telegram
    key = None
    try:
        cached = telegram.cached_custom_emoji_file(tag['emoji'])
        if cached is None:
            key = (_dialog_account(), tag['emoji'])
            with _lock:
                first = key not in _emoji_refresh_pending
                if first:
                    _emoji_refresh_pending.add(key)
            if first:
                telegram.custom_emoji_file(tag['emoji']).add_done_callback(
                    lambda task, identity=key: _emoji_downloaded(identity, task))
            return result
        path, _ = cached
    except Exception:
        if key is not None:
            with _lock:
                _emoji_refresh_pending.discard(key)
        return result
    resolved = dict(result)
    resolved['clan_tag'] = dict(tag, emoji_image=path)
    return resolved


def _resolve_emoji(result):
    emoji = result.get('name_emoji')
    if not isinstance(emoji, dict) or 'path' in emoji:
        return _resolve_clan_emoji(result)
    from onegram_sdk import telegram
    key = None
    try:
        cached = telegram.cached_custom_emoji_file(emoji['document_id'])
        if cached is None:
            key = (_dialog_account(), emoji['document_id'])
            with _lock:
                first = key not in _emoji_refresh_pending
                if first:
                    _emoji_refresh_pending.add(key)
            if first:
                telegram.custom_emoji_file(emoji['document_id']).add_done_callback(
                    lambda task, identity=key: _emoji_downloaded(identity, task))
            return _resolve_clan_emoji(result)
        path, extension = cached
    except Exception:
        if key is not None:
            with _lock:
                _emoji_refresh_pending.discard(key)
        return _resolve_clan_emoji(result)
    resolved = dict(result)
    resolved['name_emoji'] = dict(emoji, path=path, format=extension)
    return _resolve_clan_emoji(resolved)


def _dialog_identity(dialog):
    value = dialog.get('id') if isinstance(dialog, dict) else getattr(dialog, 'id', None)
    if isinstance(value, bool):
        return None
    try:
        peer = int(value)
    except (TypeError, ValueError):
        return None
    return peer if peer else None


def _dialog_account():
    from onegram import accounts
    account = accounts.selected_account()
    return account, accounts.client_user_id(account)


def _dialog_key(entry, state):
    identity = state.get('dialog_identity')
    if identity is None:
        return None
    return (entry.identifier, identity, _dialog_versions.get(identity, 0))


def _compute_dialog(entry, key, argument):
    try:
        with scope.plugin(entry.record):
            result = _resolve_emoji(_description(entry.callback(argument), 'dialog'))
    except Exception:
        entry.record.logger.exception('SDK decoration failed')
        result = {}
    with _lock:
        _dialog_pending.discard(key)
        if key[2] != _dialog_versions.get(key[1], 0) or entry not in _handlers['dialog'] or not lifecycle.active(entry.token):
            return
        _dialog_cache[key] = result
        _dialog_cache.move_to_end(key)
        while len(_dialog_cache) > _dialog_cache_limit:
            _dialog_cache.popitem(last=False)
        affected = []
        for state_key, state in _states.items():
            if state_key[0] != 'dialog' or not state['bound'] or state.get('dialog_identity') != key[1]:
                continue
            state['results'][entry.identifier] = result
            affected.append((state_key, state))
    for state_key, state in affected:
        _post_state(state_key, state)


def _event(kind, payload, on_main=False):
    with _lock:
        if not _handlers[kind]:
            return
    event = payload.get('event')
    if kind in ('message_cell', 'dialog') and event not in ('bind', 'unbind'):
        return
    message = payload.get('message') if kind == 'message_cell' and event == 'bind' else None
    if message is not None and not isinstance(message, dict):
        port = ui_bridge.port()
        if not on_main and not port.on_main():
            port.post_to_main(lambda: _event(kind, payload, True))
            return
        payload = dict(payload)
        payload['message'] = port.message(message, port.dialog_id(payload.get('controller')))
    if kind == 'profile' and payload.get('phase') not in ('visible', 'resume', 'destroy', 'hidden'):
        return
    if kind == 'profile' and payload.get('phase') in ('destroy', 'hidden'):
        event = 'unbind'
    target = payload.get('cell') if kind != 'profile' else payload.get('controller')
    if target is None:
        return
    port = ui_bridge.port()
    key = (kind, port.native_identity(target))
    with _lock:
        previous = _states.get(key)
        generation = previous['generation'] + 1 if previous else 1
        if event == 'unbind':
            _states.pop(key, None)
            state = {'generation': generation, 'target': target, 'controller': payload.get('controller'),
                     'message_id': 0, 'results': {}, 'bound': False,
                     'native_generation': payload.get('sdkGeneration', payload.get('bindingToken'))}
        else:
            state = {'generation': generation, 'target': target, 'controller': payload.get('controller'),
                     'message_id': int(payload.get('messageId') or 0), 'results': {}, 'bound': True,
                     'profile': payload.get('profile') or payload.get('peer'),
                     'dialog': payload.get('dialog'),
                     'dialog_identity': (_dialog_account(), _dialog_identity(payload.get('dialog')))
                     if kind == 'dialog' and _dialog_identity(payload.get('dialog')) is not None else None,
                     'payload': dict(payload),
                     'native_generation': payload.get('sdkGeneration', payload.get('bindingToken'))}
            if len(_states) >= 128:
                _states.pop(next(iter(_states)))
            if (kind == 'profile' and previous is not None and previous['bound'] and
                    previous.get('profile') == state['profile'] and
                    previous.get('native_generation') == state['native_generation']):
                state['results'] = dict(previous['results'])
                state['_applied_result'] = previous.get('_applied_result')
                state['_applied_at'] = previous.get('_applied_at', 0.0)
            _states[key] = state
        handlers = list(_handlers[kind])
    _post_state(key, state)
    if event == 'unbind':
        return
    for entry in handlers:
        if not lifecycle.active(entry.token):
            continue
        if kind == 'dialog' and state['dialog_identity'] is not None:
            with _lock:
                cache_key = _dialog_key(entry, state)
                if cache_key in _dialog_cache:
                    state['results'][entry.identifier] = _dialog_cache[cache_key]
                    _dialog_cache.move_to_end(cache_key)
                    cached = True
                else:
                    cached = False
                    pending = cache_key in _dialog_pending
                    if not pending:
                        _dialog_pending.add(cache_key)
            if cached:
                _post_state(key, state)
            elif not pending:
                with scope.plugin(entry.record):
                    _core.run_in_background(lambda entry=entry, cache_key=cache_key, argument=state['dialog']: _compute_dialog(entry, cache_key, argument))
            continue

        def compute(entry=entry):
            with _lock:
                if _states.get(key) is not state:
                    return
            try:
                if kind == 'message_cell':
                    message = payload.get('message')
                    argument = message
                    cache_key = _message_identity(message, payload, entry)
                    with _lock:
                        cached = _message_cache.get(cache_key)
                        if cached is not None:
                            _message_cache.move_to_end(cache_key)
                        pending = _message_pending.get(cache_key)
                        owner = cached is None and pending is None
                        if owner:
                            pending = threading.Event()
                            _message_pending[cache_key] = pending
                    if cached is not None:
                        result = cached
                    else:
                        if not owner:
                            pending.wait(5)
                            with _lock:
                                cached = _message_cache.get(cache_key)
                        if cached is not None:
                            result = cached
                        else:
                            try:
                                result = _resolve_message_style(_description(entry.callback(argument), kind), message)
                                with _lock:
                                    if cache_key[-1] == _message_epoch:
                                        _message_cache[cache_key] = result
                                        if len(_message_cache) > 384:
                                            _message_cache.popitem(last=False)
                            finally:
                                if owner:
                                    with _lock:
                                        _message_pending.pop(cache_key, None)
                                    pending.set()
                elif kind == 'dialog':
                    argument = payload.get('dialog')
                    result = _description(entry.callback(argument), kind)
                else:
                    argument = payload.get('profile') or payload.get('peer')
                    result = _resolve_emoji(_description(entry.callback(argument), kind))
            except Exception:
                entry.record.logger.exception('SDK decoration failed')
                return
            with _lock:
                current = _states.get(key)
                if current is not state or current['generation'] != generation or entry not in _handlers[kind] or not lifecycle.active(entry.token):
                    return
                current['results'][entry.identifier] = result
            _post_state(key, state)

        with scope.plugin(entry.record):
            _core.run_in_background(compute)


def _post_state(key, state):
    port = ui_bridge.port()
    with _lock:
        if state.get('_apply_pending'):
            return
        state['_apply_pending'] = True
        delay = max(0.0, state.get('_applied_at', 0.0) + 1.0 / 60.0 - time.monotonic()) \
            if state['bound'] and key[0] in ('dialog', 'profile') else 0.0

    def apply():
        with _lock:
            state['_apply_pending'] = False
            current = _states.get(key)
            if state['bound'] and current is not state:
                return
            if not state['bound'] and current is not None:
                return
            result = {}
            for identifier in sorted(state['results']):
                update = state['results'][identifier]
                if key[0] == 'profile':
                    for name, value in update.items():
                        if name in ('rows', 'buttons') and isinstance(value, list):
                            result[name] = (result.get(name) or []) + value
                        elif name in ('style', 'fields') and isinstance(value, dict):
                            result[name] = dict(result.get(name) or {}, **value)
                        elif value or name not in result:
                            result[name] = value
                else:
                    result.update(update)
        target = state['target']
        controller = state['controller']
        if key[0] == 'message_cell':
            result['message_id'] = state['message_id']
        if state['native_generation'] is not None:
            result['sdk_generation'] = state['native_generation']
        with _lock:
            previous = state.get('_applied_result')
            if previous == result:
                return
            state['_applied_result'] = result
            state['_applied_at'] = time.monotonic()
        native_result = result
        partial = False
        if key[0] == 'profile' and previous is not None:
            changed = {name for name in set(previous) | set(result) if previous.get(name) != result.get(name)}
            avatar = {'avatar_frame', 'name_emoji', 'name_color', 'name_gradient'}
            rows = {'rows', 'profile_order', 'hidden_sections'}
            if changed and changed <= avatar | rows | {'buttons'} and changed <= set(result):
                required = set()
                if changed & avatar:
                    required.update(avatar)
                if changed & rows:
                    required.update(rows)
                if 'buttons' in changed:
                    required.add('buttons')
                native_result = {name: result[name] for name in required if name in result}
                if 'sdk_generation' in result:
                    native_result['sdk_generation'] = result['sdk_generation']
                partial = True
        if hasattr(port, 'apply_decoration'):
            port.apply_decoration(key[0], controller, target, result)
        elif port.available():
            from onegram import objc
            bridge = objc.ObjCClass('OGPluginSDKDecoration')
            selector = {'message_cell': 'applyMessage:toCell:controller:',
                        'dialog': 'applyDialog:toCell:',
                        'profile': 'updateProfile:toController:' if partial else 'applyProfile:toController:'}[key[0]]
            if key[0] == 'message_cell':
                bridge.send(selector, objc.to_foundation(result), target, controller)
            else:
                bridge.send(selector, objc.to_foundation(native_result), target)
        elif key[0] == 'message_cell':
            port.apply_cell_state(controller, target, result)

    if delay:
        timer = threading.Timer(delay, lambda: port.post_to_main(apply))
        timer.daemon = True
        timer.start()
    else:
        port.post_to_main(apply)


def refresh_profiles():
    with _lock:
        profiles = [(state['controller'], state.get('profile'), state.get('native_generation'))
                    for key, state in _states.items() if key[0] == 'profile' and state['bound']]
    for controller, peer, generation in profiles:
        _event('profile', {'phase': 'visible', 'controller': controller,
                           'peer': peer, 'sdkGeneration': generation})


def refresh_dialogs(peer_ids=None):
    if peer_ids is not None:
        if isinstance(peer_ids, (str, bytes)):
            raise TypeError('peer_ids must be a sequence of peer IDs')
        targets = {int(peer) for peer in peer_ids}
    else:
        targets = None
    account = _dialog_account()
    with _lock:
        identities = {(account, peer) for peer in targets} if targets is not None else {
            key[1] for key in _dialog_cache if key[1][0] == account
        } | {
            state['dialog_identity'] for key, state in _states.items()
            if key[0] == 'dialog' and state.get('dialog_identity') is not None and state['dialog_identity'][0] == account
        }
        for identity in identities:
            _dialog_versions[identity] = _dialog_versions.get(identity, 0) + 1
        for key in list(_dialog_cache):
            if key[1] in identities:
                _dialog_cache.pop(key, None)
        bound = [(state['target'], state['controller'], state['dialog'], state['native_generation'])
                 for key, state in _states.items() if key[0] == 'dialog' and state['bound']
                 and state.get('dialog_identity') in identities]
    for target, controller, dialog, generation in bound:
        _event('dialog', {'event': 'bind', 'cell': target, 'controller': controller,
                          'dialog': dialog, 'sdkGeneration': generation})


def refresh_messages():
    global _message_epoch
    with _lock:
        _message_epoch += 1
        _message_cache.clear()
        bound = [state['payload']
                 for key, state in _states.items() if key[0] == 'message_cell' and state['bound']]
    for payload in bound:
        _event('message_cell', payload)


def trim_caches(critical=False):
    with _lock:
        if critical:
            _dialog_cache.clear()
            _message_cache.clear()
            _emoji_refresh_pending.clear()
        else:
            _dialog_cache.trim_to(_dialog_cache.budget // 2, _dialog_cache.limit // 2)
            _message_cache.trim_to(_message_cache.budget // 2, _message_cache.limit // 2)
        if critical:
            for key, state in _states.items():
                if key[0] == 'profile':
                    state['results'].clear()
                    state.pop('_applied_result', None)


class PlayerThemeHandle:
    def __init__(self, track_id, revision):
        self.track_id = str(track_id)
        self.revision = revision

    def remove(self):
        with _lock:
            if _player_theme_versions.get(self.track_id) != self.revision:
                return False
            _player_theme_versions.pop(self.track_id, None)
            _player_themes.pop(self.track_id, None)
        _publish_player_theme(self.track_id, {})
        return True


class PlayerTrackHandle:
    def __init__(self, callback, record, token):
        self.callback = callback
        self.record = record
        self.token = token

    def remove(self):
        with _lock:
            if self not in _player_track_handlers:
                return False
            _player_track_handlers.remove(self)
            if not _player_track_handlers:
                ui_bridge.set_sdk_observer('player', None)
        return True


def observe_player_tracks(callback):
    if not callable(callback):
        raise TypeError('Player track observer must be callable')
    handle = PlayerTrackHandle(callback, _core.current_plugin(), lifecycle.capture())
    with _lock:
        if not _player_track_handlers:
            ui_bridge.set_sdk_observer('player', _player_track_event)
        _player_track_handlers.append(handle)
    ui_bridge.retain_interest(ui_bridge.INTEREST_SDK_PLAYER)
    _core.add_cleanup(handle.remove)
    return handle


def _player_track_event(payload):
    if not isinstance(payload, dict):
        return
    track = dict(payload)
    for field in ('key', 'title', 'artist'):
        if not isinstance(track.get(field), str):
            return
    if len(track['key']) > 256 or len(track['title']) > 1024 or len(track['artist']) > 1024:
        return
    with _lock:
        handlers = tuple(_player_track_handlers)
    for handle in handlers:
        if not lifecycle.active(handle.token):
            continue
        try:
            with scope.plugin(handle.record):
                handle.callback(track)
        except Exception:
            from onegram import sink
            sink.report_exception('Player track observer')


def _publish_player_theme(track_id, style):
    port = ui_bridge.port()

    def apply():
        if hasattr(port, 'apply_player_theme'):
            port.apply_player_theme(track_id, style)
        elif port.available():
            from onegram import objc
            objc.ObjCClass('OGPluginSDKDecoration').send('setPlayerTheme:forTrack:',
                                                         objc.to_foundation(style), track_id)

    port.post_to_main(apply)


def player_theme(track_id='*', palette=None, lyrics_block=None):
    from onegram_sdk.ui._scene import Scene
    identifier = str(track_id)
    if not identifier or len(identifier) > 256:
        raise ValueError('invalid track identifier')
    style = {}
    if palette is not None:
        if not isinstance(palette, (list, tuple)) or not 1 <= len(palette) <= 4:
            raise ValueError('palette must contain 1–4 colors')
        for value in palette:
            if not isinstance(value, str) or len(value) != 7 or not value.startswith('#'):
                raise ValueError('invalid palette color')
            int(value[1:], 16)
        style['palette'] = list(palette)
    if lyrics_block is not None:
        if not isinstance(lyrics_block, dict):
            raise TypeError('lyrics_block must be a dictionary')
        scene = lyrics_block.get('scene')
        lines = lyrics_block.get('lines', [])
        if scene is not None:
            style['scene'] = (scene if isinstance(scene, Scene) else Scene(scene)).description
            if any(layer.get('kind') == 'spectrum' for layer in style['scene']['layers']):
                ui_bridge.retain_interest(ui_bridge.INTEREST_SDK_PLAYER_SPECTRUM)
        if not isinstance(lines, (list, tuple)) or len(lines) > 2000:
            raise ValueError('lyrics lines must be a bounded sequence')
        previous = -1.0
        parsed = []
        for item in lines:
            if not isinstance(item, dict):
                raise TypeError('lyrics line must be a dictionary')
            at, text = item.get('at'), item.get('text')
            if isinstance(at, bool) or not isinstance(at, (int, float)) or not math.isfinite(at) or at < previous or at < 0 or at > 86400:
                raise ValueError('lyrics times must be sorted finite seconds')
            if not isinstance(text, str) or len(text) > 1024:
                raise ValueError('invalid lyrics text')
            previous = at
            parsed.append({'at': float(at), 'text': text})
        style['lines'] = parsed
    with _lock:
        revision = next(_counter)
        _player_theme_versions[identifier] = revision
        _player_themes[identifier] = style
    _publish_player_theme(identifier, style)
    handle = PlayerThemeHandle(identifier, revision)
    _core.add_cleanup(handle.remove)
    return handle


def player_control(track_id, action, position=0.0):
    identifier = str(track_id)
    if not identifier or len(identifier) > 256:
        raise ValueError('invalid track identifier')
    if action not in ('toggle', 'play', 'pause', 'next', 'previous', 'seek'):
        raise ValueError('invalid player action')
    value = float(position)
    if not math.isfinite(value) or action == 'seek' and not 0 <= value <= 1:
        raise ValueError('seek position must be a finite fraction between 0 and 1')

    def run():
        from onegram import objc
        if not objc.available():
            raise _core.SDKError('Music controls require a native player')
        return bool(objc.ObjCClass('TGMusicPlayer').send(
            'pluginControlForTrack:action:position:', identifier, action, value))

    return _core.run_on_main(run)
