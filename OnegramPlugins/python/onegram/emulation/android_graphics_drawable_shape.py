import copy
import math

from onegram import jcollections, jvm
from onegram.emulation.android_color_state import ColorStateList
from onegram.emulation.android_graphics_drawable import (DEFAULT_BLEND_MODE, ConstantState, Drawable, filter_arguments, resolve_density,
                                                         scale_from_density)
from onegram.emulation.android_graphics_geometry import DashPathEffect, Path
from onegram.emulation.android_graphics_paint import Paint, Style
from onegram.emulation.android_graphics_rect import Insets, PixelFormat, Rect, RectF, float_bits
from onegram.emulation.android_graphics_shader import LinearGradient, RadialGradient, Shader, SweepGradient
from onegram.emulation.java_lang_core import Enum, define_enum, float32
from onegram.jvm import JavaObject, java_class

RADIUS_TYPE_PIXELS = 0
RADIUS_TYPE_FRACTION = 1
RADIUS_TYPE_FRACTION_PARENT = 2
DEFAULT_INNER_RADIUS_RATIO = 3.0
DEFAULT_THICKNESS_RATIO = 9.0
_BLACK = -16777216


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _i32(value):
    return jcollections._int32(int(value))


def _float_array(values):
    return jvm.array_type('float')(list(values))


def _int_array(values):
    return jvm.array_type('int')(list(values))


def _clone_array(values):
    return type(values)(list(values)) if isinstance(values, jvm.JavaArray) else list(values)


def _value_hash(value):
    if value is None:
        return 0
    if isinstance(value, bool):
        return 1231 if value else 1237
    if isinstance(value, float):
        return float_bits(value)
    if isinstance(value, int):
        return _i32(value)
    return _i32(value.hashCode())


def objects_hash(*values):
    result = 1
    for value in values:
        result = _i32(31 * result + _value_hash(value))
    return result


def float_array_hash(values):
    if values is None:
        return 0
    result = 1
    for value in values:
        result = _i32(31 * result + float_bits(value))
    return result


def float_arrays_equal(first, second):
    if first is second:
        return True
    if first is None or second is None or len(first) != len(second):
        return False
    return all(float_bits(a) == float_bits(b) for a, b in zip(first, second))


def _objects_equal(first, second):
    return first is second or (first is not None and first.equals(second))


def _float_equal(first, second):
    return float_bits(first) == float_bits(second)


def _java_floor(value):
    return int(math.floor(value))


def _java_ceil(value):
    return int(math.ceil(value))


def is_opaque(color):
    return ((color >> 24) & 0xff) == 0xff


@java_class('android.graphics.drawable.GradientDrawable$Orientation')
class Orientation(Enum):
    pass


define_enum(Orientation, ('TOP_BOTTOM', 'TR_BL', 'RIGHT_LEFT', 'BR_TL', 'BOTTOM_TOP', 'BL_TR', 'LEFT_RIGHT', 'TL_BR'))


@java_class('android.graphics.drawable.GradientDrawable$GradientState')
class GradientState(ConstantState):
    def __init__(self, *arguments):
        if len(arguments) == 2 and isinstance(arguments[0], GradientState):
            self._copy_from(arguments[0], arguments[1])
            return
        self._defaults()
        self.mOrientation = arguments[0]
        self.setGradientColors(arguments[1])

    def _defaults(self):
        self.mChangingConfigurations = 0
        self.mShape = GradientDrawable.RECTANGLE
        self.mGradient = GradientDrawable.LINEAR_GRADIENT
        self.mAngle = 0
        self.mOrientation = None
        self.mSolidColors = None
        self.mStrokeColors = None
        self.mGradientColors = None
        self.mTempColors = None
        self.mTempPositions = None
        self.mPositions = None
        self.mStrokeWidth = -1
        self.mStrokeDashWidth = 0.0
        self.mStrokeDashGap = 0.0
        self.mRadius = 0.0
        self.mRadiusArray = None
        self.mPadding = None
        self.mWidth = -1
        self.mHeight = -1
        self.mInnerRadiusRatio = DEFAULT_INNER_RADIUS_RATIO
        self.mThicknessRatio = DEFAULT_THICKNESS_RATIO
        self.mInnerRadius = -1
        self.mThickness = -1
        self.mDither = False
        self.mOpticalInsets = Insets.NONE
        self.mCenterX = 0.5
        self.mCenterY = 0.5
        self.mGradientRadius = 0.5
        self.mGradientRadiusType = RADIUS_TYPE_PIXELS
        self.mUseLevel = False
        self.mUseLevelForShape = True
        self.mOpaqueOverBounds = False
        self.mOpaqueOverShape = False
        self.mTint = None
        self.mBlendMode = DEFAULT_BLEND_MODE
        self.mDensity = 160
        self.mThemeAttrs = None

    def _copy_from(self, orig, resources):
        self._defaults()
        self.mChangingConfigurations = orig.mChangingConfigurations
        self.mShape = orig.mShape
        self.mGradient = orig.mGradient
        self.mAngle = orig.mAngle
        self.mOrientation = orig.mOrientation
        self.mSolidColors = orig.mSolidColors
        if orig.mGradientColors is not None:
            self.mGradientColors = list(orig.mGradientColors)
        if orig.mPositions is not None:
            self.mPositions = _clone_array(orig.mPositions)
        self.mStrokeColors = orig.mStrokeColors
        self.mStrokeWidth = orig.mStrokeWidth
        self.mStrokeDashWidth = orig.mStrokeDashWidth
        self.mStrokeDashGap = orig.mStrokeDashGap
        self.mRadius = orig.mRadius
        if orig.mRadiusArray is not None:
            self.mRadiusArray = _clone_array(orig.mRadiusArray)
        if orig.mPadding is not None:
            self.mPadding = Rect(orig.mPadding)
        self.mWidth = orig.mWidth
        self.mHeight = orig.mHeight
        self.mInnerRadiusRatio = orig.mInnerRadiusRatio
        self.mThicknessRatio = orig.mThicknessRatio
        self.mInnerRadius = orig.mInnerRadius
        self.mThickness = orig.mThickness
        self.mDither = orig.mDither
        self.mOpticalInsets = orig.mOpticalInsets
        self.mCenterX = orig.mCenterX
        self.mCenterY = orig.mCenterY
        self.mGradientRadius = orig.mGradientRadius
        self.mGradientRadiusType = orig.mGradientRadiusType
        self.mUseLevel = orig.mUseLevel
        self.mUseLevelForShape = orig.mUseLevelForShape
        self.mOpaqueOverBounds = orig.mOpaqueOverBounds
        self.mOpaqueOverShape = orig.mOpaqueOverShape
        self.mTint = orig.mTint
        self.mBlendMode = orig.mBlendMode
        self.mThemeAttrs = orig.mThemeAttrs
        self.mDensity = resolve_density(resources, orig.mDensity)
        if orig.mDensity != self.mDensity:
            self._apply_density_scaling(orig.mDensity, self.mDensity)

    def setDensity(self, target_density):
        if self.mDensity != target_density:
            source_density = self.mDensity
            self.mDensity = target_density
            self._apply_density_scaling(source_density, target_density)

    def hasCenterColor(self):
        return self.mGradientColors is not None and len(self.mGradientColors) == 3

    def _apply_density_scaling(self, source, target):
        if self.mInnerRadius > 0:
            self.mInnerRadius = scale_from_density(self.mInnerRadius, source, target, True)
        if self.mThickness > 0:
            self.mThickness = scale_from_density(self.mThickness, source, target, True)
        if self.mOpticalInsets is not Insets.NONE:
            insets = self.mOpticalInsets
            self.mOpticalInsets = Insets.of(scale_from_density(insets.left, source, target, True), scale_from_density(insets.top, source, target, True),
                                            scale_from_density(insets.right, source, target, True),
                                            scale_from_density(insets.bottom, source, target, True))
        if self.mPadding is not None:
            self.mPadding.left = scale_from_density(self.mPadding.left, source, target, False)
            self.mPadding.top = scale_from_density(self.mPadding.top, source, target, False)
            self.mPadding.right = scale_from_density(self.mPadding.right, source, target, False)
            self.mPadding.bottom = scale_from_density(self.mPadding.bottom, source, target, False)
        if self.mRadius > 0:
            self.mRadius = scale_from_density(self.mRadius, source, target)
        if self.mRadiusArray is not None:
            for index in range(4):
                self.mRadiusArray[index] = float32(scale_from_density(int(self.mRadiusArray[index]), source, target, True))
        if self.mStrokeWidth > 0:
            self.mStrokeWidth = scale_from_density(self.mStrokeWidth, source, target, True)
        if self.mStrokeDashWidth > 0:
            self.mStrokeDashWidth = scale_from_density(self.mStrokeDashGap, source, target)
        if self.mStrokeDashGap > 0:
            self.mStrokeDashGap = scale_from_density(self.mStrokeDashGap, source, target)
        if self.mGradientRadiusType == RADIUS_TYPE_PIXELS:
            self.mGradientRadius = scale_from_density(self.mGradientRadius, source, target)
        if self.mWidth > 0:
            self.mWidth = scale_from_density(self.mWidth, source, target, True)
        if self.mHeight > 0:
            self.mHeight = scale_from_density(self.mHeight, source, target, True)

    def canApplyTheme(self):
        gradient_state = self.mGradientColors is not None
        if self.mGradientColors is not None:
            for color in self.mGradientColors:
                gradient_state |= color is not None and color.canApplyTheme()
        return (self.mThemeAttrs is not None or (self.mTint is not None and self.mTint.canApplyTheme())
                or (self.mStrokeColors is not None and self.mStrokeColors.canApplyTheme())
                or (self.mSolidColors is not None and self.mSolidColors.canApplyTheme()) or gradient_state or ConstantState.canApplyTheme(self))

    def newDrawable(self, *arguments):
        if not arguments:
            return GradientDrawable.from_state(self, None)
        resources = arguments[0]
        density = resolve_density(resources, self.mDensity)
        state = GradientState(self, resources) if density != self.mDensity else self
        return GradientDrawable.from_state(state, resources)

    def getChangingConfigurations(self):
        return (self.mChangingConfigurations | (self.mStrokeColors.getChangingConfigurations() if self.mStrokeColors is not None else 0)
                | (self.mSolidColors.getChangingConfigurations() if self.mSolidColors is not None else 0)
                | (self.mTint.getChangingConfigurations() if self.mTint is not None else 0))

    def setShape(self, shape):
        self.mShape = int(shape)
        self.computeOpacity()

    def setGradientType(self, gradient):
        self.mGradient = int(gradient)

    def setGradientCenter(self, x, y):
        self.mCenterX = float32(x)
        self.mCenterY = float32(y)

    def getOrientation(self):
        return self.mOrientation

    def setGradientColors(self, colors):
        if colors is None:
            self.mGradientColors = None
        else:
            self.mGradientColors = [ColorStateList.valueOf(color) for color in colors]
        self.mSolidColors = None
        self.computeOpacity()

    def setSolidColors(self, colors):
        self.mGradientColors = None
        self.mSolidColors = colors
        self.computeOpacity()

    def computeOpacity(self):
        self.mOpaqueOverBounds = False
        self.mOpaqueOverShape = False
        if self.mGradientColors is not None:
            for color in self.mGradientColors:
                if color is not None and not is_opaque(color.getDefaultColor()):
                    return
        if self.mGradientColors is None and self.mSolidColors is None:
            return
        self.mOpaqueOverShape = True
        self.mOpaqueOverBounds = self.mShape == GradientDrawable.RECTANGLE and self.mRadius <= 0 and self.mRadiusArray is None

    def setStroke(self, width, colors, dash_width, dash_gap):
        self.mStrokeWidth = int(width)
        self.mStrokeColors = colors
        self.mStrokeDashWidth = float32(dash_width)
        self.mStrokeDashGap = float32(dash_gap)
        self.computeOpacity()

    def setCornerRadius(self, radius):
        radius = float32(radius)
        if radius < 0:
            radius = 0.0
        self.mRadius = radius
        self.mRadiusArray = None
        self.computeOpacity()

    def setCornerRadii(self, radii):
        self.mRadiusArray = radii
        if radii is None:
            self.mRadius = 0.0
        self.computeOpacity()

    def setSize(self, width, height):
        self.mWidth = int(width)
        self.mHeight = int(height)

    def setGradientRadius(self, gradient_radius, radius_type):
        self.mGradientRadius = float32(gradient_radius)
        self.mGradientRadiusType = int(radius_type)


@java_class('android.graphics.drawable.GradientDrawable')
class GradientDrawable(Drawable):
    sWrapNegativeAngleMeasurements = True
    RECTANGLE = 0
    OVAL = 1
    LINE = 2
    RING = 3
    LINEAR_GRADIENT = 0
    RADIAL_GRADIENT = 1
    SWEEP_GRADIENT = 2
    Orientation = Orientation

    def __init__(self, *arguments):
        if arguments:
            state = GradientState(arguments[0], arguments[1])
        else:
            state = GradientState(Orientation.TOP_BOTTOM, None)
        self._init_gradient(state, None)

    def _init_gradient(self, state, resources):
        Drawable.__init__(self)
        self._fill_paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self._padding = None
        self._stroke_paint = None
        self._color_filter = None
        self._blend_mode_color_filter = None
        self._alpha = 0xFF
        self._path = Path()
        self._rect = RectF()
        self._layer_paint = None
        self._gradient_is_dirty = False
        self._mutated = False
        self._ring_path = None
        self._path_is_dirty = True
        self._gradient_radius = 0.0
        self._gradient_state = state
        self._update_local_state(resources)

    @staticmethod
    def from_state(state, resources):
        drawable = GradientDrawable.__new__(GradientDrawable)
        drawable._init_gradient(state, resources)
        return drawable

    def getPadding(self, padding):
        if self._padding is not None:
            padding.set(self._padding)
            return True
        return Drawable.getPadding(self, padding)

    def setCornerRadii(self, radii):
        self._gradient_state.setCornerRadii(radii)
        self._path_is_dirty = True
        self.invalidateSelf()

    def getCornerRadii(self):
        radii = self._gradient_state.mRadiusArray
        if radii is None:
            return None
        return _float_array(radii)

    def setCornerRadius(self, radius):
        self._gradient_state.setCornerRadius(radius)
        self._path_is_dirty = True
        self.invalidateSelf()

    def getCornerRadius(self):
        return self._gradient_state.mRadius

    def setStroke(self, width, color, *dash):
        dash_width, dash_gap = (float32(dash[0]), float32(dash[1])) if dash else (0.0, 0.0)
        width = int(width)
        if color is None or isinstance(color, ColorStateList):
            self._gradient_state.setStroke(width, color, dash_width, dash_gap)
            stroke_color = 0 if color is None else color.getColorForState(self.getState(), 0)
        else:
            stroke_color = _i32(color)
            self._gradient_state.setStroke(width, ColorStateList.valueOf(stroke_color), dash_width, dash_gap)
        self._set_stroke_internal(width, stroke_color, dash_width, dash_gap)

    def _set_stroke_internal(self, width, color, dash_width, dash_gap):
        if self._stroke_paint is None:
            self._stroke_paint = Paint(Paint.ANTI_ALIAS_FLAG)
            self._stroke_paint.setStyle(Style.STROKE)
        self._stroke_paint.setStrokeWidth(width)
        self._stroke_paint.setColor(color)
        effect = None
        if dash_width > 0:
            effect = DashPathEffect(_float_array((dash_width, dash_gap)), 0)
        self._stroke_paint.setPathEffect(effect)
        self._gradient_is_dirty = True
        self.invalidateSelf()

    def setSize(self, width, height):
        self._gradient_state.setSize(width, height)
        self._path_is_dirty = True
        self.invalidateSelf()

    def setShape(self, shape):
        self._ring_path = None
        self._path_is_dirty = True
        self._gradient_state.setShape(shape)
        self.invalidateSelf()

    def getShape(self):
        return self._gradient_state.mShape

    def setGradientType(self, gradient):
        self._gradient_state.setGradientType(gradient)
        self._gradient_is_dirty = True
        self.invalidateSelf()

    def getGradientType(self):
        return self._gradient_state.mGradient

    def setGradientCenter(self, x, y):
        self._gradient_state.setGradientCenter(x, y)
        self._gradient_is_dirty = True
        self.invalidateSelf()

    def getGradientCenterX(self):
        return self._gradient_state.mCenterX

    def getGradientCenterY(self):
        return self._gradient_state.mCenterY

    def setGradientRadius(self, gradient_radius):
        self._gradient_state.setGradientRadius(gradient_radius, RADIUS_TYPE_PIXELS)
        self._gradient_is_dirty = True
        self.invalidateSelf()

    def getGradientRadius(self):
        if self._gradient_state.mGradient != GradientDrawable.RADIAL_GRADIENT:
            return 0.0
        self._ensure_valid_rect()
        return self._gradient_radius

    def setUseLevel(self, use_level):
        self._gradient_state.mUseLevel = bool(use_level)
        self._gradient_is_dirty = True
        self.invalidateSelf()

    def getUseLevel(self):
        return self._gradient_state.mUseLevel

    def _modulate_alpha(self, alpha):
        scale = self._alpha + (self._alpha >> 7)
        return (alpha * scale) >> 8

    def getOrientation(self):
        return self._gradient_state.mOrientation

    def setOrientation(self, orientation):
        self._gradient_state.mOrientation = orientation
        self._gradient_is_dirty = True
        self.invalidateSelf()

    def setColors(self, colors, offsets=None):
        self._gradient_state.setGradientColors(colors)
        self._gradient_state.mPositions = offsets
        self._gradient_is_dirty = True
        self.invalidateSelf()

    def getColors(self):
        gradient_colors = self._gradient_state.mGradientColors
        if gradient_colors is None:
            return None
        return _int_array(color.getDefaultColor() if color is not None else 0 for color in gradient_colors)

    def draw(self, canvas):
        if not self._ensure_valid_rect():
            return
        fill_paint, stroke_paint = self._fill_paint, self._stroke_paint
        previous_fill_alpha = fill_paint.getAlpha()
        previous_stroke_alpha = stroke_paint.getAlpha() if stroke_paint is not None else 0
        current_fill_alpha = self._modulate_alpha(previous_fill_alpha)
        current_stroke_alpha = self._modulate_alpha(previous_stroke_alpha)
        have_stroke = current_stroke_alpha > 0 and stroke_paint is not None and stroke_paint.getStrokeWidth() > 0
        have_fill = current_fill_alpha > 0
        state = self._gradient_state
        color_filter = self._color_filter if self._color_filter is not None else self._blend_mode_color_filter
        use_layer = (have_stroke and have_fill and state.mShape != GradientDrawable.LINE and current_stroke_alpha < 255
                     and (self._alpha < 255 or color_filter is not None))
        rect = self._rect
        if use_layer:
            if self._layer_paint is None:
                self._layer_paint = Paint()
            self._layer_paint.setDither(state.mDither)
            self._layer_paint.setAlpha(self._alpha)
            self._layer_paint.setColorFilter(color_filter)
            radius = stroke_paint.getStrokeWidth()
            canvas.saveLayer(float32(rect.left - radius), float32(rect.top - radius), float32(rect.right + radius), float32(rect.bottom + radius),
                             self._layer_paint)
            fill_paint.setColorFilter(None)
            stroke_paint.setColorFilter(None)
        else:
            fill_paint.setAlpha(current_fill_alpha)
            fill_paint.setDither(state.mDither)
            fill_paint.setColorFilter(color_filter)
            if color_filter is not None and state.mSolidColors is None:
                fill_paint.setColor(_i32(self._alpha << 24))
            if have_stroke:
                stroke_paint.setAlpha(current_stroke_alpha)
                stroke_paint.setDither(state.mDither)
                stroke_paint.setColorFilter(color_filter)
        shape = state.mShape
        if shape == GradientDrawable.RECTANGLE:
            if state.mRadiusArray is not None:
                self._build_path_if_dirty()
                canvas.drawPath(self._path, fill_paint)
                if have_stroke:
                    canvas.drawPath(self._path, stroke_paint)
            elif state.mRadius > 0.0:
                radius = min(state.mRadius, float32(min(rect.width(), rect.height()) * 0.5))
                canvas.drawRoundRect(rect, radius, radius, fill_paint)
                if have_stroke:
                    canvas.drawRoundRect(rect, radius, radius, stroke_paint)
            else:
                if fill_paint.getColor() != 0 or color_filter is not None or fill_paint.getShader() is not None:
                    canvas.drawRect(rect, fill_paint)
                if have_stroke:
                    canvas.drawRect(rect, stroke_paint)
        elif shape == GradientDrawable.OVAL:
            canvas.drawOval(rect, fill_paint)
            if have_stroke:
                canvas.drawOval(rect, stroke_paint)
        elif shape == GradientDrawable.LINE:
            center_y = rect.centerY()
            if have_stroke:
                canvas.drawLine(rect.left, center_y, rect.right, center_y, stroke_paint)
        elif shape == GradientDrawable.RING:
            path = self._build_ring(state)
            canvas.drawPath(path, fill_paint)
            if have_stroke:
                canvas.drawPath(path, stroke_paint)
        if use_layer:
            canvas.restore()
        else:
            fill_paint.setAlpha(previous_fill_alpha)
            if have_stroke:
                stroke_paint.setAlpha(previous_stroke_alpha)

    def setXfermode(self, mode):
        Drawable.setXfermode(self, mode)
        self._fill_paint.setXfermode(mode)

    def setAntiAlias(self, antialias):
        self._fill_paint.setAntiAlias(antialias)

    def _build_path_if_dirty(self):
        if self._path_is_dirty:
            self._ensure_valid_rect()
            self._path.reset()
            self._path.addRoundRect(self._rect, self._gradient_state.mRadiusArray, Path.Direction.CW)
            self._path_is_dirty = False

    def setInnerRadiusRatio(self, ratio):
        ratio = float32(ratio)
        if ratio <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Ratio must be greater than zero')
        self._gradient_state.mInnerRadiusRatio = ratio
        self._path_is_dirty = True
        self.invalidateSelf()

    def getInnerRadiusRatio(self):
        return self._gradient_state.mInnerRadiusRatio

    def setInnerRadius(self, inner_radius):
        self._gradient_state.mInnerRadius = int(inner_radius)
        self._path_is_dirty = True
        self.invalidateSelf()

    def getInnerRadius(self):
        return self._gradient_state.mInnerRadius

    def setThicknessRatio(self, ratio):
        ratio = float32(ratio)
        if ratio <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Ratio must be greater than zero')
        self._gradient_state.mThicknessRatio = ratio
        self._path_is_dirty = True
        self.invalidateSelf()

    def getThicknessRatio(self):
        return self._gradient_state.mThicknessRatio

    def setThickness(self, thickness):
        self._gradient_state.mThickness = int(thickness)
        self._path_is_dirty = True
        self.invalidateSelf()

    def getThickness(self):
        return self._gradient_state.mThickness

    def setPadding(self, left, top, right, bottom):
        if self._gradient_state.mPadding is None:
            self._gradient_state.mPadding = Rect()
        self._gradient_state.mPadding.set(left, top, right, bottom)
        self._padding = self._gradient_state.mPadding
        self.invalidateSelf()

    def _build_ring(self, state):
        if self._ring_path is not None and (not state.mUseLevelForShape or not self._path_is_dirty):
            return self._ring_path
        self._path_is_dirty = False
        sweep = float32(float32(360.0 * self.getLevel()) / 10000.0) if state.mUseLevelForShape else 360.0
        bounds = RectF(self._rect)
        x = float32(bounds.width() / 2.0)
        y = float32(bounds.height() / 2.0)
        thickness = float32(state.mThickness) if state.mThickness != -1 else float32(bounds.width() / state.mThicknessRatio)
        radius = float32(state.mInnerRadius) if state.mInnerRadius != -1 else float32(bounds.width() / state.mInnerRadiusRatio)
        inner_bounds = RectF(bounds)
        inner_bounds.inset(float32(x - radius), float32(y - radius))
        bounds = RectF(inner_bounds)
        bounds.inset(-thickness, -thickness)
        if self._ring_path is None:
            self._ring_path = Path()
        else:
            self._ring_path.reset()
        ring_path = self._ring_path
        if -360 < sweep < 360:
            ring_path.setFillType(Path.FillType.EVEN_ODD)
            ring_path.moveTo(float32(x + radius), y)
            ring_path.lineTo(float32(float32(x + radius) + thickness), y)
            ring_path.arcTo(bounds, 0.0, sweep, False)
            ring_path.arcTo(inner_bounds, sweep, -sweep, False)
            ring_path.close()
        else:
            ring_path.addOval(bounds, Path.Direction.CW)
            ring_path.addOval(inner_bounds, Path.Direction.CCW)
        return ring_path

    def setColor(self, color):
        if color is None:
            self.setColor(0)
        elif isinstance(color, ColorStateList):
            state_color = color.getColorForState(self.getState(), 0)
            self._gradient_state.setSolidColors(color)
            self._fill_paint.setColor(state_color)
            self.invalidateSelf()
        else:
            color = _i32(color)
            self._gradient_state.setSolidColors(ColorStateList.valueOf(color))
            self._fill_paint.setColor(color)
            self.invalidateSelf()

    def getColor(self):
        return self._gradient_state.mSolidColors

    def onStateChange(self, state_set):
        invalidate = False
        state = self._gradient_state
        solid_colors = state.mSolidColors
        if solid_colors is not None:
            new_color = solid_colors.getColorForState(state_set, 0)
            if self._fill_paint.getColor() != new_color:
                self._fill_paint.setColor(new_color)
                invalidate = True
        stroke_paint = self._stroke_paint
        if stroke_paint is not None and state.mStrokeColors is not None:
            new_color = state.mStrokeColors.getColorForState(state_set, 0)
            if stroke_paint.getColor() != new_color:
                stroke_paint.setColor(new_color)
                invalidate = True
        if state.mTint is not None and state.mBlendMode is not None:
            self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, state.mTint, state.mBlendMode)
            invalidate = True
        if invalidate:
            self.invalidateSelf()
            return True
        return False

    def isStateful(self):
        state = self._gradient_state
        return (Drawable.isStateful(self) or (state.mSolidColors is not None and state.mSolidColors.isStateful())
                or (state.mStrokeColors is not None and state.mStrokeColors.isStateful()) or (state.mTint is not None and state.mTint.isStateful()))

    def hasFocusStateSpecified(self):
        state = self._gradient_state
        return ((state.mSolidColors is not None and state.mSolidColors.hasFocusStateSpecified())
                or (state.mStrokeColors is not None and state.mStrokeColors.hasFocusStateSpecified())
                or (state.mTint is not None and state.mTint.hasFocusStateSpecified()))

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self._gradient_state.getChangingConfigurations()

    def setAlpha(self, alpha):
        if alpha != self._alpha:
            self._alpha = int(alpha)
            self.invalidateSelf()

    def getAlpha(self):
        return self._alpha

    def setDither(self, dither):
        if dither != self._gradient_state.mDither:
            self._gradient_state.mDither = bool(dither)
            self.invalidateSelf()

    def getColorFilter(self):
        return self._color_filter

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is not None and arguments[0] is not self._color_filter:
            self._color_filter = arguments[0]
            self.invalidateSelf()

    def setTintList(self, tint):
        self._gradient_state.mTint = tint
        self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, tint, self._gradient_state.mBlendMode)
        self.invalidateSelf()

    def setTintBlendMode(self, blend_mode):
        self._gradient_state.mBlendMode = blend_mode
        self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, self._gradient_state.mTint, blend_mode)
        self.invalidateSelf()

    def getOpacity(self):
        if self._alpha == 255 and self._gradient_state.mOpaqueOverBounds and self._is_opaque_for_state():
            return PixelFormat.OPAQUE
        return PixelFormat.TRANSLUCENT

    def onBoundsChange(self, bounds):
        Drawable.onBoundsChange(self, bounds)
        self._ring_path = None
        self._path_is_dirty = True
        self._gradient_is_dirty = True

    def onLevelChange(self, level):
        Drawable.onLevelChange(self, level)
        self._gradient_is_dirty = True
        self._path_is_dirty = True
        self.invalidateSelf()
        return True

    def _ensure_valid_rect(self):
        if self._gradient_is_dirty:
            self._gradient_is_dirty = False
            bounds = self.getBounds()
            inset = 0.0
            if self._stroke_paint is not None:
                inset = float32(self._stroke_paint.getStrokeWidth() * 0.5)
            state = self._gradient_state
            self._rect.set(float32(bounds.left + inset), float32(bounds.top + inset), float32(bounds.right - inset), float32(bounds.bottom - inset))
            gradient_colors = None
            if state.mGradientColors is not None:
                gradient_colors = _int_array(color.getDefaultColor() if color is not None else 0 for color in state.mGradientColors)
            if gradient_colors is not None:
                self._apply_gradient(state, gradient_colors)
        return not self._rect.isEmpty()

    def _apply_gradient(self, state, gradient_colors):
        r = self._rect
        if state.mGradient == GradientDrawable.LINEAR_GRADIENT:
            level = float32(self.getLevel() / 10000.0) if state.mUseLevel else 1.0
            orientation = state.mOrientation
            if orientation is Orientation.TOP_BOTTOM:
                x0, y0, x1, y1 = r.left, r.top, r.left, float32(level * r.bottom)
            elif orientation is Orientation.TR_BL:
                x0, y0, x1, y1 = r.right, r.top, float32(level * r.left), float32(level * r.bottom)
            elif orientation is Orientation.RIGHT_LEFT:
                x0, y0, x1, y1 = r.right, r.top, float32(level * r.left), r.top
            elif orientation is Orientation.BR_TL:
                x0, y0, x1, y1 = r.right, r.bottom, float32(level * r.left), float32(level * r.top)
            elif orientation is Orientation.BOTTOM_TOP:
                x0, y0, x1, y1 = r.left, r.bottom, r.left, float32(level * r.top)
            elif orientation is Orientation.BL_TR:
                x0, y0, x1, y1 = r.left, r.bottom, float32(level * r.right), float32(level * r.top)
            elif orientation is Orientation.LEFT_RIGHT:
                x0, y0, x1, y1 = r.left, r.top, float32(level * r.right), r.top
            else:
                x0, y0, x1, y1 = r.left, r.top, float32(level * r.right), float32(level * r.bottom)
            self._fill_paint.setShader(LinearGradient(x0, y0, x1, y1, gradient_colors, state.mPositions, Shader.TileMode.CLAMP))
        elif state.mGradient == GradientDrawable.RADIAL_GRADIENT:
            x0 = float32(r.left + float32(float32(r.right - r.left) * state.mCenterX))
            y0 = float32(r.top + float32(float32(r.bottom - r.top) * state.mCenterY))
            radius = state.mGradientRadius
            if state.mGradientRadiusType == RADIUS_TYPE_FRACTION:
                width = float32(state.mWidth) if state.mWidth >= 0 else r.width()
                height = float32(state.mHeight) if state.mHeight >= 0 else r.height()
                radius = float32(radius * min(width, height))
            elif state.mGradientRadiusType == RADIUS_TYPE_FRACTION_PARENT:
                radius = float32(radius * min(r.width(), r.height()))
            if state.mUseLevel:
                radius = float32(radius * float32(self.getLevel() / 10000.0))
            self._gradient_radius = radius
            if radius <= 0:
                radius = float32(0.001)
            self._fill_paint.setShader(RadialGradient(x0, y0, radius, gradient_colors, None, Shader.TileMode.CLAMP))
        elif state.mGradient == GradientDrawable.SWEEP_GRADIENT:
            x0 = float32(r.left + float32(float32(r.right - r.left) * state.mCenterX))
            y0 = float32(r.top + float32(float32(r.bottom - r.top) * state.mCenterY))
            colors = gradient_colors
            positions = None
            if state.mUseLevel:
                length = len(gradient_colors)
                colors = state.mTempColors
                if colors is None or len(colors) != length + 1:
                    colors = state.mTempColors = _int_array([0] * (length + 1))
                colors[0:length] = list(gradient_colors)
                colors[length] = gradient_colors[length - 1]
                positions = state.mTempPositions
                fraction = float32(1.0 / (length - 1)) if length != 1 else math.inf
                if positions is None or len(positions) != length + 1:
                    positions = state.mTempPositions = _float_array([0.0] * (length + 1))
                level = float32(self.getLevel() / 10000.0)
                for index in range(length):
                    positions[index] = float32(float32(index * fraction) * level)
                positions[length] = 1.0
            self._fill_paint.setShader(SweepGradient(x0, y0, colors, positions))
        if state.mSolidColors is None:
            self._fill_paint.setColor(_BLACK)

    def canApplyTheme(self):
        return (self._gradient_state is not None and self._gradient_state.canApplyTheme()) or Drawable.canApplyTheme(self)

    def getIntrinsicWidth(self):
        return self._gradient_state.mWidth

    def getIntrinsicHeight(self):
        return self._gradient_state.mHeight

    def getOpticalInsets(self):
        return self._gradient_state.mOpticalInsets

    def getConstantState(self):
        self._gradient_state.mChangingConfigurations = self.getChangingConfigurations()
        return self._gradient_state

    def _is_opaque_for_state(self):
        if self._gradient_state.mStrokeWidth >= 0 and self._stroke_paint is not None and not is_opaque(self._stroke_paint.getColor()):
            return False
        if self._gradient_state.mGradientColors is None and not is_opaque(self._fill_paint.getColor()):
            return False
        return True

    def getOutline(self, outline):
        state = self._gradient_state
        bounds = self.getBounds()
        use_fill_opacity = state.mOpaqueOverShape and (state.mStrokeWidth <= 0 or self._stroke_paint is None
                                                       or self._stroke_paint.getAlpha() == self._fill_paint.getAlpha())
        outline.setAlpha(float32(self._modulate_alpha(self._fill_paint.getAlpha()) / 255.0) if use_fill_opacity else 0.0)
        if state.mShape == GradientDrawable.RECTANGLE:
            if state.mRadiusArray is not None:
                self._build_path_if_dirty()
                outline.setPath(self._path)
                return
            radius = 0.0
            if state.mRadius > 0.0:
                radius = min(state.mRadius, float32(min(bounds.width(), bounds.height()) * 0.5))
            outline.setRoundRect(bounds, radius)
        elif state.mShape == GradientDrawable.OVAL:
            outline.setOval(bounds)
        elif state.mShape == GradientDrawable.LINE:
            half_stroke = float32(0.0001) if self._stroke_paint is None else float32(self._stroke_paint.getStrokeWidth() * 0.5)
            center_y = float32(bounds.centerY())
            top = _java_floor(float32(center_y - half_stroke))
            bottom = _java_ceil(float32(center_y + half_stroke))
            outline.setRect(bounds.left, top, bounds.right, bottom)

    def mutate(self):
        if not self._mutated and Drawable.mutate(self) is self:
            self._gradient_state = GradientState(self._gradient_state, None)
            self._update_local_state(None)
            self._mutated = True
        return self

    def clearMutated(self):
        Drawable.clearMutated(self)
        self._mutated = False

    def _update_local_state(self, resources):
        state = self._gradient_state
        if state.mSolidColors is not None:
            self._fill_paint.setColor(state.mSolidColors.getColorForState(self.getState(), 0))
        elif state.mGradientColors is None:
            self._fill_paint.setColor(0)
        else:
            self._fill_paint.setColor(_BLACK)
        self._padding = state.mPadding
        if state.mStrokeWidth >= 0:
            self._stroke_paint = Paint(Paint.ANTI_ALIAS_FLAG)
            self._stroke_paint.setStyle(Style.STROKE)
            self._stroke_paint.setStrokeWidth(state.mStrokeWidth)
            if state.mStrokeColors is not None:
                self._stroke_paint.setColor(state.mStrokeColors.getColorForState(self.getState(), 0))
            if state.mStrokeDashWidth != 0.0:
                self._stroke_paint.setPathEffect(DashPathEffect(_float_array((state.mStrokeDashWidth, state.mStrokeDashGap)), 0))
        self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, state.mTint, state.mBlendMode)
        self._gradient_is_dirty = True
        state.computeOpacity()


@java_class('android.graphics.drawable.shapes.Shape')
class Shape(JavaObject):
    _width = 0.0
    _height = 0.0

    def __init__(self):
        self._width = 0.0
        self._height = 0.0

    def getWidth(self):
        return self._width

    def getHeight(self):
        return self._height

    def draw(self, canvas, paint):
        raise _exc('java.lang.AbstractMethodError', 'draw')

    def resize(self, width, height):
        width, height = float32(width), float32(height)
        if width < 0:
            width = 0.0
        if height < 0:
            height = 0.0
        if self._width != width or self._height != height:
            self._width = width
            self._height = height
            self.onResize(width, height)

    def hasAlpha(self):
        return True

    def onResize(self, width, height):
        pass

    def getOutline(self, outline):
        pass

    def clone(self):
        return copy.copy(self)

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return _float_equal(other._width, self._width) and _float_equal(other._height, self._height)

    def hashCode(self):
        return objects_hash(self._width, self._height)


@java_class('android.graphics.drawable.shapes.RectShape')
class RectShape(Shape):
    def __init__(self):
        Shape.__init__(self)
        self._shape_rect = RectF()

    def draw(self, canvas, paint):
        canvas.drawRect(self._shape_rect, paint)

    def getOutline(self, outline):
        rect = self.rect()
        outline.setRect(_java_ceil(rect.left), _java_ceil(rect.top), _java_floor(rect.right), _java_floor(rect.bottom))

    def onResize(self, width, height):
        self._shape_rect.set(0.0, 0.0, width, height)

    def rect(self):
        return self._shape_rect

    def clone(self):
        shape = Shape.clone(self)
        shape._shape_rect = RectF(self._shape_rect)
        return shape

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        if not Shape.equals(self, other):
            return False
        return _objects_equal(self._shape_rect, other._shape_rect)

    def hashCode(self):
        return objects_hash(Shape.hashCode(self), self._shape_rect)


@java_class('android.graphics.drawable.shapes.OvalShape')
class OvalShape(RectShape):
    def draw(self, canvas, paint):
        canvas.drawOval(self.rect(), paint)

    def getOutline(self, outline):
        rect = self.rect()
        outline.setOval(_java_ceil(rect.left), _java_ceil(rect.top), _java_floor(rect.right), _java_floor(rect.bottom))


@java_class('android.graphics.drawable.shapes.RoundRectShape')
class RoundRectShape(RectShape):
    def __init__(self, outer_radii, inset, inner_radii):
        RectShape.__init__(self)
        if outer_radii is not None and len(outer_radii) < 8:
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'outer radii must have >= 8 values')
        if inner_radii is not None and len(inner_radii) < 8:
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'inner radii must have >= 8 values')
        self._outer_radii = outer_radii
        self._inset = inset
        self._inner_radii = inner_radii
        self._inner_rect = RectF() if inset is not None else None
        self._shape_path = Path()

    def draw(self, canvas, paint):
        canvas.drawPath(self._shape_path, paint)

    def getOutline(self, outline):
        if self._inner_rect is not None:
            return
        radius = 0.0
        if self._outer_radii is not None:
            radius = self._outer_radii[0]
            for index in range(1, 8):
                if self._outer_radii[index] != radius:
                    outline.setPath(self._shape_path)
                    return
        rect = self.rect()
        outline.setRoundRect(_java_ceil(rect.left), _java_ceil(rect.top), _java_floor(rect.right), _java_floor(rect.bottom), radius)

    def onResize(self, width, height):
        RectShape.onResize(self, width, height)
        rect = self.rect()
        self._shape_path.reset()
        if self._outer_radii is not None:
            self._shape_path.addRoundRect(rect, self._outer_radii, Path.Direction.CW)
        else:
            self._shape_path.addRect(rect, Path.Direction.CW)
        if self._inner_rect is not None:
            inset = self._inset
            self._inner_rect.set(float32(rect.left + inset.left), float32(rect.top + inset.top), float32(rect.right - inset.right),
                                 float32(rect.bottom - inset.bottom))
            if self._inner_rect.width() < width and self._inner_rect.height() < height:
                if self._inner_radii is not None:
                    self._shape_path.addRoundRect(self._inner_rect, self._inner_radii, Path.Direction.CCW)
                else:
                    self._shape_path.addRect(self._inner_rect, Path.Direction.CCW)

    def clone(self):
        shape = RectShape.clone(self)
        shape._outer_radii = _clone_array(self._outer_radii) if self._outer_radii is not None else None
        shape._inner_radii = _clone_array(self._inner_radii) if self._inner_radii is not None else None
        shape._inset = RectF(self._inset)
        shape._inner_rect = RectF(self._inner_rect)
        shape._shape_path = Path(self._shape_path)
        return shape

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        if not RectShape.equals(self, other):
            return False
        return (float_arrays_equal(self._outer_radii, other._outer_radii) and _objects_equal(self._inset, other._inset)
                and float_arrays_equal(self._inner_radii, other._inner_radii) and _objects_equal(self._inner_rect, other._inner_rect)
                and _objects_equal(self._shape_path, other._shape_path))

    def hashCode(self):
        result = objects_hash(RectShape.hashCode(self), self._inset, self._inner_rect, self._shape_path)
        result = _i32(31 * result + float_array_hash(self._outer_radii))
        return _i32(31 * result + float_array_hash(self._inner_radii))


@java_class('android.graphics.drawable.shapes.ArcShape')
class ArcShape(RectShape):
    def __init__(self, start_angle, sweep_angle):
        RectShape.__init__(self)
        self._start_angle = float32(start_angle)
        self._sweep_angle = float32(sweep_angle)

    def getStartAngle(self):
        return self._start_angle

    def getSweepAngle(self):
        return self._sweep_angle

    def draw(self, canvas, paint):
        canvas.drawArc(self.rect(), self._start_angle, self._sweep_angle, True, paint)

    def getOutline(self, outline):
        pass

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        if not RectShape.equals(self, other):
            return False
        return _float_equal(other._start_angle, self._start_angle) and _float_equal(other._sweep_angle, self._sweep_angle)

    def hashCode(self):
        return objects_hash(RectShape.hashCode(self), self._start_angle, self._sweep_angle)


@java_class('android.graphics.drawable.shapes.PathShape')
class PathShape(Shape):
    def __init__(self, path, std_width, std_height):
        Shape.__init__(self)
        self._shape_path = path
        self._std_width = float32(std_width)
        self._std_height = float32(std_height)
        self._scale_x = 0.0
        self._scale_y = 0.0

    def draw(self, canvas, paint):
        canvas.save()
        canvas.scale(self._scale_x, self._scale_y)
        canvas.drawPath(self._shape_path, paint)
        canvas.restore()

    def onResize(self, width, height):
        self._scale_x = _float_divide(width, self._std_width)
        self._scale_y = _float_divide(height, self._std_height)

    def clone(self):
        shape = Shape.clone(self)
        shape._shape_path = Path(self._shape_path)
        return shape

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        if not Shape.equals(self, other):
            return False
        return (_float_equal(other._std_width, self._std_width) and _float_equal(other._std_height, self._std_height)
                and _float_equal(other._scale_x, self._scale_x) and _float_equal(other._scale_y, self._scale_y)
                and _objects_equal(self._shape_path, other._shape_path))

    def hashCode(self):
        return objects_hash(Shape.hashCode(self), self._std_width, self._std_height, self._shape_path, self._scale_x, self._scale_y)


def _float_divide(numerator, denominator):
    if denominator != 0.0:
        return float32(numerator / denominator)
    if numerator != numerator or numerator == 0.0:
        return math.nan
    return math.copysign(math.inf, numerator) * math.copysign(1.0, denominator)


@java_class('android.graphics.drawable.ShapeDrawable$ShaderFactory')
class ShaderFactory(JavaObject):
    def resize(self, width, height):
        raise _exc('java.lang.AbstractMethodError', 'resize')


@java_class('android.graphics.drawable.ShapeDrawable$ShapeState')
class ShapeState(ConstantState):
    def __init__(self, orig=None):
        self.mChangingConfigurations = 0
        self.mThemeAttrs = None
        self.mShape = None
        self.mTint = None
        self.mBlendMode = DEFAULT_BLEND_MODE
        self.mPadding = None
        self.mIntrinsicWidth = 0
        self.mIntrinsicHeight = 0
        self.mAlpha = 255
        self.mShaderFactory = None
        if orig is None:
            self.mPaint = Paint(Paint.ANTI_ALIAS_FLAG)
            return
        self.mChangingConfigurations = orig.mChangingConfigurations
        self.mPaint = Paint(orig.mPaint)
        self.mThemeAttrs = orig.mThemeAttrs
        if orig.mShape is not None:
            self.mShape = orig.mShape.clone()
        self.mTint = orig.mTint
        self.mBlendMode = orig.mBlendMode
        if orig.mPadding is not None:
            self.mPadding = Rect(orig.mPadding)
        self.mIntrinsicWidth = orig.mIntrinsicWidth
        self.mIntrinsicHeight = orig.mIntrinsicHeight
        self.mAlpha = orig.mAlpha
        self.mShaderFactory = orig.mShaderFactory

    def canApplyTheme(self):
        return self.mThemeAttrs is not None or (self.mTint is not None and self.mTint.canApplyTheme())

    def newDrawable(self, *arguments):
        return ShapeDrawable.from_state(ShapeState(self), arguments[0] if arguments else None)

    def getChangingConfigurations(self):
        return self.mChangingConfigurations | (self.mTint.getChangingConfigurations() if self.mTint is not None else 0)


@java_class('android.graphics.drawable.ShapeDrawable')
class ShapeDrawable(Drawable):
    ShaderFactory = ShaderFactory

    def __init__(self, shape=None):
        self._init_shape(ShapeState(), None)
        self._shape_state.mShape = shape

    def _init_shape(self, state, resources):
        Drawable.__init__(self)
        self._blend_mode_color_filter = None
        self._mutated = False
        self._shape_state = state
        self._update_local_state()

    @staticmethod
    def from_state(state, resources):
        drawable = ShapeDrawable.__new__(ShapeDrawable)
        drawable._init_shape(state, resources)
        return drawable

    def getShape(self):
        return self._shape_state.mShape

    def setShape(self, shape):
        self._shape_state.mShape = shape
        self._update_shape()

    def setShaderFactory(self, factory):
        self._shape_state.mShaderFactory = factory

    def getShaderFactory(self):
        return self._shape_state.mShaderFactory

    def getPaint(self):
        return self._shape_state.mPaint

    def setPadding(self, *arguments):
        state = self._shape_state
        if len(arguments) == 4:
            left, top, right, bottom = (int(value) for value in arguments)
            if (left | top | right | bottom) == 0:
                state.mPadding = None
            else:
                if state.mPadding is None:
                    state.mPadding = Rect()
                state.mPadding.set(left, top, right, bottom)
        else:
            padding = arguments[0]
            if padding is None:
                state.mPadding = None
            else:
                if state.mPadding is None:
                    state.mPadding = Rect()
                state.mPadding.set(padding)
        self.invalidateSelf()

    def setIntrinsicWidth(self, width):
        self._shape_state.mIntrinsicWidth = int(width)
        self.invalidateSelf()

    def setIntrinsicHeight(self, height):
        self._shape_state.mIntrinsicHeight = int(height)
        self.invalidateSelf()

    def getIntrinsicWidth(self):
        return self._shape_state.mIntrinsicWidth

    def getIntrinsicHeight(self):
        return self._shape_state.mIntrinsicHeight

    def getPadding(self, padding):
        if self._shape_state.mPadding is not None:
            padding.set(self._shape_state.mPadding)
            return True
        return Drawable.getPadding(self, padding)

    def onDraw(self, shape, canvas, paint):
        shape.draw(canvas, paint)

    def draw(self, canvas):
        bounds = self.getBounds()
        state = self._shape_state
        paint = state.mPaint
        previous_alpha = paint.getAlpha()
        paint.setAlpha(_modulate_alpha(previous_alpha, state.mAlpha))
        if paint.getAlpha() != 0 or paint.getXfermode() is not None or paint.hasShadowLayer():
            clear_color_filter = False
            if self._blend_mode_color_filter is not None and paint.getColorFilter() is None:
                paint.setColorFilter(self._blend_mode_color_filter)
                clear_color_filter = True
            if state.mShape is not None:
                count = canvas.save()
                canvas.translate(float(bounds.left), float(bounds.top))
                self.onDraw(state.mShape, canvas, paint)
                canvas.restoreToCount(count)
            else:
                canvas.drawRect(bounds, paint)
            if clear_color_filter:
                paint.setColorFilter(None)
        paint.setAlpha(previous_alpha)

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self._shape_state.getChangingConfigurations()

    def setAlpha(self, alpha):
        self._shape_state.mAlpha = int(alpha)
        self.invalidateSelf()

    def getAlpha(self):
        return self._shape_state.mAlpha

    def setTintList(self, tint):
        self._shape_state.mTint = tint
        self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, tint, self._shape_state.mBlendMode)
        self.invalidateSelf()

    def setTintBlendMode(self, blend_mode):
        self._shape_state.mBlendMode = blend_mode
        self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, self._shape_state.mTint, blend_mode)
        self.invalidateSelf()

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is not None:
            self._shape_state.mPaint.setColorFilter(arguments[0])
            self.invalidateSelf()

    def setXfermode(self, mode):
        self._shape_state.mPaint.setXfermode(mode)
        self.invalidateSelf()

    def getOpacity(self):
        if self._shape_state.mShape is None:
            paint = self._shape_state.mPaint
            if paint.getXfermode() is None:
                alpha = paint.getAlpha()
                if alpha == 0:
                    return PixelFormat.TRANSPARENT
                if alpha == 255:
                    return PixelFormat.OPAQUE
        return PixelFormat.TRANSLUCENT

    def setDither(self, dither):
        self._shape_state.mPaint.setDither(dither)
        self.invalidateSelf()

    def onBoundsChange(self, bounds):
        Drawable.onBoundsChange(self, bounds)
        self._update_shape()

    def onStateChange(self, state_set):
        state = self._shape_state
        if state.mTint is not None and state.mBlendMode is not None:
            self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, state.mTint, state.mBlendMode)
            return True
        return False

    def isStateful(self):
        state = self._shape_state
        return Drawable.isStateful(self) or (state.mTint is not None and state.mTint.isStateful())

    def hasFocusStateSpecified(self):
        return self._shape_state.mTint is not None and self._shape_state.mTint.hasFocusStateSpecified()

    def _update_shape(self):
        state = self._shape_state
        if state.mShape is not None:
            bounds = self.getBounds()
            width, height = bounds.width(), bounds.height()
            state.mShape.resize(width, height)
            if state.mShaderFactory is not None:
                state.mPaint.setShader(state.mShaderFactory.resize(width, height))
        self.invalidateSelf()

    def getOutline(self, outline):
        if self._shape_state.mShape is not None:
            self._shape_state.mShape.getOutline(outline)
            outline.setAlpha(self.getAlpha() / 255.0)

    def getConstantState(self):
        self._shape_state.mChangingConfigurations = self.getChangingConfigurations()
        return self._shape_state

    def mutate(self):
        if not self._mutated and Drawable.mutate(self) is self:
            self._shape_state = ShapeState(self._shape_state)
            self._update_local_state()
            self._mutated = True
        return self

    def clearMutated(self):
        Drawable.clearMutated(self)
        self._mutated = False

    def _update_local_state(self):
        self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, self._shape_state.mTint,
                                                                   self._shape_state.mBlendMode)


def _modulate_alpha(paint_alpha, alpha):
    scale = alpha + ((alpha & 0xffffffff) >> 7)
    return ((paint_alpha * scale) & 0xffffffff) >> 8


@java_class('android.graphics.drawable.PaintDrawable')
class PaintDrawable(ShapeDrawable):
    def __init__(self, *arguments):
        ShapeDrawable.__init__(self)
        if arguments:
            self.getPaint().setColor(arguments[0])

    def setCornerRadius(self, radius):
        radius = float32(radius)
        radii = None
        if radius > 0:
            radii = _float_array([radius] * 8)
        self.setCornerRadii(radii)

    def setCornerRadii(self, radii):
        if radii is None:
            if self.getShape() is not None:
                self.setShape(None)
        else:
            self.setShape(RoundRectShape(radii, None, None))
        self.invalidateSelf()
