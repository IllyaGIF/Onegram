from onegram import ui_bridge
from onegram.emulation.telegram_ui import BaseFragment
from onegram.jvm import java_class


@java_class('org.telegram.ui.ChatRightsEditActivity')
class ChatRightsEditActivity(BaseFragment):
    TYPE_ADMIN = 0
    TYPE_BANNED = 1
    TYPE_ADD_BOT = 2

    def __init__(self, user_id, channel_id, admin_rights, banned_default, banned_rights, rank, kind, can_edit, adding, bot_hash=None, *arguments):
        BaseFragment.__init__(self)
        self.userId = int(user_id)
        self.chatId = int(channel_id)
        self.adminRights = admin_rights
        self.defaultBannedRights = banned_default
        self.bannedRights = banned_rights
        self.currentRank = rank
        self.currentType = int(kind)
        self.canEdit = bool(can_edit)
        self.isAddingNew = bool(adding)
        self.botHash = bot_hash

    def _native_screen(self):
        from onegram.emulation import telegram_core
        peer_id = telegram_core.peer_id_for_dialog(-self.chatId)
        banned = self.currentType == ChatRightsEditActivity.TYPE_BANNED
        return lambda: ui_bridge.port().open_member_rights(peer_id, self.userId, banned)
