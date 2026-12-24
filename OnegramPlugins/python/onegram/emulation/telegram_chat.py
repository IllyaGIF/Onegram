import threading
import weakref

from onegram import sink, ui_bridge
from onegram.emulation.android_view import Gravity, MarginLayoutParams, MeasureSpec, View, ViewGroup
from onegram.emulation.android_widget import FrameLayout
from onegram.emulation.telegram_components import ChatAvatarContainer, LayoutHelper
from onegram.emulation.telegram_native_fragment import ActivityView, BridgedFragment, open_dialog_screen
from onegram.emulation.telegram_ui import BaseFragment, launch_activity
from onegram.jcollections import ArrayList
from onegram.jvm import JavaObject, java_class, java_interface, signature, variants

_input_lock = threading.RLock()
_input_observers = weakref.WeakSet()


def dispatch_input_text(payload):
    from onegram import lifecycle, scope, sink
    from onegram.emulation.android_text import SpannableStringBuilder
    from onegram.emulation.java_lang_core import utf16
    controller = payload.get('controller')
    if controller is None:
        return
    identity = ui_bridge.port().native_identity(controller)
    text = str(payload.get('text') or '')
    with _input_lock:
        observers = [view for view in _input_observers if view._controller() is not None and
                     ui_bridge.port().native_identity(view._controller()) == identity]
    for view in observers:
        with _input_lock:
            previous = view._last_input_text
            view._last_input_text = text
            watchers = tuple(view._text_watchers)
        if previous == text:
            continue
        old_units = utf16(previous)
        new_units = utf16(text)
        start = 0
        while start < min(len(old_units), len(new_units)) and old_units[start] == new_units[start]:
            start += 1
        ending = 0
        while ending < min(len(old_units), len(new_units)) - start and old_units[-ending - 1] == new_units[-ending - 1]:
            ending += 1
        before = len(old_units) - start - ending
        count = len(new_units) - start - ending
        for watcher, token in watchers:
            if not lifecycle.active(token):
                continue
            with _input_lock:
                if not any(current is watcher for current, _ in view._text_watchers):
                    continue
            try:
                with scope.plugin(lifecycle.owner(token)):
                    watcher.beforeTextChanged(previous, start, before, count)
                    watcher.onTextChanged(text, start, before, count)
                    watcher.afterTextChanged(SpannableStringBuilder(text))
            except Exception:
                sink.report_exception('ChatActivityEnterView text watcher')
    activity = ui_bridge.activity_for(controller)
    enter_view = getattr(activity, 'chatActivityEnterView', None)
    if enter_view is not None and ui_bridge.wants(ui_bridge.INTEREST_INPUT_PANEL):
        enter_view.checkSendButton(True)


def _release_input_watchers(record):
    from onegram import lifecycle
    with _input_lock:
        for view in tuple(_input_observers):
            view._text_watchers = [(watcher, token) for watcher, token in view._text_watchers
                                   if not lifecycle.belongs(token, record)]
            if not view._text_watchers:
                _input_observers.discard(view)


from onegram import lifecycle as _input_lifecycle
_input_lifecycle.on_release(_release_input_watchers)


@java_interface('org.telegram.ui.Components.SizeNotifierFrameLayout$SizeNotifierFrameLayoutDelegate')
class SizeNotifierFrameLayoutDelegate(JavaObject):
    def onSizeChanged(self, keyboard_height, is_width_greater):
        pass


@java_class('org.telegram.ui.Components.SizeNotifierFrameLayout')
class SizeNotifierFrameLayout(FrameLayout):
    __java_instance_fields__ = {
        'keyboardHeight': 'int',
        'parentLayout': 'org.telegram.ui.ActionBar.INavigationLayout',
        'delegate': 'org.telegram.ui.Components.SizeNotifierFrameLayout$SizeNotifierFrameLayoutDelegate',
        'backgroundDrawable': 'android.graphics.drawable.Drawable',
        'occupyStatusBar': 'boolean',
    }

    def _init(self, context, parent_layout):
        FrameLayout.__init__(self, context)
        self.setWillNotDraw(False)
        self.parentLayout = parent_layout
        self.keyboardHeight = 0
        self.delegate = None
        self.backgroundDrawable = None
        self.occupyStatusBar = True
        self._last_size = None

    @signature('android.content.Context')
    def _init_context(self, context):
        SizeNotifierFrameLayout._init(self, context, None)

    @signature('android.content.Context', 'org.telegram.ui.ActionBar.INavigationLayout')
    def _init_layout(self, context, layout):
        SizeNotifierFrameLayout._init(self, context, layout)

    def __init__(self, context, *arguments):
        SizeNotifierFrameLayout._init(self, context, arguments[0] if arguments else None)

    __init__.__java_variants__ = [_init_context, _init_layout]

    def setDelegate(self, delegate):
        self.delegate = delegate

    def getKeyboardHeight(self):
        return self.keyboardHeight

    def measureKeyboardHeight(self):
        from onegram.native import native_views
        self.keyboardHeight = int(native_views.keyboard_height_px()) if native_views.available() else 0
        return self.keyboardHeight

    def getHeightWithKeyboard(self):
        return self.keyboardHeight + self.getMeasuredHeight()

    def notifyHeightChanged(self):
        delegate = self.delegate
        if delegate is None:
            return
        self.measureKeyboardHeight()
        delegate.onSizeChanged(self.keyboardHeight, self.getMeasuredWidth() > self.getMeasuredHeight())

    def setBackgroundImage(self, drawable, motion):
        self.backgroundDrawable = drawable
        self.invalidate()

    def getBackgroundImage(self):
        return self.backgroundDrawable

    def setOccupyStatusBar(self, value):
        self.occupyStatusBar = bool(value)

    def onLayout(self, changed, left, top, right, bottom):
        FrameLayout.onLayout(self, changed, left, top, right, bottom)
        size = (right - left, bottom - top)
        if size != self._last_size:
            self._last_size = size
            self.notifyHeightChanged()


@java_class('org.telegram.ui.ChatActivity$ChatActivityFragmentView')
class ChatActivityFragmentView(SizeNotifierFrameLayout, ActivityView):
    def __init__(self, context, parent_layout):
        SizeNotifierFrameLayout.__init__(self, context, parent_layout)

    def onViewAdded(self, child):
        SizeNotifierFrameLayout.onViewAdded(self, child)
        self._plugin_child_added(child)


@java_class('org.telegram.ui.ChatActivity$ChatListRecyclerView')
class ChatListRecyclerView(ViewGroup, ActivityView):
    _native_external = True
    SCROLL_STATE_IDLE = 0

    def __init__(self, context, resources_provider):
        ViewGroup.__init__(self, context)
        self.resourcesProvider = resources_provider
        self._positions = weakref.WeakKeyDictionary()
        self._sync_pending = False
        self._sync_lock = threading.Lock()

    def generateDefaultLayoutParams(self):
        return MarginLayoutParams(MarginLayoutParams.MATCH_PARENT, MarginLayoutParams.WRAP_CONTENT)

    def _populate(self):
        activity = self._activity()
        if activity is not None:
            activity._populate_cells()

    def getChildCount(self):
        self._populate()
        return ViewGroup.getChildCount(self)

    def getChildAt(self, index):
        self._populate()
        return ViewGroup.getChildAt(self, index)

    def getChildAdapterPosition(self, child):
        return self._positions.get(child, -1)

    def getChildLayoutPosition(self, child):
        return self._positions.get(child, -1)

    def getScrollState(self):
        return ChatListRecyclerView.SCROLL_STATE_IDLE

    def scrollToPosition(self, position):
        activity = self._activity()
        if activity is None:
            return
        messages = activity.messages
        if 0 <= position < messages.size():
            activity._scroll_to(messages.get(position).getId(), False)

    def smoothScrollToPosition(self, position):
        activity = self._activity()
        if activity is None:
            return
        messages = activity.messages
        if 0 <= position < messages.size():
            activity._scroll_to(messages.get(position).getId(), True)

    def scrollBy(self, dx, dy):
        activity = self._activity()
        if activity is not None:
            activity._scroll_by(dx, dy, False)

    def smoothScrollBy(self, dx, dy, *arguments):
        activity = self._activity()
        if activity is not None:
            activity._scroll_by(dx, dy, True)

    def invalidateItemDecorations(self):
        self.requestLayout()

    def requestLayout(self):
        ViewGroup.requestLayout(self)
        self._schedule_sync()

    def onMeasure(self, width_spec, height_spec):
        self.setMeasuredDimension(MeasureSpec.getSize(width_spec), MeasureSpec.getSize(height_spec))
        for child in list(self._children):
            self._measure_cell(child)

    def onLayout(self, changed, left, top, right, bottom):
        for child in list(self._children):
            self._layout_cell(child)

    def _measure_cell(self, cell):
        layout = cell._native_layout
        width = layout['width'] if layout is not None else self.getMeasuredWidth()
        params = cell.getLayoutParams()
        if params is not None and params.height >= 0:
            height_spec = MeasureSpec.makeMeasureSpec(params.height, MeasureSpec.EXACTLY)
        else:
            height_spec = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)
        cell.measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY), height_spec)

    def _layout_cell(self, cell):
        layout = cell._native_layout
        if layout is None:
            return
        params = cell.getLayoutParams()
        top = layout['top'] + (params.topMargin if isinstance(params, MarginLayoutParams) else 0)
        cell.layout(0, top, cell.getMeasuredWidth(), top + cell.getMeasuredHeight())

    def _extent(self, cell):
        params = cell.getLayoutParams()
        margins = params.topMargin + params.bottomMargin if isinstance(params, MarginLayoutParams) else 0
        return max(0, cell.getMeasuredHeight() + margins)

    def _attach_cell(self, cell, position):
        self._positions[cell] = int(position)
        if cell.getParent() is not self:
            if cell.getParent() is not None:
                cell.getParent().removeView(cell)
            self.addView(cell)
        self._sort_children()

    def _detach_cell(self, cell):
        self._positions.pop(cell, None)
        if cell.getParent() is self:
            self.removeView(cell)

    def _sort_children(self):
        positions = self._positions
        self._children.sort(key=lambda child: positions.get(child, -1))

    def _schedule_sync(self):
        activity = self._activity()
        if activity is None:
            return
        with self._sync_lock:
            if self._sync_pending:
                return
            self._sync_pending = True

        def run():
            with self._sync_lock:
                self._sync_pending = False
            current = self._activity()
            if current is not None:
                current._sync_cells()
        ui_bridge.port().post_to_main(run)


@java_interface('org.telegram.ui.Components.ChatActivityEnterView$ChatActivityEnterViewDelegate')
class ChatActivityEnterViewDelegate(JavaObject):
    def onMessageSend(self, message, notify, schedule_date, schedule_repeat_period, pay_stars):
        pass

    def needSendTyping(self):
        pass

    def onTextChanged(self, text, big_change, from_draft):
        pass

    def onTextSelectionChanged(self, start, end):
        pass

    def onTextSpansChanged(self, text):
        pass

    def onAttachButtonHidden(self):
        pass

    def onAttachButtonShow(self):
        pass

    def onWindowSizeChanged(self, size):
        pass

    def onStickersTab(self, opened):
        pass

    def onMessageEditEnd(self, loading):
        pass

    def didPressAttachButton(self):
        pass

    def needStartRecordVideo(self, state, notify, schedule_date, schedule_repeat_period, ttl, effect_id, pay_stars):
        pass

    def needChangeVideoPreviewState(self, state, seek_progress):
        pass

    def onSwitchRecordMode(self, video):
        pass

    def onPreAudioVideoRecord(self):
        pass

    def needStartRecordAudio(self, state):
        pass

    def needShowMediaBanHint(self):
        pass

    def onStickersExpandedChange(self):
        pass

    def onUpdateSlowModeButton(self, button, show, time):
        pass

    def onKeyboardRequested(self):
        pass


@java_class('org.telegram.ui.Components.ChatActivityEnterView')
class ChatActivityEnterView(FrameLayout):
    _native_external = True
    __java_instance_fields__ = {
        'parentActivity': 'android.app.Activity',
        'parentFragment': 'org.telegram.ui.ChatActivity',
        'sizeNotifierLayout': 'org.telegram.ui.Components.SizeNotifierFrameLayout',
        'resourcesProvider': 'org.telegram.ui.ActionBar.Theme$ResourcesProvider',
        'delegate': 'org.telegram.ui.Components.ChatActivityEnterView$ChatActivityEnterViewDelegate',
        'currentAccount': 'int',
        'dialog_id': 'long',
        'isChat': 'boolean',
        'replyingMessageObject': 'org.telegram.messenger.MessageObject',
        'replyingQuote': 'org.telegram.ui.ChatActivity$ReplyQuote',
        'replyingTopMessage': 'org.telegram.messenger.MessageObject',
        'editingMessageObject': 'org.telegram.messenger.MessageObject',
        'keyboardVisible': 'boolean',
    }

    def _init(self, context, parent, fragment, is_chat, resources_provider):
        FrameLayout.__init__(self, context)
        self.parentActivity = context
        self.sizeNotifierLayout = parent
        self.parentFragment = fragment
        self.isChat = bool(is_chat)
        self.resourcesProvider = resources_provider
        self.delegate = None
        self.currentAccount = fragment.getCurrentAccount() if fragment is not None else 0
        self.dialog_id = 0
        self.replyingMessageObject = None
        self.replyingQuote = None
        self.replyingTopMessage = None
        self.editingMessageObject = None
        self.keyboardVisible = False
        self._send_button_visible = False
        self._edit_field = None
        self._text_watchers = []
        self._last_input_text = ''

    @signature('android.app.Activity', 'org.telegram.ui.Components.SizeNotifierFrameLayout', 'org.telegram.ui.ChatActivity', 'boolean')
    def _init_default(self, context, parent, fragment, is_chat):
        ChatActivityEnterView._init(self, context, parent, fragment, is_chat, None)

    @signature('android.app.Activity', 'org.telegram.ui.Components.SizeNotifierFrameLayout', 'org.telegram.ui.ChatActivity', 'boolean', 'org.telegram.ui.ActionBar.Theme$ResourcesProvider')
    def _init_themed(self, context, parent, fragment, is_chat, resources_provider):
        ChatActivityEnterView._init(self, context, parent, fragment, is_chat, resources_provider)

    def __init__(self, context, parent, fragment, is_chat, *arguments):
        ChatActivityEnterView._init(self, context, parent, fragment, is_chat, arguments[0] if arguments else None)

    __init__.__java_variants__ = [_init_default, _init_themed]

    def _controller(self):
        fragment = self.parentFragment
        return fragment._controller if fragment is not None else None

    def setDelegate(self, chat_activity_enter_view_delegate):
        self.delegate = chat_activity_enter_view_delegate

    def addTextChangedListener(self, watcher):
        if watcher is None:
            return
        from onegram import lifecycle, sdk_ui
        with _input_lock:
            if any(current is watcher for current, _ in self._text_watchers):
                return
            if not self._text_watchers:
                self._last_input_text = str(self.getFieldText() or '')
            self._text_watchers.append((watcher, lifecycle.capture()))
            _input_observers.add(self)
        sdk_ui.retain_interest(sdk_ui.INTEREST_COMPAT_INPUT)

    def removeTextChangedListener(self, watcher):
        with _input_lock:
            self._text_watchers = [(current, token) for current, token in self._text_watchers if current is not watcher]
            if not self._text_watchers:
                _input_observers.discard(self)

    def _remove_input_watchers(self):
        with _input_lock:
            self._text_watchers.clear()
            _input_observers.discard(self)

    def getEditField(self):
        if self._edit_field is None:
            from onegram.emulation.telegram_chat_input import ChatInputField
            self._edit_field = ChatInputField(self)
        return self._edit_field

    @property
    def messageEditText(self):
        return self.getEditField()

    def setDialogId(self, id, account):
        self.dialog_id = int(id)
        self.currentAccount = int(account)

    def getFieldText(self):
        controller = self._controller()
        if controller is None:
            return None
        port = ui_bridge.port()
        text = port.input_text(controller)
        return text if text else None

    @signature('java.lang.CharSequence')
    def _set_field_text(self, text):
        self.setFieldText(text, True, False)

    @signature('java.lang.CharSequence', 'boolean')
    def _set_field_text_ignore(self, text, ignore_change):
        self.setFieldText(text, ignore_change, False)

    @signature('java.lang.CharSequence', 'boolean', 'boolean')
    def _set_field_text_draft(self, text, ignore_change, from_draft):
        controller = self._controller()
        if controller is None:
            return
        value = '' if text is None else str(text)
        port = ui_bridge.port()
        port.post_to_main(lambda: port.set_input_text(controller, value))
        delegate = self.delegate
        if not ignore_change and delegate is not None:
            delegate.onTextChanged(value, True, bool(from_draft))

    setFieldText = variants(_set_field_text, _set_field_text_ignore, _set_field_text_draft)

    def hasText(self):
        text = self.getFieldText()
        return text is not None and len(str(text)) > 0

    def getReplyingMessageObject(self):
        return self.replyingMessageObject

    @signature('org.telegram.messenger.MessageObject', 'org.telegram.ui.ChatActivity$ReplyQuote', 'org.telegram.messenger.MessageObject', returns='void')
    def setReplyingMessageObject(self, message_object, quote, top_message):
        self.replyingMessageObject = message_object
        self.replyingQuote = quote
        self.replyingTopMessage = top_message

    @signature('boolean', returns='void')
    def checkSendButton(self, animated):
        self._send_button_visible = self.hasText()

    def isSendButtonVisible(self):
        return self._send_button_visible

    def getEditingMessageObject(self):
        return self.editingMessageObject

    def isEditingMessage(self):
        return self.editingMessageObject is not None

    def openKeyboard(self):
        controller = self._controller()
        if controller is not None:
            port = ui_bridge.port()
            port.post_to_main(lambda: port.open_keyboard(controller))

    def closeKeyboard(self):
        controller = self._controller()
        if controller is not None:
            port = ui_bridge.port()
            port.post_to_main(lambda: port.close_keyboard(controller))

    def isKeyboardVisible(self):
        controller = self._controller()
        if controller is None:
            return False
        port = ui_bridge.port()
        return bool(port.keyboard_visible(controller))

    def onMeasure(self, width_spec, height_spec):
        controller = self._controller()
        height = 0
        if controller is not None:
            port = ui_bridge.port()
            frame = port.input_frame(controller)
            height = int(round(frame[3] * port.scale()))
        self.setMeasuredDimension(MeasureSpec.getSize(width_spec), height)


@java_class('org.telegram.ui.ChatActivity')
class ChatActivity(BridgedFragment):
    MODE_DEFAULT = 0
    MODE_SCHEDULED = 1
    MODE_PINNED = 2
    MODE_SAVED = 3
    MODE_QUICK_REPLIES = 5
    MODE_EDIT_BUSINESS_LINK = 6
    MODE_SEARCH = 7
    MODE_SUGGESTIONS = 8
    MODE_WELCOME_MESSAGES = 9

    __java_instance_fields__ = {
        'dialog_id': 'long',
        'currentUser': 'org.telegram.tgnet.TLRPC$User',
        'currentChat': 'org.telegram.tgnet.TLRPC$Chat',
        'currentEncryptedChat': 'org.telegram.tgnet.TLRPC$EncryptedChat',
        'chatInfo': 'org.telegram.tgnet.TLRPC$ChatFull',
        'userInfo': 'org.telegram.tgnet.TLRPC$UserFull',
        'chatMode': 'int',
        'dialogFolderId': 'int',
        'dialogFilterId': 'int',
        'startLoadFromMessageId': 'int',
        'inlineReturn': 'long',
        'quickReplyShortcut': 'java.lang.String',
        'threadMessageId': 'long',
        'threadMessageObject': 'org.telegram.messenger.MessageObject',
        'isTopic': 'boolean',
        'replyingMessageObject': 'org.telegram.messenger.MessageObject',
        'editingMessageObject': 'org.telegram.messenger.MessageObject',
        'selectedObject': 'org.telegram.messenger.MessageObject',
        'searching': 'boolean',
        'contentView': 'org.telegram.ui.ChatActivity$ChatActivityFragmentView',
        'chatListView': 'org.telegram.ui.ChatActivity$ChatListRecyclerView',
        'chatActivityEnterView': 'org.telegram.ui.Components.ChatActivityEnterView',
        'avatarContainer': 'org.telegram.ui.Components.ChatAvatarContainer',
        'messages': 'java.util.ArrayList',
        'messagesDict': 'android.util.SparseArray[]',
        'selectedMessagesIds': 'android.util.SparseArray[]',
        'groupedMessagesMap': 'androidx.collection.LongSparseArray',
        'themeDelegate': 'org.telegram.ui.ActionBar.Theme$ResourcesProvider',
    }

    @signature('android.os.Bundle')
    def __init__(self, args):
        from onegram.emulation.android_util import LongSparseArray, SparseArray
        BridgedFragment.__init__(self, args)
        self.dialog_id = 0
        self.currentUser = None
        self.currentChat = None
        self.currentEncryptedChat = None
        self.chatInfo = None
        self.userInfo = None
        self.chatMode = 0
        self.dialogFolderId = 0
        self.dialogFilterId = 0
        self.startLoadFromMessageId = 0
        self.inlineReturn = 0
        self.quickReplyShortcut = None
        self.threadMessageId = 0
        self.threadMessageObject = None
        self.isTopic = False
        self.replyingMessageObject = None
        self.editingMessageObject = None
        self.selectedObject = None
        self.searching = False
        self.contentView = None
        self.chatListView = None
        self.chatActivityEnterView = None
        self.avatarContainer = None
        self.messagesDict = [SparseArray(), SparseArray()]
        self.selectedMessagesIds = [SparseArray(), SparseArray()]
        self._native_selecting = False
        self.groupedMessagesMap = LongSparseArray()
        self.themeDelegate = None
        self._messages = ArrayList()
        self._native_messages = {}
        self._cells = {}
        self._populated = False

    def _native_screen(self):
        from onegram.emulation.telegram_messages import DialogObject
        arguments = self.arguments
        if arguments is None or self._controller is not None:
            return None
        user_id = arguments.getLong('user_id', 0)
        chat_id = arguments.getLong('chat_id', 0)
        encrypted_id = arguments.getInt('enc_id', 0)
        dialog_id = -chat_id if chat_id else user_id
        if not dialog_id and encrypted_id:
            dialog_id = DialogObject.makeEncryptedDialogId(encrypted_id)
        if not dialog_id:
            return None
        message_id = arguments.getInt('message_id', 0)
        if encrypted_id:
            return lambda: ui_bridge.port().open_conversation(dialog_id, message_id)
        return lambda: open_dialog_screen(dialog_id, message_id)

    @classmethod
    def _attach_native(cls, controller):
        from onegram.emulation.android_os import Bundle
        from onegram.emulation.telegram_messages import DialogObject
        port = ui_bridge.port()
        dialog_id = port.dialog_id(controller)
        if not dialog_id:
            return None
        arguments = Bundle()
        if DialogObject.isEncryptedDialog(dialog_id):
            arguments.putInt('enc_id', DialogObject.getEncryptedChatId(dialog_id))
        elif dialog_id > 0:
            arguments.putLong('user_id', dialog_id)
        else:
            arguments.putLong('chat_id', -dialog_id)
        activity = cls(arguments)
        activity._bind_controller(controller)
        return activity

    @property
    def messages(self):
        self._sync_messages()
        return self._messages

    @messages.setter
    def messages(self, value):
        self._messages = value

    def onFragmentCreate(self):
        from onegram.emulation.telegram_messages import DialogObject
        arguments = self.arguments
        chat_id = arguments.getLong('chat_id', 0)
        user_id = arguments.getLong('user_id', 0)
        enc_id = arguments.getInt('enc_id', 0)
        self.dialogFolderId = arguments.getInt('dialog_folder_id', 0)
        self.dialogFilterId = arguments.getInt('dialog_filter_id', 0)
        self.chatMode = arguments.getInt('chatMode', 0)
        self.quickReplyShortcut = arguments.getString('quick_reply', None)
        self.inlineReturn = arguments.getLong('inline_return', 0)
        self.startLoadFromMessageId = arguments.getInt('message_id', 0)
        controller = self.getMessagesController()
        if chat_id != 0:
            self.currentChat = controller.getChat(chat_id)
            if self.currentChat is None:
                return False
            self.dialog_id = -chat_id
        elif user_id != 0:
            self.currentUser = controller.getUser(user_id)
            if self.currentUser is None:
                return False
            self.dialog_id = user_id
        elif enc_id != 0:
            self.currentEncryptedChat = controller.getEncryptedChat(enc_id)
            if self.currentEncryptedChat is None:
                return False
            self.currentUser = controller.getUser(self.currentEncryptedChat.user_id)
            if self.currentUser is None:
                return False
            self.dialog_id = DialogObject.makeEncryptedDialogId(enc_id)
        else:
            return False
        if self.currentUser is not None:
            self.userInfo = controller.getUserFull(self.currentUser.id)
        if self.currentChat is not None:
            self.chatInfo = controller.getChatFull(self.currentChat.id)
        return BaseFragment.onFragmentCreate(self)

    @signature('android.content.Context', returns='android.view.View')
    def createView(self, context):
        if self.actionBar is None:
            self.actionBar = self.createActionBar(context)
            self.actionBar._fragment = weakref.ref(self)
        self.contentView = ChatActivityFragmentView(context, self.parentLayout)
        self.contentView._set_activity(self)
        self.fragmentView = self.contentView
        self.chatListView = ChatListRecyclerView(context, self.themeDelegate)
        self.chatListView._set_activity(self)
        self.contentView.addView(self.chatListView, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.MATCH_PARENT))
        self.chatActivityEnterView = ChatActivityEnterView(self.getParentActivity(), self.contentView, self, True, self.themeDelegate)
        self.chatActivityEnterView.setDialogId(self.dialog_id, self.currentAccount)
        self.contentView.addView(self.chatActivityEnterView, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT, Gravity.LEFT | Gravity.BOTTOM))
        self.avatarContainer = ChatAvatarContainer(context, self, self.currentEncryptedChat is not None)
        self.updateTitle(False)
        return self.fragmentView

    @signature('boolean', returns='void')
    def updateTitle(self, animated):
        from onegram.emulation.telegram_messages import UserObject
        from onegram.emulation.telegram_messenger import LocaleController
        if self.chatMode == self.MODE_QUICK_REPLIES:
            title = self.quickReplyShortcut or ''
        elif self.chatMode == self.MODE_SAVED:
            peer = self.getMessagesController().getUser(self.threadMessageId) if self.threadMessageId > 0 else self.getMessagesController().getChat(-self.threadMessageId)
            title = UserObject.getUserName(peer) if self.threadMessageId > 0 and peer is not None else peer.title if peer is not None else ''
        elif self.currentChat is not None:
            title = self.currentChat.title or ''
        elif self.currentUser is not None:
            title = LocaleController.getString('SavedMessages') if UserObject.isUserSelf(self.currentUser) else UserObject.getUserName(self.currentUser)
        else:
            title = ''
        if self.avatarContainer is not None:
            self.avatarContainer.setTitle(title)
        if self.actionBar is not None:
            self.actionBar.setTitle(title)

    def onResume(self):
        BaseFragment.onResume(self)
        self.updateTitle(False)

    def onPause(self):
        BaseFragment.onPause(self)

    def onBecomeFullyVisible(self):
        BaseFragment.onBecomeFullyVisible(self)

    def onBecomeFullyHidden(self):
        BaseFragment.onBecomeFullyHidden(self)

    def onTransitionAnimationStart(self, is_open, backward):
        BaseFragment.onTransitionAnimationStart(self, is_open, backward)

    def onTransitionAnimationEnd(self, is_open, backward):
        BaseFragment.onTransitionAnimationEnd(self, is_open, backward)

    def onFragmentDestroy(self):
        BaseFragment.onFragmentDestroy(self)

    def getDialogId(self):
        return self.dialog_id

    def getDialogFolderId(self):
        return self.dialogFolderId

    def getDialogFilterId(self):
        return self.dialogFilterId

    def getCurrentUser(self):
        return self.currentUser

    def getCurrentChat(self):
        return self.currentChat

    def getCurrentEncryptedChat(self):
        return self.currentEncryptedChat

    def getCurrentChatInfo(self):
        return self.chatInfo

    def getCurrentUserInfo(self):
        return self.userInfo

    def getChatMode(self):
        return self.chatMode

    def isInScheduleMode(self):
        return self.chatMode == ChatActivity.MODE_SCHEDULED

    def getThreadMessage(self):
        return self.threadMessageObject

    def getThreadId(self):
        return self.threadMessageId

    def getTopicId(self):
        if self.isTopic or self.chatMode in (ChatActivity.MODE_SAVED, ChatActivity.MODE_QUICK_REPLIES, ChatActivity.MODE_SUGGESTIONS):
            return self.threadMessageId
        return 0

    def getInlineReturn(self):
        return self.inlineReturn

    def getReplyMessage(self):
        return self.replyingMessageObject

    def getChatActivityEnterView(self):
        return self.chatActivityEnterView

    def getChatListView(self):
        return self.chatListView

    def _selection_index(self, message_object):
        return 0 if message_object.getDialogId() == self.dialog_id else 1

    def _is_selected(self, message_object):
        return self.selectedMessagesIds[self._selection_index(message_object)].indexOfKey(message_object.getId()) >= 0

    def _selected_count(self):
        return sum(selected.size() for selected in self.selectedMessagesIds)

    @signature('org.telegram.messenger.MessageObject', 'boolean', returns='void')
    def _toggle_selected(self, message_object, outside):
        self.addToSelectedMessages(message_object, outside, True)

    @signature('org.telegram.messenger.MessageObject', 'boolean', 'boolean', returns='void')
    def _toggle_selected_last(self, message_object, outside, last):
        if message_object is None:
            return
        selected = self.selectedMessagesIds[self._selection_index(message_object)]
        message_id = message_object.getId()
        present = selected.indexOfKey(message_id) >= 0
        if present:
            selected.remove(message_id)
        elif self._selected_count() < 100:
            selected.put(message_id, message_object)
        else:
            return
        if not self._native_selecting:
            self._select_native(message_object, not present)
        if last:
            self.updateActionModeTitle()

    addToSelectedMessages = variants(_toggle_selected, _toggle_selected_last)

    def _select_native(self, message_object, selected):
        from onegram.emulation import telegram_core
        controller = self._controller
        if controller is None:
            return
        port = ui_bridge.port()
        message_id = message_object.getId()
        peer_id = telegram_core.peer_id_for_dialog(message_object.getDialogId())
        port.post_to_main(lambda: port.set_message_selected(controller, message_id, peer_id, selected))

    def _native_selection(self, message_object, selected):
        if self._is_selected(message_object) == selected:
            return
        self._native_selecting = True
        try:
            self.addToSelectedMessages(message_object, False, True)
        finally:
            self._native_selecting = False
        if self._is_selected(message_object) != selected:
            self._select_native(message_object, not selected)

    def _native_selection_end(self):
        self._native_selecting = True
        try:
            self.hideActionMode()
        finally:
            self._native_selecting = False

    @signature(returns='void')
    def hideActionMode(self):
        for selected in self.selectedMessagesIds:
            selected.clear()
        self.updateActionModeTitle()
        controller = self._controller
        if controller is not None and not self._native_selecting:
            port = ui_bridge.port()
            port.post_to_main(lambda: port.leave_selection(controller))

    @signature(returns='void')
    def updateActionModeTitle(self):
        if self.actionBar is not None:
            self.actionBar._action_mode_visible = self._selected_count() > 0

    @signature('android.view.View', 'boolean', 'float', 'float', returns='void')
    def processRowSelect(self, view, outside, touch_x, touch_y):
        message_object = view.getMessageObject() if hasattr(view, 'getMessageObject') else None
        if message_object is not None:
            self.addToSelectedMessages(message_object, outside)

    @signature(returns='void')
    def updateVisibleRows(self):
        self._sync_cells()

    @signature('java.lang.String', returns='void')
    def _open_hashtag(self, hashtag):
        self.openHashtagSearch(hashtag, False)

    @signature('java.lang.String', 'boolean', returns='void')
    def _open_hashtag_forced(self, hashtag, force):
        controller = self._controller
        if controller is not None and hashtag:
            port = ui_bridge.port()
            port.post_to_main(lambda: port.search_messages(controller, hashtag))

    openHashtagSearch = variants(_open_hashtag, _open_hashtag_forced)

    def getAvatarContainer(self):
        return self.avatarContainer

    @signature('int', 'boolean', returns='org.telegram.ui.Cells.BaseCell')
    def findMessageCell(self, id, visible_for_user):
        from onegram.emulation.telegram_chat_cells import BaseCell, ChatMessageCell
        list_view = self.chatListView
        if list_view is None:
            return None
        for index in range(list_view.getChildCount()):
            child = list_view.getChildAt(index)
            if not isinstance(child, ChatMessageCell):
                continue
            message_object = child.getMessageObject()
            if message_object is not None and message_object.getId() == id:
                if visible_for_user and (child.getY() + child.getMeasuredHeight() < 0 or child.getY() > list_view.getMeasuredHeight()):
                    return None
                return child if isinstance(child, BaseCell) else None
        return None

    scrollToMessageId = variants(
        signature('int', 'int', 'boolean', 'int', 'boolean', 'int')(lambda self, id, from_id, select, load_index, force, pinned: ChatActivity._scroll_to(self, id, True)),
        signature('int', 'int', 'boolean', 'int', 'boolean', 'int', 'java.lang.Integer', 'java.lang.Runnable')(lambda self, id, from_id, select, load_index, force, pinned, task_id, loading: ChatActivity._scroll_to(self, id, True)),
        signature('int', 'int', 'boolean', 'int', 'boolean', 'int', 'java.lang.Integer', 'byte[]', 'java.lang.Runnable')(lambda self, id, from_id, select, load_index, force, pinned, task_id, poll, loading: ChatActivity._scroll_to(self, id, True)),
    )

    def _scroll_to(self, message_id, animated):
        from onegram.emulation import telegram_core
        controller = self._controller
        if controller is None:
            return
        port = ui_bridge.port()
        peer = telegram_core.peer_id_for_dialog(self.dialog_id)
        port.post_to_main(lambda: port.scroll_to_message(controller, message_id, peer, animated))

    def _scroll_by(self, dx, dy, animated):
        controller = self._controller
        if controller is None:
            return
        port = ui_bridge.port()
        factor = port.scale()
        port.post_to_main(lambda: port.scroll_by(controller, dx / factor, dy / factor, animated))

    def _native_chat_header(self, payload):
        container = self.avatarContainer
        if container is None or not self._created:
            return None
        event = payload.get('event')
        if event == 'subtitle':
            return container._native_subtitle(payload.get('status'), payload.get('typing'))
        if event == 'avatar':
            return container._native_avatar_click()
        return None

    def _native_teardown(self):
        if self.chatActivityEnterView is not None:
            self.chatActivityEnterView._remove_input_watchers()
        for cell in list(self._cells.values()):
            if self.chatListView is not None:
                self.chatListView._detach_cell(cell)
            cell._unbind_native()
        self._cells.clear()

    def _sync_messages(self):
        controller = self._controller
        if controller is None:
            return
        port = ui_bridge.port()
        natives = port.conversation_messages(controller)
        ordered = []
        seen = set()
        for native in natives:
            message_object = self._message_object(native)
            if message_object is not None:
                ordered.append(message_object)
                seen.add(message_object.getId())
        for identity in [key for key, value in self._native_messages.items() if value[1].getId() not in seen]:
            message_object = self._native_messages.pop(identity)[1]
            self.messagesDict[0].remove(message_object.getId())
        current = self._messages
        if current.size() != len(ordered) or any(current.get(index) is not item for index, item in enumerate(ordered)):
            current.clear()
            current.addAll(ArrayList(ordered))

    def _message_object(self, native):
        from onegram.emulation.telegram_messages import MessageObject
        port = ui_bridge.port()
        identity = port.native_identity(native)
        cached = self._native_messages.get(identity)
        if cached is not None:
            return cached[1]
        message = port.message(native, self.dialog_id)
        if message is None:
            return None
        message_object = MessageObject(self.currentAccount, message, True, True)
        previous = self.messagesDict[0].get(message_object.getId())
        if previous is not None:
            for key in [key for key, value in self._native_messages.items() if value[1] is previous]:
                self._native_messages.pop(key)
        self._native_messages[identity] = (native, message_object)
        self.messagesDict[0].put(message_object.getId(), message_object)
        return message_object

    def _grouped_messages(self, message_object):
        from onegram.emulation.telegram_messages import GroupedMessages
        group_id = message_object.getGroupIdForUse()
        if not group_id:
            return None
        groups = self.groupedMessagesMap
        group = groups.get(group_id)
        if group is None:
            group = GroupedMessages()
            group.groupId = group_id
            groups.put(group_id, group)
        if not group.messages.contains(message_object):
            members = [item for item in group.messages.toArray() if item.getId() != message_object.getId()] + [message_object]
            members.sort(key=lambda item: -item.getId())
            group.messages.clear()
            group.messages.addAll(ArrayList(members))
            group.calculate()
        return group

    def _configure_message_cell(self, cell, message_object, group):
        from onegram.emulation.telegram_messages import ChatObject, UserObject
        chat = self.currentChat
        user = self.currentUser
        cell.isChat = chat is not None or UserObject.isUserSelf(user) or UserObject.isReplyUser(user) or self.chatMode == ChatActivity.MODE_SEARCH
        cell.isBot = user is not None and user.bot
        cell.isSavedChat = self.chatMode == ChatActivity.MODE_SAVED
        cell.isMegagroup = ChatObject.isChannel(chat) and bool(getattr(chat, 'megagroup', False))
        cell.isForum = ChatObject.isForum(chat)
        cell.isMonoForum = ChatObject.isMonoForum(chat)
        cell.isThreadChat = (self.threadMessageId != 0 or cell.isForum and self.isTopic) and not cell.isMonoForum
        cell.hasDiscussion = self.chatMode not in (ChatActivity.MODE_SCHEDULED, ChatActivity.MODE_WELCOME_MESSAGES) and ChatObject.isChannel(chat) \
            and bool(getattr(chat, 'has_link', False)) and not getattr(chat, 'megagroup', False)
        cell.linkedChatId = int(getattr(self.chatInfo, 'linked_chat_id', 0) or 0) if self.chatMode not in (ChatActivity.MODE_SCHEDULED, ChatActivity.MODE_WELCOME_MESSAGES) and self.chatInfo is not None else 0
        cell.isRepliesChat = UserObject.isReplyUser(user)
        cell.isPinnedChat = self.chatMode == ChatActivity.MODE_PINNED

    def _cell_for(self, native_cell):
        from onegram.emulation.telegram_chat_cells import ChatMessageCell
        port = ui_bridge.port()
        key = port.native_identity(native_cell)
        cell = self._cells.get(key)
        if cell is None:
            cell = ChatMessageCell(self.getContext() or launch_activity(), self.currentAccount, False, None, self.themeDelegate)
            cell.setLayoutParams(MarginLayoutParams(MarginLayoutParams.MATCH_PARENT, MarginLayoutParams.WRAP_CONTENT))
            self._cells[key] = cell
        return cell

    def _layout_payload(self, payload):
        factor = ui_bridge.port().scale()
        frame = payload.get('frame') or (0.0, 0.0, 0.0, 0.0)
        content = payload.get('contentFrame') or (0.0, 0.0, frame[2], frame[3])

        def px(value):
            return int(round(float(value) * factor))
        return {'top': px(frame[1]), 'width': px(frame[2]), 'height': px(payload.get('height', frame[3])),
                'content_left': px(content[0]), 'content_top': px(content[1]), 'content_width': px(content[2]), 'content_height': px(content[3])}

    def _native_bind_cell(self, payload):
        if not self._created or self.chatListView is None:
            return None
        message_object = self._message_object(payload['message'])
        if message_object is None:
            return None
        cell = self._cell_for(payload['cell'])
        list_view = self.chatListView
        if cell.getParent() is list_view and cell.getMessageObject() is not message_object:
            list_view._detach_cell(cell)
        cell._bind_native(payload['cell'], self._layout_payload(payload))
        group = self._grouped_messages(message_object)
        self._configure_message_cell(cell, message_object, group)
        collapse = int(payload.get('collapse', 0) or 0)
        pinned_top = bool(collapse & ui_bridge.COLLAPSE_TOP)
        pinned_bottom = bool(collapse & ui_bridge.COLLAPSE_BOTTOM)
        cell.setMessageObject(message_object, group, pinned_bottom, pinned_top, bool(payload.get('firstInChat', False)),
                              bool(payload.get('lastInChatList', False)))
        list_view._attach_cell(cell, int(payload.get('index', 0) or 0))
        list_view._measure_cell(cell)
        list_view._layout_cell(cell)
        return self._cell_state(cell)

    def _native_unbind_cell(self, payload):
        port = ui_bridge.port()
        cell = self._cells.get(port.native_identity(payload.get('cell')))
        if cell is None:
            return
        if self.chatListView is not None:
            self.chatListView._detach_cell(cell)
        cell._unbind_native()

    def _cell_state(self, cell):
        factor = ui_bridge.port().scale()
        layout = cell._native_layout
        extent = self.chatListView._extent(cell)
        native_height = layout['height'] if layout is not None else extent
        return {
            'alpha': float(cell.getAlpha()),
            'hidden': cell.getVisibility() != View.VISIBLE,
            'translationX': cell.getTranslationX() / factor,
            'translationY': cell.getTranslationY() / factor,
            'scaleX': float(cell.getScaleX()),
            'scaleY': float(cell.getScaleY()),
            'height': extent / factor if extent != native_height else -1.0,
        }

    def _sync_cells(self):
        controller = self._controller
        list_view = self.chatListView
        if controller is None or list_view is None:
            return
        port = ui_bridge.port()
        self._layout_view()
        for cell in list(list_view._children):
            native = cell._native
            if native is None:
                continue
            try:
                port.apply_cell_state(controller, native, self._cell_state(cell))
            except Exception:
                sink.report_exception('ChatMessageCell state')

    def _populate_cells(self):
        if self._populated or self._controller is None:
            return
        self._populated = True
        ui_bridge.demand(ui_bridge.INTEREST_MESSAGE_CELLS)


ChatActivity.ChatActivityFragmentView = ChatActivityFragmentView
ChatActivity.ChatListRecyclerView = ChatListRecyclerView

for _chat_class in (ChatActivity, ChatActivityFragmentView, ChatListRecyclerView):
    ui_bridge.register_interest_class(_chat_class, ui_bridge.INTEREST_CONVERSATION)
ui_bridge.register_interest_members(ChatActivityEnterView, ('setReplyingMessageObject', 'checkSendButton'), ui_bridge.INTEREST_INPUT_PANEL)
ChatActivityEnterView.ChatActivityEnterViewDelegate = ChatActivityEnterViewDelegate
SizeNotifierFrameLayout.SizeNotifierFrameLayoutDelegate = SizeNotifierFrameLayoutDelegate




@java_class('org.telegram.ui.ChatActivity$ReplyQuote')
class ReplyQuote(JavaObject):
    __java_instance_fields__ = {
        'message': 'org.telegram.messenger.MessageObject',
        'start': 'int', 'end': 'int', 'text': 'java.lang.CharSequence',
        'entities': 'java.util.ArrayList', 'quote': 'boolean',
    }

    def __init__(self, message=None, start=0, end=0, text=None, entities=None):
        self.message = message
        self.start = int(start)
        self.end = int(end)
        self.text = text
        self.entities = entities
        self.quote = text is not None or self.end > self.start


ui_bridge.register_interest_members(ChatActivity, ('addToSelectedMessages', 'hideActionMode'), ui_bridge.INTEREST_SELECTION)
