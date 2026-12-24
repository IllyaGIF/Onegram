import contextlib
import threading
from typing import Any, Callable, Dict, Optional

from onegram import execution, scope, sink

with execution.engine_initialization():
    from android_utils import log, run_on_ui_thread
    from onegram.emulation.telegram_messenger import NotificationCenterDelegate as _JNotificationCenterDelegate
    from onegram.emulation.telegram_tgnet import RequestDelegate as _JRequestDelegate

__all__ = (
    'STAGE_QUEUE', 'GLOBAL_QUEUE', 'CACHE_CLEAR_QUEUE', 'SEARCH_QUEUE', 'PHONE_BOOK_QUEUE', 'THEME_QUEUE',
    'EXTERNAL_NETWORK_QUEUE', 'PLUGINS_QUEUE', 'run_on_queue', 'get_queue_by_name', 'send_request', 'RequestCallback',
    'send_message', 'send_text', 'send_photo', 'send_document', 'send_video', 'send_audio', 'edit_message',
    'get_last_fragment', 'get_account_instance', 'get_messages_controller', 'get_contacts_controller',
    'get_media_data_controller', 'get_connections_manager', 'get_location_controller', 'get_notifications_controller',
    'get_messages_storage', 'get_send_messages_helper', 'get_file_loader', 'get_secret_chat_helper',
    'get_download_controller', 'get_notifications_settings', 'get_notification_center', 'get_media_controller',
    'get_user_config', 'NotificationCenterDelegate', 'get_client', 'AccountClient', 'get_hook_account',
    'get_selected_account', 'account_scope', 'log', 'run_on_ui_thread',
)

STAGE_QUEUE = 'stageQueue'
GLOBAL_QUEUE = 'globalQueue'
CACHE_CLEAR_QUEUE = 'cacheClearQueue'
SEARCH_QUEUE = 'searchQueue'
PHONE_BOOK_QUEUE = 'phoneBookQueue'
THEME_QUEUE = 'themeQueue'
EXTERNAL_NETWORK_QUEUE = 'externalNetworkQueue'
PLUGINS_QUEUE = 'pluginsQueue'

_warned = set()
_warned_lock = threading.Lock()


def get_hook_account() -> Optional[int]:
    return scope.current_account()


def get_selected_account() -> int:
    from onegram import accounts
    return accounts.selected_account()


@contextlib.contextmanager
def account_scope(account: int):
    with scope.account(int(account)):
        yield


def _resolve_account(account, helper):
    if account is not None:
        return int(account)
    selected = get_selected_account()
    current = get_hook_account()
    if current is not None and current != selected:
        record = scope.current_plugin()
        key = (getattr(record, 'id', None), helper)
        with _warned_lock:
            first = key not in _warned
            _warned.add(key)
        if first:
            message = ('%s() is using account %d because it is the one selected in the UI, but it was called while handling account %d. '
                       'Pass account=%d, or use get_client(%d), if you meant that account. Logged once per helper.') % (helper, selected, current, current, current)
            if record is not None:
                record.logger.warning(message)
            else:
                sink.write(5, 'pysdk', message)
    return selected


class _PluginsQueue(object):
    def __init__(self):
        self._lock = threading.Lock()
        self._pending = {}

    def postRunnable(self, runnable, delay=0):
        token = object()
        with self._lock:
            self._pending.setdefault(id(runnable), []).append(token)

        def guarded():
            with self._lock:
                tokens = self._pending.get(id(runnable))
                if not tokens or token not in tokens:
                    return
                tokens.remove(token)
                if not tokens:
                    del self._pending[id(runnable)]
            runnable.run() if hasattr(runnable, 'run') else runnable()
        _run_plugins(guarded, int(delay or 0))
        return True

    def cancelRunnable(self, runnable):
        with self._lock:
            self._pending.pop(id(runnable), None)

    def isEmpty(self):
        with self._lock:
            return not self._pending


def _run_plugins(task, delay):
    from onegram import runtime
    context = scope.capture()

    def wrapped():
        context.run(task)
    native = runtime._onegram
    if native is None:
        if delay:
            timer = threading.Timer(delay / 1000.0, wrapped)
            timer.daemon = True
            timer.start()
        else:
            wrapped()
        return
    if delay:
        timer = threading.Timer(delay / 1000.0, lambda: native.run_on_queue('pluginsQueue', wrapped))
        timer.daemon = True
        timer.start()
    else:
        native.run_on_queue('pluginsQueue', wrapped)


_plugins_queue = _PluginsQueue()


def get_queue_by_name(name: str):
    from onegram.emulation.telegram_messenger import Utilities
    if name == PLUGINS_QUEUE:
        return _plugins_queue
    return getattr(Utilities, str(name), None)


def run_on_queue(fn: Callable[[], Any], queue_name: str = PLUGINS_QUEUE, delay: int = 0):
    queue = get_queue_by_name(queue_name)
    if queue is None:
        raise ValueError('Unknown queue %r' % queue_name)
    context = scope.capture()

    def wrapped_fn():
        try:
            context.run(fn)
        except Exception:
            record = scope.current_plugin()
            if record is not None:
                record.logger.exception('run_on_queue task failed')
            else:
                sink.report_exception('run_on_queue')
    if queue is _plugins_queue:
        _run_plugins(wrapped_fn, int(delay or 0))
    else:
        from android_utils import R
        queue.postRunnable(R(wrapped_fn), int(delay or 0))


class RequestCallback(_JRequestDelegate):
    def __init__(self, fn: Callable[[Any, Any], None], account: Optional[int] = None):
        self._fn = fn
        self._account = account
        self._scope = scope.capture()

    def run(self, response, error):
        def call():
            if self._account is not None:
                with scope.account(self._account):
                    self._fn(response, error)
            else:
                self._fn(response, error)
        self._scope.copy().run(call)


def send_request(request, fn: Optional[Callable[[Any, Any], None]] = None, account: Optional[int] = None, flags: int = 0):
    from onegram.emulation.telegram_tgnet import ConnectionsManager
    account = _resolve_account(account, 'send_request')
    callback = RequestCallback(fn, account) if fn is not None and not isinstance(fn, _JRequestDelegate) else fn
    return ConnectionsManager.getInstance(account).sendRequest(request, callback, int(flags or 0))


def _parse(text, parse_mode):
    if parse_mode is None or text is None:
        return text, None
    mode = str(parse_mode).lower()
    if mode not in ('html', 'markdown'):
        raise ValueError('Unsupported parse_mode %r; use "HTML" or "Markdown"' % parse_mode)
    from extera_utils.text_formatting import parse_text
    parsed = parse_text(str(text), 'HTML' if mode == 'html' else 'Markdown')
    return parsed['message'], parsed['entities']


def _params(values: Dict[str, Any]):
    from onegram.emulation.telegram_messenger import SendMessagesHelper
    from onegram.jcollections import ArrayList, HashMap
    params = SendMessagesHelper.SendMessageParams()
    for key, value in values.items():
        if key == 'entities' and value is not None and not isinstance(value, ArrayList):
            value = ArrayList(list(value))
        elif key == 'params' and isinstance(value, dict) and not isinstance(value, HashMap):
            value = HashMap(value)
        elif key == 'replyToMsg' and isinstance(value, int):
            value = _message_reference(values.get('peer'), value)
        if not hasattr(params, key):
            raise AttributeError('SendMessageParams has no field %r' % key)
        setattr(params, key, value)
    return params


def _message_reference(peer, message_id):
    from onegram import tl
    containers = tl.containers()['TLRPC']
    message = containers['TL_message'](id=int(message_id))
    message.dialog_id = int(peer or 0)
    from onegram.emulation.telegram_messages import MessageObject
    return MessageObject(get_selected_account(), message)


def send_message(params: Dict[str, Any], parse_mode: Optional[str] = None, account: Optional[int] = None):
    from onegram.emulation.telegram_messenger import SendMessagesHelper
    account = _resolve_account(account, 'send_message')
    values = dict(params)
    if parse_mode is not None:
        field = 'caption' if values.get('caption') is not None else 'message'
        values[field], entities = _parse(values.get(field), parse_mode)
        if entities is not None:
            values['entities'] = entities
    return SendMessagesHelper.getInstance(account).sendMessage(_params(values))


def send_text(peer_id: int, text: str, parse_mode: Optional[str] = None, account: Optional[int] = None, **kwargs):
    values = {'peer': int(peer_id), 'message': str(text)}
    values.update(kwargs)
    return send_message(values, parse_mode, _resolve_account(account, 'send_text'))


def _prepare_document(file_path: str, mime_type: Optional[str] = None):
    import mimetypes
    import os
    from onegram import tl
    from onegram.emulation import telegram_sending
    path = str(file_path)
    if not os.path.isfile(path):
        return None
    mime = mime_type or mimetypes.guess_type(path)[0] or 'application/octet-stream'
    document = tl.containers()['TLRPC']['TL_document']()
    document.date = int(os.path.getmtime(path))
    document.size = os.path.getsize(path)
    document.mime_type = mime
    document.localPath = path
    document.attributes = tl.Vector(telegram_sending._media_attributes('document', path, mime))
    return document


def _send_media(kind, peer_id, path, caption, parse_mode, account, helper, high_quality=False, **kwargs):
    from onegram.emulation import telegram_sending
    account = _resolve_account(account, helper)
    text, entities = _parse(caption, parse_mode)
    values = {'peer': int(peer_id)}
    values.update(kwargs)
    if entities is not None:
        values['entities'] = entities
    if high_quality:
        values['sendingHighQuality'] = True
    params = _params(values)
    return telegram_sending.send_file(account, kind, path, text, int(peer_id), params.replyToMsg, params.replyToTopMsg, None, params, spoiler=bool(values.get('hasMediaSpoilers')), high_quality=high_quality)


def send_photo(peer_id: int, photo_path: str, caption: Optional[str] = None, high_quality: bool = False, parse_mode: Optional[str] = None, account: Optional[int] = None, **kwargs):
    return _send_media('photo', peer_id, photo_path, caption, parse_mode, account, 'send_photo', high_quality, **kwargs)


def send_document(peer_id: int, file_path: str, caption: Optional[str] = None, parse_mode: Optional[str] = None, account: Optional[int] = None, **kwargs):
    return _send_media('document', peer_id, file_path, caption, parse_mode, account, 'send_document', **kwargs)


def send_video(peer_id: int, video_path: str, caption: Optional[str] = None, parse_mode: Optional[str] = None, account: Optional[int] = None, **kwargs):
    return _send_media('video', peer_id, video_path, caption, parse_mode, account, 'send_video', **kwargs)


def send_audio(peer_id: int, audio_path: str, caption: Optional[str] = None, parse_mode: Optional[str] = None, account: Optional[int] = None, **kwargs):
    return _send_media('audio', peer_id, audio_path, caption, parse_mode, account, 'send_audio', **kwargs)


def edit_message(message_obj, text: Optional[str] = None, file_path: Optional[str] = None, with_spoiler: Optional[bool] = None,
                 parse_mode: Optional[str] = None, account: Optional[int] = None, **kwargs):
    from onegram.emulation import telegram_sending
    account = _resolve_account(account if account is not None else getattr(message_obj, 'currentAccount', None), 'edit_message')
    parsed, entities = _parse(text, parse_mode)
    if entities is None and kwargs.get('entities') is not None:
        entities = list(kwargs['entities'])
    if file_path is not None:
        return telegram_sending.edit_media(account, message_obj, str(file_path), parsed, entities, bool(with_spoiler))
    return telegram_sending.edit(account, message_obj, parsed, entities, bool(kwargs.get('searchLinks', True)))


def get_last_fragment():
    from onegram.emulation import telegram_ui
    return telegram_ui.launch_activity().getLastFragment()


def _account_instance(account):
    from onegram.emulation.telegram_messenger import AccountInstance
    return AccountInstance.getInstance(account)


def get_account_instance(account: Optional[int] = None):
    return _account_instance(_resolve_account(account, 'get_account_instance'))


def get_messages_controller(account: Optional[int] = None):
    from onegram.emulation.telegram_messages import MessagesController
    return MessagesController.getInstance(_resolve_account(account, 'get_messages_controller'))


def get_contacts_controller(account: Optional[int] = None):
    from onegram.emulation.telegram_messages import ContactsController
    return ContactsController.getInstance(_resolve_account(account, 'get_contacts_controller'))


def get_media_data_controller(account: Optional[int] = None):
    from onegram.emulation.telegram_media import MediaDataController
    return MediaDataController.getInstance(_resolve_account(account, 'get_media_data_controller'))


def get_connections_manager(account: Optional[int] = None):
    from onegram.emulation.telegram_tgnet import ConnectionsManager
    return ConnectionsManager.getInstance(_resolve_account(account, 'get_connections_manager'))


def get_location_controller(account: Optional[int] = None):
    from onegram.emulation.telegram_media import LocationController
    return LocationController.getInstance(_resolve_account(account, 'get_location_controller'))


def get_notifications_controller(account: Optional[int] = None):
    from onegram.emulation.telegram_media import NotificationsController
    return NotificationsController.getInstance(_resolve_account(account, 'get_notifications_controller'))


def get_messages_storage(account: Optional[int] = None):
    from onegram.emulation.telegram_messages import MessagesStorage
    return MessagesStorage.getInstance(_resolve_account(account, 'get_messages_storage'))


def get_send_messages_helper(account: Optional[int] = None):
    from onegram.emulation.telegram_messenger import SendMessagesHelper
    return SendMessagesHelper.getInstance(_resolve_account(account, 'get_send_messages_helper'))


def get_file_loader(account: Optional[int] = None):
    from onegram.emulation.telegram_media import FileLoader
    return FileLoader.getInstance(_resolve_account(account, 'get_file_loader'))


def get_secret_chat_helper(account: Optional[int] = None):
    from onegram.emulation.telegram_media import SecretChatHelper
    return SecretChatHelper.getInstance(_resolve_account(account, 'get_secret_chat_helper'))


def get_download_controller(account: Optional[int] = None):
    from onegram.emulation.telegram_media import DownloadController
    return DownloadController.getInstance(_resolve_account(account, 'get_download_controller'))


def get_notifications_settings(account: Optional[int] = None):
    return get_messages_controller(_resolve_account(account, 'get_notifications_settings')).getNotificationsSettings()


def get_notification_center(account: Optional[int] = None):
    from onegram.emulation.telegram_messenger import NotificationCenter
    return NotificationCenter.getInstance(_resolve_account(account, 'get_notification_center'))


def get_media_controller():
    from onegram.emulation.telegram_media import MediaController
    return MediaController.getInstance()


def get_user_config(account: Optional[int] = None):
    from onegram.emulation.telegram_messenger import UserConfig
    return UserConfig.getInstance(_resolve_account(account, 'get_user_config'))


class NotificationCenterDelegate(_JNotificationCenterDelegate):
    def __init__(self):
        pass

    def didReceivedNotification(self, id: int, account: int, args):
        pass


class AccountClient(object):
    def __init__(self, account: int):
        self.account = int(account)

    def __eq__(self, other):
        return isinstance(other, AccountClient) and other.account == self.account

    def __hash__(self):
        return hash(('AccountClient', self.account))

    def __repr__(self):
        return 'AccountClient(%d)' % self.account

    def send_request(self, request, fn=None, flags=0):
        return send_request(request, fn, self.account, flags)

    def send_message(self, params, parse_mode=None):
        return send_message(params, parse_mode, self.account)

    def send_text(self, peer_id, text, parse_mode=None, **kwargs):
        return send_text(peer_id, text, parse_mode, self.account, **kwargs)

    def send_photo(self, peer_id, photo_path, caption=None, high_quality=False, parse_mode=None, **kwargs):
        return send_photo(peer_id, photo_path, caption, high_quality, parse_mode, self.account, **kwargs)

    def send_document(self, peer_id, file_path, caption=None, parse_mode=None, **kwargs):
        return send_document(peer_id, file_path, caption, parse_mode, self.account, **kwargs)

    def send_video(self, peer_id, video_path, caption=None, parse_mode=None, **kwargs):
        return send_video(peer_id, video_path, caption, parse_mode, self.account, **kwargs)

    def send_audio(self, peer_id, audio_path, caption=None, parse_mode=None, **kwargs):
        return send_audio(peer_id, audio_path, caption, parse_mode, self.account, **kwargs)

    def edit_message(self, message_obj, text=None, file_path=None, with_spoiler=None, parse_mode=None, **kwargs):
        return edit_message(message_obj, text, file_path, with_spoiler, parse_mode, self.account, **kwargs)

    def get_account_instance(self):
        return get_account_instance(self.account)

    def get_messages_controller(self):
        return get_messages_controller(self.account)

    def get_contacts_controller(self):
        return get_contacts_controller(self.account)

    def get_media_data_controller(self):
        return get_media_data_controller(self.account)

    def get_connections_manager(self):
        return get_connections_manager(self.account)

    def get_location_controller(self):
        return get_location_controller(self.account)

    def get_notifications_controller(self):
        return get_notifications_controller(self.account)

    def get_messages_storage(self):
        return get_messages_storage(self.account)

    def get_send_messages_helper(self):
        return get_send_messages_helper(self.account)

    def get_file_loader(self):
        return get_file_loader(self.account)

    def get_secret_chat_helper(self):
        return get_secret_chat_helper(self.account)

    def get_download_controller(self):
        return get_download_controller(self.account)

    def get_notifications_settings(self):
        return get_notifications_settings(self.account)

    def get_notification_center(self):
        return get_notification_center(self.account)

    def get_user_config(self):
        return get_user_config(self.account)


def get_client(account: Optional[int] = None) -> AccountClient:
    if account is None:
        current = get_hook_account()
        account = current if current is not None else get_selected_account()
    return AccountClient(int(account))
