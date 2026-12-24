import base64
import threading

from onegram import scope, sink, tl
from onegram.jcollections import ArrayList
from onegram.jvm import JavaObject, java_class

FLAG_CONTACTS = 1
FLAG_NON_CONTACTS = 2
FLAG_GROUPS = 4
FLAG_CHANNELS = 8
FLAG_BOTS = 16
FLAG_EXCLUDE_MUTED = 32
FLAG_EXCLUDE_READ = 64
FLAG_EXCLUDE_ARCHIVED = 128
FLAG_CHATLIST = 512
FLAG_CHATLIST_ADMIN = 1024
FLAG_ALL_CHATS = FLAG_CONTACTS | FLAG_NON_CONTACTS | FLAG_GROUPS | FLAG_CHANNELS | FLAG_BOTS

_RULES = (('contacts', FLAG_CONTACTS), ('non_contacts', FLAG_NON_CONTACTS), ('groups', FLAG_GROUPS),
          ('broadcasts', FLAG_CHANNELS), ('bots', FLAG_BOTS), ('exclude_muted', FLAG_EXCLUDE_MUTED),
          ('exclude_read', FLAG_EXCLUDE_READ), ('exclude_archived', FLAG_EXCLUDE_ARCHIVED))
_CACHE_KEY = 'onegram_dialog_filters'

_lock = threading.RLock()
_stores = {}


def _dialog_id(peer, client_id):
    if getattr(peer, 'user_id', 0):
        return int(peer.user_id)
    if getattr(peer, 'chat_id', 0):
        return -int(peer.chat_id)
    if getattr(peer, 'channel_id', 0):
        return -int(peer.channel_id)
    return client_id if type(peer).__name__ == 'TL_inputPeerSelf' else 0


@java_class('org.telegram.messenger.MessagesController$DialogFilter')
class DialogFilter(JavaObject):
    __java_instance_fields__ = {'dialogs': 'java.util.ArrayList', 'unreadCount': 'int'}

    def __init__(self):
        from onegram.emulation.android_util import LongSparseIntArray
        self.id = 0
        self.name = ''
        self.entities = ArrayList()
        self.title_noanimate = False
        self.emoticon = None
        self.color = -1
        self.order = 0
        self.flags = 0
        self.alwaysShow = ArrayList()
        self.neverShow = ArrayList()
        self.pinnedDialogs = LongSparseIntArray()
        self.invites = None
        self.locked = False
        self._account = 0

    @classmethod
    def _from_tl(cls, value, account, order):
        from onegram.emulation.telegram_messenger import UserConfig
        result = cls()
        result._account = account
        result.order = order
        name = type(value).__name__
        if name == 'TL_dialogFilterDefault':
            result.name = 'ALL_CHATS'
            result.flags = FLAG_ALL_CHATS
            return result
        client_id = UserConfig.getInstance(account).getClientUserId()
        result.id = int(value.id)
        result.name = value.title.text or ''
        result.entities = ArrayList(value.title.entities or ())
        result.title_noanimate = bool(value.title_noanimate)
        result.emoticon = value.emoticon or None
        result.color = int(value.color) if int(value.flags) & (1 << 27) else -1
        for index, peer in enumerate(value.pinned_peers or ()):
            dialog_id = _dialog_id(peer, client_id)
            if dialog_id:
                result.pinnedDialogs.put(dialog_id, index)
                result.alwaysShow.add(dialog_id)
        for peer in value.include_peers or ():
            dialog_id = _dialog_id(peer, client_id)
            if dialog_id and dialog_id not in result.alwaysShow:
                result.alwaysShow.add(dialog_id)
        if name.startswith('TL_dialogFilterChatlist'):
            result.flags = FLAG_CHATLIST | (FLAG_CHATLIST_ADMIN if value.has_my_invites else 0)
            return result
        for peer in value.exclude_peers or ():
            dialog_id = _dialog_id(peer, client_id)
            if dialog_id:
                result.neverShow.add(dialog_id)
        for field, flag in _RULES:
            if getattr(value, field, False):
                result.flags |= flag
        return result

    def isDefault(self):
        return self.id == 0

    def isChatlist(self):
        return self.flags & FLAG_CHATLIST != 0

    def isMyChatlist(self):
        return self.isChatlist() and self.flags & FLAG_CHATLIST_ADMIN != 0

    @property
    def dialogs(self):
        controller = self._controller()
        return ArrayList([dialog for dialog in controller.getAllDialogs() if self._includes(controller, int(dialog.id), dialog)])

    @property
    def unreadCount(self):
        return sum(1 for dialog in self.dialogs if dialog.unread_count or dialog.unread_mark)

    def includesDialog(self, account_instance, dialog_id, dialog=None):
        controller = account_instance.getMessagesController()
        dialog_id = int(dialog_id)
        return self._includes(controller, dialog_id, dialog if dialog is not None else controller.getDialog(dialog_id))

    def _controller(self):
        from onegram.emulation.telegram_messages import MessagesController
        return MessagesController.getInstance(self._account)

    def _includes(self, controller, dialog_id, dialog):
        if dialog_id in self.neverShow:
            return False
        if dialog_id in self.alwaysShow:
            return True
        if self.isChatlist():
            return False
        if self.isDefault():
            return dialog is None or dialog.folder_id == 0
        if dialog is not None:
            if self.flags & FLAG_EXCLUDE_ARCHIVED and dialog.folder_id == 1:
                return False
            mentioned = bool(dialog.unread_mentions_count)
            if self.flags & FLAG_EXCLUDE_READ and not (dialog.unread_count or dialog.unread_mark or mentioned):
                return False
            if self.flags & FLAG_EXCLUDE_MUTED and not mentioned and controller.isDialogMuted(dialog_id):
                return False
        return self.flags & self._category(controller, dialog_id) != 0

    @staticmethod
    def _category(controller, dialog_id):
        from onegram.emulation.telegram_messages import ChatObject, UserObject
        if dialog_id > 0:
            user = controller.getUser(dialog_id)
            if user is None:
                return 0
            if user.bot:
                return FLAG_BOTS
            return FLAG_CONTACTS if UserObject.isContact(user) or UserObject.isUserSelf(user) else FLAG_NON_CONTACTS
        chat = controller.getChat(-dialog_id)
        if chat is None:
            return 0
        return FLAG_CHANNELS if ChatObject.isChannel(chat) and not ChatObject.isMegagroup(chat) else FLAG_GROUPS


class FolderStore(object):
    def __init__(self, controller):
        from onegram.emulation.android_util import SparseArray
        self.filters = ArrayList()
        self.by_id = SparseArray()
        self.loaded = False
        self._controller = controller
        self._data = None
        self._requested = False

    def ensure(self):
        with _lock:
            if self._requested:
                return
            self._requested = True
        self._restore()
        self.reload()

    def _restore(self):
        stored = self._controller.getMainSettings().getString(_CACHE_KEY, None)
        if not stored:
            return
        try:
            data = base64.b64decode(stored)
            response = tl.deserialize(data)
        except Exception:
            sink.report_exception('Stored dialog filters')
            return
        self._replace(response, data)

    def reload(self):
        request = tl.containers()['TLRPC']['TL_messages_getDialogFilters']()

        def complete(response, error):
            if response is not None:
                self.apply(response)
            else:
                with _lock:
                    self._requested = False
        with scope.plugin(None):
            self._controller._request(request, complete)

    def apply(self, response):
        from onegram.emulation.telegram_messenger import NotificationCenter
        data = response.toByteArray()
        with _lock:
            if self.loaded and data == self._data:
                return
        self._controller.getMainSettings().edit().putString(_CACHE_KEY, base64.b64encode(data).decode('ascii')).apply()
        self._replace(response, data)
        NotificationCenter.getInstance(self._controller.currentAccount).postNotificationName(NotificationCenter.dialogFiltersUpdated)

    def _replace(self, response, data):
        account = self._controller.currentAccount
        filters = [DialogFilter._from_tl(value, account, order) for order, value in enumerate(response.filters or ())]
        if not any(item.isDefault() for item in filters):
            default = DialogFilter()
            default._account = account
            default.name = 'ALL_CHATS'
            default.flags = FLAG_ALL_CHATS
            filters.insert(0, default)
        with _lock:
            self._data = data
            self.replace(filters)
            self.loaded = True

    def replace(self, filters):
        filters = list(filters)
        with _lock:
            self.filters.clear()
            self.by_id.clear()
            for item in filters:
                self.filters.add(item)
                self.by_id.put(item.id, item)

    def add(self, item, at_begin):
        with _lock:
            if self.by_id.get(item.id) is not None:
                return
            if at_begin:
                self.filters.add(0, item)
            else:
                self.filters.add(item)
            self.by_id.put(item.id, item)
            item._account = self._controller.currentAccount


def _updated(account, container, items):
    with _lock:
        store = _stores.get(account)
    if store is not None:
        store.reload()


def _responded(account, request, response):
    with _lock:
        store = _stores.get(account)
    if store is None:
        return
    if type(request).__name__ == 'TL_messages_getDialogFilters':
        store.apply(response)
    else:
        store.reload()


def store(controller):
    from onegram import plugins
    with _lock:
        existing = _stores.get(controller.currentAccount)
        if existing is not None:
            return existing
        first = not _stores
        created = _stores[controller.currentAccount] = FolderStore(controller)
    if first:
        plugins.manager().hooks.set_observer(
            'dialog_filters', _updated, ('TL_updateDialogFilters',), (),
            ('TL_messages_getDialogFilters', 'TL_messages_updateDialogFilter', 'TL_messages_updateDialogFiltersOrder'), _responded)
    return created
