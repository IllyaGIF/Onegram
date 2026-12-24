import math
import threading

from onegram import jcollections, jvm
from onegram.emulation.android_color_state import ColorStateList
from onegram.emulation.android_graphics_bitmap import Bitmap, CompressFormat
from onegram.emulation.android_graphics_drawable import (DEFAULT_BLEND_MODE, DENSITY_DEFAULT, LAYOUT_DIRECTION_RTL, ConstantState, Drawable,
                                                         InsetDrawable, apply_gravity, blend_mode_for, filter_arguments, resolve_density,
                                                         scale_from_density)
from onegram.emulation.android_graphics_geometry import Matrix
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_rect import Insets, NinePatch, PixelFormat, Rect
from onegram.emulation.android_graphics_shader import BitmapShader, Shader
from onegram.emulation.java_lang_core import float32
from onegram.jvm import JavaObject, java_class, java_interface

GRAVITY_FILL = 0x77
TILE_MODE_UNDEFINED = -2
TILE_MODE_DISABLED = -1
TILE_MODE_CLAMP = 0
TILE_MODE_REPEAT = 1
TILE_MODE_MIRROR = 2
DEFAULT_PAINT_FLAGS = Paint.FILTER_BITMAP_FLAG | Paint.DITHER_FLAG
MAX_BITMAP_SIZE = 100 * 1024 * 1024


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _log_warning(tag, message, error=None):
    from onegram.emulation.android_util import Log
    Log.w(tag, message, error)


def _log_error(tag, message, error=None):
    from onegram.emulation.android_util import Log
    Log.e(tag, message, error)


def _bitmap_factory():
    return jvm.python_class('android.graphics.BitmapFactory')


def _java_round(value):
    if value != value:
        return 0
    return int(math.floor(value + 0.5))


def _input_stream_class():
    from onegram.emulation.java_io import InputStream
    return InputStream


def _decode_path(path):
    from onegram.emulation.java_io import FileInputStream
    stream = FileInputStream(path)
    try:
        return _bitmap_factory().decodeStream(stream)
    finally:
        stream.close()


def parse_tile_mode(tile_mode):
    if tile_mode == TILE_MODE_CLAMP:
        return Shader.TileMode.CLAMP
    if tile_mode == TILE_MODE_REPEAT:
        return Shader.TileMode.REPEAT
    if tile_mode == TILE_MODE_MIRROR:
        return Shader.TileMode.MIRROR
    return None


def _target_density(target):
    from onegram.emulation.android_util import DisplayMetrics
    if isinstance(target, DisplayMetrics):
        return target.densityDpi
    if isinstance(target, int):
        return target
    return target.getDensity()


@java_class('android.graphics.drawable.BitmapDrawable$BitmapState')
class BitmapState(ConstantState):
    def __init__(self, source):
        if isinstance(source, BitmapState):
            self.mBitmap = source.mBitmap
            self.mTint = source.mTint
            self.mBlendMode = source.mBlendMode
            self.mThemeAttrs = source.mThemeAttrs
            self.mChangingConfigurations = source.mChangingConfigurations
            self.mGravity = source.mGravity
            self.mTileModeX = source.mTileModeX
            self.mTileModeY = source.mTileModeY
            self.mSrcDensityOverride = source.mSrcDensityOverride
            self.mTargetDensity = source.mTargetDensity
            self.mBaseAlpha = source.mBaseAlpha
            self.mPaint = Paint(source.mPaint)
            self.mRebuildShader = source.mRebuildShader
            self.mAutoMirrored = source.mAutoMirrored
            return
        self.mPaint = Paint(DEFAULT_PAINT_FLAGS)
        self.mThemeAttrs = None
        self.mBitmap = source
        self.mTint = None
        self.mBlendMode = DEFAULT_BLEND_MODE
        self.mGravity = GRAVITY_FILL
        self.mBaseAlpha = 1.0
        self.mTileModeX = None
        self.mTileModeY = None
        self.mSrcDensityOverride = 0
        self.mTargetDensity = DENSITY_DEFAULT
        self.mAutoMirrored = False
        self.mChangingConfigurations = 0
        self.mRebuildShader = False

    def canApplyTheme(self):
        return self.mThemeAttrs is not None or (self.mTint is not None and self.mTint.canApplyTheme())

    def newDrawable(self, *arguments):
        return BitmapDrawable.from_state(self, arguments[0] if arguments else None)

    def getChangingConfigurations(self):
        return self.mChangingConfigurations | (self.mTint.getChangingConfigurations() if self.mTint is not None else 0)


@java_class('android.graphics.drawable.BitmapDrawable')
class BitmapDrawable(Drawable):
    TAG = 'BitmapDrawable'

    def __init__(self, *arguments):
        resources = None
        source = None
        if len(arguments) == 2:
            resources, source = arguments
        elif len(arguments) == 1:
            if isinstance(arguments[0], (Bitmap, str, _input_stream_class())):
                source = arguments[0]
            else:
                resources = arguments[0]
                self._init_bitmap(BitmapState(None), resources)
                return
        else:
            self._init_bitmap(BitmapState(None), None)
            return
        if isinstance(source, str):
            bitmap = None
            try:
                bitmap = _decode_path(source)
            except Exception:
                bitmap = None
            self._init_bitmap(BitmapState(bitmap), resources)
            if self._bitmap_state.mBitmap is None:
                _log_warning(BitmapDrawable.TAG, 'BitmapDrawable cannot decode ' + source)
            return
        if source is not None and isinstance(source, _input_stream_class()):
            bitmap = None
            try:
                bitmap = _bitmap_factory().decodeStream(source)
            except Exception:
                bitmap = None
            self._init_bitmap(BitmapState(bitmap), resources)
            if self._bitmap_state.mBitmap is None:
                _log_warning(BitmapDrawable.TAG, 'BitmapDrawable cannot decode ' + jcollections.jstr(source))
            return
        if source is None:
            _log_warning(BitmapDrawable.TAG, 'BitmapDrawable created with null Bitmap')
        self._init_bitmap(BitmapState(source), resources)

    @staticmethod
    def from_state(state, resources):
        drawable = BitmapDrawable.__new__(BitmapDrawable)
        drawable._init_bitmap(state, resources)
        return drawable

    def _init_bitmap(self, state, resources):
        Drawable.__init__(self)
        self._dst_rect = Rect()
        self._blend_mode_filter = None
        self._target_density = DENSITY_DEFAULT
        self._dst_rect_and_insets_dirty = True
        self._mutated = False
        self._bitmap_width = 0
        self._bitmap_height = 0
        self._optical_insets = Insets.NONE
        self._mirror_matrix = None
        self._bitmap_state = state
        self._update_local_state(resources)
        if resources is not None:
            state.mTargetDensity = self._target_density

    def getPaint(self):
        return self._bitmap_state.mPaint

    def getBitmap(self):
        return self._bitmap_state.mBitmap

    def _compute_bitmap_size(self):
        bitmap = self._bitmap_state.mBitmap
        if bitmap is not None:
            self._bitmap_width = bitmap.getScaledWidth(self._target_density)
            self._bitmap_height = bitmap.getScaledHeight(self._target_density)
        else:
            self._bitmap_width = self._bitmap_height = -1

    def setBitmap(self, bitmap):
        if self._bitmap_state.mBitmap is not bitmap:
            self._bitmap_state.mBitmap = bitmap
            self._compute_bitmap_size()
            self.invalidateSelf()

    def setTargetDensity(self, target):
        density = _target_density(target)
        if self._target_density != density:
            self._target_density = DENSITY_DEFAULT if density == 0 else density
            if self._bitmap_state.mBitmap is not None:
                self._compute_bitmap_size()
            self.invalidateSelf()

    def getGravity(self):
        return self._bitmap_state.mGravity

    def setGravity(self, gravity):
        if self._bitmap_state.mGravity != gravity:
            self._bitmap_state.mGravity = int(gravity)
            self._dst_rect_and_insets_dirty = True
            self.invalidateSelf()

    def setMipMap(self, mip_map):
        if self._bitmap_state.mBitmap is not None:
            self._bitmap_state.mBitmap.setHasMipMap(mip_map)
            self.invalidateSelf()

    def hasMipMap(self):
        return self._bitmap_state.mBitmap is not None and self._bitmap_state.mBitmap.hasMipMap()

    def setAntiAlias(self, antialias):
        self._bitmap_state.mPaint.setAntiAlias(antialias)
        self.invalidateSelf()

    def hasAntiAlias(self):
        return self._bitmap_state.mPaint.isAntiAlias()

    def setFilterBitmap(self, filter_bitmap):
        self._bitmap_state.mPaint.setFilterBitmap(filter_bitmap)
        self.invalidateSelf()

    def isFilterBitmap(self):
        return self._bitmap_state.mPaint.isFilterBitmap()

    def setDither(self, dither):
        self._bitmap_state.mPaint.setDither(dither)
        self.invalidateSelf()

    def getTileModeX(self):
        return self._bitmap_state.mTileModeX

    def getTileModeY(self):
        return self._bitmap_state.mTileModeY

    def setTileModeX(self, mode):
        self.setTileModeXY(mode, self._bitmap_state.mTileModeY)

    def setTileModeY(self, mode):
        self.setTileModeXY(self._bitmap_state.mTileModeX, mode)

    def setTileModeXY(self, x_mode, y_mode):
        state = self._bitmap_state
        if state.mTileModeX is not x_mode or state.mTileModeY is not y_mode:
            state.mTileModeX = x_mode
            state.mTileModeY = y_mode
            state.mRebuildShader = True
            self._dst_rect_and_insets_dirty = True
            self.invalidateSelf()

    def setAutoMirrored(self, mirrored):
        if self._bitmap_state.mAutoMirrored != mirrored:
            self._bitmap_state.mAutoMirrored = bool(mirrored)
            self.invalidateSelf()

    def isAutoMirrored(self):
        return self._bitmap_state.mAutoMirrored

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self._bitmap_state.getChangingConfigurations()

    def _need_mirroring(self):
        return self.isAutoMirrored() and self.getLayoutDirection() == LAYOUT_DIRECTION_RTL

    def onBoundsChange(self, bounds):
        self._dst_rect_and_insets_dirty = True
        bitmap = self._bitmap_state.mBitmap
        shader = self._bitmap_state.mPaint.getShader()
        if bitmap is not None and shader is not None:
            self._update_shader_matrix(bitmap, self._bitmap_state.mPaint, shader, self._need_mirroring())

    def draw(self, canvas):
        bitmap = self._bitmap_state.mBitmap
        if bitmap is None:
            return
        state = self._bitmap_state
        paint = state.mPaint
        if state.mRebuildShader:
            tile_x, tile_y = state.mTileModeX, state.mTileModeY
            if tile_x is None and tile_y is None:
                paint.setShader(None)
            else:
                paint.setShader(BitmapShader(bitmap, Shader.TileMode.CLAMP if tile_x is None else tile_x,
                                             Shader.TileMode.CLAMP if tile_y is None else tile_y))
            state.mRebuildShader = False
        if state.mBaseAlpha != 1.0:
            target = self.getPaint()
            restore_alpha = target.getAlpha()
            target.setAlpha(int(float32(float32(restore_alpha * state.mBaseAlpha) + 0.5)))
        else:
            restore_alpha = -1
        clear_color_filter = False
        if self._blend_mode_filter is not None and paint.getColorFilter() is None:
            paint.setColorFilter(self._blend_mode_filter)
            clear_color_filter = True
        self._update_dst_rect_and_insets_if_dirty()
        shader = paint.getShader()
        need_mirroring = self._need_mirroring()
        if shader is None:
            if need_mirroring:
                canvas.save()
                canvas.translate(float(self._dst_rect.right - self._dst_rect.left), 0.0)
                canvas.scale(-1.0, 1.0)
            canvas.drawBitmap(bitmap, None, self._dst_rect, paint)
            if need_mirroring:
                canvas.restore()
        else:
            self._update_shader_matrix(bitmap, paint, shader, need_mirroring)
            canvas.drawRect(self._dst_rect, paint)
        if clear_color_filter:
            paint.setColorFilter(None)
        if restore_alpha >= 0:
            paint.setAlpha(restore_alpha)

    def _update_shader_matrix(self, bitmap, paint, shader, need_mirroring):
        source_density = bitmap.getDensity()
        target_density = self._target_density
        need_scaling = source_density != 0 and source_density != target_density
        if need_scaling or need_mirroring:
            if self._mirror_matrix is None:
                self._mirror_matrix = Matrix()
            matrix = self._mirror_matrix
            matrix.reset()
            if need_mirroring:
                matrix.setTranslate(float(self._dst_rect.right - self._dst_rect.left), 0.0)
                matrix.setScale(-1.0, 1.0)
            if need_scaling:
                scale = float32(target_density / float32(source_density))
                matrix.postScale(scale, scale)
            shader.setLocalMatrix(matrix)
        else:
            self._mirror_matrix = None
            shader.setLocalMatrix(Matrix.IDENTITY_MATRIX)
        paint.setShader(shader)

    def _update_dst_rect_and_insets_if_dirty(self):
        if self._dst_rect_and_insets_dirty:
            if self._bitmap_state.mTileModeX is None and self._bitmap_state.mTileModeY is None:
                bounds = self.getBounds()
                apply_gravity(self._bitmap_state.mGravity, self._bitmap_width, self._bitmap_height, bounds, self._dst_rect, self.getLayoutDirection())
                self._optical_insets = Insets.of(self._dst_rect.left - bounds.left, self._dst_rect.top - bounds.top,
                                                 bounds.right - self._dst_rect.right, bounds.bottom - self._dst_rect.bottom)
            else:
                self.copyBounds(self._dst_rect)
                self._optical_insets = Insets.NONE
        self._dst_rect_and_insets_dirty = False

    def getOpticalInsets(self):
        self._update_dst_rect_and_insets_if_dirty()
        return self._optical_insets

    def getOutline(self, outline):
        self._update_dst_rect_and_insets_if_dirty()
        outline.setRect(self._dst_rect)
        opaque_over_shape = self._bitmap_state.mBitmap is not None and not self._bitmap_state.mBitmap.hasAlpha()
        outline.setAlpha(self.getAlpha() / 255.0 if opaque_over_shape else 0.0)

    def setAlpha(self, alpha):
        if alpha != self._bitmap_state.mPaint.getAlpha():
            self._bitmap_state.mPaint.setAlpha(alpha)
            self.invalidateSelf()

    def getAlpha(self):
        return self._bitmap_state.mPaint.getAlpha()

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is not None:
            self._bitmap_state.mPaint.setColorFilter(arguments[0])
            self.invalidateSelf()

    def getColorFilter(self):
        return self._bitmap_state.mPaint.getColorFilter()

    def setTintList(self, tint):
        state = self._bitmap_state
        if state.mTint is not tint:
            state.mTint = tint
            self._blend_mode_filter = self.updateBlendModeFilter(self._blend_mode_filter, tint, state.mBlendMode)
            self.invalidateSelf()

    def setTintBlendMode(self, blend_mode):
        state = self._bitmap_state
        if state.mBlendMode is not blend_mode:
            state.mBlendMode = blend_mode
            self._blend_mode_filter = self.updateBlendModeFilter(self._blend_mode_filter, state.mTint, blend_mode)
            self.invalidateSelf()

    def setXfermode(self, xfermode):
        self._bitmap_state.mPaint.setXfermode(xfermode)
        self.invalidateSelf()

    def mutate(self):
        if not self._mutated and Drawable.mutate(self) is self:
            self._bitmap_state = BitmapState(self._bitmap_state)
            self._mutated = True
        return self

    def clearMutated(self):
        Drawable.clearMutated(self)
        self._mutated = False

    def onStateChange(self, state_set):
        state = self._bitmap_state
        if state.mTint is not None and state.mBlendMode is not None:
            self._blend_mode_filter = self.updateBlendModeFilter(self._blend_mode_filter, state.mTint, state.mBlendMode)
            return True
        return False

    def isStateful(self):
        return (self._bitmap_state.mTint is not None and self._bitmap_state.mTint.isStateful()) or Drawable.isStateful(self)

    def hasFocusStateSpecified(self):
        return self._bitmap_state.mTint is not None and self._bitmap_state.mTint.hasFocusStateSpecified()

    def canApplyTheme(self):
        return self._bitmap_state is not None and self._bitmap_state.canApplyTheme()

    def getIntrinsicWidth(self):
        return self._bitmap_width

    def getIntrinsicHeight(self):
        return self._bitmap_height

    def getOpacity(self):
        if self._bitmap_state.mGravity != GRAVITY_FILL:
            return PixelFormat.TRANSLUCENT
        bitmap = self._bitmap_state.mBitmap
        if bitmap is None or bitmap.hasAlpha() or self._bitmap_state.mPaint.getAlpha() < 255:
            return PixelFormat.TRANSLUCENT
        return PixelFormat.OPAQUE

    def getConstantState(self):
        self._bitmap_state.mChangingConfigurations |= self.getChangingConfigurations()
        return self._bitmap_state

    def _update_local_state(self, resources):
        self._target_density = resolve_density(resources, self._bitmap_state.mTargetDensity)
        self._blend_mode_filter = self.updateBlendModeFilter(self._blend_mode_filter, self._bitmap_state.mTint, self._bitmap_state.mBlendMode)
        self._compute_bitmap_size()


@java_class('android.graphics.drawable.NinePatchDrawable$NinePatchState')
class NinePatchState(ConstantState):
    def __init__(self, *arguments):
        self.mChangingConfigurations = 0
        self.mNinePatch = None
        self.mTint = None
        self.mBlendMode = DEFAULT_BLEND_MODE
        self.mPadding = None
        self.mOpticalInsets = Insets.NONE
        self.mBaseAlpha = 1.0
        self.mDither = False
        self.mAutoMirrored = False
        self.mThemeAttrs = None
        if len(arguments) == 1:
            orig = arguments[0]
            self.mChangingConfigurations = orig.mChangingConfigurations
            self.mNinePatch = orig.mNinePatch
            self.mTint = orig.mTint
            self.mBlendMode = orig.mBlendMode
            self.mPadding = orig.mPadding
            self.mOpticalInsets = orig.mOpticalInsets
            self.mBaseAlpha = orig.mBaseAlpha
            self.mDither = orig.mDither
            self.mAutoMirrored = orig.mAutoMirrored
            self.mThemeAttrs = orig.mThemeAttrs
        elif arguments:
            nine_patch, padding = arguments[0], arguments[1]
            optical_insets = arguments[2] if len(arguments) > 2 else None
            self.mNinePatch = nine_patch
            self.mPadding = padding
            self.mOpticalInsets = Insets.of(optical_insets)
            self.mDither = bool(arguments[3]) if len(arguments) > 3 else False
            self.mAutoMirrored = bool(arguments[4]) if len(arguments) > 4 else False

    def canApplyTheme(self):
        return self.mThemeAttrs is not None or (self.mTint is not None and self.mTint.canApplyTheme()) or ConstantState.canApplyTheme(self)

    def newDrawable(self, *arguments):
        return NinePatchDrawable.from_state(self, arguments[0] if arguments else None)

    def getChangingConfigurations(self):
        return self.mChangingConfigurations | (self.mTint.getChangingConfigurations() if self.mTint is not None else 0)


@java_class('android.graphics.drawable.NinePatchDrawable')
class NinePatchDrawable(Drawable):
    DEFAULT_DITHER = False

    def __init__(self, *arguments):
        if len(arguments) == 1:
            state, resources = NinePatchState(arguments[0], Rect()), None
        elif len(arguments) == 2:
            state, resources = NinePatchState(arguments[1], Rect()), arguments[0]
        elif len(arguments) == 4:
            bitmap, chunk, padding, source_name = arguments
            state, resources = NinePatchState(NinePatch(bitmap, chunk, source_name), padding), None
        elif len(arguments) == 5:
            resources, bitmap, chunk, padding, source_name = arguments
            state = NinePatchState(NinePatch(bitmap, chunk, source_name), padding)
        else:
            resources, bitmap, chunk, padding, optical_insets, source_name = arguments
            state = NinePatchState(NinePatch(bitmap, chunk, source_name), padding, optical_insets)
        self._init_nine_patch(state, resources)

    @staticmethod
    def from_state(state, resources):
        drawable = NinePatchDrawable.__new__(NinePatchDrawable)
        drawable._init_nine_patch(state, resources)
        return drawable

    def _init_nine_patch(self, state, resources):
        Drawable.__init__(self)
        self._temp_rect = None
        self._blend_mode_filter = None
        self._padding = None
        self._optical_insets = Insets.NONE
        self._outline_insets = None
        self._outline_radius = 0.0
        self._paint = None
        self._mutated = False
        self._target_density = DENSITY_DEFAULT
        self._bitmap_width = -1
        self._bitmap_height = -1
        self._nine_patch_state = state
        self._update_local_state(resources)

    def setTargetDensity(self, target):
        density = _target_density(target)
        if density == 0:
            density = DENSITY_DEFAULT
        if self._target_density != density:
            self._target_density = density
            self._compute_bitmap_size()
            self.invalidateSelf()

    def draw(self, canvas):
        state = self._nine_patch_state
        bounds = self.getBounds()
        restore_to_count = -1
        clear_color_filter = False
        if self._blend_mode_filter is not None and self.getPaint().getColorFilter() is None:
            self._paint.setColorFilter(self._blend_mode_filter)
            clear_color_filter = True
        if state.mBaseAlpha != 1.0:
            restore_alpha = self.getPaint().getAlpha()
            self._paint.setAlpha(int(float32(float32(restore_alpha * state.mBaseAlpha) + 0.5)))
        else:
            restore_alpha = -1
        if canvas.getDensity() == 0 and state.mNinePatch.getDensity() != Bitmap.DENSITY_NONE:
            restore_to_count = canvas.save()
            scale = float32(self._target_density / float32(state.mNinePatch.getDensity()))
            canvas.scale(scale, scale, float32(bounds.left), float32(bounds.top))
            if self._temp_rect is None:
                self._temp_rect = Rect()
            scaled = self._temp_rect
            scaled.left = bounds.left
            scaled.top = bounds.top
            scaled.right = bounds.left + _java_round(float32(bounds.width() / scale))
            scaled.bottom = bounds.top + _java_round(float32(bounds.height() / scale))
            bounds = scaled
        if self._needs_mirroring():
            restore_to_count = restore_to_count if restore_to_count >= 0 else canvas.save()
            canvas.scale(-1.0, 1.0, float32((bounds.left + bounds.right) / 2.0), float32((bounds.top + bounds.bottom) / 2.0))
        state.mNinePatch.draw(canvas, bounds, self._paint)
        if restore_to_count >= 0:
            canvas.restoreToCount(restore_to_count)
        if clear_color_filter:
            self._paint.setColorFilter(None)
        if restore_alpha >= 0:
            self._paint.setAlpha(restore_alpha)

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self._nine_patch_state.getChangingConfigurations()

    def getPadding(self, padding):
        if self._padding is not None:
            padding.set(self._padding)
            return (padding.left | padding.top | padding.right | padding.bottom) != 0
        return Drawable.getPadding(self, padding)

    def getOutline(self, outline):
        bounds = self.getBounds()
        if bounds.isEmpty():
            return
        if self._nine_patch_state is not None and self._outline_insets is not None:
            insets = self._nine_patch_state.mNinePatch.getBitmap().getNinePatchInsets()
            if insets is not None:
                outline.setRoundRect(bounds.left + self._outline_insets.left, bounds.top + self._outline_insets.top,
                                     bounds.right - self._outline_insets.right, bounds.bottom - self._outline_insets.bottom, self._outline_radius)
                outline.setAlpha(float32(insets.outlineAlpha * float32(self.getAlpha() / 255.0)))
                return
        Drawable.getOutline(self, outline)

    def getOpticalInsets(self):
        insets = self._optical_insets
        if self._needs_mirroring():
            return Insets.of(insets.right, insets.top, insets.left, insets.bottom)
        return insets

    def setAlpha(self, alpha):
        if self._paint is None and alpha == 0xFF:
            return
        self.getPaint().setAlpha(alpha)
        self.invalidateSelf()

    def getAlpha(self):
        if self._paint is None:
            return 0xFF
        return self.getPaint().getAlpha()

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is None:
            return
        color_filter = arguments[0]
        if self._paint is None and color_filter is None:
            return
        self.getPaint().setColorFilter(color_filter)
        self.invalidateSelf()

    def setTintList(self, tint):
        self._nine_patch_state.mTint = tint
        self._blend_mode_filter = self.updateBlendModeFilter(self._blend_mode_filter, tint, self._nine_patch_state.mBlendMode)
        self.invalidateSelf()

    def setTintBlendMode(self, blend_mode):
        self._nine_patch_state.mBlendMode = blend_mode
        self._blend_mode_filter = self.updateBlendModeFilter(self._blend_mode_filter, self._nine_patch_state.mTint, blend_mode)
        self.invalidateSelf()

    def setDither(self, dither):
        if self._paint is None and dither == NinePatchDrawable.DEFAULT_DITHER:
            return
        self.getPaint().setDither(dither)
        self.invalidateSelf()

    def setAutoMirrored(self, mirrored):
        self._nine_patch_state.mAutoMirrored = bool(mirrored)

    def _needs_mirroring(self):
        return self.isAutoMirrored() and self.getLayoutDirection() == LAYOUT_DIRECTION_RTL

    def isAutoMirrored(self):
        return self._nine_patch_state.mAutoMirrored

    def setFilterBitmap(self, filter_bitmap):
        self.getPaint().setFilterBitmap(filter_bitmap)
        self.invalidateSelf()

    def isFilterBitmap(self):
        return self._paint is not None and self.getPaint().isFilterBitmap()

    def canApplyTheme(self):
        return self._nine_patch_state is not None and self._nine_patch_state.canApplyTheme()

    def getPaint(self):
        if self._paint is None:
            self._paint = Paint()
            self._paint.setDither(NinePatchDrawable.DEFAULT_DITHER)
        return self._paint

    def getIntrinsicWidth(self):
        return self._bitmap_width

    def getIntrinsicHeight(self):
        return self._bitmap_height

    def getOpacity(self):
        if self._nine_patch_state.mNinePatch.hasAlpha() or (self._paint is not None and self._paint.getAlpha() < 255):
            return PixelFormat.TRANSLUCENT
        return PixelFormat.OPAQUE

    def getTransparentRegion(self):
        return self._nine_patch_state.mNinePatch.getTransparentRegion(self.getBounds())

    def getConstantState(self):
        self._nine_patch_state.mChangingConfigurations = self.getChangingConfigurations()
        return self._nine_patch_state

    def mutate(self):
        if not self._mutated and Drawable.mutate(self) is self:
            self._nine_patch_state = NinePatchState(self._nine_patch_state)
            self._mutated = True
        return self

    def clearMutated(self):
        Drawable.clearMutated(self)
        self._mutated = False

    def onStateChange(self, state_set):
        state = self._nine_patch_state
        if state.mTint is not None and state.mBlendMode is not None:
            self._blend_mode_filter = self.updateBlendModeFilter(self._blend_mode_filter, state.mTint, state.mBlendMode)
            return True
        return False

    def isStateful(self):
        state = self._nine_patch_state
        return Drawable.isStateful(self) or (state.mTint is not None and state.mTint.isStateful())

    def hasFocusStateSpecified(self):
        return self._nine_patch_state.mTint is not None and self._nine_patch_state.mTint.hasFocusStateSpecified()

    def _compute_bitmap_size(self):
        nine_patch = self._nine_patch_state.mNinePatch
        if nine_patch is None:
            return
        target_density = self._target_density
        source_density = target_density if nine_patch.getDensity() == Bitmap.DENSITY_NONE else nine_patch.getDensity()
        source_insets = self._nine_patch_state.mOpticalInsets
        if source_insets is not Insets.NONE:
            self._optical_insets = Insets.of(scale_from_density(source_insets.left, source_density, target_density, True),
                                             scale_from_density(source_insets.top, source_density, target_density, True),
                                             scale_from_density(source_insets.right, source_density, target_density, True),
                                             scale_from_density(source_insets.bottom, source_density, target_density, True))
        else:
            self._optical_insets = Insets.NONE
        source_padding = self._nine_patch_state.mPadding
        if source_padding is not None:
            if self._padding is None:
                self._padding = Rect()
            self._padding.left = scale_from_density(source_padding.left, source_density, target_density, True)
            self._padding.top = scale_from_density(source_padding.top, source_density, target_density, True)
            self._padding.right = scale_from_density(source_padding.right, source_density, target_density, True)
            self._padding.bottom = scale_from_density(source_padding.bottom, source_density, target_density, True)
        else:
            self._padding = None
        self._bitmap_height = scale_from_density(nine_patch.getHeight(), source_density, target_density, True)
        self._bitmap_width = scale_from_density(nine_patch.getWidth(), source_density, target_density, True)
        insets = nine_patch.getBitmap().getNinePatchInsets()
        if insets is not None:
            outline = insets.outlineRect
            self._outline_insets = NinePatch.InsetStruct.scaleInsets(outline.left, outline.top, outline.right, outline.bottom,
                                                                     float32(target_density / float32(source_density)))
            self._outline_radius = scale_from_density(insets.outlineRadius, source_density, target_density)
        else:
            self._outline_insets = None

    def _update_local_state(self, resources):
        state = self._nine_patch_state
        if state.mDither != NinePatchDrawable.DEFAULT_DITHER:
            self.setDither(state.mDither)
        if resources is None and state.mNinePatch is not None:
            self._target_density = state.mNinePatch.getDensity()
        else:
            self._target_density = resolve_density(resources, self._target_density)
        self._blend_mode_filter = self.updateBlendModeFilter(self._blend_mode_filter, state.mTint, state.mBlendMode)
        self._compute_bitmap_size()


@java_interface('android.graphics.drawable.Icon$OnDrawableLoadedListener')
class OnDrawableLoadedListener(JavaObject):
    def onDrawableLoaded(self, drawable):
        raise _exc('java.lang.AbstractMethodError', 'onDrawableLoaded')


_executor_lock = threading.Lock()
_executor = []


def _icon_executor():
    with _executor_lock:
        if not _executor:
            from onegram.emulation.java_util_concurrent import Executors
            _executor.append(Executors.newCachedThreadPool())
        return _executor[0]


_TYPE_NAMES = {1: 'BITMAP', 5: 'BITMAP_MASKABLE', 3: 'DATA', 2: 'RESOURCE', 4: 'URI', 6: 'URI_MASKABLE'}


@java_class('android.graphics.drawable.Icon')
class Icon(JavaObject):
    TAG = 'Icon'
    TYPE_BITMAP = 1
    TYPE_RESOURCE = 2
    TYPE_DATA = 3
    TYPE_URI = 4
    TYPE_ADAPTIVE_BITMAP = 5
    TYPE_URI_ADAPTIVE_BITMAP = 6
    VERSION_STREAM_SERIALIZER = 1
    MIN_ASHMEM_ICON_SIZE = 128 * (1 << 10)
    OnDrawableLoadedListener = OnDrawableLoadedListener

    def __init__(self, icon_type):
        self._type = icon_type
        self._tint_list = None
        self._blend_mode = DEFAULT_BLEND_MODE
        self._object = None
        self._cached_ashmem = False
        self._string = None
        self._int1 = 0
        self._int2 = 0
        self._use_monochrome = False
        self._inset_scale = 0.0
        self._lock = threading.RLock()

    def getType(self):
        return self._type

    def _require(self, types, name):
        if self._type not in types:
            raise _exc('java.lang.IllegalStateException', 'called %s() on %s' % (name, self.toString()))

    def getBitmap(self):
        self._require((Icon.TYPE_BITMAP, Icon.TYPE_ADAPTIVE_BITMAP), 'getBitmap')
        return self._object

    def _set_bitmap(self, bitmap):
        self._object = bitmap.copy(bitmap.getConfig(), False) if bitmap.isMutable() else bitmap
        self._cached_ashmem = False

    def getDataLength(self):
        self._require((Icon.TYPE_DATA,), 'getDataLength')
        with self._lock:
            return self._int1

    def getDataOffset(self):
        self._require((Icon.TYPE_DATA,), 'getDataOffset')
        with self._lock:
            return self._int2

    def getDataBytes(self):
        self._require((Icon.TYPE_DATA,), 'getDataBytes')
        with self._lock:
            return self._object

    def getResources(self):
        self._require((Icon.TYPE_RESOURCE,), 'getResources')
        return self._object

    def getResPackage(self):
        self._require((Icon.TYPE_RESOURCE,), 'getResPackage')
        return self._string

    def getResId(self):
        self._require((Icon.TYPE_RESOURCE,), 'getResId')
        return self._int1

    def getUriString(self):
        self._require((Icon.TYPE_URI, Icon.TYPE_URI_ADAPTIVE_BITMAP), 'getUriString')
        return self._string

    def getUri(self):
        from onegram.emulation.android_net import Uri
        return Uri.parse(self.getUriString())

    def loadDrawableAsync(self, context, *arguments):
        from onegram.emulation.android_os import Message
        if len(arguments) == 1:
            message = arguments[0]
            if message.getTarget() is None:
                raise _exc('java.lang.IllegalArgumentException', 'callback message must have a target handler')
        else:
            listener, handler = arguments
            holder = []

            def deliver():
                listener.onDrawableLoaded(holder[0].obj)
            message = Message.obtain(handler, deliver)
            holder.append(message)

        def task():
            message.obj = self.loadDrawable(context)
            message.sendToTarget()
        _icon_executor().execute(task)

    def loadDrawable(self, context):
        result = self._load_drawable_inner(context)
        if result is not None and self.hasTint():
            result.mutate()
            result.setTintList(self._tint_list)
            result.setTintBlendMode(self._blend_mode)
        if self._use_monochrome:
            return self._monochrome(result, self._inset_scale)
        return result

    @staticmethod
    def _monochrome(drawable, inset):
        from onegram.emulation.android_graphics_drawable_adaptive import AdaptiveIconDrawable
        if isinstance(drawable, AdaptiveIconDrawable):
            monochrome = drawable.getMonochrome()
            if monochrome is not None:
                return InsetDrawable(monochrome, float(inset))
        return drawable

    def _fix_max_bitmap_size(self, bitmap):
        if bitmap is not None and bitmap.getByteCount() > MAX_BITMAP_SIZE:
            bytes_per_pixel = bitmap.getRowBytes() // bitmap.getWidth()
            max_pixels = MAX_BITMAP_SIZE // bytes_per_pixel
            ratio = float32(float32(bitmap.getWidth()) / float32(bitmap.getHeight()))
            new_height = int(math.sqrt(max_pixels / ratio))
            new_width = int(float32(new_height * ratio))
            return Icon._scale_down(bitmap, new_width, new_height)
        return bitmap

    def _fix_drawable(self, resources, drawable):
        if isinstance(drawable, BitmapDrawable):
            return BitmapDrawable(resources, self._fix_max_bitmap_size(drawable.getBitmap()))
        return drawable

    def _load_drawable_inner(self, context):
        icon_type = self._type
        if icon_type == Icon.TYPE_BITMAP:
            return BitmapDrawable(context.getResources(), self._fix_max_bitmap_size(self.getBitmap()))
        if icon_type == Icon.TYPE_ADAPTIVE_BITMAP:
            from onegram.emulation.android_graphics_drawable_adaptive import AdaptiveIconDrawable
            return AdaptiveIconDrawable(None, BitmapDrawable(context.getResources(), self._fix_max_bitmap_size(self.getBitmap())))
        if icon_type == Icon.TYPE_RESOURCE:
            return self._load_resource(context)
        if icon_type == Icon.TYPE_DATA:
            return BitmapDrawable(context.getResources(), self._fix_max_bitmap_size(
                _bitmap_factory().decodeByteArray(self.getDataBytes(), self.getDataOffset(), self.getDataLength())))
        if icon_type in (Icon.TYPE_URI, Icon.TYPE_URI_ADAPTIVE_BITMAP):
            return self._load_uri(context, icon_type == Icon.TYPE_URI_ADAPTIVE_BITMAP)
        return None

    def _load_resource(self, context):
        from onegram.emulation.android_content import PackageManager, Resources
        if self.getResources() is None:
            package = self.getResPackage()
            if package is None or len(package) == 0:
                package = context.getPackageName()
            if package == 'android':
                self._object = Resources.getSystem()
            else:
                manager = context.getPackageManager()
                try:
                    info = manager.getApplicationInfo(package, 0x00002000 | 0x00000400)
                except PackageManager.NameNotFoundException as error:
                    _log_error(Icon.TAG, 'Unable to find pkg=%s for icon %s' % (package, self.toString()), error)
                    return None
                if info is None:
                    return None
                self._object = manager.getResourcesForApplication(info)
        from onegram.emulation.java_lang import RuntimeException
        try:
            return self._fix_drawable(self.getResources(), self.getResources().getDrawable(self.getResId(), context.getTheme()))
        except RuntimeException as error:
            _log_error(Icon.TAG, 'Unable to load resource 0x%08x from pkg=%s' % (self.getResId() & 0xffffffff, self.getResPackage()), error)
        return None

    def _load_uri(self, context, adaptive):
        from onegram.emulation.java_io import IOException
        stream = self._uri_input_stream(context)
        if stream is None:
            return None
        try:
            try:
                bitmap = _bitmap_factory().decodeStream(stream)
                if bitmap is None:
                    _log_warning(Icon.TAG, 'Unable to decode image from URI: ' + self.getUriString())
                    return None
                drawable = BitmapDrawable(context.getResources(), self._fix_max_bitmap_size(bitmap))
                if adaptive:
                    from onegram.emulation.android_graphics_drawable_adaptive import AdaptiveIconDrawable
                    return AdaptiveIconDrawable(None, drawable)
                return drawable
            finally:
                stream.close()
        except IOException as error:
            raise _exc('java.lang.IllegalStateException', error.toString()) from error

    def _uri_input_stream(self, context):
        uri = self.getUri()
        scheme = uri.getScheme()
        if scheme in ('content', 'file'):
            try:
                return context.getContentResolver().openInputStream(uri)
            except Exception as error:
                _log_warning(Icon.TAG, 'Unable to load image from URI: ' + uri.toString(), error)
            return None
        from onegram.emulation.java_io import File, FileInputStream, FileNotFoundException
        try:
            return FileInputStream(File(self._string))
        except FileNotFoundException as error:
            _log_warning(Icon.TAG, 'Unable to load image from path: ' + uri.toString(), error)
        return None

    def loadDrawableAsUser(self, context, user_id):
        return self.loadDrawable(context)

    def convertToAshmem(self):
        if (self._type in (Icon.TYPE_BITMAP, Icon.TYPE_ADAPTIVE_BITMAP) and self.getBitmap().isMutable()
                and self.getBitmap().getAllocationByteCount() >= Icon.MIN_ASHMEM_ICON_SIZE):
            self._set_bitmap(self.getBitmap().asShared())
        self._cached_ashmem = True

    def writeToStream(self, stream):
        from onegram.emulation.java_io import DataOutputStream
        data = DataOutputStream(stream)
        data.writeInt(Icon.VERSION_STREAM_SERIALIZER)
        data.writeByte(self._type)
        if self._type in (Icon.TYPE_BITMAP, Icon.TYPE_ADAPTIVE_BITMAP):
            self.getBitmap().compress(CompressFormat.PNG, 100, data)
        elif self._type == Icon.TYPE_DATA:
            data.writeInt(self.getDataLength())
            data.write(self.getDataBytes(), self.getDataOffset(), self.getDataLength())
        elif self._type == Icon.TYPE_RESOURCE:
            data.writeUTF(self.getResPackage())
            data.writeInt(self.getResId())
        elif self._type in (Icon.TYPE_URI, Icon.TYPE_URI_ADAPTIVE_BITMAP):
            data.writeUTF(self.getUriString())

    @staticmethod
    def createFromStream(stream):
        from onegram.emulation.java_io import DataInputStream
        data = DataInputStream(stream)
        version = data.readInt()
        if version >= Icon.VERSION_STREAM_SERIALIZER:
            icon_type = data.readByte()
            if icon_type == Icon.TYPE_BITMAP:
                return Icon.createWithBitmap(_bitmap_factory().decodeStream(data))
            if icon_type == Icon.TYPE_ADAPTIVE_BITMAP:
                return Icon.createWithAdaptiveBitmap(_bitmap_factory().decodeStream(data))
            if icon_type == Icon.TYPE_DATA:
                length = data.readInt()
                payload = jvm.array_type('byte')(length)
                data.read(payload, 0, length)
                return Icon.createWithData(payload, 0, length)
            if icon_type == Icon.TYPE_RESOURCE:
                package = data.readUTF()
                return Icon.createWithResource(package, data.readInt())
            if icon_type == Icon.TYPE_URI:
                return Icon.createWithContentUri(data.readUTF())
            if icon_type == Icon.TYPE_URI_ADAPTIVE_BITMAP:
                return Icon.createWithAdaptiveBitmapContentUri(data.readUTF())
        return None

    def sameAs(self, other):
        if other is self:
            return True
        if self._type != other.getType():
            return False
        if self._type in (Icon.TYPE_BITMAP, Icon.TYPE_ADAPTIVE_BITMAP):
            return self.getBitmap() is other.getBitmap()
        if self._type == Icon.TYPE_DATA:
            return (self.getDataLength() == other.getDataLength() and self.getDataOffset() == other.getDataOffset()
                    and list(self.getDataBytes()) == list(other.getDataBytes()))
        if self._type == Icon.TYPE_RESOURCE:
            return (self.getResId() == other.getResId() and self.getResPackage() == other.getResPackage()
                    and self._use_monochrome == other._use_monochrome and self._inset_scale == other._inset_scale)
        if self._type in (Icon.TYPE_URI, Icon.TYPE_URI_ADAPTIVE_BITMAP):
            return self.getUriString() == other.getUriString()
        return False

    @staticmethod
    def createWithResource(source, resource_id):
        from onegram.emulation.android_content import Resources
        if isinstance(source, str):
            icon = Icon(Icon.TYPE_RESOURCE)
            icon._int1 = int(resource_id)
            icon._string = source
            return icon
        if source is None:
            raise _exc('java.lang.IllegalArgumentException', 'Context must not be null.')
        icon = Icon(Icon.TYPE_RESOURCE)
        icon._int1 = int(resource_id)
        icon._string = source.getResourcePackageName(resource_id) if isinstance(source, Resources) else source.getPackageName()
        return icon

    @staticmethod
    def createWithResourceAdaptiveDrawable(package, resource_id, use_monochrome, inset):
        if package is None:
            raise _exc('java.lang.IllegalArgumentException', 'Resource package name must not be null.')
        icon = Icon(Icon.TYPE_RESOURCE)
        icon._int1 = int(resource_id)
        icon._use_monochrome = bool(use_monochrome)
        icon._inset_scale = float32(inset)
        icon._string = package
        return icon

    @staticmethod
    def createWithBitmap(bitmap):
        if bitmap is None:
            raise _exc('java.lang.IllegalArgumentException', 'Bitmap must not be null.')
        icon = Icon(Icon.TYPE_BITMAP)
        icon._set_bitmap(bitmap)
        return icon

    @staticmethod
    def createWithAdaptiveBitmap(bitmap):
        if bitmap is None:
            raise _exc('java.lang.IllegalArgumentException', 'Bitmap must not be null.')
        icon = Icon(Icon.TYPE_ADAPTIVE_BITMAP)
        icon._set_bitmap(bitmap)
        return icon

    @staticmethod
    def createWithData(data, offset, length):
        if data is None:
            raise _exc('java.lang.IllegalArgumentException', 'Data must not be null.')
        icon = Icon(Icon.TYPE_DATA)
        icon._object = data
        icon._int1 = int(length)
        icon._int2 = int(offset)
        return icon

    @staticmethod
    def createWithContentUri(uri):
        if uri is None:
            raise _exc('java.lang.IllegalArgumentException', 'Uri must not be null.')
        icon = Icon(Icon.TYPE_URI)
        icon._string = uri if isinstance(uri, str) else uri.toString()
        return icon

    @staticmethod
    def createWithAdaptiveBitmapContentUri(uri):
        if uri is None:
            raise _exc('java.lang.IllegalArgumentException', 'Uri must not be null.')
        icon = Icon(Icon.TYPE_URI_ADAPTIVE_BITMAP)
        icon._string = uri if isinstance(uri, str) else uri.toString()
        return icon

    def setTint(self, tint):
        return self.setTintList(ColorStateList.valueOf(tint))

    def setTintList(self, tint_list):
        self._tint_list = tint_list
        return self

    def getTintList(self):
        return self._tint_list

    def setTintMode(self, mode):
        self._blend_mode = blend_mode_for(mode)
        return self

    def setTintBlendMode(self, mode):
        self._blend_mode = mode
        return self

    def getTintBlendMode(self):
        return self._blend_mode

    def hasTint(self):
        return self._tint_list is not None or self._blend_mode is not DEFAULT_BLEND_MODE

    @staticmethod
    def createWithFilePath(path):
        if path is None:
            raise _exc('java.lang.IllegalArgumentException', 'Path must not be null.')
        icon = Icon(Icon.TYPE_URI)
        icon._string = path
        return icon

    def toString(self):
        parts = ['Icon(typ=', _TYPE_NAMES.get(self._type, 'UNKNOWN')]
        if self._type in (Icon.TYPE_BITMAP, Icon.TYPE_ADAPTIVE_BITMAP):
            parts.append(' size=%dx%d' % (self.getBitmap().getWidth(), self.getBitmap().getHeight()))
        elif self._type == Icon.TYPE_RESOURCE:
            parts.append(' pkg=%s id=0x%08x' % (jcollections.jstr(self.getResPackage()), self.getResId() & 0xffffffff))
        elif self._type == Icon.TYPE_DATA:
            parts.append(' len=%d' % self.getDataLength())
            if self.getDataOffset() != 0:
                parts.append(' off=%d' % self.getDataOffset())
        elif self._type in (Icon.TYPE_URI, Icon.TYPE_URI_ADAPTIVE_BITMAP):
            parts.append(' uri=' + jcollections.jstr(self.getUriString()))
        if self._tint_list is not None:
            parts.append(' tint=' + '|'.join('0x%08x' % (color & 0xffffffff) for color in self._tint_list.getColors()))
        if self._blend_mode is not DEFAULT_BLEND_MODE:
            parts.append(' mode=' + jcollections.jstr(self._blend_mode))
        parts.append(')')
        return ''.join(parts)

    def describeContents(self):
        return 1 if self._type in (Icon.TYPE_BITMAP, Icon.TYPE_ADAPTIVE_BITMAP, Icon.TYPE_DATA) else 0

    @staticmethod
    def _scale_down(bitmap, max_width, max_height):
        width, height = bitmap.getWidth(), bitmap.getHeight()
        if width > max_width or height > max_height:
            scale = min(float32(float32(max_width) / width), float32(float32(max_height) / height))
            bitmap = Bitmap.createScaledBitmap(bitmap, max(1, int(float32(scale * width))), max(1, int(float32(scale * height))), True)
        return bitmap

    def scaleDownIfNecessary(self, *arguments):
        if not isinstance(self, Icon):
            return Icon._scale_down(self, *arguments)
        if len(arguments) == 3:
            return Icon._scale_down(*arguments)
        if self._type not in (Icon.TYPE_BITMAP, Icon.TYPE_ADAPTIVE_BITMAP):
            return None
        self._set_bitmap(Icon._scale_down(self.getBitmap(), arguments[0], arguments[1]))
        return None
