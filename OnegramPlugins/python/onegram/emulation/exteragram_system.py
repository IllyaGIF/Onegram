from onegram.jvm import JavaObject, java_class, signature, variants


@java_class('com.exteragram.messenger.utils.system.VibratorUtils')
class VibratorUtils(JavaObject):
    @staticmethod
    @signature('android.view.View', returns='void')
    def disableHapticFeedback(view):
        if view is None:
            return
        view.setHapticFeedbackEnabled(False)
        for index in range(view.getChildCount()) if hasattr(view, 'getChildCount') else ():
            VibratorUtils.disableHapticFeedback(view.getChildAt(index))

    @staticmethod
    @signature('int', returns='int')
    def getType(kind):
        from onegram.emulation.exteragram_settings import ExteraConfig
        return int(kind) if ExteraConfig.inAppVibration else -1

    @signature(returns='void')
    def _vibrate_default():
        VibratorUtils._vibrate_duration(200)

    @signature('long', returns='void')
    def _vibrate_duration(milliseconds):
        from onegram.native import native_views
        from onegram.emulation.exteragram_settings import ExteraConfig
        if ExteraConfig.inAppVibration:
            native_views.vibrate(int(milliseconds), -1)

    vibrate = staticmethod(variants(_vibrate_default, _vibrate_duration))

    @staticmethod
    @signature('android.os.VibrationEffect', returns='void')
    def vibrateEffect(effect):
        from onegram.emulation.java_lang import UnsupportedOperationException
        if effect is None:
            return
        duration = int(effect.getDuration())
        if duration < 0:
            raise UnsupportedOperationException('Indefinite and waveform vibration effects cannot be played through iOS haptics')
        VibratorUtils._vibrate_duration(duration)
