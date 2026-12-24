import hashlib
import mimetypes
import os
import random
import threading

from onegram import scope, sink, tl
from onegram.emulation import telegram_core

_PART_SIZE = 512 * 1024
_BIG_FILE = 10 * 1024 * 1024
_random = random.SystemRandom()


def _containers():
    return tl.containers()['TLRPC']


def _random_id():
    return _random.randint(1, (1 << 63) - 1)


def _connections(account):
    from onegram.emulation.telegram_tgnet import ConnectionsManager
    return ConnectionsManager.getInstance(account)


def _controller(account):
    from onegram.emulation.telegram_messages import MessagesController
    return MessagesController.getInstance(account)


def _apply(response):
    if response is None:
        return
    try:
        telegram_core.apply_updates(response.toByteArray())
    except Exception:
        sink.report_exception('Applying updates')


def _request(account, request, callback=None):
    context = scope.capture()

    def complete(response, error):
        if error is None:
            name = type(response).__name__
            if name.startswith('TL_updates') or name.startswith('TL_updateShort'):
                _apply(response)
        if callback is not None:
            context.run(callback, response, error)
        elif error is not None:
            sink.write(6, 'pysdk', '%s failed: %s %s' % (type(request).__name__, getattr(error, 'code', ''), getattr(error, 'text', error)))
    return _connections(account).sendRequest(request, complete)


def _reply_to(account, dialog_id, reply, top, quote=None):
    containers = _containers()
    if reply is None and top is None:
        return None
    reply_id = _message_id(reply)
    top_id = _message_id(top)
    if not reply_id and not top_id:
        return None
    header = containers['TL_inputReplyToMessage']()
    header.reply_to_msg_id = reply_id or top_id
    if top_id and top_id != header.reply_to_msg_id:
        header.top_msg_id = top_id
    if quote is not None:
        text = getattr(quote, 'text', None)
        if text:
            header.quote_text = str(text)
            entities = getattr(quote, 'entities', None)
            if entities:
                header.quote_entities = tl.Vector(list(entities))
            header.quote_offset = int(getattr(quote, 'start', 0) or 0)
    reply_dialog = _message_dialog(reply)
    if reply_dialog and reply_dialog != dialog_id:
        header.reply_to_peer_id = _controller(account).getInputPeer(reply_dialog)
    return header


def _message_id(value):
    if value is None:
        return 0
    if isinstance(value, int):
        return value
    owner = getattr(value, 'messageOwner', None)
    if owner is not None:
        return int(owner.id)
    return int(getattr(value, 'id', 0) or 0)


def _message_dialog(value):
    if value is None or isinstance(value, int):
        return 0
    getter = getattr(value, 'getDialogId', None)
    if getter is not None:
        return int(getter())
    return int(getattr(value, 'dialog_id', 0) or 0)


def _entities(params, text):
    entities = getattr(params, 'entities', None)
    if entities:
        return list(entities)
    return []


def _common(request, params, account, dialog_id):
    request.peer = _controller(account).getInputPeer(dialog_id)
    request.random_id = _random_id()
    request.silent = not bool(getattr(params, 'notify', True))
    schedule = int(getattr(params, 'scheduleDate', 0) or 0)
    if schedule:
        request.schedule_date = schedule
    reply = _reply_to(account, dialog_id, getattr(params, 'replyToMsg', None), getattr(params, 'replyToTopMsg', None), getattr(params, 'replyQuote', None))
    if reply is not None:
        request.reply_to = reply
    markup = getattr(params, 'replyMarkup', None)
    if markup is not None:
        request.reply_markup = markup
    if getattr(params, 'invert_media', False):
        request.invert_media = True
    effect = int(getattr(params, 'effect_id', 0) or 0)
    if effect:
        request.effect = effect
    shortcut = getattr(params, 'quick_reply_shortcut', None)
    if shortcut:
        request.quick_reply_shortcut = _containers()['TL_inputQuickReplyShortcut'](shortcut=str(shortcut))
    stars = int(getattr(params, 'payStars', 0) or 0)
    if stars:
        request.allow_paid_stars = stars
    return request


def _input_photo(photo):
    return _containers()['TL_inputPhoto'](id=photo.id, access_hash=photo.access_hash, file_reference=getattr(photo, 'file_reference', b'') or b'')


def _input_document(document):
    return _containers()['TL_inputDocument'](id=document.id, access_hash=document.access_hash, file_reference=getattr(document, 'file_reference', b'') or b'')


def send(account, params):
    containers = _containers()
    dialog_id = int(getattr(params, 'peer', 0) or 0)
    if not dialog_id:
        raise ValueError('SendMessageParams.peer is required')
    caption = getattr(params, 'caption', None)
    message = getattr(params, 'message', None)
    text = str(message if message is not None else (caption or ''))
    media = None
    ttl = int(getattr(params, 'ttl', 0) or 0)
    spoiler = bool(getattr(params, 'hasMediaSpoilers', False))
    if getattr(params, 'photo', None) is not None and getattr(params.photo, 'access_hash', 0):
        media = containers['TL_inputMediaPhoto'](id=_input_photo(params.photo), spoiler=spoiler)
        if ttl:
            media.ttl_seconds = ttl
    elif getattr(params, 'document', None) is not None and getattr(params.document, 'access_hash', 0):
        media = containers['TL_inputMediaDocument'](id=_input_document(params.document), spoiler=spoiler)
        if ttl:
            media.ttl_seconds = ttl
    elif getattr(params, 'location', None) is not None:
        location = params.location
        geo = getattr(location, 'geo', None)
        point = containers['TL_inputGeoPoint'](lat=float(getattr(geo, 'lat', 0.0)), long=float(getattr(geo, 'long', 0.0)))
        if getattr(location, 'title', None):
            media = containers['TL_inputMediaVenue'](geo_point=point, title=location.title, address=getattr(location, 'address', '') or '', provider=getattr(location, 'provider', '') or '', venue_id=getattr(location, 'venue_id', '') or '', venue_type=getattr(location, 'venue_type', '') or '')
        else:
            media = containers['TL_inputMediaGeoPoint'](geo_point=point)
    elif getattr(params, 'user', None) is not None and caption is None and message is None:
        user = params.user
        media = containers['TL_inputMediaContact'](phone_number=getattr(user, 'phone', '') or '', first_name=getattr(user, 'first_name', '') or '', last_name=getattr(user, 'last_name', '') or '', vcard='')
    elif getattr(params, 'poll', None) is not None:
        media = containers['TL_inputMediaPoll'](poll=params.poll.poll if hasattr(params.poll, 'poll') else params.poll)
    elif getattr(params, 'path', None):
        return send_file(account, 'photo' if file_kind(params.path) == 'photo' else 'document', params.path, text or None, dialog_id, getattr(params, 'replyToMsg', None), getattr(params, 'replyToTopMsg', None), None, params)
    if media is not None:
        request = _common(containers['TL_messages_sendMedia'](), params, account, dialog_id)
        request.media = media
        request.message = text
        entities = _entities(params, text)
        if entities:
            request.entities = tl.Vector(entities)
        return _request(account, request)
    if not text:
        raise ValueError('Message text is empty')
    request = _common(containers['TL_messages_sendMessage'](), params, account, dialog_id)
    request.message = text
    request.no_webpage = not bool(getattr(params, 'searchLinks', True)) and getattr(params, 'webPage', None) is None
    entities = _entities(params, text)
    if entities:
        request.entities = tl.Vector(entities)
    return _request(account, request)


_uploads_lock = threading.Lock()
_uploads = {}


def cancel_upload(path):
    with _uploads_lock:
        upload_task = _uploads.get(str(path))
    if upload_task is not None:
        upload_task.cancel()


def upload_data_available(path, available, final_size):
    with _uploads_lock:
        upload_task = _uploads.get(str(path))
    if upload_task is not None:
        upload_task.data_available(int(available), int(final_size))


class _Upload(object):
    def __init__(self, account, path, done, estimated=0, progress=None, force_small=False):
        self.account = account
        self.path = path
        self.done = done
        self.progress = progress
        self.streaming = int(estimated) > 0
        self.final_size = 0 if self.streaming else os.path.getsize(path)
        self.available = 0 if self.streaming else self.final_size
        expected = int(estimated) if self.streaming else self.final_size
        self.big = expected > _BIG_FILE and not force_small
        self.file_id = _random_id()
        self.digest = hashlib.md5()
        self.context = scope.capture()
        self.lock = threading.Lock()
        self.cancelled = False
        self.finished = False
        self.waiting = None
        self.uploaded = 0

    def _parts(self):
        return max(1, (self.final_size + _PART_SIZE - 1) // _PART_SIZE) if self.final_size else -1

    def start(self):
        with _uploads_lock:
            _uploads[self.path] = self
        self._send_part(0)

    def cancel(self):
        with self.lock:
            self.cancelled = True
            waiting = self.waiting
            self.waiting = None
        if waiting is not None:
            self._finish(None, tl.make_error(-1, 'UPLOAD_CANCELLED'))

    def data_available(self, available, final_size):
        with self.lock:
            self.available = max(self.available, available)
            if final_size > 0:
                self.final_size = final_size
                self.available = final_size
            waiting = self.waiting
            self.waiting = None
        if waiting is not None:
            self._send_part(waiting)

    def _finish(self, input_file, error):
        with self.lock:
            if self.finished:
                return
            self.finished = True
        with _uploads_lock:
            if _uploads.get(self.path) is self:
                del _uploads[self.path]
        self.context.copy().run(self.done, input_file, error)

    def _send_part(self, index):
        with self.lock:
            if self.cancelled:
                cancelled = True
            else:
                cancelled = False
                end = (index + 1) * _PART_SIZE
                if self.final_size:
                    ready = self.available >= min(end, self.final_size)
                else:
                    ready = self.available > end
                if not ready:
                    self.waiting = index
                    return
        if cancelled:
            self._finish(None, tl.make_error(-1, 'UPLOAD_CANCELLED'))
            return
        containers = _containers()
        with open(self.path, 'rb') as handle:
            handle.seek(index * _PART_SIZE)
            chunk = handle.read(_PART_SIZE)
        parts = self._parts()
        last = parts != -1 and index + 1 >= parts
        if not self.big:
            self.digest.update(chunk)
            request = containers['TL_upload_saveFilePart'](file_id=self.file_id, file_part=index, bytes=chunk)
        else:
            request = containers['TL_upload_saveBigFilePart'](file_id=self.file_id, file_part=index, file_total_parts=parts, bytes=chunk)

        def complete(response, error):
            if error is not None:
                self._finish(None, error)
                return
            self.uploaded += len(chunk)
            if self.progress is not None:
                total = self.final_size or max(self.available, self.uploaded)
                self.context.copy().run(self.progress, self.uploaded, total)
            if not last:
                self._send_part(index + 1)
                return
            name = os.path.basename(self.path)
            if self.big:
                input_file = containers['TL_inputFileBig'](id=self.file_id, parts=parts, name=name)
            else:
                input_file = containers['TL_inputFile'](id=self.file_id, parts=parts, name=name, md5_checksum=self.digest.hexdigest())
            self._finish(input_file, None)
        _connections(self.account).sendRequest(request, complete, 0)


def upload(account, path, done, estimated=0, progress=None, force_small=False):
    _Upload(account, path, done, estimated, progress, force_small).start()


def _media_attributes(kind, path, mime):
    from onegram.emulation import media_probe
    containers = _containers()
    attributes = [containers['TL_documentAttributeFilename'](file_name=os.path.basename(path))]
    info = media_probe.probe(path)
    if kind in ('video', 'round', 'gif'):
        video = containers['TL_documentAttributeVideo'](w=int(info.get('width', 0)), h=int(info.get('height', 0)), duration=float(info.get('duration', 0.0)), supports_streaming=True, round_message=kind == 'round')
        attributes.append(video)
        if kind == 'gif':
            attributes.append(containers['TL_documentAttributeAnimated']())
    elif kind in ('audio', 'voice'):
        audio = containers['TL_documentAttributeAudio'](duration=float(info.get('duration', 0.0)), voice=kind == 'voice', title=info.get('title'), performer=info.get('performer'))
        attributes.append(audio)
    elif kind == 'document' and (mime or '').startswith('image/') and info.get('width'):
        attributes.append(containers['TL_documentAttributeImageSize'](w=int(info['width']), h=int(info['height'])))
    return attributes


def send_file(account, kind, path, caption, dialog_id, reply_to=None, reply_top=None, mime=None, params=None, attributes=None, spoiler=False, high_quality=False):
    from onegram.emulation.telegram_messenger import SendMessagesHelper
    if hasattr(path, 'getAbsolutePath'):
        path = path.getAbsolutePath()
    path = str(path)
    if not os.path.isfile(path):
        raise FileNotFoundError(path)
    if params is None:
        params = SendMessagesHelper.SendMessageParams()
        params.peer = int(dialog_id)
        params.replyToMsg = reply_to
        params.replyToTopMsg = reply_top
    containers = _containers()
    mime = mime or mimetypes.guess_type(path)[0] or 'application/octet-stream'
    spoiler = spoiler or bool(getattr(params, 'hasMediaSpoilers', False))
    entities = _entities(params, caption)
    ttl = int(getattr(params, 'ttl', 0) or 0)

    def uploaded(input_file, error):
        if error is not None:
            sink.write(6, 'pysdk', 'Upload of %s failed: %s' % (path, getattr(error, 'text', error)))
            return
        if kind == 'photo':
            media = containers['TL_inputMediaUploadedPhoto'](file=input_file, spoiler=spoiler)
        else:
            media = containers['TL_inputMediaUploadedDocument'](file=input_file, mime_type=mime, spoiler=spoiler, force_file=kind == 'document')
            media.attributes = tl.Vector(list(attributes) if attributes is not None else _media_attributes(kind, path, mime))
            if kind in ('video', 'gif', 'round'):
                media.nosound_video = kind == 'gif'
        if ttl:
            media.ttl_seconds = ttl
        request = _common(containers['TL_messages_sendMedia'](), params, account, int(dialog_id))
        request.media = media
        request.message = '' if caption is None else str(caption)
        if entities:
            request.entities = tl.Vector(entities)
        _request(account, request)
    upload(account, path, uploaded)


def file_kind(path):
    mime = mimetypes.guess_type(str(path))[0] or ''
    if mime.startswith('image/') and mime != 'image/gif':
        return 'photo'
    if mime.startswith('video/'):
        return 'video'
    if mime.startswith('audio/'):
        return 'audio'
    return 'document'


def share(account, dialog_ids, text, paths, comment=None):
    from onegram.emulation.telegram_messenger import SendMessagesHelper
    for dialog_id in dialog_ids:
        if comment:
            send(account, SendMessagesHelper.SendMessageParams.of(str(comment), dialog_id))
        if text:
            send(account, SendMessagesHelper.SendMessageParams.of(str(text), dialog_id))
        for path in paths:
            send_file(account, file_kind(path), path, None, dialog_id)


def forward(account, message_object, dialog_id, silent=False, drop_author=False):
    containers = _containers()
    controller = _controller(account)
    source = message_object.getDialogId()
    request = containers['TL_messages_forwardMessages']()
    request.from_peer = controller.getInputPeer(source)
    request.to_peer = controller.getInputPeer(int(dialog_id))
    request.id = tl.Vector([message_object.getId()])
    request.random_id = tl.Vector([_random_id()])
    request.silent = bool(silent)
    request.drop_author = bool(drop_author)
    return _request(account, request)


def edit(account, message_object, text, entities=None, search_links=True, media=None, callback=None):
    containers = _containers()
    request = containers['TL_messages_editMessage']()
    request.peer = _controller(account).getInputPeer(message_object.getDialogId())
    request.id = message_object.getId()
    if text is not None:
        request.message = str(text)
    request.no_webpage = not search_links
    if entities:
        request.entities = tl.Vector(list(entities))
    if media is not None:
        request.media = media
    return _request(account, request, callback)


def edit_media(account, message_object, path, text=None, entities=None, spoiler=False, callback=None):
    containers = _containers()
    mime = mimetypes.guess_type(path)[0] or 'application/octet-stream'
    photo = mime.startswith('image/') and not mime.endswith('gif')

    def uploaded(input_file, error):
        if error is not None:
            if callback is not None:
                callback(None, error)
            return
        if photo:
            media = containers['TL_inputMediaUploadedPhoto'](file=input_file, spoiler=bool(spoiler))
        else:
            kind = 'video' if mime.startswith('video/') else ('audio' if mime.startswith('audio/') else 'document')
            media = containers['TL_inputMediaUploadedDocument'](file=input_file, mime_type=mime, spoiler=bool(spoiler))
            media.attributes = tl.Vector(_media_attributes(kind, path, mime))
        edit(account, message_object, text, entities, True, media, callback)
    upload(account, path, uploaded)


def react(account, message_object, reactions, big=False, add_to_recent=True):
    containers = _containers()
    request = containers['TL_messages_sendReaction']()
    request.peer = _controller(account).getInputPeer(message_object.getDialogId())
    request.msg_id = message_object.getId()
    items = []
    for reaction in reactions or ():
        if isinstance(reaction, str):
            items.append(containers['TL_reactionEmoji'](emoticon=reaction))
        elif isinstance(reaction, int):
            items.append(containers['TL_reactionCustomEmoji'](document_id=reaction))
        elif hasattr(reaction, 'emojicon') or hasattr(reaction, 'documentId'):
            if getattr(reaction, 'documentId', 0):
                items.append(containers['TL_reactionCustomEmoji'](document_id=int(reaction.documentId)))
            else:
                items.append(containers['TL_reactionEmoji'](emoticon=reaction.emojicon))
        else:
            items.append(reaction)
    request.reaction = tl.Vector(items)
    request.big = bool(big)
    request.add_to_recent = bool(add_to_recent)
    return _request(account, request)


def press_button(account, message_object, button):
    containers = _containers()
    request = containers['TL_messages_getBotCallbackAnswer']()
    request.peer = _controller(account).getInputPeer(message_object.getDialogId())
    request.msg_id = message_object.getId()
    data = getattr(button, 'data', None)
    if data is not None:
        request.data = bytes(data)

    def complete(response, error):
        if response is None or not getattr(response, 'message', None):
            if response is not None and getattr(response, 'url', None):
                telegram_core.open_url(response.url)
            return
        from onegram.native import native_views
        if getattr(response, 'alert', False):
            from onegram.emulation.telegram_alert import AlertDialog
            native_views.post(lambda: AlertDialog.Builder(telegram_core.application_context()).setMessage(response.message).setPositiveButton('OK', None).show())
        else:
            from onegram.emulation.telegram_components import BulletinFactory
            native_views.post(lambda: BulletinFactory()._simple('info', response.message).show())
    return _request(account, request, complete)

