from onegram import ui_bridge
from onegram.emulation.telegram_native_fragment import open_dialog_screen
from onegram.emulation.telegram_ui import BaseFragment
from onegram.jvm import JavaObject, java_class, signature


@java_class('org.telegram.ui.Components.Forum.ForumUtilities')
class ForumUtilities(JavaObject):
    @staticmethod
    @signature('org.telegram.ui.ActionBar.BaseFragment', 'long', 'org.telegram.tgnet.TLRPC$TL_forumTopic', 'int', returns='void')
    def openTopic(fragment, chat_id, topic, message_id):
        if topic is None:
            return
        ui_bridge.port().open_topic(-int(chat_id), topic.id, topic.top_message, topic.title, message_id)


@java_class('org.telegram.ui.TopicsFragment')
class TopicsFragment(BaseFragment):
    def getChatId(self):
        return int(self.arguments.getLong('chat_id', 0)) if self.arguments is not None else 0

    def getDialogId(self):
        return -self.getChatId()

    def _native_screen(self):
        dialog_id = self.getDialogId()
        return (lambda: open_dialog_screen(dialog_id)) if dialog_id else None
