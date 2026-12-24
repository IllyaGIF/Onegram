from onegram.emulation.android_app import _call
from onegram.emulation.android_view import Gravity, View
from onegram.emulation.android_widget import LinearLayout, TextView
from onegram.emulation.telegram_bottomsheet import BottomSheet
from onegram.emulation.telegram_components import SeekBarView
from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('org.telegram.ui.Components.Paint.ColorPickerBottomSheet$PipetteDelegate')
class PipetteDelegate(JavaObject):
    def isPipetteAvailable(self):
        return False

    def onColorSelected(self, color):
        raise NotImplementedError


class _ChannelDelegate:
    def __init__(self, picker, index):
        self.picker = picker
        self.index = index

    def onSeekBarDrag(self, stop, progress):
        mask = 255 << (24 - 8 * self.index)
        self.picker.setColor((self.picker.getColor() & ~mask) | (round(progress * 255) << (24 - 8 * self.index)))


@java_class('org.telegram.ui.Components.Paint.ColorPickerBottomSheet')
class ColorPickerBottomSheet(BottomSheet):
    PipetteDelegate = PipetteDelegate

    def __init__(self, context, need_focus_or_provider=None, pipette=None, *args):
        focus = need_focus_or_provider if isinstance(need_focus_or_provider, bool) else False
        provider = None if isinstance(need_focus_or_provider, bool) else need_focus_or_provider
        BottomSheet.__init__(self, context, focus, provider)
        self._color = 0xFFFFFFFF
        self._consumer = None
        self._pipette = pipette
        self._controls = []
        self._preview = None
        self._updating = False
        from onegram.emulation.telegram_messenger import LocaleController
        self.setTitle(LocaleController.getString('ColorTheme'), True)
        self._build()

    def _build(self):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        from onegram.emulation.telegram_theme import color_by_name
        dp = AndroidUtilities.dp
        root = LinearLayout(self.getContext())
        root.setOrientation(LinearLayout.VERTICAL)
        root.setPadding(dp(20), dp(12), dp(20), dp(18))
        preview = View(self.getContext())
        preview.setBackgroundColor(self._color)
        root.addView(preview, LinearLayout.LayoutParams(-1, dp(48)))
        self._preview = preview
        for index, label in enumerate(('A', 'R', 'G', 'B')):
            row = LinearLayout(self.getContext())
            row.setGravity(Gravity.CENTER_VERTICAL)
            title = TextView(self.getContext())
            title.setText(label)
            title.setTextSize(1, 16)
            title.setTextColor(color_by_name('dialogTextBlack'))
            row.addView(title, LinearLayout.LayoutParams(dp(26), -2))
            bar = SeekBarView(self.getContext())
            bar.setDelegate(_ChannelDelegate(self, index))
            bar.setReportChanges(True)
            row.addView(bar, LinearLayout.LayoutParams(0, dp(44), 1.0))
            root.addView(row, LinearLayout.LayoutParams(-1, -2))
            self._controls.append(bar)
        button = TextView(self.getContext())
        button.setGravity(Gravity.CENTER)
        from onegram.emulation.telegram_messenger import LocaleController
        button.setText(LocaleController.getString('OK'))
        button.setTextSize(1, 16)
        button.setTextColor(color_by_name('dialogButton'))
        button.setOnClickListener(lambda view: self._accept())
        root.addView(button, LinearLayout.LayoutParams(-1, dp(52)))
        self.setCustomView(root)
        self.setColor(self._color)

    def _accept(self):
        if self._consumer is not None:
            _call(self._consumer, 'accept', self.getColor())
        self.dismiss()

    def setColor(self, color, *args):
        self._color = int(color) & 0xFFFFFFFF
        self._preview.setBackgroundColor(self._color)
        for index, bar in enumerate(self._controls):
            bar.setProgress(((self._color >> (24 - 8 * index)) & 255) / 255.0)

    def getColor(self):
        return self._color if self._color < (1 << 31) else self._color - (1 << 32)

    def setColorListener(self, consumer):
        self._consumer = consumer

    def setPipetteDelegate(self, delegate):
        self._pipette = delegate

    def isPipetteAvailable(self):
        return bool(self._pipette and _call(self._pipette, 'isPipetteAvailable'))
