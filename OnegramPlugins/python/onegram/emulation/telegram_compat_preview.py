from onegram.emulation.android_view import Gravity
from onegram.emulation.android_widget import LinearLayout, TextView
from onegram.emulation.telegram_bottomsheet import BottomSheet
from onegram.jvm import java_class, signature


@java_class('org.telegram.ui.MessageSendPreview')
class MessageSendPreview(BottomSheet):
    def __init__(self, context, *arguments):
        BottomSheet.__init__(self, context, True)
        self._options = None
        self._message = None
        self._preview = LinearLayout(context)
        self._preview.setOrientation(LinearLayout.VERTICAL)
        self._message_view = TextView(context)
        self._message_view.setTextSize(1, 16)
        self._message_view.setGravity(Gravity.LEFT | Gravity.CENTER_VERTICAL)
        self._message_view.setPadding(20, 16, 20, 16)
        self._preview.addView(self._message_view, LinearLayout.LayoutParams(-1, -2))
        self.setCustomView(self._preview)

    def setMessage(self, value):
        self._message = value
        text = getattr(value, 'messageText', None) or getattr(value, 'message', None) or value
        self._message_view.setText(str(text or ''))

    @signature('org.telegram.ui.Components.ItemOptions', returns='void')
    def setItemOptions(self, options):
        self._options = options
        if options is not None:
            options.anchor = self._message_view

    def getItemOptions(self):
        return self._options

    def show(self):
        if self._message is not None:
            BottomSheet.show(self)
        if self._options is not None:
            self._options.show()
