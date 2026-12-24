import math
import time

from onegram.jvm import java_class
from onegram.emulation.android_graphics_drawable import Drawable
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
from onegram.emulation.android_view import Gravity, LayoutParams
from onegram.emulation.android_widget import FrameLayout, TextView


@java_class('org.telegram.ui.Components.spoilers.SpoilerEffect')
class SpoilerEffect(Drawable):
    def __init__(self):
        Drawable.__init__(self)
        self._color = 0xffffffff
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self._alpha = 255
        self._last_frame = 0.0

    def setColor(self, color):
        self._color = int(color)
        self.invalidateSelf()

    def setAlpha(self, alpha):
        self._alpha = max(0, min(255, int(alpha)))
        self.invalidateSelf()

    def draw(self, canvas):
        bounds = self.getBounds()
        width = max(0, bounds.right - bounds.left)
        height = max(0, bounds.bottom - bounds.top)
        if width == 0 or height == 0:
            return
        self._paint.setColor((self._color & 0x00ffffff) | ((self._alpha * ((self._color >> 24) & 255) // 255) << 24))
        phase = time.monotonic() * 0.28
        spacing = max(4.0, math.sqrt(width * height / 240.0))
        cols = max(1, int(width / spacing))
        rows = max(1, int(height / spacing))
        stride = max(1, int(math.ceil(math.sqrt(cols * rows / 320.0))))
        for row in range(0, rows, stride):
            for col in range(0, cols, stride):
                seed = (row * 747796405 + col * 2891336453) & 0xffffffff
                seed ^= seed >> 16
                offset_x = ((seed & 255) / 255.0 - 0.5) * spacing
                offset_y = (((seed >> 8) & 255) / 255.0 - 0.5) * spacing
                motion = math.sin(phase + (seed & 1023) * 0.006) * spacing * 0.2
                x = bounds.left + (col + 0.5) * spacing + offset_x + motion
                y = bounds.top + (row + 0.5) * spacing + offset_y
                radius = max(0.8, spacing * (0.13 + (seed & 31) / 180.0))
                canvas.drawCircle(x, y, radius, self._paint)
        if self.getCallback() is not None and time.monotonic() - self._last_frame > 0.045:
            self._last_frame = time.monotonic()
            from onegram.native import native_views
            native_views.post(self.invalidateSelf, 0.045)


@java_class('org.telegram.ui.Stories.recorder.ButtonWithCounterView')
class ButtonWithCounterView(FrameLayout):
    def __init__(self, context=None, filled=True, resources_provider=None):
        FrameLayout.__init__(self, context)
        self._filled = bool(filled)
        self._resources_provider = resources_provider
        self._label = ''
        self._count = 0
        self._text = TextView(context)
        self._text.setGravity(Gravity.CENTER)
        self._text.setTextSize(16)
        self._text.setTextColor(0xffffffff if filled else 0xff3988c6)
        self.addView(self._text, FrameLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        background = GradientDrawable()
        background.setColor(0xff3988c6 if filled else 0x203988c6)
        background.setCornerRadius(12)
        self.setBackground(background)
        self.setClickable(True)

    def setText(self, text, animated=False):
        self._label = str(text) if text is not None else ''
        self._refresh()

    def setCount(self, count, animated=False):
        self._count = max(0, int(count))
        self._refresh()

    def _refresh(self):
        self._text.setText('%s · %d' % (self._label, self._count) if self._count else self._label)
