from onegram.emulation import android_widget
from onegram.emulation.android_app import _call
from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('org.telegram.ui.Components.Switch$OnCheckedChangeListener')
class OnCheckedChangeListener(JavaObject):
    def onCheckedChanged(self, view, checked):
        raise NotImplementedError


@java_class('org.telegram.ui.Components.Switch')
class Switch(android_widget.Switch):
    OnCheckedChangeListener = OnCheckedChangeListener

    def __init__(self, context, resources_provider=None):
        android_widget.Switch.__init__(self, context)
        self.resourcesProvider = resources_provider
        self._track_checked_key = None
        self._change_listener = None
        self.setClickable(False)

    def _create_control(self):
        holder = android_widget.Switch._create_control(self)
        holder.send('setUserInteractionEnabled:', False)
        return holder

    def setColors(self, track, track_checked, thumb, thumb_checked):
        self._track_checked_key = track_checked
        self.updateColors()

    def updateColors(self):
        if self._track_checked_key is None:
            return
        from onegram.emulation.android_color_state import ColorStateList
        from onegram.emulation.telegram_theme import Theme
        self.setButtonTintList(ColorStateList.valueOf(Theme.getColor(self._track_checked_key, self.resourcesProvider)))

    def setOnCheckedChangeListener(self, listener):
        self._change_listener = listener

    def setChecked(self, checked, *arguments):
        checked = bool(checked)
        changed = checked != self.isChecked()
        android_widget.Switch.setChecked(self, checked)
        if changed and self.__dict__.get('_change_listener') is not None:
            _call(self._change_listener, 'onCheckedChanged', self, checked)

    def getProgress(self):
        return 1.0 if self.isChecked() else 0.0
