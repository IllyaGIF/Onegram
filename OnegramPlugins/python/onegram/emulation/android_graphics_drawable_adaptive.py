from onegram.emulation.android_graphics_drawable import ConstantState, Drawable, filter_arguments, resolve_density
from onegram.emulation.android_graphics_drawable_vector import PathParser
from onegram.emulation.android_graphics_geometry import Matrix, Path, Region
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_rect import PixelFormat, Rect
from onegram.emulation.java_lang_core import float32
from onegram.jvm import JavaObject, java_class

CONFIG_ICON_MASK = 'M50 0C77.6 0 100 22.4 100 50C100 77.6 77.6 100 50 100C22.4 100 0 77.6 0 50C0 22.4 22.4 0 50 0Z'
MASK_SIZE = 100.0
SAFEZONE_SCALE = float32(66.0 / 72.0)
EXTRA_INSET_PERCENTAGE = float32(1 / 4.0)
DEFAULT_VIEW_PORT_SCALE = float32(1.0 / float32(1 + 2 * EXTRA_INSET_PERCENTAGE))
BACKGROUND_ID = 0
FOREGROUND_ID = 1
MONOCHROME_ID = 2
N_CHILDREN = 3


@java_class('android.graphics.drawable.AdaptiveIconDrawable$ChildDrawable')
class AdaptiveChildDrawable(JavaObject):
    def __init__(self, *arguments):
        self.mDrawable = None
        self.mThemeAttrs = None
        if len(arguments) == 1:
            self.mDensity = arguments[0]
            return
        orig, owner, resources = arguments
        drawable = orig.mDrawable
        clone = None
        if drawable is not None:
            state = drawable.getConstantState()
            if state is None:
                clone = drawable
            elif resources is not None:
                clone = state.newDrawable(resources)
            else:
                clone = state.newDrawable()
            clone.setCallback(owner)
            clone.setBounds(drawable.getBounds())
            clone.setLevel(drawable.getLevel())
        self.mDrawable = clone
        self.mThemeAttrs = orig.mThemeAttrs
        self.mDensity = resolve_density(resources, orig.mDensity)

    def canApplyTheme(self):
        return self.mThemeAttrs is not None or (self.mDrawable is not None and self.mDrawable.canApplyTheme())

    def setDensity(self, target_density):
        if self.mDensity != target_density:
            self.mDensity = target_density


@java_class('android.graphics.drawable.AdaptiveIconDrawable$LayerState')
class AdaptiveLayerState(ConstantState):
    def __init__(self, orig, owner, resources):
        self.mDensity = resolve_density(resources, orig.mDensity if orig is not None else 0)
        self.mThemeAttrs = None
        self.mSrcDensityOverride = 0
        self.mOpacityOverride = PixelFormat.UNKNOWN
        self.mChangingConfigurations = 0
        self.mChildrenChangingConfigurations = 0
        self.mSourceDrawableId = 0
        self.mCheckedOpacity = False
        self.mOpacity = 0
        self.mCheckedStateful = False
        self.mIsStateful = False
        self.mAutoMirrored = False
        if orig is None:
            self.mChildren = [AdaptiveChildDrawable(self.mDensity) for _index in range(N_CHILDREN)]
            return
        self.mChangingConfigurations = orig.mChangingConfigurations
        self.mChildrenChangingConfigurations = orig.mChildrenChangingConfigurations
        self.mSourceDrawableId = orig.mSourceDrawableId
        self.mChildren = [AdaptiveChildDrawable(orig.mChildren[index], owner, resources) for index in range(N_CHILDREN)]
        self.mCheckedOpacity = orig.mCheckedOpacity
        self.mOpacity = orig.mOpacity
        self.mCheckedStateful = orig.mCheckedStateful
        self.mIsStateful = orig.mIsStateful
        self.mAutoMirrored = orig.mAutoMirrored
        self.mThemeAttrs = orig.mThemeAttrs
        self.mOpacityOverride = orig.mOpacityOverride
        self.mSrcDensityOverride = orig.mSrcDensityOverride

    def setDensity(self, target_density):
        if self.mDensity != target_density:
            self.mDensity = target_density

    def canApplyTheme(self):
        if self.mThemeAttrs is not None or ConstantState.canApplyTheme(self):
            return True
        return any(child.canApplyTheme() for child in self.mChildren)

    def newDrawable(self, *arguments):
        return AdaptiveIconDrawable.from_state(self, arguments[0] if arguments else None)

    def getChangingConfigurations(self):
        return self.mChangingConfigurations | self.mChildrenChangingConfigurations

    def getOpacity(self):
        if self.mCheckedOpacity:
            return self.mOpacity
        first_index = -1
        for index in range(N_CHILDREN):
            if self.mChildren[index].mDrawable is not None:
                first_index = index
                break
        opacity = self.mChildren[first_index].mDrawable.getOpacity() if first_index >= 0 else PixelFormat.TRANSPARENT
        for index in range(first_index + 1, N_CHILDREN):
            drawable = self.mChildren[index].mDrawable
            if drawable is not None:
                opacity = Drawable.resolveOpacity(opacity, drawable.getOpacity())
        self.mOpacity = opacity
        self.mCheckedOpacity = True
        return opacity

    def isStateful(self):
        if self.mCheckedStateful:
            return self.mIsStateful
        stateful = any(child.mDrawable is not None and child.mDrawable.isStateful() for child in self.mChildren)
        self.mIsStateful = stateful
        self.mCheckedStateful = True
        return stateful

    def hasFocusStateSpecified(self):
        return any(child.mDrawable is not None and child.mDrawable.hasFocusStateSpecified() for child in self.mChildren)

    def canConstantState(self):
        return all(child.mDrawable is None or child.mDrawable.getConstantState() is not None for child in self.mChildren)

    def invalidateCache(self):
        self.mCheckedOpacity = False
        self.mCheckedStateful = False


_mask_holder = []


@java_class('android.graphics.drawable.AdaptiveIconDrawable')
class AdaptiveIconDrawable(Drawable):
    MASK_SIZE = MASK_SIZE

    def __init__(self, background, foreground, monochrome=None):
        self._init_adaptive(None, None)
        if background is not None:
            self._add_layer(BACKGROUND_ID, self._create_child_drawable(background))
        if foreground is not None:
            self._add_layer(FOREGROUND_ID, self._create_child_drawable(foreground))
        if monochrome is not None:
            self._add_layer(MONOCHROME_ID, self._create_child_drawable(monochrome))

    def _init_adaptive(self, state, resources):
        Drawable.__init__(self)
        self._layers_shader = None
        self._layers_bitmap = None
        self._tmp_out_rect = Rect()
        self._hotspot_bounds = None
        self._mutated = False
        self._suspend_child_invalidation = False
        self._child_requested_invalidation = False
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG | Paint.DITHER_FLAG | Paint.FILTER_BITMAP_FLAG)
        self.mLayerState = self.createConstantState(state, resources)
        mask = PathParser.createPathFromPathData(CONFIG_ICON_MASK)
        _mask_holder[:] = [mask]
        self._mask = Path(mask)
        self._mask_scale_only = Path(self._mask)
        self._mask_matrix = Matrix()
        self._canvas = None
        self._transparent_region = Region()

    @staticmethod
    def from_state(state, resources):
        drawable = AdaptiveIconDrawable.__new__(AdaptiveIconDrawable)
        drawable._init_adaptive(state, resources)
        return drawable

    def createConstantState(self, state, resources):
        return AdaptiveLayerState(state, self, resources)

    def _create_child_drawable(self, drawable):
        layer = AdaptiveChildDrawable(self.mLayerState.mDensity)
        layer.mDrawable = drawable
        layer.mDrawable.setCallback(self)
        self.mLayerState.mChildrenChangingConfigurations |= layer.mDrawable.getChangingConfigurations()
        return layer

    def _add_layer(self, index, layer):
        self.mLayerState.mChildren[index] = layer
        self.mLayerState.invalidateCache()

    @staticmethod
    def getExtraInsetFraction():
        return EXTRA_INSET_PERCENTAGE

    @staticmethod
    def getExtraInsetPercentage():
        return EXTRA_INSET_PERCENTAGE

    def getIconMask(self):
        return self._mask

    def getForeground(self):
        return self.mLayerState.mChildren[FOREGROUND_ID].mDrawable

    def getBackground(self):
        return self.mLayerState.mChildren[BACKGROUND_ID].mDrawable

    def getMonochrome(self):
        return self.mLayerState.mChildren[MONOCHROME_ID].mDrawable

    def onBoundsChange(self, bounds):
        if bounds.isEmpty():
            return
        self._update_layer_bounds(bounds)

    def _update_layer_bounds(self, bounds):
        if bounds.isEmpty():
            return
        try:
            self._suspend_child_invalidation = True
            self._update_layer_bounds_internal(bounds)
            self._update_mask_bounds_internal(bounds)
        finally:
            self._resume_child_invalidation()

    def _update_layer_bounds_internal(self, bounds):
        center_x = _java_div(bounds.width(), 2)
        center_y = _java_div(bounds.height(), 2)
        for child in self.mLayerState.mChildren:
            if child.mDrawable is None:
                continue
            inset_width = int(float32(bounds.width() / float32(DEFAULT_VIEW_PORT_SCALE * 2)))
            inset_height = int(float32(bounds.height() / float32(DEFAULT_VIEW_PORT_SCALE * 2)))
            self._tmp_out_rect.set(center_x - inset_width, center_y - inset_height, center_x + inset_width, center_y + inset_height)
            child.mDrawable.setBounds(self._tmp_out_rect)

    def _update_mask_bounds_internal(self, bounds):
        from onegram.emulation.android_graphics_bitmap import Bitmap, Config
        mask = _mask_holder[0]
        self._mask_matrix.setScale(float32(bounds.width() / MASK_SIZE), float32(bounds.height() / MASK_SIZE))
        mask.transform(self._mask_matrix, self._mask_scale_only)
        self._mask_matrix.postTranslate(float(bounds.left), float(bounds.top))
        mask.transform(self._mask_matrix, self._mask)
        if self._layers_bitmap is None or self._layers_bitmap.getWidth() != bounds.width() or self._layers_bitmap.getHeight() != bounds.height():
            self._layers_bitmap = Bitmap.createBitmap(bounds.width(), bounds.height(), Config.ARGB_8888)
        self._paint.setShader(None)
        self._transparent_region.setEmpty()
        self._layers_shader = None

    def draw(self, canvas):
        from onegram.emulation.android_graphics_canvas import Canvas
        from onegram.emulation.android_graphics_shader import BitmapShader, Shader
        if self._layers_bitmap is None:
            return
        if self._layers_shader is None:
            if self._canvas is None:
                self._canvas = Canvas()
            self._canvas.setBitmap(self._layers_bitmap)
            self._canvas.drawColor(-16777216)
            background = self.mLayerState.mChildren[BACKGROUND_ID].mDrawable
            if background is not None:
                background.draw(self._canvas)
            foreground = self.mLayerState.mChildren[FOREGROUND_ID].mDrawable
            if foreground is not None:
                foreground.draw(self._canvas)
            self._layers_shader = BitmapShader(self._layers_bitmap, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
            self._paint.setShader(self._layers_shader)
        if self._mask_scale_only is not None:
            bounds = self.getBounds()
            canvas.translate(float(bounds.left), float(bounds.top))
            canvas.drawPath(self._mask_scale_only, self._paint)
            canvas.translate(float(-bounds.left), float(-bounds.top))

    def invalidateSelf(self):
        self._layers_shader = None
        Drawable.invalidateSelf(self)

    def getOutline(self, outline):
        outline.setPath(self._mask)

    def getSafeZone(self):
        mask = self.getIconMask()
        self._mask_matrix.setScale(SAFEZONE_SCALE, SAFEZONE_SCALE, float(self.getBounds().centerX()), float(self.getBounds().centerY()))
        path = Path()
        mask.transform(self._mask_matrix, path)
        region = Region(self.getBounds())
        region.setPath(path, region)
        return region

    def getTransparentRegion(self):
        if self._transparent_region.isEmpty():
            self._mask.toggleInverseFillType()
            self._transparent_region.set(self.getBounds())
            self._transparent_region.setPath(self._mask, self._transparent_region)
            self._mask.toggleInverseFillType()
        return self._transparent_region

    def getSourceDrawableResId(self):
        return 0 if self.mLayerState is None else self.mLayerState.mSourceDrawableId

    def canApplyTheme(self):
        return (self.mLayerState is not None and self.mLayerState.canApplyTheme()) or Drawable.canApplyTheme(self)

    def isProjected(self):
        if Drawable.isProjected(self):
            return True
        return any(child.mDrawable is not None and child.mDrawable.isProjected() for child in self.mLayerState.mChildren)

    def _resume_child_invalidation(self):
        self._suspend_child_invalidation = False
        if self._child_requested_invalidation:
            self._child_requested_invalidation = False
            self.invalidateSelf()

    def invalidateDrawable(self, who):
        if self._suspend_child_invalidation:
            self._child_requested_invalidation = True
        else:
            self.invalidateSelf()

    def scheduleDrawable(self, who, what, when):
        self.scheduleSelf(what, when)

    def unscheduleDrawable(self, who, what):
        self.unscheduleSelf(what)

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self.mLayerState.getChangingConfigurations()

    def _drawables(self):
        return [child.mDrawable for child in self.mLayerState.mChildren if child.mDrawable is not None]

    def setHotspot(self, x, y):
        for drawable in self._drawables():
            drawable.setHotspot(x, y)

    def setHotspotBounds(self, left, top, right, bottom):
        for drawable in self._drawables():
            drawable.setHotspotBounds(left, top, right, bottom)
        if self._hotspot_bounds is None:
            self._hotspot_bounds = Rect(left, top, right, bottom)
        else:
            self._hotspot_bounds.set(left, top, right, bottom)

    def getHotspotBounds(self, out_rect):
        if self._hotspot_bounds is not None:
            out_rect.set(self._hotspot_bounds)
        else:
            Drawable.getHotspotBounds(self, out_rect)

    def setVisible(self, visible, restart):
        changed = Drawable.setVisible(self, visible, restart)
        for drawable in self._drawables():
            drawable.setVisible(visible, restart)
        return changed

    def setDither(self, dither):
        for drawable in self._drawables():
            drawable.setDither(dither)

    def setAlpha(self, alpha):
        self._paint.setAlpha(alpha)

    def getAlpha(self):
        return self._paint.getAlpha()

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is None:
            return
        for drawable in self._drawables():
            drawable.setColorFilter(arguments[0])

    def setTintList(self, tint):
        for drawable in self._drawables():
            drawable.setTintList(tint)

    def setTintBlendMode(self, blend_mode):
        for drawable in self._drawables():
            drawable.setTintBlendMode(blend_mode)

    def setOpacity(self, opacity):
        self.mLayerState.mOpacityOverride = int(opacity)

    def getOpacity(self):
        return PixelFormat.TRANSLUCENT

    def setAutoMirrored(self, mirrored):
        self.mLayerState.mAutoMirrored = bool(mirrored)
        for drawable in self._drawables():
            drawable.setAutoMirrored(mirrored)

    def isAutoMirrored(self):
        return self.mLayerState.mAutoMirrored

    def jumpToCurrentState(self):
        for drawable in self._drawables():
            drawable.jumpToCurrentState()

    def isStateful(self):
        return self.mLayerState.isStateful()

    def hasFocusStateSpecified(self):
        return self.mLayerState.hasFocusStateSpecified()

    def onStateChange(self, state):
        changed = False
        for drawable in self._drawables():
            if drawable.isStateful() and drawable.setState(state):
                changed = True
        if changed:
            self._update_layer_bounds(self.getBounds())
        return changed

    def onLevelChange(self, level):
        changed = False
        for drawable in self._drawables():
            if drawable.setLevel(level):
                changed = True
        if changed:
            self._update_layer_bounds(self.getBounds())
        return changed

    def getIntrinsicWidth(self):
        return int(float32(self._max_intrinsic(True) * DEFAULT_VIEW_PORT_SCALE))

    def getIntrinsicHeight(self):
        return int(float32(self._max_intrinsic(False) * DEFAULT_VIEW_PORT_SCALE))

    def _max_intrinsic(self, horizontal):
        size = -1
        for drawable in self._drawables():
            value = drawable.getIntrinsicWidth() if horizontal else drawable.getIntrinsicHeight()
            if value > size:
                size = value
        return size

    def getConstantState(self):
        if self.mLayerState.canConstantState():
            self.mLayerState.mChangingConfigurations = self.getChangingConfigurations()
            return self.mLayerState
        return None

    def mutate(self):
        if not self._mutated and Drawable.mutate(self) is self:
            self.mLayerState = self.createConstantState(self.mLayerState, None)
            for drawable in self._drawables():
                drawable.mutate()
            self._mutated = True
        return self

    def clearMutated(self):
        Drawable.clearMutated(self)
        for drawable in self._drawables():
            drawable.clearMutated()
        self._mutated = False


def _java_div(numerator, denominator):
    quotient = abs(numerator) // abs(denominator)
    return quotient if (numerator < 0) == (denominator < 0) else -quotient
