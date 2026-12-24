import hashlib
import heapq
import itertools
import math
import mimetypes
import os
import random
import re
import threading
import time
import weakref
from types import SimpleNamespace
from dataclasses import dataclass

from onegram.protected_updates import contains_protected_data
from onegram import accounts as _accounts, lifecycle, scope
from onegram_sdk import _core
from onegram_sdk._core import SDKError, Task


def _tl():
    record = scope.current_plugin()
    if record is None or record.platform == 'onegram':
        from onegram_sdk.telegram import native_tl
        return native_tl
    from onegram import tl
    return tl


def __getattr__(name):
    if name == 'tl':
        return _tl()
    raise AttributeError(name)


class TelegramError(SDKError):
    def __init__(self, code, text):
        self.code = int(code or 0)
        self.text = str(text or '')
        super().__init__('%s: %s' % (self.code, self.text))


class _Cancel:
    _onegram_sdk_cancel = True


CANCEL = _Cancel()

_REQUEST_TIMEOUT = 120.0
_request_deadlines = []
_request_deadline_sequence = itertools.count()
_request_deadline_condition = threading.Condition()
_request_deadline_thread = None


class _RequestHandle:
    def __init__(self):
        self._lock = threading.Lock()
        self._cancel = None
        self._cancelled = False

    def attach(self, cancel):
        with self._lock:
            self._cancel = cancel
            cancelled = self._cancelled
        if cancelled:
            cancel()

    def cancel(self):
        with self._lock:
            if self._cancelled:
                return
            self._cancelled = True
            cancel = self._cancel
        if cancel is not None:
            cancel()


def _watch_request_deadlines():
    while True:
        with _request_deadline_condition:
            while not _request_deadlines:
                _request_deadline_condition.wait()
            deadline, _, reference = _request_deadlines[0]
            delay = deadline - time.monotonic()
            if delay > 0:
                _request_deadline_condition.wait(delay)
                continue
            heapq.heappop(_request_deadlines)
        task = reference()
        if task is not None and not task.done():
            _settle(task, error=TelegramError(504, 'REQUEST_TIMEOUT'))
            try:
                task._request_handle.cancel()
            except Exception:
                pass


def _watch_request(task, timeout):
    global _request_deadline_thread
    with _request_deadline_condition:
        if _request_deadline_thread is None or not _request_deadline_thread.is_alive():
            _request_deadline_thread = threading.Thread(target=_watch_request_deadlines, name='onegram-tl-deadlines', daemon=True)
            _request_deadline_thread.start()
        heapq.heappush(_request_deadlines, (time.monotonic() + timeout, next(_request_deadline_sequence), weakref.ref(task)))
        _request_deadline_condition.notify()


class _Constructors:
    def __getattr__(self, name):
        try:
            return _tl().containers()['TLRPC'][name]
        except (KeyError, AttributeError):
            raise AttributeError(name) from None


    def __dir__(self):
        return sorted(_tl().containers()['TLRPC'])


TLRPC = _Constructors()


@dataclass(frozen=True)
class Peer:
    id: int
    kind: str
    raw: object


@dataclass(frozen=True)
class User:
    id: int
    first_name: str
    last_name: str
    username: str
    raw: object


@dataclass(frozen=True)
class Chat:
    id: int
    title: str
    username: str
    raw: object


@dataclass(frozen=True)
class Message:
    id: int
    text: str
    peer: object
    raw: object


@dataclass(frozen=True)
class Update:
    name: str
    raw: object
    account: int

    @property
    def message(self):
        raw = getattr(self.raw, 'message', None)
        if raw is not None and hasattr(raw, 'id'):
            return _wrap_message(raw)
        if isinstance(raw, str) and hasattr(self.raw, 'id'):
            identifier = getattr(self.raw, 'chat_id', None)
            if identifier is not None:
                peer = TLRPC.TL_peerChat(chat_id=int(identifier))
            else:
                peer = TLRPC.TL_peerUser(user_id=int(getattr(self.raw, 'user_id', 0)))
            return Message(int(self.raw.id), raw, peer, self.raw)
        return None


class SendingParams(dict):
    @property
    def text(self):
        return self.get('message') if self.get('message') is not None else self.get('caption')

    @text.setter
    def text(self, value):
        self['caption' if self.get('kind') not in ('text', None) else 'message'] = value

    @property
    def reply_to(self):
        return self.get('reply_to_msg_id', 0)

    @reply_to.setter
    def reply_to(self, value):
        self['reply_to_msg_id'] = int(value or 0)

    @property
    def entities(self):
        return [_tl().deserialize(value) if isinstance(value, bytes) else value
                for value in self.get('entities') or ()]

    @entities.setter
    def entities(self, value):
        self['entities'] = [item.toByteArray() if hasattr(item, 'toByteArray') else item
                            for item in value]

    @property
    def media(self):
        return self.get('path')

    @media.setter
    def media(self, value):
        self['path'] = value

    @property
    def raw(self):
        return self


class TransferTask(Task):
    def __init__(self, record, token, context):
        super().__init__(record, token, context)
        self._progress_handlers = []
        self._progress_lock = threading.Lock()
        self.progress = (0, 0)
        self._cancel_transfer = None

    def add_progress_callback(self, callback):
        with self._progress_lock:
            self._progress_handlers.append(callback)
        return self

    def _progress(self, loaded, total):
        if self.done():
            return
        self.progress = (int(loaded), int(total))
        with self._progress_lock:
            callbacks = tuple(self._progress_handlers)
        if callbacks and lifecycle.active(self._token):
            with scope.plugin(self._record), scope.account(self._account):
                for callback in callbacks:
                    _core.run_in_background(callback, *self.progress)

    def cancel(self):
        changed = super().cancel()
        if changed and self._cancel_transfer is not None:
            self._cancel_transfer()
        return changed


@dataclass(frozen=True)
class Account:
    id: int

    @property
    def user(self):
        return me(account=self)

    def __getattr__(self, name):
        if name not in _ACTIONS:
            raise AttributeError(name)
        function = globals()[name]
        return lambda *args, **kwargs: function(*args, **dict(kwargs, account=self))


_ACTIONS = frozenset(('call', 'send_message', 'edit_message', 'delete_messages',
                      'forward_messages', 'send_media', 'send_file', 'get_messages',
                      'search_messages', 'get_history', 'resolve', 'get_user',
                      'get_chat', 'send_reaction', 'read_history', 'download', 'upload',
                      'custom_emoji_file', 'cached_custom_emoji_file'))


def accounts():
    return [Account(int(item['index'])) for item in _accounts.accounts()]


def current():
    scoped = scope.current_account()
    return Account(int(_accounts.selected_account() if scoped is None else scoped))


def _account(value):
    return current().id if value is None else int(value.id if isinstance(value, Account) else value)


from onegram_sdk.telegram._custom_emoji import cached_custom_emoji_file, custom_emoji_file


def _new_task(transfer=False):
    record = _core.current_plugin()
    task = TransferTask(record, lifecycle.capture(), scope.capture()) if transfer else _core._task()
    if transfer:
        task._account = current().id
    record.add_cleanup(task.cancel)
    task._future.add_done_callback(lambda _: record.remove_cleanup(task.cancel))
    return task


def _settle(task, result=None, error=None):
    if task.done() or not lifecycle.active(task._token):
        return
    try:
        if error is None:
            task._future.set_result(result)
        else:
            task._future.set_exception(error)
    except (RuntimeError, ValueError):
        pass


def _delegate(task, response, error):
    if error is not None:
        _settle(task, error=TelegramError(getattr(error, 'code', 0), getattr(error, 'text', str(error))))
    else:
        _settle(task, result=response)


def _background_start(task, function):
    def begin():
        if not task.done():
            function()

    worker = _core.run_in_background(begin)

    def finished(completed):
        error = completed.exception()
        if error is not None:
            _settle(task, error=error)

    worker.add_done_callback(finished)


def _pipe(source, target, transform=lambda value: value):
    def finished(completed):
        try:
            _settle(target, result=transform(completed.result()))
        except BaseException as error:
            _settle(target, error=error)

    source.add_done_callback(finished)


def call(request, *, account=None, timeout=_REQUEST_TIMEOUT):
    timeout = float(timeout)
    if not math.isfinite(timeout) or timeout <= 0:
        raise ValueError('Telegram request timeout must be finite and positive')
    index = _account(account)
    implicit_account = account is None and scope.current_account() is None
    task = _new_task()
    handle = _RequestHandle()
    task._request_handle = handle
    task._future.add_done_callback(lambda future: handle.cancel() if future.cancelled() else None)

    def account_changed():
        return implicit_account and _accounts.selected_account() != index

    def begin():
        if task.done():
            return
        if account_changed():
            _settle(task, error=TelegramError(409, 'ACCOUNT_CHANGED'))
            return
        value = request() if callable(request) and not hasattr(request, 'toByteArray') else request
        module = _tl()
        if not isinstance(value, module.TLObject) or not getattr(type(value), '_tl_method', False):
            raise SDKError('call() requires a TL request from schema layer 228')
        if contains_protected_data(value):
            _settle(task, error=TelegramError(403, 'PLUGIN_PROTECTED_REQUEST'))
            return
        if task._record.platform == 'onegram':
            try:
                import _onegram
            except ImportError as error:
                raise SDKError('Native Onegram Telegram host is unavailable') from error
            native_tl = module

            def finished(data, code, message):
                if task.done():
                    return
                if account_changed():
                    _settle(task, error=TelegramError(409, 'ACCOUNT_CHANGED'))
                    return
                if message is not None:
                    _settle(task, error=TelegramError(code, message))
                    return
                try:
                    result = native_tl.deserialize_response(value, data)
                except (TypeError, ValueError) as error:
                    _settle(task, error=TelegramError(500, 'TL_PARSING_ERROR: ' + str(error)))
                else:
                    if contains_protected_data(result):
                        _settle(task, error=TelegramError(403, 'PLUGIN_PROTECTED_RESPONSE'))
                    else:
                        _settle(task, result=result)

            payload = value.toByteArray()
            if task.done():
                return
            token = _onegram.send_request(index, payload, finished, 0)
            handle.attach(lambda: _onegram.cancel_request(token))
        else:
            from onegram.emulation import telegram_tgnet
            if telegram_tgnet._onegram is None:
                raise SDKError('Telegram requests require the native Onegram network host')
            manager = telegram_tgnet.ConnectionsManager.getInstance(index)
            if task.done():
                return
            token = manager.sendRequest(value, lambda response, error: _settle(task, error=TelegramError(409, 'ACCOUNT_CHANGED'))
                                        if account_changed() else _delegate(task, response, error))
            handle.attach(lambda: manager.cancelRequest(token))

    _watch_request(task, timeout)
    _background_start(task, begin)
    return task


def _wrap_user(raw):
    return User(int(raw.id), str(getattr(raw, 'first_name', '') or ''),
                str(getattr(raw, 'last_name', '') or ''), str(getattr(raw, 'username', '') or ''), raw)


def _wrap_chat(raw):
    return Chat(int(raw.id), str(getattr(raw, 'title', '') or ''),
                str(getattr(raw, 'username', '') or ''), raw)


def _wrap_message(raw):
    return Message(int(raw.id), str(getattr(raw, 'message', '') or ''), getattr(raw, 'peer_id', None), raw)


def _wrap_messages(response):
    return [_wrap_message(item) for item in getattr(response, 'messages', ()) or ()]


def _input_peer(peer, index):
    if isinstance(peer, Peer):
        return peer
    if isinstance(peer, (User, Chat)):
        peer = peer.raw
    if hasattr(peer, 'raw') and not hasattr(peer, 'constructor'):
        peer = peer.raw
    name = type(peer).__name__
    if name.startswith('TL_inputPeer'):
        kind = 'channel' if 'Channel' in name else ('chat' if 'Chat' in name else 'user')
        identifier = int(getattr(peer, kind + '_id', 0) or 0)
        if name == 'TL_inputPeerSelf':
            identifier = _accounts.client_user_id(index)
        return Peer(-identifier if kind != 'user' else identifier, kind, peer)
    if name.startswith('TL_peer'):
        kind = 'channel' if 'Channel' in name else ('chat' if 'Chat' in name else 'user')
        identifier = int(getattr(peer, kind + '_id', 0) or 0)
        peer = -identifier if kind != 'user' else identifier
    if isinstance(peer, str):
        if not peer.lstrip('-').isdigit():
            raise SDKError('Username or phone requires asynchronous resolve()')
        peer = int(peer)
    if isinstance(peer, int):
        if _core.current_plugin().platform == 'onegram':
            data = _cached_peer(peer, index)
            if data is None:
                raise SDKError('Peer %s is not available in the Onegram cache' % peer)
            kind = data['kind']
            if kind == 'user':
                raw = TLRPC.TL_inputPeerUser(user_id=int(data['id']), access_hash=int(data['access_hash']))
            elif kind == 'channel':
                raw = TLRPC.TL_inputPeerChannel(channel_id=int(data['id']), access_hash=int(data['access_hash']))
            else:
                raw = TLRPC.TL_inputPeerChat(chat_id=int(data['id']))
        else:
            from onegram.emulation.telegram_messages import MessagesController
            raw = MessagesController.getInstance(index).getInputPeer(peer)
            kind = 'user' if peer > 0 else ('channel' if 'Channel' in type(raw).__name__ else 'chat')
        return Peer(peer, kind, raw)
    if hasattr(peer, 'id') and hasattr(peer, 'access_hash'):
        kind = 'channel' if getattr(peer, 'kind', None) == 'channel' or name.startswith('TL_channel') or getattr(peer, 'broadcast', False) or getattr(peer, 'megagroup', False) else 'user'
        identifier = int(peer.id)
        if kind == 'user':
            raw = TLRPC.TL_inputPeerUser(user_id=identifier, access_hash=int(peer.access_hash))
        else:
            raw = TLRPC.TL_inputPeerChannel(channel_id=identifier, access_hash=int(peer.access_hash))
        return Peer(identifier if kind == 'user' else -identifier, kind, raw)
    if hasattr(peer, 'id'):
        identifier = int(peer.id)
        return Peer(-identifier, 'chat', TLRPC.TL_inputPeerChat(chat_id=identifier))
    raise SDKError('Unsupported Telegram peer: %s' % type(peer).__name__)


def _resolved_peer(response):
    peer = getattr(response, 'peer', None)
    identifier = int(getattr(peer, 'user_id', 0) or 0)
    if identifier:
        item = next((value for value in response.users if value.id == identifier), None)
        if item is None:
            raise SDKError('Resolved user is missing access data')
        return _input_peer(item, 0)
    identifier = int(getattr(peer, 'channel_id', 0) or 0)
    if identifier:
        item = next((value for value in response.chats if value.id == identifier), None)
        if item is None:
            raise SDKError('Resolved channel is missing access data')
        return _input_peer(item, 0)
    identifier = int(getattr(peer, 'chat_id', 0) or 0)
    if identifier:
        return Peer(-identifier, 'chat', TLRPC.TL_inputPeerChat(chat_id=identifier))
    raise SDKError('The username or phone did not resolve to a peer')


def resolve(peer, *, account=None):
    index = _account(account)
    if isinstance(peer, str) and not peer.lstrip('-').isdigit():
        value = peer.strip()
        if value.startswith('+'):
            request = TLRPC.TL_contacts_resolvePhone(phone=value)
        else:
            request = TLRPC.TL_contacts_resolveUsername(username=value.lstrip('@'))
        task = _new_task()
        _pipe(call(request, account=index), task, _resolved_peer)
        return task
    return _core.run_in_background(_input_peer, peer, index)


def _peer_action(peer, factory, account):
    index = _account(account)
    task = _new_task()

    def obtained(completed):
        try:
            resolved = completed.result()
            request = factory(resolved)
            _pipe(call(request, account=index), task)
        except BaseException as error:
            _settle(task, error=error)

    resolve(peer, account=index).add_done_callback(obtained)
    return task


def _reply(reply_to):
    if reply_to is None:
        return None
    if hasattr(reply_to, 'constructor'):
        return reply_to
    identifier = int(getattr(reply_to, 'id', reply_to))
    return TLRPC.TL_inputReplyToMessage(reply_to_msg_id=identifier)


def _random_id():
    return random.SystemRandom().randint(1, (1 << 63) - 1)


def _native_upload(path, index, task):
    length = os.stat(path).st_size
    if length == 0:
        raise SDKError('Telegram cannot upload an empty file')
    chunk_size = 256 * 1024
    parts = (length + chunk_size - 1) // chunk_size
    if parts > 4000:
        raise SDKError('Telegram upload exceeds the maximum number of file parts')
    is_big = length > 10 * 1024 * 1024
    identifier = _random_id()
    checksum = hashlib.md5() if not is_big else None
    source = open(path, 'rb')
    lock = threading.Lock()
    state = {'closed': False, 'sent': 0, 'active': None}

    def close():
        with lock:
            if state['closed']:
                return
            state['closed'] = True
            active = state['active']
            source.close()
        if active is not None:
            active.cancel()

    task._cancel_transfer = close

    def step():
        with lock:
            if state['closed'] or task.done():
                return
            part = state['sent'] // chunk_size
            block = source.read(chunk_size)
            if block and checksum is not None:
                checksum.update(block)
            state['sent'] += len(block)
            loaded = state['sent']
        if not block:
            close()
            if is_big:
                result = TLRPC.TL_inputFileBig(id=identifier, parts=parts, name=os.path.basename(path))
            else:
                result = TLRPC.TL_inputFile(id=identifier, parts=parts, name=os.path.basename(path),
                                            md5_checksum=checksum.hexdigest())
            _settle(task, result=result)
            return
        if is_big:
            request = TLRPC.TL_upload_saveBigFilePart(file_id=identifier, file_part=part,
                                                       file_total_parts=parts, bytes=block)
        else:
            request = TLRPC.TL_upload_saveFilePart(file_id=identifier, file_part=part, bytes=block)
        pending = call(request, account=index)
        with lock:
            if state['closed']:
                pending.cancel()
                return
            state['active'] = pending

        def completed(done):
            try:
                result = done.result()
                if type(result).__name__ != 'TL_boolTrue' and result is not True:
                    raise SDKError('Telegram rejected upload part %s' % part)
                task._progress(loaded, length)
                step()
            except BaseException as error:
                close()
                _settle(task, error=error)

        pending.add_done_callback(completed)

    step()


def send_message(peer, text, *, reply_to=None, entities=None, silent=False, no_webpage=False,
                 schedule_date=None, account=None):
    def build(resolved):
        request = TLRPC.TL_messages_sendMessage(peer=resolved.raw, message=str(text),
                                                random_id=_random_id(), silent=bool(silent),
                                                no_webpage=bool(no_webpage))
        if reply_to is not None:
            request.reply_to = _reply(reply_to)
        if entities:
            request.entities = _tl().Vector(list(entities))
        if schedule_date is not None:
            request.schedule_date = int(schedule_date)
        return request

    return _peer_action(peer, build, account)


def edit_message(peer, message_id, text=None, *, entities=None, media=None, no_webpage=None, account=None):
    def build(resolved):
        request = TLRPC.TL_messages_editMessage(peer=resolved.raw, id=int(message_id))
        if text is not None:
            request.message = str(text)
        if entities is not None:
            request.entities = _tl().Vector(list(entities))
        if media is not None:
            request.media = media
        if no_webpage is not None:
            request.no_webpage = bool(no_webpage)
        return request

    return _peer_action(peer, build, account)


def delete_messages(peer, ids, *, revoke=True, account=None):
    def build(resolved):
        values = _tl().Vector([int(value) for value in ids])
        if resolved.kind == 'channel':
            return TLRPC.TL_channels_deleteMessages(
                channel=TLRPC.TL_inputChannel(channel_id=-resolved.id,
                                              access_hash=resolved.raw.access_hash), id=values)
        return TLRPC.TL_messages_deleteMessages(id=values, revoke=bool(revoke))

    return _peer_action(peer, build, account)


def forward_messages(from_peer, to_peer, ids, *, silent=False, drop_author=False, account=None):
    index = _account(account)
    task = _new_task()

    def from_ready(completed):
        try:
            source = completed.result()

            def to_ready(other):
                try:
                    target = other.result()
                    values = [int(value) for value in ids]
                    request = TLRPC.TL_messages_forwardMessages(
                        from_peer=source.raw, to_peer=target.raw, id=_tl().Vector(values),
                        random_id=_tl().Vector([_random_id() for _ in values]),
                        silent=bool(silent), drop_author=bool(drop_author))
                    _pipe(call(request, account=index), task)
                except BaseException as error:
                    _settle(task, error=error)

            resolve(to_peer, account=index).add_done_callback(to_ready)
        except BaseException as error:
            _settle(task, error=error)

    resolve(from_peer, account=index).add_done_callback(from_ready)
    return task


def send_media(peer, media, *, caption='', reply_to=None, entities=None, silent=False, account=None):
    if isinstance(media, (str, os.PathLike)):
        return send_file(peer, media, caption=caption, reply_to=reply_to,
                         entities=entities, silent=silent, account=account)

    def build(resolved):
        request = TLRPC.TL_messages_sendMedia(peer=resolved.raw, media=media,
                                              message=str(caption), random_id=_random_id(),
                                              silent=bool(silent))
        if reply_to is not None:
            request.reply_to = _reply(reply_to)
        if entities:
            request.entities = _tl().Vector(list(entities))
        return request

    return _peer_action(peer, build, account)


def send_file(peer, path, *, caption='', kind=None, reply_to=None, entities=None,
              silent=False, account=None):
    index = _account(account)
    task = _new_task(transfer=True)
    path = os.fspath(path)

    def begin():
        if not os.path.isfile(path):
            raise FileNotFoundError(path)
        if task._record.platform == 'onegram':
            uploaded = _new_task(transfer=True)
            uploaded.add_progress_callback(task._progress)
            task._cancel_transfer = uploaded.cancel

            def finished(completed):
                try:
                    source = completed.result()
                    media_kind = kind or ('photo' if (mimetypes.guess_type(path)[0] or '').startswith('image/') else 'document')
                    if media_kind == 'photo':
                        media = TLRPC.TL_inputMediaUploadedPhoto(file=source)
                    else:
                        mime = mimetypes.guess_type(path)[0] or 'application/octet-stream'
                        attributes = [TLRPC.TL_documentAttributeFilename(file_name=os.path.basename(path))]
                        media = TLRPC.TL_inputMediaUploadedDocument(file=source, mime_type=mime,
                                                                    attributes=_tl().Vector(attributes),
                                                                    force_file=media_kind == 'document')
                    if task.done():
                        return
                    sending = send_media(peer, media, caption=caption, reply_to=reply_to,
                                         entities=entities, silent=silent, account=index)
                    task._cancel_transfer = sending.cancel
                    if task.done():
                        sending.cancel()
                    else:
                        _pipe(sending, task)
                except BaseException as error:
                    _settle(task, error=error)

            uploaded.add_done_callback(finished)
            try:
                _native_upload(path, index, uploaded)
            except BaseException as error:
                _settle(uploaded, error=error)
            return
        from onegram.emulation import telegram_sending, telegram_tgnet
        if telegram_tgnet._onegram is None:
            raise SDKError('File uploads require the native Onegram network host')
        task._cancel_transfer = lambda: telegram_sending.cancel_upload(path)

        def uploaded(source):
            try:
                media_kind = kind or telegram_sending.file_kind(path)
                mime = mimetypes.guess_type(path)[0] or 'application/octet-stream'
                if media_kind == 'photo':
                    media = TLRPC.TL_inputMediaUploadedPhoto(file=source)
                else:
                    attrs = telegram_sending._media_attributes(media_kind, path, mime)
                    media = TLRPC.TL_inputMediaUploadedDocument(file=source, mime_type=mime,
                                                                attributes=_tl().Vector(attrs),
                                                                force_file=media_kind == 'document')
                _pipe(send_media(peer, media, caption=caption, reply_to=reply_to,
                                 entities=entities, silent=silent, account=index), task)
            except BaseException as error:
                _settle(task, error=error)

        def finished(source, error):
            if error is not None:
                _delegate(task, None, error)
            elif not task.done():
                with scope.plugin(task._record):
                    _core.run_in_background(uploaded, source)

        telegram_sending.upload(index, path, finished, progress=task._progress)

    _background_start(task, begin)
    return task


def upload(path, *, account=None):
    index = _account(account)
    task = _new_task(transfer=True)
    path = os.fspath(path)

    def begin():
        if not os.path.isfile(path):
            raise FileNotFoundError(path)
        if task._record.platform == 'onegram':
            _native_upload(path, index, task)
            return
        from onegram.emulation import telegram_sending, telegram_tgnet
        if telegram_tgnet._onegram is None:
            raise SDKError('File uploads require the native Onegram network host')
        task._cancel_transfer = lambda: telegram_sending.cancel_upload(path)
        telegram_sending.upload(index, path, lambda result, error: _delegate(task, result, error),
                                progress=task._progress)

    _background_start(task, begin)
    return task


def download(media, path, *, account=None, thumb_size=''):
    index = _account(account)
    task = _new_task(transfer=True)
    path = os.fspath(path)
    if not isinstance(thumb_size, str) or len(thumb_size) > 4 or (thumb_size and not thumb_size.isalnum()):
        raise ValueError('Invalid Telegram thumbnail size')

    def begin():
        if task._record.platform == 'onegram':
            import _onegram
            if index != _accounts.selected_account():
                raise SDKError('The requested account is not active')
            source = getattr(media, 'raw', media)
            if hasattr(source, 'document') and source.document is not None:
                source = source.document
            elif hasattr(source, 'photo') and source.photo is not None:
                source = source.photo
            kind = type(source).__name__
            if kind not in ('TL_document', 'TL_photo'):
                raise SDKError('Native download expects a Telegram photo or document')
            if thumb_size and kind != 'TL_photo':
                raise SDKError('Photo thumbnail size requires a Telegram photo')
            location = {
                'kind': 'photo' if kind == 'TL_photo' else 'document',
                'datacenter': int(source.dc_id),
                'id': int(source.id),
                'access_hash': int(source.access_hash),
                'file_reference': bytes(source.file_reference or b''),
                'size': int(getattr(source, 'size', 0) or 0),
                'thumb_size': thumb_size,
            }

            def finished(result, error):
                if error is not None:
                    _settle(task, error=TelegramError(0, error))
                else:
                    _settle(task, result=result)

            token = _onegram.download_file(location, path, task._progress, finished)
            task._cancel_transfer = lambda: _onegram.cancel_download(token)
            return
        from onegram.emulation import telegram_core
        if not telegram_core.available():
            raise SDKError('File downloads require the native Onegram host on iOS')
        task._cancel_transfer = lambda: telegram_core.cancel_download(path)

        def finished(result, error):
            if error is not None:
                _settle(task, error=TelegramError(0, error))
            else:
                _settle(task, result=result)

        telegram_core.download(getattr(media, 'raw', media), path, task._progress, finished)

    _background_start(task, begin)
    return task


def get_history(peer, *, limit=100, offset_id=0, offset_date=0, add_offset=0,
                min_id=0, max_id=0, account=None):
    def build(resolved):
        return TLRPC.TL_messages_getHistory(peer=resolved.raw, limit=int(limit), offset_id=int(offset_id),
                                            offset_date=int(offset_date), add_offset=int(add_offset),
                                            min_id=int(min_id), max_id=int(max_id), hash=0)

    task = _new_task()
    _pipe(_peer_action(peer, build, account), task, _wrap_messages)
    return task


def search_messages(peer, query, *, limit=100, offset_id=0, min_date=0, max_date=0,
                    filter=None, account=None):
    def build(resolved):
        return TLRPC.TL_messages_search(peer=resolved.raw, q=str(query),
                                        filter=filter or TLRPC.TL_inputMessagesFilterEmpty(),
                                        min_date=int(min_date), max_date=int(max_date),
                                        offset_id=int(offset_id), add_offset=0, limit=int(limit),
                                        max_id=0, min_id=0, hash=0)

    task = _new_task()
    _pipe(_peer_action(peer, build, account), task, _wrap_messages)
    return task


def get_messages(peer, ids, *, account=None):
    def build(resolved):
        values = _tl().Vector([TLRPC.TL_inputMessageID(id=int(item)) for item in ids])
        if resolved.kind == 'channel':
            return TLRPC.TL_channels_getMessages(
                channel=TLRPC.TL_inputChannel(channel_id=-resolved.id,
                                              access_hash=resolved.raw.access_hash), id=values)
        return TLRPC.TL_messages_getMessages(id=values)

    task = _new_task()
    _pipe(_peer_action(peer, build, account), task, _wrap_messages)
    return task


def get_user(peer, *, account=None):
    def build(resolved):
        if resolved.kind != 'user':
            raise SDKError('get_user() requires a user peer')
        raw = resolved.raw
        user = TLRPC.TL_inputUserSelf() if type(raw).__name__ == 'TL_inputPeerSelf' else TLRPC.TL_inputUser(
            user_id=resolved.id, access_hash=int(raw.access_hash))
        return TLRPC.TL_users_getUsers(id=_tl().Vector([user]))

    task = _new_task()
    _pipe(_peer_action(peer, build, account), task,
          lambda result: _wrap_user(result[0]) if result else None)
    return task


def get_chat(peer, *, account=None):
    def build(resolved):
        if resolved.kind == 'user':
            raise SDKError('get_chat() requires a chat or channel')
        if resolved.kind == 'channel':
            return TLRPC.TL_channels_getChannels(id=_tl().Vector([
                TLRPC.TL_inputChannel(channel_id=-resolved.id, access_hash=resolved.raw.access_hash)]))
        return TLRPC.TL_messages_getChats(id=_tl().Vector([-resolved.id]))

    task = _new_task()
    _pipe(_peer_action(peer, build, account), task,
          lambda result: _wrap_chat(result.chats[0]) if result.chats else None)
    return task


def send_reaction(peer, message_id, reactions, *, big=False, account=None):
    def build(resolved):
        items = reactions if isinstance(reactions, (list, tuple)) else ([] if reactions is None else [reactions])
        values = []
        for item in items:
            if isinstance(item, str):
                values.append(TLRPC.TL_reactionEmoji(emoticon=item))
            elif isinstance(item, int):
                values.append(TLRPC.TL_reactionCustomEmoji(document_id=item))
            else:
                values.append(item)
        return TLRPC.TL_messages_sendReaction(peer=resolved.raw, msg_id=int(message_id),
                                               reaction=_tl().Vector(values), big=bool(big))

    return _peer_action(peer, build, account)


def read_history(peer, *, max_id=0, account=None):
    def build(resolved):
        if resolved.kind == 'channel':
            return TLRPC.TL_channels_readHistory(
                channel=TLRPC.TL_inputChannel(channel_id=-resolved.id,
                                              access_hash=resolved.raw.access_hash), max_id=int(max_id))
        return TLRPC.TL_messages_readHistory(peer=resolved.raw, max_id=int(max_id))

    return _peer_action(peer, build, account)


def _cache_controller(account):
    from onegram.emulation.telegram_messages import MessagesController
    return MessagesController.getInstance(_account(account))


def _cached_peer(identifier, account):
    import _onegram
    if int(account) != _accounts.selected_account():
        raise SDKError('The requested account is not active')
    return _onegram.cached_peer(int(identifier))


def me(*, account=None):
    from onegram import accounts as native_accounts
    identifier = native_accounts.client_user_id(_account(account))
    if not identifier:
        raise SDKError('The current account has no cached user ID')
    return user(identifier, account=account)


def user(identifier, *, account=None):
    if _core.current_plugin().platform == 'onegram':
        data = _cached_peer(int(identifier), _account(account))
        if data is None or data['kind'] != 'user':
            raise SDKError('User %s is not available in the Onegram cache' % identifier)
        raw = SimpleNamespace(**data)
        return _wrap_user(raw)
    cached = _cache_controller(account).getUser(int(identifier))
    if cached is None:
        raise SDKError('User %s is not available in the Onegram cache' % identifier)
    return _wrap_user(cached)


def chat(identifier, *, account=None):
    if _core.current_plugin().platform == 'onegram':
        data = _cached_peer(-abs(int(identifier)), _account(account))
        if data is None or data['kind'] not in ('chat', 'channel'):
            raise SDKError('Chat %s is not available in the Onegram cache' % identifier)
        return _wrap_chat(SimpleNamespace(**data))
    cached = _cache_controller(account).getChat(abs(int(identifier)))
    if cached is None:
        raise SDKError('Chat %s is not available in the Onegram cache' % identifier)
    return _wrap_chat(cached)


def message(peer, identifier, *, account=None):
    if _core.current_plugin().platform == 'onegram':
        import _onegram
        if _account(account) != _accounts.selected_account():
            raise SDKError('The requested account is not active')
        dialog = int(getattr(peer, 'id', peer))
        data = _onegram.cached_message(int(identifier), dialog)
        if data is None:
            raise SDKError('Message %s is not available in the Onegram cache' % identifier)
        raw = SimpleNamespace(**data, message=data['text'])
        return _wrap_message(raw)
    from onegram.emulation import telegram_bridge, telegram_core
    if not telegram_core.available():
        raise SDKError('The message database requires the native Onegram host on iOS')
    dialog = int(getattr(peer, 'id', peer))
    native = telegram_core.message(int(identifier), telegram_core.peer_id_for_dialog(dialog))
    if native is None:
        raise SDKError('Message %s is not available in the Onegram cache' % identifier)
    raw = telegram_bridge.message_from_native(native, dialog)
    return _wrap_message(raw)


def dialogs(*, account=None, limit=200, folder_id=0):
    if _core.current_plugin().platform == 'onegram':
        import _onegram
        if threading.current_thread() is threading.main_thread():
            raise SDKError('Reading the dialogs cache requires a background thread')
        if _account(account) != _accounts.selected_account():
            raise SDKError('The requested account is not active')
        result = _onegram.cached_dialogs(int(limit), int(folder_id))
        if result is None:
            raise SDKError('The native dialogs cache is not available')
        return [SimpleNamespace(**item) for item in result]
    result = _cache_controller(account).getDialogs(0)
    if result is None:
        raise SDKError('The dialogs cache is not available for this account')
    return list(result)


def on_update(types=None):
    if types is None:
        kinds = None
    else:
        sequence = (types,) if isinstance(types, (str, type)) else tuple(types)
        kinds = frozenset(item if isinstance(item, str) else item.__name__ for item in sequence)

    def register(callback):
        from onegram import plugins
        record = _core.current_plugin()
        registry = plugins.manager().hooks
        key = object()
        from onegram.tl_registry import hookable_constructors
        names = {name for _, name, category in hookable_constructors() if category == 'update'}
        short = {name for _, name, category in hookable_constructors()
                 if category == 'updates' and name in ('TL_updateShortMessage', 'TL_updateShortChatMessage',
                                                        'TL_updateShortSentMessage')}
        registered = names if kinds is None else {
            name for name in names if name in kinds or name.rsplit('$', 1)[-1] in kinds
        }
        containers = short if kinds is None else short.intersection(kinds)
        if kinds is not None and not registered and not containers:
            raise SDKError('No update constructors match %s' % sorted(kinds))

        def observed(account, container, updates):
            from onegram.analysis import CAP_READ_UPDATES
            if CAP_READ_UPDATES not in record.manager.allowed_capabilities(record):
                return
            for raw in updates:
                with scope.plugin(record), scope.account(account):
                    _core.run_in_background(callback, Update(type(raw).__name__, raw, int(account)))

        registry.set_observer(key, observed, registered, containers, ())
        _core.add_cleanup(lambda: registry.set_observer(key, None, (), ()))
        return callback

    return register


def on_new_message(filters=None):
    criteria = dict(filters or {})
    regex = re.compile(criteria['text_regex']) if criteria.get('text_regex') is not None else None

    def register(callback):
        def received(update):
            value = update.message
            if value is None:
                return
            if criteria.get('chat') is not None:
                chat_id = getattr(value.peer, 'channel_id', None) or getattr(value.peer, 'chat_id', None) or getattr(value.peer, 'user_id', None)
                if chat_id != abs(int(criteria['chat'])):
                    return
            if criteria.get('from') is not None:
                sender = getattr(value.raw, 'from_id', None)
                sender_id = getattr(sender, 'user_id', None) if sender is not None else getattr(value.raw, 'from_id', None)
                if sender_id != int(criteria['from']):
                    return
            if regex is not None and regex.search(value.text) is None:
                return
            if criteria.get('media_type') is not None:
                media = getattr(value.raw, 'media', None)
                if type(media).__name__.removeprefix('TL_messageMedia').lower() != criteria['media_type'].lower():
                    return
            callback(value)

        on_update(('TL_updateNewMessage', 'TL_updateNewChannelMessage',
                   'TL_updateShortMessage', 'TL_updateShortChatMessage'))(received)
        return callback

    return register


def _intercept(kind, match):
    def register(callback):
        from onegram import plugins
        record = _core.current_plugin()
        registry = plugins.manager().hooks
        if kind == 'send':
            def bridge(parameters):
                values = SendingParams(parameters)
                result = callback(values)
                if result is CANCEL:
                    return CANCEL
                if isinstance(result, dict):
                    return dict(result)
                return dict(values)

            handler = bridge
        elif kind == 'response':
            def bridge(request, response, error):
                failure = TelegramError(error.code, error.text) if error is not None else None
                return callback(request, response, failure)

            handler = bridge
        else:
            handler = callback
        token = registry.add_sdk(record, kind, match, handler)
        if kind == 'request' and callable(match) and not isinstance(match, type):
            record.logger.warning('SDK intercept_request(predicate) evaluates Python for every network request; prefer a TL constructor name')
        _core.add_cleanup(lambda: registry.remove_sdk(token))
        return callback

    return register


def intercept_request(match):
    return _intercept('request', match)


def intercept_response(match):
    return _intercept('response', match)


def on_sending(handler=None):
    if handler is None:
        return lambda callback: _intercept('send', None)(callback)
    return _intercept('send', None)(handler)


__all__ = ['Account', 'CANCEL', 'Chat', 'Message', 'Peer', 'SendingParams', 'TelegramError', 'TLRPC',
           'TransferTask', 'Update', 'User', 'accounts', 'call', 'chat', 'current',
           'delete_messages', 'dialogs', 'download', 'edit_message', 'forward_messages',
           'get_chat', 'get_history', 'get_messages', 'get_user', 'intercept_request',
           'intercept_response', 'me', 'message', 'on_new_message', 'on_sending',
           'on_update', 'read_history', 'resolve', 'search_messages', 'send_file',
           'send_media', 'send_message', 'send_reaction', 'tl', 'upload', 'user']
