import itertools
import threading

from onegram import lifecycle, objc, scope, sdk_ui
from onegram_sdk import _core
from onegram_sdk.ui._scene import Scene


_lock = threading.RLock()
_counter = itertools.count(1)
_buttons = {}
_views = {}
_chats = {}
_scenes = {}


def _identifier(record, kind):
    return '%s:%s:%d' % (record.id, kind, next(_counter))


def _native_remove(view):
    if view is not None:
        view.send('removeFromSuperview')


class FloatingHandle:
    def __init__(self, record, render, on_click, on_position, on_chat):
        self.record = record
        self.token = lifecycle.capture()
        self.identifier = _identifier(record, 'pet')
        self.render = render
        self.on_click = on_click
        self.on_position = on_position
        self.on_chat = on_chat

    def remove(self):
        with _lock:
            if _buttons.pop(self.identifier, None) is None:
                return False
            keys = [key for key in _views if key[0] == self.identifier]
            views = [_views.pop(key)['view'] for key in keys]
        for view in views:
            sdk_ui.port().post_to_main(lambda view=view: _native_remove(view))
        return True

    def refresh(self):
        with _lock:
            chats = list(_chats.values())
        for chat in chats:
            _conversation({'controller': chat['controller'], 'peerId': chat['peer'], 'phase': 'visible'})


class ChatSceneHandle:
    def __init__(self, record, peer, on_dismiss):
        self.record = record
        self.token = lifecycle.capture()
        self.peer = peer
        self.identifier = _identifier(record, 'scene')
        self.on_dismiss = on_dismiss
        self.view = None
        self.active = True

    def remove(self):
        with _lock:
            if not self.active:
                return
            self.active = False
            _scenes.pop(self.identifier, None)
            view = self.view
            self.view = None
        if view is not None:
            sdk_ui.port().post_to_main(lambda: _native_remove(view))


def _subscribe():
    sdk_ui.set_sdk_observer('sdk_floating_conversation', _conversation)
    sdk_ui.set_sdk_observer('sdk_floating_tap', _tap)
    sdk_ui.set_sdk_observer('sdk_floating_position', _position)
    sdk_ui.set_sdk_observer('sdk_scene_dismiss', _dismiss)
    sdk_ui.retain_interest(sdk_ui.INTEREST_FLOATING)


def chat_floating_button(render, on_click, on_position=None, on_chat=None):
    if not callable(render) or not callable(on_click) or on_position is not None and not callable(on_position) or on_chat is not None and not callable(on_chat):
        raise TypeError('Floating button requires a renderer, click callback and optional position callback')
    record = _core.current_plugin()
    handle = FloatingHandle(record, render, on_click, on_position, on_chat)
    with _lock:
        _buttons[handle.identifier] = handle
    _subscribe()
    _core.add_cleanup(handle.remove)
    return handle


def _conversation(payload):
    controller = payload.get('controller')
    if controller is None:
        return
    port = sdk_ui.port()
    key = port.native_identity(controller)
    phase = payload.get('phase')
    peer = int(payload.get('peerId') or 0)
    with _lock:
        old = _chats.get(key)
        version = (old['version'] if old else 0) + 1
        visible = phase in ('create', 'resume', 'visible') and peer > 0
        if visible:
            _chats[key] = {'controller': controller, 'peer': peer, 'version': version}
        else:
            _chats.pop(key, None)
        stale = [index for index in _views if index[1] == key]
        detached = [_views.pop(index)['view'] for index in stale]
        observers = list(_buttons.values())
        buttons = observers if visible else []
        active_peer = peer or old['peer'] if old else peer
        scenes = [scene for scene in _scenes.values() if scene.peer == active_peer] if not visible else []
    for view in detached:
        port.post_to_main(lambda view=view: _native_remove(view))
    for scene in scenes:
        scene.remove()
    for button in observers:
        if button.on_chat is not None and lifecycle.active(button.token):
            with scope.plugin(button.record):
                _core.run_in_background(button.on_chat, peer, phase)
    if not visible:
        return
    for button in buttons:
        if not lifecycle.active(button.token):
            continue

        def prepare(button=button):
            try:
                with scope.plugin(button.record):
                    data = button.render(peer)
                if not data:
                    return
                scene = data['scene']
                if not isinstance(scene, Scene):
                    scene = Scene(scene)
                size = max(48, min(128, float(data.get('size', 80))))
                position = data.get('position', (20, 250))
                if len(position) != 2 or not all(0 <= float(value) <= 4096 for value in position):
                    raise ValueError('Floating button position must contain two non-negative points')
                position = tuple(map(float, position))
            except Exception:
                button.record.logger.exception('Floating button failed')
                return

            def mount():
                with _lock:
                    current = _chats.get(key)
                    if current is None or current['version'] != version or button.identifier not in _buttons:
                        return
                if not port.available():
                    return
                native = objc.ObjCClass('OGPluginUIBridge').send(
                    'installFloatingScene:identifier:size:offsetX:offsetY:inController:',
                    objc.to_foundation(scene.description), button.identifier, size, position[0], position[1], controller)
                if native is None:
                    return
                with _lock:
                    if _chats.get(key) is not current:
                        _native_remove(native)
                        return
                    _views[(button.identifier, key)] = {'view': native, 'peer': peer}

            port.post_to_main(mount)

        with scope.plugin(button.record):
            _core.run_in_background(prepare)


def _tap(payload):
    identifier = payload.get('id')
    with _lock:
        handle = _buttons.get(identifier)
        entries = [item for (name, _), item in _views.items() if name == identifier]
    if handle is None or not lifecycle.active(handle.token) or not entries:
        return
    peer = entries[-1]['peer']
    with scope.plugin(handle.record):
        _core.run_in_background(handle.on_click, peer)


def _position(payload):
    with _lock:
        handle = _buttons.get(payload.get('id'))
    if handle is None or handle.on_position is None or not lifecycle.active(handle.token):
        return
    x, y = float(payload['x']), float(payload['y'])
    with scope.plugin(handle.record):
        _core.run_in_background(handle.on_position, x, y)


def _dismiss(payload):
    with _lock:
        handle = _scenes.get(payload.get('id'))
    if handle is None:
        return
    handle.remove()
    if lifecycle.active(handle.token) and handle.on_dismiss is not None:
        with scope.plugin(handle.record):
            _core.run_in_background(handle.on_dismiss)


def show_chat_scene(peer, scene, hint='', on_dismiss=None, on_unavailable=None):
    if not isinstance(scene, Scene):
        scene = Scene(scene)
    peer = int(peer)
    record = _core.current_plugin()
    with _lock:
        active = next((info for info in _chats.values() if info['peer'] == peer), None)
    if active is None or not sdk_ui.port().available():
        return None
    handle = ChatSceneHandle(record, peer, on_dismiss)
    with _lock:
        _scenes[handle.identifier] = handle
    _core.add_cleanup(handle.remove)

    def mount():
        with _lock:
            if not handle.active or not any(item is active for item in _chats.values()):
                handle.remove()
                if on_unavailable is not None:
                    with scope.plugin(record):
                        _core.run_in_background(on_unavailable)
                return
        view = objc.ObjCClass('OGPluginUIBridge').send(
            'presentScene:identifier:hint:inController:',
            objc.to_foundation(scene.description), handle.identifier, hint, active['controller'])
        with _lock:
            if handle.active:
                handle.view = view
            elif view is not None:
                _native_remove(view)
        if view is None:
            handle.remove()
            if on_unavailable is not None:
                with scope.plugin(record):
                    _core.run_in_background(on_unavailable)
    sdk_ui.port().post_to_main(mount)
    return handle
