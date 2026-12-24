from onegram.emulation.android_view import Gravity
from onegram.emulation.android_widget import FrameLayout, LinearLayout, TextView
from onegram.jvm import JavaObject, java_class


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


@java_class('org.telegram.ui.Components.Reactions.ReactionsLayoutInBubble$VisibleReaction')
class VisibleReaction(JavaObject):
    def __init__(self, reaction=None):
        self.emojicon = None
        self.documentId = 0
        self.hash = 0
        if reaction is not None:
            if hasattr(reaction, 'emoticon'):
                self.emojicon = reaction.emoticon
            elif hasattr(reaction, 'document_id'):
                self.documentId = int(reaction.document_id)
            else:
                self.emojicon = str(reaction)

    @staticmethod
    def fromEmojicon(value):
        if isinstance(value, str) and value.startswith('animated_'):
            try:
                return VisibleReaction.fromCustomEmoji(int(value[9:]))
            except ValueError:
                pass
        return VisibleReaction(value)

    @staticmethod
    def fromCustomEmoji(value):
        result = VisibleReaction()
        result.documentId = int(value)
        return result

    def __eq__(self, other):
        return isinstance(other, VisibleReaction) and self.emojicon == other.emojicon and self.documentId == other.documentId

    def hashCode(self):
        if self.emojicon is not None:
            result = 0
            for char in str(self.emojicon):
                result = (31 * result + ord(char)) & 0xFFFFFFFF
            return result if result < 0x80000000 else result - 0x100000000
        return int(self.documentId ^ (self.documentId >> 32))

    def __hash__(self):
        return self.hashCode()



@java_class('org.telegram.ui.Components.Reactions.ReactionsLayoutInBubble')
class ReactionsLayoutInBubble(LinearLayout):
    def __init__(self, context, *args):
        LinearLayout.__init__(self, context)
        self.setOrientation(LinearLayout.HORIZONTAL)
        self._reactions = []
        self._listener = None

    def setVisibleReactionsList(self, values):
        self._reactions = list(values or ())
        self.removeAllViews()
        for reaction in self._reactions:
            if getattr(reaction, 'emojicon', None) is None:
                continue
            label = TextView(self.getContext())
            label.setText(reaction.emojicon)
            label.setTextSize(1, 21)
            label.setGravity(Gravity.CENTER)
            label.setOnClickListener(lambda view, value=reaction: self._clicked(value))
            self.addView(label, LinearLayout.LayoutParams(_dp(42), _dp(42)))

    def getVisibleReactionsList(self):
        from onegram.jcollections import ArrayList
        return ArrayList(self._reactions)

    def setOnReactionClickListener(self, listener):
        self._listener = listener

    def _clicked(self, reaction):
        if self._listener is not None:
            from onegram.emulation.android_app import _call
            _call(self._listener, 'onReactionClicked', reaction)



@java_class('org.telegram.ui.Components.ReactionsContainerLayout')
class ReactionsContainerLayout(FrameLayout):
    def __init__(self, context, *args):
        FrameLayout.__init__(self, context)
        self._reactions = ReactionsLayoutInBubble(context)
        self.addView(self._reactions, FrameLayout.LayoutParams(-2, -2))

    def setVisibleReactionsList(self, values, *args):
        self._reactions.setVisibleReactionsList(values)

    def getVisibleReactionsList(self):
        return self._reactions.getVisibleReactionsList()

    def showCustomEmojiReactionDialog(self, *args):
        from onegram.emulation.java_lang import UnsupportedOperationException
        raise UnsupportedOperationException('Native custom emoji reaction picker is not exposed by TGPluginHost')

ReactionsLayoutInBubble.VisibleReaction = VisibleReaction
