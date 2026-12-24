import math

from onegram import ui_bridge
from onegram.emulation.android_view import MeasureSpec, ViewGroup
from onegram.jvm import JavaObject, java_class, java_interface, signature, variants


@java_class('org.telegram.ui.Cells.BaseCell')
class BaseCell(ViewGroup):
    __java_instance_fields__ = {'invalidateCallback': 'java.lang.Runnable'}

    def __init__(self, context):
        ViewGroup.__init__(self, context)
        self.setWillNotDraw(False)
        self.setFocusable(True)
        self.setHapticFeedbackEnabled(True)
        self.invalidateCallback = None
        self._long_press_pending = False

    @staticmethod
    def _bounds(drawable, x, y, w, h):
        if drawable is not None:
            drawable.setBounds(int(x), int(y), int(x) + int(w), int(y) + int(h))

    @staticmethod
    @signature('android.graphics.drawable.Drawable', 'int', 'int')
    def _set_drawable_bounds_int(drawable, x, y):
        if drawable is not None:
            BaseCell._bounds(drawable, x, y, drawable.getIntrinsicWidth(), drawable.getIntrinsicHeight())

    @staticmethod
    @signature('android.graphics.drawable.Drawable', 'float', 'float')
    def _set_drawable_bounds_float(drawable, x, y):
        if drawable is not None:
            BaseCell._bounds(drawable, x, y, drawable.getIntrinsicWidth(), drawable.getIntrinsicHeight())

    @staticmethod
    @signature('android.graphics.drawable.Drawable', 'float', 'float', 'float', returns='float')
    def _set_drawable_bounds_scaled(drawable, x, y, h):
        if drawable is None:
            return 0.0
        intrinsic_height = drawable.getIntrinsicHeight()
        w = drawable.getIntrinsicWidth() * h / intrinsic_height if intrinsic_height else 0.0
        drawable.setBounds(int(x), int(y), int(x + w), int(y + h))
        return w

    @staticmethod
    @signature('android.graphics.drawable.Drawable', 'int', 'int', 'int', 'int')
    def _set_drawable_bounds_rect_int(drawable, x, y, w, h):
        BaseCell._bounds(drawable, x, y, w, h)

    @staticmethod
    @signature('android.graphics.drawable.Drawable', 'float', 'float', 'int', 'int')
    def _set_drawable_bounds_rect_float(drawable, x, y, w, h):
        BaseCell._bounds(drawable, x, y, w, h)

    setDrawableBounds = staticmethod(variants(_set_drawable_bounds_int.__func__, _set_drawable_bounds_float.__func__,
                                              _set_drawable_bounds_scaled.__func__, _set_drawable_bounds_rect_int.__func__,
                                              _set_drawable_bounds_rect_float.__func__))

    def startCheckLongPress(self):
        self._long_press_pending = True

    def cancelCheckLongPress(self):
        self._long_press_pending = False

    def hasOverlappingRendering(self):
        return False

    def onLongPress(self):
        return False

    def getBoundsLeft(self):
        return 0

    def getBoundsRight(self):
        return self.getWidth()

    def listenInvalidate(self, callback):
        self.invalidateCallback = callback

    def invalidateLite(self):
        ViewGroup.invalidate(self)

    def invalidate(self, *arguments):
        ViewGroup.invalidate(self, *arguments)
        if self.invalidateCallback is not None:
            self.invalidateCallback.run()

    def onLayout(self, changed, left, top, right, bottom):
        pass


@java_interface('org.telegram.ui.Cells.ChatMessageCell$ChatMessageCellDelegate')
class ChatMessageCellDelegate(JavaObject):
    def canPerformActions(self):
        return False

    def isChatAdminCell(self, uid):
        return False

    def getTextSelectionHelper(self):
        return None

    def hasSelectedMessages(self):
        return False

    def keyboardIsOpened(self):
        return False

    def isLandscape(self):
        return False

    def getPinchToZoomHelper(self):
        return None

    def getProgressLoadingLink(self, cell):
        return None

    def needPlayMessage(self, cell, message_object, mute_on_switch):
        return False

    def didPressUserAvatar(self, cell, user, touch_x, touch_y, as_forward):
        pass

    def didPressChannelAvatar(self, cell, chat, post_id, touch_x, touch_y, as_forward):
        pass

    def didLongPress(self, cell, x, y):
        pass

    def didPressReaction(self, cell, reaction, long_press, x, y):
        pass

    def didPressUrl(self, cell, url, long_press):
        pass

    def didPressImage(self, cell, x, y, full_preview):
        pass

    def didPressTime(self, cell):
        pass


@java_class('org.telegram.ui.Cells.ChatMessageCell')
class ChatMessageCell(BaseCell):
    __java_instance_fields__ = {
        'currentAccount': 'int',
        'currentMessageObject': 'org.telegram.messenger.MessageObject',
        'currentMessagesGroup': 'org.telegram.messenger.MessageObject$GroupedMessages',
        'currentPosition': 'org.telegram.messenger.MessageObject$GroupedMessagePosition',
        'currentUser': 'org.telegram.tgnet.TLRPC$User',
        'currentChat': 'org.telegram.tgnet.TLRPC$Chat',
        'delegate': 'org.telegram.ui.Cells.ChatMessageCell$ChatMessageCellDelegate',
        'resourcesProvider': 'org.telegram.ui.ActionBar.Theme$ResourcesProvider',
        'sharedResources': 'org.telegram.ui.Cells.ChatMessageSharedResources',
        'canDrawBackgroundInParent': 'boolean',
        'messageObjectToSet': 'org.telegram.messenger.MessageObject',
        'groupedMessagesToSet': 'org.telegram.messenger.MessageObject$GroupedMessages',
        'bottomNearToSet': 'boolean',
        'topNearToSet': 'boolean',
        'firstInChatToSet': 'boolean',
        'lastInChatListToSet': 'boolean',
        'attachedToWindow': 'boolean',
        'frozen': 'boolean',
        'isUpdating': 'boolean',
        'pinnedTop': 'boolean',
        'pinnedBottom': 'boolean',
        'drawPinnedTop': 'boolean',
        'drawPinnedBottom': 'boolean',
        'firstInChat': 'boolean',
        'isChat': 'boolean',
        'isBot': 'boolean',
        'isMegagroup': 'boolean',
        'isForum': 'boolean',
        'isMonoForum': 'boolean',
        'isThreadChat': 'boolean',
        'isSavedChat': 'boolean',
        'isPinned': 'boolean',
        'isPinnedChat': 'boolean',
        'isRepliesChat': 'boolean',
        'isSideMenued': 'boolean',
        'isSideMenuEnabled': 'boolean',
        'hasDiscussion': 'boolean',
        'linkedChatId': 'long',
        'totalHeight': 'int',
        'keyboardHeight': 'int',
        'backgroundWidth': 'int',
        'layoutWidth': 'int',
        'layoutHeight': 'int',
        'lastWidth': 'int',
        'lastHeight': 'int',
        'timeWidth': 'int',
        'timeTextWidth': 'int',
        'currentTimeString': 'java.lang.String',
        'lastPostAuthor': 'java.lang.String',
        'lastTranslated': 'boolean',
        'lastSendState': 'int',
        'wasPinned': 'boolean',
        'isRoundVideo': 'boolean',
    }

    @signature('android.content.Context', 'int')
    def _init_short(self, context, current_account):
        ChatMessageCell._init_full(self, context, current_account, False, None, None)

    @signature('android.content.Context', 'int', 'boolean', 'org.telegram.ui.Cells.ChatMessageSharedResources', 'org.telegram.ui.ActionBar.Theme$ResourcesProvider')
    def _init_full(self, context, current_account, can_draw_background_in_parent, shared_resources, resources_provider):
        BaseCell.__init__(self, context)
        self.currentAccount = int(current_account)
        self.resourcesProvider = resources_provider
        self.canDrawBackgroundInParent = bool(can_draw_background_in_parent)
        self.sharedResources = shared_resources
        self.currentMessageObject = None
        self.currentMessagesGroup = None
        self.currentPosition = None
        self.currentUser = None
        self.currentChat = None
        self.delegate = None
        self.messageObjectToSet = None
        self.groupedMessagesToSet = None
        self.bottomNearToSet = False
        self.topNearToSet = False
        self.firstInChatToSet = False
        self.lastInChatListToSet = False
        self.attachedToWindow = False
        self.frozen = False
        self.isUpdating = False
        self.pinnedTop = False
        self.pinnedBottom = False
        self.drawPinnedTop = False
        self.drawPinnedBottom = False
        self.firstInChat = False
        self.isChat = False
        self.isBot = False
        self.isMegagroup = False
        self.isForum = False
        self.isMonoForum = False
        self.isThreadChat = False
        self.isSavedChat = False
        self.isPinned = False
        self.isPinnedChat = False
        self.isRepliesChat = False
        self.isSideMenued = False
        self.isSideMenuEnabled = False
        self.hasDiscussion = False
        self.linkedChatId = 0
        self.totalHeight = 0
        self.keyboardHeight = 0
        self.backgroundWidth = 100
        self.layoutWidth = 0
        self.layoutHeight = 0
        self.lastWidth = 0
        self.lastHeight = 0
        self.timeWidth = 0
        self.timeTextWidth = 0
        self.currentTimeString = None
        self.lastPostAuthor = None
        self.lastTranslated = False
        self.lastSendState = 0
        self.wasPinned = False
        self.isRoundVideo = False
        self._native = None
        self._native_layout = None

    def __init__(self, context, current_account, *arguments):
        if arguments:
            ChatMessageCell._init_full(self, context, current_account, *arguments)
        else:
            ChatMessageCell._init_short(self, context, current_account)

    __init__.__java_variants__ = [_init_short, _init_full]

    @signature('org.telegram.messenger.MessageObject', 'org.telegram.messenger.MessageObject$GroupedMessages', 'boolean', 'boolean', 'boolean')
    def _set_message_object(self, message_object, grouped_messages, bottom_near, top_near, first_in_chat):
        self.setMessageObject(message_object, grouped_messages, bottom_near, top_near, first_in_chat, False)

    @signature('org.telegram.messenger.MessageObject', 'org.telegram.messenger.MessageObject$GroupedMessages', 'boolean', 'boolean', 'boolean', 'boolean')
    def _set_message_object_last(self, message_object, grouped_messages, bottom_near, top_near, first_in_chat, last_in_chat_list):
        if self.attachedToWindow and not self.frozen:
            self.setMessageContent(message_object, grouped_messages, bottom_near, top_near, first_in_chat, last_in_chat_list)
        else:
            self.messageObjectToSet = message_object
            self.groupedMessagesToSet = grouped_messages
            self.bottomNearToSet = bool(bottom_near)
            self.topNearToSet = bool(top_near)
            self.firstInChatToSet = bool(first_in_chat)
            self.lastInChatListToSet = bool(last_in_chat_list)

    setMessageObject = variants(_set_message_object, _set_message_object_last)

    def setIsUpdating(self, value):
        self.isUpdating = True

    def freezeCell(self, freeze):
        self.frozen = bool(freeze)
        if not self.frozen and self.messageObjectToSet is not None and self.attachedToWindow:
            self.setMessageContent(self.messageObjectToSet, self.groupedMessagesToSet, self.bottomNearToSet, self.topNearToSet,
                                   self.firstInChatToSet, self.lastInChatListToSet)
            self.messageObjectToSet = None
            self.groupedMessagesToSet = None

    def getParentWidth(self):
        parent = self.getParent()
        if parent is not None and parent.getMeasuredWidth() > 0:
            return parent.getMeasuredWidth()
        layout = self._native_layout
        return layout['width'] if layout is not None else 0

    @signature('org.telegram.messenger.MessageObject', 'org.telegram.messenger.MessageObject$GroupedMessages', 'boolean', 'boolean', 'boolean', 'boolean')
    def setMessageContent(self, message_object, grouped_messages, bottom_near, top_near, first_in_chat, last_in_chat_list):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        message_object.isOutOwnerCached = None
        width_changed = self.lastWidth != self.getParentWidth()
        self.lastHeight = AndroidUtilities.displaySize.y
        self.lastWidth = self.getParentWidth()
        self.isRoundVideo = message_object.isRoundVideo()
        current = self.currentMessageObject
        message_id_changed = current is None or current.getId() != message_object.getId()
        message_changed = current is not message_object or bool(message_object.forceUpdate)
        owner = message_object.messageOwner
        data_changed = (current is not None and current.getId() == message_object.getId() and self.lastSendState == 3 and message_object.isSent()) \
            or self.lastPostAuthor != owner.post_author \
            or self.wasPinned != self.isPinned \
            or bool(message_object.translated) != self.lastTranslated
        group_changed = grouped_messages is not self.currentMessagesGroup
        native = self._native_layout
        native_height = native['height'] if native is not None else self.totalHeight
        size_changed = native_height != self.totalHeight
        if message_changed or data_changed or group_changed or width_changed or size_changed or self.isUpdating:
            self.currentMessageObject = message_object
            self.currentMessagesGroup = grouped_messages
            self.currentPosition = grouped_messages.getPosition(message_object) if grouped_messages is not None else None
            self.lastSendState = int(owner.send_state != 0 or 0)
            self.lastPostAuthor = owner.post_author
            self.lastTranslated = bool(message_object.translated)
            self.wasPinned = self.isPinned
            self.pinnedTop = bool(top_near)
            self.pinnedBottom = bool(bottom_near)
            self.drawPinnedTop = self.pinnedTop
            self.drawPinnedBottom = self.pinnedBottom
            self.firstInChat = bool(first_in_chat)
            self.isUpdating = False
            self.layoutWidth = self.lastWidth
            self.layoutHeight = AndroidUtilities.displaySize.y
            self.totalHeight = native_height
            if native is not None:
                self.backgroundWidth = native['content_width']
            self.currentUser = None
            self.currentChat = None
            self.setMessageObjectInternal(message_object)
            self.currentNameStatus = self.getAuthorStatus()
            self.measureTime(message_object)
            if message_id_changed:
                self.requestLayout()
            self.invalidate()

    @signature('org.telegram.messenger.MessageObject')
    def setMessageObjectInternal(self, message_object):
        from onegram.emulation.telegram_messages import MessagesController
        owner = message_object.messageOwner
        if (owner.flags & 1024 or owner.replies is not None) and not self.currentMessageObject.scheduled:
            if not self.currentMessageObject.viewsReloaded:
                MessagesController.getInstance(self.currentAccount).addToViewsQueue(self.currentMessageObject)
                self.currentMessageObject.viewsReloaded = True
        self.updateCurrentUserAndChat()

    def updateCurrentUserAndChat(self):
        from onegram.emulation.telegram_messages import DialogObject, MessagesController, UserObject
        from onegram.emulation.telegram_messenger import UserConfig
        message = self.currentMessageObject
        if message is None:
            return
        controller = MessagesController.getInstance(self.currentAccount)
        owner = message.messageOwner
        fwd_from = owner.fwd_from
        client_id = UserConfig.getInstance(self.currentAccount).getClientUserId()
        dialog_id = message.getDialogId()
        from_peer = fwd_from.from_id if fwd_from is not None else None
        saved_from = fwd_from.saved_from_peer if fwd_from is not None else None
        imported = fwd_from is not None and fwd_from.imported
        if from_peer is not None and _is_peer(from_peer, 'TL_peerChannel') and dialog_id in (client_id, UserObject.REPLY_BOT):
            self.currentChat = controller.getChat(from_peer.channel_id)
        elif fwd_from is not None and dialog_id == UserObject.VERIFY:
            did = DialogObject.getPeerDialogId(from_peer)
            if did >= 0:
                self.currentUser = controller.getUser(did)
            else:
                self.currentChat = controller.getChat(-did)
        elif saved_from is not None:
            if saved_from.user_id != 0:
                if not self.isSavedChat and _is_peer(from_peer, 'TL_peerUser'):
                    self.currentUser = controller.getUser(from_peer.user_id)
                else:
                    self.currentUser = controller.getUser(saved_from.user_id)
            elif saved_from.channel_id != 0:
                self.currentChat = controller.getChat(saved_from.channel_id)
            elif saved_from.chat_id != 0:
                if _is_peer(from_peer, 'TL_peerUser'):
                    self.currentUser = controller.getUser(from_peer.user_id)
                else:
                    self.currentChat = controller.getChat(saved_from.chat_id)
        elif from_peer is not None and _is_peer(from_peer, 'TL_peerUser') and (imported or dialog_id == client_id):
            self.currentUser = controller.getUser(from_peer.user_id)
        elif fwd_from is not None and (fwd_from.saved_from_name or fwd_from.from_name) and (imported or dialog_id == client_id):
            from onegram import tl
            user = tl.containers()['TLRPC']['TL_user']()
            user.first_name = fwd_from.saved_from_name or fwd_from.from_name
            self.currentUser = user
        else:
            from_id = message.getFromChatId()
            from_chat = controller.getChat(-from_id) if DialogObject.isChatDialog(from_id) else None
            chat = controller.getChat(-dialog_id) if DialogObject.isChatDialog(dialog_id) else None
            post = owner.post
            if DialogObject.isEncryptedDialog(dialog_id):
                if message.isOutOwner():
                    self.currentUser = UserConfig.getInstance(self.currentAccount).getCurrentUser()
                else:
                    encrypted = controller.getEncryptedChat(DialogObject.getEncryptedChatId(dialog_id))
                    if encrypted is not None:
                        self.currentUser = controller.getUser(encrypted.user_id)
            elif DialogObject.isUserDialog(from_id) and (not post or from_chat is not None and from_chat.signature_profiles):
                self.currentUser = controller.getUser(from_id)
            elif post and chat is not None and not chat.signature_profiles:
                self.currentChat = chat
            elif DialogObject.isChatDialog(from_id):
                self.currentChat = from_chat
            elif post:
                self.currentChat = controller.getChat(owner.peer_id.channel_id)

    @signature('org.telegram.messenger.MessageObject')
    def measureTime(self, message_object):
        from onegram.emulation.telegram_messenger import LocaleController
        from onegram.emulation.telegram_theme import Theme
        owner = message_object.messageOwner
        time_string = LocaleController.getInstance().formatterDay.format(int(owner.date) * 1000)
        edited = owner.edit_date != 0 and not owner.edit_hide and not message_object.scheduled
        self.currentTimeString = (LocaleController.getString('EditedMessage') + ' ' + time_string) if edited else time_string
        self.timeTextWidth = self.timeWidth = int(math.ceil(Theme.chat_timePaint.measureText(self.currentTimeString)))

    def getMessageObject(self):
        return self.messageObjectToSet if self.messageObjectToSet is not None else self.currentMessageObject

    def getPrimaryMessageObject(self):
        return self.currentMessageObject

    def getCurrentUser(self):
        return self.currentUser

    def getCurrentChat(self):
        return self.currentChat

    @signature(returns='java.lang.Object')
    def getAuthorStatus(self):
        from onegram.emulation import android_resources, telegram_core
        from onegram.emulation.telegram_messages import MessagesController, UserObject
        from onegram.emulation.telegram_tgnet import TLRPC
        peer = self.currentUser
        premium = peer is not None and peer.premium
        if peer is None and self.currentChat is not None and self.currentChat.signature_profiles and self.currentMessageObject is not None and self.currentMessageObject.getDialogId() != UserObject.REPLY_BOT:
            from onegram.emulation.telegram_messages import DialogObject
            dialog_id = DialogObject.getPeerDialogId(self.currentMessageObject.messageOwner.from_id)
            controller = MessagesController.getInstance(self.currentAccount)
            peer = controller.getUser(dialog_id) if dialog_id >= 0 else controller.getChat(-dialog_id)
        self.nameStatusSlug = None
        status = peer.emoji_status if peer is not None else None
        if isinstance(status, TLRPC.TL_emojiStatusCollectible):
            self.nameStatusSlug = status.slug
            return status.document_id or None
        if isinstance(status, TLRPC.TL_emojiStatus):
            if not status.until or status.until >= telegram_core.global_time():
                return status.document_id or None
        if premium:
            return android_resources.drawable(android_resources.identifier('msg_premium_liststar', 'drawable'))
        return None

    def getCurrentMessagesGroup(self):
        return self.currentMessagesGroup

    def getCurrentPosition(self):
        return self.currentPosition

    def setDelegate(self, chat_message_cell_delegate):
        self.delegate = chat_message_cell_delegate

    def getDelegate(self):
        return self.delegate

    def isPinnedTop(self):
        return self.pinnedTop

    def isPinnedBottom(self):
        return self.pinnedBottom

    def isFirstInChat(self):
        return self.firstInChat

    def getLayoutHeight(self):
        return self.layoutHeight

    def getBackgroundDrawableLeft(self):
        layout = self._native_layout
        return layout['content_left'] if layout is not None else 0

    def getBackgroundDrawableRight(self):
        layout = self._native_layout
        return layout['content_left'] + self.backgroundWidth if layout is not None else self.backgroundWidth

    def getBackgroundDrawableTop(self):
        layout = self._native_layout
        return layout['content_top'] if layout is not None else 0

    def getBackgroundDrawableBottom(self):
        layout = self._native_layout
        return layout['content_top'] + layout['content_height'] if layout is not None else self.totalHeight

    def updateTranslation(self):
        message = self.currentMessageObject
        if message is None:
            return
        message.forceUpdate = True
        self.setMessageObject(message, self.currentMessagesGroup, self.pinnedBottom, self.pinnedTop, self.firstInChat)
        message.forceUpdate = False

    def onAttachedToWindow(self):
        BaseCell.onAttachedToWindow(self)
        if self.currentMessageObject is not None:
            self.currentMessageObject.animateComments = False
        self.attachedToWindow = True
        if self.messageObjectToSet is not None:
            self.messageObjectToSet.animateComments = False
            self.setMessageContent(self.messageObjectToSet, self.groupedMessagesToSet, self.bottomNearToSet, self.topNearToSet,
                                   self.firstInChatToSet, self.lastInChatListToSet)
            self.messageObjectToSet = None
            self.groupedMessagesToSet = None

    def onDetachedFromWindow(self):
        BaseCell.onDetachedFromWindow(self)
        self.attachedToWindow = False

    def onMeasure(self, width_measure_spec, height_measure_spec):
        result_height = self.totalHeight + self.keyboardHeight
        self.setMeasuredDimension(MeasureSpec.getSize(width_measure_spec), result_height)

    def onLayout(self, changed, left, top, right, bottom):
        pass

    def onDraw(self, canvas):
        pass

    def onTouchEvent(self, event):
        return False

    def _bind_native(self, native, layout):
        self._native = native
        self._native_layout = layout

    def _unbind_native(self):
        self._native = None


def _is_peer(peer, name):
    return peer is not None and type(peer).__name__ == name


ui_bridge.register_interest_class(ChatMessageCell, ui_bridge.INTEREST_MESSAGE_CELLS)
ui_bridge.register_interest_class(BaseCell, ui_bridge.INTEREST_MESSAGE_CELLS)
ChatMessageCell.ChatMessageCellDelegate = ChatMessageCellDelegate
