from onegram.emulation.android_widget import LinearLayout, TextView
from onegram.emulation.telegram_bottomsheet import BottomSheet
from onegram import ui_bridge
from onegram.jvm import java_class, signature


def _unsupported(feature):
    from onegram.emulation.java_lang import UnsupportedOperationException
    raise UnsupportedOperationException(feature + ' is not exposed by the native TGPluginHost bridge')


@java_class('org.telegram.ui.Components.AudioPlayerAlert')
class AudioPlayerAlert(BottomSheet):
    __java_instance_fields__ = {'optionsButton': 'org.telegram.ui.ActionBar.ActionBarMenuItem'}

    def __init__(self, context, *args):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        from onegram.emulation.telegram_theme import color_by_name
        from onegram.emulation.telegram_ui import ActionBarMenuItem
        BottomSheet.__init__(self, context, False, args[-1] if args else None)
        self._controller = None
        self._root = LinearLayout(context)
        self._root.setOrientation(LinearLayout.VERTICAL)
        self._root.setPadding(AndroidUtilities.dp(20), AndroidUtilities.dp(12), AndroidUtilities.dp(20), AndroidUtilities.dp(20))
        self._title = TextView(context)
        self._title.setTextSize(1, 18)
        self._title.setTextColor(color_by_name('dialogTextBlack'))
        self._root.addView(self._title, LinearLayout.LayoutParams(-1, AndroidUtilities.dp(54)))
        self._control = TextView(context)
        self._control.setTextSize(1, 16)
        self._control.setTextColor(color_by_name('dialogButton'))
        self._control.setText(self._playback_label())
        self._control.setOnClickListener(lambda view: self._toggle())
        self._root.addView(self._control, LinearLayout.LayoutParams(-1, AndroidUtilities.dp(48)))
        self.setCustomView(self._root)
        self.optionsButton = ActionBarMenuItem(context, None, 0, color_by_name('player_actionBarSubtitle'))
        self.updateTitle(False)

    def _media(self):
        if self._controller is None:
            from onegram.emulation.telegram_media import MediaController
            self._controller = MediaController.getInstance()
        return self._controller

    @signature('boolean')
    def updateTitle(self, animated=False):
        from onegram.emulation.telegram_messenger import LocaleController
        info = self._media().getAudioInfo()
        label = (info.getTitle() or LocaleController.getString('AudioUnknownTitle')) if info is not None else LocaleController.getString('AudioUnknownTitle')
        performer = info.getArtist() if info is not None else None
        self._title.setText(label + (' — ' + str(performer) if performer else ''))
        self._control.setText(self._playback_label())

    def _playback_label(self):
        from onegram.emulation.telegram_messenger import LocaleController
        return LocaleController.getString('AccActionPlay' if self._media().isMessagePaused() else 'AccActionPause')

    def _toggle(self):
        controller = self._media()
        message = controller.getPlayingMessageObject()
        if message is None:
            return
        if controller.isMessagePaused():
            controller.playMessage(message)
        else:
            controller.pauseMessage(message)
        self._control.setText(self._playback_label())

    @signature('int')
    def onSubItemClick(self, identifier):
        _unsupported('Audio player submenu command %s' % identifier)


ui_bridge.register_interest_class(AudioPlayerAlert, ui_bridge.INTEREST_PLAYER_MENU)
