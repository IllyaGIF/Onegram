from onegram.emulation.android_view import Gravity
from onegram.emulation.android_widget import FrameLayout, LinearLayout, ScrollView, TextView
from onegram.emulation.telegram_bottomsheet import BottomSheet
from onegram.emulation.telegram_image import BackupImageView
from onegram.emulation.telegram_media import ImageLocation, MediaDataController
from onegram.jvm import java_class


@java_class('org.telegram.ui.SelectAnimatedEmojiDialog')
class SelectAnimatedEmojiDialog(FrameLayout):
    def __init__(self, context=None, account=0, *arguments):
        FrameLayout.__init__(self, context)
        self.currentAccount = int(account or 0)
        self._reaction_selected = None
        self._document_selected = None

    def setOnReactionSelected(self, listener):
        self._reaction_selected = listener

    def setOnEmojiSelected(self, listener):
        self._document_selected = listener

    def onReactionClick(self, view, reaction):
        if self._reaction_selected is not None:
            callback = getattr(self._reaction_selected, 'onReactionClick', self._reaction_selected)
            callback(view, reaction)

    def onEmojiSelected(self, view, document_id, document=None):
        if self._document_selected is not None:
            callback = getattr(self._document_selected, 'onEmojiSelected', self._document_selected)
            callback(view, document_id, document)


@java_class('org.telegram.ui.SelectAnimatedEmojiDialog$SelectAnimatedEmojiDialogWindow')
class SelectAnimatedEmojiDialogWindow(BottomSheet):
    def __init__(self, context, picker=None, account=0, *arguments):
        BottomSheet.__init__(self, context, False)
        self._picker = picker if picker is not None else SelectAnimatedEmojiDialog(context, account)
        self._account = int(getattr(self._picker, 'currentAccount', account))
        self._content = LinearLayout(context)
        self._content.setOrientation(LinearLayout.VERTICAL)
        scroll = ScrollView(context)
        scroll.addView(self._content, FrameLayout.LayoutParams(-1, -2))
        self.setCustomView(scroll)
        self.setTitle('Emoji and reactions', True)
        self._populate()

    def _populate(self):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        controller = MediaDataController.getInstance(self._account)
        controller.checkReactions()
        for reaction in controller.getReactionsList():
            text = TextView(self.getContext())
            text.setText(getattr(reaction, 'reaction', None) or getattr(reaction, 'emojicon', ''))
            text.setTextSize(1, 25)
            text.setGravity(Gravity.CENTER)
            text.setOnClickListener(lambda view, value=reaction: self._pick_reaction(view, value))
            self._content.addView(text, LinearLayout.LayoutParams(-1, AndroidUtilities.dp(48)))
        row = None
        for index, document in enumerate(controller.getRecentStickers(MediaDataController.TYPE_EMOJI)):
            if index % 5 == 0:
                row = LinearLayout(self.getContext())
                self._content.addView(row, LinearLayout.LayoutParams(-1, AndroidUtilities.dp(56)))
            image = BackupImageView(self.getContext())
            image.setImage(ImageLocation.getForDocument(document), '48_48', document)
            image.setOnClickListener(lambda view, value=document: self._pick_document(view, value))
            row.addView(image, LinearLayout.LayoutParams(0, -1, 1.0))

    def _pick_reaction(self, view, reaction):
        self._picker.onReactionClick(view, reaction)
        self.dismiss()

    def _pick_document(self, view, document):
        self._picker.onEmojiSelected(view, document.id, document)
        self.dismiss()


SelectAnimatedEmojiDialog.SelectAnimatedEmojiDialogWindow = SelectAnimatedEmojiDialogWindow
