import math
import time

from onegram.emulation.android_graphics_paint import Paint
from onegram.jvm import JavaObject, java_class


@java_class('org.telegram.ui.Components.CheckBoxBase')
class CheckBoxBase(JavaObject):
    def __init__(self, parent, size=21, resources_provider=None):
        self.parent = parent
        self.size = int(size)
        self.resourcesProvider = resources_provider
        self._bounds = (0, 0, size, size)
        self._checked = False
        self._progress = 0.0
        self._draw_unchecked = True
        self._background_type = 0
        self._colors = (0xff555555, 0xffffffff, 0xff3e93de)
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self._animation_generation = 0
        self._attached = False

    def setColor(self, background, unchecked, checked):
        from onegram.emulation.telegram_theme import Theme
        colors = []
        for value in (background, unchecked, checked):
            colors.append(Theme.getColor(value, self.resourcesProvider) if value > 0 else value)
        self._colors = tuple(colors)
        self.invalidate()

    def setBackgroundType(self, kind):
        self._background_type = int(kind)
        self.invalidate()

    def setDrawUnchecked(self, enabled):
        self._draw_unchecked = bool(enabled)
        self.invalidate()

    def setBounds(self, x, y, width, height):
        self._bounds = (float(x), float(y), float(width), float(height))
        self.invalidate()

    def setChecked(self, checked, animated=False):
        self._checked = bool(checked)
        self._animation_generation += 1
        if animated and self._attached:
            self._from = self._progress
            self._started = time.monotonic()
            self._animate(self._animation_generation)
        else:
            self._progress = 1.0 if self._checked else 0.0
            self.invalidate()

    def isChecked(self):
        return self._checked

    def _animate(self, generation):
        if not self._attached or self._animation_generation != generation:
            return
        elapsed = min(1.0, (time.monotonic() - self._started) / 0.18)
        target = 1.0 if self._checked else 0.0
        self._progress = self._from + (target - self._from) * (1.0 - math.pow(1.0 - elapsed, 3))
        self.invalidate()
        if elapsed < 1.0:
            from onegram.native import native_views
            native_views.post(lambda: self._animate(generation), 1.0 / 60.0)

    def invalidate(self):
        if self.parent is not None:
            self.parent.invalidate()

    def draw(self, canvas):
        x, y, width, height = self._bounds
        radius = min(width, height) / 2.0
        cx, cy = x + width / 2.0, y + height / 2.0
        paint = self._paint
        if self._draw_unchecked or self._progress > 0:
            paint.setStyle(Paint.Style.FILL)
            paint.setColor(self._colors[2])
            canvas.drawCircle(cx, cy, radius, paint)
        if self._progress > 0:
            paint.setStyle(Paint.Style.STROKE)
            paint.setStrokeWidth(max(1.0, radius * 0.18))
            paint.setColor(0xffffffff)
            scale = self._progress
            canvas.drawLine(cx - radius * 0.43, cy, cx - radius * 0.08, cy + radius * 0.30 * scale, paint)
            canvas.drawLine(cx - radius * 0.08, cy + radius * 0.30 * scale,
                            cx + radius * 0.53, cy - radius * 0.38 * scale, paint)

    def onAttachedToWindow(self):
        self._attached = True

    def onDetachedFromWindow(self):
        self._attached = False
        self._animation_generation += 1
