from onegram.emulation.android_text import Selection
from onegram.emulation.android_text_method import LinkMovementMethod
from onegram.emulation.android_view import MotionEvent
from onegram.jvm import java_class


@java_class('org.telegram.messenger.AndroidUtilities$LinkMovementMethodMy')
class LinkMovementMethodMy(LinkMovementMethod):
    def onTouchEvent(self, widget, buffer, event):
        handled = LinkMovementMethod.onTouchEvent(self, widget, buffer, event)
        if event.getAction() in (MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL):
            Selection.removeSelection(buffer)
        return handled
