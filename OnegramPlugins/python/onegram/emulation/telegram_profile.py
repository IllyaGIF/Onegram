import weakref

from onegram import ui_bridge
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_view import Gravity
from onegram.emulation.android_resources import R
from onegram.emulation.telegram_messenger import LocaleController
from onegram.emulation.android_widget import FrameLayout
from onegram.emulation.telegram_cells import HeaderCell, TextCell, _dp
from onegram.emulation.telegram_components import LayoutHelper
from onegram.emulation.telegram_image import AvatarDrawable, BackupImageView, ImageReceiver
from onegram.emulation.telegram_messages import UserObject
from onegram.emulation.telegram_profile_cells import AboutLinkCell, DialogCell, ProfileChannelCell, TextDetailCell
from onegram.emulation.telegram_profile_components import ProfileActionsView, SharedMediaLayout, SimpleTextView
from onegram.emulation.telegram_recycler import Holder, LinearLayoutManager, OnScrollListener, RecyclerListView, SelectionAdapter
from onegram.emulation.telegram_theme import color_by_name
from onegram.emulation.telegram_native_fragment import ActivityView, BridgedFragment
from onegram.jvm import array_type, java_class, signature


@java_class('org.telegram.ui.ProfileActivity$TopView')
class TopView(FrameLayout):
    __java_instance_fields__ = {'this$0': 'org.telegram.ui.ProfileActivity'}
    def __init__(self, context):
        FrameLayout.__init__(self, context)
        self.currentColor = color_by_name('actionBarDefault')
        self.paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self.backgroundPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        from onegram.emulation.android_graphics_geometry import Matrix
        self.backgroundGradientMatrix = Matrix()
        self.backgroundGradient = None
        self.backgroundGradientRadius = float(_dp(192))
        self.backgroundGradientY = float(_dp(96))
        self.hasColorById = False
        self.color1 = self.color2 = self.currentColor
        self._gradient = False
        self.setWillNotDraw(False)

    def setBackgroundColor(self, color):
        self.currentColor = int(color)
        self.paint.setColor(self.currentColor)
        self.invalidate()

    def setBackgroundColorId(self, peer_color, animated):
        from onegram.emulation.telegram_theme import Theme
        self._gradient = peer_color is not None
        self.hasColorById = self._gradient
        if peer_color is not None:
            self.color1 = peer_color.getBgColor1(Theme.isCurrentThemeDark())
            self.color2 = peer_color.getBgColor2(Theme.isCurrentThemeDark())
        self.invalidate()

    def updateBackgroundPaint(self):
        from onegram.emulation.android_graphics_shader import RadialGradient, TileMode
        self.paint.setColor(self.currentColor)
        self.backgroundGradient = RadialGradient(float(self.getWidth()) / 2, self.backgroundGradientY, self.backgroundGradientRadius, [self.color2, self.color1], [0.0, 1.0], TileMode.CLAMP)
        self.backgroundGradient.setLocalMatrix(self.backgroundGradientMatrix)
        self.backgroundPaint.setShader(self.backgroundGradient)

    def onDraw(self, canvas):
        self.updateBackgroundPaint()
        canvas.drawRect(0.0, 0.0, float(self.getWidth()), float(self.getHeight()), self.paint)
        if self.hasColorById:
            canvas.drawRect(0.0, 0.0, float(self.getWidth()), float(self.getHeight()), self.backgroundPaint)

    def dispatchDraw(self, canvas):
        FrameLayout.dispatchDraw(self, canvas)


@java_class('org.telegram.ui.ProfileActivity$AvatarImageView')
class AvatarImageView(BackupImageView):
    def __init__(self, context):
        BackupImageView.__init__(self, context)
        self.foregroundImageReceiver = ImageReceiver(self)
        self.drawAvatar = True
        self.drawForeground = True
        self.foregroundAlpha = 0.0
        self.bounceScale = 1.0
        self.progressToExpand = 0.0
        self.crossfadeProgress = 0.0
        self.animateFromImageReceiver = None
        self.roundRadiusCollapse = 0
        self.avatarsViewPager = None

    def setCrossfadeProgress(self, value):
        self.crossfadeProgress = float(value)
        self.invalidate()

    def setAnimateFromImageReceiver(self, receiver):
        self.animateFromImageReceiver = receiver
        self.invalidate()

    def setAvatarsViewPager(self, pager):
        self.avatarsViewPager = pager

    def onDraw(self, canvas):
        if self.drawAvatar:
            BackupImageView.onDraw(self, canvas)
        if self.drawForeground and self.foregroundAlpha > 0:
            self.foregroundImageReceiver.setAlpha(self.foregroundAlpha)
            self.foregroundImageReceiver.setImageCoords(0, 0, self.getWidth(), self.getHeight())
            self.foregroundImageReceiver.draw(canvas)


@java_class('org.telegram.ui.ProfileActivity$ListAdapter')
class ListAdapter(SelectionAdapter):
    __java_instance_fields__ = {'this$0': 'org.telegram.ui.ProfileActivity'}
    VIEW_TYPE_HEADER = 1
    VIEW_TYPE_TEXT_DETAIL = 2
    VIEW_TYPE_ABOUT_LINK = 3
    VIEW_TYPE_TEXT = 4
    VIEW_TYPE_USER = 8
    VIEW_TYPE_SHARED_MEDIA = 13
    VIEW_TYPE_TEXT_DETAIL_MULTILINE = 19
    VIEW_TYPE_CHANNEL = 23

    def __init__(self, activity, context):
        SelectionAdapter.__init__(self)
        self.activity = activity
        setattr(self, 'this$0', activity)
        self.mContext = context

    def getItemCount(self):
        return self.activity.rowCount

    def getItemViewType(self, position):
        activity = self.activity
        if position in (activity.infoHeaderRow, activity.membersRow):
            return self.VIEW_TYPE_HEADER
        if activity.membersStartRow <= position < activity.membersEndRow:
            return self.VIEW_TYPE_USER
        if position == activity.sharedMediaRow:
            return self.VIEW_TYPE_SHARED_MEDIA
        if position == activity.channelRow:
            return self.VIEW_TYPE_CHANNEL
        if position in (activity.bioRow, activity.userInfoRow, activity.channelInfoRow):
            return self.VIEW_TYPE_ABOUT_LINK
        if position == activity.usernameRow:
            return self.VIEW_TYPE_TEXT_DETAIL_MULTILINE
        if position == activity.phoneRow:
            return self.VIEW_TYPE_TEXT_DETAIL
        return self.VIEW_TYPE_TEXT

    @signature('android.view.ViewGroup', 'int', returns='androidx.recyclerview.widget.RecyclerView$ViewHolder')
    def onCreateViewHolder(self, parent, view_type):
        if view_type == self.VIEW_TYPE_HEADER:
            view = HeaderCell(self.mContext)
        elif view_type in (self.VIEW_TYPE_TEXT_DETAIL, self.VIEW_TYPE_TEXT_DETAIL_MULTILINE):
            view = TextDetailCell(self.mContext, self.activity.getResourceProvider())
        elif view_type == self.VIEW_TYPE_USER:
            view = DialogCell(None, self.mContext, False, False, self.activity.currentAccount, self.activity.getResourceProvider())
        elif view_type == self.VIEW_TYPE_ABOUT_LINK:
            view = AboutLinkCell(self.mContext, self.activity, self.activity.getResourceProvider())
        elif view_type == self.VIEW_TYPE_SHARED_MEDIA:
            view = self.activity.sharedMediaLayout
        elif view_type == self.VIEW_TYPE_CHANNEL:
            view = ProfileChannelCell(self.activity)
        else:
            view = TextCell(self.mContext)
        return Holder(view)

    @signature('androidx.recyclerview.widget.RecyclerView$ViewHolder', 'int')
    def onBindViewHolder(self, holder, position):
        activity = self.activity
        view = holder.itemView
        if position == activity.infoHeaderRow:
            view.setText(LocaleController.getString(R.string.Info))
        elif position == activity.sharedMediaRow:
            return
        elif position == activity.channelRow:
            from onegram.jcollections import ArrayList
            channel = activity.getMessagesController().getChat(activity.userInfo.personal_channel_id)
            if channel is not None:
                view.set(channel, ArrayList())
        elif position in (activity.bioRow, activity.userInfoRow):
            view.setTextAndValue(activity.userInfo.about or '', LocaleController.getString(R.string.UserBio), activity.isBot or activity.getMessagesController().getUser(activity.userId).premium)
        elif position == activity.channelInfoRow:
            view.setTextAndValue(activity.chatInfo.about or '', LocaleController.getString(R.string.DescriptionPlaceholder), activity.currentChat.broadcast)
        elif position == activity.phoneRow:
            user = activity.getMessagesController().getUser(activity.userId)
            view.setTextAndValue('+' + user.phone, LocaleController.getString(R.string.PhoneMobile), True)
        elif position == activity.usernameRow:
            peer = activity.getMessagesController().getUser(activity.userId) if activity.userId else activity.currentChat
            view.setTextAndValue('@' + peer.username, LocaleController.getString(R.string.Username), True)
        elif position == activity.membersRow:
            view.setText(LocaleController.formatPluralString('Members', activity.currentChat.participants_count))
        elif activity.membersStartRow <= position < activity.membersEndRow:
            participant = activity.chatInfo.participants.participants[position - activity.membersStartRow]
            view.setDialog(participant.user_id, None, 0, False, False)
        elif position == activity.sendMessageRow:
            view.setTextAndIcon(LocaleController.getString(R.string.SendMessage), 0, True)
        elif position == activity.notificationRow:
            view.setTextAndIcon(LocaleController.getString(R.string.Notifications), 0, False)

    def isEnabled(self, holder):
        return holder.mPosition not in (self.activity.infoHeaderRow, self.activity.membersRow, self.activity.sharedMediaRow)


class _ProfileScrollListener(OnScrollListener):
    def __init__(self, activity):
        self.activity = weakref.ref(activity)

    def onScrolled(self, recycler, dx, dy):
        activity = self.activity()
        if activity is None:
            return
        offset = min(_dp(282), recycler.getScrollY())
        activity.extraHeight = _dp(282) - offset
        activity.topView.setTranslationY(-float(offset))


@java_class('org.telegram.ui.ProfileActivity$ProfileFragmentView')
class ProfileFragmentView(FrameLayout, ActivityView):
    def onViewAdded(self, child):
        FrameLayout.onViewAdded(self, child)
        activity = self._activity()
        if activity is not None:
            activity._request_overlay()


@java_class('org.telegram.ui.ProfileActivity')
class ProfileActivity(BridgedFragment):
    _bridge_surface = 'profile'
    __java_instance_fields__ = {
        'userId': 'long', 'chatId': 'long', 'dialogId': 'long',
        'userInfo': 'org.telegram.tgnet.TLRPC$UserFull', 'chatInfo': 'org.telegram.tgnet.TLRPC$ChatFull',
        'currentChat': 'org.telegram.tgnet.TLRPC$Chat',
        'topView': 'org.telegram.ui.ProfileActivity$TopView',
        'avatarImage': 'org.telegram.ui.ProfileActivity$AvatarImageView',
        'avatarDrawable': 'org.telegram.ui.Components.AvatarDrawable',
        'avatarContainer': 'android.widget.FrameLayout', 'avatarContainer2': 'android.widget.FrameLayout',
        'nameTextView': 'org.telegram.ui.ActionBar.SimpleTextView[]',
        'onlineTextView': 'org.telegram.ui.ActionBar.SimpleTextView[]',
        'actionsView': 'org.telegram.ui.Components.ProfileActionsView',
        'otherItem': 'org.telegram.ui.ActionBar.ActionBarMenuItem',
        'listView': 'org.telegram.ui.Components.RecyclerListView',
        'listAdapter': 'org.telegram.ui.ProfileActivity$ListAdapter',
        'layoutManager': 'androidx.recyclerview.widget.LinearLayoutManager',
        'sharedMediaLayout': 'org.telegram.ui.Components.SharedMediaLayout',
        'rowCount': 'int', 'bioRow': 'int', 'userInfoRow': 'int', 'channelInfoRow': 'int',
        'usernameRow': 'int', 'phoneRow': 'int', 'sharedMediaRow': 'int',
        'extraHeight': 'int', 'expandProgress': 'float',
    }
    def __init__(self, args, *arguments):
        BridgedFragment.__init__(self, args)
        self.userId = 0
        self.chatId = 0
        self.topicId = 0
        self.dialogId = 0
        self.saved = False
        self.openSimilar = False
        self.isTopic = False
        self.banFromGroup = 0
        self.reportSpam = False
        self.myProfile = False
        self.openGifts = False
        self.openCommonChats = False
        self.expandPhoto = False
        self.isBot = False
        self.userBlocked = False
        self.userInfo = None
        self.chatInfo = None
        self.currentChat = None
        self.currentEncryptedChat = None
        self.imageUpdater = None
        self.mergeDialogId = 0
        self.listView = None
        self.listAdapter = None
        self.topView = None
        self.avatarImage = None
        self.avatarContainer = None
        self.avatarContainer2 = None
        self.nameTextView = array_type(SimpleTextView)(0)
        self.onlineTextView = array_type(SimpleTextView)(0)
        self.actionsView = None
        self.sharedMediaLayout = None
        self.layoutManager = None
        self.avatarDrawable = AvatarDrawable()
        self.extraHeight = _dp(282)
        self.expandProgress = 0.0
        self.rowCount = 0
        self._navigation_state = None
        self._row_fields = ('infoHeaderRow', 'bioRow', 'userInfoRow', 'channelInfoRow', 'usernameRow', 'phoneRow', 'sharedMediaRow', 'channelRow', 'membersRow', 'sendMessageRow', 'notificationRow', 'membersStartRow', 'membersEndRow')
        for name in self._row_fields:
            setattr(self, name, -1)
        self.sharedMediaPreloader = arguments[0] if arguments else None

    def _native_screen(self):
        from onegram.emulation.telegram_native_fragment import open_profile_screen
        arguments = self.arguments
        if arguments is None or self._controller is not None:
            return None
        chat_id = arguments.getLong('chat_id', 0)
        dialog_id = -chat_id if chat_id else arguments.getLong('user_id', 0)
        return (lambda: open_profile_screen(dialog_id)) if dialog_id else None

    @staticmethod
    def of(dialog_id):
        from onegram.emulation.android_os import Bundle
        bundle = Bundle()
        dialog_id = int(dialog_id)
        if dialog_id >= 0:
            bundle.putLong('user_id', dialog_id)
        else:
            bundle.putLong('chat_id', -dialog_id)
        return ProfileActivity(bundle)

    @classmethod
    def _attach_native(cls, controller, dialog_id):
        if not dialog_id:
            return None
        from onegram.emulation.android_os import Bundle
        from onegram.emulation.telegram_messages import DialogObject
        arguments = Bundle()
        if DialogObject.isEncryptedDialog(dialog_id):
            return None
        if dialog_id > 0:
            arguments.putLong('user_id', dialog_id)
        else:
            arguments.putLong('chat_id', -dialog_id)
        activity = cls(arguments)
        activity._bind_controller(controller)
        width, height = ui_bridge.port().view_size(controller)
        activity._native_orientation = 1 if height >= width else 2
        return activity

    def onConfigurationChanged(self, configuration):
        self._native_orientation = configuration.orientation
        self._layout_view()
        self.updateProfileData(False)

    def _bind_controller(self, controller):
        BridgedFragment._bind_controller(self, controller)
        port = ui_bridge.port()
        def capture():
            if self._controller is controller:
                self._navigation_state = port.capture_profile_navigation(controller)
        port.call_on_main(capture) if port.available() else capture()

    def _native_teardown(self):
        if self.actionBar is not None:
            self.actionBar._fragment = None
        if self._navigation_state is not None and self._controller is not None:
            controller = self._controller
            state = self._navigation_state
            ui_bridge.port().post_to_main(lambda: ui_bridge.port().restore_profile_navigation(controller, state))
            self._navigation_state = None

    def onFragmentCreate(self):
        from onegram.emulation.telegram_messages import DialogObject
        arguments = self.arguments
        self.userId = arguments.getLong('user_id', 0)
        self.chatId = arguments.getLong('chat_id', 0)
        self.topicId = arguments.getLong('topic_id', 0)
        self.saved = arguments.getBoolean('saved', False)
        self.openSimilar = arguments.getBoolean('similar', False)
        self.isTopic = self.topicId != 0
        self.banFromGroup = arguments.getLong('ban_chat_id', 0)
        self.reportSpam = arguments.getBoolean('reportSpam', False)
        self.myProfile = arguments.getBoolean('my_profile', False) or self.userId != 0 and self.userId == self.getUserConfig().getClientUserId()
        self.openGifts = arguments.getBoolean('open_gifts', False)
        self.openCommonChats = arguments.getBoolean('open_common', False)
        if not self.expandPhoto:
            self.expandPhoto = arguments.getBoolean('expandPhoto', False)
        controller = self.getMessagesController()
        if self.userId != 0:
            self.dialogId = arguments.getLong('dialog_id', 0)
            if self.dialogId != 0:
                self.currentEncryptedChat = controller.getEncryptedChat(DialogObject.getEncryptedChatId(self.dialogId))
            user = controller.getUser(self.userId)
            if user is None:
                return False
            if user.bot:
                self.isBot = True
            self.userInfo = controller.getUserFull(self.userId)
        elif self.chatId != 0:
            self.currentChat = controller.getChat(self.chatId)
            if self.currentChat is None:
                return False
            self.chatInfo = controller.getChatFull(self.chatId)
        else:
            return False
        from onegram.emulation.telegram_messenger import NotificationCenter
        center = NotificationCenter.getInstance(self.currentAccount)
        for identifier in (NotificationCenter.userInfoDidLoad, NotificationCenter.chatInfoDidLoad, NotificationCenter.updateInterfaces):
            center.addObserver(self, identifier)
        self.updateRowsIds()
        if self.userId and self.userInfo is None:
            controller.loadFullUser(controller.getUser(self.userId), self.classGuid, False)
        elif self.chatId and self.chatInfo is None:
            controller.loadFullChat(self.chatId, self.classGuid, False)
        return BridgedFragment.onFragmentCreate(self)

    @signature('android.content.Context', returns='android.view.View')
    def createView(self, context):
        view = ProfileFragmentView(context)
        view._set_activity(self)
        self.fragmentView = view
        view.setBackgroundColor(color_by_name('windowBackgroundWhite'))
        if self.actionBar is None:
            self.actionBar = self.createActionBar(context)
        self.actionBar._fragment = weakref.ref(self)
        from onegram.emulation.android_resources import identifier
        self.actionBar.setBackButtonImage(identifier('outline_header_qr_24' if self.myProfile else 'ic_ab_back', 'drawable'))
        self.actionBar.setActionBarMenuOnItemClick(self._menu_clicked)
        self.otherItem = self.actionBar.createMenu().addItem(10, identifier('ic_ab_other', 'drawable'))
        self.otherItem.addSubItem(12, identifier('msg_edit', 'drawable'), LocaleController.getString(R.string.EditInfo))
        self.otherItem.addSubItem(13, identifier('msg_share', 'drawable'), LocaleController.getString(R.string.ShareContact))
        self.topView = TopView(context)
        self.topView.setBackgroundColor(color_by_name('windowBackgroundGray'))
        setattr(self.topView, 'this$0', self)
        self.avatarContainer = FrameLayout(context)
        self.avatarContainer2 = FrameLayout(context)
        self.topView.addView(self.avatarContainer2, LayoutHelper.createFrame(-1, -1))
        self.avatarContainer2.addView(self.avatarContainer, LayoutHelper.createFrame(100, 100, Gravity.TOP | Gravity.CENTER_HORIZONTAL, 0, 16, 0, 0))
        self.avatarImage = AvatarImageView(context)
        self.avatarImage.setRoundRadius(_dp(50))
        self.avatarContainer.addView(self.avatarImage, LayoutHelper.createFrame(-1, -1))
        self.nameTextView = array_type(SimpleTextView)([SimpleTextView(context) for _ in range(2)])
        self.onlineTextView = array_type(SimpleTextView)([SimpleTextView(context) for _ in range(4)])
        for index, label in enumerate(self.nameTextView):
            label.setTextSize(1, 22)
            label.setGravity(Gravity.CENTER)
            from onegram.emulation.telegram_messenger import AndroidUtilities
            label.setTypeface(AndroidUtilities.bold())
            label.setTextColor(color_by_name('profile_title' if index == 1 else 'actionBarDefaultTitle'))
            label.setAlpha(1.0 if index == 1 else 0.0)
            self.avatarContainer2.addView(label, LayoutHelper.createFrame(-1, 34, Gravity.TOP, 16, 132, 16, 0))
        for index, label in enumerate(self.onlineTextView):
            label.setTextSize(1, 15)
            label.setGravity(Gravity.CENTER)
            label.setTextColor(color_by_name('profile_status' if index == 1 else 'actionBarDefaultSubtitle'))
            label.setAlpha(1.0 if index == 1 else 0.0)
            self.avatarContainer2.addView(label, LayoutHelper.createFrame(-1, 26, Gravity.TOP, 16, 172, 16, 0))
        self.actionsView = ProfileActionsView(context, _dp(74))
        self.actionsView.setOnActionClickListener(self._action_clicked)
        self.avatarContainer2.addView(self.actionsView, LayoutHelper.createFrame(-1, 74, Gravity.BOTTOM))
        self.sharedMediaLayout = SharedMediaLayout(context, self.getDialogId(), self)
        self.sharedMediaLayout._click = self._open_media
        self.listView = RecyclerListView(context, self.getResourceProvider())
        self.layoutManager = LinearLayoutManager(context)
        self.listView.setLayoutManager(self.layoutManager)
        self.listAdapter = ListAdapter(self, context)
        self.listView.setAdapter(self.listAdapter)
        self.listView.setPadding(0, _dp(282), 0, 0)
        self.listView.addOnScrollListener(_ProfileScrollListener(self))
        self.listView.setOnItemClickListener(lambda child, position: ProfileActivity.onProfileItemClick(self, context, self.getDialogId(), child, position, 0.0, 0.0))
        view.addView(self.listView, LayoutHelper.createFrame(-1, -1, Gravity.TOP))
        view.addView(self.topView, LayoutHelper.createFrame(-1, 282, Gravity.TOP))
        self.updateProfileData(False)
        self._request_overlay()
        self._sync_navigation()
        return self.fragmentView

    def updateRowsIds(self):
        for name in self._row_fields:
            setattr(self, name, -1)
        self.rowCount = 0
        def row(name):
            setattr(self, name, self.rowCount)
            self.rowCount += 1
        row('infoHeaderRow')
        if self.userId:
            user = self.getMessagesController().getUser(self.userId)
            if user is not None and user.phone:
                row('phoneRow')
            if user is not None and user.username:
                row('usernameRow')
            if self.userInfo is not None and self.userInfo.about:
                row('bioRow' if self.myProfile else 'userInfoRow')
            if self.userInfo is not None and self.userInfo.personal_channel_id:
                row('channelRow')
        elif self.currentChat is not None:
            if self.chatInfo is not None and self.chatInfo.about:
                row('channelInfoRow')
            if self.currentChat.username:
                row('usernameRow')
            if self.currentChat.megagroup or not self.currentChat.broadcast:
                row('membersRow')
                self.membersStartRow = self.rowCount
                if self.chatInfo is not None and self.chatInfo.participants is not None:
                    self.rowCount += len(self.chatInfo.participants.participants)
                self.membersEndRow = self.rowCount
        if not self.myProfile:
            row('sendMessageRow')
            row('notificationRow')
        row('sharedMediaRow')

    @signature('boolean')
    def updateProfileData(self, animated):
        if self.topView is None:
            return
        user = self.getMessagesController().getUser(self.userId) if self.userId else None
        peer = user if user is not None else self.currentChat
        if peer is None:
            return
        from onegram.emulation.telegram_messenger import LocaleController
        name = UserObject.getUserName(user) if user is not None else self.currentChat.title
        status = LocaleController.formatUserStatus(self.currentAccount, user) if user is not None else LocaleController.formatPluralString('Subscribers' if self.currentChat.broadcast else 'Members', self.currentChat.participants_count)
        if user is not None and user.bot:
            status = LocaleController.formatPluralString('BotUsers', user.bot_active_users) if user.bot_active_users else UserObject.getBotStatus(user)
        self.actionBar.setTitle(name)
        self.actionBar.setSubtitle(status)
        for label in self.nameTextView:
            label.setText(name)
        for label in self.onlineTextView:
            label.setText(status)
        self.avatarDrawable.setInfo(peer)
        self.avatarImage.setForUserOrChat(peer, self.avatarDrawable)
        self._update_actions(user)
        self.updateListAnimated(False)

    def _update_actions(self, user):
        actions = self.actionsView
        actions.myProfile = self.myProfile
        actions.beginApplyingActions()
        for key in range(ProfileActionsView.KEY_SETTINGS + 1):
            actions.set(key, False)
        if self.myProfile:
            actions.mode = ProfileActionsView.MODE_MY_PROFILE
            actions.addCameraAction()
            actions.addEditInfo()
            actions.addSettings()
        elif user is not None:
            actions.mode = ProfileActionsView.MODE_BOT if user.bot else ProfileActionsView.MODE_USER
            actions.set(ProfileActionsView.KEY_MESSAGE, True)
            actions.set(ProfileActionsView.KEY_NOTIFICATION, True)
            if user.bot:
                actions.set(ProfileActionsView.KEY_SHARE, bool(user.username))
                actions.set(ProfileActionsView.KEY_STOP, True)
            elif self.userInfo is not None:
                actions.set(ProfileActionsView.KEY_CALL, self.userInfo.phone_calls_available)
                actions.set(ProfileActionsView.KEY_VIDEO, self.userInfo.video_calls_available)
        else:
            chat = self.currentChat
            actions.mode = ProfileActionsView.MODE_TOPIC if self.isTopic else ProfileActionsView.MODE_CHANNEL if chat.broadcast else ProfileActionsView.MODE_FORUM if chat.forum else ProfileActionsView.MODE_GROUP
            joining = chat.left and not chat.kicked
            actions.set(ProfileActionsView.KEY_JOIN, joining)
            actions.set(ProfileActionsView.KEY_MESSAGE, not chat.broadcast or self.isTopic)
            actions.set(ProfileActionsView.KEY_NOTIFICATION, True)
            actions.set(ProfileActionsView.KEY_SHARE, bool(chat.username))
            actions.set(ProfileActionsView.KEY_LEAVE, not chat.creator and not joining)
            actions.set(ProfileActionsView.KEY_DISCUSS, chat.broadcast and self.chatInfo is not None and self.chatInfo.linked_chat_id != 0)
            actions.set(ProfileActionsView.KEY_VOICE_CHAT, chat.call_active)
            can_manage = chat.creator or chat.admin_rights is not None and chat.admin_rights.manage_call
            actions.set(ProfileActionsView.KEY_STREAM, chat.broadcast and can_manage and not chat.call_active)
        actions.commitActions()

    @signature('boolean')
    def updateListAnimated(self, update_online_count):
        self.updateRowsIds()
        if self.listAdapter is not None:
            self.listAdapter.notifyDataSetChanged()

    def _menu_clicked(self, identifier):
        if identifier == -1:
            if self.myProfile:
                peer = self.getMessagesController().getUser(self.userId)
                link = 'https://t.me/' + peer.username if peer.username else 'tg://user?id=' + str(peer.id)
                if self._controller is not None:
                    ui_bridge.port().show_qr_code(self._controller, link, UserObject.getUserName(peer))
            else:
                self.finishFragment()
        elif identifier == 12:
            self._action_clicked(ProfileActionsView.KEY_EDIT_INFO)
        elif identifier == 13:
            self._action_clicked(ProfileActionsView.KEY_SHARE)

    def _open_dialog(self, dialog_id, message_id=0, open_media=False):
        from onegram.native import native_views
        if native_views.available():
            ui_bridge.port().open_conversation(dialog_id, message_id, open_media)
            return True
        return False

    def _open_media(self, message):
        if self._open_dialog(self.getDialogId(), message.getId(), True):
            return
        from onegram.emulation.telegram_chat import ChatActivity
        from onegram.emulation.android_os import Bundle
        args = Bundle()
        args.putLong('user_id' if self.userId else 'chat_id', self.userId or self.chatId)
        args.putInt('message_id', message.getId())
        self.presentFragment(ChatActivity(args))

    def _action_clicked(self, key):
        if self._controller is not None:
            selectors = {ProfileActionsView.KEY_SET_PHOTO: 'setOwnPhotoPressed', ProfileActionsView.KEY_EDIT_INFO: 'editOwnProfilePressed', ProfileActionsView.KEY_SETTINGS: 'openSettingsPressed', ProfileActionsView.KEY_CALL: 'callPressed', ProfileActionsView.KEY_STOP: 'blockUserPressed'}
            selector = selectors.get(key)
            if selector is not None:
                controller = self._controller
                if controller.responds(selector):
                    controller.send(selector)
                    return
        if key == ProfileActionsView.KEY_MESSAGE:
            if self._open_dialog(self.getDialogId()):
                return
            from onegram.emulation.telegram_chat import ChatActivity
            self.presentFragment(ChatActivity(self.arguments))
        elif key == ProfileActionsView.KEY_NOTIFICATION:
            self._row_clicked(None, self.notificationRow)
        elif key == ProfileActionsView.KEY_SHARE:
            from onegram.emulation.android_content import Intent
            peer = self.getMessagesController().getUser(self.userId) if self.userId else self.currentChat
            if peer.username:
                intent = Intent(Intent.ACTION_SEND)
                intent.setType('text/plain')
                intent.putExtra(Intent.EXTRA_TEXT, 'https://t.me/' + peer.username)
                self.getParentActivity().startActivity(intent)

    @staticmethod
    @signature('org.telegram.ui.ProfileActivity', 'android.content.Context', 'long', 'android.view.View', 'int', 'float', 'float', returns='void')
    def onProfileItemClick(activity, context, dialog_id, view, position, x, y):
        if context is not None and dialog_id == activity.getDialogId():
            activity.listView.stopScroll()
            activity._row_clicked(view, position)

    def _row_clicked(self, view, position):
        if self.membersStartRow <= position < self.membersEndRow:
            from onegram.native import native_views
            participant = self.chatInfo.participants.participants[position - self.membersStartRow]
            if native_views.available():
                ui_bridge.port().open_user_profile(participant.user_id)
            else:
                self.presentFragment(ProfileActivity.of(participant.user_id))
        elif position == self.sendMessageRow:
            self._action_clicked(ProfileActionsView.KEY_MESSAGE)
        elif position == self.usernameRow:
            from onegram.emulation.telegram_messenger import AndroidUtilities
            peer = self.getMessagesController().getUser(self.userId) if self.userId else self.currentChat
            AndroidUtilities.addToClipboard('@' + peer.username)
        elif position == self.phoneRow:
            from onegram.emulation.android_content import Intent
            from onegram.emulation.android_net import Uri
            user = self.getMessagesController().getUser(self.userId)
            self.getParentActivity().startActivity(Intent(Intent.ACTION_DIAL, Uri.parse('tel:+' + user.phone)))
        elif position in (self.bioRow, self.userInfoRow, self.channelInfoRow) and view is not None:
            view.onClick()
        elif position == self.notificationRow:
            if self._controller is not None:
                ui_bridge.port().profile_notifications(self._controller)
                return
            from onegram.emulation.telegram_alert import AlertDialog
            preferences = self.getMessagesController().getNotificationsSettings()
            key = 'notify2_' + str(self.getDialogId())
            muted = preferences.getInt(key, 0) == 2
            def change(dialog, which):
                self.getNotificationsController().setDialogNotificationsSettings(self.getDialogId(), self.topicId, -1 if muted else 3)
                self.actionsView.setNotifications(muted)
            builder = AlertDialog.Builder(self.getContext())
            builder.setTitle(LocaleController.getString(R.string.Notifications))
            builder.setMessage(LocaleController.getString(R.string.UnmuteNotifications if muted else R.string.MuteNotifications))
            builder.setPositiveButton(LocaleController.getString(R.string.OK), change)
            builder.setNegativeButton(LocaleController.getString(R.string.Cancel), None)
            self.showDialog(builder.create())

    def didReceivedNotification(self, identifier, account, *arguments):
        from onegram.emulation.telegram_messenger import NotificationCenter
        if identifier == NotificationCenter.userInfoDidLoad and int(arguments[0]) == self.userId:
            self.userInfo = self.getMessagesController().getUserFull(self.userId)
        elif identifier == NotificationCenter.chatInfoDidLoad and arguments[0].id == self.chatId:
            self.chatInfo = arguments[0]
        elif identifier != NotificationCenter.updateInterfaces:
            return
        self.updateProfileData(True)

    def onResume(self):
        BridgedFragment.onResume(self)

    def onPause(self):
        BridgedFragment.onPause(self)

    def onBecomeFullyVisible(self):
        BridgedFragment.onBecomeFullyVisible(self)

    def onBecomeFullyHidden(self):
        BridgedFragment.onBecomeFullyHidden(self)

    def onTransitionAnimationStart(self, is_open, backward):
        BridgedFragment.onTransitionAnimationStart(self, is_open, backward)

    def onTransitionAnimationEnd(self, is_open, backward):
        BridgedFragment.onTransitionAnimationEnd(self, is_open, backward)

    def onFragmentDestroy(self):
        from onegram.emulation.telegram_messenger import NotificationCenter
        center = NotificationCenter.getInstance(self.currentAccount)
        for identifier in (NotificationCenter.userInfoDidLoad, NotificationCenter.chatInfoDidLoad, NotificationCenter.updateInterfaces):
            center.removeObserver(self, identifier)
        BridgedFragment.onFragmentDestroy(self)

    def getTopicId(self):
        return self.topicId

    def getDialogId(self):
        if self.dialogId != 0:
            return self.dialogId
        if self.userId != 0:
            return self.userId
        return -self.chatId

    def isSettings(self):
        return self.imageUpdater is not None and not self.myProfile

    def isChat(self):
        return self.chatId != 0

    def getCurrentChat(self):
        return self.currentChat

    def getChatInfo(self):
        return self.chatInfo

    def getUserInfo(self):
        return self.userInfo

    def isFragmentOpened(self):
        return self._created and not self.isFinished

    def getListView(self):
        return self.listView

    def setChatInfo(self, value):
        self.chatInfo = value
        if value is not None and value.migrated_from_chat_id != 0 and self.mergeDialogId == 0:
            self.mergeDialogId = -value.migrated_from_chat_id
        self.updateProfileData(False)

    def setUserInfo(self, value, *arguments):
        self.userInfo = value
        self.updateProfileData(False)


ProfileActivity.TopView = TopView
ProfileActivity.AvatarImageView = AvatarImageView
ProfileActivity.ListAdapter = ListAdapter

for _profile_class in (ProfileActivity, TopView, AvatarImageView, ListAdapter, RecyclerListView, SharedMediaLayout, AboutLinkCell, TextDetailCell, ProfileActionsView):
    ui_bridge.register_interest_class(_profile_class, ui_bridge.INTEREST_PROFILE)
