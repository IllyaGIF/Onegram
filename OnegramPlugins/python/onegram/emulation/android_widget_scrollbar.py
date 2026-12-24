from onegram import jcollections
from onegram.emulation.android_graphics_drawable import Callback, Drawable
from onegram.emulation.android_graphics_rect import PixelFormat
from onegram.emulation.java_lang_core import Enum, define_enum, float32
from onegram.jvm import JavaObject, java_class


def _exc(name, message=None):
    return jcollections._exc(name, message)


def thumb_length(size, thickness, extent, range_value):
    min_length = thickness * 2
    length = _java_round(float32(float32(float(size) * extent) / range_value)) if range_value else 0
    if length < min_length:
        length = min_length
    return length


def thumb_offset(size, length, extent, range_value, offset):
    denominator = range_value - extent
    value = _java_round(float32(float32(float(size - length) * offset) / denominator)) if denominator else 0
    if value > size - length:
        value = size - length
    return value


def _java_round(value):
    import math
    if value != value:
        return 0
    return int(math.floor(value + 0.5))


@java_class('android.graphics.Interpolator$Result')
class Result(Enum):
    pass


define_enum(Result, ('NORMAL', 'FREEZE_START', 'FREEZE_END'))


@java_class('android.graphics.Interpolator')
class Interpolator(JavaObject):
    Result = Result

    def __init__(self, value_count, frame_count=2):
        self._reset(int(value_count), int(frame_count))

    def _reset(self, value_count, frame_count):
        self.mValueCount = value_count
        self.mFrameCount = frame_count
        self._times = [0] * frame_count
        self._values = [[0.0] * value_count for _index in range(frame_count)]
        self._blends = [None] * frame_count

    def reset(self, value_count, frame_count=2):
        self._reset(int(value_count), int(frame_count))

    def getKeyFrameCount(self):
        return self.mFrameCount

    def getValueCount(self):
        return self.mValueCount

    def setKeyFrame(self, index, msec, values, blend=None):
        index = int(index)
        if index < 0 or index >= self.mFrameCount:
            raise _exc('java.lang.IndexOutOfBoundsException')
        if values is None or len(values) < self.mValueCount:
            raise _exc('java.lang.ArrayStoreException')
        if blend is not None and len(blend) < 4:
            raise _exc('java.lang.ArrayStoreException')
        self._times[index] = int(msec)
        self._values[index] = [float32(values[i]) for i in range(self.mValueCount)]
        self._blends[index] = None if blend is None else [float32(blend[i]) for i in range(4)]

    def timeToValues(self, *arguments):
        if len(arguments) == 1:
            from onegram.emulation.android_os import SystemClock
            msec, values = SystemClock.uptimeMillis(), arguments[0]
        else:
            msec, values = arguments
        if values is not None and len(values) < self.mValueCount:
            raise _exc('java.lang.ArrayStoreException')
        msec = int(msec)
        times = self._times
        count = self.mFrameCount
        if msec <= times[0]:
            result, frame_values = Result.FREEZE_START, self._values[0]
        elif msec >= times[count - 1]:
            result, frame_values = Result.FREEZE_END, self._values[count - 1]
        else:
            index = 0
            while index + 1 < count and times[index + 1] <= msec:
                index += 1
            start, end = times[index], times[index + 1]
            t = float32((msec - start) / float(end - start)) if end != start else float32(0.0)
            blend = self._blends[index]
            if blend is not None:
                t = _cubic_blend(blend, t)
            first, second = self._values[index], self._values[index + 1]
            frame_values = [float32(first[i] + (second[i] - first[i]) * t) for i in range(self.mValueCount)]
            result = Result.NORMAL
        if values is not None:
            for i in range(self.mValueCount):
                values[i] = frame_values[i]
        return result


def _cubic_blend(blend, t):
    x1, y1, x2, y2 = blend
    low, high = 0.0, 1.0
    for _step in range(24):
        middle = (low + high) / 2.0
        inverse = 1.0 - middle
        x = 3 * inverse * inverse * middle * x1 + 3 * inverse * middle * middle * x2 + middle ** 3
        if x < t:
            low = middle
        else:
            high = middle
    middle = (low + high) / 2.0
    inverse = 1.0 - middle
    return float32(3 * inverse * inverse * middle * y1 + 3 * inverse * middle * middle * y2 + middle ** 3)


@java_class('android.widget.ScrollBarDrawable')
class ScrollBarDrawable(Drawable, Callback):
    def __init__(self):
        Drawable.__init__(self)
        self.mVerticalTrack = None
        self.mHorizontalTrack = None
        self.mVerticalThumb = None
        self.mHorizontalThumb = None
        self.mRange = 0
        self.mOffset = 0
        self.mExtent = 0
        self.mVertical = False
        self.mBoundsChanged = False
        self.mRangeChanged = False
        self.mAlwaysDrawHorizontalTrack = False
        self.mAlwaysDrawVerticalTrack = False
        self.mMutated = False
        self.mAlpha = 255
        self.mHasSetAlpha = False
        self.mColorFilter = None
        self.mHasSetColorFilter = False

    def setAlwaysDrawHorizontalTrack(self, always):
        self.mAlwaysDrawHorizontalTrack = bool(always)

    def setAlwaysDrawVerticalTrack(self, always):
        self.mAlwaysDrawVerticalTrack = bool(always)

    def getAlwaysDrawVerticalTrack(self):
        return self.mAlwaysDrawVerticalTrack

    def getAlwaysDrawHorizontalTrack(self):
        return self.mAlwaysDrawHorizontalTrack

    def setParameters(self, range_value, offset, extent, vertical):
        vertical = bool(vertical)
        if self.mVertical != vertical:
            self.mVertical = vertical
            self.mBoundsChanged = True
        if self.mRange != range_value or self.mOffset != offset or self.mExtent != extent:
            self.mRange = int(range_value)
            self.mOffset = int(offset)
            self.mExtent = int(extent)
            self.mRangeChanged = True

    def draw(self, canvas):
        vertical = self.mVertical
        extent = self.mExtent
        range_value = self.mRange
        draw_track = True
        draw_thumb = True
        if extent <= 0 or range_value <= extent:
            draw_track = self.mAlwaysDrawVerticalTrack if vertical else self.mAlwaysDrawHorizontalTrack
            draw_thumb = False
        bounds = self.getBounds()
        if canvas.quickReject(float(bounds.left), float(bounds.top), float(bounds.right), float(bounds.bottom)):
            return
        if draw_track:
            self._draw_track(canvas, bounds, vertical)
        if draw_thumb:
            length = bounds.height() if vertical else bounds.width()
            thickness = bounds.width() if vertical else bounds.height()
            size = thumb_length(length, thickness, extent, range_value)
            offset = thumb_offset(length, size, extent, range_value, self.mOffset)
            self._draw_thumb(canvas, bounds, offset, size, vertical)

    def onBoundsChange(self, bounds):
        Drawable.onBoundsChange(self, bounds)
        self.mBoundsChanged = True

    def isStateful(self):
        return any(drawable is not None and drawable.isStateful()
                   for drawable in (self.mVerticalTrack, self.mVerticalThumb, self.mHorizontalTrack, self.mHorizontalThumb)) or Drawable.isStateful(self)

    def onStateChange(self, state):
        changed = Drawable.onStateChange(self, state)
        for drawable in (self.mVerticalTrack, self.mVerticalThumb, self.mHorizontalTrack, self.mHorizontalThumb):
            if drawable is not None:
                changed = bool(drawable.setState(state)) or changed
        return changed

    def _draw_track(self, canvas, bounds, vertical):
        track = self.mVerticalTrack if vertical else self.mHorizontalTrack
        if track is not None:
            if self.mBoundsChanged:
                track.setBounds(bounds)
            track.draw(canvas)

    def _draw_thumb(self, canvas, bounds, offset, length, vertical):
        changed = self.mRangeChanged or self.mBoundsChanged
        if vertical:
            thumb = self.mVerticalThumb
            if thumb is not None:
                if changed:
                    thumb.setBounds(bounds.left, bounds.top + offset, bounds.right, bounds.top + offset + length)
                thumb.draw(canvas)
        else:
            thumb = self.mHorizontalThumb
            if thumb is not None:
                if changed:
                    thumb.setBounds(bounds.left + offset, bounds.top, bounds.left + offset + length, bounds.bottom)
                thumb.draw(canvas)

    def setVerticalThumbDrawable(self, thumb):
        if self.mVerticalThumb is not None:
            self.mVerticalThumb.setCallback(None)
        self._propagate_current_state(thumb)
        self.mVerticalThumb = thumb

    def getVerticalTrackDrawable(self):
        return self.mVerticalTrack

    def getVerticalThumbDrawable(self):
        return self.mVerticalThumb

    def getHorizontalTrackDrawable(self):
        return self.mHorizontalTrack

    def getHorizontalThumbDrawable(self):
        return self.mHorizontalThumb

    def setVerticalTrackDrawable(self, track):
        if self.mVerticalTrack is not None:
            self.mVerticalTrack.setCallback(None)
        self._propagate_current_state(track)
        self.mVerticalTrack = track

    def setHorizontalThumbDrawable(self, thumb):
        if self.mHorizontalThumb is not None:
            self.mHorizontalThumb.setCallback(None)
        self._propagate_current_state(thumb)
        self.mHorizontalThumb = thumb

    def setHorizontalTrackDrawable(self, track):
        if self.mHorizontalTrack is not None:
            self.mHorizontalTrack.setCallback(None)
        self._propagate_current_state(track)
        self.mHorizontalTrack = track

    def _propagate_current_state(self, drawable):
        if drawable is not None:
            if self.mMutated:
                drawable.mutate()
            drawable.setState(self.getState())
            drawable.setCallback(self)
            if self.mHasSetAlpha:
                drawable.setAlpha(self.mAlpha)
            if self.mHasSetColorFilter:
                drawable.setColorFilter(self.mColorFilter)

    def getSize(self, vertical):
        if vertical:
            if self.mVerticalTrack is not None:
                return self.mVerticalTrack.getIntrinsicWidth()
            return self.mVerticalThumb.getIntrinsicWidth() if self.mVerticalThumb is not None else 0
        if self.mHorizontalTrack is not None:
            return self.mHorizontalTrack.getIntrinsicHeight()
        return self.mHorizontalThumb.getIntrinsicHeight() if self.mHorizontalThumb is not None else 0

    def mutate(self):
        if not self.mMutated and Drawable.mutate(self) is self:
            for drawable in (self.mVerticalTrack, self.mVerticalThumb, self.mHorizontalTrack, self.mHorizontalThumb):
                if drawable is not None:
                    drawable.mutate()
            self.mMutated = True
        return self

    def setAlpha(self, alpha):
        self.mAlpha = int(alpha)
        self.mHasSetAlpha = True
        for drawable in (self.mVerticalTrack, self.mVerticalThumb, self.mHorizontalTrack, self.mHorizontalThumb):
            if drawable is not None:
                drawable.setAlpha(self.mAlpha)

    def getAlpha(self):
        return self.mAlpha

    def setColorFilter(self, *arguments):
        if len(arguments) != 1:
            Drawable.setColorFilter(self, *arguments)
            return
        self.mColorFilter = arguments[0]
        self.mHasSetColorFilter = True
        for drawable in (self.mVerticalTrack, self.mVerticalThumb, self.mHorizontalTrack, self.mHorizontalThumb):
            if drawable is not None:
                drawable.setColorFilter(self.mColorFilter)

    def getColorFilter(self):
        return self.mColorFilter

    def getOpacity(self):
        return PixelFormat.TRANSLUCENT

    def invalidateDrawable(self, who):
        self.invalidateSelf()

    def scheduleDrawable(self, who, what, when):
        self.scheduleSelf(what, when)

    def unscheduleDrawable(self, who, what):
        self.unscheduleSelf(what)

    def toString(self):
        return 'ScrollBarDrawable: range=%d offset=%d extent=%d%s' % (self.mRange, self.mOffset, self.mExtent, ' V' if self.mVertical else ' H')


def default_thumb_drawable():
    from onegram.emulation.android_color_state import ColorStateList
    from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
    drawable = GradientDrawable()
    drawable.setShape(GradientDrawable.RECTANGLE)
    drawable.setColor(_signed(0x84ffffff))
    drawable.setTintList(ColorStateList.valueOf(_CONTROL_NORMAL_LIGHT))
    return drawable


def _signed(value):
    return value - 0x100000000 if value & 0x80000000 else value


_CONTROL_NORMAL_LIGHT = _signed(0x8a000000)
