import itertools
import os
import threading
from dataclasses import asdict, dataclass, field

from onegram import lifecycle, scope, sdk_ui as ui_bridge
from onegram_sdk import _core


@dataclass(frozen=True)
class ServiceButton:
    identifier: str
    title: str


@dataclass(frozen=True)
class ServiceCell:
    title: str
    subtitle: str = None
    hint: str = None
    buttons: tuple = field(default_factory=tuple)
    emoji: str = None
    document_id: int = None
    style: str = 'system'
    document_path: str = None
    document_format: str = None


_lock = threading.RLock()
_counter = itertools.count(1)
_handlers = []
_cache = {}


def _on_main(port, callback):
    try:
        port.post_to_main(callback)
    except ModuleNotFoundError as error:
        if error.name != '_onegram':
            raise


def _encode(cell):
    if cell is None:
        return None
    if isinstance(cell, ServiceCell):
        result = asdict(cell)
    elif isinstance(cell, dict):
        result = dict(cell)
    else:
        raise TypeError('Service description must be a ServiceCell or dictionary')
    if not isinstance(result.get('title'), str) or not result['title']:
        raise ValueError('Service description requires a title')
    if result.get('style', 'system') not in ('system', 'gift'):
        raise ValueError('Unsupported service cell style')
    buttons = []
    for button in result.get('buttons') or ():
        if isinstance(button, ServiceButton):
            button = asdict(button)
        if not isinstance(button, dict) or not isinstance(button.get('identifier'), str) or not isinstance(button.get('title'), str):
            raise ValueError('Invalid service button')
        buttons.append({'identifier': button['identifier'], 'title': button['title']})
    if len(buttons) > 2:
        raise ValueError('Service cells support at most two buttons')
    result['buttons'] = buttons
    if result.get('document_id') is not None:
        result['document_id'] = int(result['document_id'])
    if result.get('document_path') is not None:
        path = os.path.abspath(os.fspath(result['document_path']))
        extension = os.path.splitext(path)[1].lower().lstrip('.')
        if (not os.path.isfile(path) or os.path.getsize(path) > 4 * 1024 * 1024 or
                extension not in ('tgs', 'webm', 'png', 'webp', 'jpg', 'jpeg') or
                (result.get('document_format') or extension) != extension or
                not result.get('document_id')):
            raise ValueError('Invalid local service emoji document')
        result['document_path'] = path
        result['document_format'] = extension
    else:
        result.pop('document_path', None)
        result.pop('document_format', None)
    return result


def _publish():
    with _lock:
        active = [dict({'prefix': handle.prefix, 'version': handle.version},
                       **({'suffix': handle.suffix} if handle.suffix else {}))
                  for handle in sorted(_handlers, key=lambda item: -len(item.prefix) - len(item.suffix or ''))
                  if lifecycle.active(handle.token)]
    port = ui_bridge.port()
    if not hasattr(port, 'configure_services') and not port.available():
        return
    def configure():
        if hasattr(port, 'configure_services'):
            port.configure_services(active)
        elif port.available():
            from onegram import objc
            objc.ObjCClass('OGPluginSDKService').send('configure:', objc.to_foundation(active))
    _on_main(port, configure)


class ServiceHandle:
    def __init__(self, prefix, version, resolver, on_action, record, suffix=None):
        self.prefix = prefix
        self.suffix = suffix
        self.version = str(version)
        self.resolver = resolver
        self.on_action = on_action
        self.record = record
        self.token = lifecycle.capture()
        self.identifier = next(_counter)

    def remove(self):
        with _lock:
            if self not in _handlers:
                return False
            _handlers.remove(self)
            _cache.clear()
            if not _handlers:
                ui_bridge.set_sdk_observer('service_message', None)
        _publish()
        return True

    def update(self, peer_id, message_id, cell):
        with _lock:
            if self not in _handlers or not lifecycle.active(self.token):
                return False
        description = _encode(cell)
        with _lock:
            for key in list(_cache):
                if key[0] == self.identifier and key[1] == int(peer_id) and key[2] == int(message_id):
                    _cache[key] = description
        port = ui_bridge.port()
        if not hasattr(port, 'update_service') and not port.available():
            return True
        def publish():
            if hasattr(port, 'update_service'):
                port.update_service(int(peer_id), int(message_id), description, self.version)
            elif port.available():
                from onegram import objc
                objc.ObjCClass('OGPluginSDKService').send('updatePeer:message:description:version:',
                                                       int(peer_id), int(message_id), objc.to_foundation(description), self.version)
        _on_main(port, publish)
        return True

    def invalidate(self):
        with _lock:
            if self not in _handlers or not lifecycle.active(self.token):
                return False
            for key in list(_cache):
                if key[0] == self.identifier:
                    del _cache[key]
        port = ui_bridge.port()
        if not hasattr(port, 'invalidate_services') and not port.available():
            return True
        def clear():
            if hasattr(port, 'invalidate_services'):
                port.invalidate_services()
            elif port.available():
                from onegram import objc
                objc.ObjCClass('OGPluginSDKService').send('invalidate')
        _on_main(port, clear)
        return True


def service_messages(prefix, resolve, on_action=None, version='1', *, suffix=None):
    if (not isinstance(prefix, str) or not isinstance(suffix, (str, type(None))) or
            not (prefix or suffix) or not callable(resolve)):
        raise ValueError('A nonempty prefix or suffix and a resolver are required')
    if on_action is not None and not callable(on_action):
        raise TypeError('Service action handler must be callable')
    handle = ServiceHandle(prefix, version, resolve, on_action, _core.current_plugin(), suffix)
    with _lock:
        if any(entry.prefix == prefix and entry.suffix == suffix for entry in _handlers):
            raise ValueError('Service matcher is already registered')
        if not _handlers:
            ui_bridge.set_sdk_observer('service_message', _event)
        _handlers.append(handle)
        _cache.clear()
    ui_bridge.retain_interest(ui_bridge.INTEREST_SERVICE_MESSAGES)
    _core.add_cleanup(handle.remove)
    _publish()
    return handle


def _event(payload):
    kind = payload.get('event')
    message = payload.get('message') or {}
    text = message.get('text') or ''
    with _lock:
        handlers = [handle for handle in sorted(_handlers, key=lambda item: -len(item.prefix) - len(item.suffix or ''))
                    if text.startswith(handle.prefix) and (not handle.suffix or text.endswith(handle.suffix))
                    and lifecycle.active(handle.token)]
    if kind == 'resolve':
        for handle in handlers:
            key = (handle.identifier, int(message.get('peer_id') or 0), int(message.get('message_id') or 0),
                   handle.version, text, bool(message.get('outgoing')), bool(message.get('has_document')))
            with _lock:
                if key in _cache:
                    return _cache[key]
            try:
                with scope.plugin(handle.record):
                    result = _encode(handle.resolver(message))
            except Exception:
                handle.record.logger.exception('Service message resolution failed')
                continue
            with _lock:
                if handle in _handlers and lifecycle.active(handle.token):
                    if len(_cache) >= 2048:
                        _cache.clear()
                    _cache[key] = result
                    return result
        return None
    if kind == 'action':
        identifier = payload.get('identifier')
        for handle in handlers:
            if handle.on_action is None:
                continue

            def execute(handle=handle):
                if not lifecycle.active(handle.token):
                    return
                try:
                    with scope.plugin(handle.record):
                        handle.on_action(message, identifier, handle)
                except Exception:
                    handle.record.logger.exception('Service message action failed')

            with scope.plugin(handle.record):
                _core.run_in_background(execute)
            return {'accepted': True}
    return None
