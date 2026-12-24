import importlib
import threading
import weakref

from onegram import events, objc, sdk_ui, sink
from onegram.hook_bridges import NATIVE_METHOD_BRIDGES, is_bridged

INTEREST_MESSAGE_CELLS = 1
INTEREST_PROFILE = 2
INTEREST_SETTINGS = 4
INTEREST_CONVERSATION = 8
INTEREST_BROWSER = 16
INTEREST_SEND_MESSAGES = 32
INTEREST_SDK_INPUT = 64
INTEREST_SDK_PROFILE = 128
INTEREST_SDK_DIALOG = 256
INTEREST_COMPAT_INPUT = 32768
INTEREST_DIALOGS = 262144
INTEREST_CHAT_HEADER = 524288
INTEREST_PLAYBACK = 1048576
INTEREST_PLAYER_MENU = 2097152
INTEREST_INTENT = 4194304
INTEREST_NOTIFICATIONS = 8388608
INTEREST_INPUT_PANEL = 16777216
INTEREST_TRANSLATION = 33554432
INTEREST_CALLS = 67108864
INTEREST_DOCUMENTS = 134217728
INTEREST_GIFT_SHEETS = 131072
INTEREST_SELECTION = 268435456
INTEREST_INPUT_LINES = 536870912
INTEREST_PREVIEW_MENU = 1073741824

CONVERSATION_CREATE = 'create'
CONVERSATION_RESUME = 'resume'
CONVERSATION_VISIBLE = 'visible'
CONVERSATION_PAUSE = 'pause'
CONVERSATION_HIDDEN = 'hidden'
CONVERSATION_DESTROY = 'destroy'

COLLAPSE_TOP = 1
COLLAPSE_BOTTOM = 2

_lock = threading.RLock()
_state = {'port': None, 'interest': 0, 'demand': 0, 'published': None, 'synchronous': {}, 'synchronous_published': 0}
_activities = {}
_screen_data = {}
_interest_classes = []
_interest_members = []
_reference_owners = weakref.WeakKeyDictionary()
_conversation_module = 'onegram.emulation.telegram_chat'
_interest_modules = ((INTEREST_CONVERSATION, _conversation_module),
                     (INTEREST_PROFILE, 'onegram.emulation.telegram_profile'),
                     (INTEREST_SETTINGS, 'onegram.emulation.telegram_settings'),
                     (INTEREST_DIALOGS, 'onegram.emulation.telegram_dialogs'))
_scheduled_modules = set()
_ready_modules = set()
_synchronous_members = {
    'org.telegram.ui.Cells.ChatMessageCell': (INTEREST_MESSAGE_CELLS, frozenset(('setMessageObject', 'setMessageObjectInternal', 'setMessageContent'))),
    'org.telegram.ui.ChatActivity': (INTEREST_CONVERSATION, frozenset(('createView',))),
    'org.telegram.ui.ProfileActivity': (INTEREST_PROFILE, frozenset(('createView',))),
    'org.telegram.ui.SettingsActivity': (INTEREST_SETTINGS, frozenset(('createView',))),
    'org.telegram.ui.DialogsActivity': (INTEREST_DIALOGS, frozenset(('createView',))),
    'org.telegram.ui.Components.ChatAvatarContainer': (INTEREST_CHAT_HEADER, frozenset(('updateSubtitle', 'onAvatarClick', 'openProfile'))),
}

class NativePort(object):
    BRIDGE_CLASS = 'OGPluginUIBridge'

    def available(self):
        from onegram.native import native_views
        return native_views.available()

    def _bridge(self):
        return objc.ObjCClass(self.BRIDGE_CLASS)

    def scale(self):
        from onegram.native import native_views
        if _state.get('screen_scale') is not None:
            return _state['screen_scale']
        return native_views.scale()

    def on_main(self):
        return objc.is_main_thread()

    def call_on_main(self, function):
        if objc.is_main_thread():
            return function()
        self.post_to_main(function)
        return None

    def post_to_main(self, function):
        objc.run_on_main(function)

    def publish_interest(self, mask):
        self._bridge().send('setInterestMask:', int(mask))

    def publish_synchronous(self, mask, changed):
        self._bridge().send('setSynchronousMask:changed:', int(mask), int(changed))

    def track_conversation(self, controller):
        self._bridge().send('trackConversationController:', controller)

    def untrack_conversation(self, controller):
        self._bridge().send('untrackConversationController:', controller)

    def apply_cell_state(self, controller, cell, state):
        self._bridge().send('applyMessageCellState:toCell:controller:', objc.to_foundation(state), cell, controller)

    def dialog_id(self, controller):
        from onegram.emulation import telegram_core
        snapshot = _screen_data.get(self.native_identity(controller), {})
        peer = int(snapshot.get('peerId') or 0)
        if not peer and self.on_main():
            peer = int(self._bridge().send('peerIdForConversationController:', controller))
        return telegram_core.dialog_id_for_peer(peer) if peer else 0

    def profile_dialog_id(self, controller):
        from onegram.emulation import telegram_core
        snapshot = _screen_data.get(self.native_identity(controller), {})
        peer = int(snapshot.get('peer') or 0)
        if not peer and self.on_main():
            peer = int(self._bridge().send('peerIdForProfileController:', controller))
        return telegram_core.dialog_id_for_peer(peer) if peer else 0

    def conversation_messages(self, controller):
        snapshot = _screen_data.get(self.native_identity(controller), {})
        if 'messages' in snapshot:
            return snapshot['messages']
        if not self.on_main():
            return []
        values = self._bridge().send('messagesForConversationController:', controller)
        if values is None:
            return []
        return [values.send('objectAtIndex:', index) for index in range(values.send('count'))]

    def visible_cells(self, controller):
        values = self._bridge().send('visibleMessageCellsForConversationController:', controller)
        return objc.to_python(values) or []

    def native_identity(self, native):
        return getattr(native, 'pointer', None) or id(native)

    def message(self, native, dialog_id):
        from onegram.emulation import telegram_bridge
        return telegram_bridge.message_from_native(native, dialog_id)

    def input_frame(self, controller):
        snapshot = _screen_data.get(self.native_identity(controller), {})
        if 'inputFrame' in snapshot:
            return tuple(snapshot['inputFrame'])
        return tuple(objc.to_python(self._bridge().send('inputFrameForConversationController:', controller)) or (0.0, 0.0, 0.0, 0.0))

    def view_size(self, controller):
        snapshot = _screen_data.get(self.native_identity(controller), {})
        if 'viewport' in snapshot:
            return tuple(snapshot['viewport'])
        bounds = controller.send('view').send('bounds')
        return float(bounds.size.width), float(bounds.size.height)

    def input_text(self, controller):
        if not self.on_main():
            return objc.to_python(self._bridge().send('inputTextSnapshotForController:', controller)) or ''
        if not controller.responds('inputText'):
            return ''
        return objc.to_python(controller.send('inputText')) or ''

    def set_input_text(self, controller, text):
        value = str(text)
        controller.send('setInputText:replace:selectRange:', objc.ns_string(value), True, objc.NSRange(len(value), 0))

    def open_keyboard(self, controller):
        controller.send('openKeyboard')

    def close_keyboard(self, controller):
        controller.send('view').send('endEditing:', True)

    def keyboard_visible(self, controller):
        from onegram.native import native_views
        return native_views.keyboard_visible()

    def scroll_to_message(self, controller, message_id, peer_id, animated):
        controller.send('scrollToMessage:peerId:sourceMessageId:animated:', int(message_id), int(peer_id), 0, bool(animated))

    def scroll_by(self, controller, dx_points, dy_points, animated):
        self._bridge().send('scrollConversationController:byX:y:animated:', controller, float(dx_points), float(dy_points), bool(animated))

    def set_message_selected(self, controller, message_id, peer_id, selected):
        self._bridge().send('setMessage:peerId:selected:inConversationController:', int(message_id), int(peer_id), bool(selected), controller)

    def leave_selection(self, controller):
        self._bridge().send('leaveSelectionInConversationController:', controller)

    def search_messages(self, controller, text):
        self._bridge().send('searchText:inConversationController:', objc.ns_string(str(text)), controller)

    def set_input_line_limit(self, controller, limit):
        self._bridge().send('setInputLineLimit:inConversationController:', int(limit), controller)

    def update_gift_sheet(self, token, rows):
        self._bridge().send('updateGiftSheet:rows:', objc.ns_string(token), objc.to_foundation(rows))

    def dismiss_gift_sheet(self, token):
        self._bridge().send('dismissGiftSheet:', objc.ns_string(token))

    def dismiss_preview_menu(self):
        self._bridge().send('dismissPreviewMenu')

    def open_member_rights(self, peer_id, user_id, banned):
        return bool(self._bridge().send('openMemberRightsForPeerId:userId:banned:', int(peer_id), int(user_id), bool(banned)))

    def apply_header_subtitle(self, controller, text):
        self._bridge().send('applyHeaderSubtitle:controller:', None if text is None else objc.ns_string(str(text)), controller)

    def open_proxy_settings(self):
        from onegram.emulation.telegram_ui import _navigation_controller
        navigation = _navigation_controller()
        if navigation is not None:
            navigation.send('pushViewController:animated:', objc.ObjCClass('TGProxySetupController').send('alloc').send('init'), True)

    def open_chat_profile(self, controller):
        self._bridge().send('openProfileForConversationController:', controller)

    def open_conversation(self, dialog_id, message_id=0, open_media=False):
        if not self.on_main():
            self.post_to_main(lambda: self.open_conversation(dialog_id, message_id, open_media))
            return
        from onegram.emulation import telegram_core
        peer = telegram_core.peer_id_for_dialog(dialog_id)
        manager = objc.ObjCClass('TGInterfaceManager').send('instance')
        if message_id:
            at_message = objc.to_foundation({'mid': int(message_id), 'peerId': peer, 'openMedia': bool(open_media)})
            manager.send('navigateToConversationWithId:conversation:performActions:atMessage:clearStack:openKeyboard:canOpenKeyboardWhileInTransition:animated:', peer, None, None, at_message, False, False, False, True)
        else:
            manager.send('navigateToConversationWithId:conversation:', peer, None)

    def open_topic(self, dialog_id, topic_id, top_message_id=0, title=None, message_id=0):
        if not self.on_main():
            self.post_to_main(lambda: self.open_topic(dialog_id, topic_id, top_message_id, title, message_id))
            return
        from onegram.emulation import telegram_core
        peer = telegram_core.peer_id_for_dialog(dialog_id)
        actions = {'ios6SkipForumTopics': True, 'ios6ForumTopicId': int(topic_id)}
        if top_message_id:
            actions['ios6ForumTopicTopMessageId'] = int(top_message_id)
        if title:
            actions['ios6ForumTopicTitle'] = str(title)
        at_message = objc.to_foundation({'mid': int(message_id), 'peerId': peer}) if message_id else None
        objc.ObjCClass('TGInterfaceManager').send('instance').send(
            'navigateToConversationWithId:conversation:performActions:atMessage:clearStack:openKeyboard:canOpenKeyboardWhileInTransition:animated:',
            peer, None, objc.to_foundation(actions), at_message, False, False, False, True)

    def open_chat_info(self, peer_id):
        if not self.on_main():
            self.post_to_main(lambda: self.open_chat_info(peer_id))
            return
        from onegram.emulation import telegram_core
        from onegram.emulation.telegram_ui import _navigation_controller
        conversation = telegram_core.conversation(peer_id)
        navigation = _navigation_controller()
        if conversation is None or navigation is None:
            return
        if not conversation.send('isChannel'):
            controller = objc.ObjCClass('TGGroupInfoController').send('alloc').send('initWithConversationId:', int(peer_id))
        else:
            name = 'TGChannelGroupInfoController' if conversation.send('isChannelGroup') else 'TGChannelInfoController'
            controller = objc.ObjCClass(name).send('alloc').send('initWithPeerId:', int(peer_id))
        navigation.send('pushViewController:animated:', controller, True)

    def start_call(self, peer_id, video):
        if not self.on_main():
            self.post_to_main(lambda: self.start_call(peer_id, video))
            return
        objc.ObjCClass('TGInterfaceManager').send('instance').send('callPeerWithId:video:completion:', int(peer_id), bool(video), None)

    def start_group_call(self, peer_id):
        if not self.on_main():
            self.post_to_main(lambda: self.start_group_call(peer_id))
            return
        objc.ObjCClass('TGInterfaceManager').send('instance').send('startGroupCallForPeerId:', int(peer_id))

    def open_user_profile(self, user_id):
        if not self.on_main():
            self.post_to_main(lambda: self.open_user_profile(user_id))
            return
        objc.ObjCClass('TGInterfaceManager').send('instance').send('navigateToProfileOfUser:', int(user_id))

    def show_qr_code(self, controller, text, title):
        if not self.on_main():
            self.post_to_main(lambda: self.show_qr_code(controller, text, title))
            return
        self._bridge().send('showQRCodeForText:title:inController:', objc.ns_string(text), objc.ns_string(title), controller)

    def profile_notifications(self, controller):
        self.post_to_main(lambda: controller.send('notificationsPressed'))

    def capture_profile_navigation(self, controller):
        item = controller.send('navigationItem')
        plural = item.responds('rightBarButtonItems')
        return {'title': item.send('title'), 'title_view': item.send('titleView'), 'left': item.send('leftBarButtonItem'), 'right': item.send('rightBarButtonItems' if plural else 'rightBarButtonItem'), 'plural': plural}

    def restore_profile_navigation(self, controller, state):
        item = controller.send('navigationItem')
        item.send('setTitle:', state['title'])
        item.send('setTitleView:', state['title_view'])
        item.send('setLeftBarButtonItem:', state['left'])
        item.send('setRightBarButtonItems:' if state['plural'] else 'setRightBarButtonItem:', state['right'])

    def host_overlay(self, controller, root):
        from onegram.native import native_views
        host = native_views.AndroidHost(root, native_views.AndroidHost.EXACT)
        host.touch_mode = native_views.AndroidHost.TOUCH_CONTENT
        self._bridge().send('installOverlayView:inController:', host.native, controller)
        return host


def port():
    with _lock:
        if _state['port'] is None:
            _state['port'] = NativePort()
        return _state['port']


def install_port(value):
    with _lock:
        _state['port'] = value
        _state['published'] = None
        _state['synchronous'] = {}
        _state['synchronous_published'] = 0
    refresh_interest()


def _member_hooks_changed(member):
    refresh_interest()


def register_interest_class(cls, bit):
    with _lock:
        _interest_classes.append((cls, bit))
    type.__setattr__(cls, '_java_hooks_changed', staticmethod(_member_hooks_changed))


def register_interest_members(cls, names, bit):
    with _lock:
        _interest_members.append((cls, frozenset(names), bit))
    type.__setattr__(cls, '_java_hooks_changed', staticmethod(_member_hooks_changed))


def _hooked_mask():
    from onegram import xposed
    mask = 0
    for cls, names, bit in list(_interest_members):
        if mask & bit:
            continue
        for member in tuple(cls.__dict__.get('__java_methods__', ())) + tuple(cls.__dict__.get('__java_constructors__', ())):
            if member.name in names and xposed.has_hooks(member):
                mask |= bit
                break
    for cls, bit in list(_interest_classes):
        if mask & bit:
            continue
        for member in tuple(cls.__dict__.get('__java_methods__', ())) + tuple(cls.__dict__.get('__java_constructors__', ())):
            if xposed.has_hooks(member):
                mask |= bit
                break
    return mask


def _hooked_synchronous():
    from onegram import xposed
    hooks = {}
    for cls, _ in list(_interest_classes):
        target = _synchronous_members.get(cls.__javaclass__.getName())
        if target is None:
            continue
        bit, names = target
        identities = frozenset()
        for member in cls.__dict__.get('__java_methods__', ()):
            if member.name in names:
                identities |= xposed.hook_identities(member)
        if identities:
            hooks[bit] = hooks.get(bit, frozenset()) | identities
    return hooks


def _load_interest_module(module):
    try:
        importlib.import_module(module)
    except Exception:
        sink.report_exception('UI bridge module import %s' % module)
        return
    with _lock:
        _ready_modules.add(module)
    refresh_interest()


def _queue_interest_modules(modules):
    if not modules:
        return
    from onegram import runtime
    for module in modules:
        runtime.run_on_plugins_queue(lambda module=module: _load_interest_module(module))


def prepare_conversation():
    with _lock:
        if _conversation_module in _scheduled_modules:
            return
        _scheduled_modules.add(_conversation_module)
    _queue_interest_modules((_conversation_module,))


def refresh_interest():
    with _lock:
        hooked = _hooked_mask()
        mask = hooked | _state['demand'] | sdk_ui.interest()
        for bits in _reference_owners.values():
            mask |= bits
        if hooked & (INTEREST_MESSAGE_CELLS | INTEREST_CHAT_HEADER | INTEREST_INPUT_PANEL):
            mask |= INTEREST_CONVERSATION
        if hooked & INTEREST_INPUT_PANEL:
            mask |= INTEREST_COMPAT_INPUT
        previous_interest = _state['interest']
        _state['interest'] = mask
        pending = 0
        preload = []
        for bit, module in _interest_modules:
            if mask & bit and module not in _ready_modules:
                pending |= bit
                if module not in _scheduled_modules:
                    _scheduled_modules.add(module)
                    preload.append(module)
        if pending & INTEREST_CONVERSATION:
            pending |= INTEREST_MESSAGE_CELLS | INTEREST_CHAT_HEADER
        published = mask & ~pending
        previous = _state['published']
        changed = previous != published
        _state['published'] = published
        hooks = _hooked_synchronous()
        previous_hooks = _state['synchronous']
        revised = 0
        synchronous = 0
        for bit in set(hooks) | set(previous_hooks):
            if hooks.get(bit) != previous_hooks.get(bit):
                revised |= bit
            if bit in hooks:
                synchronous |= bit
        synchronous &= published
        _state['synchronous'] = hooks
        synchronous_changed = revised != 0 or synchronous != _state['synchronous_published']
        _state['synchronous_published'] = synchronous
        target = _state['port'] or NativePort()
    if previous_interest & INTEREST_CONVERSATION and not mask & INTEREST_CONVERSATION:
        target.post_to_main(_release_conversations) if target.available() else _release_conversations()
    if previous_interest & INTEREST_PROFILE and not mask & INTEREST_PROFILE:
        if target.available():
            target.post_to_main(_release_profiles)
        else:
            _release_profiles()
    if previous_interest & INTEREST_SETTINGS and not mask & INTEREST_SETTINGS:
        target.post_to_main(_release_settings) if target.available() else _release_settings()
    if previous_interest & INTEREST_DIALOGS and not mask & INTEREST_DIALOGS:
        target.post_to_main(_release_dialogs) if target.available() else _release_dialogs()
    if changed and target.available():
        try:
            target.publish_interest(published)
        except Exception:
            sink.report_exception('UI bridge interest')
    if synchronous_changed and target.available():
        try:
            target.publish_synchronous(synchronous, revised)
        except Exception:
            sink.report_exception('UI bridge synchronous hooks')
    _queue_interest_modules(preload)


def _release_conversations():
    if wants(INTEREST_CONVERSATION):
        return
    with _lock:
        conversations = [(key, activity) for key, activity in _activities.items() if activity._bridge_surface == 'conversation' and not getattr(activity, '_bridge_tracked', False)]
        for key, _ in conversations:
            _activities.pop(key, None)
    for _, activity in conversations:
        if activity._created:
            activity._native_destroy()



def _release_profiles():
    if wants(INTEREST_PROFILE):
        return
    with _lock:
        profiles = [(key, activity) for key, activity in _activities.items() if activity._bridge_surface == 'profile']
        for key, _ in profiles:
            _activities.pop(key, None)
    for _, activity in profiles:
        if activity._created:
            activity._native_destroy()


def _release_settings():
    if wants(INTEREST_SETTINGS):
        return
    with _lock:
        settings = [(key, activity) for key, activity in _activities.items() if activity._bridge_surface == 'settings']
        for key, _ in settings:
            _activities.pop(key, None)
    for _, activity in settings:
        if activity._created:
            activity._native_destroy()


def _release_dialogs():
    if wants(INTEREST_DIALOGS):
        return
    with _lock:
        dialogs = [(key, activity) for key, activity in _activities.items() if activity._bridge_surface == 'dialogs']
        for key, _ in dialogs:
            _activities.pop(key, None)
    for _, activity in dialogs:
        if activity._created:
            activity._native_destroy()


def _class_interest(name):
    for class_name, bit in (('org.telegram.ui.ChatActivity', INTEREST_CONVERSATION),
                            ('org.telegram.ui.ProfileActivity', INTEREST_PROFILE),
                            ('org.telegram.ui.SettingsActivity', INTEREST_SETTINGS),
                            ('org.telegram.ui.DialogsActivity', INTEREST_DIALOGS)):
        if name == class_name or name.startswith(class_name + '$') or name.startswith(class_name + '.'):
            return bit
    return 0


def note_class_reference(name):
    bit = _class_interest(name)
    if not bit:
        return
    retain_interest(bit)


def retain_interest(bit):
    from onegram import scope
    record = scope.current_plugin()
    if record is None:
        return
    with _lock:
        previous = _reference_owners.get(record, 0)
        if previous & bit:
            return
        _reference_owners[record] = previous | bit
    if not previous:
        reference = weakref.ref(record)
        def release():
            owner = reference()
            if owner is not None:
                with _lock:
                    _reference_owners.pop(owner, None)
            refresh_interest()
        record.add_cleanup(release)
    refresh_interest()


def set_sdk_observer(kind, callback):
    sdk_ui.set_sdk_observer(kind, callback)


def _sdk_event(kind, payload):
    sdk_ui.observe(kind, payload)


def demand(bit):
    with _lock:
        if _state['demand'] & bit:
            return
        _state['demand'] |= bit
    refresh_interest()


def interest():
    with _lock:
        return _state['interest']


def wants(bit):
    return bool(interest() & bit)


def _key(controller):
    return port().native_identity(controller)


def screen_info(controller):
    with _lock:
        return dict(_screen_data.get(_key(controller), {}))


def _conversation_factory(controller):
    from onegram.emulation.telegram_chat import ChatActivity
    return ChatActivity._attach_native(controller)


def profile_factory(controller):
    from onegram.emulation.telegram_profile import ProfileActivity
    return ProfileActivity._attach_native(controller, port().profile_dialog_id(controller))


def settings_factory(controller):
    from onegram.emulation.telegram_settings import SettingsActivity
    return SettingsActivity._attach_native(controller)


def dialogs_factory(controller):
    from onegram.emulation.telegram_dialogs import DialogsActivity
    return DialogsActivity._attach_native(controller)


def activity_for(controller, create=False, factory=_conversation_factory):
    if controller is None:
        return None
    key = _key(controller)
    with _lock:
        existing = _activities.get(key)
    if existing is not None or not create:
        return existing
    activity = factory(controller)
    if activity is None:
        return None
    with _lock:
        _activities[key] = activity
    return activity


def track_conversation(controller):
    activity = activity_for(controller)
    if activity is None or getattr(activity, '_bridge_tracked', False):
        return
    port().track_conversation(controller)
    activity._bridge_tracked = True


def _forget(controller):
    with _lock:
        activity = _activities.pop(_key(controller), None)
        _screen_data.pop(_key(controller), None)
    if activity is not None and getattr(activity, '_bridge_tracked', False):
        port().untrack_conversation(controller)


def conversation_event(payload, factory=_conversation_factory, bit=INTEREST_CONVERSATION):
    _sdk_event('conversation', payload)
    return _fragment_event(payload, factory, bit)


def _fragment_event(payload, factory, bit):
    controller = payload.get('controller')
    phase = payload.get('phase')
    if controller is not None and phase != CONVERSATION_DESTROY:
        with _lock:
            current = _screen_data.get(_key(controller), {})
            current.update({key: payload[key] for key in ('viewport', 'peerId', 'peer', 'messages', 'hasMainTabs', 'onlySelect', 'inputFrame', 'scale') if key in payload})
            _screen_data[_key(controller)] = current
            if 'scale' in payload:
                _state['screen_scale'] = float(payload['scale'])
    existing = activity_for(controller)
    if phase == CONVERSATION_DESTROY and existing is None:
        _forget(controller)
        return None
    if not wants(bit) and existing is None:
        return None
    activity = activity_for(controller, create=phase in (CONVERSATION_CREATE, CONVERSATION_RESUME), factory=factory)
    if activity is None:
        return None
    if phase == CONVERSATION_RESUME and not activity._created:
        activity._native_phase(CONVERSATION_CREATE, payload)
    try:
        activity._native_phase(phase, payload)
    finally:
        if phase == CONVERSATION_DESTROY:
            _forget(controller)
    return None


def profile_event(payload):
    _sdk_event('profile', payload)
    controller = payload.get('controller')
    phase = payload.get('phase')
    existing = activity_for(controller)
    if not wants(INTEREST_PROFILE) and existing is None:
        return None
    if phase == 'layout':
        if existing is not None:
            from onegram.emulation.android_content import Configuration
            width, height = port().view_size(controller)
            orientation = Configuration.ORIENTATION_PORTRAIT if height >= width else Configuration.ORIENTATION_LANDSCAPE
            if orientation != getattr(existing, '_native_orientation', orientation):
                configuration = Configuration()
                configuration.orientation = orientation
                configuration.screenWidthDp = int(width)
                configuration.screenHeightDp = int(height)
                existing.onConfigurationChanged(configuration)
            existing._layout_view()
        return None
    return conversation_event(payload, profile_factory, INTEREST_PROFILE)


def settings_event(payload):
    existing = activity_for(payload.get('controller'))
    if not wants(INTEREST_SETTINGS) and existing is None:
        return None
    if payload.get('phase') == 'layout':
        if existing is not None:
            existing._layout_view()
        return None
    return conversation_event(payload, settings_factory, INTEREST_SETTINGS)


def dialogs_event(payload):
    existing = activity_for(payload.get('controller'))
    if not wants(INTEREST_DIALOGS) and existing is None:
        return None
    return _fragment_event(payload, dialogs_factory, INTEREST_DIALOGS)


def chat_header_event(payload):
    controller = payload.get('controller')
    activity = activity_for(controller)
    if activity is None and wants(INTEREST_CHAT_HEADER) and wants(INTEREST_CONVERSATION):
        conversation_event({'controller': controller, 'phase': CONVERSATION_RESUME})
        activity = activity_for(controller)
    if activity is None or activity._bridge_surface != 'conversation':
        return None
    return activity._native_chat_header(payload)


def message_cell_event(payload):
    _sdk_event('message_cell', payload)
    controller = payload.get('controller')
    activity = activity_for(controller)
    if activity is None and wants(INTEREST_MESSAGE_CELLS) and wants(INTEREST_CONVERSATION):
        conversation_event({'controller': controller, 'phase': CONVERSATION_RESUME})
        activity = activity_for(controller)
    if activity is None:
        return None
    kind = payload.get('event')
    if kind == 'bind':
        return activity._native_bind_cell(payload)
    if kind == 'unbind':
        activity._native_unbind_cell(payload)
    return None


def browser_event(payload):
    from onegram import jvm, xposed
    from onegram.emulation.android_net import Uri
    from onegram.emulation.telegram_core import application_context
    from onegram.emulation.telegram_media import Browser, _native_browser_call
    url = payload.get('url')
    if not url or getattr(_native_browser_call, 'active', False):
        return None
    members = (member for member in jvm.declared_methods(Browser.__javaclass__) if member.getName() == 'openUrl')
    member = next(members, None)
    if member is None or not xposed.has_hooks(member):
        return None
    invocation = []

    def original(target, args):
        invocation.append(tuple(args))

    xposed.invoke(member, None, (application_context(), Uri.parse(str(url))), original)
    if not invocation:
        return {'cancelled': True}
    target = invocation[0][1]
    return {'url': str(target.toString() if hasattr(target, 'toString') else target)}


def dispatch(kind, payload):
    payload = payload or {}
    try:
        if kind == 'compat_input_text':
            from onegram.emulation.telegram_chat import dispatch_input_text
            return dispatch_input_text(payload)
        if kind in ('sdk_floating_conversation', 'sdk_floating_tap', 'sdk_floating_position', 'sdk_scene_dismiss', 'sdk_chat_list_action'):
            _sdk_event(kind, payload)
            return None
        if kind == 'sdk_input':
            _sdk_event('sdk_input', payload)
            return None
        if kind == 'sdk_conversation':
            _sdk_event('conversation', payload)
            return None
        if kind == 'sdk_profile':
            _sdk_event('profile', payload)
            return None
        if kind == 'sdk_dialog':
            _sdk_event('dialog', payload)
            return None
        if kind == 'sdk_player':
            _sdk_event('player', payload)
            return None
        if kind == 'conversation':
            return conversation_event(payload)
        if kind == 'message_cell':
            return message_cell_event(payload)
        if kind == 'profile':
            return profile_event(payload)
        if kind == 'settings':
            return settings_event(payload)
        if kind == 'dialogs':
            return dialogs_event(payload)
        if kind == 'chat_header':
            return chat_header_event(payload)
        if kind == 'browser':
            return browser_event(payload)
        if kind in ('playback_start', 'player_menu', 'player_menu_click', 'intent', 'notification', 'reply_message', 'translate_message', 'translate_cancel', 'call_start', 'document_open', 'message_selection',
                    'message_selection_end', 'input_lines', 'gift_sheet', 'gift_row', 'preview_menu', 'preview_menu_click'):
            from onegram import method_bridges
            return method_bridges.dispatch(kind, payload)
    except Exception:
        sink.report_exception('UI bridge %s' % kind)
    return None


def _plugins_changed(name, payload):
    if name != 'changed':
        return
    from onegram import plugins
    records = [record for record in plugins.manager().loaded_records() if record.platform == 'exteragram']
    if not records:
        return
    from onegram import jvm, scope
    for record in records:
        values = list(record.module.__dict__.values()) if record.module is not None else []
        if record.instance is not None:
            values.extend(record.instance.__dict__.values())
        referenced = 0
        for value in values:
            java = value if isinstance(value, jvm.JavaClass) else value.__dict__.get('__javaclass__') if isinstance(value, type) else None
            if java is not None and _class_interest(java.getName()) & ~referenced:
                with scope.plugin(record):
                    note_class_reference(java.getName())
                referenced |= _class_interest(java.getName())


events.observe(_plugins_changed)
