import itertools
import re
import threading

from onegram import lifecycle, scope, sdk_ui as ui_bridge
from onegram_sdk import _core


_lock = threading.RLock()
_counter = itertools.count(1)
_buttons = {}
_transforms = []
_commands = {}
_controllers = {}
_controller_versions = {}
_command_pattern = re.compile(r'^/([A-Za-z][A-Za-z0-9_]*)(?:\s+(.*))?$', re.S)


class InputHandle:
    def __init__(self, record, token, kind, identifier):
        self.record = record
        self.token = token
        self.kind = kind
        self.identifier = identifier

    def remove(self):
        with _lock:
            if self.kind == 'button':
                existed = _buttons.pop(self.identifier, None) is not None
                controllers = list(_controllers.values())
                if not _buttons:
                    ui_bridge.set_sdk_observer('sdk_input', None)
                    ui_bridge.set_sdk_observer('conversation', None)
                    _controllers.clear()
                    _controller_versions.clear()
            elif self.kind == 'transform':
                existed = self in _transforms
                if existed:
                    _transforms.remove(self)
            else:
                existed = _commands.get(self.identifier) is self
                if existed:
                    del _commands[self.identifier]
        if self.kind == 'button' and existed:
            for controller in controllers:
                _refresh_buttons(controller)
        return existed


def input_button(icon, on_click):
    if not callable(on_click):
        raise TypeError('Input button callback must be callable')
    record = _core.current_plugin()
    token = lifecycle.capture()
    identifier = '%s:%d' % (record.id, next(_counter))
    handle = InputHandle(record, token, 'button', identifier)
    handle.icon = str(icon)
    handle.callback = on_click
    with _lock:
        if not _buttons:
            ui_bridge.set_sdk_observer('sdk_input', _clicked)
            ui_bridge.set_sdk_observer('conversation', _conversation)
        _buttons[identifier] = handle
    ui_bridge.retain_interest(ui_bridge.INTEREST_SDK_INPUT)
    _core.add_cleanup(handle.remove)
    return handle


def _conversation(payload):
    controller = payload.get('controller')
    if controller is None:
        return
    port = ui_bridge.port()
    phase = payload.get('phase')
    with _lock:
        key = port.native_identity(controller)
        _controller_versions[key] = _controller_versions.get(key, 0) + 1
        if len(_controller_versions) > 64:
            _controller_versions.pop(next(iter(_controller_versions)))
        if phase in ('destroy', 'hidden'):
            _controllers.pop(key, None)
        elif phase in ('create', 'resume', 'visible'):
            if len(_controllers) >= 8 and key not in _controllers:
                _controllers.pop(next(iter(_controllers)))
            _controllers[key] = controller
        else:
            return
    _refresh_buttons(controller, hide=phase in ('destroy', 'hidden'))


def _refresh_buttons(controller, hide=False):
    with _lock:
        buttons = [] if hide else [{'id': handle.identifier, 'icon': handle.icon} for handle in _buttons.values() if lifecycle.active(handle.token)]
    port = ui_bridge.port()
    key = port.native_identity(controller)
    with _lock:
        version = _controller_versions.get(key, 0)

    def apply():
        with _lock:
            if _controller_versions.get(key, 0) != version:
                return
        if hasattr(port, 'update_input_buttons'):
            port.update_input_buttons(controller, buttons)
        elif port.available():
            from onegram import objc
            objc.ObjCClass('OGPluginSDKInput').send('updateButtons:controller:', objc.to_foundation(buttons), controller)

    port.post_to_main(apply)


def _clicked(payload):
    with _lock:
        handle = _buttons.get(str(payload.get('id')))
    if handle is None or not lifecycle.active(handle.token):
        return
    with scope.plugin(handle.record):
        _core.run_in_background(handle.callback, payload.get('context') or {})


def transform_text(handler):
    if not callable(handler):
        raise TypeError('Text transformer must be callable')
    record = _core.current_plugin()
    handle = InputHandle(record, lifecycle.capture(), 'transform', next(_counter))
    handle.callback = handler
    with _lock:
        _transforms.append(handle)
    ui_bridge.retain_interest(ui_bridge.INTEREST_SEND_MESSAGES)
    _core.add_cleanup(handle.remove)
    return handle


def command(name, handler):
    if not isinstance(name, str) or not re.fullmatch('[A-Za-z][A-Za-z0-9_]*', name):
        raise ValueError('Command name must contain letters, digits and underscores')
    if not callable(handler):
        raise TypeError('Command handler must be callable')
    record = _core.current_plugin()
    handle = InputHandle(record, lifecycle.capture(), 'command', name.lower())
    handle.callback = handler
    with _lock:
        if handle.identifier in _commands:
            raise ValueError('Command /%s is already registered' % name)
        _commands[handle.identifier] = handle
    ui_bridge.retain_interest(ui_bridge.INTEREST_SEND_MESSAGES)
    _core.add_cleanup(handle.remove)
    return handle


def _has_processors():
    with _lock:
        return bool(_transforms or _commands)


def _process_outgoing(text):
    from onegram import execution
    with _lock:
        transforms = list(_transforms)
        commands = dict(_commands)
    value = str(text)
    for handle in transforms:
        if lifecycle.active(handle.token):
            with scope.plugin(handle.record):
                transformed = execution.invoke(handle.record, 'sdk_hook', handle.callback, value,
                                               timeout=execution.HOOK_TIMEOUT)
            if transformed is not None:
                if not isinstance(transformed, str):
                    raise TypeError('Text transformer must return str or None')
                value = transformed
    match = _command_pattern.fullmatch(value)
    if match:
        handle = commands.get(match.group(1).lower())
        if handle is not None and lifecycle.active(handle.token):
            with scope.plugin(handle.record):
                decision = execution.invoke(handle.record, 'sdk_hook', handle.callback, match.group(2) or '',
                                            timeout=execution.HOOK_TIMEOUT)
            if decision is True:
                return value, False
            if isinstance(decision, str):
                return decision, False
            return None, True
    return value, False
