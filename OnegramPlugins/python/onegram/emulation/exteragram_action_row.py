from onegram.emulation.android_view import Gravity
from onegram.emulation.android_widget import LinearLayout
from onegram.jvm import java_class


@java_class('com.exteragram.messenger.components.ActionRow')
class ActionRow(LinearLayout):
    def __init__(self, context, *arguments):
        LinearLayout.__init__(self, context)
        self.setOrientation(LinearLayout.HORIZONTAL)
        self.setGravity(Gravity.CENTER_VERTICAL)
