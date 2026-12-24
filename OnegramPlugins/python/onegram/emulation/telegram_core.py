import threading

from onegram import objc
from onegram.protected_updates import SERVICE_USER_ID

_lock = threading.RLock()
_state = {}


def available():
    from onegram.native import native_views
    return native_views.available()


def _class(name):
    from onegram.native import uikit
    return uikit.cls(name)


def host():
    return _class('TGPluginHost')


def database():
    if not available():
        return None
    return _class('TGDatabase').send('instance')


def networking():
    if not available():
        return None
    return _class('TGTelegramNetworking').send('maybeInstance')


def network_available():
    instance = networking()
    if instance is None:
        return False
    return bool(instance.send('isNetworkAvailable'))


def global_time():
    import time
    instance = networking()
    if instance is None:
        return time.time()
    return float(instance.send('globalTime'))


def peer_id_for_dialog(dialog_id):
    dialog_id = int(dialog_id)
    if not available():
        return dialog_id
    return int(host().send('peerIdForDialogId:', dialog_id))


def dialog_id_for_peer(peer_id):
    peer_id = int(peer_id)
    if not available():
        return peer_id
    return int(host().send('dialogIdForPeerId:', peer_id))


def _string(value):
    return objc.to_python(value) if value is not None else None


def user(uid):
    instance = database()
    if instance is None or not uid:
        return None
    return instance.send('loadUser:', int(uid))


def users(uids):
    instance = database()
    if instance is None:
        return {}
    array = objc.to_foundation([int(uid) for uid in uids])
    result = instance.send('loadUsersForUserIds:', array)
    if result is None:
        return {}
    output = {}
    keys = result.send('allKeys')
    for index in range(keys.send('count')):
        key = keys.send('objectAtIndex:', index)
        output[int(objc.to_python(key))] = result.send('objectForKey:', key)
    return output


def conversation(peer_id):
    instance = database()
    if instance is None or not peer_id:
        return None
    return instance.send('loadConversationWithId:', int(peer_id))


def encrypted_conversation(encrypted_id):
    instance = database()
    if instance is None or not encrypted_id:
        return None
    signed = int(encrypted_id) & 0xffffffff
    signed = signed - (1 << 32) if signed & 0x80000000 else signed
    peer_id = int(instance.send('peerIdForEncryptedConversationId:createIfNecessary:', signed, False))
    if peer_id == 0:
        return None
    conversation = instance.send('loadConversationWithId:', peer_id)
    if conversation is None:
        return None
    return {'conversation': conversation, 'peer_id': peer_id, 'encrypted_id': signed,
            'participant_id': int(instance.send('encryptedParticipantIdForConversationId:', peer_id)),
            'creator': bool(instance.send('encryptedConversationIsCreator:', peer_id)),
            'layer': int(instance.send('peerLayer:', peer_id)),
            'ttl': int(instance.send('messageLifetimeForPeerId:', peer_id))}


def message(mid, peer_id):
    peer_id = int(peer_id)
    if peer_id == SERVICE_USER_ID:
        return None
    instance = database()
    if instance is None:
        return None
    result = instance.send('loadMessageWithMid:peerId:', int(mid), peer_id)
    if result is not None and SERVICE_USER_ID in (result.send('cid'), result.send('fromUid')):
        return None
    return result


def contacts():
    instance = database()
    if instance is None:
        return []
    result = instance.send('loadContactUsers')
    if result is None:
        return []
    return [result.send('objectAtIndex:', index) for index in range(result.send('count'))]


def language_code():
    if available() and host().responds('languageCode'):
        return _string(host().send('languageCode'))
    return None


def application():
    return _class('UIApplication').send('sharedApplication')


def open_url(url):
    if not available():
        return False
    from onegram.native import uikit
    nsurl = _class('NSURL').send('URLWithString:', str(url))
    if nsurl is None:
        return False
    target = application()
    if target.responds('openURL:forceNative:'):
        return bool(target.send('openURL:forceNative:', nsurl, True))
    return uikit.open_url(url)


def open_document(path):
    if not available() or not path:
        return False
    nsurl = _class('NSURL').send('fileURLWithPath:', str(path))
    delegate = application().send('delegate')
    if delegate is not None and delegate.responds('handleOpenDocument:animated:'):
        delegate.send('handleOpenDocument:animated:', nsurl, True)
        return True
    return False


def share(text, paths):
    if not available():
        return False
    from onegram import scope
    context = scope.capture()
    account = selected_account()
    files = [str(path) for path in paths or ()]

    def chosen(peer_ids, comment):
        from onegram.emulation import telegram_sending
        dialogs = [dialog_id_for_peer(int(peer)) for peer in objc.to_python(peer_ids) or ()]
        context.run(telegram_sending.share, account, dialogs, text, files, _string(comment) if comment is not None else None)
    block = objc.Block(chosen, 'v@@')
    try:
        return bool(host().send('presentShareWithText:paths:completion:', objc.to_foundation(text or ''), objc.to_foundation(files), block))
    finally:
        block.release()


def application_context():
    context = _state.get('application_context')
    if context is None:
        from onegram.emulation.telegram_messenger import ApplicationLoaderImpl
        with _lock:
            context = _state.get('application_context')
            if context is None:
                context = ApplicationLoaderImpl()
                _state['application_context'] = context
    return context


def selected_account():
    from onegram import accounts
    return accounts.selected_account()


def apply_updates(data):
    if not available():
        return False
    return bool(host().send('applyUpdatesData:', objc.to_foundation(bytes(data))))


def document_path(document):
    if not available() or document is None:
        return None
    file_name = None
    for attribute in getattr(document, 'attributes', None) or ():
        if type(attribute).__name__ == 'TL_documentAttributeFilename':
            file_name = attribute.file_name
    value = host().send('localPathForDocumentId:version:fileName:', int(document.id), int(getattr(document, 'version', 0) or 0), objc.to_foundation(file_name or ''))
    path = _string(value)
    import os
    return path if path and os.path.exists(path) else None


_downloads_lock = threading.Lock()
_downloads = {}


def _file_location(attachment):
    name = type(attachment).__name__
    if name in ('TL_document', 'TL_document_layer142'):
        return {'kind': 'document', 'id': int(attachment.id), 'access_hash': int(attachment.access_hash),
                'file_reference': bytes(getattr(attachment, 'file_reference', b'') or b''), 'thumb_size': '',
                'datacenter': int(getattr(attachment, 'dc_id', 0) or 0), 'size': int(getattr(attachment, 'size', 0) or 0)}
    if name == 'TL_photo':
        sizes = [size for size in getattr(attachment, 'sizes', None) or () if getattr(size, 'type', None)]
        best = max(sizes, key=lambda size: int(getattr(size, 'w', 0) or 0) * int(getattr(size, 'h', 0) or 0)) if sizes else None
        return {'kind': 'photo', 'id': int(attachment.id), 'access_hash': int(attachment.access_hash),
                'file_reference': bytes(getattr(attachment, 'file_reference', b'') or b''),
                'thumb_size': getattr(best, 'type', 'y') if best is not None else 'y',
                'datacenter': int(getattr(attachment, 'dc_id', 0) or 0),
                'size': int(getattr(best, 'size', 0) or 0) if best is not None else 0}
    raise ValueError('Unsupported download target %s' % name)


def download(attachment, path, progress, finished):
    if not available():
        finished(None, 'NOT_AVAILABLE')
        return None
    from onegram import scope
    location = _file_location(attachment)
    context = scope.capture()
    key = str(path)

    def completed(result, error):
        with _downloads_lock:
            _downloads.pop(key, None)
        context.run(finished, _string(result) if result is not None else None, _string(error) if error is not None else None)
    progress_block = objc.Block(lambda loaded, total: context.run(progress, loaded, total), 'vqq')
    finished_block = objc.Block(completed, 'v@@')
    try:
        token = host().send('downloadFileLocation:toPath:progress:completion:', objc.to_foundation(location), objc.ns_string(key), progress_block, finished_block)
    finally:
        progress_block.release()
        finished_block.release()
    if token is not None:
        with _downloads_lock:
            _downloads[key] = token
    return token


def cancel_download(path):
    with _downloads_lock:
        token = _downloads.pop(str(path), None)
    if token is not None and available():
        host().send('cancelDownload:', token)


def cancel_upload(path):
    from onegram.emulation import telegram_sending
    telegram_sending.cancel_upload(str(path))


def music_player():
    if not available():
        return None
    return host().send('musicPlayer')


def switch_account(index):
    if not available():
        return False
    return bool(host().send('switchToAccountIndex:', int(index)))


def passcode_locked():
    if not available():
        return False
    delegate = application().send('delegate')
    return bool(delegate is not None and delegate.responds('isCurrentlyLocked') and delegate.send('isCurrentlyLocked'))


def register_push():
    if not available():
        return False
    from onegram.native import native_views

    def apply():
        target = application()
        if target.responds('registerForRemoteNotifications'):
            target.send('registerForRemoteNotifications')
        elif target.responds('registerForRemoteNotificationTypes:'):
            target.send('registerForRemoteNotificationTypes:', 7)
    native_views._main(apply)
    return True


def conversations(folder_id=-1, limit=0):
    if not available():
        return []
    result = host().send('conversationsInFolder:limit:', int(folder_id), int(limit))
    if result is None:
        return []
    return [result.send('objectAtIndex:', index) for index in range(result.send('count'))]
