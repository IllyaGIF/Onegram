from onegram.jvm import JavaObject, java_class


@java_class('org.telegram.ui.Components.ScaleStateListAnimator')
class ScaleStateListAnimator(JavaObject):
    @staticmethod
    def apply(view, scale=0.95, duration=150, *arguments):
        scale = min(1.0, max(0.5, float(scale)))
        duration = max(0, int(duration))
        previous = getattr(view, '_telegram_scale_state', None)
        if previous is not None:
            previous['scale'] = scale
            previous['duration'] = duration
            return
        state = {'scale': scale, 'duration': duration,
                 'base_x': view.getScaleX(), 'base_y': view.getScaleY(), 'pressed': False}
        view._telegram_scale_state = state

        def changed(target):
            pressed = target.isPressed()
            if state['pressed'] == pressed:
                return
            state['pressed'] = pressed
            factor = state['scale'] if pressed else 1.0
            target.animate().scaleX(state['base_x'] * factor).scaleY(state['base_y'] * factor).setDuration(state['duration']).start()

        view.addStateAnimator(changed)
