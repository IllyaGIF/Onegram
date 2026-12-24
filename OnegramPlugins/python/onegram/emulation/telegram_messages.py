import math
import threading

from onegram import jvm, tl
from onegram.emulation import telegram_bridge, telegram_core
from onegram.emulation.telegram_folders import DialogFilter
from onegram.jcollections import ArrayList, HashMap
from onegram.jvm import JavaObject, float32, java_class, java_interface, java_name, signature


def _containers():
    return tl.containers()['TLRPC']


def _is(value, *names):
    if value is None:
        return False
    containers = _containers()
    for name in names:
        cls = containers.get(name)
        if cls is not None and isinstance(value, cls):
            return True
    return False


def _attributes(document):
    attributes = getattr(document, 'attributes', None)
    return list(attributes) if attributes is not None else []


def _client(account):
    from onegram.emulation.telegram_messenger import UserConfig
    return UserConfig.getInstance(account).getClientUserId()


class _PerAccount(object):
    _instances = None
    _lock = threading.Lock()

    @classmethod
    def getInstance(cls, account):
        account = int(account)
        with cls._lock:
            if cls.__dict__.get('_instances') is None:
                cls._instances = {}
            instance = cls._instances.get(account)
            if instance is None:
                instance = cls(account)
                cls._instances[account] = instance
            return instance


@java_class('org.telegram.messenger.UserObject')
class UserObject(JavaObject):
    REPLY_BOT = 1271266957
    ANONYMOUS = 2666000
    VERIFY = 489000

    @staticmethod
    def isDeleted(user):
        return user is None or _is(user, 'TL_userEmpty', 'TL_userDeleted_old2') or bool(getattr(user, 'deleted', False))

    @staticmethod
    def isContact(user):
        return user is not None and (bool(getattr(user, 'contact', False)) or bool(getattr(user, 'mutual_contact', False)))

    @staticmethod
    def isUserSelf(user):
        return user is not None and bool(getattr(user, 'self', False))

    @staticmethod
    def getBotStatus(user):
        from onegram.emulation.android_resources import R
        from onegram.emulation.telegram_messenger import LocaleController
        username = UserObject.getPublicUsername(user)
        if username is not None:
            lower = username.lower()
            for suffix, resource in (('agent', R.string.BotTypeAgent), ('game', R.string.BotTypeGame), ('app', R.string.BotTypeApp), ('ai', R.string.BotTypeAI), ('gay', R.string.BotTypeNonBinary)):
                if lower.endswith(suffix):
                    return LocaleController.getString(resource)
        return LocaleController.getString(R.string.Bot)

    @staticmethod
    def isReplyUser(value):
        identifier = getattr(value, 'id', value)
        return identifier in (708513, UserObject.REPLY_BOT)

    @staticmethod
    def isAnonymous(user):
        return user is not None and user.id == UserObject.ANONYMOUS

    @staticmethod
    def isBot(user):
        return user is not None and bool(getattr(user, 'bot', False))

    @staticmethod
    def isService(user_id):
        return int(user_id) in (333000, 777000, 42777)

    @staticmethod
    def isPremium(user):
        return user is not None and bool(getattr(user, 'premium', False))

    @staticmethod
    def getUserName(user):
        from onegram.emulation.telegram_messenger import LocaleController
        if user is None or UserObject.isDeleted(user):
            return LocaleController.getString('HiddenName')
        name = ContactsController.formatName(user.first_name, user.last_name)
        if name or not getattr(user, 'phone', None):
            return name
        return '+' + user.phone

    @staticmethod
    def getForcedFirstName(user):
        if user is None or UserObject.isDeleted(user):
            return 'DELETED'
        name = user.first_name or user.last_name or ''
        return name.split(' ', 1)[0] if name else ''

    @staticmethod
    def getFirstName(user, allow_short=True):
        from onegram.emulation.telegram_messenger import LocaleController
        if user is None or UserObject.isDeleted(user):
            return 'DELETED'
        name = user.first_name
        if not name:
            name = user.last_name
        elif not allow_short and len(name) <= 2:
            return ContactsController.formatName(user.first_name, user.last_name)
        return name if name else LocaleController.getString('HiddenName')

    @staticmethod
    def getPublicUsername(user, editable=False):
        if user is None:
            return None
        if getattr(user, 'username', None):
            return user.username
        for item in getattr(user, 'usernames', None) or ():
            if item is not None and (item.active and not editable or item.editable) and item.username:
                return item.username
        return None

    @staticmethod
    def hasPublicUsername(user, username):
        if user is None or username is None:
            return False
        if username.lower() == (user.username or '').lower():
            return True
        return any(item.active and (item.username or '').lower() == username.lower() for item in getattr(user, 'usernames', None) or ())

    @staticmethod
    def getEmojiStatusDocumentId(user):
        status = getattr(user, 'emoji_status', None) if user is not None else None
        return getattr(status, 'document_id', 0) if status is not None else 0

    @staticmethod
    def getProfileColorId(user):
        color = getattr(user, 'profile_color', None) if user is not None else None
        return getattr(color, 'color', -1) if color is not None else -1

    @staticmethod
    def getColorId(user):
        color = getattr(user, 'color', None) if user is not None else None
        if color is not None and getattr(color, 'color', -1) >= 0:
            return color.color
        return int(getattr(user, 'id', 0) % 7) if user is not None else 0


@java_class('org.telegram.messenger.ChatObject')
class ChatObject(JavaObject):
    CHAT_TYPE_CHAT = 0
    CHAT_TYPE_CHANNEL = 2
    CHAT_TYPE_USER = 3
    CHAT_TYPE_MEGAGROUP = 4
    CHAT_TYPE_FORUM = 5
    ACTION_PIN = 0
    ACTION_CHANGE_INFO = 1
    ACTION_BLOCK_USERS = 2
    ACTION_INVITE = 3
    ACTION_ADD_ADMINS = 4
    ACTION_POST = 5
    ACTION_SEND = 6
    ACTION_SEND_MEDIA = 7
    ACTION_SEND_STICKERS = 8
    ACTION_EMBED_LINKS = 9
    ACTION_SEND_POLLS = 10
    ACTION_VIEW = 11
    ACTION_EDIT_MESSAGES = 12
    ACTION_DELETE_MESSAGES = 13
    ACTION_MANAGE_CALLS = 14
    ACTION_MANAGE_TOPICS = 15

    @staticmethod
    def isChannel(value, account=None):
        if account is not None and isinstance(value, int):
            value = MessagesController.getInstance(account).getChat(value)
        return _is(value, 'TL_channel', 'TL_channelForbidden', 'TL_channel_layer48', 'TL_channel_old')

    @staticmethod
    def isMegagroup(*arguments):
        chat = arguments[-1] if len(arguments) == 1 else MessagesController.getInstance(arguments[0]).getChat(arguments[1])
        return ChatObject.isChannel(chat) and bool(getattr(chat, 'megagroup', False))

    @staticmethod
    def isChannelAndNotMegaGroup(*arguments):
        chat = arguments[-1] if len(arguments) == 1 else MessagesController.getInstance(arguments[1]).getChat(arguments[0])
        return ChatObject.isChannel(chat) and not ChatObject.isMegagroup(chat)

    @staticmethod
    def isForum(*arguments):
        chat = arguments[-1] if len(arguments) == 1 else MessagesController.getInstance(arguments[0]).getChat(arguments[1])
        return chat is not None and bool(getattr(chat, 'forum', False))

    @staticmethod
    def isDiscussionGroup(account, chat_id):
        controller = MessagesController.getInstance(account)
        chat = controller.getChat(chat_id)
        if not ChatObject.isMegagroup(chat):
            return False
        full = controller.getChatFull(chat_id)
        return bool(getattr(full, 'linked_chat_id', 0) or getattr(chat, 'has_link', False))

    @staticmethod
    def canSendMusic(chat):
        return ChatObject.canSendMedia(chat)

    @staticmethod
    def isMonoForum(chat):
        return chat is not None and bool(getattr(chat, 'monoforum', False))

    @staticmethod
    def isPublic(chat):
        return ChatObject.getPublicUsername(chat) is not None

    @staticmethod
    def getPublicUsername(chat, editable=False):
        if chat is None:
            return None
        if getattr(chat, 'username', None):
            return chat.username
        for item in getattr(chat, 'usernames', None) or ():
            if item is not None and (item.active and not editable or item.editable) and item.username:
                return item.username
        return None

    @staticmethod
    def isLeftFromChat(chat):
        return chat is None or _is(chat, 'TL_chatEmpty', 'TL_chatForbidden', 'TL_channelForbidden') or bool(getattr(chat, 'left', False)) or bool(getattr(chat, 'deactivated', False))

    @staticmethod
    def isKickedFromChat(chat):
        return chat is None or _is(chat, 'TL_chatEmpty', 'TL_chatForbidden', 'TL_channelForbidden') or bool(getattr(chat, 'kicked', False)) or bool(getattr(chat, 'deactivated', False))

    @staticmethod
    def isNotInChat(chat):
        return chat is None or ChatObject.isLeftFromChat(chat) or ChatObject.isKickedFromChat(chat)

    @staticmethod
    def isInChat(chat):
        return not ChatObject.isNotInChat(chat)

    @staticmethod
    def isCanWriteToChannel(chat_id, account):
        chat = MessagesController.getInstance(account).getChat(chat_id)
        return ChatObject.canSendMessages(chat) or ChatObject.isMegagroup(chat)

    @staticmethod
    def hasAdminRights(chat):
        return chat is not None and (bool(getattr(chat, 'creator', False)) or getattr(chat, 'admin_rights', None) is not None and any(getattr(chat.admin_rights, name, False) for name in ('change_info', 'post_messages', 'edit_messages', 'delete_messages', 'ban_users', 'invite_users', 'pin_messages', 'add_admins', 'manage_call', 'other', 'manage_topics')))

    @staticmethod
    def _rights(chat, admin_name, banned_name):
        if chat is None:
            return False
        if bool(getattr(chat, 'creator', False)):
            return True
        admin = getattr(chat, 'admin_rights', None)
        if admin is not None and admin_name is not None and getattr(admin, admin_name, False):
            return True
        if banned_name is None:
            return False
        banned = getattr(chat, 'banned_rights', None)
        if banned is not None and getattr(banned, banned_name, False):
            return False
        default = getattr(chat, 'default_banned_rights', None)
        if default is not None and getattr(default, banned_name, False):
            return False
        return True

    @staticmethod
    def canUserDoAdminAction(chat, action):
        names = {
            ChatObject.ACTION_PIN: 'pin_messages', ChatObject.ACTION_CHANGE_INFO: 'change_info', ChatObject.ACTION_BLOCK_USERS: 'ban_users',
            ChatObject.ACTION_INVITE: 'invite_users', ChatObject.ACTION_ADD_ADMINS: 'add_admins', ChatObject.ACTION_POST: 'post_messages',
            ChatObject.ACTION_EDIT_MESSAGES: 'edit_messages', ChatObject.ACTION_DELETE_MESSAGES: 'delete_messages',
            ChatObject.ACTION_MANAGE_CALLS: 'manage_call', ChatObject.ACTION_MANAGE_TOPICS: 'manage_topics',
        }
        return ChatObject._rights(chat, names.get(int(action)), None)

    @staticmethod
    def canUserDoAction(chat, action):
        banned = {
            ChatObject.ACTION_PIN: 'pin_messages', ChatObject.ACTION_CHANGE_INFO: 'change_info', ChatObject.ACTION_INVITE: 'invite_users',
            ChatObject.ACTION_SEND: 'send_messages', ChatObject.ACTION_SEND_MEDIA: 'send_media', ChatObject.ACTION_SEND_STICKERS: 'send_stickers',
            ChatObject.ACTION_EMBED_LINKS: 'embed_links', ChatObject.ACTION_SEND_POLLS: 'send_polls', ChatObject.ACTION_VIEW: 'view_messages',
            ChatObject.ACTION_MANAGE_TOPICS: 'manage_topics',
        }
        if ChatObject.canUserDoAdminAction(chat, action):
            return True
        if ChatObject.isChannelAndNotMegaGroup(chat) and int(action) in (ChatObject.ACTION_SEND, ChatObject.ACTION_SEND_MEDIA, ChatObject.ACTION_SEND_STICKERS):
            return False
        return ChatObject._rights(chat, None, banned.get(int(action)))

    @staticmethod
    def canSendMessages(chat):
        if ChatObject.isNotInChat(chat) and not ChatObject.isMegagroup(chat):
            return False
        return ChatObject.canUserDoAction(chat, ChatObject.ACTION_SEND)

    @staticmethod
    def canSendPlain(chat):
        return ChatObject.canSendMessages(chat)

    @staticmethod
    def canSendStickers(chat):
        return ChatObject.canUserDoAction(chat, ChatObject.ACTION_SEND_STICKERS)

    @staticmethod
    def canSendMedia(chat):
        return ChatObject.canUserDoAction(chat, ChatObject.ACTION_SEND_MEDIA)

    @staticmethod
    def canSendPhoto(chat):
        return ChatObject.canSendMedia(chat)

    @staticmethod
    def canSendVideo(chat):
        return ChatObject.canSendMedia(chat)

    @staticmethod
    def canSendDocument(chat):
        return ChatObject.canSendMedia(chat)

    @staticmethod
    def canSendVoice(chat):
        return ChatObject.canSendMedia(chat)

    @staticmethod
    def canSendEmbed(chat):
        return ChatObject.canUserDoAction(chat, ChatObject.ACTION_EMBED_LINKS)

    @staticmethod
    def canSendPolls(chat):
        return ChatObject.canUserDoAction(chat, ChatObject.ACTION_SEND_POLLS)

    @staticmethod
    def canSend(chat, action):
        return ChatObject.canUserDoAction(chat, action)

    @staticmethod
    def canPinMessages(chat):
        return ChatObject.canUserDoAction(chat, ChatObject.ACTION_PIN) or ChatObject.isChannel(chat) and not chat.megagroup and getattr(getattr(chat, 'admin_rights', None), 'edit_messages', False)

    @staticmethod
    def canChangeChatInfo(chat):
        return ChatObject.canUserDoAction(chat, ChatObject.ACTION_CHANGE_INFO)

    @staticmethod
    def canAddAdmins(chat):
        return ChatObject.canUserDoAdminAction(chat, ChatObject.ACTION_ADD_ADMINS)

    @staticmethod
    def canBlockUsers(chat):
        return ChatObject.canUserDoAdminAction(chat, ChatObject.ACTION_BLOCK_USERS)

    @staticmethod
    def canAddUsers(chat):
        return ChatObject.canUserDoAction(chat, ChatObject.ACTION_INVITE)

    @staticmethod
    def canWriteToChat(chat):
        return not ChatObject.isChannel(chat) or bool(getattr(chat, 'creator', False)) or getattr(getattr(chat, 'admin_rights', None), 'post_messages', False) or not getattr(chat, 'broadcast', False) and not ChatObject.isNotInChat(chat)

    @staticmethod
    def canPost(chat):
        return ChatObject.canUserDoAdminAction(chat, ChatObject.ACTION_POST)

    @staticmethod
    def canManageTopics(chat):
        return ChatObject.canUserDoAction(chat, ChatObject.ACTION_MANAGE_TOPICS)

    @staticmethod
    def isActionBannedByDefault(chat, action):
        return not ChatObject._rights(chat, None, {ChatObject.ACTION_SEND: 'send_messages', ChatObject.ACTION_SEND_MEDIA: 'send_media'}.get(int(action)))

    @staticmethod
    def getParticipantsCount(chat):
        return int(getattr(chat, 'participants_count', 0) or 0) if chat is not None else 0

    @staticmethod
    def shouldSendAnonymously(chat):
        return chat is not None and getattr(getattr(chat, 'admin_rights', None), 'anonymous', False)

    @staticmethod
    def isMegagroupOrChat(chat):
        return not ChatObject.isChannel(chat) or ChatObject.isMegagroup(chat)

    @staticmethod
    def getChatType(chat):
        if ChatObject.isChannel(chat):
            if ChatObject.isForum(chat):
                return ChatObject.CHAT_TYPE_FORUM
            return ChatObject.CHAT_TYPE_MEGAGROUP if ChatObject.isMegagroup(chat) else ChatObject.CHAT_TYPE_CHANNEL
        return ChatObject.CHAT_TYPE_CHAT

    @staticmethod
    def getSendAsPeerId(chat, full, *arguments):
        return -chat.id if chat is not None and ChatObject.shouldSendAnonymously(chat) else _client(telegram_core.selected_account())


@java_class('org.telegram.messenger.DialogObject')
class DialogObject(JavaObject):
    ENCRYPTED_FLAG = 0x4000000000000000

    @staticmethod
    def isEncryptedDialog(dialog_id):
        dialog_id = int(dialog_id)
        return (dialog_id & DialogObject.ENCRYPTED_FLAG) != 0 and (dialog_id & 0x8000000000000000) == 0 and dialog_id > 0

    @staticmethod
    def makeEncryptedDialogId(chat_id):
        return DialogObject.ENCRYPTED_FLAG | (int(chat_id) & 0x00000000ffffffff)

    @staticmethod
    def getEncryptedChatId(dialog_id):
        return int(dialog_id) & 0x00000000ffffffff

    @staticmethod
    def isUserDialog(dialog_id):
        return not DialogObject.isEncryptedDialog(dialog_id) and int(dialog_id) > 0

    @staticmethod
    def isChatDialog(dialog_id):
        return not DialogObject.isEncryptedDialog(dialog_id) and int(dialog_id) < 0

    @staticmethod
    def isChannel(dialog):
        return _is(getattr(dialog, 'peer', None), 'TL_peerChannel')

    @staticmethod
    def getPeerDialogId(peer):
        if peer is None:
            return 0
        if _is(peer, 'TL_peerUser', 'TL_inputPeerUser', 'TL_inputPeerSelf', 'TL_inputUser'):
            return int(getattr(peer, 'user_id', 0))
        if _is(peer, 'TL_peerChat', 'TL_inputPeerChat'):
            return -int(peer.chat_id)
        if _is(peer, 'TL_peerChannel', 'TL_inputPeerChannel', 'TL_inputChannel'):
            return -int(peer.channel_id)
        user_id = int(getattr(peer, 'user_id', 0) or 0)
        if user_id:
            return user_id
        chat_id = int(getattr(peer, 'chat_id', 0) or 0)
        if chat_id:
            return -chat_id
        return -int(getattr(peer, 'channel_id', 0) or 0)

    @staticmethod
    def getLastMessageOrDraftDate(dialog, draft):
        return max(int(getattr(draft, 'date', 0) or 0), int(getattr(dialog, 'last_message_date', 0) or 0))

    @staticmethod
    def isFolderDialogId(dialog_id):
        return False

    @staticmethod
    def getDialogTitle(value):
        if _is(value, 'User'):
            return UserObject.getUserName(value)
        return getattr(value, 'title', '') if value is not None else ''

    @staticmethod
    def getPublicUsername(value):
        if _is(value, 'User'):
            return UserObject.getPublicUsername(value)
        return ChatObject.getPublicUsername(value)


@java_class('org.telegram.messenger.MessageObject')
class MessageObject(JavaObject):
    __java_instance_fields__ = {'audioProgress': 'float', 'audioProgressSec': 'int', 'audioProgressMs': 'int'}
    TYPE_TEXT = 0
    TYPE_PHOTO = 1
    TYPE_VOICE = 2
    TYPE_VIDEO = 3
    TYPE_GEO = 4
    TYPE_ROUND_VIDEO = 5
    TYPE_LOADING = 6
    TYPE_GIF = 8
    TYPE_FILE = 9
    TYPE_DATE = 10
    TYPE_ACTION_PHOTO = 11
    TYPE_CONTACT = 12
    TYPE_STICKER = 13
    TYPE_MUSIC = 14
    TYPE_ANIMATED_STICKER = 15
    TYPE_PHONE_CALL = 16
    TYPE_POLL = 17
    TYPE_GIFT_PREMIUM = 18
    TYPE_EMOJIS = 19
    TYPE_STORY = 23
    TYPE_JOINED_CHANNEL = 27
    TYPE_PAID_MEDIA = 29
    POSITION_FLAG_LEFT = 1
    POSITION_FLAG_RIGHT = 2
    POSITION_FLAG_TOP = 4
    POSITION_FLAG_BOTTOM = 8

    def __init__(self, account, message, *arguments):
        self.currentAccount = int(account)
        self.messageOwner = message
        self._audio_progress = 0.0
        self._audio_progress_sec = 0
        self._audio_progress_ms = 0
        self.replyMessageObject = None
        self.viewsReloaded = False
        self.messageText = getattr(message, 'message', '') or ''
        self.caption = None
        self.type = MessageObject.TYPE_TEXT
        self.setType()
        if self.type not in (MessageObject.TYPE_TEXT,) and self.messageText:
            self.caption = self.messageText
        self.forceUpdate = False
        self.isDateObject = False
        self.deleted = False
        self.scheduled = False
        self.contentType = 0
        self.textHeight = 0
        self.textWidth = 0
        self.attachPathExists = False
        self.mediaExists = False
        self.localType = 0
        self.localName = None
        self.localUserName = None
        self.localChannel = False
        self.wasJustSent = False
        self.isRestrictedMessage = False
        self.previousCaption = None
        self.previousMessage = None
        self.highlightedWords = None
        self.parentEmbed = None
        self.sponsoredMedia = None
        self.translated = False
        self.messageTrimmedToHighlight = None
        self.photoThumbs = ArrayList()
        self.photoThumbs2 = None
        self.currentPhotoObject = None
        self.emojiAnimatedSticker = None
        self.emojiAnimatedStickerId = None
        self.reactionsChanged = False
        self.isPrimaryGroupMessage = False
        self.hasRtl = False
        self.lastLineWidth = 0
        self.textLayoutBlocks = None
        self.linkDescription = None
        self.isSpoilersRevealed = False
        self.eventId = 0
        self.sponsoredId = None
        self.isRepostPreview = False
        self.forceAvatar = False
        self.customAvatarDrawable = None
        self.searchType = 0
        self.isOutOwnerCached = None
        self.isSaved = MessageObject._dialog_id(message) == _client(self.currentAccount)
        self.isSavedFiltered = False
        self.generateThumbs(False)

    def _playback(self):
        from onegram.emulation import telegram_core
        if not telegram_core.available():
            return None
        from onegram.emulation.telegram_media import MediaController
        player = MediaController.getInstance()._player()
        if player is None or not player.responds('item') or not player.responds('offset'):
            return None
        item = player.send('item')
        if item is None:
            return None
        from onegram import objc
        key = objc.to_python(item.send('key'))
        if not isinstance(key, int) or key != self.getId():
            return None
        peer = int(item.send('peerId')) if item.responds('peerId') else int(item.send('conversationId'))
        if peer != telegram_core.peer_id_for_dialog(self.getDialogId()):
            return None
        fraction = max(0.0, min(1.0, float(player.send('offset'))))
        duration = max(0.0, float(player.send('duration'))) if player.responds('duration') else 0.0
        return fraction, duration

    def _get_audio_progress(self):
        playback = self._playback()
        return playback[0] if playback is not None else self._audio_progress

    def _set_audio_progress(self, value):
        self._audio_progress = float(value)

    def _get_audio_progress_sec(self):
        playback = self._playback()
        return int(playback[0] * playback[1]) if playback is not None else self._audio_progress_sec

    def _set_audio_progress_sec(self, value):
        self._audio_progress_sec = int(value)

    def _get_audio_progress_ms(self):
        playback = self._playback()
        return int(playback[0] * playback[1] * 1000) if playback is not None else self._audio_progress_ms

    def _set_audio_progress_ms(self, value):
        self._audio_progress_ms = int(value)

    audioProgress = property(_get_audio_progress, _set_audio_progress)
    audioProgressSec = property(_get_audio_progress_sec, _set_audio_progress_sec)
    audioProgressMs = property(_get_audio_progress_ms, _set_audio_progress_ms)

    @signature(returns='void')
    def setType(self):
        self.type = MessageObject._compute_type(self.messageOwner)

    @staticmethod
    def _compute_type(message):
        media = MessageObject._media(message)
        if message is None:
            return MessageObject.TYPE_TEXT
        if _is(message, 'TL_messageService'):
            return MessageObject.TYPE_DATE if getattr(message, 'action', None) is None else 10
        if media is None or _is(media, 'TL_messageMediaEmpty', 'TL_messageMediaWebPage'):
            return MessageObject.TYPE_TEXT
        if _is(media, 'TL_messageMediaPhoto'):
            return MessageObject.TYPE_PHOTO
        if _is(media, 'TL_messageMediaGeo', 'TL_messageMediaVenue', 'TL_messageMediaGeoLive'):
            return MessageObject.TYPE_GEO
        if _is(media, 'TL_messageMediaContact'):
            return MessageObject.TYPE_CONTACT
        if _is(media, 'TL_messageMediaPoll', 'TL_messageMediaToDo'):
            return MessageObject.TYPE_POLL
        if _is(media, 'TL_messageMediaStory'):
            return MessageObject.TYPE_STORY
        if _is(media, 'TL_messageMediaPaidMedia'):
            return MessageObject.TYPE_PAID_MEDIA
        document = getattr(media, 'document', None)
        if document is not None:
            if MessageObject.isAnimatedStickerDocument(document) or MessageObject.isVideoStickerDocument(document):
                return MessageObject.TYPE_ANIMATED_STICKER
            if MessageObject.isStickerDocument(document):
                return MessageObject.TYPE_STICKER
            if MessageObject.isRoundVideoDocument(document):
                return MessageObject.TYPE_ROUND_VIDEO
            if MessageObject.isGifDocument(document, getattr(message, 'grouped_id', 0) != 0):
                return MessageObject.TYPE_GIF
            if MessageObject.isVoiceDocument(document):
                return MessageObject.TYPE_VOICE
            if MessageObject.isVideoDocument(document):
                return MessageObject.TYPE_VIDEO
            if MessageObject.isMusicDocument(document):
                return MessageObject.TYPE_MUSIC
            return MessageObject.TYPE_FILE
        return MessageObject.TYPE_TEXT

    @staticmethod
    def _media(value):
        if value is None:
            return None
        if isinstance(value, MessageObject):
            if value.sponsoredMedia is not None:
                return value.sponsoredMedia
            value = value.messageOwner
        media = getattr(value, 'media', None)
        if media is not None and not _is(media, 'TL_messageMediaPaidMedia'):
            extended = getattr(media, 'extended_media', None)
            if extended and _is(extended[0], 'TL_messageExtendedMedia'):
                return extended[0].media
        return media

    @staticmethod
    def _document(value):
        if isinstance(value, MessageObject):
            value = value.messageOwner
        media = MessageObject._media(value)
        if media is None:
            return None
        if _is(media, 'TL_messageMediaWebPage'):
            return getattr(media.webpage, 'document', None)
        if _is(media, 'TL_messageMediaGame'):
            return getattr(media.game, 'document', None)
        if _is(media, 'TL_messageMediaStory'):
            item = getattr(media, 'storyItem', None)
            return getattr(getattr(item, 'media', None), 'document', None) if item is not None else None
        if _is(media, 'TL_messageMediaPaidMedia'):
            extended = getattr(media, 'extended_media', None) or ()
            if len(extended) == 1 and _is(extended[0], 'TL_messageExtendedMedia'):
                return getattr(extended[0].media, 'document', None)
            return None
        return getattr(media, 'document', None)

    @staticmethod
    def getPhoto(message):
        media = MessageObject._media(message)
        if _is(media, 'TL_messageMediaWebPage'):
            return getattr(media.webpage, 'photo', None)
        return getattr(media, 'photo', None) if media is not None else None

    @staticmethod
    def isStickerDocument(document):
        if document is None:
            return False
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeSticker'):
                return document.mime_type in ('image/webp', 'video/webm')
        return False

    @staticmethod
    def isVideoStickerDocument(document):
        if document is None:
            return False
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeSticker', 'TL_documentAttributeCustomEmoji'):
                return document.mime_type == 'video/webm'
        return False

    @staticmethod
    def isAnimatedStickerDocument(document, *arguments):
        if document is None:
            return False
        if document.mime_type == 'application/x-tgsticker':
            return any(_is(attribute, 'TL_documentAttributeSticker', 'TL_documentAttributeCustomEmoji') for attribute in _attributes(document))
        return False

    @staticmethod
    def isStaticStickerDocument(document):
        return document is not None and document.mime_type == 'image/webp'

    @staticmethod
    def isNewGifDocument(document):
        if document is None or document.mime_type != 'video/mp4':
            return False
        width = height = 0
        animated = False
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeAnimated'):
                animated = True
            elif _is(attribute, 'TL_documentAttributeVideo'):
                width, height = attribute.w, attribute.h
        return animated and width <= 1280 and height <= 1280

    @staticmethod
    def isGifDocument(document, has_group=False):
        return document is not None and document.mime_type is not None and (document.mime_type == 'image/gif' and not has_group or MessageObject.isNewGifDocument(document))

    @staticmethod
    def isRoundVideoDocument(document):
        if document is None or document.mime_type != 'video/mp4':
            return False
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeVideo'):
                return bool(attribute.round_message) and attribute.w <= 1280 and attribute.h <= 1280
        return False

    @staticmethod
    def isVoiceDocument(document):
        if document is None:
            return False
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeAudio'):
                return bool(attribute.voice)
        return False

    @staticmethod
    def isMusicDocument(document):
        if document is None:
            return False
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeAudio'):
                return not attribute.voice
        mime = (document.mime_type or '').lower()
        if mime in ('audio/flac', 'audio/ogg', 'audio/opus', 'audio/x-opus+ogg'):
            return True
        return mime == 'application/octet-stream' and FileLoaderNames.document_name(document).endswith('.opus')

    @staticmethod
    def isVideoDocument(document):
        if document is None:
            return False
        animated = video = False
        width = height = 0
        filename = None
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeVideo'):
                if attribute.round_message:
                    return False
                video = True
                width, height = attribute.w, attribute.h
            elif _is(attribute, 'TL_documentAttributeAnimated'):
                animated = True
            elif _is(attribute, 'TL_documentAttributeFilename'):
                filename = attribute.file_name
        if filename and filename.lower().endswith(('.mkv', '.mp4', '.mov')):
            video = True
        if animated and (width > 1280 or height > 1280):
            animated = False
        return video and not animated

    @staticmethod
    def _animated_emoji(document):
        return document is not None and any(_is(attribute, 'TL_documentAttributeCustomEmoji') for attribute in _attributes(document))

    @staticmethod
    def isDocumentHasThumb(document):
        thumbs = getattr(document, 'thumbs', None) if document is not None else None
        return bool(thumbs) and any(not _is(size, 'TL_photoSizeEmpty') for size in thumbs)

    @staticmethod
    def _media_empty(message, allow_webpage=True):
        media = MessageObject._media(message)
        return message is None or media is None or _is(media, 'TL_messageMediaEmpty') or allow_webpage and _is(media, 'TL_messageMediaWebPage')

    @staticmethod
    def isMediaEmptyWebpage(message):
        media = MessageObject._media(message)
        return message is None or media is None or _is(media, 'TL_messageMediaEmpty')

    @staticmethod
    def getPeerId(peer):
        return DialogObject.getPeerDialogId(peer)

    @staticmethod
    def _from_chat_id(message):
        from_id = getattr(message, 'from_id', None) if message is not None else None
        if from_id is None:
            return MessageObject.getPeerId(getattr(message, 'peer_id', None))
        return MessageObject.getPeerId(from_id)

    @staticmethod
    def _dialog_id(message):
        if message is None:
            return 0
        if getattr(message, 'dialog_id', 0):
            return int(message.dialog_id)
        peer = getattr(message, 'peer_id', None)
        dialog = MessageObject.getPeerId(peer)
        if dialog > 0 and not getattr(message, 'out', False) and _is(peer, 'TL_peerUser'):
            sender = MessageObject.getPeerId(getattr(message, 'from_id', None))
            if sender > 0 and sender != dialog:
                dialog = sender
        message.dialog_id = dialog
        return dialog

    @staticmethod
    def isMusicMessage(message):
        media = MessageObject._media(message)
        if _is(media, 'TL_messageMediaWebPage'):
            return MessageObject.isMusicDocument(getattr(media.webpage, 'document', None))
        return media is not None and MessageObject.isMusicDocument(getattr(media, 'document', None))

    @staticmethod
    def isGifMessage(message):
        media = MessageObject._media(message)
        if _is(media, 'TL_messageMediaWebPage'):
            return MessageObject.isGifDocument(getattr(media.webpage, 'document', None))
        return media is not None and MessageObject.isGifDocument(getattr(media, 'document', None), getattr(message, 'grouped_id', 0) != 0)

    @staticmethod
    def isRoundVideoMessage(message):
        return MessageObject.isRoundVideoDocument(MessageObject._document(message))

    @staticmethod
    def isVoiceMessage(message):
        return MessageObject.isVoiceDocument(MessageObject._document(message))

    @staticmethod
    def isNewGifMessage(message):
        return MessageObject.isNewGifDocument(MessageObject._document(message))

    @staticmethod
    def isVideoMessage(message):
        document = MessageObject._document(message)
        if MessageObject.isVideoSticker(document):
            return False
        return MessageObject.isVideoDocument(document)

    @staticmethod
    def isStickerMessage(message):
        return MessageObject.isStickerDocument(MessageObject._document(message))

    @staticmethod
    def isAnimatedStickerMessage(message):
        return MessageObject.isAnimatedStickerDocument(MessageObject._document(message))

    @staticmethod
    def isLiveLocationMessage(message):
        return _is(MessageObject._media(message), 'TL_messageMediaGeoLive')

    @staticmethod
    def isGameMessage(message):
        return _is(MessageObject._media(message), 'TL_messageMediaGame')

    @staticmethod
    def isInvoiceMessage(message):
        return _is(MessageObject._media(message), 'TL_messageMediaInvoice')

    @staticmethod
    def _is_photo(message):
        media = MessageObject._media(message)
        if _is(media, 'TL_messageMediaWebPage'):
            return getattr(media.webpage, 'photo', None) is not None and getattr(media.webpage, 'document', None) is None
        return _is(media, 'TL_messageMediaPhoto')

    @staticmethod
    def isForwardedMessage(message):
        return message is not None and getattr(message, 'fwd_from', None) is not None

    @staticmethod
    def _topic_id(*arguments):
        message = None
        for argument in arguments:
            if isinstance(argument, MessageObject):
                message = argument.messageOwner
                break
            if hasattr(argument, 'peer_id'):
                message = argument
                break
        if message is None:
            return 0
        reply = getattr(message, 'reply_to', None)
        if reply is not None and getattr(reply, 'forum_topic', False):
            return int(getattr(reply, 'reply_to_top_id', 0) or getattr(reply, 'reply_to_msg_id', 0) or 0)
        return 0

    @staticmethod
    def getStickerSetId(document):
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeSticker', 'TL_documentAttributeCustomEmoji'):
                stickerset = attribute.stickerset
                return int(getattr(stickerset, 'id', -1) or -1)
        return -1

    @staticmethod
    def getStickerSetName(document):
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeSticker', 'TL_documentAttributeCustomEmoji'):
                return getattr(attribute.stickerset, 'short_name', None)
        return None

    @staticmethod
    def findAnimatedEmojiEmoticon(document, fallback=None, *arguments):
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeCustomEmoji', 'TL_documentAttributeSticker'):
                return attribute.alt
        return fallback

    @staticmethod
    def getStickerEmoji(document):
        return MessageObject.findAnimatedEmojiEmoticon(document)

    def getId(self):
        return int(getattr(self.messageOwner, 'id', 0))

    def getRealId(self):
        return int(getattr(self.messageOwner, 'realId', 0) or self.getId())

    def _instance_getDialogId(self):
        return MessageObject._dialog_id(self.messageOwner)

    def getChatId(self):
        peer = getattr(self.messageOwner, 'peer_id', None)
        if _is(peer, 'TL_peerChat'):
            return peer.chat_id
        if _is(peer, 'TL_peerChannel'):
            return peer.channel_id
        return 0

    def getChannelId(self):
        peer = getattr(self.messageOwner, 'peer_id', None)
        return int(getattr(peer, 'channel_id', 0) or 0) if peer is not None else 0

    def _instance_getFromChatId(self):
        return MessageObject._from_chat_id(self.messageOwner)

    def getSenderId(self):
        fwd = getattr(self.messageOwner, 'fwd_from', None)
        if fwd is not None and getattr(fwd, 'saved_from_peer', None) is not None:
            if getattr(fwd, 'from_id', None) is not None:
                return MessageObject.getPeerId(fwd.from_id)
            return MessageObject.getPeerId(fwd.saved_from_peer)
        return self.getFromChatId()

    def getFromPeerObject(self):
        sender = self.getFromChatId()
        controller = MessagesController.getInstance(self.currentAccount)
        return controller.getUser(sender) if sender > 0 else controller.getChat(-sender)

    def _instance_isOut(self):
        return bool(getattr(self.messageOwner, 'out', False))

    def isOutOwner(self):
        return self.isOut() and not getattr(self.messageOwner, 'post', False)

    def isFromUser(self):
        return _is(getattr(self.messageOwner, 'from_id', None), 'TL_peerUser') and not getattr(self.messageOwner, 'post', False)

    def isFromChannel(self):
        return _is(getattr(self.messageOwner, 'peer_id', None), 'TL_peerChannel') and getattr(self.messageOwner, 'post', False)

    def isFromChat(self):
        if self.getDialogId() == _client(self.currentAccount):
            return True
        peer = getattr(self.messageOwner, 'peer_id', None)
        if peer is None:
            return False
        if int(getattr(peer, 'chat_id', 0) or 0) != 0:
            return True
        channel_id = int(getattr(peer, 'channel_id', 0) or 0)
        if channel_id == 0:
            return False
        return ChatObject.isMegagroup(MessagesController.getInstance(self.currentAccount).getChat(channel_id))

    def isFromGroup(self):
        peer = getattr(self.messageOwner, 'peer_id', None)
        channel_id = int(getattr(peer, 'channel_id', 0) or 0) if peer is not None else 0
        chat = MessagesController.getInstance(self.currentAccount).getChat(channel_id) if channel_id else None
        return _is(getattr(self.messageOwner, 'from_id', None), 'TL_peerChannel') and ChatObject.isMegagroup(chat)

    def isSponsored(self):
        return self.sponsoredId is not None

    def _instance_isEphemeral(self):
        return MessageObject._ephemeral(self.messageOwner)

    @staticmethod
    def _ephemeral(message):
        if message is None:
            return False
        return (int(getattr(message, 'id', 0) or 0) & 0x70000000) == 0x60000000 or int(getattr(message, 'ephemeralReceiverBotId', 0) or 0) != 0

    def _avatar_by_peer(self, from_chat):
        dialog_id = self.getDialogId()
        if dialog_id < 0:
            chat = MessagesController.getInstance(self.currentAccount).getChat(-dialog_id)
            if self.isEphemeral() and ChatObject.isChannelAndNotMegaGroup(chat):
                return False
            signature_profiles = chat is not None and bool(getattr(chat, 'signature_profiles', False))
        else:
            signature_profiles = dialog_id == UserObject.VERIFY
        fwd = getattr(self.messageOwner, 'fwd_from', None)
        from_user = self.isFromUser() and (not from_chat or self.isFromChat())
        return not self.isSponsored() and (from_user or self.isFromGroup() or signature_profiles or self.eventId != 0 or
                                           (fwd is not None and getattr(fwd, 'saved_from_peer', None) is not None))

    def needDrawAvatar(self):
        if self.type == MessageObject.TYPE_JOINED_CHANNEL:
            return False
        if self.isRepostPreview or self.isSaved or self.forceAvatar or self.customAvatarDrawable is not None or self.searchType != 0:
            return True
        return self._avatar_by_peer(False)

    def needDrawAvatarInternal(self):
        if self.isRepostPreview or self.isSaved or self.forceAvatar or self.customAvatarDrawable is not None:
            return True
        if getattr(self.messageOwner, 'guestchat_via_from', None) is not None or self.searchType != 0:
            return True
        return self._avatar_by_peer(True)

    def isForwarded(self):
        return MessageObject.isForwardedMessage(self.messageOwner)

    def _instance_isUnread(self):
        return bool(getattr(self.messageOwner, 'unread', False))

    def _instance_isContentUnread(self):
        return bool(getattr(self.messageOwner, 'media_unread', False))

    def isSent(self):
        return getattr(self.messageOwner, 'send_state', 0) == 0 or self.getId() > 0

    def isSending(self):
        return getattr(self.messageOwner, 'send_state', 0) == 1 and self.getId() < 0

    def isSendError(self):
        return getattr(self.messageOwner, 'send_state', 0) == 2 and self.getId() < 0

    def isEditing(self):
        return False

    def _instance_isPhoto(self):
        return MessageObject._is_photo(self.messageOwner)

    def isVideo(self):
        return MessageObject.isVideoMessage(self.messageOwner)

    def isGif(self):
        return MessageObject.isGifMessage(self.messageOwner)

    def isVoice(self):
        return MessageObject.isVoiceMessage(self.messageOwner)

    def isMusic(self):
        return MessageObject.isMusicMessage(self.messageOwner)

    def isRoundVideo(self):
        return MessageObject.isRoundVideoMessage(self.messageOwner)

    def isSticker(self):
        return self.type in (MessageObject.TYPE_STICKER, MessageObject.TYPE_ANIMATED_STICKER)

    def isAnimatedSticker(self):
        return self.type == MessageObject.TYPE_ANIMATED_STICKER

    def _instance_isAnimatedEmoji(self):
        return self.emojiAnimatedSticker is not None

    def _instance_isVideoSticker(self):
        return MessageObject.isVideoStickerDocument(self.getDocument())

    def isDocument(self):
        return self.getDocument() is not None and not self.isVideo() and not self.isMusic() and not self.isVoice() and not self.isAnyKindOfSticker()

    def isAnyKindOfSticker(self):
        return self.type in (MessageObject.TYPE_STICKER, MessageObject.TYPE_ANIMATED_STICKER, MessageObject.TYPE_EMOJIS)

    @staticmethod
    def addEntitiesToText(text, entities, *arguments):
        from onegram.emulation import telegram_entity_spans
        return telegram_entity_spans.apply(text, entities)

    @staticmethod
    def replaceAnimatedEmoji(text, entities, metrics, *arguments):
        from onegram.emulation import telegram_entity_spans
        return telegram_entity_spans.animated_emoji(text, entities, metrics)

    def isLiveLocation(self):
        return MessageObject.isLiveLocationMessage(self.messageOwner)

    def isPoll(self):
        return _is(MessageObject._media(self.messageOwner), 'TL_messageMediaPoll')

    def isWebpage(self):
        return _is(MessageObject._media(self.messageOwner), 'TL_messageMediaWebPage')

    def _instance_isMediaEmpty(self):
        return MessageObject._media_empty(self.messageOwner)

    def hasValidGroupId(self):
        return self.getGroupId() != 0

    def getGroupId(self):
        return int(getattr(self.messageOwner, 'grouped_id', 0) or 0)

    def getGroupIdForUse(self):
        return self.getGroupId()

    def _instance_getDocument(self):
        return MessageObject._document(self.messageOwner)

    def _instance_getMedia(self):
        return MessageObject._media(self)

    def getDocumentName(self):
        return FileLoaderNames.document_name(self.getDocument())

    def getFileName(self):
        document = self.getDocument()
        if document is not None:
            return FileLoaderNames.attach_name(document)
        photo = MessageObject.getPhoto(self.messageOwner)
        return 'photo_%d.jpg' % photo.id if photo is not None else ''

    def getMimeType(self):
        document = self.getDocument()
        if document is not None:
            return document.mime_type
        return 'image/jpeg' if self.isPhoto() else ''

    def getSize(self):
        document = self.getDocument()
        return int(getattr(document, 'size', 0) or 0) if document is not None else 0

    def getDuration(self):
        document = self.getDocument()
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeVideo', 'TL_documentAttributeAudio'):
                return float(attribute.duration)
        return 0.0

    @staticmethod
    def _artwork_url(document, small):
        from urllib.parse import quote_plus
        if document is None or getattr(document, 'mime_type', None) == 'audio/ogg':
            return None
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeAudio'):
                if getattr(attribute, 'voice', False):
                    return None
                performer = getattr(attribute, 'performer', None) or ''
                title = getattr(attribute, 'title', None) or ''
                for excluded in (' vs. ', ' vs ', ' versus ', ' ft. ', ' ft ', ' featuring ',
                                 ' feat. ', ' feat ', ' presents ', ' pres. ', ' pres ', ' and ', ' & ', ' . '):
                    performer = performer.replace(excluded, ' ')
                if not performer and not title:
                    return None
                return 'athumb://itunes.apple.com/search?term=%s&entity=song&limit=4%s' % (
                    quote_plus(performer + ' - ' + title), '&s=1' if small else '')
        return None

    @signature('boolean', returns='java.lang.String')
    def getArtworkUrl(self, small):
        document = self.getDocument() if isinstance(self, MessageObject) else self
        return MessageObject._artwork_url(document, small)

    @staticmethod
    @java_name('getArtworkUrl')
    @signature('org.telegram.tgnet.TLRPC$Document', 'boolean', returns='java.lang.String')
    def getArtworkUrlDocument(document, small):
        return MessageObject._artwork_url(document, small)

    def getMusicTitle(self, unknown=True):
        from onegram.emulation.telegram_messenger import LocaleController
        for attribute in _attributes(self.getDocument()):
            if _is(attribute, 'TL_documentAttributeAudio'):
                if attribute.voice:
                    return LocaleController.formatDateAudio(self.messageOwner.date, True)
                if attribute.title:
                    return attribute.title
        name = self.getDocumentName()
        if name:
            return name
        return LocaleController.getString('AudioUnknownTitle') if unknown else None

    def getMusicAuthor(self, unknown=True):
        from onegram.emulation.telegram_messenger import LocaleController
        for attribute in _attributes(self.getDocument()):
            if _is(attribute, 'TL_documentAttributeAudio') and not attribute.voice and attribute.performer:
                return attribute.performer
        return LocaleController.getString('AudioUnknownArtist') if unknown else None

    def getReplyMsgId(self):
        reply = getattr(self.messageOwner, 'reply_to', None)
        return int(getattr(reply, 'reply_to_msg_id', 0) or 0) if reply is not None else 0

    def getReplyTopMsgId(self, *arguments):
        reply = getattr(self.messageOwner, 'reply_to', None)
        return int(getattr(reply, 'reply_to_top_id', 0) or 0) if reply is not None else 0

    def _instance_getTopicId(self):
        return MessageObject._topic_id(self.messageOwner)

    def isReply(self):
        return self.getReplyMsgId() != 0

    def getForwardedName(self):
        fwd = getattr(self.messageOwner, 'fwd_from', None)
        if fwd is None:
            return None
        if getattr(fwd, 'from_name', None):
            return fwd.from_name
        source = MessageObject.getPeerId(getattr(fwd, 'from_id', None))
        if source > 0:
            user = MessagesController.getInstance(self.currentAccount).getUser(source)
            return UserObject.getUserName(user) if user is not None else None
        if source < 0:
            chat = MessagesController.getInstance(self.currentAccount).getChat(-source)
            return chat.title if chat is not None else None
        return None

    def getForwardedFromId(self):
        fwd = getattr(self.messageOwner, 'fwd_from', None)
        return MessageObject.getPeerId(getattr(fwd, 'from_id', None)) if fwd is not None else 0

    def needDrawBluredPreview(self):
        return False

    def hasMediaSpoilers(self):
        media = MessageObject._media(self.messageOwner)
        return bool(getattr(media, 'spoiler', False)) if media is not None else False

    def canEditMessage(self, chat=None):
        if not self.isOut() and not ChatObject.canUserDoAdminAction(chat, ChatObject.ACTION_EDIT_MESSAGES):
            return False
        return self.getId() > 0 and not self.isForwarded()

    def canDeleteMessage(self, in_scheduled=False, chat=None):
        if self.getId() < 0 or self.isOut():
            return True
        if chat is None:
            return self.getDialogId() > 0
        return ChatObject.canUserDoAdminAction(chat, ChatObject.ACTION_DELETE_MESSAGES) or not ChatObject.isChannel(chat)

    def canForwardMessage(self):
        return not getattr(self.messageOwner, 'noforwards', False)

    def getContentType(self):
        return self.contentType

    def getApproximateHeight(self):
        return 0

    def isSecretMedia(self):
        return int(getattr(self.messageOwner, 'ttl', 0) or 0) > 0

    def isPinned(self):
        return bool(getattr(self.messageOwner, 'pinned', False))

    def isScheduled(self):
        return self.scheduled

    def isEdited(self):
        return int(getattr(self.messageOwner, 'edit_date', 0) or 0) != 0 and not getattr(self.messageOwner, 'edit_hide', False)

    def isPrivate(self):
        return self.getDialogId() > 0

    def isTopicMainMessage(self):
        return False

    def getFilePath(self):
        document = self.getDocument()
        target = document if document is not None else MessageObject.getPhoto(self.messageOwner)
        return getattr(target, 'local_path', None) if target is not None else None

    def generateThumbs(self, update):
        message = self.messageOwner
        media = MessageObject._media(message)
        sizes = None
        if self.type == MessageObject.TYPE_PHOTO or _is(media, 'TL_messageMediaPhoto'):
            sizes = getattr(getattr(media, 'photo', None), 'sizes', None)
        else:
            document = MessageObject._document(message)
            if document is not None:
                sizes = getattr(document, 'thumbs', None)
            elif _is(media, 'TL_messageMediaWebPage'):
                photo = getattr(getattr(media, 'webpage', None), 'photo', None)
                sizes = getattr(photo, 'sizes', None)
        if not sizes:
            if not update:
                self.photoThumbs = ArrayList()
            return
        if update and self.photoThumbs:
            known = {getattr(size, 'type', None): index for index, size in enumerate(self.photoThumbs)}
            for size in sizes:
                index = known.get(getattr(size, 'type', None))
                if index is None:
                    self.photoThumbs.add(size)
                else:
                    self.photoThumbs.set(index, size)
        else:
            self.photoThumbs = ArrayList(list(sizes))

    def toString(self):
        return 'MessageObject{id=%d, dialog=%d, type=%d}' % (self.getId(), self.getDialogId(), self.type)


def _round(value):
    if math.isnan(value):
        return 0
    if math.isinf(value):
        return 2147483647 if value > 0 else -2147483648
    return max(-2147483648, min(2147483647, int(math.floor(value + 0.5))))


def _ratio(width, height):
    width = float(width or 0)
    height = float(height or 0)
    if height == 0.0:
        return math.nan if width == 0.0 else math.copysign(math.inf, width)
    return width / height


def _divide(numerator, denominator):
    numerator = float(numerator)
    denominator = float(denominator)
    if denominator == 0.0:
        return math.nan if numerator == 0.0 else math.copysign(math.inf, numerator)
    return numerator / denominator


def _float_array(values):
    return jvm.array_type('float')(values)


@java_class('org.telegram.messenger.MessageObject$GroupedMessagePosition')
class GroupedMessagePosition(JavaObject):
    def __init__(self):
        self.minX = 0
        self.maxX = 0
        self.minY = 0
        self.maxY = 0
        self.pw = 0
        self.ph = 0.0
        self.aspectRatio = 0.0
        self.last = False
        self.spanSize = 0
        self.leftSpanOffset = 0
        self.edge = False
        self.flags = 0
        self.siblingHeights = None
        self.photoWidth = 0
        self.photoHeight = 0
        self.top = 0.0
        self.left = 0.0

    def set(self, min_x, max_x, min_y, max_y, width, height, flags):
        self.minX = int(min_x)
        self.maxX = int(max_x)
        self.minY = int(min_y)
        self.maxY = int(max_y)
        self.pw = int(width)
        self.spanSize = int(width)
        self.ph = float(height)
        self.flags = int(flags) & 0xff


@java_class('org.telegram.messenger.MessageObject$GroupedMessages$TransitionParams')
class GroupedTransitionParams(JavaObject):
    def __init__(self):
        self.left = 0
        self.top = 0
        self.right = 0
        self.bottom = 0
        self.drawBackgroundForDeletedItems = False
        self.backgroundChangeBounds = False
        self.pinnedTop = False
        self.pinnedBotton = False
        self.cell = None
        self.isNewGroup = False
        self.reset()

    def reset(self):
        self.captionEnterProgress = 1.0
        self.offsetBottom = 0.0
        self.offsetTop = 0.0
        self.offsetRight = 0.0
        self.offsetLeft = 0.0
        self.drawCaptionLayout = False


class _LayoutAttempt(object):
    __slots__ = ('lineCounts', 'heights')

    def __init__(self, counts, heights):
        self.lineCounts = list(counts)
        self.heights = list(heights)


@java_class('org.telegram.messenger.MessageObject$GroupedMessages')
class GroupedMessages(JavaObject):
    TransitionParams = GroupedTransitionParams

    def __init__(self):
        from onegram.emulation.android_util import LongSparseArray
        self.groupId = 0
        self.hasSibling = False
        self.hasCaption = False
        self.messages = ArrayList()
        self.posArray = ArrayList()
        self.positions = HashMap()
        self.positionsArray = LongSparseArray()
        self.captionMessage = None
        self.isDocuments = False
        self.captionAbove = False
        self.cachedWidthForCaption = -1
        self.reversed = False
        self.transitionParams = GroupedTransitionParams()
        self._max_width = 800

    def getPosition(self, message):
        if message is None:
            return None
        position = self.positions.get(message)
        if position is None:
            position = self.positionsArray.get(message.getId())
        return position

    def _multi_height(self, ratios, start, end):
        return _divide(float(self._max_width), sum(ratios[start:end]))

    def _first_pass(self, count):
        from onegram.emulation.telegram_media import FileLoader
        from onegram.emulation.telegram_messenger import AndroidUtilities
        proportions = []
        average = 1.0
        is_out = False
        force = False
        need_share = False
        check_caption = True
        order = range(count - 1, -1, -1) if self.reversed else range(count)
        first = count - 1 if self.reversed else 0
        last = 0 if self.reversed else count - 1
        for index in order:
            message = self.messages.get(index)
            owner = message.messageOwner
            if index == first:
                message.isOutOwnerCached = None
                is_out = message.isOutOwner()
                fwd = getattr(owner, 'fwd_from', None)
                peer = getattr(owner, 'peer_id', None)
                media = MessageObject.getMedia(owner)
                forwarded = fwd is not None and getattr(fwd, 'saved_from_peer', None) is not None
                in_group = int(getattr(peer, 'channel_id', 0) or 0) != 0 or int(getattr(peer, 'chat_id', 0) or 0) != 0
                from_user = _is(getattr(owner, 'from_id', None), 'TL_peerUser')
                need_share = not is_out and (forwarded or (from_user and (in_group or _is(media, 'TL_messageMediaGame', 'TL_messageMediaInvoice'))))
                if message.isMusic() or message.isDocument():
                    self.isDocuments = True
            if owner is not None and getattr(owner, 'invert_media', False):
                self.captionAbove = True
            size = FileLoader.getClosestPhotoSizeWithSize(message.photoThumbs, AndroidUtilities.getPhotoSize())
            position = GroupedMessagePosition()
            position.last = index == last
            position.aspectRatio = 1.0 if size is None else _ratio(getattr(size, 'w', 0), getattr(size, 'h', 0))
            if position.aspectRatio > 1.2:
                proportions.append('w')
            elif position.aspectRatio < 0.8:
                proportions.append('n')
            else:
                proportions.append('q')
            average += position.aspectRatio
            if position.aspectRatio > 2.0:
                force = True
            self.positions.put(message, position)
            self.positionsArray.put(message.getId(), position)
            self.posArray.add(position)
            if message.caption is not None:
                if check_caption and self.captionMessage is None:
                    self.captionMessage = message
                    check_caption = False
                elif not self.isDocuments:
                    self.captionMessage = None
                self.hasCaption = True
        return ''.join(proportions), average, is_out, force, need_share

    def _layout_documents(self, count):
        for index in range(count):
            position = self.posArray.get(index)
            position.flags = MessageObject.POSITION_FLAG_LEFT | MessageObject.POSITION_FLAG_RIGHT
            if index == 0:
                position.flags |= MessageObject.POSITION_FLAG_TOP
                position.last = False
            elif index == count - 1:
                position.flags |= MessageObject.POSITION_FLAG_BOTTOM
                position.last = True
            else:
                position.last = False
            position.edge = True
            position.aspectRatio = 1.0
            position.minX = 0
            position.maxX = 0
            position.minY = index
            position.maxY = index
            position.spanSize = 1000
            position.pw = self._max_width
            position.ph = 100.0

    def calculate(self):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        LEFT = MessageObject.POSITION_FLAG_LEFT
        RIGHT = MessageObject.POSITION_FLAG_RIGHT
        TOP = MessageObject.POSITION_FLAG_TOP
        BOTTOM = MessageObject.POSITION_FLAG_BOTTOM
        dp = AndroidUtilities.dp
        self.posArray.clear()
        self.positions.clear()
        self.positionsArray.clear()
        self.captionMessage = None
        self._max_width = 800
        first_span_additional = 200
        count = self.messages.size()
        if count == 1:
            self.captionMessage = self.messages.get(0)
            return
        if count < 1:
            return
        max_height = 814.0
        max_x = 0
        self.hasSibling = False
        self.hasCaption = False
        self.captionAbove = False
        proportions, average, is_out, force, need_share = self._first_pass(count)
        if self.isDocuments:
            self._layout_documents(count)
            return
        if need_share:
            self._max_width -= 50
            first_span_additional += 50
        width_total = self._max_width
        display = float(min(AndroidUtilities.displaySize.x, AndroidUtilities.displaySize.y))
        scale = _divide(display, float(width_total))
        min_height = dp(120)
        min_width = int(_divide(float(dp(120)), scale))
        paddings_width = int(_divide(float(dp(40)), scale))
        max_aspect = width_total / max_height
        average = average / count
        min_h = dp(100) / max_height
        positions = [self.posArray.get(index) for index in range(count)]
        if not force and count in (2, 3, 4):
            if count == 2:
                first, second = positions
                if proportions == 'ww' and average > 1.4 * max_aspect and first.aspectRatio - second.aspectRatio < 0.2:
                    height = _round(min(_divide(width_total, first.aspectRatio), min(_divide(width_total, second.aspectRatio), max_height / 2.0))) / max_height
                    first.set(0, 0, 0, 0, width_total, height, LEFT | RIGHT | TOP)
                    second.set(0, 0, 1, 1, width_total, height, LEFT | RIGHT | BOTTOM)
                elif proportions in ('ww', 'qq'):
                    width = width_total // 2
                    height = _round(min(_divide(width, first.aspectRatio), min(_divide(width, second.aspectRatio), max_height))) / max_height
                    first.set(0, 0, 0, 0, width, height, LEFT | BOTTOM | TOP)
                    second.set(1, 1, 0, 0, width, height, RIGHT | BOTTOM | TOP)
                    max_x = 1
                else:
                    second_width = int(max(0.4 * width_total, _round(_divide(_divide(width_total, first.aspectRatio), _divide(1.0, first.aspectRatio) + _divide(1.0, second.aspectRatio)))))
                    first_width = width_total - second_width
                    if first_width < min_width:
                        difference = min_width - first_width
                        first_width = min_width
                        second_width -= difference
                    height = min(max_height, _round(min(_divide(first_width, first.aspectRatio), _divide(second_width, second.aspectRatio)))) / max_height
                    first.set(0, 0, 0, 0, first_width, height, LEFT | BOTTOM | TOP)
                    second.set(1, 1, 0, 0, second_width, height, RIGHT | BOTTOM | TOP)
                    max_x = 1
            elif count == 3:
                first, second, third = positions
                if proportions[0] == 'n':
                    third_height = min(max_height * 0.5, _round(_divide(second.aspectRatio * width_total, third.aspectRatio + second.aspectRatio)))
                    second_height = max_height - third_height
                    right_width = int(max(min_width, min(width_total * 0.5, _round(min(third_height * third.aspectRatio, second_height * second.aspectRatio)))))
                    left_width = _round(min(max_height * first.aspectRatio + paddings_width, width_total - right_width))
                    first.set(0, 0, 0, 1, left_width, 1.0, LEFT | BOTTOM | TOP)
                    second.set(1, 1, 0, 0, right_width, second_height / max_height, RIGHT | TOP)
                    third.set(0, 1, 1, 1, right_width, third_height / max_height, RIGHT | BOTTOM)
                    third.spanSize = width_total
                    first.siblingHeights = _float_array([third_height / max_height, second_height / max_height])
                    if is_out:
                        first.spanSize = width_total - right_width
                    else:
                        second.spanSize = width_total - left_width
                        third.leftSpanOffset = left_width
                    self.hasSibling = True
                    max_x = 1
                else:
                    first_height = _round(min(_divide(width_total, first.aspectRatio), max_height * 0.66)) / max_height
                    first.set(0, 1, 0, 0, width_total, first_height, LEFT | RIGHT | TOP)
                    width = width_total // 2
                    second_height = min(max_height - first_height, _round(min(_divide(width, second.aspectRatio), _divide(width, third.aspectRatio)))) / max_height
                    if second_height < min_h:
                        second_height = min_h
                    second.set(0, 0, 1, 1, width, second_height, LEFT | BOTTOM)
                    third.set(1, 1, 1, 1, width, second_height, RIGHT | BOTTOM)
                    max_x = 1
            else:
                first, second, third, fourth = positions
                if proportions[0] == 'w':
                    h0 = _round(min(_divide(width_total, first.aspectRatio), max_height * 0.66)) / max_height
                    first.set(0, 2, 0, 0, width_total, h0, LEFT | RIGHT | TOP)
                    h = float(_round(_divide(width_total, second.aspectRatio + third.aspectRatio + fourth.aspectRatio)))
                    w0 = int(max(min_width, min(width_total * 0.4, h * second.aspectRatio)))
                    w2 = int(max(max(min_width, width_total * 0.33), h * fourth.aspectRatio))
                    w1 = width_total - w0 - w2
                    if w1 < dp(58):
                        difference = dp(58) - w1
                        w1 = dp(58)
                        w0 -= difference // 2
                        w2 -= difference - difference // 2
                    h = min(max_height - h0, h)
                    h /= max_height
                    if h < min_h:
                        h = min_h
                    second.set(0, 0, 1, 1, w0, h, LEFT | BOTTOM)
                    third.set(1, 1, 1, 1, w1, h, BOTTOM)
                    fourth.set(2, 2, 1, 1, w2, h, RIGHT | BOTTOM)
                    max_x = 2
                else:
                    w = max(min_width, _round(_divide(max_height, _divide(1.0, second.aspectRatio) + _divide(1.0, third.aspectRatio) + _divide(1.0, fourth.aspectRatio))))
                    h0 = min(0.33, max(min_height, _divide(w, second.aspectRatio)) / max_height)
                    h1 = min(0.33, max(min_height, _divide(w, third.aspectRatio)) / max_height)
                    h2 = 1.0 - h0 - h1
                    w0 = _round(min(max_height * first.aspectRatio + paddings_width, width_total - w))
                    first.set(0, 0, 0, 2, w0, h0 + h1 + h2, LEFT | TOP | BOTTOM)
                    second.set(1, 1, 0, 0, w, h0, RIGHT | TOP)
                    third.set(0, 1, 1, 1, w, h1, RIGHT)
                    third.spanSize = width_total
                    fourth.set(0, 1, 2, 2, w, h2, RIGHT | BOTTOM)
                    fourth.spanSize = width_total
                    if is_out:
                        first.spanSize = width_total - w
                    else:
                        second.spanSize = width_total - w0
                        third.leftSpanOffset = w0
                        fourth.leftSpanOffset = w0
                    first.siblingHeights = _float_array([h0, h1, h2])
                    self.hasSibling = True
                    max_x = 1
        else:
            max_x = self._layout_lines(positions, average, is_out, min_width, min_h, max_height, max_x)
            if max_x is None:
                return
        avatar_offset = 108
        for index in range(count):
            position = positions[index]
            if is_out:
                if position.minX == 0:
                    position.spanSize += first_span_additional
                if position.flags & RIGHT:
                    position.edge = True
            else:
                if position.maxX == max_x or position.flags & RIGHT:
                    position.spanSize += first_span_additional
                if position.flags & LEFT:
                    position.edge = True
            message = self.messages.get(index)
            if not is_out and message.needDrawAvatarInternal():
                if position.edge:
                    if position.spanSize != 1000:
                        position.spanSize += avatar_offset
                    position.pw += avatar_offset
                elif position.flags & RIGHT:
                    if position.spanSize != 1000:
                        position.spanSize -= avatar_offset
                    elif position.leftSpanOffset != 0:
                        position.leftSpanOffset += avatar_offset

    def _layout_lines(self, positions, average, is_out, min_width, min_h, max_height, max_x):
        LEFT = MessageObject.POSITION_FLAG_LEFT
        RIGHT = MessageObject.POSITION_FLAG_RIGHT
        TOP = MessageObject.POSITION_FLAG_TOP
        BOTTOM = MessageObject.POSITION_FLAG_BOTTOM
        ratios = []
        for position in positions:
            ratio = max(1.0, position.aspectRatio) if average > 1.1 else min(1.0, position.aspectRatio)
            ratios.append(max(0.66667, min(1.7, ratio)))
        total = len(ratios)
        attempts = []
        for first in range(1, total):
            second = total - first
            if first > 3 or second > 3:
                continue
            attempts.append(_LayoutAttempt((first, second), (self._multi_height(ratios, 0, first), self._multi_height(ratios, first, total))))
        for first in range(1, total - 1):
            for second in range(1, total - first):
                third = total - first - second
                if first > 3 or second > (4 if average < 0.85 else 3) or third > 3:
                    continue
                attempts.append(_LayoutAttempt((first, second, third),
                                               (self._multi_height(ratios, 0, first), self._multi_height(ratios, first, first + second),
                                                self._multi_height(ratios, first + second, total))))
        for first in range(1, total - 2):
            for second in range(1, total - first):
                for third in range(1, total - first - second):
                    fourth = total - first - second - third
                    if first > 3 or second > 3 or third > 3 or fourth > 3:
                        continue
                    attempts.append(_LayoutAttempt((first, second, third, fourth),
                                                   (self._multi_height(ratios, 0, first), self._multi_height(ratios, first, first + second),
                                                    self._multi_height(ratios, first + second, first + second + third),
                                                    self._multi_height(ratios, first + second + third, total))))
        optimal = None
        optimal_difference = 0.0
        target = self._max_width // 3 * 4
        for attempt in attempts:
            height = sum(attempt.heights)
            minimum = min(attempt.heights)
            difference = abs(height - target)
            counts = attempt.lineCounts
            if len(counts) > 1 and (counts[0] > counts[1] or (len(counts) > 2 and counts[1] > counts[2]) or (len(counts) > 3 and counts[2] > counts[3])):
                difference *= 1.2
            if minimum < min_width:
                difference *= 1.5
            if optimal is None or difference < optimal_difference:
                optimal = attempt
                optimal_difference = difference
        if optimal is None:
            return None
        index = 0
        lines = len(optimal.lineCounts)
        for line in range(lines):
            items = optimal.lineCounts[line]
            line_height = optimal.heights[line]
            span_left = self._max_width
            fix = None
            max_x = max(max_x, items - 1)
            for item in range(items):
                width = int(ratios[index] * line_height)
                span_left -= width
                position = positions[index]
                flags = 0
                if line == 0:
                    flags |= TOP
                if line == lines - 1:
                    flags |= BOTTOM
                if item == 0:
                    flags |= LEFT
                    if is_out:
                        fix = position
                if item == items - 1:
                    flags |= RIGHT
                    if not is_out:
                        fix = position
                position.set(item, item, line, line, width, max(min_h, line_height / max_height), flags)
                index += 1
            fix.pw += span_left
            fix.spanSize += span_left
        return max_x

    def getMaxEditDate(self):
        result = 0
        for message in self.messages:
            if message is not None and message.messageOwner is not None:
                result = max(result, int(getattr(message.messageOwner, 'edit_date', 0) or 0))
        return result

    def findPrimaryMessageObject(self):
        if self.reversed:
            return self.findMessageWithFlags(MessageObject.POSITION_FLAG_BOTTOM | MessageObject.POSITION_FLAG_RIGHT)
        return self.findMessageWithFlags(MessageObject.POSITION_FLAG_TOP | MessageObject.POSITION_FLAG_LEFT)

    def findCaptionMessageObject(self):
        if not self.messages.isEmpty() and self.positions.isEmpty():
            self.calculate()
        result = None
        for message in self.messages:
            if message.caption:
                if result is not None:
                    return None
                result = message
        return result

    def findMessageWithFlags(self, flags):
        if not self.messages.isEmpty() and self.positions.isEmpty():
            self.calculate()
        for message in self.messages:
            position = self.positions.get(message)
            if position is not None and (position.flags & flags) == flags:
                return message
        return None


MessageObject.GroupedMessagePosition = GroupedMessagePosition
MessageObject.GroupedMessages = GroupedMessages


class _StaticOrInstance(object):
    def __init__(self, static_function, instance_function):
        self._static = static_function
        self._instance = instance_function

    def __get__(self, instance, owner):
        if instance is None:
            return self._static
        return self._instance.__get__(instance, owner)


_STATIC_FORMS = {
    'isOut': lambda message: bool(getattr(message.messageOwner if isinstance(message, MessageObject) else message, 'out', False)),
    'isUnread': lambda message: bool(getattr(message.messageOwner if isinstance(message, MessageObject) else message, 'unread', False)),
    'isContentUnread': lambda message: bool(getattr(message.messageOwner if isinstance(message, MessageObject) else message, 'media_unread', False)),
    'getFromChatId': lambda message: MessageObject._from_chat_id(message.messageOwner if isinstance(message, MessageObject) else message),
    'getDialogId': lambda message: MessageObject._dialog_id(message.messageOwner if isinstance(message, MessageObject) else message),
    'getMedia': lambda message: MessageObject._media(message),
    'getDocument': lambda message: MessageObject._document(message),
    'isPhoto': lambda message: MessageObject._is_photo(message.messageOwner if isinstance(message, MessageObject) else message),
    'isMediaEmpty': lambda message, allow_webpage=True: MessageObject._media_empty(message.messageOwner if isinstance(message, MessageObject) else message, allow_webpage),
    'getTopicId': MessageObject._topic_id,
    'isVideoSticker': lambda document: document is not None and getattr(document, 'mime_type', None) == 'video/webm',
    'isAnimatedEmoji': lambda document: MessageObject._animated_emoji(document),
    'isEphemeral': lambda message: MessageObject._ephemeral(message.messageOwner if isinstance(message, MessageObject) else message),
}
for _name, _static in _STATIC_FORMS.items():
    _instance = MessageObject.__dict__.get('_instance_' + _name) or MessageObject.__dict__[_name]
    setattr(MessageObject, _name, _StaticOrInstance(_static, _instance if not isinstance(_instance, staticmethod) else _instance.__func__))

MessageObject.__java_methods__ += (
    jvm.Method(MessageObject, 'getDialogId', MessageObject._instance_getDialogId, (), 'long'),
    jvm.Method(MessageObject, 'getDialogId', _STATIC_FORMS['getDialogId'], ('org.telegram.tgnet.TLRPC$Message',), 'long', True),
)


class FileLoaderNames(object):
    @staticmethod
    def document_name(document):
        if document is None:
            return ''
        file_name = getattr(document, 'file_name_fixed', None) or getattr(document, 'file_name', None)
        if file_name:
            return file_name
        for attribute in _attributes(document):
            if _is(attribute, 'TL_documentAttributeFilename'):
                return attribute.file_name or ''
        return ''

    @staticmethod
    def extension(document):
        name = FileLoaderNames.document_name(document)
        if '.' in name:
            return name.rsplit('.', 1)[1].lower()
        mime = getattr(document, 'mime_type', None) or ''
        import mimetypes
        guess = mimetypes.guess_extension(mime) or ''
        return guess.lstrip('.')

    @staticmethod
    def attach_name(document):
        if document is None:
            return ''
        if _is(document, 'Document'):
            extension = FileLoaderNames.extension(document)
            return '%d_%d%s' % (int(getattr(document, 'dc_id', 0) or 0), int(document.id), ('.' + extension) if extension else '')
        if _is(document, 'Photo'):
            return '%d_%d.jpg' % (int(getattr(document, 'dc_id', 0) or 0), int(document.id))
        location = getattr(document, 'location', None)
        if location is not None:
            return '%d_%d.jpg' % (int(getattr(location, 'volume_id', 0)), int(getattr(location, 'local_id', 0)))
        return ''


@java_class('org.telegram.messenger.MessagesController$PeerColor')
class PeerColor(JavaObject):
    def __init__(self, identifier, colors):
        self.id = int(identifier)
        self._colors = list(colors)

    def getColor(self, index, provider=None):
        return self._colors[index] if 0 <= index < len(self._colors) else self._colors[0]

    def getColor1(self):
        return self._colors[0]

    def getColor2(self):
        return self._colors[1] if len(self._colors) > 1 else self._colors[0]

    def getColor3(self):
        return self._colors[2] if len(self._colors) > 2 else self.getColor2()

    def getColorCount(self):
        return len(self._colors)


@java_interface('org.telegram.messenger.MessagesController$ErrorDelegate')
class ErrorDelegate(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def run(self, error):
        raise NotImplementedError


@java_class('org.telegram.messenger.MessagesController$PeerColors')
class PeerColors(JavaObject):
    def __init__(self, colors):
        self.colors = ArrayList(colors)
        self._by_id = {color.id: color for color in colors}

    def getColor(self, identifier):
        return self._by_id.get(int(identifier))


@java_class('org.telegram.messenger.MessagesController')
class MessagesController(_PerAccount, JavaObject):
    VIEWS_QUEUE_DELAY = 5000
    UPDATE_MASK_NAME = 1
    UPDATE_MASK_AVATAR = 2
    UPDATE_MASK_STATUS = 4
    UPDATE_MASK_CHAT_AVATAR = 8
    UPDATE_MASK_CHAT_NAME = 16
    UPDATE_MASK_CHAT_MEMBERS = 32
    UPDATE_MASK_USER_PRINT = 64
    UPDATE_MASK_USER_PHONE = 128
    UPDATE_MASK_READ_DIALOG_MESSAGE = 256
    UPDATE_MASK_SELECT_DIALOG = 512
    UPDATE_MASK_PHONE = 1024
    UPDATE_MASK_NEW_MESSAGE = 2048
    UPDATE_MASK_SEND_STATE = 4096
    UPDATE_MASK_CHAT = 8192
    UPDATE_MASK_REORDER = 131072
    UPDATE_MASK_EMOJI_STATUS = 262144
    UPDATE_MASK_ALL = 1 | 2 | 4 | 8 | 16 | 32 | 64 | 128 | 256 | 1024 | 2048 | 4096 | 8192
    DIALOGS_LOAD_TYPE_CACHE = 1
    DIALOGS_LOAD_TYPE_CHANNEL = 2
    DIALOGS_LOAD_TYPE_UNKNOWN = 3
    PeerColor = PeerColor
    ErrorDelegate = ErrorDelegate
    PeerColors = PeerColors
    DialogFilter = DialogFilter
    __java_instance_fields__ = {
        'dialogFilters': 'java.util.ArrayList',
        'dialogFiltersById': 'android.util.SparseArray',
        'dialogFiltersLoaded': 'boolean',
    }
    _instances = None
    _lock = threading.Lock()

    def __init__(self, account):
        self.currentAccount = int(account)
        self._users = {}
        self._chats = {}
        self._lock_local = threading.RLock()
        self._views_queue = {}
        self._views_flush_pending = False
        self._full_users = {}
        self._full_chats = {}
        self._dialog_cache = None
        self.peerColors = None
        self.profilePeerColors = None
        self.maxMessageLength = 4096
        self.maxCaptionLength = 1024
        self.maxEditTime = 172800
        self.maxGroupCount = 200
        self.maxMegagroupCount = 200000
        self.maxRecentStickersCount = 20
        self.maxFaveStickersCount = 5
        self.maxPinnedDialogsCount = 5
        self.premiumLocked = False
        self.suggestedFilters = ArrayList()
        self.channelsLimitDefault = 500
        self.webFileDatacenterId = 4
        self.secretWebpagePreview = 2
        self.ringtoneDurationMax = 5
        self.ringtoneSizeMax = 102400
        self.stargiftsBlocked = False
        from onegram.emulation.telegram_appconfig import AppGlobalConfig
        preferences = self.getMainSettings()
        self.starsUsdSellRate1000 = float32(preferences.getFloat('starsUsdSellRate1000', 2000))
        self.config = AppGlobalConfig()
        self.config.load(preferences)

    def addToViewsQueue(self, message_object):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        dialog = int(message_object.getDialogId())
        identifier = int(message_object.getId())
        with self._lock_local:
            pending = self._views_queue.setdefault(dialog, [])
            if identifier in pending:
                return
            pending.append(identifier)
            if self._views_flush_pending:
                return
            self._views_flush_pending = True
        AndroidUtilities.runOnUIThread(self._send_views_queue, self.VIEWS_QUEUE_DELAY)

    def _send_views_queue(self):
        from onegram.emulation.telegram_tgnet import ConnectionsManager
        with self._lock_local:
            queue, self._views_queue = self._views_queue, {}
            self._views_flush_pending = False
        for dialog, identifiers in queue.items():
            request = _containers()['TL_messages_getMessagesViews'](peer=self.getInputPeer(dialog), id=ArrayList(identifiers), increment=True)
            ConnectionsManager.getInstance(self.currentAccount).sendRequest(
                request, lambda response, error, dialog=dialog, identifiers=identifiers: self._views_loaded(dialog, identifiers, response, error))

    def _views_loaded(self, dialog, identifiers, response, error):
        if error is not None or response is None:
            return
        from onegram.emulation.android_util import LongSparseArray, SparseIntArray
        from onegram.emulation.telegram_messenger import NotificationCenter
        views = SparseIntArray()
        forwards = SparseIntArray()
        for identifier, item in zip(identifiers, response.views or ()):
            if item.flags & 1:
                views.put(identifier, int(item.views))
            if item.flags & 2:
                forwards.put(identifier, int(item.forwards))
        channel_views = LongSparseArray()
        channel_forwards = LongSparseArray()
        if views.size() != 0:
            channel_views.put(dialog, views)
        if forwards.size() != 0:
            channel_forwards.put(dialog, forwards)
        NotificationCenter.getInstance(self.currentAccount).postNotificationName(
            NotificationCenter.didUpdateMessagesViews, channel_views, channel_forwards, LongSparseArray(), False)

    def getUser(self, uid):
        if uid is None:
            return None
        uid = int(uid)
        with self._lock_local:
            cached = self._users.get(uid)
        if cached is not None:
            return cached
        if uid == 0:
            return None
        user = telegram_bridge.user_from_native(telegram_core.user(uid), _client(self.currentAccount))
        if user is None:
            user = telegram_bridge.cached_user(uid)
        if user is not None:
            with self._lock_local:
                self._users.setdefault(uid, user)
        return user

    def getChat(self, chat_id):
        if chat_id is None:
            return None
        chat_id = abs(int(chat_id))
        with self._lock_local:
            cached = self._chats.get(chat_id)
        if cached is not None:
            return cached
        if chat_id == 0:
            return None
        native = telegram_core.conversation(telegram_core.peer_id_for_dialog(-chat_id))
        chat = telegram_bridge.chat_from_native(native) if native is not None else telegram_bridge.cached_chat(chat_id)
        if chat is not None:
            with self._lock_local:
                self._chats.setdefault(chat_id, chat)
        return chat

    def getUserOrChat(self, dialog_id):
        dialog_id = int(dialog_id)
        return self.getUser(dialog_id) if dialog_id > 0 else self.getChat(-dialog_id)

    def getUserOrChat_string(self, username):
        return self.getUserOrChatByUsername(username)

    def openByUserName(self, username, fragment, kind, progress=None):
        from onegram.emulation.telegram_native_fragment import open_profile_screen
        if not username or fragment is None:
            return
        name = str(username).lstrip('@')
        known = self.getUserOrChatByUsername(name)
        if known is not None and int(kind) == 0:
            open_profile_screen(int(known.id) if _is(known, 'User') else -int(known.id))
            return
        telegram_core.open_url('https://t.me/' + name)

    def getUserOrChatByUsername(self, username):
        if not username:
            return None
        username = str(username).lstrip('@').lower()
        with self._lock_local:
            for user in self._users.values():
                if (user.username or '').lower() == username:
                    return user
            for chat in self._chats.values():
                if (getattr(chat, 'username', None) or '').lower() == username:
                    return chat
        return None

    def getUserNameResolver(self):
        from onegram.emulation.telegram_usernames import UserNameResolver
        with self._lock_local:
            resolver = self.__dict__.get('_username_resolver')
            if resolver is None:
                resolver = self._username_resolver = UserNameResolver(self.currentAccount)
            return resolver

    def getEncryptedChat(self, chat_id):
        chat_id = int(chat_id) & 0xffffffff
        if chat_id == 0:
            return None
        return telegram_bridge.encrypted_chat_from_native(telegram_core.encrypted_conversation(chat_id), _client(self.currentAccount))

    def getEncryptedChatDB(self, chat_id, *arguments):
        return self.getEncryptedChat(chat_id)

    def putUser(self, user, from_cache=False, *arguments):
        if user is None or not getattr(user, 'id', 0):
            return False
        with self._lock_local:
            self._users[int(user.id)] = user
        telegram_bridge.remember_user(user)
        return True

    def putUsers(self, users, from_cache=False):
        for user in users or ():
            self.putUser(user, from_cache)

    def putChat(self, chat, from_cache=False):
        if chat is None or not getattr(chat, 'id', 0):
            return
        with self._lock_local:
            self._chats[int(chat.id)] = chat
        telegram_bridge.remember_chat(chat)

    def putChats(self, chats, from_cache=False):
        for chat in chats or ():
            self.putChat(chat, from_cache)

    def getUsers(self):
        with self._lock_local:
            return HashMap(dict(self._users))

    def getChats(self):
        with self._lock_local:
            return HashMap(dict(self._chats))

    def getPeer(self, dialog_id):
        return telegram_bridge.peer_for_dialog(dialog_id)

    def getInputPeer(self, value):
        containers = _containers()
        if not isinstance(value, int):
            value = DialogObject.getPeerDialogId(value)
        dialog_id = int(value)
        if dialog_id == _client(self.currentAccount):
            return containers['TL_inputPeerSelf']()
        if dialog_id > 0:
            user = self.getUser(dialog_id)
            return containers['TL_inputPeerUser'](user_id=dialog_id, access_hash=getattr(user, 'access_hash', 0) if user is not None else 0)
        chat = self.getChat(-dialog_id)
        if ChatObject.isChannel(chat):
            return containers['TL_inputPeerChannel'](channel_id=-dialog_id, access_hash=getattr(chat, 'access_hash', 0))
        return containers['TL_inputPeerChat'](chat_id=-dialog_id)

    def getInputUser(self, value):
        containers = _containers()
        user = value if not isinstance(value, int) else self.getUser(value)
        if user is None:
            return containers['TL_inputUserEmpty']()
        if user.id == _client(self.currentAccount):
            return containers['TL_inputUserSelf']()
        return containers['TL_inputUser'](user_id=user.id, access_hash=getattr(user, 'access_hash', 0))

    def getInputChannel(self, value):
        containers = _containers()
        chat = value if not isinstance(value, int) else self.getChat(value)
        if chat is None or not ChatObject.isChannel(chat):
            return containers['TL_inputChannelEmpty']()
        return containers['TL_inputChannel'](channel_id=chat.id, access_hash=getattr(chat, 'access_hash', 0))

    def isSupportUser(self, user):
        return user is not None and (bool(getattr(user, 'support', False)) or user.id in (777000, 333000, 4240000, 4244000, 4245000, 4246000, 410000, 420000, 431000, 431415000, 434000, 4243000, 439000, 449000, 450000, 452000, 454000, 4254000, 455000, 460000, 470000, 479000, 796000, 482000, 490000, 496000, 497000, 498000, 4298000))

    def isChatNoForwards(self, value):
        chat = value if not isinstance(value, int) else self.getChat(value)
        return chat is not None and bool(getattr(chat, 'noforwards', False))

    def isDialogMuted(self, dialog_id, *arguments):
        from onegram.emulation.telegram_media import NotificationsController
        return NotificationsController.getInstance(self.currentAccount).isDialogMuted(dialog_id)

    @signature(returns='boolean')
    def premiumFeaturesBlocked(self):
        from onegram.emulation.telegram_messenger import UserConfig
        return self.premiumLocked and not UserConfig.getInstance(self.currentAccount).isPremium()

    @staticmethod
    @signature(returns='android.content.SharedPreferences')
    def getGlobalMainSettings():
        return telegram_core.application_context().getSharedPreferences('mainconfig', 0)

    def getMainSettings(self):
        from onegram.emulation import telegram_core as core
        name = 'mainconfig' if self.currentAccount == 0 else 'mainconfig%d' % self.currentAccount
        return core.application_context().getSharedPreferences(name, 0)

    def isStoryQualityFullOnAccount(self):
        from onegram.emulation.telegram_messenger import UserConfig
        return UserConfig.getInstance(self.currentAccount).isPremium() and self.getMainSettings().getBoolean('storyQualityFull', True)

    @staticmethod
    def isStoryQualityFull():
        from onegram.emulation.telegram_messenger import UserConfig
        return MessagesController.getInstance(UserConfig.selectedAccount).isStoryQualityFullOnAccount()

    def getNotificationsSettings(self):
        from onegram.emulation import telegram_core as core
        name = 'Notifications' if self.currentAccount == 0 else 'Notifications%d' % self.currentAccount
        return core.application_context().getSharedPreferences(name, 0)

    def _folders(self):
        from onegram.emulation import telegram_folders
        folders = telegram_folders.store(self)
        folders.ensure()
        return folders

    @property
    def dialogFilters(self):
        return self._folders().filters

    @dialogFilters.setter
    def dialogFilters(self, filters):
        self._folders().replace(filters)

    @property
    def dialogFiltersById(self):
        return self._folders().by_id

    @property
    def dialogFiltersLoaded(self):
        return self._folders().loaded

    @signature(returns='java.util.ArrayList')
    def getDialogFilters(self):
        return self.dialogFilters

    _DIALOG_CACHE_SECONDS = 1.0

    def _dialogs(self):
        import time
        from onegram.emulation import telegram_bridge, telegram_core
        now = time.monotonic()
        with self._lock_local:
            cache = self._dialog_cache
            if cache is not None and now - cache[0] < MessagesController._DIALOG_CACHE_SECONDS:
                return cache[1]
        dialogs = ArrayList()
        mapping = HashMap()
        folders = {}
        for native in telegram_core.conversations(-1, 0):
            dialog = telegram_bridge.dialog_from_native(native)
            dialogs.add(dialog)
            mapping.put(dialog.id, dialog)
            folders.setdefault(dialog.folder_id, ArrayList()).add(dialog)
        state = {'all': dialogs, 'dict': mapping, 'folders': folders}
        with self._lock_local:
            self._dialog_cache = (now, state)
        return state

    def invalidate_dialogs(self):
        with self._lock_local:
            self._dialog_cache = None

    @property
    def allDialogs(self):
        return self._dialogs()['all']

    @property
    def dialogs_dict(self):
        return self._dialogs()['dict']

    def _filtered(self, predicate):
        return ArrayList([dialog for dialog in self.allDialogs if predicate(dialog)])

    @property
    def dialogsServerOnly(self):
        return self._filtered(lambda dialog: not MessagesController._encrypted(dialog))

    @property
    def dialogsUsersOnly(self):
        return self._filtered(lambda dialog: _is(dialog.peer, 'TL_peerUser') and not MessagesController._encrypted(dialog))

    @property
    def dialogsGroupsOnly(self):
        return self._filtered(lambda dialog: _is(dialog.peer, 'TL_peerChat') or (_is(dialog.peer, 'TL_peerChannel') and ChatObject.isMegagroup(self.getChat(-int(dialog.id)))))

    @property
    def dialogsChannelsOnly(self):
        return self._filtered(lambda dialog: _is(dialog.peer, 'TL_peerChannel') and not ChatObject.isMegagroup(self.getChat(-int(dialog.id))))

    @property
    def dialogsForward(self):
        return self._filtered(lambda dialog: not MessagesController._encrypted(dialog))

    @staticmethod
    def _encrypted(dialog):
        return int(dialog.id) & 0x4000000000000000 != 0 and int(dialog.id) > 0

    def getAllDialogs(self):
        return self.allDialogs

    def getDialogs(self, folder_id):
        return self._dialogs()['folders'].get(int(folder_id), ArrayList())

    def getDialog(self, dialog_id):
        return self.dialogs_dict.get(int(dialog_id))

    def isDialogsEndReached(self, folder_id):
        return True

    def _request(self, request, callback=None):
        from onegram.emulation.telegram_tgnet import ConnectionsManager
        return ConnectionsManager.getInstance(self.currentAccount).sendRequest(request, callback)

    def deleteMessages(self, ids, random_ids, encrypted, dialog_id, *arguments):
        containers = _containers()
        dialog_id = int(dialog_id)
        revoke = True
        for argument in arguments:
            if isinstance(argument, bool):
                revoke = argument
                break
        identifiers = [int(value) for value in ids or ()]
        if not identifiers:
            return
        if dialog_id < 0 and ChatObject.isChannel(self.getChat(-dialog_id)):
            request = containers['TL_channels_deleteMessages'](channel=self.getInputChannel(-dialog_id))
        else:
            request = containers['TL_messages_deleteMessages'](revoke=revoke)
        request.id = tl.Vector(identifiers)
        self._request(request)

    def unpinAllMessages(self, chat, user, *arguments):
        containers = _containers()
        dialog_id = -chat.id if chat is not None else user.id
        request = containers['TL_messages_unpinAllMessages'](peer=self.getInputPeer(dialog_id))
        self._request(request)

    def pinMessage(self, chat, user, message_id, unpin, one_side, notify):
        containers = _containers()
        dialog_id = -chat.id if chat is not None else user.id
        request = containers['TL_messages_updatePinnedMessage'](peer=self.getInputPeer(dialog_id), id=int(message_id), unpin=bool(unpin), silent=not notify, pm_oneside=bool(one_side))
        self._request(request)

    def markDialogAsRead(self, dialog_id, max_id, *arguments):
        containers = _containers()
        dialog_id = int(dialog_id)
        if dialog_id < 0 and ChatObject.isChannel(self.getChat(-dialog_id)):
            request = containers['TL_channels_readHistory'](channel=self.getInputChannel(-dialog_id), max_id=int(max_id))
        else:
            request = containers['TL_messages_readHistory'](peer=self.getInputPeer(dialog_id), max_id=int(max_id))
        self._request(request)

    def loadFullUser(self, user, class_guid=0, force=False):
        containers = _containers()
        request = containers['TL_users_getFullUser'](id=self.getInputUser(user))

        def complete(response, error):
            if response is not None:
                self.putUsers(getattr(response, 'users', None))
                self.putUserFull(response.full_user)
                from onegram.emulation.telegram_messenger import NotificationCenter
                NotificationCenter.getInstance(self.currentAccount).postNotificationName(NotificationCenter.userInfoDidLoad, user.id, response.full_user)
        self._request(request, complete)

    def _moderate(self, chat_id, request, fragment=None, on_success=None, on_error=None):
        from onegram.emulation.android_view import _call_listener
        from onegram.emulation.telegram_messenger import AndroidUtilities

        def succeed():
            self.loadFullChat(chat_id, 0, True)
            if on_success is not None:
                _call_listener(on_success, 'run')

        def fail(error):
            if on_error is None or _call_listener(on_error, 'run', error):
                from onegram.emulation.telegram_components import BulletinFactory
                BulletinFactory.of(fragment).createErrorBulletin(error.text).show()

        def complete(response, error):
            if error is not None:
                AndroidUtilities.runOnUIThread(lambda: fail(error))
                return
            if _is(response, 'Updates'):
                self.processUpdates(response, False)
            AndroidUtilities.runOnUIThread(succeed, 1000)
        return self._request(request, complete)

    def setParticipantBannedRole(self, chat_id, user, chat, rights, is_channel, fragment, when_done=None):
        if (user is None and chat is None) or rights is None:
            return
        participant = user.id if user is not None else -chat.id
        request = _containers()['TL_channels_editBanned'](channel=self.getInputChannel(int(chat_id)), participant=self.getInputPeer(participant), banned_rights=rights)
        self._moderate(chat_id, request, fragment, when_done)

    def setUserAdminRole(self, chat_id, user, rights, rank, is_channel, fragment, adding_new, force_admin, bot_hash, on_success, on_error=None):
        if user is None or rights is None:
            return
        containers = _containers()
        if ChatObject.isChannel(self.getChat(chat_id)):
            request = containers['TL_channels_editAdmin'](channel=self.getInputChannel(int(chat_id)), user_id=self.getInputUser(user), admin_rights=rights, rank=rank)
        else:
            is_admin = any(getattr(rights, name) for name in ('change_info', 'delete_messages', 'ban_users', 'invite_users', 'pin_messages', 'add_admins', 'manage_call', 'manage_topics', 'other'))
            request = containers['TL_messages_editChatAdmin'](chat_id=int(chat_id), user_id=self.getInputUser(user), is_admin=is_admin)
        self._moderate(chat_id, request, fragment, on_success, on_error)

    def deleteParticipantFromChat(self, chat_id, participant, *arguments):
        if participant is None:
            return
        containers = _containers()
        revoke = len(arguments) > 1 and bool(arguments[-1])
        if _is(participant, 'TL_inputPeerSelf'):
            identifier = _client(self.currentAccount)
        else:
            identifier = participant.id if _is(participant, 'User') else DialogObject.getPeerDialogId(participant)
        if not ChatObject.isChannel(self.getChat(chat_id)):
            request = containers['TL_messages_deleteChatUser'](chat_id=int(chat_id), user_id=self.getInputUser(int(identifier)), revoke_history=revoke)
        elif identifier == _client(self.currentAccount):
            request = containers['TL_channels_leaveChannel'](channel=self.getInputChannel(int(chat_id)))
        else:
            rights = containers['TL_chatBannedRights'](view_messages=True, send_messages=True, send_media=True, send_stickers=True, send_gifs=True, send_games=True, send_inline=True, embed_links=True, pin_messages=True, send_polls=True, invite_users=True, change_info=True)
            request = containers['TL_channels_editBanned'](channel=self.getInputChannel(int(chat_id)), participant=self.getInputPeer(int(identifier)), banned_rights=rights)
        self._moderate(chat_id, request)

    def loadFullChat(self, chat_id, class_guid=0, force=False):
        containers = _containers()
        chat = self.getChat(chat_id)
        if ChatObject.isChannel(chat):
            request = containers['TL_channels_getFullChannel'](channel=self.getInputChannel(chat))
        else:
            request = containers['TL_messages_getFullChat'](chat_id=abs(int(chat_id)))

        def complete(response, error):
            if response is not None:
                self.putUsers(getattr(response, 'users', None))
                self.putChats(getattr(response, 'chats', None))
                self.putChatFull(response.full_chat)
                from onegram.emulation.telegram_messenger import NotificationCenter
                NotificationCenter.getInstance(self.currentAccount).postNotificationName(NotificationCenter.chatInfoDidLoad, response.full_chat, class_guid, False, False)
        self._request(request, complete)

    def sendTyping(self, dialog_id, thread, action, class_guid=0):
        containers = _containers()
        actions = {0: 'TL_sendMessageTypingAction', 1: 'TL_sendMessageRecordAudioAction', 2: 'TL_sendMessageCancelAction', 3: 'TL_sendMessageUploadDocumentAction', 4: 'TL_sendMessageUploadPhotoAction', 5: 'TL_sendMessageUploadVideoAction', 6: 'TL_sendMessageGamePlayAction', 7: 'TL_sendMessageRecordRoundAction', 8: 'TL_sendMessageUploadRoundAction', 9: 'TL_sendMessageUploadAudioAction', 10: 'TL_sendMessageChooseStickerAction'}
        request = containers['TL_messages_setTyping'](peer=self.getInputPeer(dialog_id), action=containers[actions.get(int(action), 'TL_sendMessageTypingAction')]())
        if thread:
            request.top_msg_id = int(thread)
        self._request(request)
        return True

    def getUserFull(self, uid):
        with self._lock_local:
            return self._full_users.get(int(uid))

    def getChatFull(self, chat_id):
        with self._lock_local:
            return self._full_chats.get(abs(int(chat_id)))

    def putUserFull(self, full):
        if full is not None:
            with self._lock_local:
                self._full_users[int(getattr(full, 'id', 0))] = full

    def putChatFull(self, full):
        if full is not None:
            with self._lock_local:
                self._full_chats[int(getattr(full, 'id', 0))] = full

    def isPremiumUser(self, user):
        return UserObject.isPremium(user)

    def getPeerColors(self):
        return self.peerColors

    def processUpdates(self, updates, from_queue=False):
        telegram_core.apply_updates(updates.toByteArray())

    def processUpdateArray(self, updates, users, chats, from_get_difference, date):
        self.putUsers(users)
        self.putChats(chats)
        return True


@java_class('org.telegram.messenger.MessagesStorage')
class MessagesStorage(_PerAccount, JavaObject):
    _instances = None
    _lock = threading.Lock()

    @java_class('org.telegram.messenger.MessagesStorage$TopicKey')
    class TopicKey(JavaObject):
        __java_instance_fields__ = {'dialogId': 'long', 'topicId': 'long'}

        def __init__(self):
            self.dialogId = 0
            self.topicId = 0

        @staticmethod
        def of(dialog_id, topic_id):
            key = MessagesStorage.TopicKey()
            key.dialogId = int(dialog_id)
            key.topicId = int(topic_id)
            return key

        def equals(self, other):
            return (isinstance(other, MessagesStorage.TopicKey)
                    and (self.dialogId, self.topicId) == (other.dialogId, other.topicId))

        def hashCode(self):
            result = 1
            for value in (self.dialogId, self.topicId):
                result = 31 * result + ((value ^ (value >> 32)) & 0xffffffff)
            return ((result + 0x80000000) & 0xffffffff) - 0x80000000

        def __eq__(self, other):
            return self.equals(other)

        def __hash__(self):
            return self.hashCode()

    def __init__(self, account):
        from onegram.emulation.telegram_messenger import DispatchQueue
        self.currentAccount = int(account)
        self._queue = DispatchQueue('storageQueue')

    def getStorageQueue(self):
        return self._queue

    def saveDialogFilter(self, dialog_filter, at_begin, peers):
        MessagesController.getInstance(self.currentAccount)._folders().add(dialog_filter, at_begin)

    def getUser(self, uid):
        return MessagesController.getInstance(self.currentAccount).getUser(uid)

    def getUserSync(self, uid):
        return self.getUser(uid)

    def getChat(self, chat_id):
        return MessagesController.getInstance(self.currentAccount).getChat(chat_id)

    def getChatSync(self, chat_id):
        return self.getChat(chat_id)

    def getUsersInternal(self, uids, result):
        for uid in uids:
            user = self.getUser(uid)
            if user is not None:
                result.add(user)

    def getChatsInternal(self, chat_ids, result):
        for chat_id in chat_ids:
            chat = self.getChat(chat_id)
            if chat is not None:
                result.add(chat)

    def getMessage(self, dialog_id, message_id):
        native = telegram_core.message(message_id, telegram_core.peer_id_for_dialog(dialog_id))
        message = telegram_bridge.message_from_native(native, dialog_id) if native is not None else None
        return message

    def updatePinnedMessages(self, dialog_id, ids, pin, *arguments):
        from onegram.emulation.telegram_messenger import NotificationCenter
        NotificationCenter.getInstance(self.currentAccount).postNotificationName(NotificationCenter.didLoadPinnedMessages, int(dialog_id), ids, bool(pin), None, None, 0, 0, False)

    def getDatabase(self):
        return None

    def getDialogFolderId(self, dialog_id):
        return 0


@java_class('org.telegram.messenger.ContactsController')
class ContactsController(_PerAccount, JavaObject):
    _instances = None
    _lock = threading.Lock()

    def __init__(self, account):
        self.currentAccount = int(account)
        self.contactsLoaded = True
        self.contactsBookLoaded = True

    @staticmethod
    def formatName(first, last, max_length=0, *arguments):
        first = (first or '').strip()
        last = (last or '').strip()
        from onegram.emulation.telegram_messenger import LocaleController
        if LocaleController.nameDisplayOrder == 1:
            text = (first + ' ' + last).strip() if last else first
        else:
            text = (last + ' ' + first).strip() if first else last
        if max_length and len(text) > max_length:
            return text[:max_length]
        return text

    def _contacts(self):
        containers = _containers()
        result = []
        for native in telegram_core.contacts():
            user = telegram_bridge.user_from_native(native, _client(self.currentAccount))
            if user is not None:
                MessagesController.getInstance(self.currentAccount).putUser(user)
                result.append(containers['TL_contact'](user_id=user.id, mutual=bool(getattr(user, 'mutual_contact', False))))
        return result

    def __getattr__(self, name):
        if name == 'contacts':
            return ArrayList(self._contacts())
        if name == 'contactsDict':
            return HashMap({contact.user_id: contact for contact in self._contacts()})
        from onegram import jvm
        return jvm.java_getattr(self, name)

    def isContact(self, uid):
        user = MessagesController.getInstance(self.currentAccount).getUser(uid)
        return UserObject.isContact(user)

    def isLoadingContacts(self):
        return False

    def loadContacts(self, from_cache, hash_value):
        from onegram.emulation.telegram_messenger import NotificationCenter
        NotificationCenter.getInstance(self.currentAccount).postNotificationName(NotificationCenter.contactsDidLoad)
