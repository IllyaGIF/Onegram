import math
import time

from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_rect import RectF
from onegram.emulation.android_view import View
from onegram.emulation.android_graphics_drawable import Drawable
from onegram.jvm import java_class


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


@java_class('org.telegram.ui.Components.CircularProgressDrawable')
class CircularProgressDrawable(Drawable):
    def __init__(self, *arguments):
        Drawable.__init__(self)
        size, thickness, color = arguments if len(arguments) == 3 else (_dp(18), _dp(2.25), arguments[0] if arguments else -1)
        self.size = float(size)
        self.thickness = float(thickness)
        self._epoch = time.monotonic()
        self._angle_offset = 0.0
        self._scheduled = False
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self._paint.setStyle(Paint.Style.STROKE)
        self._paint.setStrokeCap(Paint.Cap.ROUND)
        self._paint.setStrokeWidth(self.thickness)
        self._paint.setColor(int(color))

    def setColor(self, color):
        self._paint.setColor(int(color))
        self.invalidateSelf()

    def setAngleOffset(self, offset):
        self._angle_offset = float(offset)

    def reset(self):
        self._epoch = time.monotonic()

    def getIntrinsicWidth(self):
        return int(self.size + self.thickness)

    def getIntrinsicHeight(self):
        return int(self.size + self.thickness)

    def setAlpha(self, alpha):
        self._paint.setAlpha(int(alpha))

    def setColorFilter(self, color_filter):
        self._paint.setColorFilter(color_filter)

    def getOpacity(self):
        return -2

    def draw(self, canvas):
        bounds = self.getBounds()
        center_x, center_y = bounds.left + bounds.width() / 2.0, bounds.top + bounds.height() / 2.0
        radius = self.size / 2.0
        cycle = (time.monotonic() - self._epoch) % 1.4 / 1.4
        sweep = 20.0 + 250.0 * (0.5 - 0.5 * math.cos(2.0 * math.pi * cycle))
        canvas.drawArc(RectF(center_x - radius, center_y - radius, center_x + radius, center_y + radius),
                       360.0 * cycle - 90.0 + self._angle_offset, sweep, False, self._paint)
        if not self._scheduled and self.getCallback() is not None:
            self._scheduled = True
            from onegram.native import native_views
            native_views.post(self._next_frame, 1.0 / 30.0)

    def _next_frame(self):
        self._scheduled = False
        self.invalidateSelf()


@java_class('org.telegram.ui.Components.RadialProgressView')
class RadialProgressView(View):
    def __init__(self, context=None, resources_provider=None):
        View.__init__(self, context)
        self.resourcesProvider = resources_provider
        self._size = 28
        self._color = 0xff4285f4
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self._paint.setStyle(Paint.Style.STROKE)
        self._paint.setStrokeCap(Paint.Cap.ROUND)
        self._generation = 0
        self._epoch = time.monotonic()
        self.setWillNotDraw(False)

    def setSize(self, size):
        self._size = max(1, int(size))
        self.requestLayout()
        self.invalidate()

    def setProgressColor(self, color):
        self._color = int(color)
        self.invalidate()

    def onDraw(self, canvas):
        width = self.getWidth()
        height = self.getHeight()
        if width < 1 or height < 1:
            return
        size = min(self._size, width, height)
        stroke = max(1.0, size / 10.0)
        rect = RectF((width - size) / 2.0 + stroke, (height - size) / 2.0 + stroke,
                     (width + size) / 2.0 - stroke, (height + size) / 2.0 - stroke)
        cycle = (time.monotonic() - self._epoch) % 1.4 / 1.4
        sweep = 45.0 + 240.0 * (0.5 - 0.5 * math.cos(2.0 * math.pi * cycle))
        paint = self._paint
        paint.setStrokeWidth(stroke)
        paint.setColor(self._color)
        canvas.drawArc(rect, 360.0 * cycle - 90.0, sweep, False, paint)

    def _tick(self, generation):
        if generation != self._generation or not self._attached or self.getVisibility() != View.VISIBLE:
            return
        self.invalidate()
        from onegram.native import native_views
        native_views.post(lambda: self._tick(generation), 1.0 / 30.0)

    def onAttachedToWindow(self):
        View.onAttachedToWindow(self)
        self._generation += 1
        self._tick(self._generation)

    def onDetachedFromWindow(self):
        self._generation += 1
        View.onDetachedFromWindow(self)

    def setVisibility(self, visibility):
        previous = self.getVisibility()
        View.setVisibility(self, visibility)
        if previous != View.VISIBLE and visibility == View.VISIBLE and self._attached:
            self._generation += 1
            self._tick(self._generation)
