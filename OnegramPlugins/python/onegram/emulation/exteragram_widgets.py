from onegram.emulation.android_widget import SeekBar
from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('com.exteragram.messenger.preferences.components.AltSeekbar$OnDrag')
class OnDrag(JavaObject):
    def run(self, value):
        raise NotImplementedError


@java_class('com.exteragram.messenger.preferences.components.AltSeekbar')
class AltSeekbar(SeekBar):
    OnDrag = OnDrag

    def __init__(self, context, listener, minimum, maximum, title=None, min_label=None, max_label=None, *arguments):
        SeekBar.__init__(self, context)
        self.title = title
        self.minLabel = min_label
        self.maxLabel = max_label
        self.setMin(int(minimum))
        self.setMax(int(maximum))
        self._drag = listener
        self.setOnSeekBarChangeListener(self)

    def onProgressChanged(self, seekbar, progress, from_user):
        if from_user:
            handler = getattr(self._drag, 'run', None)
            if handler is not None:
                handler(progress)
            elif callable(self._drag):
                self._drag(progress)
            else:
                raise TypeError('AltSeekbar listener must implement run(int)')

    def onStartTrackingTouch(self, seekbar):
        return self._drag

    def onStopTrackingTouch(self, seekbar):
        return self._drag
