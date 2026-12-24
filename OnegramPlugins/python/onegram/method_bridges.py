import threading
import time

from onegram import objc, ui_bridge, xposed

_APPROVAL_LIFETIME = 5.0

_lock = threading.RLock()
_approvals = {}
_translations = {}
_player_menu_state = {'alert': None}


def approve(kind, key):
    with _lock:
        _approvals[(kind, key)] = time.monotonic() + _APPROVAL_LIFETIME


def _consume_approval(kind, key):
    now = time.monotonic()
    with _lock:
        for entry in [entry for entry, deadline in _approvals.items() if deadline < now]:
            _approvals.pop(entry)
        return _approvals.pop((kind, key), None) is not None


def intercept(owner, name, this_object, arguments, exact=False):
    members = sorted((member for member in owner.__dict__['__java_methods__']
                      if member.name == name and (not exact or member.accepts(arguments))),
                     key=lambda member: len(member.parameter_types))
    reached = []

    def advance(index, values):
        if index == len(members):
            reached.append(tuple(values))
            return True
        member = members[index]
        count = len(member.parameter_types)
        return xposed.invoke(member, this_object, values[:count],
                             lambda target, current: advance(index + 1, list(current) + values[count:]))

    advance(0, list(arguments))
    return reached[0] if reached else None


def _message_object(native, dialog_id=None):
    from onegram.emulation import telegram_bridge, telegram_core
    from onegram.emulation.telegram_messages import MessageObject
    message = telegram_bridge.message_from_native(native, dialog_id) if native is not None else None
    return MessageObject(telegram_core.selected_account(), message) if message is not None else None


def _playback_start(payload):
    from onegram.emulation import telegram_core
    from onegram.emulation.telegram_media import MediaController
    message_id, peer_id = int(payload['messageId']), int(payload['peerId'])
    if _consume_approval('playback', (message_id, peer_id)):
        return None
    message = _message_object(telegram_core.message(message_id, peer_id))
    if message is None:
        return None
    reached = intercept(MediaController, 'playMessage', MediaController.getInstance(), (message, False))
    return None if reached is not None else {'cancelled': True}


def _player_menu(payload):
    from onegram.emulation.android_view import View
    from onegram.emulation.telegram_audio_player import AudioPlayerAlert
    from onegram.emulation.telegram_ui import launch_activity
    alert = AudioPlayerAlert(launch_activity(), None)
    with _lock:
        _player_menu_state['alert'] = alert
    return {'items': [{'id': item.id, 'title': str(item.text)} for item in alert.optionsButton._subitems
                      if item.text and item.getVisibility() == View.VISIBLE]}


def _player_menu_click(payload):
    from onegram.emulation.telegram_audio_player import AudioPlayerAlert
    with _lock:
        alert = _player_menu_state['alert']
    if alert is not None:
        intercept(AudioPlayerAlert, 'onSubItemClick', alert, (int(payload['id']),))
    return None


def _preview_menu(payload):
    from onegram.emulation import telegram_bridge, telegram_content_preview
    content_type = telegram_content_preview.CONTENT_TYPE_GIF if payload['gif'] else telegram_content_preview.CONTENT_TYPE_STICKER
    return {'items': telegram_content_preview.native_items(telegram_bridge.document_from_native(payload['document']), content_type)}


def _preview_menu_click(payload):
    from onegram.emulation import telegram_content_preview
    telegram_content_preview.native_item_pressed(int(payload['id']))
    return None


def _intent(payload):
    from onegram.emulation.android_content import Intent
    from onegram.emulation.android_net import Uri
    from onegram.emulation.telegram_messenger import AndroidUtilities
    from onegram.emulation.telegram_ui import LaunchActivity, launch_activity
    url = str(payload['url'])
    if _consume_approval('intent', url):
        return None
    reached = intercept(LaunchActivity, 'handleIntent', launch_activity(),
                        (Intent(Intent.ACTION_VIEW, Uri.parse(url)), True, False, False, None, True, False))
    if reached is None:
        return {'cancelled': True}
    target = reached[0].getData() if reached[0] is not None else None
    if target is not None and AndroidUtilities._proxy_url(reached[0]) is not None:
        proxied = intercept(AndroidUtilities, 'handleProxyIntent', None, (launch_activity(), reached[0]))
        target = proxied[1].getData() if proxied is not None and proxied[1] is not None else None
    return {'url': target.toString()} if target is not None else {'cancelled': True}


def _notification(payload):
    from onegram.emulation import telegram_core
    from onegram.emulation.telegram_media import NotificationsController
    from onegram.jcollections import ArrayList
    message = _message_object(payload.get('message'))
    if message is None:
        return None
    controller = NotificationsController.getInstance(telegram_core.selected_account())
    reached = intercept(NotificationsController, 'processNewMessages', controller, (ArrayList([message]), True, False, None))
    if reached is None or reached[0] is None or reached[0].isEmpty():
        return {'cancelled': True}
    return None


def _call_start(payload):
    from onegram.emulation import telegram_core
    from onegram.emulation.telegram_messages import MessagesController
    from onegram.emulation.telegram_messenger import AccountInstance
    from onegram.emulation.telegram_ui import launch_activity
    from onegram.emulation.telegram_voip import VoIPHelper
    peer_id = int(payload['peerId'])
    if _consume_approval('call', peer_id):
        return None
    account = telegram_core.selected_account()
    controller = MessagesController.getInstance(account)
    user = controller.getUser(peer_id)
    if user is None:
        return None
    reached = intercept(VoIPHelper, 'startCall', None,
                        (user, bool(payload['video']), True, launch_activity(), controller.getUserFull(peer_id),
                         AccountInstance.getInstance(account), False))
    return None if reached is not None else {'cancelled': True}


def _document_open(payload):
    from onegram.emulation import telegram_core
    from onegram.emulation.java_io import File
    from onegram.emulation.telegram_messenger import AndroidUtilities
    from onegram.emulation.telegram_ui import launch_activity
    activity = launch_activity()
    message_id = int(payload['messageId'])
    message = _message_object(telegram_core.message(message_id, int(payload['peerId']))) if message_id else None
    if message is not None and intercept(AndroidUtilities, 'openForView', None, (message, activity, None, False), True) is None:
        return {'cancelled': True}
    target = (File(str(payload['path'])), str(payload['fileName']), str(payload['mimeType']) or None, activity, None, False)
    return None if intercept(AndroidUtilities, 'openForView', None, target, True) is not None else {'cancelled': True}


def _reply_message(payload):
    from onegram.emulation.telegram_chat import ReplyQuote
    controller = payload.get('controller')
    activity = ui_bridge.activity_for(controller)
    if activity is None and ui_bridge.wants(ui_bridge.INTEREST_CONVERSATION):
        ui_bridge.conversation_event({'controller': controller, 'phase': ui_bridge.CONVERSATION_RESUME})
        activity = ui_bridge.activity_for(controller)
    view = getattr(activity, 'chatActivityEnterView', None)
    if view is None:
        return None
    message = _message_object(payload.get('message'))
    text = payload.get('quoteText')
    quote = None
    if message is not None and text:
        offset = int(payload.get('quoteOffset') or 0)
        quote = ReplyQuote(message, offset, offset + len(text), text)
    activity.replyingMessageObject = message
    view.setReplyingMessageObject(message, quote, None)
    return None


def _message_selection(payload):
    from onegram.emulation import telegram_core
    activity = ui_bridge.activity_for(payload.get('controller'), create=True)
    if activity is None:
        return None
    message_id = int(payload['messageId'])
    message = activity.messagesDict[0].get(message_id)
    if message is None:
        message = _message_object(telegram_core.message(message_id, telegram_core.peer_id_for_dialog(activity.dialog_id)), activity.dialog_id)
    if message is not None:
        activity._native_selection(message, bool(payload['selected']))
    return None


def _message_selection_end(payload):
    activity = ui_bridge.activity_for(payload.get('controller'), create=True)
    if activity is not None:
        activity._native_selection_end()
    return None


def _input_lines(payload):
    from onegram.emulation.telegram_chat_input import EditTextCaption
    activity = ui_bridge.activity_for(payload.get('controller'), create=True)
    view = getattr(activity, 'chatActivityEnterView', None)
    limit = int(payload['limit'])
    reached = intercept(EditTextCaption, 'setMaxLines', view.getEditField() if view is not None else None, (limit,))
    return {'limit': int(reached[0])} if reached is not None and int(reached[0]) != limit else None


def _gift_sheet(payload):
    from onegram.emulation import telegram_gifts
    return telegram_gifts.native_rows(payload)


def _gift_row(payload):
    from onegram.emulation import telegram_gifts
    telegram_gifts.native_row_pressed(int(payload['id']))
    return None


def _translation_outcome(message, language):
    owner = message.messageOwner
    translated = getattr(owner, 'translatedText', None)
    if translated is None or not getattr(translated, 'text', None):
        return None
    if str(getattr(owner, 'translatedToLanguage', None) or language) != language:
        return None
    return _translated_payload(translated)


def _translated_payload(translated):
    entities = [entity.toByteArray() for entity in getattr(translated, 'entities', None) or ()]
    return {'text': str(translated.text), 'entities': [bytes(entity) for entity in entities]}


def _finish_translation(token, outcome):
    with _lock:
        if _translations.pop(token, None) is None:
            return
    objc.ObjCClass('OGPluginUIBridge').send('finishTranslation:result:', objc.ns_string(token), objc.to_foundation(outcome))


def _translate_message(payload):
    from onegram.emulation.telegram_messenger import NotificationCenter
    from onegram.emulation.telegram_translation import TranslateController, TranslationCallback
    message = _message_object(payload.get('message'))
    if message is None:
        return None
    token = str(payload['token'])
    language = str(payload['language'])
    with _lock:
        _translations[token] = (message, language)
    center = NotificationCenter.getInstance(message.currentAccount)
    center.addObserver(_translation_observer, NotificationCenter.messageTranslated)
    reached = intercept(TranslateController, 'pushToTranslate', TranslateController(message.currentAccount), (message, language, TranslationCallback(
        lambda translated: _finish_translation(token, _translated_payload(translated)))))
    if reached is not None:
        with _lock:
            _translations.pop(token, None)
        return None
    outcome = _translation_outcome(message, language)
    if outcome is not None:
        with _lock:
            _translations.pop(token, None)
        return outcome
    return {'pending': True}


def _cancel_translation(payload):
    with _lock:
        _translations.pop(str(payload['token']), None)


class _TranslationObserver(object):
    def didReceivedNotification(self, identifier, account, *arguments):
        source = arguments[0] if arguments else None
        if source is None or not hasattr(source, 'messageOwner'):
            return
        with _lock:
            pending = [(token, language) for token, (message, language) in _translations.items()
                       if message.getId() == source.getId() and message.getDialogId() == source.getDialogId()]
        for token, language in pending:
            outcome = _translation_outcome(source, language)
            if outcome is not None:
                _finish_translation(token, outcome)


_translation_observer = _TranslationObserver()

_HANDLERS = {
    'playback_start': _playback_start,
    'player_menu': _player_menu,
    'player_menu_click': _player_menu_click,
    'preview_menu': _preview_menu,
    'preview_menu_click': _preview_menu_click,
    'intent': _intent,
    'notification': _notification,
    'call_start': _call_start,
    'document_open': _document_open,
    'message_selection': _message_selection,
    'message_selection_end': _message_selection_end,
    'input_lines': _input_lines,
    'gift_sheet': _gift_sheet,
    'gift_row': _gift_row,
    'reply_message': _reply_message,
    'translate_message': _translate_message,
    'translate_cancel': _cancel_translation,
}


def dispatch(kind, payload):
    return _HANDLERS[kind](payload)
