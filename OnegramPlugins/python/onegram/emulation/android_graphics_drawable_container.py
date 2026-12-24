import math

from onegram import jcollections, jvm
from onegram.emulation.android_color_state import STATE_ENABLED, STATE_FOCUSED, STATE_HOVERED, STATE_PRESSED, STATE_WINDOW_FOCUSED, StateSet
from onegram.emulation.android_color_state import ColorStateList
from onegram.emulation.android_graphics_color import PorterDuffColorFilter, PorterDuffMode
from onegram.emulation.android_graphics_drawable import (DENSITY_DEFAULT, LAYOUT_DIRECTION_RTL, Callback, ConstantState, Drawable, filter_arguments,
                                                         lerp, resolve_density, scale_from_density)
from onegram.emulation.android_graphics_paint import Paint, Style
from onegram.emulation.android_graphics_rect import Insets, PixelFormat, Rect
from onegram.emulation.java_lang_core import float32
from onegram.jvm import JavaObject, java_class

INSET_UNDEFINED = -2147483648
NO_ID = -1
MASK_ID = 16908334
FRAME_DELAY = 1000 // 60


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _i32(value):
    return jcollections._int32(int(value))


def _uptime():
    from onegram.emulation.android_os import SystemClock
    return SystemClock.uptimeMillis()


def _gravity():
    from onegram.emulation.android_view import Gravity
    return Gravity


def _drawable_array(size):
    return jvm.array_type('android.graphics.drawable.Drawable')([None] * size)


def _int_array(values):
    return jvm.array_type('int')(list(values))


def _grow(values, old_size, new_size, factory):
    grown = factory(new_size)
    grown[0:old_size] = list(values[0:old_size])
    return grown


class _BlockInvalidateCallback(Callback):
    def __init__(self):
        self._callback = None

    def wrap(self, callback):
        self._callback = callback
        return self

    def unwrap(self):
        callback = self._callback
        self._callback = None
        return callback

    def invalidateDrawable(self, who):
        pass

    def scheduleDrawable(self, who, what, when):
        if self._callback is not None:
            self._callback.scheduleDrawable(who, what, when)

    def unscheduleDrawable(self, who, what):
        if self._callback is not None:
            self._callback.unscheduleDrawable(who, what)


@java_class('android.graphics.drawable.DrawableContainer$DrawableContainerState')
class DrawableContainerState(ConstantState):
    def __init__(self, orig, owner, resources):
        self.mOwner = owner
        self.mSourceRes = resources if resources is not None else (orig.mSourceRes if orig is not None else None)
        self.mDensity = resolve_density(resources, orig.mDensity if orig is not None else 0)
        self.mChangingConfigurations = 0
        self.mChildrenChangingConfigurations = 0
        self.mDrawableFutures = None
        self.mVariablePadding = False
        self.mCheckedPadding = False
        self.mConstantPadding = None
        self.mConstantSize = False
        self.mCheckedConstantSize = False
        self.mConstantWidth = 0
        self.mConstantHeight = 0
        self.mConstantMinimumWidth = 0
        self.mConstantMinimumHeight = 0
        self.mCheckedOpacity = False
        self.mOpacity = 0
        self.mCheckedStateful = False
        self.mStateful = False
        self.mCheckedConstantState = False
        self.mCanConstantState = False
        self.mDither = True
        self.mMutated = False
        self.mLayoutDirection = 0
        self.mEnterFadeDuration = 0
        self.mExitFadeDuration = 0
        self.mAutoMirrored = False
        self.mColorFilter = None
        self.mHasColorFilter = False
        self.mTintList = None
        self.mBlendMode = None
        self.mHasTintList = False
        self.mHasTintMode = False
        if orig is None:
            self.mDrawables = _drawable_array(10)
            self.mNumChildren = 0
            return
        self.mChangingConfigurations = orig.mChangingConfigurations
        self.mChildrenChangingConfigurations = orig.mChildrenChangingConfigurations
        self.mCheckedConstantState = True
        self.mCanConstantState = True
        self.mVariablePadding = orig.mVariablePadding
        self.mConstantSize = orig.mConstantSize
        self.mDither = orig.mDither
        self.mMutated = orig.mMutated
        self.mLayoutDirection = orig.mLayoutDirection
        self.mEnterFadeDuration = orig.mEnterFadeDuration
        self.mExitFadeDuration = orig.mExitFadeDuration
        self.mAutoMirrored = orig.mAutoMirrored
        self.mColorFilter = orig.mColorFilter
        self.mHasColorFilter = orig.mHasColorFilter
        self.mTintList = orig.mTintList
        self.mBlendMode = orig.mBlendMode
        self.mHasTintList = orig.mHasTintList
        self.mHasTintMode = orig.mHasTintMode
        if orig.mDensity == self.mDensity:
            if orig.mCheckedPadding:
                self.mConstantPadding = Rect(orig.mConstantPadding)
                self.mCheckedPadding = True
            if orig.mCheckedConstantSize:
                self.mConstantWidth = orig.mConstantWidth
                self.mConstantHeight = orig.mConstantHeight
                self.mConstantMinimumWidth = orig.mConstantMinimumWidth
                self.mConstantMinimumHeight = orig.mConstantMinimumHeight
                self.mCheckedConstantSize = True
        if orig.mCheckedOpacity:
            self.mOpacity = orig.mOpacity
            self.mCheckedOpacity = True
        if orig.mCheckedStateful:
            self.mStateful = orig.mStateful
            self.mCheckedStateful = True
        source = orig.mDrawables
        self.mDrawables = _drawable_array(len(source))
        self.mNumChildren = orig.mNumChildren
        self.mDrawableFutures = dict(orig.mDrawableFutures) if orig.mDrawableFutures is not None else {}
        for index in range(self.mNumChildren):
            if source[index] is not None:
                state = source[index].getConstantState()
                if state is not None:
                    self.mDrawableFutures[index] = state
                else:
                    self.mDrawables[index] = source[index]

    def getChangingConfigurations(self):
        return self.mChangingConfigurations | self.mChildrenChangingConfigurations

    def addChild(self, drawable):
        position = self.mNumChildren
        if position >= len(self.mDrawables):
            self.growArray(position, position + 10)
        drawable.mutate()
        drawable.setVisible(False, True)
        drawable.setCallback(self.mOwner)
        self.mDrawables[position] = drawable
        self.mNumChildren += 1
        self.mChildrenChangingConfigurations |= drawable.getChangingConfigurations()
        self.invalidateCache()
        self.mConstantPadding = None
        self.mCheckedPadding = False
        self.mCheckedConstantSize = False
        self.mCheckedConstantState = False
        return position

    def invalidateCache(self):
        self.mCheckedOpacity = False
        self.mCheckedStateful = False

    def getCapacity(self):
        return len(self.mDrawables)

    def _create_all_futures(self):
        if self.mDrawableFutures is not None:
            for index in sorted(self.mDrawableFutures):
                self.mDrawables[index] = self._prepare_drawable(self.mDrawableFutures[index].newDrawable(self.mSourceRes))
            self.mDrawableFutures = None

    def _prepare_drawable(self, child):
        child.setLayoutDirection(self.mLayoutDirection)
        child = child.mutate()
        child.setCallback(self.mOwner)
        return child

    def getChildCount(self):
        return self.mNumChildren

    def getChildren(self):
        self._create_all_futures()
        return self.mDrawables

    def getChild(self, index):
        result = self.mDrawables[index]
        if result is not None:
            return result
        if self.mDrawableFutures is not None and index in self.mDrawableFutures:
            prepared = self._prepare_drawable(self.mDrawableFutures.pop(index).newDrawable(self.mSourceRes))
            self.mDrawables[index] = prepared
            if not self.mDrawableFutures:
                self.mDrawableFutures = None
            return prepared
        return None

    def setLayoutDirection(self, layout_direction, current_index):
        changed = False
        for index in range(self.mNumChildren):
            drawable = self.mDrawables[index]
            if drawable is not None:
                child_changed = drawable.setLayoutDirection(layout_direction)
                if index == current_index:
                    changed = child_changed
        self.mLayoutDirection = layout_direction
        return changed

    def updateDensity(self, resources):
        if resources is not None:
            self.mSourceRes = resources
            target_density = resolve_density(resources, self.mDensity)
            source_density = self.mDensity
            self.mDensity = target_density
            if source_density != target_density:
                self.mCheckedConstantSize = False
                self.mCheckedPadding = False

    def applyTheme(self, theme):
        if theme is not None:
            self._create_all_futures()
            for index in range(self.mNumChildren):
                drawable = self.mDrawables[index]
                if drawable is not None and drawable.canApplyTheme():
                    drawable.applyTheme(theme)
                    self.mChildrenChangingConfigurations |= drawable.getChangingConfigurations()
            self.updateDensity(theme.getResources())

    def canApplyTheme(self):
        for index in range(self.mNumChildren):
            drawable = self.mDrawables[index]
            if drawable is not None:
                if drawable.canApplyTheme():
                    return True
            else:
                future = self.mDrawableFutures.get(index)
                if future is not None and future.canApplyTheme():
                    return True
        return False

    def mutate_children(self):
        for index in range(self.mNumChildren):
            if self.mDrawables[index] is not None:
                self.mDrawables[index].mutate()
        self.mMutated = True

    def clearMutated(self):
        for index in range(self.mNumChildren):
            if self.mDrawables[index] is not None:
                self.mDrawables[index].clearMutated()
        self.mMutated = False

    def setVariablePadding(self, variable):
        self.mVariablePadding = bool(variable)

    def getConstantPadding(self):
        if self.mVariablePadding:
            return None
        if self.mConstantPadding is not None or self.mCheckedPadding:
            return self.mConstantPadding
        self._create_all_futures()
        result = None
        temp = Rect()
        for index in range(self.mNumChildren):
            if self.mDrawables[index].getPadding(temp):
                if result is None:
                    result = Rect(0, 0, 0, 0)
                if temp.left > result.left:
                    result.left = temp.left
                if temp.top > result.top:
                    result.top = temp.top
                if temp.right > result.right:
                    result.right = temp.right
                if temp.bottom > result.bottom:
                    result.bottom = temp.bottom
        self.mCheckedPadding = True
        self.mConstantPadding = result
        return result

    def setConstantSize(self, constant):
        self.mConstantSize = bool(constant)

    def isConstantSize(self):
        return self.mConstantSize

    def getConstantWidth(self):
        if not self.mCheckedConstantSize:
            self.computeConstantSize()
        return self.mConstantWidth

    def getConstantHeight(self):
        if not self.mCheckedConstantSize:
            self.computeConstantSize()
        return self.mConstantHeight

    def getConstantMinimumWidth(self):
        if not self.mCheckedConstantSize:
            self.computeConstantSize()
        return self.mConstantMinimumWidth

    def getConstantMinimumHeight(self):
        if not self.mCheckedConstantSize:
            self.computeConstantSize()
        return self.mConstantMinimumHeight

    def computeConstantSize(self):
        self.mCheckedConstantSize = True
        self._create_all_futures()
        self.mConstantWidth = self.mConstantHeight = -1
        self.mConstantMinimumWidth = self.mConstantMinimumHeight = 0
        for index in range(self.mNumChildren):
            drawable = self.mDrawables[index]
            self.mConstantWidth = max(self.mConstantWidth, drawable.getIntrinsicWidth())
            self.mConstantHeight = max(self.mConstantHeight, drawable.getIntrinsicHeight())
            self.mConstantMinimumWidth = max(self.mConstantMinimumWidth, drawable.getMinimumWidth())
            self.mConstantMinimumHeight = max(self.mConstantMinimumHeight, drawable.getMinimumHeight())

    def setEnterFadeDuration(self, duration):
        self.mEnterFadeDuration = int(duration)

    def getEnterFadeDuration(self):
        return self.mEnterFadeDuration

    def setExitFadeDuration(self, duration):
        self.mExitFadeDuration = int(duration)

    def getExitFadeDuration(self):
        return self.mExitFadeDuration

    def getOpacity(self):
        if self.mCheckedOpacity:
            return self.mOpacity
        self._create_all_futures()
        count = self.mNumChildren
        opacity = self.mDrawables[0].getOpacity() if count > 0 else PixelFormat.TRANSPARENT
        for index in range(1, count):
            opacity = Drawable.resolveOpacity(opacity, self.mDrawables[index].getOpacity())
        self.mOpacity = opacity
        self.mCheckedOpacity = True
        return opacity

    def isStateful(self):
        if self.mCheckedStateful:
            return self.mStateful
        self._create_all_futures()
        stateful = False
        for index in range(self.mNumChildren):
            if self.mDrawables[index].isStateful():
                stateful = True
                break
        self.mStateful = stateful
        self.mCheckedStateful = True
        return stateful

    def growArray(self, old_size, new_size):
        self.mDrawables = _grow(self.mDrawables, old_size, new_size, _drawable_array)

    def canConstantState(self):
        if self.mCheckedConstantState:
            return self.mCanConstantState
        self._create_all_futures()
        self.mCheckedConstantState = True
        for index in range(self.mNumChildren):
            if self.mDrawables[index].getConstantState() is None:
                self.mCanConstantState = False
                return False
        self.mCanConstantState = True
        return True


@java_class('android.graphics.drawable.DrawableContainer')
class DrawableContainer(Drawable):
    DrawableContainerState = DrawableContainerState

    def __init__(self):
        Drawable.__init__(self)
        self._init_container()

    def _init_container(self):
        self._container_state = None
        self._hotspot_bounds = None
        self._curr_drawable = None
        self._last_drawable = None
        self._alpha = 0xFF
        self._has_alpha = False
        self._cur_index = -1
        self._last_index = -1
        self._container_mutated = False
        self._animation_runnable = None
        self._enter_animation_end = 0
        self._exit_animation_end = 0
        self._block_invalidate_callback = None

    def draw(self, canvas):
        if self._curr_drawable is not None:
            self._curr_drawable.draw(canvas)
        if self._last_drawable is not None:
            self._last_drawable.draw(canvas)

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self._container_state.getChangingConfigurations()

    def _needs_mirroring(self):
        return self.isAutoMirrored() and self.getLayoutDirection() == LAYOUT_DIRECTION_RTL

    def getPadding(self, padding):
        constant = self._container_state.getConstantPadding()
        if constant is not None:
            padding.set(constant)
            result = (constant.left | constant.top | constant.bottom | constant.right) != 0
        elif self._curr_drawable is not None:
            result = self._curr_drawable.getPadding(padding)
        else:
            result = Drawable.getPadding(self, padding)
        if self._needs_mirroring():
            padding.left, padding.right = padding.right, padding.left
        return result

    def getOpticalInsets(self):
        if self._curr_drawable is not None:
            return self._curr_drawable.getOpticalInsets()
        return Insets.NONE

    def getOutline(self, outline):
        if self._curr_drawable is not None:
            self._curr_drawable.getOutline(outline)

    def setAlpha(self, alpha):
        if not self._has_alpha or self._alpha != alpha:
            self._has_alpha = True
            self._alpha = int(alpha)
            if self._curr_drawable is not None:
                if self._enter_animation_end == 0:
                    self._curr_drawable.setAlpha(alpha)
                else:
                    self.animate(False)

    def getAlpha(self):
        return self._alpha

    def setDither(self, dither):
        if self._container_state.mDither != dither:
            self._container_state.mDither = bool(dither)
            if self._curr_drawable is not None:
                self._curr_drawable.setDither(self._container_state.mDither)

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is None:
            return
        color_filter = arguments[0]
        state = self._container_state
        state.mHasColorFilter = True
        if state.mColorFilter is not color_filter:
            state.mColorFilter = color_filter
            if self._curr_drawable is not None:
                self._curr_drawable.setColorFilter(color_filter)

    def setTintList(self, tint):
        state = self._container_state
        state.mHasTintList = True
        if state.mTintList is not tint:
            state.mTintList = tint
            if self._curr_drawable is not None:
                self._curr_drawable.setTintList(tint)

    def setTintBlendMode(self, blend_mode):
        state = self._container_state
        state.mHasTintMode = True
        if state.mBlendMode is not blend_mode:
            state.mBlendMode = blend_mode
            if self._curr_drawable is not None:
                self._curr_drawable.setTintBlendMode(blend_mode)

    def setEnterFadeDuration(self, milliseconds):
        self._container_state.mEnterFadeDuration = int(milliseconds)

    def setExitFadeDuration(self, milliseconds):
        self._container_state.mExitFadeDuration = int(milliseconds)

    def onBoundsChange(self, bounds):
        if self._last_drawable is not None:
            self._last_drawable.setBounds(bounds)
        if self._curr_drawable is not None:
            self._curr_drawable.setBounds(bounds)

    def isStateful(self):
        return self._container_state.isStateful()

    def hasFocusStateSpecified(self):
        if self._curr_drawable is not None:
            return self._curr_drawable.hasFocusStateSpecified()
        if self._last_drawable is not None:
            return self._last_drawable.hasFocusStateSpecified()
        return False

    def setAutoMirrored(self, mirrored):
        if self._container_state.mAutoMirrored != mirrored:
            self._container_state.mAutoMirrored = bool(mirrored)
            if self._curr_drawable is not None:
                self._curr_drawable.setAutoMirrored(self._container_state.mAutoMirrored)

    def isAutoMirrored(self):
        return self._container_state.mAutoMirrored

    def jumpToCurrentState(self):
        changed = False
        if self._last_drawable is not None:
            self._last_drawable.jumpToCurrentState()
            self._last_drawable = None
            self._last_index = -1
            changed = True
        if self._curr_drawable is not None:
            self._curr_drawable.jumpToCurrentState()
            if self._has_alpha:
                self._curr_drawable.setAlpha(self._alpha)
        if self._exit_animation_end != 0:
            self._exit_animation_end = 0
            changed = True
        if self._enter_animation_end != 0:
            self._enter_animation_end = 0
            changed = True
        if changed:
            self.invalidateSelf()

    def setHotspot(self, x, y):
        if self._curr_drawable is not None:
            self._curr_drawable.setHotspot(x, y)

    def setHotspotBounds(self, left, top, right, bottom):
        if self._hotspot_bounds is None:
            self._hotspot_bounds = Rect(left, top, right, bottom)
        else:
            self._hotspot_bounds.set(left, top, right, bottom)
        if self._curr_drawable is not None:
            self._curr_drawable.setHotspotBounds(left, top, right, bottom)

    def getHotspotBounds(self, out_rect):
        if self._hotspot_bounds is not None:
            out_rect.set(self._hotspot_bounds)
        else:
            Drawable.getHotspotBounds(self, out_rect)

    def onStateChange(self, state):
        if self._last_drawable is not None:
            return self._last_drawable.setState(state)
        if self._curr_drawable is not None:
            return self._curr_drawable.setState(state)
        return False

    def onLevelChange(self, level):
        if self._last_drawable is not None:
            return self._last_drawable.setLevel(level)
        if self._curr_drawable is not None:
            return self._curr_drawable.setLevel(level)
        return False

    def onLayoutDirectionChanged(self, layout_direction):
        return self._container_state.setLayoutDirection(layout_direction, self.getCurrentIndex())

    def getIntrinsicWidth(self):
        if self._container_state.isConstantSize():
            return self._container_state.getConstantWidth()
        return self._curr_drawable.getIntrinsicWidth() if self._curr_drawable is not None else -1

    def getIntrinsicHeight(self):
        if self._container_state.isConstantSize():
            return self._container_state.getConstantHeight()
        return self._curr_drawable.getIntrinsicHeight() if self._curr_drawable is not None else -1

    def getMinimumWidth(self):
        if self._container_state.isConstantSize():
            return self._container_state.getConstantMinimumWidth()
        return self._curr_drawable.getMinimumWidth() if self._curr_drawable is not None else 0

    def getMinimumHeight(self):
        if self._container_state.isConstantSize():
            return self._container_state.getConstantMinimumHeight()
        return self._curr_drawable.getMinimumHeight() if self._curr_drawable is not None else 0

    def invalidateDrawable(self, who):
        if self._container_state is not None:
            self._container_state.invalidateCache()
        if who is self._curr_drawable and self.getCallback() is not None:
            self.getCallback().invalidateDrawable(self)

    def scheduleDrawable(self, who, what, when):
        if who is self._curr_drawable and self.getCallback() is not None:
            self.getCallback().scheduleDrawable(self, what, when)

    def unscheduleDrawable(self, who, what):
        if who is self._curr_drawable and self.getCallback() is not None:
            self.getCallback().unscheduleDrawable(self, what)

    def setVisible(self, visible, restart):
        changed = Drawable.setVisible(self, visible, restart)
        if self._last_drawable is not None:
            self._last_drawable.setVisible(visible, restart)
        if self._curr_drawable is not None:
            self._curr_drawable.setVisible(visible, restart)
        return changed

    def getOpacity(self):
        if self._curr_drawable is None or not self._curr_drawable.isVisible():
            return PixelFormat.TRANSPARENT
        return self._container_state.getOpacity()

    def setCurrentIndex(self, index):
        self.selectDrawable(index)

    def getCurrentIndex(self):
        return self._cur_index

    def selectDrawable(self, index):
        if index == self._cur_index:
            return False
        now = _uptime()
        state = self._container_state
        if state.mExitFadeDuration > 0:
            if self._last_drawable is not None:
                self._last_drawable.setVisible(False, False)
            if self._curr_drawable is not None:
                self._last_drawable = self._curr_drawable
                self._last_index = self._cur_index
                self._exit_animation_end = now + state.mExitFadeDuration
            else:
                self._last_drawable = None
                self._last_index = -1
                self._exit_animation_end = 0
        elif self._curr_drawable is not None:
            self._curr_drawable.setVisible(False, False)
        if 0 <= index < state.mNumChildren:
            drawable = state.getChild(index)
            self._curr_drawable = drawable
            self._cur_index = index
            if drawable is not None:
                if state.mEnterFadeDuration > 0:
                    self._enter_animation_end = now + state.mEnterFadeDuration
                self._initialize_drawable_for_display(drawable)
        else:
            self._curr_drawable = None
            self._cur_index = -1
        if self._enter_animation_end != 0 or self._exit_animation_end != 0:
            if self._animation_runnable is None:
                def run():
                    self.animate(True)
                    self.invalidateSelf()
                self._animation_runnable = run
            else:
                self.unscheduleSelf(self._animation_runnable)
            self.animate(True)
        self.invalidateSelf()
        return True

    def _initialize_drawable_for_display(self, drawable):
        if self._block_invalidate_callback is None:
            self._block_invalidate_callback = _BlockInvalidateCallback()
        drawable.setCallback(self._block_invalidate_callback.wrap(drawable.getCallback()))
        state = self._container_state
        try:
            if state.mEnterFadeDuration <= 0 and self._has_alpha:
                drawable.setAlpha(self._alpha)
            if state.mHasColorFilter:
                drawable.setColorFilter(state.mColorFilter)
            else:
                if state.mHasTintList:
                    drawable.setTintList(state.mTintList)
                if state.mHasTintMode:
                    drawable.setTintBlendMode(state.mBlendMode)
            drawable.setVisible(self.isVisible(), True)
            drawable.setDither(state.mDither)
            drawable.setState(self.getState())
            drawable.setLevel(self.getLevel())
            drawable.setBounds(self.getBounds())
            drawable.setLayoutDirection(self.getLayoutDirection())
            drawable.setAutoMirrored(state.mAutoMirrored)
            hotspot = self._hotspot_bounds
            if hotspot is not None:
                drawable.setHotspotBounds(hotspot.left, hotspot.top, hotspot.right, hotspot.bottom)
        finally:
            drawable.setCallback(self._block_invalidate_callback.unwrap())

    def animate(self, schedule):
        self._has_alpha = True
        now = _uptime()
        animating = False
        state = self._container_state
        if self._curr_drawable is not None:
            if self._enter_animation_end != 0:
                if self._enter_animation_end <= now:
                    self._curr_drawable.setAlpha(self._alpha)
                    self._enter_animation_end = 0
                else:
                    animation_alpha = _i32((self._enter_animation_end - now) * 255) // state.mEnterFadeDuration
                    self._curr_drawable.setAlpha(((255 - animation_alpha) * self._alpha) // 255)
                    animating = True
        else:
            self._enter_animation_end = 0
        if self._last_drawable is not None:
            if self._exit_animation_end != 0:
                if self._exit_animation_end <= now:
                    self._last_drawable.setVisible(False, False)
                    self._last_drawable = None
                    self._last_index = -1
                    self._exit_animation_end = 0
                else:
                    animation_alpha = _i32((self._exit_animation_end - now) * 255) // state.mExitFadeDuration
                    self._last_drawable.setAlpha((animation_alpha * self._alpha) // 255)
                    animating = True
        else:
            self._exit_animation_end = 0
        if schedule and animating:
            self.scheduleSelf(self._animation_runnable, now + FRAME_DELAY)

    def getCurrent(self):
        return self._curr_drawable

    def updateDensity(self, resources):
        self._container_state.updateDensity(resources)

    def applyTheme(self, theme):
        self._container_state.applyTheme(theme)

    def canApplyTheme(self):
        return self._container_state.canApplyTheme()

    def getConstantState(self):
        if self._container_state.canConstantState():
            self._container_state.mChangingConfigurations = self.getChangingConfigurations()
            return self._container_state
        return None

    def mutate(self):
        if not self._container_mutated and Drawable.mutate(self) is self:
            clone = self.cloneConstantState()
            clone.mutate_children()
            self.setConstantState(clone)
            self._container_mutated = True
        return self

    def cloneConstantState(self):
        return self._container_state

    def clearMutated(self):
        Drawable.clearMutated(self)
        self._container_state.clearMutated()
        self._container_mutated = False

    def setConstantState(self, state):
        self._container_state = state
        if self._cur_index >= 0:
            self._curr_drawable = state.getChild(self._cur_index)
            if self._curr_drawable is not None:
                self._initialize_drawable_for_display(self._curr_drawable)
        self._last_index = -1
        self._last_drawable = None


@java_class('android.graphics.drawable.StateListDrawable$StateListState')
class StateListState(DrawableContainerState):
    def __init__(self, orig, owner, resources):
        DrawableContainerState.__init__(self, orig, owner, resources)
        if orig is not None:
            self.mThemeAttrs = orig.mThemeAttrs
            self.mStateSets = orig.mStateSets
        else:
            self.mThemeAttrs = None
            self.mStateSets = [None] * self.getCapacity()

    def mutate_children(self):
        DrawableContainerState.mutate_children(self)
        self.mThemeAttrs = list(self.mThemeAttrs) if self.mThemeAttrs is not None else None
        self.mStateSets = [_int_array(states) if states is not None else None for states in self.mStateSets]

    def addStateSet(self, state_set, drawable):
        position = self.addChild(drawable)
        self.mStateSets[position] = state_set
        return position

    def indexOfStateSet(self, state_set):
        for index in range(self.getChildCount()):
            if StateSet.stateSetMatches(self.mStateSets[index], state_set):
                return index
        return -1

    def hasFocusStateSpecified(self):
        return StateSet.containsAttribute(self.mStateSets, STATE_FOCUSED)

    def newDrawable(self, *arguments):
        return StateListDrawable.from_state(self, arguments[0] if arguments else None)

    def canApplyTheme(self):
        return self.mThemeAttrs is not None or DrawableContainerState.canApplyTheme(self)

    def growArray(self, old_size, new_size):
        DrawableContainerState.growArray(self, old_size, new_size)
        self.mStateSets = list(self.mStateSets[:old_size]) + [None] * (new_size - old_size)


@java_class('android.graphics.drawable.StateListDrawable')
class StateListDrawable(DrawableContainer):
    TAG = 'StateListDrawable'

    def __init__(self):
        self._init_state_list(None, None)

    def _init_state_list(self, state, resources):
        Drawable.__init__(self)
        self._init_container()
        self._state_list_state = None
        self._state_list_mutated = False
        self.setConstantState(StateListState(state, self, resources))
        self.onStateChange(self.getState())

    @staticmethod
    def from_state(state, resources):
        drawable = StateListDrawable.__new__(StateListDrawable)
        drawable._init_state_list(state, resources)
        return drawable

    def addState(self, state_set, drawable):
        if drawable is not None:
            self._state_list_state.addStateSet(state_set, drawable)
            self.onStateChange(self.getState())

    def isStateful(self):
        return True

    def hasFocusStateSpecified(self):
        return self._state_list_state.hasFocusStateSpecified()

    def onStateChange(self, state_set):
        changed = DrawableContainer.onStateChange(self, state_set)
        index = self._state_list_state.indexOfStateSet(state_set)
        if index < 0:
            index = self._state_list_state.indexOfStateSet(StateSet.WILD_CARD)
        return self.selectDrawable(index) or changed

    def getStateListState(self):
        return self._state_list_state

    def getStateCount(self):
        return self._state_list_state.getChildCount()

    def getStateSet(self, index):
        return self._state_list_state.mStateSets[index]

    def getStateDrawable(self, index):
        return self._state_list_state.getChild(index)

    def findStateDrawableIndex(self, state_set):
        return self._state_list_state.indexOfStateSet(state_set)

    def mutate(self):
        if not self._state_list_mutated and DrawableContainer.mutate(self) is self:
            self._state_list_mutated = True
        return self

    def cloneConstantState(self):
        return StateListState(self._state_list_state, self, None)

    def clearMutated(self):
        DrawableContainer.clearMutated(self)
        self._state_list_mutated = False

    def setConstantState(self, state):
        DrawableContainer.setConstantState(self, state)
        if isinstance(state, StateListState):
            self._state_list_state = state


@java_class('android.graphics.drawable.LevelListDrawable$LevelListState')
class LevelListState(DrawableContainerState):
    def __init__(self, orig, owner, resources):
        DrawableContainerState.__init__(self, orig, owner, resources)
        if orig is not None:
            self.mLows = orig.mLows
            self.mHighs = orig.mHighs
        else:
            self.mLows = _int_array([0] * self.getCapacity())
            self.mHighs = _int_array([0] * self.getCapacity())

    def mutate_children(self):
        DrawableContainerState.mutate_children(self)
        self.mLows = _int_array(self.mLows)
        self.mHighs = _int_array(self.mHighs)

    def addLevel(self, low, high, drawable):
        position = self.addChild(drawable)
        self.mLows[position] = int(low)
        self.mHighs[position] = int(high)

    def indexOfLevel(self, level):
        for index in range(self.getChildCount()):
            if self.mLows[index] <= level <= self.mHighs[index]:
                return index
        return -1

    def newDrawable(self, *arguments):
        return LevelListDrawable.from_state(self, arguments[0] if arguments else None)

    def growArray(self, old_size, new_size):
        DrawableContainerState.growArray(self, old_size, new_size)
        self.mLows = _grow(self.mLows, old_size, new_size, lambda size: _int_array([0] * size))
        self.mHighs = _grow(self.mHighs, old_size, new_size, lambda size: _int_array([0] * size))


@java_class('android.graphics.drawable.LevelListDrawable')
class LevelListDrawable(DrawableContainer):
    def __init__(self):
        self._init_level_list(None, None)

    def _init_level_list(self, state, resources):
        Drawable.__init__(self)
        self._init_container()
        self._level_list_state = None
        self._level_list_mutated = False
        self.setConstantState(LevelListState(state, self, resources))
        self.onLevelChange(self.getLevel())

    @staticmethod
    def from_state(state, resources):
        drawable = LevelListDrawable.__new__(LevelListDrawable)
        drawable._init_level_list(state, resources)
        return drawable

    def addLevel(self, low, high, drawable):
        if drawable is not None:
            self._level_list_state.addLevel(low, high, drawable)
            self.onLevelChange(self.getLevel())

    def onLevelChange(self, level):
        if self.selectDrawable(self._level_list_state.indexOfLevel(level)):
            return True
        return DrawableContainer.onLevelChange(self, level)

    def mutate(self):
        if not self._level_list_mutated and DrawableContainer.mutate(self) is self:
            self._level_list_mutated = True
        return self

    def cloneConstantState(self):
        return LevelListState(self._level_list_state, self, None)

    def clearMutated(self):
        DrawableContainer.clearMutated(self)
        self._level_list_mutated = False

    def setConstantState(self, state):
        DrawableContainer.setConstantState(self, state)
        if isinstance(state, LevelListState):
            self._level_list_state = state


@java_class('android.graphics.drawable.AnimationDrawable$AnimationState')
class AnimationState(DrawableContainerState):
    def __init__(self, orig, owner, resources):
        DrawableContainerState.__init__(self, orig, owner, resources)
        if orig is not None:
            self.mDurations = orig.mDurations
            self.mOneShot = orig.mOneShot
        else:
            self.mDurations = _int_array([0] * self.getCapacity())
            self.mOneShot = False

    def mutate_children(self):
        DrawableContainerState.mutate_children(self)
        self.mDurations = _int_array(self.mDurations)

    def newDrawable(self, *arguments):
        return AnimationDrawable.from_state(self, arguments[0] if arguments else None)

    def addFrame(self, drawable, duration):
        position = self.addChild(drawable)
        self.mDurations[position] = int(duration)

    def growArray(self, old_size, new_size):
        DrawableContainerState.growArray(self, old_size, new_size)
        self.mDurations = _grow(self.mDurations, old_size, new_size, lambda size: _int_array([0] * size))

    def getTotalDuration(self):
        if self.mDurations is not None:
            total = 0
            for duration in self.mDurations:
                total = _i32(total + duration)
            return total
        return 0


@java_class('android.graphics.drawable.AnimationDrawable')
class AnimationDrawable(DrawableContainer):
    def __init__(self):
        self._init_animation(None, None)

    def _init_animation(self, state, resources):
        Drawable.__init__(self)
        self._init_container()
        self._animation_state = None
        self._cur_frame = 0
        self._running = False
        self._animating = False
        self._animation_mutated = False
        self.setConstantState(AnimationState(state, self, resources))
        if state is not None:
            self._set_frame(0, True, False)

    @staticmethod
    def from_state(state, resources):
        drawable = AnimationDrawable.__new__(AnimationDrawable)
        drawable._init_animation(state, resources)
        return drawable

    def setVisible(self, visible, restart):
        changed = DrawableContainer.setVisible(self, visible, restart)
        if visible:
            if restart or changed:
                start_from_zero = (restart or (not self._running and not self._animation_state.mOneShot)
                                   or self._cur_frame >= self._animation_state.getChildCount())
                self._set_frame(0 if start_from_zero else self._cur_frame, True, self._animating)
        else:
            self.unscheduleSelf(self)
        return changed

    def start(self):
        self._animating = True
        if not self.isRunning():
            self._set_frame(0, False, self._animation_state.getChildCount() > 1 or not self._animation_state.mOneShot)

    def stop(self):
        self._animating = False
        if self.isRunning():
            self._cur_frame = 0
            self.unscheduleSelf(self)

    def isRunning(self):
        return self._running

    def run(self):
        self._next_frame(False)

    def unscheduleSelf(self, what):
        self._running = False
        DrawableContainer.unscheduleSelf(self, what)

    def getNumberOfFrames(self):
        return self._animation_state.getChildCount()

    def getFrame(self, index):
        return self._animation_state.getChild(index)

    def getDuration(self, index):
        return self._animation_state.mDurations[index]

    def isOneShot(self):
        return self._animation_state.mOneShot

    def setOneShot(self, one_shot):
        self._animation_state.mOneShot = bool(one_shot)

    def addFrame(self, frame, duration):
        self._animation_state.addFrame(frame, duration)
        if not self._running:
            self._set_frame(0, True, False)

    def _next_frame(self, unschedule):
        next_frame = self._cur_frame + 1
        frame_count = self._animation_state.getChildCount()
        is_last_frame = self._animation_state.mOneShot and next_frame >= frame_count - 1
        if not self._animation_state.mOneShot and next_frame >= frame_count:
            next_frame = 0
        self._set_frame(next_frame, unschedule, not is_last_frame)

    def _set_frame(self, frame, unschedule, animate):
        if frame >= self._animation_state.getChildCount():
            return
        self._animating = animate
        self._cur_frame = frame
        self.selectDrawable(frame)
        if unschedule or animate:
            self.unscheduleSelf(self)
        if animate:
            self._cur_frame = frame
            self._running = True
            self.scheduleSelf(self, _uptime() + self._animation_state.mDurations[frame])

    def mutate(self):
        if not self._animation_mutated and DrawableContainer.mutate(self) is self:
            self._animation_mutated = True
        return self

    def cloneConstantState(self):
        return AnimationState(self._animation_state, self, None)

    def clearMutated(self):
        DrawableContainer.clearMutated(self)
        self._animation_mutated = False

    def setConstantState(self, state):
        DrawableContainer.setConstantState(self, state)
        if isinstance(state, AnimationState):
            self._animation_state = state

    def getTotalDuration(self):
        return self._animation_state.getTotalDuration()


@java_class('android.graphics.drawable.LayerDrawable$ChildDrawable')
class ChildDrawable(JavaObject):
    def __init__(self, *arguments):
        self.mDrawable = None
        self.mThemeAttrs = None
        self.mDensity = DENSITY_DEFAULT
        self.mInsetL = self.mInsetT = self.mInsetR = self.mInsetB = 0
        self.mInsetS = INSET_UNDEFINED
        self.mInsetE = INSET_UNDEFINED
        self.mWidth = -1
        self.mHeight = -1
        self.mGravity = 0
        self.mId = NO_ID
        if len(arguments) == 1:
            self.mDensity = arguments[0]
            return
        orig, owner, resources = arguments
        drawable = orig.mDrawable
        if drawable is not None:
            state = drawable.getConstantState()
            if state is None:
                clone = drawable
                if drawable.getCallback() is not None:
                    from onegram.emulation.android_util import Log
                    from onegram.emulation.java_lang import RuntimeException
                    Log.w('LayerDrawable', 'Invalid drawable added to LayerDrawable! Drawable already belongs to another owner but does not '
                          'expose a constant state.', RuntimeException())
            elif resources is not None:
                clone = state.newDrawable(resources)
            else:
                clone = state.newDrawable()
            clone.setLayoutDirection(drawable.getLayoutDirection())
            clone.setBounds(drawable.getBounds())
            clone.setLevel(drawable.getLevel())
            clone.setCallback(owner)
        else:
            clone = None
        self.mDrawable = clone
        self.mThemeAttrs = orig.mThemeAttrs
        self.mInsetL, self.mInsetT, self.mInsetR, self.mInsetB = orig.mInsetL, orig.mInsetT, orig.mInsetR, orig.mInsetB
        self.mInsetS, self.mInsetE = orig.mInsetS, orig.mInsetE
        self.mWidth, self.mHeight = orig.mWidth, orig.mHeight
        self.mGravity = orig.mGravity
        self.mId = orig.mId
        self.mDensity = resolve_density(resources, orig.mDensity)
        if orig.mDensity != self.mDensity:
            self._apply_density_scaling(orig.mDensity, self.mDensity)

    def canApplyTheme(self):
        return self.mThemeAttrs is not None or (self.mDrawable is not None and self.mDrawable.canApplyTheme())

    def setDensity(self, target_density):
        if self.mDensity != target_density:
            source_density = self.mDensity
            self.mDensity = target_density
            self._apply_density_scaling(source_density, target_density)

    def _apply_density_scaling(self, source, target):
        self.mInsetL = scale_from_density(self.mInsetL, source, target, False)
        self.mInsetT = scale_from_density(self.mInsetT, source, target, False)
        self.mInsetR = scale_from_density(self.mInsetR, source, target, False)
        self.mInsetB = scale_from_density(self.mInsetB, source, target, False)
        if self.mInsetS != INSET_UNDEFINED:
            self.mInsetS = scale_from_density(self.mInsetS, source, target, False)
        if self.mInsetE != INSET_UNDEFINED:
            self.mInsetE = scale_from_density(self.mInsetE, source, target, False)
        if self.mWidth > 0:
            self.mWidth = scale_from_density(self.mWidth, source, target, True)
        if self.mHeight > 0:
            self.mHeight = scale_from_density(self.mHeight, source, target, True)


@java_class('android.graphics.drawable.LayerDrawable$LayerState')
class LayerState(ConstantState):
    def __init__(self, orig, owner, resources):
        self.mDensity = resolve_density(resources, orig.mDensity if orig is not None else 0)
        self.mThemeAttrs = None
        self.mPaddingTop = self.mPaddingBottom = self.mPaddingLeft = self.mPaddingRight = -1
        self.mPaddingStart = self.mPaddingEnd = -1
        self.mOpacityOverride = PixelFormat.UNKNOWN
        self.mChangingConfigurations = 0
        self.mChildrenChangingConfigurations = 0
        self.mCheckedOpacity = False
        self.mOpacity = 0
        self.mCheckedStateful = False
        self.mIsStateful = False
        self.mAutoMirrored = False
        self.mPaddingMode = LayerDrawable.PADDING_MODE_NEST
        if orig is None:
            self.mNumChildren = 0
            self.mChildren = None
            return
        self.mNumChildren = orig.mNumChildren
        self.mChildren = [ChildDrawable(orig.mChildren[index], owner, resources) for index in range(orig.mNumChildren)]
        self.mChangingConfigurations = orig.mChangingConfigurations
        self.mChildrenChangingConfigurations = orig.mChildrenChangingConfigurations
        self.mCheckedOpacity = orig.mCheckedOpacity
        self.mOpacity = orig.mOpacity
        self.mCheckedStateful = orig.mCheckedStateful
        self.mIsStateful = orig.mIsStateful
        self.mAutoMirrored = orig.mAutoMirrored
        self.mPaddingMode = orig.mPaddingMode
        self.mThemeAttrs = orig.mThemeAttrs
        self.mPaddingTop, self.mPaddingBottom = orig.mPaddingTop, orig.mPaddingBottom
        self.mPaddingLeft, self.mPaddingRight = orig.mPaddingLeft, orig.mPaddingRight
        self.mPaddingStart, self.mPaddingEnd = orig.mPaddingStart, orig.mPaddingEnd
        self.mOpacityOverride = orig.mOpacityOverride
        if orig.mDensity != self.mDensity:
            self._apply_layer_density_scaling(orig.mDensity, self.mDensity)

    def setDensity(self, target_density):
        if self.mDensity != target_density:
            source_density = self.mDensity
            self.mDensity = target_density
            self.onDensityChanged(source_density, target_density)

    def onDensityChanged(self, source_density, target_density):
        self._apply_layer_density_scaling(source_density, target_density)

    def _apply_layer_density_scaling(self, source, target):
        if self.mPaddingLeft > 0:
            self.mPaddingLeft = scale_from_density(self.mPaddingLeft, source, target, False)
        if self.mPaddingTop > 0:
            self.mPaddingTop = scale_from_density(self.mPaddingTop, source, target, False)
        if self.mPaddingRight > 0:
            self.mPaddingRight = scale_from_density(self.mPaddingRight, source, target, False)
        if self.mPaddingBottom > 0:
            self.mPaddingBottom = scale_from_density(self.mPaddingBottom, source, target, False)
        if self.mPaddingStart > 0:
            self.mPaddingStart = scale_from_density(self.mPaddingStart, source, target, False)
        if self.mPaddingEnd > 0:
            self.mPaddingEnd = scale_from_density(self.mPaddingEnd, source, target, False)

    def canApplyTheme(self):
        if self.mThemeAttrs is not None or ConstantState.canApplyTheme(self):
            return True
        return any(self.mChildren[index].canApplyTheme() for index in range(self.mNumChildren))

    def newDrawable(self, *arguments):
        return LayerDrawable.from_state(self, arguments[0] if arguments else None)

    def getChangingConfigurations(self):
        return self.mChangingConfigurations | self.mChildrenChangingConfigurations

    def getOpacity(self):
        if self.mCheckedOpacity:
            return self.mOpacity
        children = self.mChildren
        first_index = -1
        for index in range(self.mNumChildren):
            if children[index].mDrawable is not None:
                first_index = index
                break
        opacity = children[first_index].mDrawable.getOpacity() if first_index >= 0 else PixelFormat.TRANSPARENT
        for index in range(first_index + 1, self.mNumChildren):
            drawable = children[index].mDrawable
            if drawable is not None:
                opacity = Drawable.resolveOpacity(opacity, drawable.getOpacity())
        self.mOpacity = opacity
        self.mCheckedOpacity = True
        return opacity

    def isStateful(self):
        if self.mCheckedStateful:
            return self.mIsStateful
        stateful = False
        for index in range(self.mNumChildren):
            drawable = self.mChildren[index].mDrawable
            if drawable is not None and drawable.isStateful():
                stateful = True
                break
        self.mIsStateful = stateful
        self.mCheckedStateful = True
        return stateful

    def hasFocusStateSpecified(self):
        for index in range(self.mNumChildren):
            drawable = self.mChildren[index].mDrawable
            if drawable is not None and drawable.hasFocusStateSpecified():
                return True
        return False

    def canConstantState(self):
        for index in range(self.mNumChildren):
            drawable = self.mChildren[index].mDrawable
            if drawable is not None and drawable.getConstantState() is None:
                return False
        return True

    def invalidateCache(self):
        self.mCheckedOpacity = False
        self.mCheckedStateful = False


@java_class('android.graphics.drawable.LayerDrawable')
class LayerDrawable(Drawable):
    LOG_TAG = 'LayerDrawable'
    PADDING_MODE_NEST = 0
    PADDING_MODE_STACK = 1
    INSET_UNDEFINED = INSET_UNDEFINED

    def __init__(self, layers):
        self._init_layers(layers, None)

    def _init_layers(self, layers, state):
        self._init_layer(state, None)
        if layers is None:
            raise _exc('java.lang.IllegalArgumentException', 'layers must be non-null')
        children = []
        for child in layers:
            entry = ChildDrawable(self.mLayerState.mDensity)
            entry.mDrawable = child
            if child is not None:
                child.setCallback(self)
                self.mLayerState.mChildrenChangingConfigurations |= child.getChangingConfigurations()
            children.append(entry)
        self.mLayerState.mNumChildren = len(children)
        self.mLayerState.mChildren = children
        self.ensurePadding()
        self.refreshPadding()

    def _init_layer(self, state, resources):
        Drawable.__init__(self)
        self._padding_l = None
        self._padding_t = None
        self._padding_r = None
        self._padding_b = None
        self._tmp_rect = Rect()
        self._tmp_out_rect = Rect()
        self._tmp_container = Rect()
        self._layer_hotspot_bounds = None
        self._layer_mutated = False
        self._suspend_child_invalidation = False
        self._child_requested_invalidation = False
        self.mLayerState = self.createConstantState(state, resources)
        if self.mLayerState.mNumChildren > 0:
            self.ensurePadding()
            self.refreshPadding()

    @staticmethod
    def from_state(state, resources):
        drawable = LayerDrawable.__new__(LayerDrawable)
        drawable._init_layer(state, resources)
        return drawable

    def createConstantState(self, state, resources):
        return LayerState(state, self, resources)

    def canApplyTheme(self):
        return self.mLayerState.canApplyTheme() or Drawable.canApplyTheme(self)

    def isProjected(self):
        if Drawable.isProjected(self):
            return True
        for index in range(self.mLayerState.mNumChildren):
            drawable = self.mLayerState.mChildren[index].mDrawable
            if drawable is not None and drawable.isProjected():
                return True
        return False

    def _add_child_layer(self, layer):
        state = self.mLayerState
        capacity = len(state.mChildren) if state.mChildren is not None else 0
        index = state.mNumChildren
        if index >= capacity:
            grown = [None] * (capacity + 10)
            if index > 0:
                grown[0:index] = state.mChildren[0:index]
            state.mChildren = grown
        state.mChildren[index] = layer
        state.mNumChildren += 1
        state.invalidateCache()
        return index

    def addLayer(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], ChildDrawable):
            return self._add_child_layer(arguments[0])
        if len(arguments) == 7:
            drawable, theme_attrs, layer_id, left, top, right, bottom = arguments
            child = self._create_layer(drawable)
            child.mId = int(layer_id)
            child.mThemeAttrs = theme_attrs
            child.mDrawable.setAutoMirrored(self.isAutoMirrored())
            child.mInsetL, child.mInsetT, child.mInsetR, child.mInsetB = int(left), int(top), int(right), int(bottom)
            self._add_child_layer(child)
            self.mLayerState.mChildrenChangingConfigurations |= drawable.getChangingConfigurations()
            drawable.setCallback(self)
            return child
        layer = self._create_layer(arguments[0])
        index = self._add_child_layer(layer)
        self.ensurePadding()
        self._refresh_child_padding(index, layer)
        return index

    def _create_layer(self, drawable):
        layer = ChildDrawable(self.mLayerState.mDensity)
        layer.mDrawable = drawable
        return layer

    def findDrawableByLayerId(self, layer_id):
        layers = self.mLayerState.mChildren
        for index in range(self.mLayerState.mNumChildren - 1, -1, -1):
            if layers[index].mId == layer_id:
                return layers[index].mDrawable
        return None

    def setId(self, index, layer_id):
        self.mLayerState.mChildren[index].mId = int(layer_id)

    def getId(self, index):
        if index >= self.mLayerState.mNumChildren:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return self.mLayerState.mChildren[index].mId

    def getNumberOfLayers(self):
        return self.mLayerState.mNumChildren

    def setDrawableByLayerId(self, layer_id, drawable):
        index = self.findIndexByLayerId(layer_id)
        if index < 0:
            return False
        self.setDrawable(index, drawable)
        return True

    def findIndexByLayerId(self, layer_id):
        for index in range(self.mLayerState.mNumChildren):
            if self.mLayerState.mChildren[index].mId == layer_id:
                return index
        return -1

    def setDrawable(self, index, drawable):
        if index >= self.mLayerState.mNumChildren:
            raise _exc('java.lang.IndexOutOfBoundsException')
        child = self.mLayerState.mChildren[index]
        if child.mDrawable is not None:
            if drawable is not None:
                drawable.setBounds(child.mDrawable.getBounds())
            child.mDrawable.setCallback(None)
        if drawable is not None:
            drawable.setCallback(self)
        child.mDrawable = drawable
        self.mLayerState.invalidateCache()
        self._refresh_child_padding(index, child)

    def getDrawable(self, index):
        if index >= self.mLayerState.mNumChildren:
            raise _exc('java.lang.IndexOutOfBoundsException')
        return self.mLayerState.mChildren[index].mDrawable

    def _child(self, index):
        children = self.mLayerState.mChildren
        if children is None or not 0 <= index < len(children):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; index=%d' % (0 if children is None else len(children), index))
        return children[index]

    def setLayerSize(self, index, width, height):
        child = self._child(index)
        child.mWidth = int(width)
        child.mHeight = int(height)

    def setLayerWidth(self, index, width):
        self._child(index).mWidth = int(width)

    def getLayerWidth(self, index):
        return self._child(index).mWidth

    def setLayerHeight(self, index, height):
        self._child(index).mHeight = int(height)

    def getLayerHeight(self, index):
        return self._child(index).mHeight

    def setLayerGravity(self, index, gravity):
        self._child(index).mGravity = int(gravity)

    def getLayerGravity(self, index):
        return self._child(index).mGravity

    def setLayerInset(self, index, left, top, right, bottom):
        self._set_layer_inset(index, left, top, right, bottom, INSET_UNDEFINED, INSET_UNDEFINED)

    def setLayerInsetRelative(self, index, start, top, end, bottom):
        self._set_layer_inset(index, 0, top, 0, bottom, start, end)

    def setLayerInsetLeft(self, index, left):
        self._child(index).mInsetL = int(left)

    def getLayerInsetLeft(self, index):
        return self._child(index).mInsetL

    def setLayerInsetRight(self, index, right):
        self._child(index).mInsetR = int(right)

    def getLayerInsetRight(self, index):
        return self._child(index).mInsetR

    def setLayerInsetTop(self, index, top):
        self._child(index).mInsetT = int(top)

    def getLayerInsetTop(self, index):
        return self._child(index).mInsetT

    def setLayerInsetBottom(self, index, bottom):
        self._child(index).mInsetB = int(bottom)

    def getLayerInsetBottom(self, index):
        return self._child(index).mInsetB

    def setLayerInsetStart(self, index, start):
        self._child(index).mInsetS = int(start)

    def getLayerInsetStart(self, index):
        return self._child(index).mInsetS

    def setLayerInsetEnd(self, index, end):
        self._child(index).mInsetE = int(end)

    def getLayerInsetEnd(self, index):
        return self._child(index).mInsetE

    def _set_layer_inset(self, index, left, top, right, bottom, start, end):
        child = self._child(index)
        child.mInsetL, child.mInsetT, child.mInsetR, child.mInsetB = int(left), int(top), int(right), int(bottom)
        child.mInsetS, child.mInsetE = int(start), int(end)

    def setPaddingMode(self, mode):
        if self.mLayerState.mPaddingMode != mode:
            self.mLayerState.mPaddingMode = int(mode)

    def getPaddingMode(self):
        return self.mLayerState.mPaddingMode

    def _suspend_child_invalidation_now(self):
        self._suspend_child_invalidation = True

    def _resume_child_invalidation(self):
        self._suspend_child_invalidation = False
        if self._child_requested_invalidation:
            self._child_requested_invalidation = False
            self.invalidateSelf()

    def invalidateDrawable(self, who):
        if self._suspend_child_invalidation:
            self._child_requested_invalidation = True
        else:
            self.mLayerState.invalidateCache()
            self.invalidateSelf()

    def scheduleDrawable(self, who, what, when):
        self.scheduleSelf(what, when)

    def unscheduleDrawable(self, who, what):
        self.unscheduleSelf(what)

    def draw(self, canvas):
        for index in range(self.mLayerState.mNumChildren):
            drawable = self.mLayerState.mChildren[index].mDrawable
            if drawable is not None:
                drawable.draw(canvas)

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self.mLayerState.getChangingConfigurations()

    def getPadding(self, padding):
        state = self.mLayerState
        if state.mPaddingMode == LayerDrawable.PADDING_MODE_NEST:
            self._compute_nested_padding(padding)
        else:
            self._compute_stacked_padding(padding)
        padding_top, padding_bottom = state.mPaddingTop, state.mPaddingBottom
        rtl = self.getLayoutDirection() == LAYOUT_DIRECTION_RTL
        padding_rtl_left = state.mPaddingEnd if rtl else state.mPaddingStart
        padding_rtl_right = state.mPaddingStart if rtl else state.mPaddingEnd
        padding_left = padding_rtl_left if padding_rtl_left >= 0 else state.mPaddingLeft
        padding_right = padding_rtl_right if padding_rtl_right >= 0 else state.mPaddingRight
        if padding_left >= 0:
            padding.left = padding_left
        if padding_top >= 0:
            padding.top = padding_top
        if padding_right >= 0:
            padding.right = padding_right
        if padding_bottom >= 0:
            padding.bottom = padding_bottom
        return padding.left != 0 or padding.top != 0 or padding.right != 0 or padding.bottom != 0

    def setPadding(self, left, top, right, bottom):
        state = self.mLayerState
        state.mPaddingLeft, state.mPaddingTop, state.mPaddingRight, state.mPaddingBottom = int(left), int(top), int(right), int(bottom)
        state.mPaddingStart = state.mPaddingEnd = -1

    def setPaddingRelative(self, start, top, end, bottom):
        state = self.mLayerState
        state.mPaddingStart, state.mPaddingTop, state.mPaddingEnd, state.mPaddingBottom = int(start), int(top), int(end), int(bottom)
        state.mPaddingLeft = state.mPaddingRight = -1

    def getLeftPadding(self):
        return self.mLayerState.mPaddingLeft

    def getRightPadding(self):
        return self.mLayerState.mPaddingRight

    def getStartPadding(self):
        return self.mLayerState.mPaddingStart

    def getEndPadding(self):
        return self.mLayerState.mPaddingEnd

    def getTopPadding(self):
        return self.mLayerState.mPaddingTop

    def getBottomPadding(self):
        return self.mLayerState.mPaddingBottom

    def _compute_nested_padding(self, padding):
        padding.left = padding.top = padding.right = padding.bottom = 0
        for index in range(self.mLayerState.mNumChildren):
            self._refresh_child_padding(index, self.mLayerState.mChildren[index])
            padding.left = _i32(padding.left + self._padding_l[index])
            padding.top = _i32(padding.top + self._padding_t[index])
            padding.right = _i32(padding.right + self._padding_r[index])
            padding.bottom = _i32(padding.bottom + self._padding_b[index])

    def _compute_stacked_padding(self, padding):
        padding.left = padding.top = padding.right = padding.bottom = 0
        for index in range(self.mLayerState.mNumChildren):
            self._refresh_child_padding(index, self.mLayerState.mChildren[index])
            padding.left = max(padding.left, self._padding_l[index])
            padding.top = max(padding.top, self._padding_t[index])
            padding.right = max(padding.right, self._padding_r[index])
            padding.bottom = max(padding.bottom, self._padding_b[index])

    def getOutline(self, outline):
        for index in range(self.mLayerState.mNumChildren):
            drawable = self.mLayerState.mChildren[index].mDrawable
            if drawable is not None:
                drawable.getOutline(outline)
                if not outline.isEmpty():
                    return

    def setHotspot(self, x, y):
        for index in range(self.mLayerState.mNumChildren):
            drawable = self.mLayerState.mChildren[index].mDrawable
            if drawable is not None:
                drawable.setHotspot(x, y)

    def setHotspotBounds(self, left, top, right, bottom):
        for index in range(self.mLayerState.mNumChildren):
            drawable = self.mLayerState.mChildren[index].mDrawable
            if drawable is not None:
                drawable.setHotspotBounds(left, top, right, bottom)
        if self._layer_hotspot_bounds is None:
            self._layer_hotspot_bounds = Rect(left, top, right, bottom)
        else:
            self._layer_hotspot_bounds.set(left, top, right, bottom)

    def getHotspotBounds(self, out_rect):
        if self._layer_hotspot_bounds is not None:
            out_rect.set(self._layer_hotspot_bounds)
        else:
            Drawable.getHotspotBounds(self, out_rect)

    def setVisible(self, visible, restart):
        changed = Drawable.setVisible(self, visible, restart)
        for index in range(self.mLayerState.mNumChildren):
            drawable = self.mLayerState.mChildren[index].mDrawable
            if drawable is not None:
                drawable.setVisible(visible, restart)
        return changed

    def _each_drawable(self):
        for index in range(self.mLayerState.mNumChildren):
            drawable = self.mLayerState.mChildren[index].mDrawable
            if drawable is not None:
                yield drawable

    def setDither(self, dither):
        for drawable in self._each_drawable():
            drawable.setDither(dither)

    def setAlpha(self, alpha):
        for drawable in self._each_drawable():
            drawable.setAlpha(alpha)

    def getAlpha(self):
        drawable = self._first_non_null_drawable()
        if drawable is not None:
            return drawable.getAlpha()
        return Drawable.getAlpha(self)

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is None:
            return
        for drawable in self._each_drawable():
            drawable.setColorFilter(arguments[0])

    def setTintList(self, tint):
        for drawable in self._each_drawable():
            drawable.setTintList(tint)

    def setTintBlendMode(self, blend_mode):
        for drawable in self._each_drawable():
            drawable.setTintBlendMode(blend_mode)

    def _first_non_null_drawable(self):
        for drawable in self._each_drawable():
            return drawable
        return None

    def setOpacity(self, opacity):
        self.mLayerState.mOpacityOverride = int(opacity)

    def getOpacity(self):
        if self.mLayerState.mOpacityOverride != PixelFormat.UNKNOWN:
            return self.mLayerState.mOpacityOverride
        return self.mLayerState.getOpacity()

    def setAutoMirrored(self, mirrored):
        self.mLayerState.mAutoMirrored = bool(mirrored)
        for drawable in self._each_drawable():
            drawable.setAutoMirrored(mirrored)

    def isAutoMirrored(self):
        return self.mLayerState.mAutoMirrored

    def jumpToCurrentState(self):
        for drawable in self._each_drawable():
            drawable.jumpToCurrentState()

    def isStateful(self):
        return self.mLayerState.isStateful()

    def hasFocusStateSpecified(self):
        return self.mLayerState.hasFocusStateSpecified()

    def onStateChange(self, state):
        changed = False
        for index in range(self.mLayerState.mNumChildren):
            child = self.mLayerState.mChildren[index]
            drawable = child.mDrawable
            if drawable is not None and drawable.isStateful() and drawable.setState(state):
                self._refresh_child_padding(index, child)
                changed = True
        if changed:
            self._update_layer_bounds(self.getBounds())
        return changed

    def onLevelChange(self, level):
        changed = False
        for index in range(self.mLayerState.mNumChildren):
            child = self.mLayerState.mChildren[index]
            drawable = child.mDrawable
            if drawable is not None and drawable.setLevel(level):
                self._refresh_child_padding(index, child)
                changed = True
        if changed:
            self._update_layer_bounds(self.getBounds())
        return changed

    def onBoundsChange(self, bounds):
        self._update_layer_bounds(bounds)

    def _update_layer_bounds(self, bounds):
        try:
            self._suspend_child_invalidation_now()
            self._update_layer_bounds_internal(bounds)
        finally:
            self._resume_child_invalidation()

    def _update_layer_bounds_internal(self, bounds):
        padding_l = padding_t = padding_r = padding_b = 0
        out_rect = self._tmp_out_rect
        layout_direction = self.getLayoutDirection()
        rtl = layout_direction == LAYOUT_DIRECTION_RTL
        nested = self.mLayerState.mPaddingMode == LayerDrawable.PADDING_MODE_NEST
        gravity_class = _gravity()
        for index in range(self.mLayerState.mNumChildren):
            child = self.mLayerState.mChildren[index]
            drawable = child.mDrawable
            if drawable is None:
                continue
            inset_rtl_l = child.mInsetE if rtl else child.mInsetS
            inset_rtl_r = child.mInsetS if rtl else child.mInsetE
            inset_l = child.mInsetL if inset_rtl_l == INSET_UNDEFINED else inset_rtl_l
            inset_r = child.mInsetR if inset_rtl_r == INSET_UNDEFINED else inset_rtl_r
            container = self._tmp_container
            container.set(bounds.left + inset_l + padding_l, bounds.top + child.mInsetT + padding_t, bounds.right - inset_r - padding_r,
                          bounds.bottom - child.mInsetB - padding_b)
            intrinsic_w = drawable.getIntrinsicWidth()
            intrinsic_h = drawable.getIntrinsicHeight()
            gravity = _resolve_gravity(gravity_class, child.mGravity, child.mWidth, child.mHeight, intrinsic_w, intrinsic_h)
            resolved_w = intrinsic_w if child.mWidth < 0 else child.mWidth
            resolved_h = intrinsic_h if child.mHeight < 0 else child.mHeight
            gravity_class.apply(gravity, resolved_w, resolved_h, container, out_rect, layout_direction)
            drawable.setBounds(out_rect)
            if nested:
                padding_l += self._padding_l[index]
                padding_r += self._padding_r[index]
                padding_t += self._padding_t[index]
                padding_b += self._padding_b[index]

    def getIntrinsicWidth(self):
        width = -1
        pad_l = pad_r = 0
        nested = self.mLayerState.mPaddingMode == LayerDrawable.PADDING_MODE_NEST
        rtl = self.getLayoutDirection() == LAYOUT_DIRECTION_RTL
        for index in range(self.mLayerState.mNumChildren):
            child = self.mLayerState.mChildren[index]
            if child.mDrawable is None:
                continue
            inset_rtl_l = child.mInsetE if rtl else child.mInsetS
            inset_rtl_r = child.mInsetS if rtl else child.mInsetE
            inset_l = child.mInsetL if inset_rtl_l == INSET_UNDEFINED else inset_rtl_l
            inset_r = child.mInsetR if inset_rtl_r == INSET_UNDEFINED else inset_rtl_r
            minimum = child.mDrawable.getIntrinsicWidth() if child.mWidth < 0 else child.mWidth
            current = -1 if minimum < 0 else _i32(minimum + inset_l + inset_r + pad_l + pad_r)
            if current > width:
                width = current
            if nested:
                pad_l += self._padding_l[index]
                pad_r += self._padding_r[index]
        return width

    def getIntrinsicHeight(self):
        height = -1
        pad_t = pad_b = 0
        nested = self.mLayerState.mPaddingMode == LayerDrawable.PADDING_MODE_NEST
        for index in range(self.mLayerState.mNumChildren):
            child = self.mLayerState.mChildren[index]
            if child.mDrawable is None:
                continue
            minimum = child.mDrawable.getIntrinsicHeight() if child.mHeight < 0 else child.mHeight
            current = -1 if minimum < 0 else _i32(minimum + child.mInsetT + child.mInsetB + pad_t + pad_b)
            if current > height:
                height = current
            if nested:
                pad_t += self._padding_t[index]
                pad_b += self._padding_b[index]
        return height

    def _refresh_child_padding(self, index, child):
        if child.mDrawable is not None:
            rect = self._tmp_rect
            child.mDrawable.getPadding(rect)
            if (rect.left != self._padding_l[index] or rect.top != self._padding_t[index] or rect.right != self._padding_r[index]
                    or rect.bottom != self._padding_b[index]):
                self._padding_l[index] = rect.left
                self._padding_t[index] = rect.top
                self._padding_r[index] = rect.right
                self._padding_b[index] = rect.bottom
                return True
        return False

    def ensurePadding(self):
        count = self.mLayerState.mNumChildren
        if self._padding_l is not None and len(self._padding_l) >= count:
            return
        self._padding_l = [0] * count
        self._padding_t = [0] * count
        self._padding_r = [0] * count
        self._padding_b = [0] * count

    def refreshPadding(self):
        for index in range(self.mLayerState.mNumChildren):
            self._refresh_child_padding(index, self.mLayerState.mChildren[index])

    def getConstantState(self):
        if self.mLayerState.canConstantState():
            self.mLayerState.mChangingConfigurations = self.getChangingConfigurations()
            return self.mLayerState
        return None

    def mutate(self):
        if not self._layer_mutated and Drawable.mutate(self) is self:
            self.mLayerState = self.createConstantState(self.mLayerState, None)
            for drawable in self._each_drawable():
                drawable.mutate()
            self._layer_mutated = True
        return self

    def clearMutated(self):
        Drawable.clearMutated(self)
        for drawable in self._each_drawable():
            drawable.clearMutated()
        self._layer_mutated = False

    def onLayoutDirectionChanged(self, layout_direction):
        changed = False
        for drawable in self._each_drawable():
            changed |= drawable.setLayoutDirection(layout_direction)
        self._update_layer_bounds(self.getBounds())
        return changed


def _resolve_gravity(gravity_class, gravity, width, height, intrinsic_width, intrinsic_height):
    if not gravity_class.isHorizontal(gravity):
        gravity |= gravity_class.FILL_HORIZONTAL if width < 0 else gravity_class.START
    if not gravity_class.isVertical(gravity):
        gravity |= gravity_class.FILL_VERTICAL if height < 0 else gravity_class.TOP
    if width < 0 and intrinsic_width < 0:
        gravity |= gravity_class.FILL_HORIZONTAL
    if height < 0 and intrinsic_height < 0:
        gravity |= gravity_class.FILL_VERTICAL
    return gravity


@java_class('android.graphics.drawable.TransitionDrawable$TransitionState')
class TransitionState(LayerState):
    def newDrawable(self, *arguments):
        return TransitionDrawable.from_state(self, arguments[0] if arguments else None)

    def getChangingConfigurations(self):
        return self.mChangingConfigurations


@java_class('android.graphics.drawable.TransitionDrawable')
class TransitionDrawable(LayerDrawable):
    TRANSITION_STARTING = 0
    TRANSITION_RUNNING = 1
    TRANSITION_NONE = 2

    def __init__(self, layers):
        self._init_transition_fields()
        self._init_layers(layers, TransitionState(None, None, None))

    def _init_transition_fields(self):
        self._transition_state = TransitionDrawable.TRANSITION_NONE
        self._reverse = False
        self._start_time_millis = 0
        self._from = 0
        self._to = 0
        self._duration = 0
        self._original_duration = 0
        self._transition_alpha = 0
        self._cross_fade = False

    @staticmethod
    def from_state(state, resources):
        drawable = TransitionDrawable.__new__(TransitionDrawable)
        drawable._init_transition_fields()
        drawable._init_layer(state, resources)
        return drawable

    def createConstantState(self, state, resources):
        return TransitionState(state, self, resources)

    def startTransition(self, duration_millis):
        self._from = 0
        self._to = 255
        self._transition_alpha = 0
        self._duration = self._original_duration = int(duration_millis)
        self._reverse = False
        self._transition_state = TransitionDrawable.TRANSITION_STARTING
        self.invalidateSelf()

    def showSecondLayer(self):
        self._transition_alpha = 255
        self._reverse = False
        self._transition_state = TransitionDrawable.TRANSITION_NONE
        self.invalidateSelf()

    def resetTransition(self):
        self._transition_alpha = 0
        self._transition_state = TransitionDrawable.TRANSITION_NONE
        self.invalidateSelf()

    def reverseTransition(self, duration):
        now = _uptime()
        if now - self._start_time_millis > self._duration:
            if self._to == 0:
                self._from, self._to, self._transition_alpha, self._reverse = 0, 255, 0, False
            else:
                self._from, self._to, self._transition_alpha, self._reverse = 255, 0, 255, True
            self._duration = self._original_duration = int(duration)
            self._transition_state = TransitionDrawable.TRANSITION_STARTING
            self.invalidateSelf()
            return
        self._reverse = not self._reverse
        self._from = self._transition_alpha
        self._to = 0 if self._reverse else 255
        self._duration = _i32(now - self._start_time_millis if self._reverse else self._original_duration - (now - self._start_time_millis))
        self._transition_state = TransitionDrawable.TRANSITION_STARTING

    def draw(self, canvas):
        done = True
        if self._transition_state == TransitionDrawable.TRANSITION_STARTING:
            self._start_time_millis = _uptime()
            done = False
            self._transition_state = TransitionDrawable.TRANSITION_RUNNING
        elif self._transition_state == TransitionDrawable.TRANSITION_RUNNING:
            if self._start_time_millis >= 0:
                elapsed = float32(_uptime() - self._start_time_millis)
                normalized = _float_divide(elapsed, self._duration)
                done = normalized >= 1.0
                normalized = min(normalized, 1.0)
                self._transition_alpha = _f2i(float32(self._from + float32((self._to - self._from) * normalized)))
        alpha = self._transition_alpha
        cross_fade = self._cross_fade
        children = self.mLayerState.mChildren
        if done:
            if not cross_fade or alpha == 0:
                children[0].mDrawable.draw(canvas)
            if alpha == 0xFF:
                children[1].mDrawable.draw(canvas)
            return
        drawable = children[0].mDrawable
        if cross_fade:
            drawable.setAlpha(255 - alpha)
        drawable.draw(canvas)
        if cross_fade:
            drawable.setAlpha(0xFF)
        if alpha > 0:
            drawable = children[1].mDrawable
            drawable.setAlpha(alpha)
            drawable.draw(canvas)
            drawable.setAlpha(0xFF)
        self.invalidateSelf()

    def setCrossFadeEnabled(self, enabled):
        self._cross_fade = bool(enabled)

    def isCrossFadeEnabled(self):
        return self._cross_fade


def _float_divide(numerator, denominator):
    if denominator != 0:
        return float32(numerator / denominator)
    if numerator != numerator or numerator == 0:
        return math.nan
    return math.copysign(math.inf, numerator)


def _f2i(value):
    if value != value:
        return 0
    return max(-2147483648, min(2147483647, int(value)))


class _Tween(object):
    def __init__(self, owner, setter, getter, end_value, duration, interpolator, delay=0, on_end=None):
        self._owner = owner
        self._setter = setter
        self._getter = getter
        self._end_value = float32(end_value)
        self._duration = duration
        self._interpolator = interpolator
        self._delay = delay
        self._on_end = on_end
        self._start_time = 0
        self._start_value = 0.0
        self._started = False
        self.running = False

    def start(self):
        self.running = True
        self._start_time = _uptime()
        if self._delay == 0:
            self._start_value = self._getter()
            self._started = True
            self._setter(self._start_value)
        self._schedule()

    def _schedule(self):
        self._owner.scheduleSelf(self.tick, _uptime() + FRAME_DELAY)

    def tick(self):
        if self.update(_uptime()):
            self._schedule()

    def update(self, now):
        if not self.running:
            return False
        elapsed = now - self._start_time - self._delay
        if elapsed < 0:
            return True
        if not self._started:
            self._start_value = self._getter()
            self._started = True
        fraction = 1.0 if self._duration <= 0 else min(1.0, elapsed / float(self._duration))
        value = self._start_value + (self._end_value - self._start_value) * self._interpolator.getInterpolation(fraction)
        self._setter(float32(value))
        if fraction >= 1.0:
            self._finish()
            return False
        return True

    def _finish(self):
        self.running = False
        self._owner.unscheduleSelf(self.tick)
        if self._on_end is not None:
            self._on_end()

    def end(self):
        if not self.running:
            return
        if not self._started:
            self._start_value = self._getter()
            self._started = True
        self._setter(self._end_value)
        self._finish()

    def cancel(self):
        if self.running:
            self._finish()


def _linear():
    from onegram.emulation.android_view_animation import LinearInterpolator
    return LinearInterpolator()


def _decelerate():
    from onegram.emulation.android_view_animation import PathInterpolator
    return PathInterpolator(0.4, 0.0, 0.2, 1.0)


class RippleComponent(object):
    def __init__(self, owner, bounds):
        self.mOwner = owner
        self.mBounds = bounds
        self._has_max_radius = False
        self.mTargetRadius = 0.0
        self.mDensityScale = 0.0

    def onBoundsChange(self):
        if not self._has_max_radius:
            self.mTargetRadius = _target_radius(self.mBounds)
            self.onTargetRadiusChanged(self.mTargetRadius)

    def setup(self, max_radius, density_dpi):
        if max_radius >= 0:
            self._has_max_radius = True
            self.mTargetRadius = float32(max_radius)
        else:
            self.mTargetRadius = _target_radius(self.mBounds)
        self.mDensityScale = float32(density_dpi * float32(1.0 / DENSITY_DEFAULT))
        self.onTargetRadiusChanged(self.mTargetRadius)

    def getBounds(self, bounds):
        radius = int(math.ceil(self.mTargetRadius))
        bounds.set(-radius, -radius, radius, radius)

    def invalidateSelf(self):
        self.mOwner.invalidateSelf(False)

    def onHotspotBoundsChanged(self):
        if not self._has_max_radius:
            self.mTargetRadius = _target_radius(self.mBounds)
            self.onTargetRadiusChanged(self.mTargetRadius)

    def onTargetRadiusChanged(self, target_radius):
        pass

    def update_animations(self):
        pass


def _target_radius(bounds):
    half_width = float32(bounds.width() / 2.0)
    half_height = float32(bounds.height() / 2.0)
    return float32(math.sqrt(float32(float32(half_width * half_width) + float32(half_height * half_height))))


class RippleBackground(RippleComponent):
    OPACITY_DURATION = 80

    def __init__(self, owner, bounds, is_bounded):
        RippleComponent.__init__(self, owner, bounds)
        self._animator = None
        self._opacity = 0.0
        self._is_bounded = is_bounded
        self._focused = False
        self._hovered = False

    def isVisible(self):
        return self._opacity > 0

    def update_animations(self):
        if self._animator is not None:
            self._animator.update(_uptime())

    def draw(self, canvas, paint):
        self.update_animations()
        original_alpha = paint.getAlpha()
        alpha = min(int(float32(float32(original_alpha * self._opacity) + 0.5)), 255)
        if alpha > 0:
            paint.setAlpha(alpha)
            canvas.drawCircle(0.0, 0.0, self.mTargetRadius, paint)
            paint.setAlpha(original_alpha)

    def setState(self, focused, hovered, pressed):
        if not self._focused:
            focused = focused and not pressed
        if not self._hovered:
            hovered = hovered and not pressed
        if self._hovered != hovered or self._focused != focused:
            self._hovered = hovered
            self._focused = focused
            self._on_state_changed()

    def _set_opacity(self, value):
        self._opacity = value
        self.invalidateSelf()

    def _on_state_changed(self):
        new_opacity = float32(0.6) if self._focused else (float32(0.2) if self._hovered else 0.0)
        if self._animator is not None:
            self._animator.cancel()
            self._animator = None
        self._animator = _Tween(self.mOwner, self._set_opacity, lambda: self._opacity, new_opacity, RippleBackground.OPACITY_DURATION, _linear())
        self._animator.start()

    def jumpToFinal(self):
        if self._animator is not None:
            self._animator.end()
            self._animator = None


class RippleForeground(RippleComponent):
    RIPPLE_ENTER_DURATION = 225
    RIPPLE_ORIGIN_DURATION = 225
    OPACITY_ENTER_DURATION = 75
    OPACITY_EXIT_DURATION = 150
    OPACITY_HOLD_DURATION = OPACITY_ENTER_DURATION + 150

    def __init__(self, owner, bounds, starting_x, starting_y, force_software):
        RippleComponent.__init__(self, owner, bounds)
        self._force_software = force_software
        self._starting_x = float32(starting_x)
        self._starting_y = float32(starting_y)
        self._clamped_starting_x = 0.0
        self._clamped_starting_y = 0.0
        self._target_x = 0.0
        self._target_y = 0.0
        self._opacity = 0.0
        self._tween_radius = 0.0
        self._tween_x = 0.0
        self._tween_y = 0.0
        self._has_finished_exit = False
        self._enter_started_at_millis = 0
        self._running_animators = []
        self._start_radius = float32(max(bounds.width(), bounds.height()) * float32(0.3))
        self._clamp_starting_position()

    def onTargetRadiusChanged(self, target_radius):
        self._clamp_starting_position()
        self.invalidateSelf()

    def _draw_software(self, canvas, paint):
        original_alpha = paint.getAlpha()
        alpha = int(float32(float32(original_alpha * self._opacity) + 0.5))
        radius = self._current_radius()
        if alpha > 0 and radius > 0:
            paint.setAlpha(alpha)
            canvas.drawCircle(self._current_x(), self._current_y(), radius, paint)
            paint.setAlpha(original_alpha)

    def getBounds(self, bounds):
        outer_x = int(self._target_x)
        outer_y = int(self._target_y)
        radius = int(self.mTargetRadius) + 1
        bounds.set(outer_x - radius, outer_y - radius, outer_x + radius, outer_y + radius)

    def move(self, x, y):
        self._starting_x = float32(x)
        self._starting_y = float32(y)
        self._clamp_starting_position()

    def hasFinishedExit(self):
        return self._has_finished_exit

    def _compute_fade_out_delay(self):
        since_enter = _uptime() - self._enter_started_at_millis
        if 0 < since_enter < RippleForeground.OPACITY_HOLD_DURATION:
            return RippleForeground.OPACITY_HOLD_DURATION - since_enter
        return 0

    def _set_tween_radius(self, value):
        self._tween_radius = value
        self.invalidateSelf()

    def _set_tween_origin(self, value):
        self._tween_x = value
        self._tween_y = value
        self.invalidateSelf()

    def _set_opacity(self, value):
        self._opacity = value
        self.invalidateSelf()

    def _start_software_enter(self):
        for animator in self._running_animators:
            animator.cancel()
        self._running_animators = []
        owner = self.mOwner
        radius = _Tween(owner, self._set_tween_radius, lambda: self._tween_radius, 1.0, RippleForeground.RIPPLE_ENTER_DURATION, _decelerate())
        radius.start()
        self._running_animators.append(radius)
        origin = _Tween(owner, self._set_tween_origin, lambda: self._tween_x, 1.0, RippleForeground.RIPPLE_ORIGIN_DURATION, _decelerate())
        origin.start()
        self._running_animators.append(origin)
        opacity = _Tween(owner, self._set_opacity, lambda: self._opacity, 1.0, RippleForeground.OPACITY_ENTER_DURATION, _linear())
        opacity.start()
        self._running_animators.append(opacity)

    def _on_exit_end(self):
        self._has_finished_exit = True
        self._prune_finished()

    def _start_software_exit(self):
        opacity = _Tween(self.mOwner, self._set_opacity, lambda: self._opacity, 0.0, RippleForeground.OPACITY_EXIT_DURATION, _linear(),
                         self._compute_fade_out_delay(), self._on_exit_end)
        opacity.start()
        self._running_animators.append(opacity)

    def enter(self):
        self._enter_started_at_millis = _uptime()
        self._start_software_enter()

    def exit(self):
        self._start_software_exit()

    def _current_x(self):
        return lerp(float32(self._clamped_starting_x - self.mBounds.exactCenterX()), self._target_x, self._tween_x)

    def _current_y(self):
        return lerp(float32(self._clamped_starting_y - self.mBounds.exactCenterY()), self._target_y, self._tween_y)

    def _current_radius(self):
        return lerp(self._start_radius, self.mTargetRadius, self._tween_radius)

    def update_animations(self):
        now = _uptime()
        for animator in list(self._running_animators):
            animator.update(now)

    def _prune_finished(self):
        self._running_animators = [animator for animator in self._running_animators if animator.running]

    def draw(self, canvas, paint):
        self.update_animations()
        self._prune_finished()
        self._draw_software(canvas, paint)

    def _clamp_starting_position(self):
        center_x = self.mBounds.exactCenterX()
        center_y = self.mBounds.exactCenterY()
        dx = float32(self._starting_x - center_x)
        dy = float32(self._starting_y - center_y)
        radius = float32(self.mTargetRadius - self._start_radius)
        if float32(float32(dx * dx) + float32(dy * dy)) > float32(radius * radius):
            angle = math.atan2(dy, dx)
            self._clamped_starting_x = float32(center_x + float32(math.cos(angle) * radius))
            self._clamped_starting_y = float32(center_y + float32(math.sin(angle) * radius))
        else:
            self._clamped_starting_x = self._starting_x
            self._clamped_starting_y = self._starting_y

    def end(self):
        for animator in list(self._running_animators):
            animator.end()
        self._running_animators = []


@java_class('android.graphics.drawable.RippleDrawable$RippleState')
class RippleState(LayerState):
    def __init__(self, orig, owner, resources):
        LayerState.__init__(self, orig, owner, resources)
        self.mTouchThemeAttrs = None
        self.mColor = ColorStateList.valueOf(-65281)
        self.mEffectColor = ColorStateList.valueOf(_i32(RippleDrawable.DEFAULT_EFFECT_COLOR))
        self.mMaxRadius = RippleDrawable.RADIUS_AUTO
        self.mRippleStyle = RippleDrawable.STYLE_SOLID
        if isinstance(orig, RippleState):
            self.mTouchThemeAttrs = orig.mTouchThemeAttrs
            self.mColor = orig.mColor
            self.mMaxRadius = orig.mMaxRadius
            self.mRippleStyle = orig.mRippleStyle
            self.mEffectColor = orig.mEffectColor
            if orig.mDensity != self.mDensity:
                self._apply_ripple_density_scaling(orig.mDensity, self.mDensity)

    def onDensityChanged(self, source_density, target_density):
        LayerState.onDensityChanged(self, source_density, target_density)
        self._apply_ripple_density_scaling(source_density, target_density)

    def _apply_ripple_density_scaling(self, source_density, target_density):
        if self.mMaxRadius != RippleDrawable.RADIUS_AUTO:
            self.mMaxRadius = scale_from_density(self.mMaxRadius, source_density, target_density, True)

    def canApplyTheme(self):
        return self.mTouchThemeAttrs is not None or (self.mColor is not None and self.mColor.canApplyTheme()) or LayerState.canApplyTheme(self)

    def newDrawable(self, *arguments):
        return RippleDrawable.from_state(self, arguments[0] if arguments else None)

    def getChangingConfigurations(self):
        return LayerState.getChangingConfigurations(self) | (self.mColor.getChangingConfigurations() if self.mColor is not None else 0)


@java_class('android.graphics.drawable.RippleDrawable')
class RippleDrawable(LayerDrawable):
    TAG = 'RippleDrawable'
    RADIUS_AUTO = -1
    STYLE_SOLID = 0
    STYLE_PATTERNED = 1
    MASK_UNKNOWN = -1
    MASK_NONE = 0
    MASK_CONTENT = 1
    MASK_EXPLICIT = 2
    MAX_RIPPLES = 10
    DEFAULT_EFFECT_COLOR = 0x8dffffff

    def __init__(self, color, content, mask):
        self._init_ripple(RippleState(None, None, None), None)
        if color is None:
            raise _exc('java.lang.IllegalArgumentException', 'RippleDrawable requires a non-null color')
        if content is not None:
            self.addLayer(content, None, 0, 0, 0, 0, 0)
        if mask is not None:
            self.addLayer(mask, None, MASK_ID, 0, 0, 0, 0)
        self.setColor(color)
        self.ensurePadding()
        self.refreshPadding()
        self._update_local_state()

    def _init_ripple(self, state, resources):
        self._temp_rect = Rect()
        self._ripple_hotspot_bounds = Rect()
        self._drawing_bounds = Rect()
        self._dirty_bounds = Rect()
        self._ripple_state = None
        self._mask = None
        self._background = None
        self._mask_buffer = None
        self._mask_shader = None
        self._mask_canvas = None
        self._mask_matrix = None
        self._mask_color_filter = None
        self._focus_color_filter = None
        self._has_valid_mask = False
        self._ripple = None
        self._ripple_active = False
        self._pending_x = 0.0
        self._pending_y = 0.0
        self._has_pending = False
        self._exiting_ripples = None
        self._exiting_ripples_count = 0
        self._ripple_paint = None
        self._density = 0
        self._override_bounds = False
        self._force_software = False
        self._init_layer(state, resources)
        self._ripple_state = self.mLayerState
        self._density = resolve_density(resources, self._ripple_state.mDensity)
        self._update_local_state()

    @staticmethod
    def from_state(state, resources):
        drawable = RippleDrawable.__new__(RippleDrawable)
        drawable._init_ripple(state, resources)
        return drawable

    def jumpToCurrentState(self):
        LayerDrawable.jumpToCurrentState(self)
        if self._ripple is not None:
            self._ripple.end()
        if self._background is not None:
            self._background.jumpToFinal()
        self._cancel_exiting_ripples()

    def _cancel_exiting_ripples(self):
        count = self._exiting_ripples_count
        ripples = self._exiting_ripples
        for index in range(count):
            ripples[index].end()
        if ripples is not None:
            for index in range(count):
                ripples[index] = None
        self._exiting_ripples_count = 0
        self.invalidateSelf(False)

    def getOpacity(self):
        return PixelFormat.TRANSLUCENT

    def onStateChange(self, state_set):
        changed = LayerDrawable.onStateChange(self, state_set)
        enabled = pressed = focused = hovered = window_focused = False
        for state in state_set:
            if state == STATE_ENABLED:
                enabled = True
            elif state == STATE_FOCUSED:
                focused = True
            elif state == STATE_PRESSED:
                pressed = True
            elif state == STATE_HOVERED:
                hovered = True
            elif state == STATE_WINDOW_FOCUSED:
                window_focused = True
        self._set_ripple_active(enabled and pressed)
        self.setBackgroundActive(hovered, focused, pressed, window_focused)
        return changed

    def _set_ripple_active(self, active):
        if self._ripple_active != active:
            self._ripple_active = active
            if active:
                self._try_ripple_enter()
            else:
                self._try_ripple_exit()

    def setBackgroundActive(self, hovered, focused, pressed, window_focused):
        if self._background is None and (hovered or focused):
            self._background = RippleBackground(self, self._ripple_hotspot_bounds, self._is_bounded())
            self._background.setup(self._ripple_state.mMaxRadius, self._density)
        if self._background is not None:
            self._background.setState(focused, hovered, pressed)

    def onBoundsChange(self, bounds):
        LayerDrawable.onBoundsChange(self, bounds)
        if not self._override_bounds:
            self._ripple_hotspot_bounds.set(bounds)
            self._on_hotspot_bounds_changed()
        for index in range(self._exiting_ripples_count):
            self._exiting_ripples[index].onBoundsChange()
        if self._background is not None:
            self._background.onBoundsChange()
        if self._ripple is not None:
            self._ripple.onBoundsChange()
        self.invalidateSelf()

    def setVisible(self, visible, restart):
        changed = LayerDrawable.setVisible(self, visible, restart)
        if not visible:
            self._clear_hotspots()
        elif changed:
            if self._ripple_active:
                self._try_ripple_enter()
            self.jumpToCurrentState()
        return changed

    def isProjected(self):
        if self._is_bounded():
            return False
        radius = self._ripple_state.mMaxRadius
        drawable_bounds = self.getBounds()
        hotspot = self._ripple_hotspot_bounds
        if (radius != RippleDrawable.RADIUS_AUTO and radius <= hotspot.width() // 2 and radius <= hotspot.height() // 2
                and (drawable_bounds.equals(hotspot) or drawable_bounds.contains(hotspot))):
            return False
        return True

    def _is_bounded(self):
        return self.getNumberOfLayers() > 0

    def isStateful(self):
        return True

    def hasFocusStateSpecified(self):
        return True

    def setColor(self, color):
        if color is None:
            raise _exc('java.lang.IllegalArgumentException', 'color cannot be null')
        self._ripple_state.mColor = color
        self.invalidateSelf(False)

    def setEffectColor(self, color):
        if color is None:
            raise _exc('java.lang.IllegalArgumentException', 'color cannot be null')
        self._ripple_state.mEffectColor = color
        self.invalidateSelf(False)

    def getEffectColor(self):
        return self._ripple_state.mEffectColor

    def setRadius(self, radius):
        self._ripple_state.mMaxRadius = int(radius)
        self.invalidateSelf(False)

    def getRadius(self):
        return self._ripple_state.mMaxRadius

    def setDrawableByLayerId(self, layer_id, drawable):
        if LayerDrawable.setDrawableByLayerId(self, layer_id, drawable):
            if layer_id == MASK_ID:
                self._mask = drawable
                self._has_valid_mask = False
            return True
        return False

    def canApplyTheme(self):
        return (self._ripple_state is not None and self._ripple_state.canApplyTheme()) or LayerDrawable.canApplyTheme(self)

    def setHotspot(self, x, y):
        self._pending_x = float32(x)
        self._pending_y = float32(y)
        if self._ripple is None or self._background is None:
            self._has_pending = True
        if self._ripple is not None:
            self._ripple.move(x, y)

    def _try_ripple_enter(self):
        if self._exiting_ripples_count >= RippleDrawable.MAX_RIPPLES:
            return
        if self._ripple is None:
            if self._has_pending:
                self._has_pending = False
                x, y = self._pending_x, self._pending_y
            else:
                x, y = self._ripple_hotspot_bounds.exactCenterX(), self._ripple_hotspot_bounds.exactCenterY()
            self._ripple = RippleForeground(self, self._ripple_hotspot_bounds, x, y, self._force_software)
        self._ripple.setup(self._ripple_state.mMaxRadius, self._density)
        self._ripple.enter()

    def _try_ripple_exit(self):
        if self._ripple is not None:
            if self._exiting_ripples is None:
                self._exiting_ripples = [None] * RippleDrawable.MAX_RIPPLES
            self._exiting_ripples[self._exiting_ripples_count] = self._ripple
            self._exiting_ripples_count += 1
            self._ripple.exit()
            self._ripple = None

    def _clear_hotspots(self):
        if self._ripple is not None:
            self._ripple.end()
            self._ripple = None
            self._ripple_active = False
        if self._background is not None:
            self._background.setState(False, False, False)
        self._cancel_exiting_ripples()

    def setHotspotBounds(self, left, top, right, bottom):
        self._override_bounds = True
        self._ripple_hotspot_bounds.set(left, top, right, bottom)
        self._on_hotspot_bounds_changed()

    def getHotspotBounds(self, out_rect):
        out_rect.set(self._ripple_hotspot_bounds)

    def _on_hotspot_bounds_changed(self):
        for index in range(self._exiting_ripples_count):
            self._exiting_ripples[index].onHotspotBoundsChanged()
        if self._ripple is not None:
            self._ripple.onHotspotBoundsChanged()
        if self._background is not None:
            self._background.onHotspotBoundsChanged()

    def getOutline(self, outline):
        state = self.mLayerState
        for index in range(state.mNumChildren):
            if state.mChildren[index].mId != MASK_ID:
                state.mChildren[index].mDrawable.getOutline(outline)
                if not outline.isEmpty():
                    return

    def draw(self, canvas):
        self._prune_ripples()
        bounds = self.getDirtyBounds()
        save_count = canvas.save(2)
        if self._is_bounded():
            canvas.clipRect(bounds)
        self._draw_content(canvas)
        self._draw_background_and_ripples(canvas)
        canvas.restoreToCount(save_count)

    def invalidateSelf(self, *arguments):
        LayerDrawable.invalidateSelf(self)
        if not arguments or arguments[0]:
            self._has_valid_mask = False

    def _prune_ripples(self):
        remaining = 0
        ripples = self._exiting_ripples
        count = self._exiting_ripples_count
        for index in range(count):
            ripples[index].update_animations()
        for index in range(count):
            if not ripples[index].hasFinishedExit():
                ripples[remaining] = ripples[index]
                remaining += 1
        for index in range(remaining, count):
            ripples[index] = None
        self._exiting_ripples_count = remaining

    def _update_mask_shader_if_needed(self):
        from onegram.emulation.android_graphics_bitmap import Bitmap, Config
        from onegram.emulation.android_graphics_canvas import Canvas
        from onegram.emulation.android_graphics_geometry import Matrix
        from onegram.emulation.android_graphics_shader import BitmapShader, Shader
        if self._has_valid_mask:
            return
        mask_type = self._get_mask_type()
        if mask_type == RippleDrawable.MASK_UNKNOWN:
            return
        self._has_valid_mask = True
        bounds = self.getBounds()
        if mask_type == RippleDrawable.MASK_NONE or bounds.isEmpty():
            if self._mask_buffer is not None:
                self._mask_buffer.recycle()
                self._mask_buffer = None
                self._mask_shader = None
                self._mask_canvas = None
            self._mask_matrix = None
            self._mask_color_filter = None
            return
        if self._mask_buffer is None or self._mask_buffer.getWidth() != bounds.width() or self._mask_buffer.getHeight() != bounds.height():
            if self._mask_buffer is not None:
                self._mask_buffer.recycle()
            self._mask_buffer = Bitmap.createBitmap(bounds.width(), bounds.height(), Config.ALPHA_8)
            self._mask_shader = BitmapShader(self._mask_buffer, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
            self._mask_canvas = Canvas(self._mask_buffer)
        else:
            self._mask_buffer.eraseColor(0)
        if self._mask_matrix is None:
            self._mask_matrix = Matrix()
        else:
            self._mask_matrix.reset()
        if self._mask_color_filter is None:
            self._mask_color_filter = PorterDuffColorFilter(0, PorterDuffMode.SRC_IN)
            self._focus_color_filter = PorterDuffColorFilter(0, PorterDuffMode.SRC_IN)
        save_count = self._mask_canvas.save()
        self._mask_canvas.translate(float(-bounds.left), float(-bounds.top))
        if mask_type == RippleDrawable.MASK_EXPLICIT:
            self._mask.draw(self._mask_canvas)
        elif mask_type == RippleDrawable.MASK_CONTENT:
            self._draw_content(self._mask_canvas)
        self._mask_canvas.restoreToCount(save_count)

    def _get_mask_type(self):
        if self._ripple is None and self._exiting_ripples_count <= 0 and (self._background is None or not self._background.isVisible()):
            return RippleDrawable.MASK_UNKNOWN
        if self._mask is not None:
            if self._mask.getOpacity() == PixelFormat.OPAQUE:
                return RippleDrawable.MASK_NONE
            return RippleDrawable.MASK_EXPLICIT
        for index in range(self.mLayerState.mNumChildren):
            if self.mLayerState.mChildren[index].mDrawable.getOpacity() != PixelFormat.OPAQUE:
                return RippleDrawable.MASK_CONTENT
        return RippleDrawable.MASK_NONE

    def _draw_content(self, canvas):
        for index in range(self.mLayerState.mNumChildren):
            child = self.mLayerState.mChildren[index]
            if child.mId != MASK_ID:
                child.mDrawable.draw(canvas)

    def _draw_background_and_ripples(self, canvas):
        active = self._ripple
        background = self._background
        count = self._exiting_ripples_count
        if active is not None:
            active.update_animations()
        if background is not None:
            background.update_animations()
        if active is None and count <= 0 and (background is None or not background.isVisible()):
            return
        x = self._ripple_hotspot_bounds.exactCenterX()
        y = self._ripple_hotspot_bounds.exactCenterY()
        canvas.translate(x, y)
        paint = self.updateRipplePaint()
        if background is not None and background.isVisible():
            background.draw(canvas, paint)
        for index in range(count):
            self._exiting_ripples[index].draw(canvas, paint)
        if active is not None:
            active.draw(canvas, paint)
        canvas.translate(-x, -y)

    def updateRipplePaint(self):
        if self._ripple_paint is None:
            self._ripple_paint = Paint()
            self._ripple_paint.setAntiAlias(True)
            self._ripple_paint.setStyle(Style.FILL)
        x = self._ripple_hotspot_bounds.exactCenterX()
        y = self._ripple_hotspot_bounds.exactCenterY()
        self._update_mask_shader_if_needed()
        if self._mask_shader is not None:
            bounds = self.getBounds()
            self._mask_matrix.setTranslate(float32(bounds.left - x), float32(bounds.top - y))
            self._mask_shader.setLocalMatrix(self._mask_matrix)
        color = self._ripple_state.mColor.getColorForState(self.getState(), -16777216)
        paint = self._ripple_paint
        if self._mask_color_filter is not None:
            mask_color = _i32(color | 0xFF000000)
            if self._mask_color_filter.getColor() != mask_color:
                self._mask_color_filter = PorterDuffColorFilter(mask_color, self._mask_color_filter.getMode())
                self._focus_color_filter = PorterDuffColorFilter(_i32(color | 0xFF000000), self._focus_color_filter.getMode())
            paint.setColor(_i32(color & 0xFF000000))
            paint.setColorFilter(self._mask_color_filter)
            paint.setShader(self._mask_shader)
        else:
            paint.setColor(color)
            paint.setColorFilter(None)
            paint.setShader(None)
        return paint

    def getDirtyBounds(self):
        if self._is_bounded():
            return self.getBounds()
        drawing_bounds = self._drawing_bounds
        dirty_bounds = self._dirty_bounds
        dirty_bounds.set(drawing_bounds)
        drawing_bounds.setEmpty()
        center_x = int(self._ripple_hotspot_bounds.exactCenterX())
        center_y = int(self._ripple_hotspot_bounds.exactCenterY())
        ripple_bounds = self._temp_rect
        for index in range(self._exiting_ripples_count):
            self._exiting_ripples[index].getBounds(ripple_bounds)
            ripple_bounds.offset(center_x, center_y)
            drawing_bounds.union(ripple_bounds)
        if self._background is not None:
            self._background.getBounds(ripple_bounds)
            ripple_bounds.offset(center_x, center_y)
            drawing_bounds.union(ripple_bounds)
        dirty_bounds.union(drawing_bounds)
        dirty_bounds.union(LayerDrawable.getDirtyBounds(self))
        return dirty_bounds

    def setForceSoftware(self, force_software):
        self._force_software = bool(force_software)

    def getConstantState(self):
        return self._ripple_state

    def mutate(self):
        LayerDrawable.mutate(self)
        self._ripple_state = self.mLayerState
        self._mask = self.findDrawableByLayerId(MASK_ID)
        return self

    def createConstantState(self, state, resources):
        return RippleState(state, self, resources)

    def _update_local_state(self):
        self._mask = self.findDrawableByLayerId(MASK_ID)
