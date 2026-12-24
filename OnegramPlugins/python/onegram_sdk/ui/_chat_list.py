import itertools
import threading

from onegram import lifecycle, scope, sdk_ui
from onegram_sdk import _core


_lock = threading.RLock()
_counter = itertools.count(1)
_handles = {}
_epoch = 0
_kinds = frozenset(('header', 'bell', 'promo', 'pills', 'load'))
_docks = frozenset(('folders_right', 'folders_left', 'fab_above', 'fab_left'))


def _string(value, size):
    if not isinstance(value, str):
        raise TypeError('Chat list surface labels must be strings')
    return value[:size]


def _encode(kind, title, subtitle, badge, dock, items, labels=None):
    if kind not in _kinds:
        raise ValueError('Unknown chat list surface kind')
    if dock not in _docks:
        raise ValueError('Unknown chat list bell dock')
    if isinstance(badge, bool) or not isinstance(badge, int) or badge < 0:
        raise ValueError('Chat list badge must be a non-negative integer')
    result = {'kind': kind, 'title': _string(title, 72), 'subtitle': _string(subtitle, 240),
              'badge': min(badge, 9999), 'dock': dock}
    if kind == 'pills':
        if not isinstance(items, (tuple, list)) or len(items) > 8:
            raise ValueError('Chat list pills support up to eight entries')
        pills = []
        seen = set()
        for item in items:
            if not isinstance(item, dict):
                raise TypeError('A chat list pill must be a dictionary')
            identifier = _string(item.get('id'), 48)
            if not identifier or identifier in seen:
                raise ValueError('Chat list pills require distinct identifiers')
            seen.add(identifier)
            pill = {'id': identifier, 'title': _string(item.get('title'), 44)}
            if 'icon' in item:
                pill['icon'] = _string(item['icon'], 8)
            if 'colors' in item:
                colors = item['colors']
                if (not isinstance(colors, (list, tuple)) or len(colors) != 2 or
                        any(isinstance(color, bool) or not isinstance(color, int) or
                            color < -2147483648 or color > 4294967295 for color in colors)):
                    raise ValueError('Chat list pill colors must contain two 32-bit colors')
                pill['colors'] = [color & 0xffffff for color in colors]
            pills.append(pill)
        result['items'] = pills
    elif items:
        raise ValueError('Pills are only supported in a pill surface')
    if labels is not None:
        if kind != 'load' or not isinstance(labels, dict) or len(labels) > 12:
            raise ValueError('Only load surfaces support diagnostic labels')
        allowed = frozenset(('reset', 'copy', 'close', 'fps', 'average', 'peak',
                             'slow', 'run', 'intervals'))
        if any(not isinstance(key, str) or key not in allowed for key in labels):
            raise ValueError('Unknown chat list diagnostic label')
        result['labels'] = {key: _string(value, 144) for key, value in labels.items()}
    return result


def _publish():
    global _epoch
    with _lock:
        _epoch += 1
        epoch = _epoch
        descriptions = [dict(handle.description, id=handle.identifier)
                        for handle in _handles.values() if lifecycle.active(handle.token)]
    target = sdk_ui.port()
    if not hasattr(target, 'update_chat_list_surfaces') and not target.available():
        return

    def update():
        with _lock:
            if epoch != _epoch:
                return
        if hasattr(target, 'update_chat_list_surfaces'):
            target.update_chat_list_surfaces(descriptions)
        elif target.available():
            from onegram import objc
            objc.ObjCClass('OGPluginUIBridge').send('setChatListSurfaces:', objc.to_foundation(descriptions))

    try:
        target.post_to_main(update)
    except ModuleNotFoundError as error:
        if error.name != '_onegram':
            raise


class ChatListSurfaceHandle:
    def __init__(self, record, description, on_action):
        self.record = record
        self.token = lifecycle.capture()
        self.identifier = '%s:chat-list:%d' % (record.id, next(_counter))
        self.description = description
        self.on_action = on_action

    def update(self, **changes):
        with _lock:
            if _handles.get(self.identifier) is not self or not lifecycle.active(self.token):
                return False
            previous = self.description
            self.description = _encode(previous['kind'], changes.get('title', previous['title']),
                                       changes.get('subtitle', previous['subtitle']),
                                       changes.get('badge', previous['badge']),
                                       changes.get('dock', previous['dock']),
                                       changes.get('items', previous.get('items', ())),
                                       changes.get('labels', previous.get('labels')))
            if self.description == previous:
                return True
        _publish()
        return True

    def remove(self):
        with _lock:
            if _handles.pop(self.identifier, None) is None:
                return False
            if not _handles:
                sdk_ui.set_sdk_observer('sdk_chat_list_action', None)
        _publish()
        return True


def _action(payload):
    with _lock:
        handle = _handles.get(payload.get('id'))
    if handle is None or not lifecycle.active(handle.token):
        return
    action = payload.get('action')
    pill_action = isinstance(action, str) and action.startswith('pill:') and len(action) <= 53
    order = isinstance(action, str) and action.startswith('order:') and len(action.split(':')) == 3
    if order:
        _, pill_id, position = action.split(':')
        order = (bool(pill_id) and len(pill_id) <= 48 and 0 < len(position) <= 2 and
                 position.isascii() and position.isdigit() and int(position) < 8)
    if action not in ('tap', 'close', 'move', 'reset', 'copy', 'collapse') and not pill_action and not order:
        return
    if (pill_action or order) and handle.description['kind'] != 'pills':
        return
    if order and pill_id not in {item['id'] for item in handle.description['items']}:
        return
    if action == 'move' and payload.get('dock') not in _docks:
        return

    def deliver():
        if not lifecycle.active(handle.token):
            return
        with scope.plugin(handle.record):
            try:
                handle.on_action(action, payload.get('dock'))
            except Exception:
                handle.record.logger.exception('Chat list surface action failed')

    with scope.plugin(handle.record):
        _core.run_in_background(deliver)


def chat_list_surface(kind, title, on_action, subtitle='', badge=0, dock='folders_right', items=(), labels=None):
    if not callable(on_action):
        raise TypeError('Chat list surface action callback must be callable')
    description = _encode(kind, title, subtitle, badge, dock, items, labels)
    record = _core.current_plugin()
    handle = ChatListSurfaceHandle(record, description, on_action)
    with _lock:
        _handles[handle.identifier] = handle
    sdk_ui.set_sdk_observer('sdk_chat_list_action', _action)
    sdk_ui.retain_interest(sdk_ui.INTEREST_SDK_CHAT_LIST_SURFACES)
    _core.add_cleanup(handle.remove)
    _publish()
    return handle
