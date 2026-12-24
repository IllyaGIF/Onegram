import math
import random
from onegram.emulation.android_view import View
from onegram.jvm import java_class


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


def _color(name):
    from onegram.emulation.telegram_theme import color_by_name
    return color_by_name(name)


@java_class('org.telegram.ui.Components.Premium.StarParticlesView')
class StarParticlesView(View):
    def __init__(self, context, count=24, *args):
        from onegram.emulation.android_graphics_paint import Paint
        View.__init__(self, context)
        self._count = max(0, min(120, int(count)))
        source = random.Random(0x5A17)
        self._points = [(source.random(), source.random(), source.random() * 6.28) for _ in range(self._count)]
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self._color = _color('windowBackgroundWhiteBlueText')
        self._frame = 0
        self._paused = False
        self._attached = False
        self.setWillNotDraw(False)

    def setColor(self, value):
        self._color = int(value)
        self.invalidate()

    def setPaused(self, value):
        self._paused = bool(value)
        if not self._paused:
            self.invalidate()

    def onAttachedToWindow(self):
        View.onAttachedToWindow(self)
        self._attached = True
        self.invalidate()

    def onDetachedFromWindow(self):
        self._attached = False
        View.onDetachedFromWindow(self)

    def onDraw(self, canvas):
        self._paint.setColor(self._color)
        width, height = self.getWidth(), self.getHeight()
        phase = self._frame * 0.035
        for x, y, t in self._points:
            opacity = 0.4 + 0.6 * abs(math.sin(phase + t))
            self._paint.setAlpha(int(255 * opacity))
            canvas.drawCircle(x * width, y * height, float(_dp(1.0 + opacity)), self._paint)
        if self._attached and not self._paused and width and height:
            self._frame += 1
            self.postDelayed(self.invalidate, 80)
