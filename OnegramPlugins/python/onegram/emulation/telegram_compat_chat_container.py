from onegram.emulation.android_widget import FrameLayout
from onegram.jvm import java_class


@java_class('org.telegram.ui.ChatActivityContainer')
class ChatActivityContainer(FrameLayout):
    def __init__(self, context=None, chat=None, *arguments):
        FrameLayout.__init__(self, context)
        self._chat = None
        if chat is not None:
            self.setChatActivity(chat)

    def setChatActivity(self, chat):
        if self._chat is chat:
            return
        self.removeAllViews()
        self._chat = chat
        view = chat.getFragmentView() if hasattr(chat, 'getFragmentView') else None
        if view is not None:
            parent = view.getParent()
            if parent is not None:
                parent.removeView(view)
            self.addView(view, FrameLayout.LayoutParams(-1, -1))

    def getChatActivity(self):
        return self._chat
