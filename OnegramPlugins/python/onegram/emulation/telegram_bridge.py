import threading

from onegram import objc, sink, tl
from onegram.emulation import telegram_core

_cache_lock = threading.RLock()
_users = {}
_chats = {}


def TLRPC():
    return tl.containers()['TLRPC']


def _string(instance, name):
    value = instance.send(name) if instance.responds(name) else None
    if value is None:
        return None
    text = objc.to_python(value)
    return text if text else None


def _int(instance, name, default=0):
    if not instance.responds(name):
        return default
    return int(instance.send(name))


def _bool(instance, name):
    return bool(instance.send(name)) if instance.responds(name) else False


def _class_name(instance):
    return instance.objc_class.name


def remember_user(user):
    if user is not None and getattr(user, 'id', 0):
        with _cache_lock:
            _users[int(user.id)] = user


def remember_chat(chat):
    if chat is not None and getattr(chat, 'id', 0):
        with _cache_lock:
            _chats[int(chat.id)] = chat


def cached_user(uid):
    with _cache_lock:
        return _users.get(int(uid))


def cached_chat(chat_id):
    with _cache_lock:
        return _chats.get(int(chat_id))


def user_status(native):
    containers = TLRPC()
    try:
        presence = native.send('presence')
    except Exception:
        return containers['TL_userStatusEmpty']()
    online = bool(getattr(presence, 'online', False))
    last_seen = int(getattr(presence, 'lastSeen', 0))
    if online:
        expires = last_seen if last_seen > 0 else int(telegram_core.global_time()) + 300
        return containers['TL_userStatusOnline'](expires=expires)
    if last_seen > 0:
        return containers['TL_userStatusOffline'](was_online=last_seen)
    if last_seen == -2:
        return containers['TL_userStatusRecently']()
    if last_seen == -3:
        return containers['TL_userStatusLastWeek']()
    if last_seen == -4:
        return containers['TL_userStatusLastMonth']()
    return containers['TL_userStatusEmpty']()


def _profile_photo(native, kind):
    containers = TLRPC()
    small = _string(native, 'photoUrlSmall' if kind == 'user' else 'chatPhotoSmall')
    if not small:
        return containers['TL_userProfilePhotoEmpty']() if kind == 'user' else containers['TL_chatPhotoEmpty']()
    if kind == 'user':
        return containers['TL_userProfilePhoto'](dc_id=_dc_id(small))
    return containers['TL_chatPhoto'](dc_id=_dc_id(small))


def _dc_id(location):
    parts = str(location).split('_')
    try:
        return int(parts[0])
    except (ValueError, IndexError):
        return 0


def user_from_native(native, client_id=0):
    if native is None:
        return None
    containers = TLRPC()
    uid = _int(native, 'uid')
    if not uid:
        return None
    kind = _int(native, 'kind')
    user = containers['TL_user']()
    user.id = uid
    user.access_hash = _int(native, 'phoneNumberHash')
    user.first_name = _string(native, 'firstName')
    user.last_name = _string(native, 'lastName')
    user.username = _string(native, 'userName')
    user.phone = _string(native, 'phoneNumber')
    user.bot = _bool(native, 'isBot') or kind in (1, 2)
    user.deleted = _bool(native, 'isDeleted')
    user.verified = _bool(native, 'isVerified')
    user.premium = _bool(native, 'hasPremium')
    user.contact = _int(native, 'contactId') != 0
    user.self = uid == client_id
    user.bot_inline_placeholder = _string(native, 'contextBotPlaceholder')
    user.bot_info_version = _int(native, 'botInfoVersion')
    user.bot_inline_geo = _bool(native, 'botInlineGeo')
    user.bot_chat_history = kind == 2
    user.restricted = bool(_string(native, 'restrictionReason'))
    user.status = user_status(native)
    user.photo = _profile_photo(native, 'user')
    status_document = _int(native, 'emojiStatusId')
    if status_document:
        user.emoji_status = containers['TL_emojiStatus'](document_id=status_document)
    color = _int(native, 'nameColorId', -1)
    if color >= 0 and 'TL_peerColor' in containers:
        user.color = containers['TL_peerColor'](color=color)
    remember_user(user)
    return user


def chat_from_native(native):
    if native is None:
        return None
    containers = TLRPC()
    peer_id = _int(native, 'conversationId')
    is_channel = _bool(native, 'isChannel')
    dialog_id = telegram_core.dialog_id_for_peer(peer_id)
    identifier = -dialog_id
    if is_channel:
        chat = containers['TL_channel']()
        chat.id = identifier
        chat.access_hash = _int(native, 'accessHash')
        chat.megagroup = _bool(native, 'isChannelGroup')
        chat.broadcast = not chat.megagroup
        chat.creator = _int(native, 'channelRole') == 1 or _bool(native, 'isCreator')
        chat.left = _bool(native, 'leftChat') or _bool(native, 'kickedFromChat')
        chat.signatures = _bool(native, 'signaturesEnabled')
        chat.username = _string(native, 'username')
        chat.participants_count = _int(native, 'chatParticipantCount')
        chat.verified = _bool(native, 'isVerified')
        chat.restricted = bool(_string(native, 'restrictionReason'))
        role = _int(native, 'channelRole')
        if role in (1, 2) or _bool(native, 'isAdmin'):
            rights = containers['TL_chatAdminRights']()
            for name in ('change_info', 'post_messages', 'edit_messages', 'delete_messages', 'ban_users', 'invite_users', 'pin_messages', 'manage_call'):
                setattr(rights, name, True)
            rights.add_admins = role == 1
            chat.admin_rights = rights
    else:
        chat = containers['TL_chat']()
        chat.id = identifier
        chat.participants_count = _int(native, 'chatParticipantCount')
        chat.creator = _bool(native, 'isCreator') or _int(native, 'chatAdminId') == telegram_core_client_id()
        chat.left = _bool(native, 'leftChat')
        chat.deactivated = _bool(native, 'isDeactivated') or _bool(native, 'isMigrated')
        chat.version = _int(native, 'chatVersion')
        migrated = _int(native, 'migratedToChannelId')
        if migrated:
            chat.migrated_to = containers['TL_inputChannel'](channel_id=migrated)
    chat.title = _string(native, 'chatTitle') or ''
    chat.date = _int(native, 'chatCreationDate')
    chat.photo = _profile_photo(native, 'chat')
    remember_chat(chat)
    return chat


def encrypted_chat_from_native(info, client_id):
    if not info:
        return None
    containers = TLRPC()
    native = info['conversation']
    data = native.send('encryptedData') if native.responds('encryptedData') else None
    state = _int(data, 'handshakeState') if data is not None else 0
    identifier = int(info['encrypted_id'])
    participant = int(info['participant_id'])
    admin = int(client_id) if info['creator'] else participant
    other = participant if info['creator'] else int(client_id)
    date = _int(native, 'chatCreationDate') or _int(native, 'date')
    access_hash = _int(data, 'accessHash') if data is not None else 0
    if state == 3:
        chat = containers['TL_encryptedChatDiscarded'](id=identifier)
    elif state == 1:
        chat = containers['TL_encryptedChatWaiting'](id=identifier, access_hash=access_hash, date=date, admin_id=admin, participant_id=other)
    elif state == 2:
        chat = containers['TL_encryptedChatRequested'](id=identifier, access_hash=access_hash, date=date, admin_id=admin, participant_id=other, g_a=b'')
    else:
        chat = containers['TL_encryptedChat'](id=identifier, access_hash=access_hash, date=date, admin_id=admin, participant_id=other, g_a_or_b=b'',
                                              key_fingerprint=_int(data, 'keyFingerprint') if data is not None else 0)
    chat.user_id = participant
    chat.ttl = int(info['ttl'])
    chat.layer = int(info['layer'])
    chat.admin_id = admin
    return chat


def telegram_core_client_id():
    from onegram import accounts
    return accounts.client_user_id(accounts.selected_account())


def _peer(dialog_id):
    containers = TLRPC()
    dialog_id = int(dialog_id)
    if dialog_id > 0:
        return containers['TL_peerUser'](user_id=dialog_id)
    native = telegram_core.conversation(telegram_core.peer_id_for_dialog(dialog_id))
    if native is not None and _bool(native, 'isChannel'):
        return containers['TL_peerChannel'](channel_id=-dialog_id)
    return containers['TL_peerChat'](chat_id=-dialog_id)


def peer_for_dialog(dialog_id):
    return _peer(dialog_id)


def dialog_from_native(native):
    containers = TLRPC()
    peer_id = _int(native, 'conversationId')
    dialog_id = telegram_core.dialog_id_for_peer(peer_id)
    dialog = containers['TL_dialog']()
    dialog.id = dialog_id
    if _int(native, 'encryptedConversationId'):
        dialog.peer = containers['TL_peerUser'](user_id=_int(native, 'fromUid'))
    elif dialog_id > 0:
        dialog.peer = containers['TL_peerUser'](user_id=dialog_id)
    elif _bool(native, 'isChannel'):
        dialog.peer = containers['TL_peerChannel'](channel_id=-dialog_id)
    else:
        dialog.peer = containers['TL_peerChat'](chat_id=-dialog_id)
    dialog.top_message = _int(native, 'maxKnownMessageId')
    dialog.read_inbox_max_id = _int(native, 'maxReadMessageId')
    dialog.read_outbox_max_id = _int(native, 'maxOutgoingReadMessageId')
    dialog.unread_count = _int(native, 'unreadCount')
    dialog.unread_mark = _bool(native, 'unreadMark')
    dialog.pinned = _int(native, 'pinnedDate') != 0
    dialog.folder_id = 1 if _bool(native, 'belongsToArchive') else 0
    dialog.last_message_date = _int(native, 'date')
    dialog.notify_settings = containers['TL_peerNotifySettings']()
    if dialog_id < 0 and not _int(native, 'encryptedConversationId'):
        remember_chat(chat_from_native(native))
    return dialog


def entities_from_native(entities):
    if not entities or not telegram_core.available():
        return []
    host = telegram_core.host()
    serialized = host.send('serializedEntities:', entities)
    result = []
    for data in objc.to_python(serialized) or ():
        try:
            result.append(tl.deserialize(data))
        except Exception:
            sink.report_exception('Entity conversion')
    return result


def _attributes(document_native):
    containers = TLRPC()
    attributes = []
    items = document_native.send('attributes')
    if items is None:
        return attributes
    for index in range(items.send('count')):
        item = items.send('objectAtIndex:', index)
        name = _class_name(item)
        if name == 'TGDocumentAttributeFilename':
            attributes.append(containers['TL_documentAttributeFilename'](file_name=_string(item, 'filename') or ''))
        elif name == 'TGDocumentAttributeAudio':
            audio = containers['TL_documentAttributeAudio']()
            audio.voice = _bool(item, 'isVoice')
            audio.title = _string(item, 'title')
            audio.performer = _string(item, 'performer')
            audio.duration = float(_int(item, 'duration'))
            attributes.append(audio)
        elif name == 'TGDocumentAttributeVideo':
            video = containers['TL_documentAttributeVideo']()
            size = item.send('size')
            video.w = int(size.width)
            video.h = int(size.height)
            video.duration = float(_int(item, 'duration'))
            video.round_message = _bool(item, 'isRoundMessage')
            attributes.append(video)
        elif name == 'TGDocumentAttributeImageSize':
            size = item.send('size')
            attributes.append(containers['TL_documentAttributeImageSize'](w=int(size.width), h=int(size.height)))
        elif name == 'TGDocumentAttributeSticker':
            sticker = containers['TL_documentAttributeSticker']()
            sticker.alt = _string(item, 'alt') or ''
            reference = item.send('packReference')
            sticker.stickerset = _sticker_set(reference)
            attributes.append(sticker)
        elif name == 'TGDocumentAttributeAnimated':
            attributes.append(containers['TL_documentAttributeAnimated']())
        elif name == 'TGDocumentAttributeCustomEmoji' and 'TL_documentAttributeCustomEmoji' in containers:
            emoji = containers['TL_documentAttributeCustomEmoji']()
            emoji.alt = _string(item, 'alt') or ''
            emoji.stickerset = _sticker_set(item.send('packReference') if item.responds('packReference') else None)
            attributes.append(emoji)
    return attributes


def _sticker_set(reference):
    containers = TLRPC()
    if reference is None:
        return containers['TL_inputStickerSetEmpty']()
    name = _class_name(reference)
    if name == 'TGStickerPackIdReference':
        return containers['TL_inputStickerSetID'](id=_int(reference, 'packId'), access_hash=_int(reference, 'packAccessHash'))
    if name == 'TGStickerPackShortnameReference':
        return containers['TL_inputStickerSetShortName'](short_name=_string(reference, 'shortName') or '')
    return containers['TL_inputStickerSetEmpty']()


def _file_reference(native):
    origin = native.send('originInfo') if native.responds('originInfo') else None
    if origin is None:
        return b''
    for name in ('fileReference', 'fileReferenceData'):
        if origin.responds(name):
            value = origin.send(name)
            if value is not None:
                return objc.to_python(value) or b''
    return b''


def document_from_native(native):
    containers = TLRPC()
    document = containers['TL_document']()
    document.id = _int(native, 'documentId')
    document.access_hash = _int(native, 'accessHash')
    document.dc_id = _int(native, 'datacenterId')
    document.date = _int(native, 'date')
    document.mime_type = _string(native, 'mimeType') or 'application/octet-stream'
    document.size = _int(native, 'size')
    document.file_reference = _file_reference(native)
    document.attributes = tl.Vector(_attributes(native))
    document.local_path = _local_document_path(native)
    return document


def _local_document_path(native):
    if not telegram_core.available():
        return None
    host = telegram_core.host()
    if not host.responds('localPathForMediaAttachment:'):
        return None
    value = host.send('localPathForMediaAttachment:', native)
    return objc.to_python(value) if value is not None else None


def photo_from_native(native):
    containers = TLRPC()
    photo = containers['TL_photo']()
    photo.id = _int(native, 'imageId')
    photo.access_hash = _int(native, 'accessHash')
    photo.date = _int(native, 'date')
    photo.file_reference = _file_reference(native)
    sizes = []
    info = native.send('imageInfo')
    if info is not None and info.responds('allSizes'):
        all_sizes = objc.to_python(info.send('allSizes')) or {}
        for url, value in all_sizes.items():
            size = containers['TL_photoSize']()
            dimensions = value.send('CGSizeValue')
            size.w = int(dimensions.width)
            size.h = int(dimensions.height)
            size.type = 'y' if max(size.w, size.h) >= 1280 else ('x' if max(size.w, size.h) >= 800 else 'm')
            sizes.append(size)
    photo.sizes = tl.Vector(sorted(sizes, key=lambda item: item.w * item.h))
    photo.local_path = _local_document_path(native)
    return photo


def video_document(native):
    containers = TLRPC()
    document = containers['TL_document']()
    document.id = _int(native, 'videoId')
    document.access_hash = _int(native, 'accessHash')
    document.mime_type = 'video/mp4'
    document.file_reference = _file_reference(native)
    attribute = containers['TL_documentAttributeVideo']()
    dimensions = native.send('dimensions')
    attribute.w = int(dimensions.width)
    attribute.h = int(dimensions.height)
    attribute.duration = float(_int(native, 'duration'))
    attribute.round_message = _bool(native, 'roundMessage')
    attributes = [attribute]
    if _bool(native, 'loopVideo'):
        attributes.append(containers['TL_documentAttributeAnimated']())
        document.mime_type = 'video/mp4'
    document.attributes = tl.Vector(attributes)
    document.local_path = _local_document_path(native)
    return document


def media_from_attachments(attachments):
    containers = TLRPC()
    media = None
    reply_id = 0
    forward = None
    entities = None
    if attachments is None:
        return containers['TL_messageMediaEmpty'](), reply_id, forward, entities
    for index in range(attachments.send('count')):
        attachment = attachments.send('objectAtIndex:', index)
        name = _class_name(attachment)
        if name == 'TGImageMediaAttachment':
            media = containers['TL_messageMediaPhoto'](photo=photo_from_native(attachment))
        elif name == 'TGVideoMediaAttachment':
            media = containers['TL_messageMediaDocument'](document=video_document(attachment))
        elif name == 'TGDocumentMediaAttachment':
            media = containers['TL_messageMediaDocument'](document=document_from_native(attachment))
        elif name == 'TGAudioMediaAttachment':
            document = containers['TL_document'](id=_int(attachment, 'audioId'), access_hash=_int(attachment, 'accessHash'), dc_id=_int(attachment, 'datacenterId'), size=_int(attachment, 'fileSize'), mime_type='audio/ogg')
            audio = containers['TL_documentAttributeAudio'](voice=True, duration=float(_int(attachment, 'duration')))
            document.attributes = tl.Vector([audio])
            media = containers['TL_messageMediaDocument'](document=document, voice=True)
        elif name == 'TGLocationMediaAttachment':
            point = containers['TL_geoPoint'](lat=float(attachment.send('latitude')), long=float(attachment.send('longitude')))
            title = _string(attachment, 'title')
            if title:
                media = containers['TL_messageMediaVenue'](geo=point, title=title, address=_string(attachment, 'address') or '', provider=_string(attachment, 'provider') or '', venue_id=_string(attachment, 'venueId') or '', venue_type=_string(attachment, 'type') or '')
            elif _int(attachment, 'period'):
                media = containers['TL_messageMediaGeoLive'](geo=point, period=_int(attachment, 'period'))
            else:
                media = containers['TL_messageMediaGeo'](geo=point)
        elif name == 'TGContactMediaAttachment':
            media = containers['TL_messageMediaContact'](user_id=_int(attachment, 'uid'), first_name=_string(attachment, 'firstName') or '', last_name=_string(attachment, 'lastName') or '', phone_number=_string(attachment, 'phoneNumber') or '', vcard=_string(attachment, 'vcard') or '')
        elif name == 'TGReplyMessageMediaAttachment':
            reply_id = _int(attachment, 'replyMessageId')
        elif name == 'TGForwardedMessageMediaAttachment':
            forward = containers['TL_messageFwdHeader']()
            forward.date = _int(attachment, 'forwardDate')
            source = _int(attachment, 'forwardPeerId')
            if source:
                forward.from_id = _peer(telegram_core.dialog_id_for_peer(source))
            post = _int(attachment, 'forwardPostId')
            if post:
                forward.channel_post = post
            forward.post_author = _string(attachment, 'forwardAuthorSignature')
        elif name == 'TGMessageEntitiesAttachment':
            entities = attachment.send('entities')
        elif name == 'TGWebPageMediaAttachment':
            page = containers['TL_webPage']()
            page.id = _int(attachment, 'webPageId')
            page.url = _string(attachment, 'url') or ''
            page.display_url = _string(attachment, 'displayUrl') or ''
            page.type = _string(attachment, 'pageType')
            page.site_name = _string(attachment, 'siteName')
            page.title = _string(attachment, 'title')
            page.description = _string(attachment, 'pageDescription')
            page.author = _string(attachment, 'author')
            photo = attachment.send('photo')
            if photo is not None:
                page.photo = photo_from_native(photo)
            document = attachment.send('document')
            if document is not None:
                page.document = document_from_native(document)
            if media is None:
                media = containers['TL_messageMediaWebPage'](webpage=page)
    return media or containers['TL_messageMediaEmpty'](), reply_id, forward, entities


def message_from_native(native, dialog_id=None):
    if native is None:
        return None
    containers = TLRPC()
    message = containers['TL_message']()
    message.id = _int(native, 'mid')
    peer_id = _int(native, 'cid')
    if dialog_id is None:
        dialog_id = telegram_core.dialog_id_for_peer(peer_id)
    message.dialog_id = int(dialog_id)
    message.peer_id = _peer(dialog_id)
    sender = _int(native, 'fromUid')
    if sender > 0:
        message.from_id = containers['TL_peerUser'](user_id=sender)
    elif sender:
        message.from_id = _peer(telegram_core.dialog_id_for_peer(sender))
    message.out = _bool(native, 'outgoing')
    message.date = int(float(native.send('date')))
    edit = float(native.send('editDate')) if native.responds('editDate') else 0.0
    if edit:
        message.edit_date = int(edit)
    message.message = _string(native, 'text') or ''
    message.silent = _bool(native, 'isSilent')
    message.mentioned = _bool(native, 'containsMention')
    message.grouped_id = _int(native, 'groupedId')
    message.random_id = _int(native, 'randomId')
    message.post_author = _string(native, 'authorSignature')
    media, reply_id, forward, entity_attachment = media_from_attachments(native.send('mediaAttachments'))
    message.media = media
    caption = _string(native, 'caption')
    if caption and not message.message:
        message.message = caption
    if reply_id:
        message.reply_to = containers['TL_messageReplyHeader'](reply_to_msg_id=reply_id)
    if forward is not None:
        message.fwd_from = forward
    native_entities = native.send('entities') if native.responds('entities') else None
    if native_entities is None:
        native_entities = entity_attachment
    message.entities = tl.Vector(entities_from_native(native_entities))
    views = native.send('viewCount') if native.responds('viewCount') else None
    if views is not None and views.responds('viewCount'):
        message.views = _int(views, 'viewCount')
    state = _int(native, 'deliveryState')
    message.send_state = {0: 0, 1: 1, 2: 2}.get(state, 0)
    return message
