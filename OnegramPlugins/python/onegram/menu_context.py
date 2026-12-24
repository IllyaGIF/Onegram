import sys

from onegram import scope

MESSAGE_CONTEXT_MENU = 'MESSAGE_CONTEXT_MENU'
DRAWER_MENU = 'DRAWER_MENU'
MAIN_MENU = 'MAIN_MENU'
CHAT_ACTION_MENU = 'CHAT_ACTION_MENU'
PROFILE_ACTION_MENU = 'PROFILE_ACTION_MENU'

_PEER_MENUS = (MESSAGE_CONTEXT_MENU, CHAT_ACTION_MENU, PROFILE_ACTION_MENU)


def _account(native):
    value = native.get('account')
    if value is None:
        value = scope.current_account()
    if value is None:
        from onegram import accounts
        value = accounts.selected_account()
    return int(value or 0)


def _fragment(native):
    from onegram.emulation import telegram_ui
    controller = native.get('controller')
    if controller is not None and not isinstance(controller, str):
        fragment = telegram_ui.wrap_controller(controller)
        if fragment is not None:
            return fragment
    activity = telegram_ui.launch_activity()
    return activity.getLastFragment() if activity is not None else None


def _peer_context(account, peer_id, result):
    from onegram.emulation import telegram_core
    from onegram.emulation.telegram_messages import DialogObject, MessagesController
    controller = MessagesController.getInstance(account)
    dialog_id = telegram_core.dialog_id_for_peer(int(peer_id)) if peer_id else 0
    encrypted = None
    user = None
    chat = None
    if dialog_id and DialogObject.isEncryptedDialog(dialog_id):
        encrypted = controller.getEncryptedChat(DialogObject.getEncryptedChatId(dialog_id))
        user = controller.getUser(int(getattr(encrypted, 'user_id', 0) or 0)) if encrypted is not None else None
    elif dialog_id > 0:
        user = controller.getUser(dialog_id)
    elif dialog_id < 0:
        chat = controller.getChat(-dialog_id)
    user_id = int(user.id) if user is not None else 0
    chat_id = int(chat.id) if chat is not None else 0
    user_full = controller.getUserFull(user_id) if user_id else None
    chat_full = controller.getChatFull(chat_id) if chat_id else None
    result.update({'dialog_id': dialog_id, 'user': user, 'userId': user_id, 'userFull': user_full, 'chat': chat, 'chatId': chat_id,
                   'chatFull': chat_full, 'encryptedChat': encrypted,
                   'botInfo': getattr(user_full, 'bot_info', None) if user_full is not None else None})
    return dialog_id


def _message_object(account, peer_id, message_id, dialog_id):
    from onegram.emulation import telegram_bridge, telegram_core
    from onegram.emulation.telegram_messages import MessageObject
    native = telegram_core.message(int(message_id), int(peer_id))
    if native is None:
        return None
    message = telegram_bridge.message_from_native(native, dialog_id)
    return MessageObject(account, message) if message is not None else None


def _grouped(account, peer_id, identifiers, dialog_id, primary):
    from onegram.emulation.telegram_messages import MessageObject
    group = MessageObject.GroupedMessages()
    for identifier in sorted(int(value) for value in identifiers):
        message = primary if primary is not None and primary.getId() == identifier else _message_object(account, peer_id, identifier, dialog_id)
        if message is not None:
            group.messages.add(message)
    if group.messages.isEmpty():
        return None
    group.groupId = group.messages.get(0).getGroupId()
    group.calculate()
    return group


def build(menu_type, native=None):
    native = dict(native or {})
    account = _account(native)
    from onegram import runtime
    if not runtime.emulation_ready() and 'onegram.emulation.telegram_ui' not in sys.modules:
        result = {'account': account, 'context': None, 'fragment': None}
        result.update(native)
        result['account'] = account
        if menu_type in _PEER_MENUS:
            result.setdefault('dialog_id', int(native.get('peer_id') or 0))
        return result
    from onegram.emulation import telegram_ui
    result = {'account': account, 'context': telegram_ui.launch_activity(), 'fragment': _fragment(native)}
    if menu_type not in _PEER_MENUS:
        return result
    peer_id = int(native.get('peer_id') or 0)
    dialog_id = _peer_context(account, peer_id, result)
    if menu_type != MESSAGE_CONTEXT_MENU:
        return result
    message_id = int(native.get('message_id') or 0)
    message = _message_object(account, peer_id, message_id, dialog_id) if message_id and peer_id else None
    grouped = native.get('grouped_ids') or ()
    result['message'] = message
    result['groupedMessages'] = _grouped(account, peer_id, grouped, dialog_id, message) if len(grouped) > 1 else None
    return result
