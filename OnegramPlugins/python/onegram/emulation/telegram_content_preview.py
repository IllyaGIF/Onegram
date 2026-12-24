from onegram import ui_bridge
from onegram.emulation import telegram_core
from onegram.emulation.java_lang_core import Runnable
from onegram.emulation.telegram_popups import ActionBarPopupWindowLayout
from onegram.jvm import JavaObject, java_class, java_interface

CONTENT_TYPE_STICKER = 0
CONTENT_TYPE_GIF = 1


@java_interface('org.telegram.ui.ContentPreviewViewer$ContentPreviewViewerDelegate')
class ContentPreviewViewerDelegate(JavaObject):
    def can(self):
        return True

    def needSend(self, content_type):
        return False

    def canSchedule(self):
        return False

    def isInScheduleMode(self):
        return False

    def needRemove(self):
        return False

    def canDeleteSticker(self, document):
        return False

    def getDialogId(self):
        raise NotImplementedError


class _ConversationDelegate(ContentPreviewViewerDelegate):
    def _conversation(self):
        from onegram.emulation.telegram_chat import ChatActivity
        from onegram.emulation.telegram_ui import launch_activity
        fragment = launch_activity().getLastFragment()
        return fragment if isinstance(fragment, ChatActivity) else None

    def needSend(self, content_type):
        return self._conversation() is not None

    def getDialogId(self):
        conversation = self._conversation()
        return conversation.getDialogId() if conversation is not None else 0

    def _send(self, document, notify, schedule_date):
        from onegram.emulation.telegram_messenger import SendMessagesHelper
        dialog_id = self.getDialogId()
        if not dialog_id:
            return
        params = SendMessagesHelper.SendMessageParams.of(None, dialog_id)
        params.document = document
        params.notify = bool(notify)
        params.scheduleDate = int(schedule_date)
        SendMessagesHelper.getInstance(telegram_core.selected_account()).sendMessage(params)

    def sendSticker(self, document, query=None, parent=None, notify=True, schedule_date=0, *arguments):
        self._send(document, notify, schedule_date)

    def sendGif(self, document, parent=None, notify=True, schedule_date=0, *arguments):
        self._send(document, notify, schedule_date)


@java_class('org.telegram.ui.ContentPreviewViewer$1')
class ShowSheetRunnable(Runnable):
    __java_instance_fields__ = {'this$0': 'org.telegram.ui.ContentPreviewViewer'}

    def __init__(self, viewer):
        self.__dict__['this$0'] = viewer

    def run(self):
        self.__dict__['this$0']._show_sheet()


@java_class('org.telegram.ui.ContentPreviewViewer')
class ContentPreviewViewer(JavaObject):
    CONTENT_TYPE_NONE = -1
    CONTENT_TYPE_STICKER = CONTENT_TYPE_STICKER
    CONTENT_TYPE_GIF = CONTENT_TYPE_GIF
    CONTENT_TYPE_EMOJI = 2
    ContentPreviewViewerDelegate = ContentPreviewViewerDelegate
    _instance = None

    def __init__(self):
        self.parentActivity = None
        self.delegate = None
        self.currentAccount = 0
        self.currentContentType = ContentPreviewViewer.CONTENT_TYPE_NONE
        self.currentDocument = None
        self.currentStickerSet = None
        self.currentQuery = None
        self.inlineResult = None
        self.parentObject = None
        self.resourcesProvider = None
        self.popupWindow = None
        self.popupLayout = None
        self.menuVisible = False
        self.showSheetRunnable = ShowSheetRunnable(self)
        self._presented_items = ()

    @staticmethod
    def getInstance():
        if ContentPreviewViewer._instance is None:
            ContentPreviewViewer._instance = ContentPreviewViewer()
        return ContentPreviewViewer._instance

    @staticmethod
    def hasInstance():
        return ContentPreviewViewer._instance is not None

    def isVisible(self):
        return self.menuVisible

    def _show_sheet(self):
        self.popupLayout = ActionBarPopupWindowLayout(self.parentActivity)
        self.menuVisible = True

    def dismissPopupWindow(self):
        if not self.menuVisible:
            return
        self.menuVisible = False
        self.popupLayout = None
        port = ui_bridge.port()
        port.post_to_main(port.dismiss_preview_menu)

    def close(self):
        self.dismissPopupWindow()

    def _present(self, document, content_type):
        from onegram.emulation.telegram_ui import launch_activity
        self.parentActivity = launch_activity()
        self.delegate = _ConversationDelegate()
        self.currentAccount = telegram_core.selected_account()
        self.currentContentType = content_type
        self.currentDocument = document
        self.showSheetRunnable.run()
        return self._entries()

    def _entries(self):
        from onegram.emulation.android_view import View
        from onegram.emulation.telegram_ui import ActionBarMenuSubItem
        layout = self.popupLayout
        if layout is None:
            return []
        items = (layout.getChildAt(index) for index in range(layout.getChildCount()))
        return [item for item in items if isinstance(item, ActionBarMenuSubItem) and item.text and item.getVisibility() == View.VISIBLE]


def native_items(document, content_type):
    viewer = ContentPreviewViewer.getInstance()
    entries = viewer._present(document, content_type)
    viewer._presented_items = entries
    return [{'id': index, 'title': str(item.text)} for index, item in enumerate(entries)]


def native_item_pressed(index):
    entries = ContentPreviewViewer.getInstance()._presented_items
    if 0 <= index < len(entries):
        entries[index].performClick()


ui_bridge.register_interest_members(ShowSheetRunnable, ('run',), ui_bridge.INTEREST_PREVIEW_MENU)
