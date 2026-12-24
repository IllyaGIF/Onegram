from onegram import jcollections, jvm
from onegram.emulation.android_color_state import ColorStateList, StateSet
from onegram.emulation.android_graphics_color import (BlendMode, BlendModeColorFilter, PorterDuffColorFilter, PorterDuffMode, blend_mode_from_native,
                                                      porter_duff_from_native)
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_rect import Insets, NinePatch, PixelFormat, Rect
from onegram.emulation.java_lang import WeakReference
from onegram.emulation.java_lang_core import float32
from onegram.jvm import JavaObject, java_class, java_interface

DENSITY_DEFAULT = 160
MAX_LEVEL = 10000
LAYOUT_DIRECTION_LTR = 0
LAYOUT_DIRECTION_RTL = 1
DEFAULT_TINT_MODE = PorterDuffMode.SRC_IN
DEFAULT_BLEND_MODE = BlendMode.SRC_IN


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _abstract(name):
    return _exc('java.lang.AbstractMethodError', name)


def _i32(value):
    return jcollections._int32(int(value))


def _gravity():
    from onegram.emulation.android_view import Gravity
    return Gravity


def apply_gravity(gravity, width, height, container, out_rect, layout_direction):
    _gravity().apply(gravity, width, height, container, out_rect, layout_direction)


def absolute_gravity(gravity, layout_direction):
    return _gravity().getAbsoluteGravity(gravity, layout_direction)


def scale_from_density(pixels, source_density, target_density, is_size=None):
    if is_size is None:
        return float32(float32(float32(pixels) * target_density) / source_density)
    pixels = int(pixels)
    if pixels == 0 or source_density == target_density:
        return pixels
    result = float32(float32(pixels * target_density) / float32(source_density))
    if not is_size:
        return int(result)
    rounded = _java_round(result)
    if rounded != 0:
        return rounded
    return 1 if pixels > 0 else -1


def _java_round(value):
    import math
    if value != value:
        return 0
    return int(math.floor(value + 0.5))


def resolve_density(resources, parent_density):
    density = parent_density if resources is None else resources.getDisplayMetrics().densityDpi
    return DENSITY_DEFAULT if density == 0 else density


def blend_mode_for(tint_mode):
    if tint_mode is None:
        return None
    return blend_mode_from_native(tint_mode.nativeInt)


def porter_duff_for(blend_mode):
    if blend_mode is None:
        return None
    return porter_duff_from_native(blend_mode.ordinal())


def constrain(value, low, high):
    return low if value < low else (high if value > high else value)


def lerp(start, stop, amount):
    return float32(start + float32(float32(stop - start) * amount))


def int_array(values):
    return jvm.array_type('int')(list(values))


def same_states(first, second):
    if first is second:
        return True
    if first is None or second is None:
        return False
    return len(first) == len(second) and all(a == b for a, b in zip(first, second))


@java_interface('android.graphics.drawable.Drawable$Callback')
class Callback(JavaObject):
    def invalidateDrawable(self, who):
        raise _abstract('invalidateDrawable')

    def scheduleDrawable(self, who, what, when):
        raise _abstract('scheduleDrawable')

    def unscheduleDrawable(self, who, what):
        raise _abstract('unscheduleDrawable')


@java_class('android.graphics.drawable.Drawable$ConstantState')
class ConstantState(JavaObject):
    def newDrawable(self, *arguments):
        if len(arguments) == 2:
            return self.newDrawable(arguments[0])
        if len(arguments) == 1:
            return self.newDrawable()
        raise _abstract('newDrawable')

    def getChangingConfigurations(self):
        raise _abstract('getChangingConfigurations')

    def canApplyTheme(self):
        return False


ZERO_BOUNDS_RECT = Rect()


@java_class('android.graphics.drawable.Drawable')
class Drawable(JavaObject):
    Callback = Callback
    ConstantState = ConstantState
    _state_set = StateSet.WILD_CARD
    _level = 0
    _changing_configurations = 0
    _bounds = ZERO_BOUNDS_RECT
    _callback = None
    _visible = True
    _layout_direction = 0
    mSrcDensityOverride = 0
    _set_blend_mode_invoked = False
    _set_tint_mode_invoked = False

    def __init__(self):
        self._state_set = StateSet.WILD_CARD
        self._level = 0
        self._changing_configurations = 0
        self._bounds = ZERO_BOUNDS_RECT
        self._callback = None
        self._visible = True
        self._layout_direction = 0
        self.mSrcDensityOverride = 0

    def draw(self, canvas):
        raise _abstract('draw')

    def setBounds(self, *arguments):
        if len(arguments) == 1:
            rect = arguments[0]
            left, top, right, bottom = rect.left, rect.top, rect.right, rect.bottom
        else:
            left, top, right, bottom = (_i32(value) for value in arguments)
        old_bounds = self._bounds
        if old_bounds is ZERO_BOUNDS_RECT:
            old_bounds = self._bounds = Rect()
        if old_bounds.left != left or old_bounds.top != top or old_bounds.right != right or old_bounds.bottom != bottom:
            if not old_bounds.isEmpty():
                self.invalidateSelf()
            self._bounds.set(left, top, right, bottom)
            self.onBoundsChange(self._bounds)

    def copyBounds(self, *target):
        if target:
            target[0].set(self._bounds)
            return None
        return Rect(self._bounds)

    def getBounds(self):
        if self._bounds is ZERO_BOUNDS_RECT:
            self._bounds = Rect()
        return self._bounds

    def getDirtyBounds(self):
        return self.getBounds()

    def setChangingConfigurations(self, configurations):
        self._changing_configurations = configurations

    def getChangingConfigurations(self):
        return self._changing_configurations

    def setDither(self, dither):
        pass

    def setFilterBitmap(self, filter_bitmap):
        pass

    def isFilterBitmap(self):
        return False

    def setCallback(self, callback):
        self._callback = WeakReference(callback) if callback is not None else None

    def getCallback(self):
        return self._callback.get() if self._callback is not None else None

    def invalidateSelf(self):
        callback = self.getCallback()
        if callback is not None:
            callback.invalidateDrawable(self)

    def scheduleSelf(self, what, when):
        callback = self.getCallback()
        if callback is not None:
            callback.scheduleDrawable(self, what, when)

    def unscheduleSelf(self, what):
        callback = self.getCallback()
        if callback is not None:
            callback.unscheduleDrawable(self, what)

    def getLayoutDirection(self):
        return self._layout_direction

    def setLayoutDirection(self, layout_direction):
        if self._layout_direction != layout_direction:
            self._layout_direction = layout_direction
            return self.onLayoutDirectionChanged(layout_direction)
        return False

    def onLayoutDirectionChanged(self, layout_direction):
        return False

    def setAlpha(self, alpha):
        raise _abstract('setAlpha')

    def getAlpha(self):
        return 0xFF

    def setXfermode(self, mode):
        pass

    def setColorFilter(self, *arguments):
        if len(arguments) == 2:
            color, mode = arguments
            existing = self.getColorFilter()
            if isinstance(existing, PorterDuffColorFilter) and existing.getColor() == color and existing.getMode() is mode:
                return
            self.setColorFilter(PorterDuffColorFilter(color, mode))
            return
        raise _abstract('setColorFilter')

    def setTint(self, tint_color):
        self.setTintList(ColorStateList.valueOf(tint_color))

    def setTintList(self, tint):
        pass

    def setTintMode(self, tint_mode):
        if not self._set_tint_mode_invoked:
            self._set_tint_mode_invoked = True
            mode = blend_mode_for(tint_mode)
            self.setTintBlendMode(mode if mode is not None else DEFAULT_BLEND_MODE)
            self._set_tint_mode_invoked = False

    def setTintBlendMode(self, blend_mode):
        if not self._set_blend_mode_invoked:
            self._set_blend_mode_invoked = True
            mode = porter_duff_for(blend_mode)
            self.setTintMode(mode if mode is not None else DEFAULT_TINT_MODE)
            self._set_blend_mode_invoked = False

    def getColorFilter(self):
        return None

    def clearColorFilter(self):
        self.setColorFilter(None)

    def setHotspot(self, x, y):
        pass

    def setHotspotBounds(self, left, top, right, bottom):
        pass

    def getHotspotBounds(self, out_rect):
        out_rect.set(self.getBounds())

    def isProjected(self):
        return False

    def isStateful(self):
        return False

    def hasFocusStateSpecified(self):
        return False

    def setState(self, state_set):
        if not same_states(self._state_set, state_set):
            self._state_set = state_set
            return self.onStateChange(state_set)
        return False

    def getState(self):
        return self._state_set

    def jumpToCurrentState(self):
        pass

    def getCurrent(self):
        return self

    def setLevel(self, level):
        if self._level != level:
            self._level = level
            return self.onLevelChange(level)
        return False

    def getLevel(self):
        return self._level

    def setVisible(self, visible, restart):
        changed = self._visible != visible
        if changed:
            self._visible = visible
            self.invalidateSelf()
        return changed

    def isVisible(self):
        return self._visible

    def setAutoMirrored(self, mirrored):
        pass

    def isAutoMirrored(self):
        return False

    def applyTheme(self, theme):
        pass

    def canApplyTheme(self):
        return False

    def getOpacity(self):
        raise _abstract('getOpacity')

    @staticmethod
    def resolveOpacity(op1, op2):
        if op1 == op2:
            return op1
        if op1 == PixelFormat.UNKNOWN or op2 == PixelFormat.UNKNOWN:
            return PixelFormat.UNKNOWN
        if op1 == PixelFormat.TRANSLUCENT or op2 == PixelFormat.TRANSLUCENT:
            return PixelFormat.TRANSLUCENT
        if op1 == PixelFormat.TRANSPARENT or op2 == PixelFormat.TRANSPARENT:
            return PixelFormat.TRANSPARENT
        return PixelFormat.OPAQUE

    def getTransparentRegion(self):
        return None

    def onStateChange(self, state):
        return False

    def onLevelChange(self, level):
        return False

    def onBoundsChange(self, bounds):
        pass

    def getIntrinsicWidth(self):
        return -1

    def getIntrinsicHeight(self):
        return -1

    def getMinimumWidth(self):
        intrinsic_width = self.getIntrinsicWidth()
        return intrinsic_width if intrinsic_width > 0 else 0

    def getMinimumHeight(self):
        intrinsic_height = self.getIntrinsicHeight()
        return intrinsic_height if intrinsic_height > 0 else 0

    def getPadding(self, padding):
        padding.set(0, 0, 0, 0)
        return False

    def getOpticalInsets(self):
        return Insets.NONE

    def getOutline(self, outline):
        outline.setRect(self.getBounds())
        outline.setAlpha(0)

    def mutate(self):
        return self

    def clearMutated(self):
        pass

    @staticmethod
    def createFromStream(stream, source_name):
        return Drawable.createFromResourceStream(None, None, stream, source_name, None)

    @staticmethod
    def createFromResourceStream(resources, value, stream, source_name, options=None):
        if stream is None:
            return None
        factory = jvm.python_class('android.graphics.BitmapFactory')
        if options is None:
            options = factory.Options()
        padding = Rect()
        options.inScreenDensity = resolve_density(resources, 0)
        bitmap = factory.decodeResourceStream(resources, value, stream, padding, options)
        if bitmap is None:
            return None
        chunk = bitmap.getNinePatchChunk()
        if chunk is None or not NinePatch.isNinePatchChunk(chunk):
            chunk = None
            padding = None
        optical_insets = Rect()
        bitmap.getOpticalInsets(optical_insets)
        return drawable_from_bitmap(resources, bitmap, chunk, padding, optical_insets, source_name)

    @staticmethod
    def createFromPath(path_name):
        if path_name is None:
            return None
        from onegram.emulation.java_io import FileInputStream, IOException
        try:
            stream = FileInputStream(path_name)
            try:
                return Drawable.createFromResourceStream(None, None, stream, path_name, None)
            finally:
                stream.close()
        except IOException:
            return None

    def setSrcDensityOverride(self, density):
        self.mSrcDensityOverride = density

    def getConstantState(self):
        return None

    def updateTintFilter(self, tint_filter, tint, tint_mode):
        if tint is None or tint_mode is None:
            return None
        color = tint.getColorForState(self.getState(), 0)
        if tint_filter is None or tint_filter.getColor() != color or tint_filter.getMode() is not tint_mode:
            return PorterDuffColorFilter(color, tint_mode)
        return tint_filter

    def updateBlendModeFilter(self, blend_filter, tint, blend_mode):
        if tint is None or blend_mode is None:
            return None
        color = tint.getColorForState(self.getState(), 0)
        if blend_filter is None or blend_filter.getColor() != color or blend_filter.getMode() is not blend_mode:
            return BlendModeColorFilter(color, blend_mode)
        return blend_filter

    @staticmethod
    def parseTintMode(value, default_mode):
        return _TINT_MODES.get(value, default_mode)

    @staticmethod
    def parseBlendMode(value, default_mode):
        return _BLEND_MODES.get(value, default_mode)


_TINT_MODES = {3: PorterDuffMode.SRC_OVER, 5: PorterDuffMode.SRC_IN, 9: PorterDuffMode.SRC_ATOP, 14: PorterDuffMode.MULTIPLY, 15: PorterDuffMode.SCREEN,
               16: PorterDuffMode.ADD}
_BLEND_MODES = {3: BlendMode.SRC_OVER, 5: BlendMode.SRC_IN, 9: BlendMode.SRC_ATOP, 14: BlendMode.MODULATE, 15: BlendMode.SCREEN, 16: BlendMode.PLUS}


def drawable_from_bitmap(resources, bitmap, chunk, padding, layout_bounds, source_name):
    from onegram.emulation.android_graphics_drawable_bitmap import BitmapDrawable, NinePatchDrawable
    if chunk is not None:
        return NinePatchDrawable(resources, bitmap, chunk, padding, layout_bounds, source_name)
    return BitmapDrawable(resources, bitmap)


def filter_arguments(drawable, base, arguments):
    if len(arguments) == 2:
        base.setColorFilter(drawable, *arguments)
        return None
    return arguments


@java_class('android.graphics.drawable.ColorDrawable$ColorState')
class ColorState(ConstantState):
    def __init__(self, state=None):
        if state is None:
            self.mThemeAttrs = None
            self.mBaseColor = 0
            self.mUseColor = 0
            self.mChangingConfigurations = 0
            self.mTint = None
            self.mBlendMode = DEFAULT_BLEND_MODE
        else:
            self.mThemeAttrs = state.mThemeAttrs
            self.mBaseColor = state.mBaseColor
            self.mUseColor = state.mUseColor
            self.mChangingConfigurations = state.mChangingConfigurations
            self.mTint = state.mTint
            self.mBlendMode = state.mBlendMode

    def canApplyTheme(self):
        return self.mThemeAttrs is not None or (self.mTint is not None and self.mTint.canApplyTheme())

    def newDrawable(self, *arguments):
        return ColorDrawable.from_state(self, arguments[0] if arguments else None)

    def getChangingConfigurations(self):
        return self.mChangingConfigurations | (self.mTint.getChangingConfigurations() if self.mTint is not None else 0)


@java_class('android.graphics.drawable.ColorDrawable')
class ColorDrawable(Drawable):
    def __init__(self, *arguments):
        Drawable.__init__(self)
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self._blend_mode_color_filter = None
        self._mutated = False
        self._color_state = ColorState()
        if arguments:
            self.setColor(arguments[0])

    @staticmethod
    def from_state(state, resources):
        drawable = ColorDrawable.__new__(ColorDrawable)
        Drawable.__init__(drawable)
        drawable._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        drawable._blend_mode_color_filter = None
        drawable._mutated = False
        drawable._color_state = state
        drawable._update_local_state(resources)
        return drawable

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self._color_state.getChangingConfigurations()

    def mutate(self):
        if not self._mutated and Drawable.mutate(self) is self:
            self._color_state = ColorState(self._color_state)
            self._mutated = True
        return self

    def clearMutated(self):
        Drawable.clearMutated(self)
        self._mutated = False

    def draw(self, canvas):
        color_filter = self._paint.getColorFilter()
        if (self._color_state.mUseColor >> 24) & 0xff != 0 or color_filter is not None or self._blend_mode_color_filter is not None:
            if color_filter is None:
                self._paint.setColorFilter(self._blend_mode_color_filter)
            self._paint.setColor(self._color_state.mUseColor)
            canvas.drawRect(self.getBounds(), self._paint)
            self._paint.setColorFilter(color_filter)

    def getColor(self):
        return self._color_state.mUseColor

    def setColor(self, color):
        color = _i32(color)
        if self._color_state.mBaseColor != color or self._color_state.mUseColor != color:
            self._color_state.mBaseColor = self._color_state.mUseColor = color
            self.invalidateSelf()

    def getAlpha(self):
        return (self._color_state.mUseColor >> 24) & 0xff

    def setAlpha(self, alpha):
        alpha = int(alpha)
        alpha += alpha >> 7
        base_alpha = (self._color_state.mBaseColor >> 24) & 0xff
        use_alpha = (base_alpha * alpha) >> 8
        use_color = _i32((self._color_state.mBaseColor & 0xffffff) | (use_alpha << 24))
        if self._color_state.mUseColor != use_color:
            self._color_state.mUseColor = use_color
            self.invalidateSelf()

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is not None:
            self._paint.setColorFilter(arguments[0])

    def getColorFilter(self):
        return self._paint.getColorFilter()

    def setTintList(self, tint):
        self._color_state.mTint = tint
        self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, tint, self._color_state.mBlendMode)
        self.invalidateSelf()

    def setTintBlendMode(self, blend_mode):
        self._color_state.mBlendMode = blend_mode
        self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, self._color_state.mTint, blend_mode)
        self.invalidateSelf()

    def onStateChange(self, state_set):
        state = self._color_state
        if state.mTint is not None and state.mBlendMode is not None:
            self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, state.mTint, state.mBlendMode)
            return True
        return False

    def isStateful(self):
        return self._color_state.mTint is not None and self._color_state.mTint.isStateful()

    def hasFocusStateSpecified(self):
        return self._color_state.mTint is not None and self._color_state.mTint.hasFocusStateSpecified()

    def setXfermode(self, mode):
        self._paint.setXfermode(mode)
        self.invalidateSelf()

    def getXfermode(self):
        return self._paint.getXfermode()

    def getOpacity(self):
        if self._blend_mode_color_filter is not None or self._paint.getColorFilter() is not None:
            return PixelFormat.TRANSLUCENT
        alpha = (self._color_state.mUseColor >> 24) & 0xff
        if alpha == 255:
            return PixelFormat.OPAQUE
        if alpha == 0:
            return PixelFormat.TRANSPARENT
        return PixelFormat.TRANSLUCENT

    def getOutline(self, outline):
        outline.setRect(self.getBounds())
        outline.setAlpha(self.getAlpha() / 255.0)

    def canApplyTheme(self):
        return self._color_state.canApplyTheme() or Drawable.canApplyTheme(self)

    def applyTheme(self, theme):
        Drawable.applyTheme(self, theme)
        state = self._color_state
        if state.mTint is not None and state.mTint.canApplyTheme():
            state.mTint = state.mTint.obtainForTheme(theme)
        self._update_local_state(theme.getResources())

    def getConstantState(self):
        return self._color_state

    def _update_local_state(self, resources):
        self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, self._color_state.mTint,
                                                                   self._color_state.mBlendMode)


@java_class('android.graphics.drawable.DrawableWrapper$DrawableWrapperState')
class DrawableWrapperState(ConstantState):
    def __init__(self, orig, resources):
        self.mThemeAttrs = None
        self.mChangingConfigurations = 0
        self.mDensity = DENSITY_DEFAULT
        self.mSrcDensityOverride = 0
        self.mDrawableState = None
        if orig is not None:
            self.mThemeAttrs = orig.mThemeAttrs
            self.mChangingConfigurations = orig.mChangingConfigurations
            self.mDrawableState = orig.mDrawableState
            self.mSrcDensityOverride = orig.mSrcDensityOverride
        if resources is not None:
            density = resources.getDisplayMetrics().densityDpi
        elif orig is not None:
            density = orig.mDensity
        else:
            density = 0
        self.mDensity = DENSITY_DEFAULT if density == 0 else density

    def setDensity(self, target_density):
        if self.mDensity != target_density:
            source_density = self.mDensity
            self.mDensity = target_density
            self.onDensityChanged(source_density, target_density)

    def onDensityChanged(self, source_density, target_density):
        pass

    def canApplyTheme(self):
        return self.mThemeAttrs is not None or (self.mDrawableState is not None and self.mDrawableState.canApplyTheme())

    def newDrawable(self, *arguments):
        if len(arguments) == 2:
            return self.newDrawable(arguments[0])
        if not arguments:
            return self.newDrawable(None)
        raise _abstract('newDrawable')

    def getChangingConfigurations(self):
        return self.mChangingConfigurations | (self.mDrawableState.getChangingConfigurations() if self.mDrawableState is not None else 0)

    def canConstantState(self):
        return self.mDrawableState is not None


@java_class('android.graphics.drawable.DrawableWrapper')
class DrawableWrapper(Drawable):
    def __init__(self, drawable):
        Drawable.__init__(self)
        self._wrapper_state = None
        self._drawable = None
        self._wrapper_mutated = False
        self.setDrawable(drawable)

    def init_from_state(self, state, resources):
        Drawable.__init__(self)
        self._wrapper_state = state
        self._drawable = None
        self._wrapper_mutated = False
        if state is not None and state.mDrawableState is not None:
            self.setDrawable(state.mDrawableState.newDrawable(resources))

    def setXfermode(self, mode):
        if self._drawable is not None:
            self._drawable.setXfermode(mode)

    def setDrawable(self, drawable):
        if self._drawable is not None:
            self._drawable.setCallback(None)
        self._drawable = drawable
        if drawable is not None:
            drawable.setCallback(self)
            drawable.setVisible(self.isVisible(), True)
            drawable.setState(self.getState())
            drawable.setLevel(self.getLevel())
            drawable.setBounds(self.getBounds())
            drawable.setLayoutDirection(self.getLayoutDirection())
            if self._wrapper_state is not None:
                self._wrapper_state.mDrawableState = drawable.getConstantState()
        self.invalidateSelf()

    def getDrawable(self):
        return self._drawable

    def applyTheme(self, theme):
        Drawable.applyTheme(self, theme)
        if self._drawable is not None and self._drawable.canApplyTheme():
            self._drawable.applyTheme(theme)
        state = self._wrapper_state
        if state is None:
            return
        density = theme.getResources().getDisplayMetrics().densityDpi
        state.setDensity(DENSITY_DEFAULT if density == 0 else density)

    def canApplyTheme(self):
        return (self._wrapper_state is not None and self._wrapper_state.canApplyTheme()) or Drawable.canApplyTheme(self)

    def invalidateDrawable(self, who):
        callback = self.getCallback()
        if callback is not None:
            callback.invalidateDrawable(self)

    def scheduleDrawable(self, who, what, when):
        callback = self.getCallback()
        if callback is not None:
            callback.scheduleDrawable(self, what, when)

    def unscheduleDrawable(self, who, what):
        callback = self.getCallback()
        if callback is not None:
            callback.unscheduleDrawable(self, what)

    def draw(self, canvas):
        if self._drawable is not None:
            self._drawable.draw(canvas)

    def getChangingConfigurations(self):
        return (Drawable.getChangingConfigurations(self) | (self._wrapper_state.getChangingConfigurations() if self._wrapper_state is not None else 0)
                | self._drawable.getChangingConfigurations())

    def getPadding(self, padding):
        return self._drawable is not None and self._drawable.getPadding(padding)

    def getOpticalInsets(self):
        return self._drawable.getOpticalInsets() if self._drawable is not None else Insets.NONE

    def setHotspot(self, x, y):
        if self._drawable is not None:
            self._drawable.setHotspot(x, y)

    def setHotspotBounds(self, left, top, right, bottom):
        if self._drawable is not None:
            self._drawable.setHotspotBounds(left, top, right, bottom)

    def getHotspotBounds(self, out_rect):
        if self._drawable is not None:
            self._drawable.getHotspotBounds(out_rect)
        else:
            out_rect.set(self.getBounds())

    def setVisible(self, visible, restart):
        super_changed = Drawable.setVisible(self, visible, restart)
        changed = self._drawable is not None and self._drawable.setVisible(visible, restart)
        return super_changed | changed

    def setAlpha(self, alpha):
        if self._drawable is not None:
            self._drawable.setAlpha(alpha)

    def getAlpha(self):
        return self._drawable.getAlpha() if self._drawable is not None else 255

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is not None and self._drawable is not None:
            self._drawable.setColorFilter(arguments[0])

    def getColorFilter(self):
        drawable = self.getDrawable()
        if drawable is not None:
            return drawable.getColorFilter()
        return Drawable.getColorFilter(self)

    def setTintList(self, tint):
        if self._drawable is not None:
            self._drawable.setTintList(tint)

    def setTintBlendMode(self, blend_mode):
        if self._drawable is not None:
            self._drawable.setTintBlendMode(blend_mode)

    def onLayoutDirectionChanged(self, layout_direction):
        return self._drawable is not None and self._drawable.setLayoutDirection(layout_direction)

    def getOpacity(self):
        return self._drawable.getOpacity() if self._drawable is not None else PixelFormat.TRANSPARENT

    def isStateful(self):
        return self._drawable is not None and self._drawable.isStateful()

    def hasFocusStateSpecified(self):
        return self._drawable is not None and self._drawable.hasFocusStateSpecified()

    def onStateChange(self, state):
        if self._drawable is not None and self._drawable.isStateful():
            changed = self._drawable.setState(state)
            if changed:
                self.onBoundsChange(self.getBounds())
            return changed
        return False

    def jumpToCurrentState(self):
        if self._drawable is not None:
            self._drawable.jumpToCurrentState()

    def onLevelChange(self, level):
        return self._drawable is not None and self._drawable.setLevel(level)

    def onBoundsChange(self, bounds):
        if self._drawable is not None:
            self._drawable.setBounds(bounds)

    def getIntrinsicWidth(self):
        return self._drawable.getIntrinsicWidth() if self._drawable is not None else -1

    def getIntrinsicHeight(self):
        return self._drawable.getIntrinsicHeight() if self._drawable is not None else -1

    def getOutline(self, outline):
        if self._drawable is not None:
            self._drawable.getOutline(outline)
        else:
            Drawable.getOutline(self, outline)

    def getConstantState(self):
        if self._wrapper_state is not None and self._wrapper_state.canConstantState():
            self._wrapper_state.mChangingConfigurations = self.getChangingConfigurations()
            return self._wrapper_state
        return None

    def mutate(self):
        if not self._wrapper_mutated and Drawable.mutate(self) is self:
            self._wrapper_state = self.mutateConstantState()
            if self._drawable is not None:
                self._drawable.mutate()
            if self._wrapper_state is not None:
                self._wrapper_state.mDrawableState = self._drawable.getConstantState() if self._drawable is not None else None
            self._wrapper_mutated = True
        return self

    def mutateConstantState(self):
        return self._wrapper_state

    def clearMutated(self):
        Drawable.clearMutated(self)
        if self._drawable is not None:
            self._drawable.clearMutated()
        self._wrapper_mutated = False


@java_class('android.graphics.drawable.InsetDrawable$InsetValue')
class InsetValue(JavaObject):
    def __init__(self, fraction=0.0, dimension=0):
        self.mFraction = float32(fraction)
        self.mDimension = int(dimension)

    def getDimension(self, bound_size):
        return _i32(int(float32(bound_size * self.mFraction)) + self.mDimension)

    def scaleFromDensity(self, source_density, target_density):
        if self.mDimension != 0:
            from onegram.emulation.android_graphics_bitmap import scale_from_density as bitmap_scale
            self.mDimension = bitmap_scale(self.mDimension, source_density, target_density)

    def clone(self):
        return InsetValue(self.mFraction, self.mDimension)


@java_class('android.graphics.drawable.InsetDrawable$InsetState')
class InsetState(DrawableWrapperState):
    def __init__(self, orig, resources):
        DrawableWrapperState.__init__(self, orig, resources)
        if orig is not None:
            self.mInsetLeft = orig.mInsetLeft.clone()
            self.mInsetTop = orig.mInsetTop.clone()
            self.mInsetRight = orig.mInsetRight.clone()
            self.mInsetBottom = orig.mInsetBottom.clone()
            if orig.mDensity != self.mDensity:
                self._apply_density_scaling(orig.mDensity, self.mDensity)
        else:
            self.mInsetLeft = InsetValue()
            self.mInsetTop = InsetValue()
            self.mInsetRight = InsetValue()
            self.mInsetBottom = InsetValue()

    def onDensityChanged(self, source_density, target_density):
        DrawableWrapperState.onDensityChanged(self, source_density, target_density)
        self._apply_density_scaling(source_density, target_density)

    def _apply_density_scaling(self, source_density, target_density):
        self.mInsetLeft.scaleFromDensity(source_density, target_density)
        self.mInsetTop.scaleFromDensity(source_density, target_density)
        self.mInsetRight.scaleFromDensity(source_density, target_density)
        self.mInsetBottom.scaleFromDensity(source_density, target_density)

    def newDrawable(self, *arguments):
        resources = arguments[0] if arguments else None
        state = self
        if resources is not None:
            density = resources.getDisplayMetrics().densityDpi
            if (DENSITY_DEFAULT if density == 0 else density) != self.mDensity:
                state = InsetState(self, resources)
        return InsetDrawable.from_state(state, resources)


@java_class('android.graphics.drawable.InsetDrawable')
class InsetDrawable(DrawableWrapper):
    def __init__(self, drawable, *insets):
        state = InsetState(None, None)
        self._init_inset(state, None)
        if len(insets) == 1:
            insets = insets * 4
        if all(isinstance(value, int) for value in insets):
            state.mInsetLeft = InsetValue(0.0, insets[0])
            state.mInsetTop = InsetValue(0.0, insets[1])
            state.mInsetRight = InsetValue(0.0, insets[2])
            state.mInsetBottom = InsetValue(0.0, insets[3])
        else:
            state.mInsetLeft = InsetValue(insets[0], 0)
            state.mInsetTop = InsetValue(insets[1], 0)
            state.mInsetRight = InsetValue(insets[2], 0)
            state.mInsetBottom = InsetValue(insets[3], 0)
        self.setDrawable(drawable)

    def _init_inset(self, state, resources):
        self._tmp_rect = Rect()
        self._tmp_inset_rect = Rect()
        self._inset_state = state
        self.init_from_state(state, resources)

    @staticmethod
    def from_state(state, resources):
        drawable = InsetDrawable.__new__(InsetDrawable)
        drawable._init_inset(state, resources)
        return drawable

    def _get_insets(self, out):
        bounds = self.getBounds()
        out.left = self._inset_state.mInsetLeft.getDimension(bounds.width())
        out.right = self._inset_state.mInsetRight.getDimension(bounds.width())
        out.top = self._inset_state.mInsetTop.getDimension(bounds.height())
        out.bottom = self._inset_state.mInsetBottom.getDimension(bounds.height())

    def getPadding(self, padding):
        pad = DrawableWrapper.getPadding(self, padding)
        insets = self._tmp_inset_rect
        self._get_insets(insets)
        padding.left = _i32(padding.left + insets.left)
        padding.right = _i32(padding.right + insets.right)
        padding.top = _i32(padding.top + insets.top)
        padding.bottom = _i32(padding.bottom + insets.bottom)
        return pad or (insets.left | insets.right | insets.top | insets.bottom) != 0

    def getOpticalInsets(self):
        content_insets = DrawableWrapper.getOpticalInsets(self)
        insets = self._tmp_inset_rect
        self._get_insets(insets)
        return Insets.of(content_insets.left + insets.left, content_insets.top + insets.top, content_insets.right + insets.right,
                         content_insets.bottom + insets.bottom)

    def getOpacity(self):
        opacity = self.getDrawable().getOpacity()
        insets = self._tmp_inset_rect
        self._get_insets(insets)
        if opacity == PixelFormat.OPAQUE and (insets.left > 0 or insets.top > 0 or insets.right > 0 or insets.bottom > 0):
            return PixelFormat.TRANSLUCENT
        return opacity

    def onBoundsChange(self, bounds):
        rect = self._tmp_rect
        rect.set(bounds)
        rect.left = _i32(rect.left + self._inset_state.mInsetLeft.getDimension(bounds.width()))
        rect.top = _i32(rect.top + self._inset_state.mInsetTop.getDimension(bounds.height()))
        rect.right = _i32(rect.right - self._inset_state.mInsetRight.getDimension(bounds.width()))
        rect.bottom = _i32(rect.bottom - self._inset_state.mInsetBottom.getDimension(bounds.height()))
        DrawableWrapper.onBoundsChange(self, rect)

    def getIntrinsicWidth(self):
        child_width = self.getDrawable().getIntrinsicWidth()
        fraction = float32(self._inset_state.mInsetLeft.mFraction + self._inset_state.mInsetRight.mFraction)
        if child_width < 0 or fraction >= 1:
            return -1
        return _i32(int(float32(child_width / float32(1 - fraction))) + self._inset_state.mInsetLeft.mDimension
                    + self._inset_state.mInsetRight.mDimension)

    def getIntrinsicHeight(self):
        child_height = self.getDrawable().getIntrinsicHeight()
        fraction = float32(self._inset_state.mInsetTop.mFraction + self._inset_state.mInsetBottom.mFraction)
        if child_height < 0 or fraction >= 1:
            return -1
        return _i32(int(float32(child_height / float32(1 - fraction))) + self._inset_state.mInsetTop.mDimension
                    + self._inset_state.mInsetBottom.mDimension)

    def getOutline(self, outline):
        self.getDrawable().getOutline(outline)

    def mutateConstantState(self):
        self._inset_state = InsetState(self._inset_state, None)
        return self._inset_state


@java_class('android.graphics.drawable.ScaleDrawable$ScaleState')
class ScaleState(DrawableWrapperState):
    DO_NOT_SCALE = -1.0

    def __init__(self, orig, resources):
        DrawableWrapperState.__init__(self, orig, resources)
        self.mScaleWidth = ScaleState.DO_NOT_SCALE
        self.mScaleHeight = ScaleState.DO_NOT_SCALE
        self.mGravity = 0x03
        self.mUseIntrinsicSizeAsMin = False
        self.mInitialLevel = 0
        if orig is not None:
            self.mScaleWidth = orig.mScaleWidth
            self.mScaleHeight = orig.mScaleHeight
            self.mGravity = orig.mGravity
            self.mUseIntrinsicSizeAsMin = orig.mUseIntrinsicSizeAsMin
            self.mInitialLevel = orig.mInitialLevel

    def newDrawable(self, *arguments):
        return ScaleDrawable.from_state(self, arguments[0] if arguments else None)


def _scaled_reduction(size, level, scale):
    return int(float32(float32(float32(_i32(size * (MAX_LEVEL - level))) * scale) / MAX_LEVEL))


@java_class('android.graphics.drawable.ScaleDrawable')
class ScaleDrawable(DrawableWrapper):
    def __init__(self, drawable, gravity, scale_width, scale_height):
        state = ScaleState(None, None)
        self._init_scale(state, None)
        state.mGravity = int(gravity)
        state.mScaleWidth = float32(scale_width)
        state.mScaleHeight = float32(scale_height)
        self.setDrawable(drawable)

    def _init_scale(self, state, resources):
        self._tmp_rect = Rect()
        self._scale_state = state
        self.init_from_state(state, resources)
        self.setLevel(state.mInitialLevel)

    @staticmethod
    def from_state(state, resources):
        drawable = ScaleDrawable.__new__(ScaleDrawable)
        drawable._init_scale(state, resources)
        return drawable

    def draw(self, canvas):
        drawable = self.getDrawable()
        if drawable is not None and drawable.getLevel() != 0:
            drawable.draw(canvas)

    def getOpacity(self):
        drawable = self.getDrawable()
        if drawable.getLevel() == 0:
            return PixelFormat.TRANSPARENT
        opacity = drawable.getOpacity()
        if opacity == PixelFormat.OPAQUE and drawable.getLevel() < MAX_LEVEL:
            return PixelFormat.TRANSLUCENT
        return opacity

    def onLevelChange(self, level):
        DrawableWrapper.onLevelChange(self, level)
        self.onBoundsChange(self.getBounds())
        self.invalidateSelf()
        return True

    def onBoundsChange(self, bounds):
        drawable = self.getDrawable()
        rect = self._tmp_rect
        use_minimum = self._scale_state.mUseIntrinsicSizeAsMin
        level = self.getLevel()
        width = bounds.width()
        if self._scale_state.mScaleWidth > 0:
            intrinsic = drawable.getIntrinsicWidth() if use_minimum else 0
            width -= _scaled_reduction(width - intrinsic, level, self._scale_state.mScaleWidth)
        height = bounds.height()
        if self._scale_state.mScaleHeight > 0:
            intrinsic = drawable.getIntrinsicHeight() if use_minimum else 0
            height -= _scaled_reduction(height - intrinsic, level, self._scale_state.mScaleHeight)
        apply_gravity(self._scale_state.mGravity, width, height, bounds, rect, self.getLayoutDirection())
        if width > 0 and height > 0:
            drawable.setBounds(rect.left, rect.top, rect.right, rect.bottom)

    def mutateConstantState(self):
        self._scale_state = ScaleState(self._scale_state, None)
        return self._scale_state


@java_class('android.graphics.drawable.ClipDrawable$ClipState')
class ClipState(DrawableWrapperState):
    def __init__(self, orig, resources):
        DrawableWrapperState.__init__(self, orig, resources)
        self.mOrientation = ClipDrawable.HORIZONTAL
        self.mGravity = 0x03
        if orig is not None:
            self.mOrientation = orig.mOrientation
            self.mGravity = orig.mGravity

    def newDrawable(self, *arguments):
        return ClipDrawable.from_state(self, arguments[0] if arguments else None)


def _java_idiv(numerator, denominator):
    quotient = abs(numerator) // abs(denominator)
    return quotient if (numerator < 0) == (denominator < 0) else -quotient


@java_class('android.graphics.drawable.ClipDrawable')
class ClipDrawable(DrawableWrapper):
    HORIZONTAL = 1
    VERTICAL = 2

    def __init__(self, drawable, gravity, orientation):
        state = ClipState(None, None)
        self._init_clip(state, None)
        state.mGravity = int(gravity)
        state.mOrientation = int(orientation)
        self.setDrawable(drawable)

    def _init_clip(self, state, resources):
        self._tmp_rect = Rect()
        self._clip_state = state
        self.init_from_state(state, resources)

    @staticmethod
    def from_state(state, resources):
        drawable = ClipDrawable.__new__(ClipDrawable)
        drawable._init_clip(state, resources)
        return drawable

    def onLevelChange(self, level):
        DrawableWrapper.onLevelChange(self, level)
        self.invalidateSelf()
        return True

    def getOpacity(self):
        drawable = self.getDrawable()
        opacity = drawable.getOpacity()
        if opacity == PixelFormat.TRANSPARENT or drawable.getLevel() == 0:
            return PixelFormat.TRANSPARENT
        if self.getLevel() >= MAX_LEVEL:
            return drawable.getOpacity()
        return PixelFormat.TRANSLUCENT

    def draw(self, canvas):
        drawable = self.getDrawable()
        if drawable.getLevel() == 0:
            return
        rect = self._tmp_rect
        bounds = self.getBounds()
        level = self.getLevel()
        width = bounds.width()
        if self._clip_state.mOrientation & ClipDrawable.HORIZONTAL:
            width -= _java_idiv(_i32(width * (MAX_LEVEL - level)), MAX_LEVEL)
        height = bounds.height()
        if self._clip_state.mOrientation & ClipDrawable.VERTICAL:
            height -= _java_idiv(_i32(height * (MAX_LEVEL - level)), MAX_LEVEL)
        apply_gravity(self._clip_state.mGravity, width, height, bounds, rect, self.getLayoutDirection())
        if width > 0 and height > 0:
            canvas.save()
            canvas.clipRect(rect)
            drawable.draw(canvas)
            canvas.restore()

    def mutateConstantState(self):
        self._clip_state = ClipState(self._clip_state, None)
        return self._clip_state


@java_class('android.graphics.drawable.RotateDrawable$RotateState')
class RotateState(DrawableWrapperState):
    def __init__(self, orig, resources):
        DrawableWrapperState.__init__(self, orig, resources)
        self.mPivotXRel = True
        self.mPivotX = 0.5
        self.mPivotYRel = True
        self.mPivotY = 0.5
        self.mFromDegrees = 0.0
        self.mToDegrees = 360.0
        self.mCurrentDegrees = 0.0
        if orig is not None:
            self.mPivotXRel = orig.mPivotXRel
            self.mPivotX = orig.mPivotX
            self.mPivotYRel = orig.mPivotYRel
            self.mPivotY = orig.mPivotY
            self.mFromDegrees = orig.mFromDegrees
            self.mToDegrees = orig.mToDegrees
            self.mCurrentDegrees = orig.mCurrentDegrees

    def newDrawable(self, *arguments):
        return RotateDrawable.from_state(self, arguments[0] if arguments else None)


@java_class('android.graphics.drawable.RotateDrawable')
class RotateDrawable(DrawableWrapper):
    def __init__(self):
        self._init_rotate(RotateState(None, None), None)

    def _init_rotate(self, state, resources):
        self._rotate_state = state
        self.init_from_state(state, resources)

    @staticmethod
    def from_state(state, resources):
        drawable = RotateDrawable.__new__(RotateDrawable)
        drawable._init_rotate(state, resources)
        return drawable

    def draw(self, canvas):
        drawable = self.getDrawable()
        bounds = drawable.getBounds()
        width = bounds.right - bounds.left
        height = bounds.bottom - bounds.top
        state = self._rotate_state
        pivot_x = float32(width * state.mPivotX) if state.mPivotXRel else state.mPivotX
        pivot_y = float32(height * state.mPivotY) if state.mPivotYRel else state.mPivotY
        save_count = canvas.save()
        canvas.rotate(state.mCurrentDegrees, float32(pivot_x + bounds.left), float32(pivot_y + bounds.top))
        drawable.draw(canvas)
        canvas.restoreToCount(save_count)

    def _set_state_value(self, name, value):
        if getattr(self._rotate_state, name) != value:
            setattr(self._rotate_state, name, value)
            self.invalidateSelf()

    def setFromDegrees(self, degrees):
        self._set_state_value('mFromDegrees', float32(degrees))

    def getFromDegrees(self):
        return self._rotate_state.mFromDegrees

    def setToDegrees(self, degrees):
        self._set_state_value('mToDegrees', float32(degrees))

    def getToDegrees(self):
        return self._rotate_state.mToDegrees

    def setPivotX(self, pivot_x):
        self._set_state_value('mPivotX', float32(pivot_x))

    def getPivotX(self):
        return self._rotate_state.mPivotX

    def setPivotXRelative(self, relative):
        self._set_state_value('mPivotXRel', bool(relative))

    def isPivotXRelative(self):
        return self._rotate_state.mPivotXRel

    def setPivotY(self, pivot_y):
        self._set_state_value('mPivotY', float32(pivot_y))

    def getPivotY(self):
        return self._rotate_state.mPivotY

    def setPivotYRelative(self, relative):
        self._set_state_value('mPivotYRel', bool(relative))

    def isPivotYRelative(self):
        return self._rotate_state.mPivotYRel

    def onLevelChange(self, level):
        DrawableWrapper.onLevelChange(self, level)
        value = float32(level / float32(MAX_LEVEL))
        self._rotate_state.mCurrentDegrees = lerp(self._rotate_state.mFromDegrees, self._rotate_state.mToDegrees, value)
        self.invalidateSelf()
        return True

    def mutateConstantState(self):
        self._rotate_state = RotateState(self._rotate_state, None)
        return self._rotate_state


@java_class('android.graphics.drawable.ColorStateListDrawable$ColorStateListDrawableState')
class ColorStateListDrawableState(ConstantState):
    def __init__(self, state=None):
        self.mColor = None
        self.mTint = None
        self.mAlpha = -1
        self.mBlendMode = DEFAULT_BLEND_MODE
        self.mChangingConfigurations = 0
        if state is not None:
            self.mColor = state.mColor
            self.mTint = state.mTint
            self.mAlpha = state.mAlpha
            self.mBlendMode = state.mBlendMode
            self.mChangingConfigurations = state.mChangingConfigurations

    def newDrawable(self, *arguments):
        return ColorStateListDrawable.from_state(self)

    def getChangingConfigurations(self):
        return (self.mChangingConfigurations | (self.mColor.getChangingConfigurations() if self.mColor is not None else 0)
                | (self.mTint.getChangingConfigurations() if self.mTint is not None else 0))

    def isStateful(self):
        return (self.mColor is not None and self.mColor.isStateful()) or (self.mTint is not None and self.mTint.isStateful())

    def hasFocusStateSpecified(self):
        return ((self.mColor is not None and self.mColor.hasFocusStateSpecified())
                or (self.mTint is not None and self.mTint.hasFocusStateSpecified()))

    def canApplyTheme(self):
        return (self.mColor is not None and self.mColor.canApplyTheme()) or (self.mTint is not None and self.mTint.canApplyTheme())


@java_class('android.graphics.drawable.ColorStateListDrawable')
class ColorStateListDrawable(Drawable):
    def __init__(self, *arguments):
        Drawable.__init__(self)
        self._mutated = False
        self._list_state = ColorStateListDrawableState()
        self._initialize_color_drawable()
        if arguments:
            self.setColorStateList(arguments[0])

    @staticmethod
    def from_state(state):
        drawable = ColorStateListDrawable.__new__(ColorStateListDrawable)
        Drawable.__init__(drawable)
        drawable._mutated = False
        drawable._list_state = state
        drawable._initialize_color_drawable()
        drawable.onStateChange(drawable.getState())
        return drawable

    def _initialize_color_drawable(self):
        self._color_drawable = ColorDrawable()
        self._color_drawable.setCallback(self)
        if self._list_state.mTint is not None:
            self._color_drawable.setTintList(self._list_state.mTint)
        if self._list_state.mBlendMode is not DEFAULT_BLEND_MODE:
            self._color_drawable.setTintBlendMode(self._list_state.mBlendMode)

    def draw(self, canvas):
        self._color_drawable.draw(canvas)

    def getAlpha(self):
        return self._color_drawable.getAlpha()

    def isStateful(self):
        return self._list_state.isStateful()

    def hasFocusStateSpecified(self):
        return self._list_state.hasFocusStateSpecified()

    def getCurrent(self):
        return self._color_drawable

    def canApplyTheme(self):
        return Drawable.canApplyTheme(self) or self._list_state.canApplyTheme()

    def setAlpha(self, alpha):
        self._list_state.mAlpha = int(alpha)
        self.onStateChange(self.getState())

    def clearAlpha(self):
        self._list_state.mAlpha = -1
        self.onStateChange(self.getState())

    def setTintList(self, tint):
        self._list_state.mTint = tint
        self._color_drawable.setTintList(tint)
        self.onStateChange(self.getState())

    def setTintBlendMode(self, blend_mode):
        self._list_state.mBlendMode = blend_mode
        self._color_drawable.setTintBlendMode(blend_mode)
        self.onStateChange(self.getState())

    def getColorFilter(self):
        return self._color_drawable.getColorFilter()

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is not None:
            self._color_drawable.setColorFilter(arguments[0])

    def getOpacity(self):
        return self._color_drawable.getOpacity()

    def onBoundsChange(self, bounds):
        Drawable.onBoundsChange(self, bounds)
        self._color_drawable.setBounds(bounds)

    def onStateChange(self, state):
        if self._list_state.mColor is not None:
            color = self._list_state.mColor.getColorForState(state, self._list_state.mColor.getDefaultColor())
            if self._list_state.mAlpha != -1:
                color = _i32((color & 0xFFFFFF) | (constrain(self._list_state.mAlpha, 0, 255) << 24))
            if color != self._color_drawable.getColor():
                self._color_drawable.setColor(color)
                self._color_drawable.setState(state)
                return True
            return self._color_drawable.setState(state)
        return False

    def invalidateDrawable(self, who):
        if who is self._color_drawable and self.getCallback() is not None:
            self.getCallback().invalidateDrawable(self)

    def scheduleDrawable(self, who, what, when):
        if who is self._color_drawable and self.getCallback() is not None:
            self.getCallback().scheduleDrawable(self, what, when)

    def unscheduleDrawable(self, who, what):
        if who is self._color_drawable and self.getCallback() is not None:
            self.getCallback().unscheduleDrawable(self, what)

    def getConstantState(self):
        state = self._list_state
        state.mChangingConfigurations = state.mChangingConfigurations | (self.getChangingConfigurations() & ~state.getChangingConfigurations())
        return state

    def getColorStateList(self):
        if self._list_state.mColor is None:
            return ColorStateList.valueOf(self._color_drawable.getColor())
        return self._list_state.mColor

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self._list_state.getChangingConfigurations()

    def mutate(self):
        if not self._mutated and Drawable.mutate(self) is self:
            self._list_state = ColorStateListDrawableState(self._list_state)
            self._mutated = True
        return self

    def clearMutated(self):
        Drawable.clearMutated(self)
        self._mutated = False

    def setColorStateList(self, color_state_list):
        self._list_state.mColor = color_state_list
        self.onStateChange(self.getState())


@java_class('android.graphics.drawable.PictureDrawable')
class PictureDrawable(Drawable):
    def __init__(self, picture):
        Drawable.__init__(self)
        self._picture = picture

    def getPicture(self):
        return self._picture

    def setPicture(self, picture):
        self._picture = picture

    def draw(self, canvas):
        if self._picture is not None:
            bounds = self.getBounds()
            canvas.save()
            canvas.clipRect(bounds)
            canvas.translate(float(bounds.left), float(bounds.top))
            canvas.drawPicture(self._picture)
            canvas.restore()

    def getIntrinsicWidth(self):
        return self._picture.getWidth() if self._picture is not None else -1

    def getIntrinsicHeight(self):
        return self._picture.getHeight() if self._picture is not None else -1

    def getOpacity(self):
        return PixelFormat.TRANSLUCENT

    def setColorFilter(self, *arguments):
        filter_arguments(self, Drawable, arguments)

    def setAlpha(self, alpha):
        pass


@java_interface('android.graphics.drawable.Animatable')
class Animatable(JavaObject):
    def start(self):
        raise _abstract('start')

    def stop(self):
        raise _abstract('stop')

    def isRunning(self):
        raise _abstract('isRunning')


@java_class('android.graphics.drawable.Animatable2$AnimationCallback')
class AnimationCallback(JavaObject):
    def onAnimationStart(self, drawable):
        pass

    def onAnimationEnd(self, drawable):
        pass


@java_interface('android.graphics.drawable.Animatable2')
class Animatable2(Animatable):
    AnimationCallback = AnimationCallback

    def registerAnimationCallback(self, callback):
        raise _abstract('registerAnimationCallback')

    def unregisterAnimationCallback(self, callback):
        raise _abstract('unregisterAnimationCallback')

    def clearAnimationCallbacks(self):
        raise _abstract('clearAnimationCallbacks')
