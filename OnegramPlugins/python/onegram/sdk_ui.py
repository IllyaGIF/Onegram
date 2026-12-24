import sys
import math
import threading
import weakref

from onegram import objc, sink

INTEREST_MESSAGE_CELLS = 1
INTEREST_PROFILE = 2
INTEREST_SETTINGS = 4
INTEREST_CONVERSATION = 8
INTEREST_BROWSER = 16
INTEREST_SEND_MESSAGES = 32
INTEREST_SDK_INPUT = 64
INTEREST_SDK_PROFILE = 128
INTEREST_SDK_DIALOG = 256
INTEREST_SERVICE_MESSAGES = 512
INTEREST_FLOATING = 1024
INTEREST_SDK_PLAYER = 2048
INTEREST_SDK_PROFILE_ACTION = 4096
INTEREST_SDK_CHAT_LIST_SURFACES = 8192
INTEREST_SDK_PLAYER_SPECTRUM = 16384
INTEREST_COMPAT_INPUT = 32768
INTEREST_SDK_PROFILE_EDIT = 65536
INTEREST_SDK_PROFILE_ROWS = INTEREST_SDK_PROFILE

_lock = threading.RLock()
_observers = {}
_owners = weakref.WeakKeyDictionary()
_port = None


def validate_native_description(description):
    stack = [(description, 0, False)]
    ancestors = set()
    remaining = 262144
    entries = 0
    while stack:
        value, depth, closing = stack.pop()
        if closing:
            ancestors.remove(id(value))
            continue
        entries += 1
        if entries > 16384 or depth > 16:
            raise ValueError('Native UI description exceeds structural limits')
        if isinstance(value, str):
            if len(value) > 65536 or '\x00' in value:
                raise ValueError('Native UI description contains an invalid string')
            remaining -= len(value.encode('utf-8'))
        elif value is None or isinstance(value, bool):
            remaining -= 1
        elif isinstance(value, int):
            if not -(1 << 63) <= value < (1 << 64):
                raise ValueError('Native UI description contains an oversized integer')
            remaining -= 8
        elif isinstance(value, float):
            if not math.isfinite(value):
                raise ValueError('Native UI description contains a non-finite number')
            remaining -= 8
        elif isinstance(value, (dict, list, tuple)):
            if id(value) in ancestors:
                raise ValueError('Native UI description contains a cycle')
            if len(value) > 4096:
                raise ValueError('Native UI description contains an oversized collection')
            ancestors.add(id(value))
            stack.append((value, depth, True))
            if isinstance(value, dict):
                for key, item in value.items():
                    if not isinstance(key, str) or len(key) > 256:
                        raise ValueError('Native UI description contains an invalid key')
                    stack.append((item, depth + 1, False))
                    stack.append((key, depth + 1, False))
            else:
                for item in value:
                    stack.append((item, depth + 1, False))
        else:
            raise TypeError('Native UI description contains an unsupported value')
        if remaining < 0:
            raise ValueError('Native UI description exceeds 256 KiB')
    return description


class NativePort:
    def available(self):
        from onegram.native import native_views
        return native_views.available()

    def post_to_main(self, function):
        objc.run_on_main(function)

    def native_identity(self, native):
        return getattr(native, 'pointer', None) or id(native)

    def publish_interest(self, mask):
        objc.ObjCClass('OGPluginUIBridge').send('setInterestMask:', int(mask))

    def dialog_id(self, controller):
        peer = int(objc.ObjCClass('OGPluginUIBridge').send('peerIdForConversationController:', controller))
        return int(objc.ObjCClass('TGPluginHost').send('dialogIdForPeerId:', peer)) if peer else 0

    def message(self, native, dialog_id):
        from onegram_sdk.telegram import Message
        identifier = int(native.send('mid'))
        content = native.send('text') if native.responds('text') else None
        caption = native.send('caption') if native.responds('caption') else None
        value = objc.to_python(content or caption) or ''
        return Message(identifier, value, dialog_id, native)

    def update_input_buttons(self, controller, buttons):
        objc.ObjCClass('OGPluginSDKInput').send('updateButtons:controller:', objc.to_foundation(buttons), controller)

    def apply_decoration(self, kind, controller, target, result):
        bridge = objc.ObjCClass('OGPluginSDKDecoration')
        encoded = objc.to_foundation(result)
        if kind == 'message_cell':
            bridge.send('applyMessage:toCell:controller:', encoded, target, controller)
        elif kind == 'dialog':
            bridge.send('applyDialog:toCell:', encoded, target)
        elif kind == 'profile':
            bridge.send('applyProfile:toController:', encoded, target)

    def configure_services(self, registrations):
        objc.ObjCClass('OGPluginSDKService').send('configure:', objc.to_foundation(registrations))

    def update_service(self, peer_id, message_id, description, version):
        objc.ObjCClass('OGPluginSDKService').send('updatePeer:message:description:version:',
                                               int(peer_id), int(message_id), objc.to_foundation(description), version)

    def invalidate_services(self):
        objc.ObjCClass('OGPluginSDKService').send('invalidate')

    def update_chat_list_surfaces(self, descriptions):
        objc.ObjCClass('OGPluginUIBridge').send('setChatListSurfaces:', objc.to_foundation(descriptions))


def port():
    bridge = sys.modules.get('onegram.ui_bridge')
    if bridge is not None:
        return bridge.port()
    global _port
    with _lock:
        if _port is None:
            _port = NativePort()
        return _port


def interest():
    with _lock:
        mask = 0
        for bits in _owners.values():
            mask |= bits
        return mask


def _refresh():
    bridge = sys.modules.get('onegram.ui_bridge')
    if bridge is not None:
        bridge.refresh_interest()
        return
    target = port()
    if target.available():
        try:
            target.publish_interest(interest())
        except Exception:
            sink.report_exception('SDK UI interest')


def retain_interest(bit):
    from onegram import scope
    record = scope.current_plugin()
    if record is None:
        return
    with _lock:
        previous = _owners.get(record, 0)
        if previous & bit:
            return
        _owners[record] = previous | bit
    if not previous:
        reference = weakref.ref(record)

        def release():
            owner = reference()
            if owner is not None:
                with _lock:
                    _owners.pop(owner, None)
            _refresh()

        record.add_cleanup(release)
    _refresh()


def set_sdk_observer(kind, callback):
    with _lock:
        if callback is None:
            _observers.pop(kind, None)
        else:
            _observers[kind] = callback


def observe(kind, payload):
    with _lock:
        callback = _observers.get(kind)
    if callback is not None:
        return callback(payload)
    return None


def dispatch(kind, payload):
    names = {'sdk_input': 'sdk_input', 'sdk_conversation': 'conversation',
             'sdk_profile': 'profile', 'sdk_dialog': 'dialog',
             'sdk_floating_conversation': 'sdk_floating_conversation',
             'sdk_floating_tap': 'sdk_floating_tap',
             'sdk_floating_position': 'sdk_floating_position',
             'sdk_chat_tag': 'chat_tag',
             'sdk_scene_dismiss': 'sdk_scene_dismiss',
             'sdk_profile_action': 'sdk_profile_action',
             'sdk_profile_edit': 'sdk_profile_edit',
             'sdk_chat_list_action': 'sdk_chat_list_action',
             'sdk_canvas': 'sdk_canvas',
             'conversation': 'conversation', 'message_cell': 'message_cell',
             'profile': 'profile'}
    names['service_message'] = 'service_message'
    observer = names.get(kind)
    if observer is not None:
        try:
            return observe(observer, payload or {})
        except Exception:
            sink.report_exception('SDK UI %s' % kind)
    return None
