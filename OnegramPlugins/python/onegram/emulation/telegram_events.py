import threading

from onegram import sink

_lock = threading.Lock()
_state = {'installed': False, 'needed': frozenset()}

_MESSAGES = ('TL_updateNewMessage', 'TL_updateNewChannelMessage')
_SCHEDULED = ('TL_updateNewScheduledMessage',)
_SHORT = ('TL_updateShortMessage', 'TL_updateShortChatMessage', 'TL_updateShortSentMessage')
_EDITS = ('TL_updateEditMessage', 'TL_updateEditChannelMessage')
_DELETES = ('TL_updateDeleteMessages', 'TL_updateDeleteChannelMessages', 'TL_updateDeleteScheduledMessages')
_READS = ('TL_updateReadHistoryInbox', 'TL_updateReadHistoryOutbox', 'TL_updateReadChannelInbox', 'TL_updateReadChannelOutbox')
_CONTENT_READS = ('TL_updateReadMessagesContents', 'TL_updateChannelReadMessagesContents')
_INTERFACE = ('TL_updateUserStatus', 'TL_updateUserName', 'TL_updateUserPhone', 'TL_updateUserEmojiStatus', 'TL_updateUserTyping',
              'TL_updateChatUserTyping', 'TL_updateChannelUserTyping', 'TL_updateChatParticipants', 'TL_updateChatParticipantAdd',
              'TL_updateChatParticipantDelete', 'TL_updateChannel', 'TL_updateChatDefaultBannedRights') + _READS
_DIALOGS = ('TL_updateDialogPinned', 'TL_updatePinnedDialogs', 'TL_updateFolderPeers', 'TL_updateDialogUnreadMark', 'TL_updateDialogFilters')
_DIFFERENCE = ('TL_updates_getDifference', 'TL_updates_getChannelDifference')

_NOTIFICATIONS = {
    'didReceiveNewMessages': (_MESSAGES + _SCHEDULED, _SHORT, _DIFFERENCE),
    'messagesDeleted': (_DELETES, (), ()),
    'replaceMessagesObjects': (_EDITS, (), ()),
    'messagesRead': (_READS, (), ()),
    'messagesReadContent': (_CONTENT_READS, (), ()),
    'updateInterfaces': (_INTERFACE + _MESSAGES + _DELETES, _SHORT, ()),
    'didUpdateReactions': (('TL_updateMessageReactions',), (), ()),
    'dialogsNeedReload': (_DIALOGS + _MESSAGES, _SHORT, _DIFFERENCE),
    'notificationsSettingsUpdated': (('TL_updateNotifySettings',), (), ()),
    'userEmojiStatusUpdated': (('TL_updateUserEmojiStatus',), (), ()),
    'didUpdatePollResults': (('TL_updateMessagePoll',), (), ()),
    'pinnedInfoDidLoad': (('TL_updatePinnedMessages', 'TL_updatePinnedChannelMessages'), (), ()),
    'didUpdateMessagesViews': (('TL_updateChannelMessageViews',), (), ()),
    'updateMessageMedia': (('TL_updateWebPage', 'TL_updateChannelWebPage'), (), ()),
    'stickersDidLoad': (('TL_updateStickerSets', 'TL_updateStickerSetsOrder', 'TL_updateNewStickerSet'), (), ()),
    'chatInfoDidLoad': (('TL_updateChatParticipants',), (), ()),
}


def _centers():
    from onegram.emulation.telegram_messenger import NotificationCenter
    with NotificationCenter._lock:
        centers = list(NotificationCenter._instances.values())
        if NotificationCenter._global is not None:
            centers.append(NotificationCenter._global)
    return centers


def _observed_names():
    from onegram.emulation.telegram_messenger import NotificationCenter
    names = set()
    for center in _centers():
        for identifier in center.observed_ids():
            for name in _NOTIFICATIONS:
                if getattr(NotificationCenter, name, None) == identifier:
                    names.add(name)
    return frozenset(names)


def _changed(center, identifier, added):
    names = _observed_names()
    with _lock:
        if names == _state['needed']:
            return
        _state['needed'] = names
    from onegram import plugins
    updates, containers, requests = set(), set(), set()
    for name in names:
        update_names, container_names, request_names = _NOTIFICATIONS[name]
        updates.update(update_names)
        containers.update(container_names)
        requests.update(request_names)
    plugins.manager().hooks.set_observer('notification_center', _on_update if names else None, updates, containers, requests, _on_response)


def install():
    with _lock:
        if _state['installed']:
            return
        _state['installed'] = True
    from onegram.emulation.telegram_messenger import NotificationCenter
    NotificationCenter.add_listener(_changed)


def _wanted(name):
    return name in _state['needed']


def _post(account, name, *arguments):
    from onegram.emulation.telegram_messenger import NotificationCenter
    identifier = getattr(NotificationCenter, name, None)
    if identifier is None:
        return
    center = NotificationCenter.getGlobalInstance() if name in ('userEmojiStatusUpdated',) else NotificationCenter.getInstance(account)
    center.postNotificationName(identifier, *arguments)


def _remember(account, container):
    from onegram.emulation.telegram_messages import MessagesController
    controller = MessagesController.getInstance(account)
    users = getattr(container, 'users', None)
    chats = getattr(container, 'chats', None)
    if users:
        controller.putUsers(list(users), False)
    if chats:
        controller.putChats(list(chats), False)


def _short_message(account, update):
    from onegram import accounts, tl
    containers = tl.containers()['TLRPC']
    message = containers['TL_message']()
    for field in ('id', 'out', 'mentioned', 'media_unread', 'silent', 'message', 'date', 'fwd_from', 'via_bot_id', 'reply_to', 'entities', 'ttl_period'):
        if hasattr(update, field):
            setattr(message, field, getattr(update, field))
    client = accounts.client_user_id(account)
    name = type(update).__name__
    if name == 'TL_updateShortChatMessage':
        message.peer_id = containers['TL_peerChat'](chat_id=update.chat_id)
        message.from_id = containers['TL_peerUser'](user_id=update.from_id)
    else:
        message.peer_id = containers['TL_peerUser'](user_id=update.user_id)
        message.from_id = containers['TL_peerUser'](user_id=client if getattr(update, 'out', False) else update.user_id)
    return message


def _message_objects(account, messages):
    from onegram.emulation.telegram_messages import MessageObject
    from onegram.jcollections import ArrayList
    grouped = {}
    for message in messages:
        if message is None or type(message).__name__ == 'TL_messageEmpty':
            continue
        item = MessageObject(account, message, True, True)
        grouped.setdefault(item.getDialogId(), ArrayList()).add(item)
    return grouped


def _new_messages(account, messages, scheduled=False):
    from onegram.emulation.telegram_messages import MessagesController
    grouped = _message_objects(account, messages)
    for dialog_id, items in grouped.items():
        if _wanted('didReceiveNewMessages'):
            _post(account, 'didReceiveNewMessages', dialog_id, items, scheduled)
    if grouped and not scheduled:
        if _wanted('updateInterfaces'):
            _post(account, 'updateInterfaces', MessagesController.UPDATE_MASK_NEW_MESSAGE)
        if _wanted('dialogsNeedReload'):
            _post(account, 'dialogsNeedReload')


def _deleted(account, update):
    from onegram.jcollections import ArrayList
    name = type(update).__name__
    identifiers = ArrayList([int(value) for value in getattr(update, 'messages', None) or ()])
    if name == 'TL_updateDeleteChannelMessages':
        channel = int(update.channel_id)
    elif name == 'TL_updateDeleteScheduledMessages':
        from onegram.emulation.telegram_messages import MessageObject
        channel = -MessageObject.getPeerId(update.peer)
    else:
        channel = 0
    if _wanted('messagesDeleted'):
        _post(account, 'messagesDeleted', identifiers, channel, name == 'TL_updateDeleteScheduledMessages')


def _read(account, update):
    from onegram.emulation.android_util import LongSparseIntArray
    from onegram.emulation.telegram_messages import MessageObject, MessagesController
    name = type(update).__name__
    inbox, outbox = LongSparseIntArray(), LongSparseIntArray()
    if name in ('TL_updateReadChannelInbox', 'TL_updateReadChannelOutbox'):
        dialog = -int(update.channel_id)
    else:
        dialog = MessageObject.getPeerId(update.peer)
    target = outbox if name.endswith('Outbox') else inbox
    target.put(dialog, int(update.max_id))
    if _wanted('messagesRead'):
        _post(account, 'messagesRead', inbox, outbox)
    if _wanted('updateInterfaces'):
        _post(account, 'updateInterfaces', MessagesController.UPDATE_MASK_READ_DIALOG_MESSAGE)


_MASKS = {
    'TL_updateUserStatus': 'UPDATE_MASK_STATUS', 'TL_updateUserName': 'UPDATE_MASK_NAME', 'TL_updateUserPhone': 'UPDATE_MASK_PHONE',
    'TL_updateUserEmojiStatus': 'UPDATE_MASK_EMOJI_STATUS', 'TL_updateUserTyping': 'UPDATE_MASK_USER_PRINT',
    'TL_updateChatUserTyping': 'UPDATE_MASK_USER_PRINT', 'TL_updateChannelUserTyping': 'UPDATE_MASK_USER_PRINT',
    'TL_updateChatParticipants': 'UPDATE_MASK_CHAT_MEMBERS', 'TL_updateChatParticipantAdd': 'UPDATE_MASK_CHAT_MEMBERS',
    'TL_updateChatParticipantDelete': 'UPDATE_MASK_CHAT_MEMBERS', 'TL_updateChannel': 'UPDATE_MASK_CHAT',
    'TL_updateChatDefaultBannedRights': 'UPDATE_MASK_CHAT',
}


def _interface(account, update):
    from onegram.emulation.telegram_messages import MessagesController
    name = type(update).__name__
    if name == 'TL_updateUserStatus':
        user = MessagesController.getInstance(account).getUser(int(update.user_id))
        if user is not None:
            user.status = update.status
    if name == 'TL_updateUserEmojiStatus':
        user = MessagesController.getInstance(account).getUser(int(update.user_id))
        if user is not None:
            user.emoji_status = update.emoji_status
            if _wanted('userEmojiStatusUpdated'):
                _post(account, 'userEmojiStatusUpdated', user)
    mask = getattr(MessagesController, _MASKS.get(name, ''), 0)
    if mask and _wanted('updateInterfaces'):
        _post(account, 'updateInterfaces', mask)


def _on_update(account, container, items):
    try:
        _remember(account, container)
        for item in items:
            _dispatch(account, item, container)
    except Exception:
        sink.report_exception('NotificationCenter update bridge')


def _dispatch(account, item, container):
    from onegram.emulation.telegram_messages import MessageObject
    name = type(item).__name__
    if item is container:
        if name in ('TL_updateShortMessage', 'TL_updateShortChatMessage'):
            _new_messages(account, [_short_message(account, item)])
        return
    if name in _MESSAGES:
        _new_messages(account, [item.message])
    elif name in _SCHEDULED:
        _new_messages(account, [item.message], True)
    elif name in _EDITS:
        from onegram.jcollections import ArrayList
        for dialog_id, items in _message_objects(account, [item.message]).items():
            if _wanted('replaceMessagesObjects'):
                _post(account, 'replaceMessagesObjects', dialog_id, ArrayList(list(items)))
    elif name in _DELETES:
        _deleted(account, item)
        if _wanted('updateInterfaces'):
            from onegram.emulation.telegram_messages import MessagesController
            _post(account, 'updateInterfaces', MessagesController.UPDATE_MASK_NEW_MESSAGE)
    elif name in _READS:
        _read(account, item)
    elif name in _CONTENT_READS:
        from onegram.jcollections import ArrayList
        dialog = -int(item.channel_id) if name == 'TL_updateChannelReadMessagesContents' else 0
        if _wanted('messagesReadContent'):
            _post(account, 'messagesReadContent', dialog, ArrayList([int(value) for value in item.messages or ()]))
    elif name in _MASKS:
        _interface(account, item)
    elif name == 'TL_updateMessageReactions':
        if _wanted('didUpdateReactions'):
            _post(account, 'didUpdateReactions', MessageObject.getPeerId(item.peer), int(item.msg_id), item.reactions)
    elif name in _DIALOGS:
        if _wanted('dialogsNeedReload'):
            _post(account, 'dialogsNeedReload')
    elif name == 'TL_updateNotifySettings':
        if _wanted('notificationsSettingsUpdated'):
            _post(account, 'notificationsSettingsUpdated')
    elif name == 'TL_updateMessagePoll':
        if _wanted('didUpdatePollResults'):
            _post(account, 'didUpdatePollResults', int(item.poll_id), getattr(item, 'poll', None), item.results)
    elif name in ('TL_updatePinnedMessages', 'TL_updatePinnedChannelMessages'):
        if _wanted('pinnedInfoDidLoad'):
            from onegram.jcollections import ArrayList
            dialog = -int(item.channel_id) if name == 'TL_updatePinnedChannelMessages' else MessageObject.getPeerId(item.peer)
            _post(account, 'pinnedInfoDidLoad', dialog, ArrayList([int(value) for value in item.messages or ()]), bool(item.pinned))
    elif name == 'TL_updateChannelMessageViews':
        if _wanted('didUpdateMessagesViews'):
            from onegram.emulation.android_util import LongSparseArray, SparseIntArray
            views = SparseIntArray()
            views.put(int(item.id), int(item.views))
            channels = LongSparseArray()
            channels.put(-int(item.channel_id), views)
            _post(account, 'didUpdateMessagesViews', channels, LongSparseArray(), LongSparseArray(), False)
    elif name in ('TL_updateWebPage', 'TL_updateChannelWebPage'):
        if _wanted('updateMessageMedia'):
            _post(account, 'updateMessageMedia', item.webpage)
    elif name in ('TL_updateStickerSets', 'TL_updateStickerSetsOrder', 'TL_updateNewStickerSet'):
        if _wanted('stickersDidLoad'):
            _post(account, 'stickersDidLoad', 0, True)


def _on_response(account, request, response):
    try:
        name = type(response).__name__
        if name in ('TL_updates_difference', 'TL_updates_differenceSlice', 'TL_updates_channelDifference', 'TL_updates_channelDifferenceTooLong'):
            _remember(account, response)
            messages = getattr(response, 'new_messages', None) or getattr(response, 'messages', None) or ()
            if name != 'TL_updates_channelDifferenceTooLong':
                _new_messages(account, list(messages))
            for update in getattr(response, 'other_updates', None) or ():
                _dispatch(account, update, None)
    except Exception:
        sink.report_exception('NotificationCenter difference bridge')
