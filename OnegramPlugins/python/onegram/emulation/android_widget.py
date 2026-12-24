import math
import weakref

from onegram import jvm, objc
from onegram.jvm import JavaObject, java_class, java_interface
from onegram.emulation import android_text
from onegram.native import native_views, uikit
from onegram.emulation.android_graphics_color import Color
from onegram.emulation.android_color_state import ColorStateList
from onegram.emulation.android_graphics_text_typeface import Typeface
from onegram.emulation.android_view import (Gravity, LayoutParams, MarginLayoutParams, MeasureSpec, MotionEvent, View,
                                            ViewGroup, _call_listener)


def _scaled_density():
    return uikit.screen_scale()


def _to_px(unit, value):
    from onegram.emulation.android_content import Resources
    from onegram.emulation.android_util import TypedValue
    return TypedValue.applyDimension(unit, value, Resources.getSystem().getDisplayMetrics())


@java_class('android.widget.FrameLayout')
class FrameLayout(ViewGroup):
    @java_class('android.widget.FrameLayout$LayoutParams')
    class LayoutParams(MarginLayoutParams):
        UNSPECIFIED_GRAVITY = -1

        def __init__(self, width=-2, height=-2, gravity=-1):
            MarginLayoutParams.__init__(self, width, height)
            source = width if isinstance(width, LayoutParams) else None
            self.gravity = getattr(source, 'gravity', gravity if source is None else -1)

    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        ViewGroup.__init__(self, context, attributes, style, style_resource)
        self._measure_all = False
        self._foreground_gravity = Gravity.FILL

    def generateDefaultLayoutParams(self):
        return FrameLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)

    def checkLayoutParams(self, params):
        return isinstance(params, FrameLayout.LayoutParams)

    def generateLayoutParams(self, params):
        return FrameLayout.LayoutParams(params)

    def setMeasureAllChildren(self, value):
        self._measure_all = bool(value)

    def setForegroundGravity(self, gravity):
        self._foreground_gravity = int(gravity)

    def onMeasure(self, width_spec, height_spec):
        measure_match = MeasureSpec.getMode(width_spec) != MeasureSpec.EXACTLY or MeasureSpec.getMode(height_spec) != MeasureSpec.EXACTLY
        match_children = []
        max_width = 0
        max_height = 0
        state = 0
        for child in self._children:
            if not self._measure_all and child._visibility == View.GONE:
                continue
            self.measureChildWithMargins(child, width_spec, 0, height_spec, 0)
            params = child.getLayoutParams()
            max_width = max(max_width, child.getMeasuredWidth() + params.leftMargin + params.rightMargin)
            max_height = max(max_height, child.getMeasuredHeight() + params.topMargin + params.bottomMargin)
            state = View.combineMeasuredStates(state, child.getMeasuredState())
            if measure_match and (params.width == LayoutParams.MATCH_PARENT or params.height == LayoutParams.MATCH_PARENT):
                match_children.append(child)
        max_width += self.mPaddingLeft + self.mPaddingRight
        max_height += self.mPaddingTop + self.mPaddingBottom
        max_height = max(max_height, self.getSuggestedMinimumHeight())
        max_width = max(max_width, self.getSuggestedMinimumWidth())
        if self._foreground is not None:
            max_height = max(max_height, self._foreground.getMinimumHeight())
            max_width = max(max_width, self._foreground.getMinimumWidth())
        self.setMeasuredDimension(View.resolveSizeAndState(max_width, width_spec, state),
                                  View.resolveSizeAndState(max_height, height_spec, state << 16))
        if len(match_children) > 1:
            for child in match_children:
                params = child.getLayoutParams()
                if params.width == LayoutParams.MATCH_PARENT:
                    width = max(0, self.getMeasuredWidth() - self.mPaddingLeft - self.mPaddingRight - params.leftMargin - params.rightMargin)
                    child_width = MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY)
                else:
                    child_width = ViewGroup.getChildMeasureSpec(width_spec, self.mPaddingLeft + self.mPaddingRight + params.leftMargin + params.rightMargin, params.width)
                if params.height == LayoutParams.MATCH_PARENT:
                    height = max(0, self.getMeasuredHeight() - self.mPaddingTop - self.mPaddingBottom - params.topMargin - params.bottomMargin)
                    child_height = MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY)
                else:
                    child_height = ViewGroup.getChildMeasureSpec(height_spec, self.mPaddingTop + self.mPaddingBottom + params.topMargin + params.bottomMargin, params.height)
                child.measure(child_width, child_height)

    def onLayout(self, changed, left, top, right, bottom):
        self.layoutChildren(left, top, right, bottom)

    def layoutChildren(self, left, top, right, bottom, force_left_gravity=False):
        parent_left = self.mPaddingLeft
        parent_right = right - left - self.mPaddingRight
        parent_top = self.mPaddingTop
        parent_bottom = bottom - top - self.mPaddingBottom
        for child in self._children:
            if child._visibility == View.GONE:
                continue
            params = child.getLayoutParams()
            width = child.getMeasuredWidth()
            height = child.getMeasuredHeight()
            gravity = getattr(params, 'gravity', -1)
            if gravity == -1:
                gravity = Gravity.TOP | Gravity.START
            absolute = Gravity.getAbsoluteGravity(gravity, self.getLayoutDirection())
            horizontal = absolute & Gravity.HORIZONTAL_GRAVITY_MASK
            vertical = absolute & Gravity.VERTICAL_GRAVITY_MASK
            if horizontal == Gravity.CENTER_HORIZONTAL:
                child_left = parent_left + (parent_right - parent_left - width) // 2 + params.leftMargin - params.rightMargin
            elif horizontal == Gravity.RIGHT and not force_left_gravity:
                child_left = parent_right - width - params.rightMargin
            else:
                child_left = parent_left + params.leftMargin
            if vertical == Gravity.CENTER_VERTICAL:
                child_top = parent_top + (parent_bottom - parent_top - height) // 2 + params.topMargin - params.bottomMargin
            elif vertical == Gravity.BOTTOM:
                child_top = parent_bottom - height - params.bottomMargin
            else:
                child_top = parent_top + params.topMargin
            child.layout(child_left, child_top, child_left + width, child_top + height)


@java_class('android.widget.LinearLayout')
class LinearLayout(ViewGroup):
    HORIZONTAL = 0
    VERTICAL = 1
    SHOW_DIVIDER_NONE = 0
    SHOW_DIVIDER_BEGINNING = 1
    SHOW_DIVIDER_MIDDLE = 2
    SHOW_DIVIDER_END = 4

    @java_class('android.widget.LinearLayout$LayoutParams')
    class LayoutParams(MarginLayoutParams):
        def __init__(self, width=-2, height=-2, weight=0.0):
            MarginLayoutParams.__init__(self, width, height)
            source = width if isinstance(width, LayoutParams) else None
            self.weight = float(getattr(source, 'weight', weight if source is None else 0.0))
            self.gravity = getattr(source, 'gravity', -1)

    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        ViewGroup.__init__(self, context, attributes, style, style_resource)
        self._orientation = LinearLayout.HORIZONTAL
        self._gravity = Gravity.START | Gravity.TOP
        self._weight_sum = -1.0
        self._total_length = 0
        self._divider = None
        self._show_dividers = LinearLayout.SHOW_DIVIDER_NONE
        self._divider_padding = 0
        self._baseline_aligned = True

    def generateDefaultLayoutParams(self):
        if self._orientation == LinearLayout.HORIZONTAL:
            return LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)
        return LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)

    def checkLayoutParams(self, params):
        return isinstance(params, LinearLayout.LayoutParams)

    def generateLayoutParams(self, params):
        return LinearLayout.LayoutParams(params)

    def setOrientation(self, orientation):
        if self._orientation != int(orientation):
            self._orientation = int(orientation)
            self.requestLayout()

    def getOrientation(self):
        return self._orientation

    def setGravity(self, gravity):
        gravity = int(gravity)
        if gravity & Gravity.RELATIVE_HORIZONTAL_GRAVITY_MASK == 0:
            gravity |= Gravity.START
        if gravity & Gravity.VERTICAL_GRAVITY_MASK == 0:
            gravity |= Gravity.TOP
        if gravity != self._gravity:
            self._gravity = gravity
            self.requestLayout()

    def getGravity(self):
        return self._gravity

    def setHorizontalGravity(self, gravity):
        self.setGravity((self._gravity & ~Gravity.RELATIVE_HORIZONTAL_GRAVITY_MASK) | (int(gravity) & Gravity.RELATIVE_HORIZONTAL_GRAVITY_MASK))

    def setVerticalGravity(self, gravity):
        self.setGravity((self._gravity & ~Gravity.VERTICAL_GRAVITY_MASK) | (int(gravity) & Gravity.VERTICAL_GRAVITY_MASK))

    def setWeightSum(self, weight_sum):
        self._weight_sum = max(0.0, float(weight_sum))

    def getWeightSum(self):
        return self._weight_sum

    def setBaselineAligned(self, value):
        self._baseline_aligned = bool(value)

    def setDividerDrawable(self, drawable):
        self._divider = drawable
        self.requestLayout()

    def setShowDividers(self, value):
        self._show_dividers = int(value)
        self.requestLayout()

    def setDividerPadding(self, value):
        self._divider_padding = int(value)

    def _divider_size(self):
        if self._divider is None:
            return 0
        return max(0, self._divider.getIntrinsicHeight() if self._orientation == LinearLayout.VERTICAL else self._divider.getIntrinsicWidth())

    def _has_divider_before(self, index):
        if self._divider is None:
            return False
        if index == 0:
            return bool(self._show_dividers & LinearLayout.SHOW_DIVIDER_BEGINNING)
        if index == len(self._children):
            return bool(self._show_dividers & LinearLayout.SHOW_DIVIDER_END)
        if self._show_dividers & LinearLayout.SHOW_DIVIDER_MIDDLE:
            return any(self._children[position]._visibility != View.GONE for position in range(index))
        return False

    def onMeasure(self, width_spec, height_spec):
        if self._orientation == LinearLayout.VERTICAL:
            self._measure_vertical(width_spec, height_spec)
        else:
            self._measure_horizontal(width_spec, height_spec)

    def _measure_vertical(self, width_spec, height_spec):
        total = 0
        max_width = 0
        alternative_max_width = 0
        weighted_max_width = 0
        total_weight = 0.0
        all_fill_parent = True
        match_width = False
        state = 0
        width_mode = MeasureSpec.getMode(width_spec)
        height_mode = MeasureSpec.getMode(height_spec)
        divider = self._divider_size()
        skipped = False
        for index, child in enumerate(self._children):
            if child._visibility == View.GONE:
                continue
            if self._has_divider_before(index):
                total += divider
            params = child.getLayoutParams()
            weight = getattr(params, 'weight', 0.0)
            total_weight += weight
            use_excess = params.height == 0 and weight > 0
            if height_mode == MeasureSpec.EXACTLY and use_excess:
                total = max(total, total + params.topMargin + params.bottomMargin)
                skipped = True
            else:
                if use_excess:
                    params.height = LayoutParams.WRAP_CONTENT
                used_height = total if total_weight == 0 else 0
                self.measureChildWithMargins(child, width_spec, 0, height_spec, used_height)
                child_height = child.getMeasuredHeight()
                if use_excess:
                    params.height = 0
                total = max(total, total + child_height + params.topMargin + params.bottomMargin)
            matched = False
            if width_mode != MeasureSpec.EXACTLY and params.width == LayoutParams.MATCH_PARENT:
                match_width = True
                matched = True
            margin = params.leftMargin + params.rightMargin
            measured_width = child.getMeasuredWidth() + margin
            max_width = max(max_width, measured_width)
            state = View.combineMeasuredStates(state, child.getMeasuredState())
            all_fill_parent = all_fill_parent and params.width == LayoutParams.MATCH_PARENT
            if weight > 0:
                weighted_max_width = max(weighted_max_width, margin if matched else measured_width)
            else:
                alternative_max_width = max(alternative_max_width, margin if matched else measured_width)
        if self._has_divider_before(len(self._children)):
            total += divider
        total += self.mPaddingTop + self.mPaddingBottom
        height_size = max(total, self.getSuggestedMinimumHeight())
        height_size_and_state = View.resolveSizeAndState(height_size, height_spec, 0)
        height_size = height_size_and_state & View.MEASURED_SIZE_MASK
        remaining = height_size - total
        if skipped or (remaining != 0 and total_weight > 0):
            weight_sum = self._weight_sum if self._weight_sum > 0 else total_weight
            total = 0
            for index, child in enumerate(self._children):
                if child._visibility == View.GONE:
                    continue
                if self._has_divider_before(index):
                    total += divider
                params = child.getLayoutParams()
                weight = getattr(params, 'weight', 0.0)
                if weight > 0 and weight_sum > 0:
                    share = int(weight * remaining / weight_sum)
                    remaining -= share
                    weight_sum -= weight
                    if params.height == 0 and height_mode == MeasureSpec.EXACTLY:
                        child_height = share
                    else:
                        child_height = child.getMeasuredHeight() + share
                    child_height = max(0, child_height)
                    child_width_spec = ViewGroup.getChildMeasureSpec(width_spec, self.mPaddingLeft + self.mPaddingRight + params.leftMargin + params.rightMargin, params.width)
                    child.measure(child_width_spec, MeasureSpec.makeMeasureSpec(child_height, MeasureSpec.EXACTLY))
                    state = View.combineMeasuredStates(state, child.getMeasuredState() & (View.MEASURED_STATE_MASK >> 16))
                margin = params.leftMargin + params.rightMargin
                measured_width = child.getMeasuredWidth() + margin
                max_width = max(max_width, measured_width)
                matched = width_mode != MeasureSpec.EXACTLY and params.width == LayoutParams.MATCH_PARENT
                alternative_max_width = max(alternative_max_width, margin if matched else measured_width)
                all_fill_parent = all_fill_parent and params.width == LayoutParams.MATCH_PARENT
                total = max(total, total + child.getMeasuredHeight() + params.topMargin + params.bottomMargin)
            if self._has_divider_before(len(self._children)):
                total += divider
            total += self.mPaddingTop + self.mPaddingBottom
        else:
            alternative_max_width = max(alternative_max_width, weighted_max_width)
        self._total_length = total
        if not all_fill_parent and width_mode != MeasureSpec.EXACTLY:
            max_width = alternative_max_width
        max_width += self.mPaddingLeft + self.mPaddingRight
        max_width = max(max_width, self.getSuggestedMinimumWidth())
        self.setMeasuredDimension(View.resolveSizeAndState(max_width, width_spec, state), height_size_and_state)
        if match_width:
            self._force_uniform_width(height_spec)

    def _force_uniform_width(self, height_spec):
        uniform = MeasureSpec.makeMeasureSpec(self.getMeasuredWidth(), MeasureSpec.EXACTLY)
        for child in self._children:
            if child._visibility == View.GONE:
                continue
            params = child.getLayoutParams()
            if params.width == LayoutParams.MATCH_PARENT:
                old_height = params.height
                params.height = child.getMeasuredHeight()
                self.measureChildWithMargins(child, uniform, 0, height_spec, 0)
                params.height = old_height

    def _measure_horizontal(self, width_spec, height_spec):
        total = 0
        max_height = 0
        alternative_max_height = 0
        weighted_max_height = 0
        total_weight = 0.0
        all_fill_parent = True
        match_height = False
        state = 0
        width_mode = MeasureSpec.getMode(width_spec)
        height_mode = MeasureSpec.getMode(height_spec)
        divider = self._divider_size()
        skipped = False
        for index, child in enumerate(self._children):
            if child._visibility == View.GONE:
                continue
            if self._has_divider_before(index):
                total += divider
            params = child.getLayoutParams()
            weight = getattr(params, 'weight', 0.0)
            total_weight += weight
            use_excess = params.width == 0 and weight > 0
            if width_mode == MeasureSpec.EXACTLY and use_excess:
                total += params.leftMargin + params.rightMargin
                skipped = True
            else:
                if use_excess:
                    params.width = LayoutParams.WRAP_CONTENT
                used_width = total if total_weight == 0 else 0
                self.measureChildWithMargins(child, width_spec, used_width, height_spec, 0)
                if use_excess:
                    params.width = 0
                total += child.getMeasuredWidth() + params.leftMargin + params.rightMargin
            matched = False
            if height_mode != MeasureSpec.EXACTLY and params.height == LayoutParams.MATCH_PARENT:
                match_height = True
                matched = True
            margin = params.topMargin + params.bottomMargin
            child_height = child.getMeasuredHeight() + margin
            state = View.combineMeasuredStates(state, child.getMeasuredState())
            max_height = max(max_height, child_height)
            all_fill_parent = all_fill_parent and params.height == LayoutParams.MATCH_PARENT
            if weight > 0:
                weighted_max_height = max(weighted_max_height, margin if matched else child_height)
            else:
                alternative_max_height = max(alternative_max_height, margin if matched else child_height)
        if self._has_divider_before(len(self._children)):
            total += divider
        total += self.mPaddingLeft + self.mPaddingRight
        width_size = max(total, self.getSuggestedMinimumWidth())
        width_size_and_state = View.resolveSizeAndState(width_size, width_spec, 0)
        width_size = width_size_and_state & View.MEASURED_SIZE_MASK
        remaining = width_size - total
        if skipped or (remaining != 0 and total_weight > 0):
            weight_sum = self._weight_sum if self._weight_sum > 0 else total_weight
            total = 0
            max_height = -1
            for index, child in enumerate(self._children):
                if child._visibility == View.GONE:
                    continue
                if self._has_divider_before(index):
                    total += divider
                params = child.getLayoutParams()
                weight = getattr(params, 'weight', 0.0)
                if weight > 0 and weight_sum > 0:
                    share = int(weight * remaining / weight_sum)
                    remaining -= share
                    weight_sum -= weight
                    if params.width == 0 and width_mode == MeasureSpec.EXACTLY:
                        child_width = share
                    else:
                        child_width = child.getMeasuredWidth() + share
                    child_width = max(0, child_width)
                    child_height_spec = ViewGroup.getChildMeasureSpec(height_spec, self.mPaddingTop + self.mPaddingBottom + params.topMargin + params.bottomMargin, params.height)
                    child.measure(MeasureSpec.makeMeasureSpec(child_width, MeasureSpec.EXACTLY), child_height_spec)
                    state = View.combineMeasuredStates(state, child.getMeasuredState() & View.MEASURED_STATE_MASK)
                total += child.getMeasuredWidth() + params.leftMargin + params.rightMargin
                margin = params.topMargin + params.bottomMargin
                child_height = child.getMeasuredHeight() + margin
                max_height = max(max_height, child_height)
                matched = height_mode != MeasureSpec.EXACTLY and params.height == LayoutParams.MATCH_PARENT
                alternative_max_height = max(alternative_max_height, margin if matched else child_height)
                all_fill_parent = all_fill_parent and params.height == LayoutParams.MATCH_PARENT
            if self._has_divider_before(len(self._children)):
                total += divider
            total += self.mPaddingLeft + self.mPaddingRight
        else:
            alternative_max_height = max(alternative_max_height, weighted_max_height)
        self._total_length = total
        if not all_fill_parent and height_mode != MeasureSpec.EXACTLY:
            max_height = alternative_max_height
        max_height += self.mPaddingTop + self.mPaddingBottom
        max_height = max(max_height, self.getSuggestedMinimumHeight())
        self.setMeasuredDimension(width_size_and_state | (state & View.MEASURED_STATE_MASK),
                                  View.resolveSizeAndState(max_height, height_spec, state << 16))
        if match_height:
            uniform = MeasureSpec.makeMeasureSpec(self.getMeasuredHeight(), MeasureSpec.EXACTLY)
            for child in self._children:
                if child._visibility == View.GONE:
                    continue
                params = child.getLayoutParams()
                if params.height == LayoutParams.MATCH_PARENT:
                    old_width = params.width
                    params.width = child.getMeasuredWidth()
                    self.measureChildWithMargins(child, width_spec, 0, uniform, 0)
                    params.width = old_width

    def onLayout(self, changed, left, top, right, bottom):
        if self._orientation == LinearLayout.VERTICAL:
            self._layout_vertical(left, top, right, bottom)
        else:
            self._layout_horizontal(left, top, right, bottom)

    def _layout_vertical(self, left, top, right, bottom):
        padding_left = self.mPaddingLeft
        width = right - left
        child_right = width - self.mPaddingRight
        child_space = width - padding_left - self.mPaddingRight
        major = self._gravity & Gravity.VERTICAL_GRAVITY_MASK
        minor = self._gravity & Gravity.RELATIVE_HORIZONTAL_GRAVITY_MASK
        if major == Gravity.BOTTOM:
            child_top = self.mPaddingTop + bottom - top - self._total_length
        elif major == Gravity.CENTER_VERTICAL:
            child_top = self.mPaddingTop + (bottom - top - self._total_length) // 2
        else:
            child_top = self.mPaddingTop
        divider = self._divider_size()
        for index, child in enumerate(self._children):
            if child._visibility == View.GONE:
                continue
            child_width = child.getMeasuredWidth()
            child_height = child.getMeasuredHeight()
            params = child.getLayoutParams()
            gravity = getattr(params, 'gravity', -1)
            if gravity < 0:
                gravity = minor
            horizontal = Gravity.getAbsoluteGravity(gravity, self.getLayoutDirection()) & Gravity.HORIZONTAL_GRAVITY_MASK
            if horizontal == Gravity.CENTER_HORIZONTAL:
                child_left = padding_left + (child_space - child_width) // 2 + params.leftMargin - params.rightMargin
            elif horizontal == Gravity.RIGHT:
                child_left = child_right - child_width - params.rightMargin
            else:
                child_left = padding_left + params.leftMargin
            if self._has_divider_before(index):
                child_top += divider
            child_top += params.topMargin
            child.layout(child_left, child_top, child_left + child_width, child_top + child_height)
            child_top += child_height + params.bottomMargin

    def _layout_horizontal(self, left, top, right, bottom):
        padding_top = self.mPaddingTop
        height = bottom - top
        child_bottom = height - self.mPaddingBottom
        child_space = height - padding_top - self.mPaddingBottom
        rtl = self.isLayoutRtl()
        major = Gravity.getAbsoluteGravity(self._gravity, self.getLayoutDirection()) & Gravity.HORIZONTAL_GRAVITY_MASK
        minor = self._gravity & Gravity.VERTICAL_GRAVITY_MASK
        if major == Gravity.RIGHT:
            child_left = self.mPaddingLeft + right - left - self._total_length
        elif major == Gravity.CENTER_HORIZONTAL:
            child_left = self.mPaddingLeft + (right - left - self._total_length) // 2
        else:
            child_left = self.mPaddingLeft
        divider = self._divider_size()
        indices = range(len(self._children) - 1, -1, -1) if rtl else range(len(self._children))
        for index in indices:
            child = self._children[index]
            if child._visibility == View.GONE:
                continue
            child_width = child.getMeasuredWidth()
            child_height = child.getMeasuredHeight()
            params = child.getLayoutParams()
            gravity = getattr(params, 'gravity', -1)
            if gravity < 0:
                gravity = minor
            vertical = gravity & Gravity.VERTICAL_GRAVITY_MASK
            if vertical == Gravity.CENTER_VERTICAL:
                child_top = padding_top + (child_space - child_height) // 2 + params.topMargin - params.bottomMargin
            elif vertical == Gravity.BOTTOM:
                child_top = child_bottom - child_height - params.bottomMargin
            else:
                child_top = padding_top + params.topMargin
            if self._has_divider_before(index):
                child_left += divider
            child_left += params.leftMargin
            child.layout(child_left, child_top, child_left + child_width, child_top + child_height)
            child_left += child_width + params.rightMargin

    def onDraw(self, canvas):
        if self._divider is None:
            return
        size = self._divider_size()
        for index, child in enumerate(self._children + [None]):
            if child is not None and child._visibility == View.GONE:
                continue
            if not self._has_divider_before(index):
                continue
            if self._orientation == LinearLayout.VERTICAL:
                top = (child.getTop() - child.getLayoutParams().topMargin - size) if child is not None else self.getHeight() - self.mPaddingBottom - size
                self._divider.setBounds(self.mPaddingLeft + self._divider_padding, top, self.getWidth() - self.mPaddingRight - self._divider_padding, top + size)
            else:
                left = (child.getLeft() - child.getLayoutParams().leftMargin - size) if child is not None else self.getWidth() - self.mPaddingRight - size
                self._divider.setBounds(left, self.mPaddingTop + self._divider_padding, left + size, self.getHeight() - self.mPaddingBottom - self._divider_padding)
            self._divider.draw(canvas)


@java_class('android.widget.RelativeLayout')
class RelativeLayout(ViewGroup):
    TRUE = -1
    LEFT_OF = 0
    RIGHT_OF = 1
    ABOVE = 2
    BELOW = 3
    ALIGN_BASELINE = 4
    ALIGN_LEFT = 5
    ALIGN_TOP = 6
    ALIGN_RIGHT = 7
    ALIGN_BOTTOM = 8
    ALIGN_PARENT_LEFT = 9
    ALIGN_PARENT_TOP = 10
    ALIGN_PARENT_RIGHT = 11
    ALIGN_PARENT_BOTTOM = 12
    CENTER_IN_PARENT = 13
    CENTER_HORIZONTAL = 14
    CENTER_VERTICAL = 15
    START_OF = 16
    END_OF = 17
    ALIGN_START = 18
    ALIGN_END = 19
    ALIGN_PARENT_START = 20
    ALIGN_PARENT_END = 21

    @java_class('android.widget.RelativeLayout$LayoutParams')
    class LayoutParams(MarginLayoutParams):
        def __init__(self, width=-2, height=-2):
            MarginLayoutParams.__init__(self, width, height)
            source = width if isinstance(width, LayoutParams) else None
            self._rules = dict(getattr(source, '_rules', {}))
            self.alignWithParent = False

        def addRule(self, verb, subject=-1):
            verb = int(verb)
            self._rules[{16: 0, 17: 1, 18: 5, 19: 7, 20: 9, 21: 11}.get(verb, verb)] = int(subject)

        def removeRule(self, verb):
            self._rules.pop(int(verb), None)

        def getRule(self, verb):
            return self._rules.get(int(verb), 0)

        def getRules(self):
            return [self._rules.get(index, 0) for index in range(22)]

    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        ViewGroup.__init__(self, context, attributes, style, style_resource)
        self._gravity = Gravity.START | Gravity.TOP

    def setGravity(self, gravity):
        self._gravity = int(gravity)
        self.requestLayout()

    def generateDefaultLayoutParams(self):
        return RelativeLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)

    def checkLayoutParams(self, params):
        return isinstance(params, RelativeLayout.LayoutParams)

    def generateLayoutParams(self, params):
        return RelativeLayout.LayoutParams(params)

    def _sibling(self, identifier):
        for child in self._children:
            if child.getId() == identifier:
                if child._visibility == View.GONE:
                    params = child.getLayoutParams()
                    if params.alignWithParent:
                        return None
                return child
        return None

    def _resolve(self, width, height):
        boxes = {}
        children = [child for child in self._children if child._visibility != View.GONE]
        for _ in range(len(children) + 1):
            progressed = False
            for child in children:
                if id(child) in boxes:
                    continue
                params = child.getLayoutParams()
                rules = params._rules
                dependencies = [rules[verb] for verb in (0, 1, 2, 3, 4, 5, 6, 7, 8) if verb in rules and rules[verb] not in (0, -1)]
                ready = all((self._sibling(dependency) is None) or (id(self._sibling(dependency)) in boxes) for dependency in dependencies)
                if not ready:
                    continue
                boxes[id(child)] = self._box(child, params, width, height, boxes)
                progressed = True
            if not progressed:
                break
        for child in children:
            if id(child) not in boxes:
                boxes[id(child)] = self._box(child, child.getLayoutParams(), width, height, {})
        return boxes

    def _box(self, child, params, width, height, boxes):
        rules = params._rules
        left = right = top = bottom = None
        inner_left, inner_top = self.mPaddingLeft, self.mPaddingTop
        inner_right, inner_bottom = width - self.mPaddingRight, height - self.mPaddingBottom

        def anchor(verb):
            sibling = self._sibling(rules[verb]) if verb in rules else None
            return boxes.get(id(sibling)) if sibling is not None else None
        if 0 in rules and anchor(0) is not None:
            right = anchor(0)[0] - anchor(0)[4].leftMargin - params.rightMargin
        if 1 in rules and anchor(1) is not None:
            left = anchor(1)[2] + anchor(1)[4].rightMargin + params.leftMargin
        if 5 in rules and anchor(5) is not None:
            left = anchor(5)[0] + params.leftMargin
        if 7 in rules and anchor(7) is not None:
            right = anchor(7)[2] - params.rightMargin
        if rules.get(9):
            left = inner_left + params.leftMargin
        if rules.get(11):
            right = inner_right - params.rightMargin
        if 2 in rules and anchor(2) is not None:
            bottom = anchor(2)[1] - anchor(2)[4].topMargin - params.bottomMargin
        if 3 in rules and anchor(3) is not None:
            top = anchor(3)[3] + anchor(3)[4].bottomMargin + params.topMargin
        if 6 in rules and anchor(6) is not None:
            top = anchor(6)[1] + params.topMargin
        if 4 in rules and anchor(4) is not None:
            top = anchor(4)[1] + params.topMargin
        if 8 in rules and anchor(8) is not None:
            bottom = anchor(8)[3] - params.bottomMargin
        if rules.get(10):
            top = inner_top + params.topMargin
        if rules.get(12):
            bottom = inner_bottom - params.bottomMargin
        available_width = (right if right is not None else inner_right) - (left if left is not None else inner_left)
        available_height = (bottom if bottom is not None else inner_bottom) - (top if top is not None else inner_top)
        if params.width == LayoutParams.MATCH_PARENT:
            width_spec = MeasureSpec.makeMeasureSpec(max(0, available_width - (params.leftMargin if left is None else 0) - (params.rightMargin if right is None else 0)), MeasureSpec.EXACTLY)
        elif params.width >= 0:
            width_spec = MeasureSpec.makeMeasureSpec(params.width, MeasureSpec.EXACTLY)
        elif left is not None and right is not None:
            width_spec = MeasureSpec.makeMeasureSpec(max(0, right - left), MeasureSpec.EXACTLY)
        else:
            width_spec = MeasureSpec.makeMeasureSpec(max(0, available_width - params.leftMargin - params.rightMargin), MeasureSpec.AT_MOST)
        if params.height == LayoutParams.MATCH_PARENT:
            height_spec = MeasureSpec.makeMeasureSpec(max(0, available_height - (params.topMargin if top is None else 0) - (params.bottomMargin if bottom is None else 0)), MeasureSpec.EXACTLY)
        elif params.height >= 0:
            height_spec = MeasureSpec.makeMeasureSpec(params.height, MeasureSpec.EXACTLY)
        elif top is not None and bottom is not None:
            height_spec = MeasureSpec.makeMeasureSpec(max(0, bottom - top), MeasureSpec.EXACTLY)
        else:
            height_spec = MeasureSpec.makeMeasureSpec(max(0, available_height - params.topMargin - params.bottomMargin), MeasureSpec.AT_MOST)
        child.measure(width_spec, height_spec)
        child_width, child_height = child.getMeasuredWidth(), child.getMeasuredHeight()
        if left is None and right is None:
            if rules.get(13) or rules.get(14):
                left = inner_left + (inner_right - inner_left - child_width) // 2
            else:
                left = inner_left + params.leftMargin
        if left is None:
            left = right - child_width
        right = left + child_width
        if top is None and bottom is None:
            if rules.get(13) or rules.get(15):
                top = inner_top + (inner_bottom - inner_top - child_height) // 2
            else:
                top = inner_top + params.topMargin
        if top is None:
            top = bottom - child_height
        bottom = top + child_height
        return [left, top, right, bottom, params]

    def onMeasure(self, width_spec, height_spec):
        width_mode, height_mode = MeasureSpec.getMode(width_spec), MeasureSpec.getMode(height_spec)
        width = MeasureSpec.getSize(width_spec) if width_mode != MeasureSpec.UNSPECIFIED else 100000
        height = MeasureSpec.getSize(height_spec) if height_mode != MeasureSpec.UNSPECIFIED else 100000
        boxes = self._resolve(width, height)
        max_right = self.mPaddingLeft + self.mPaddingRight
        max_bottom = self.mPaddingTop + self.mPaddingBottom
        for box in boxes.values():
            max_right = max(max_right, box[2] + box[4].rightMargin + self.mPaddingRight)
            max_bottom = max(max_bottom, box[3] + box[4].bottomMargin + self.mPaddingBottom)
        final_width = width if width_mode == MeasureSpec.EXACTLY else min(max_right, width)
        final_height = height if height_mode == MeasureSpec.EXACTLY else min(max_bottom, height)
        if width_mode != MeasureSpec.EXACTLY or height_mode != MeasureSpec.EXACTLY:
            self._boxes = self._resolve(final_width, final_height)
        else:
            self._boxes = boxes
        self.setMeasuredDimension(max(final_width, self.getSuggestedMinimumWidth()), max(final_height, self.getSuggestedMinimumHeight()))

    def onLayout(self, changed, left, top, right, bottom):
        boxes = getattr(self, '_boxes', None) or self._resolve(right - left, bottom - top)
        for child in self._children:
            if child._visibility == View.GONE:
                continue
            box = boxes.get(id(child))
            if box is not None:
                child.layout(box[0], box[1], box[2], box[3])


@java_class('android.widget.ScrollView')
class ScrollView(FrameLayout):
    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        FrameLayout.__init__(self, context, attributes, style, style_resource)
        self._fill_viewport = False
        self._horizontal = False
        self._scroll_enabled = True
        self._smooth_scrolling = True
        self._scrollbars = [False, True]
        self._scroll_listener = None
        self._syncing = False

    def setFillViewport(self, value):
        self._fill_viewport = bool(value)
        self.requestLayout()

    def isFillViewport(self):
        return self._fill_viewport

    def setSmoothScrollingEnabled(self, value):
        self._smooth_scrolling = bool(value)

    def isSmoothScrollingEnabled(self):
        return self._smooth_scrolling

    def setOnScrollChangeListener(self, listener):
        self._scroll_listener = listener

    def addView(self, child, *arguments):
        if self._children:
            raise jvm.require_class('java.lang.IllegalStateException')._python_class('ScrollView can host only one direct child')
        FrameLayout.addView(self, child, *arguments)

    def measureChild(self, child, width_spec, height_spec):
        params = child.getLayoutParams()
        if self._horizontal:
            child_width = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)
            child_height = ViewGroup.getChildMeasureSpec(height_spec, self.mPaddingTop + self.mPaddingBottom, params.height)
        else:
            child_width = ViewGroup.getChildMeasureSpec(width_spec, self.mPaddingLeft + self.mPaddingRight, params.width)
            child_height = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)
        child.measure(child_width, child_height)

    def measureChildWithMargins(self, child, width_spec, width_used, height_spec, height_used):
        params = child.getLayoutParams()
        if self._horizontal:
            child_width = MeasureSpec.makeMeasureSpec(max(0, MeasureSpec.getSize(width_spec) - width_used), MeasureSpec.UNSPECIFIED)
            child_height = ViewGroup.getChildMeasureSpec(height_spec, self.mPaddingTop + self.mPaddingBottom + params.topMargin + params.bottomMargin + height_used, params.height)
        else:
            child_width = ViewGroup.getChildMeasureSpec(width_spec, self.mPaddingLeft + self.mPaddingRight + params.leftMargin + params.rightMargin + width_used, params.width)
            child_height = MeasureSpec.makeMeasureSpec(max(0, MeasureSpec.getSize(height_spec) - height_used), MeasureSpec.UNSPECIFIED)
        child.measure(child_width, child_height)

    def onMeasure(self, width_spec, height_spec):
        FrameLayout.onMeasure(self, width_spec, height_spec)
        if not self._fill_viewport or not self._children:
            return
        child = self._children[0]
        params = child.getLayoutParams()
        if self._horizontal:
            if MeasureSpec.getMode(width_spec) == MeasureSpec.UNSPECIFIED:
                return
            width = self.getMeasuredWidth() - self.mPaddingLeft - self.mPaddingRight - params.leftMargin - params.rightMargin
            if child.getMeasuredWidth() < width:
                child.measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY),
                              ViewGroup.getChildMeasureSpec(height_spec, self.mPaddingTop + self.mPaddingBottom + params.topMargin + params.bottomMargin, params.height))
        else:
            if MeasureSpec.getMode(height_spec) == MeasureSpec.UNSPECIFIED:
                return
            height = self.getMeasuredHeight() - self.mPaddingTop - self.mPaddingBottom - params.topMargin - params.bottomMargin
            if child.getMeasuredHeight() < height:
                child.measure(ViewGroup.getChildMeasureSpec(width_spec, self.mPaddingLeft + self.mPaddingRight + params.leftMargin + params.rightMargin, params.width),
                              MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))

    def onLayout(self, changed, left, top, right, bottom):
        if self._children:
            child = self._children[0]
            params = child.getLayoutParams()
            child_left = self.mPaddingLeft + params.leftMargin
            child_top = self.mPaddingTop + params.topMargin
            child.layout(child_left, child_top, child_left + child.getMeasuredWidth(), child_top + child.getMeasuredHeight())
        native_views.properties_changed(self)

    def _create_control(self):
        scroll = uikit.cls('UIScrollView').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
        scroll.send('setBackgroundColor:', uikit.clear_color())
        scroll.send('setAlwaysBounceVertical:', self._over_scroll_mode == View.OVER_SCROLL_ALWAYS and not self._horizontal)
        scroll.send('setAlwaysBounceHorizontal:', self._over_scroll_mode == View.OVER_SCROLL_ALWAYS and self._horizontal)
        scroll.send('setDelaysContentTouches:', True)
        delegate = _scroll_delegate(self)
        self.__dict__['_scroll_delegate'] = delegate
        scroll.send('setDelegate:', delegate)
        return scroll

    def _native_content(self):
        return self.__dict__.get('_control')

    def _native_frame_changed(self):
        control = self.__dict__.get('_control')
        if control is None:
            return
        factor = uikit.screen_scale()
        control.send('setFrame:', objc.CGRect.make(0, 0, self.getWidth() / factor, self.getHeight() / factor))
        self._update_content_size()

    def _update_content_size(self):
        control = self.__dict__.get('_control')
        if control is None:
            return
        factor = uikit.screen_scale()
        if self._children:
            child = self._children[0]
            params = child.getLayoutParams()
            width = child.getRight() + params.rightMargin + self.mPaddingRight
            height = child.getBottom() + params.bottomMargin + self.mPaddingBottom
        else:
            width = height = 0
        control.send('setContentSize:', objc.CGSize(width / factor, height / factor))

    def _apply_native(self, native):
        control = self.__dict__.get('_control')
        if control is None:
            return
        control.send('setScrollEnabled:', self._scroll_enabled and self._enabled)
        control.send('setShowsVerticalScrollIndicator:', self._scrollbars[1] and not self._horizontal)
        control.send('setShowsHorizontalScrollIndicator:', self._scrollbars[0] and self._horizontal)
        mode = self._over_scroll_mode
        control.send('setBounces:', mode != View.OVER_SCROLL_NEVER)
        control.send('setAlwaysBounceVertical:', mode == View.OVER_SCROLL_ALWAYS and not self._horizontal)
        control.send('setAlwaysBounceHorizontal:', mode == View.OVER_SCROLL_ALWAYS and self._horizontal)
        self._update_content_size()

    def _native_scrolled(self, x_points, y_points):
        factor = uikit.screen_scale()
        x, y = int(round(x_points * factor)), int(round(y_points * factor))
        if (x, y) == (self.mScrollX, self.mScrollY):
            return
        old = (self.mScrollX, self.mScrollY)
        self.mScrollX, self.mScrollY = x, y
        self._syncing = True
        try:
            self.onScrollChanged(x, y, old[0], old[1])
            if self._scroll_listener is not None:
                _call_listener(self._scroll_listener, 'onScrollChange', self, x, y, old[0], old[1])
        finally:
            self._syncing = False

    def scrollTo(self, x, y):
        if self._horizontal:
            y = 0
        else:
            x = 0
        View.scrollTo(self, max(0, int(x)), max(0, int(y)))

    def smoothScrollTo(self, x, y):
        self._scroll_native(x, y, self._smooth_scrolling)

    def smoothScrollBy(self, dx, dy):
        self._scroll_native(self.mScrollX + dx, self.mScrollY + dy, self._smooth_scrolling)

    def _scroll_native(self, x, y, animated):
        control = self.__dict__.get('_control')
        if control is None:
            self.scrollTo(x, y)
            return
        factor = uikit.screen_scale()

        def apply():
            control.send('setContentOffset:animated:', objc.CGPoint(max(0, x) / factor, max(0, y) / factor), animated)
        native_views._main(apply)

    def fullScroll(self, direction):
        if direction == 130:
            content = self._children[0].getHeight() if self._children else 0
            self.smoothScrollTo(0, max(0, content - self.getHeight()))
        else:
            self.smoothScrollTo(0, 0)
        return True

    def canScrollVertically(self, direction):
        if not self._children:
            return False
        if direction < 0:
            return self.mScrollY > 0
        return self.mScrollY < self._children[0].getHeight() - self.getHeight()

    def onScrollChanged(self, left, top, old_left, old_top):
        pass


def _scroll_delegate(view):
    classes = _widget_classes()
    delegate = classes['scroll_delegate'].create()
    objc.peer(delegate).view_reference = weakref.ref(view)
    return delegate


_widget_state = {}


def _widget_classes():
    classes = _widget_state.get('classes')
    if classes is not None:
        return classes
    from onegram.objc import ObjCPeer, define, method

    @define('OGAndroidScrollDelegate', 'NSObject', ('UIScrollViewDelegate',))
    class ScrollDelegate(ObjCPeer):
        view_reference = None

        @method('v@:@')
        def scrollViewDidScroll_(self, scroll_view):
            reference = self.view_reference
            view = reference() if reference is not None else None
            if view is not None:
                offset = scroll_view.send('contentOffset')
                view._native_scrolled(offset.x, offset.y)

    @define('OGAndroidTextDelegate', 'NSObject', ('UITextFieldDelegate', 'UITextViewDelegate'))
    class TextDelegate(ObjCPeer):
        view_reference = None

        def _view(self):
            reference = self.view_reference
            return reference() if reference is not None else None

        @method('v@:@')
        def textViewDidChange_(self, text_view):
            view = self._view()
            if view is not None:
                view._native_text_changed()

        @method('v@:@')
        def editingChanged_(self, field):
            view = self._view()
            if view is not None:
                view._native_text_changed()

        @method('c@:@' if objc.encoding.POINTER_SIZE == 4 else 'B@:@')
        def textFieldShouldReturn_(self, field):
            view = self._view()
            if view is not None:
                return bool(view._native_return())
            return True

        @method('v@:@')
        def textFieldDidBeginEditing_(self, field):
            view = self._view()
            if view is not None:
                view._native_focus(True)

        @method('v@:@')
        def textFieldDidEndEditing_(self, field):
            view = self._view()
            if view is not None:
                view._native_focus(False)

        @method('v@:@')
        def textViewDidBeginEditing_(self, text_view):
            view = self._view()
            if view is not None:
                view._native_focus(True)

        @method('v@:@')
        def textViewDidEndEditing_(self, text_view):
            view = self._view()
            if view is not None:
                view._native_focus(False)

    classes = {'scroll_delegate': ScrollDelegate, 'text_delegate': TextDelegate}
    _widget_state['classes'] = classes
    return classes


@java_class('android.widget.HorizontalScrollView')
class HorizontalScrollView(ScrollView):
    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        ScrollView.__init__(self, context, attributes, style, style_resource)
        self._horizontal = True
        self._scrollbars = [True, False]

    def scrollTo(self, x, y):
        View.scrollTo(self, max(0, int(x)), 0)


jvm.register(type('NestedScrollView', (ScrollView,), {'__module__': 'androidx.core.widget'}), 'androidx.core.widget.NestedScrollView')


def _font_for(view):
    typeface = view._typeface or Typeface.DEFAULT
    if view._typeface_style:
        typeface = Typeface.create(typeface, view._typeface_style | typeface.getStyle())
    from onegram.emulation.uikit_graphics import typeface_font
    return typeface_font(typeface, view._text_size)


def _line_break_mode(view):
    ellipsize = view._ellipsize
    if ellipsize is None:
        return 0 if view._max_lines != 1 else 2
    name = ellipsize.name()
    return {'START': 3, 'MIDDLE': 5, 'END': 4, 'MARQUEE': 4}.get(name, 4)


def _text_is_rtl(text):
    import unicodedata
    for character in text or '':
        kind = unicodedata.bidirectional(character)
        if kind in ('R', 'AL'):
            return True
        if kind == 'L':
            return False
    return False


def _alignment(view):
    rtl = view.isLayoutRtl()
    alignment = view.getTextAlignment()
    if alignment == View.TEXT_ALIGNMENT_CENTER:
        return 1
    if alignment in (View.TEXT_ALIGNMENT_TEXT_START, View.TEXT_ALIGNMENT_TEXT_END):
        text_rtl = _text_is_rtl(android_text.plain(getattr(view, '_text', '')))
        start = 2 if text_rtl else 0
        return start if alignment == View.TEXT_ALIGNMENT_TEXT_START else 2 - start
    if alignment == View.TEXT_ALIGNMENT_VIEW_START:
        return 2 if rtl else 0
    if alignment == View.TEXT_ALIGNMENT_VIEW_END:
        return 0 if rtl else 2
    horizontal = Gravity.getAbsoluteGravity(view._gravity, view.getLayoutDirection()) & Gravity.HORIZONTAL_GRAVITY_MASK
    if horizontal == Gravity.CENTER_HORIZONTAL:
        return 1
    if horizontal == Gravity.RIGHT:
        return 2
    return 0


class _SpanEntry(object):
    __slots__ = ('span', 'start', 'end')

    def __init__(self, text, span):
        self.span = span
        self.start = len(android_text.compose(android_text.units(text)[:text.getSpanStart(span)]))
        self.end = len(android_text.compose(android_text.units(text)[:text.getSpanEnd(span)]))


def _span_entries(text):
    if not isinstance(text, android_text.Spanned):
        return []
    return [_SpanEntry(text, span) for span in text.getSpans(0, text.length(), android_text.object_class())]


def _apply_character_style(attributed, span, span_range, view, color):
    from onegram.emulation.uikit_graphics import typeface_font
    typeface = view._typeface or Typeface.DEFAULT
    if view._typeface_style:
        typeface = Typeface.create(typeface, view._typeface_style | typeface.getStyle())
    paint = android_text.TextPaint()
    paint.density = uikit.screen_scale()
    paint.linkColor = view._link_color
    paint.setTypeface(typeface)
    paint.setTextSize(view._text_size)
    paint.setColor(color)
    initial_color, initial_size = paint.getColor(), paint.getTextSize()
    span.updateDrawState(paint)
    if paint.getColor() != initial_color:
        attributed.send('addAttribute:value:range:', uikit.string('NSColor'), uikit.color(paint.getColor()), span_range)
    if paint.getTypeface() is not typeface or paint.getTextSize() != initial_size:
        attributed.send('addAttribute:value:range:', uikit.string('NSFont'), typeface_font(paint.getTypeface(), paint.getTextSize()), span_range)
    if paint.bgColor:
        attributed.send('addAttribute:value:range:', uikit.string('NSBackgroundColor'), uikit.color(paint.bgColor), span_range)
    if paint.isUnderlineText():
        attributed.send('addAttribute:value:range:', uikit.string('NSUnderline'), objc.to_foundation(1), span_range)
    if paint.isStrikeThruText():
        attributed.send('addAttribute:value:range:', uikit.string('NSStrikethrough'), objc.to_foundation(1), span_range)


def _attributed(text, view, color):
    if not isinstance(text, android_text.Spanned) or not _span_entries(text):
        return None
    if not uikit.at_least(6):
        return None
    plain = text.toString()
    attributed = uikit.cls('NSMutableAttributedString').send('alloc').send('initWithString:', uikit.string(plain))
    full = objc.NSRange(0, len(plain.encode('utf-16-le')) // 2)
    base_font = _font_for(view)
    attributed.send('addAttribute:value:range:', uikit.string('NSFont'), base_font, full)
    attributed.send('addAttribute:value:range:', uikit.string('NSColor'), uikit.color(color), full)

    def utf16(index):
        return len(plain[:index].encode('utf-16-le')) // 2

    for entry in _span_entries(text):
        start, end = utf16(entry.start), utf16(entry.end)
        if end <= start:
            continue
        span_range = objc.NSRange(start, end - start)
        span = entry.span
        if isinstance(span, android_text.ForegroundColorSpan):
            attributed.send('addAttribute:value:range:', uikit.string('NSColor'), uikit.color(span.color), span_range)
        elif isinstance(span, android_text.BackgroundColorSpan):
            attributed.send('addAttribute:value:range:', uikit.string('NSBackgroundColor'), uikit.color(span.color), span_range)
        elif isinstance(span, android_text.StyleSpan) and type(span).updateDrawState is android_text.StyleSpan.updateDrawState:
            bold = bool(span.style & 1)
            italic = bool(span.style & 2)
            font = uikit.system_font(uikit.px_to_pt(view._text_size), bold, italic)
            attributed.send('addAttribute:value:range:', uikit.string('NSFont'), font, span_range)
        elif isinstance(span, android_text.TypefaceSpan) and span.getFamily() == 'monospace':
            attributed.send('addAttribute:value:range:', uikit.string('NSFont'), uikit.monospace_font(uikit.px_to_pt(view._text_size)), span_range)
        elif isinstance(span, android_text.RelativeSizeSpan):
            attributed.send('addAttribute:value:range:', uikit.string('NSFont'), uikit.system_font(uikit.px_to_pt(view._text_size * span.proportion)), span_range)
        elif isinstance(span, android_text.AbsoluteSizeSpan):
            size = span.size * (uikit.screen_scale() if span.dip else 1)
            attributed.send('addAttribute:value:range:', uikit.string('NSFont'), uikit.system_font(uikit.px_to_pt(size)), span_range)
        elif isinstance(span, android_text.UnderlineSpan):
            attributed.send('addAttribute:value:range:', uikit.string('NSUnderline'), objc.to_foundation(1), span_range)
        elif isinstance(span, android_text.StrikethroughSpan):
            attributed.send('addAttribute:value:range:', uikit.string('NSStrikethrough'), objc.to_foundation(1), span_range)
        elif isinstance(span, android_text.ClickableSpan):
            attributed.send('addAttribute:value:range:', uikit.string('NSColor'), uikit.color(view._link_color), span_range)
            if isinstance(span, android_text.URLSpan):
                attributed.send('addAttribute:value:range:', uikit.string('NSUnderline'), objc.to_foundation(0), span_range)
        elif isinstance(span, android_text.CharacterStyle):
            _apply_character_style(attributed, span, span_range, view, color)
    if view._line_spacing_extra or view._line_spacing_multiplier != 1.0:
        style = uikit.cls('NSMutableParagraphStyle').send('alloc').send('init')
        style.send('setLineSpacing:', uikit.px_to_pt(view._line_spacing_extra))
        if style.responds('setLineHeightMultiple:'):
            style.send('setLineHeightMultiple:', view._line_spacing_multiplier)
        style.send('setAlignment:', _alignment(view))
        style.send('setLineBreakMode:', _line_break_mode(view))
        attributed.send('addAttribute:value:range:', uikit.string('NSParagraphStyle'), style, full)
    return attributed


@java_interface('android.widget.TextView$OnEditorActionListener')
class OnEditorActionListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onEditorAction(self, view, action, event):
        return False


@java_class('android.widget.TextView')
class TextView(View):
    OnEditorActionListener = OnEditorActionListener

    @java_class('android.widget.TextView$BufferType')
    class BufferType(JavaObject):
        def __init__(self, name):
            self._name = name

    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        View.__init__(self, context, attributes, style, style_resource)
        self._text = ''
        self._hint = None
        self._text_color = ColorStateList.valueOf(Color.BLACK)
        self._hint_color = ColorStateList.valueOf(Color.argb(255, 0x99, 0x99, 0x99))
        self._link_color = Color.argb(255, 0x2f, 0x8c, 0xd4)
        self._text_size = 14 * _scaled_density()
        self._typeface = Typeface.DEFAULT
        self._typeface_style = 0
        self._gravity = Gravity.TOP | Gravity.START
        self._max_lines = 0
        self._min_lines = 0
        self._lines = 0
        self._max_width = 0
        self._ellipsize = None
        self._single_line = False
        self._line_spacing_extra = 0.0
        self._line_spacing_multiplier = 1.0
        self._watchers = []
        self._compound = [None, None, None, None]
        self._compound_padding = 0
        self._all_caps = False
        self._selectable = False
        self._movement = None
        self._editor_listener = None
        self._ime_options = 0
        self._input_type = android_text.InputType.TYPE_CLASS_TEXT
        self._text_measure_cache = None
        self._shadow = None
        self._filters = []
        self._include_padding = True
        self._highlight_color = 0x6633b5e5
        self._links_clickable = True
        self._auto_link_mask = 0

    def _display_text(self):
        value = android_text.plain(self._text)
        return value.upper() if self._all_caps else value

    def setText(self, text, *arguments):
        if isinstance(text, int) and not isinstance(text, bool) and not isinstance(text, str):
            from onegram.emulation import android_resources
            text = android_resources.string(text)
        before = android_text.plain(self._text)
        for watcher in self._watchers:
            _call_listener(watcher, 'beforeTextChanged', before, 0, len(before), len(android_text.plain(text)))
        self._text = text if isinstance(text, android_text.SpannableStringBuilder) else ('' if text is None else str(text))
        if self._auto_link_mask:
            spannable = android_text.SpannableString(self._text)
            if android_text.Linkify.addLinks(spannable, self._auto_link_mask):
                self._text = spannable
                if self._movement is None and self._links_clickable:
                    self.setMovementMethod(android_text.LinkMovementMethod.getInstance())
        self._text_measure_cache = None
        self.requestLayout()
        native_views.properties_changed(self)
        after = android_text.plain(self._text)
        for watcher in self._watchers:
            _call_listener(watcher, 'onTextChanged', after, 0, len(before), len(after))
        for watcher in self._watchers:
            _call_listener(watcher, 'afterTextChanged', self.getEditableText())

    def append(self, text, *arguments):
        if isinstance(self._text, android_text.SpannableStringBuilder):
            builder = android_text.SpannableStringBuilder(self._text)
            builder.append(text)
            self.setText(builder)
        else:
            self.setText(self._text + android_text.plain(text) if not isinstance(text, android_text.SpannableStringBuilder) else android_text.SpannableStringBuilder(self._text) + text)

    def getText(self):
        return self._text

    def getEditableText(self):
        return android_text.Editable.Factory.getInstance().newEditable(self._text) if not isinstance(self._text, android_text.Editable) else self._text

    def length(self):
        return len(android_text.plain(self._text))

    def setHint(self, hint):
        if isinstance(hint, int) and not isinstance(hint, bool):
            from onegram.emulation import android_resources
            hint = android_resources.string(hint)
        self._hint = None if hint is None else android_text.plain(hint)
        self.requestLayout()
        native_views.properties_changed(self)

    def getHint(self):
        return self._hint

    def setTextColor(self, color):
        self._text_color = color if isinstance(color, ColorStateList) else ColorStateList.valueOf(color)
        native_views.properties_changed(self)

    def getCurrentTextColor(self):
        return self._text_color.getColorForState(self.getDrawableState(), self._text_color.getDefaultColor())

    def getTextColors(self):
        return self._text_color

    def setHintTextColor(self, color):
        self._hint_color = color if isinstance(color, ColorStateList) else ColorStateList.valueOf(color)
        native_views.properties_changed(self)

    def getCurrentHintTextColor(self):
        return self._hint_color.getDefaultColor()

    def setLinkTextColor(self, color):
        self._link_color = color.getDefaultColor() if isinstance(color, ColorStateList) else int(color)
        native_views.properties_changed(self)

    def setHighlightColor(self, color):
        self._highlight_color = int(color)
        self.__dict__['_highlight_set'] = True
        native_views.properties_changed(self)

    def getHighlightColor(self):
        return self._highlight_color

    def setTextSize(self, *arguments):
        if len(arguments) == 1:
            unit, size = 2, arguments[0]
        else:
            unit, size = arguments
        self._text_size = float(_to_px(int(unit), float(size)))
        self._text_measure_cache = None
        self.requestLayout()
        native_views.properties_changed(self)

    def getTextSize(self):
        return self._text_size

    def setTypeface(self, typeface, style=None):
        self._typeface = typeface or Typeface.DEFAULT
        self._typeface_style = int(style) if style is not None else 0
        self._text_measure_cache = None
        self.requestLayout()
        native_views.properties_changed(self)

    def getTypeface(self):
        return self._typeface

    def getPaint(self):
        from onegram.emulation.android_text_layout import TextPaint
        paint = TextPaint(1)
        paint.setTextSize(self._text_size)
        paint.setTypeface(self._typeface)
        paint.setColor(self.getCurrentTextColor())
        return paint

    def setGravity(self, gravity):
        gravity = int(gravity)
        if gravity & Gravity.RELATIVE_HORIZONTAL_GRAVITY_MASK == 0:
            gravity |= Gravity.START
        if gravity & Gravity.VERTICAL_GRAVITY_MASK == 0:
            gravity |= Gravity.TOP
        self._gravity = gravity
        native_views.properties_changed(self)
        native_views.frame_changed(self)

    def getGravity(self):
        return self._gravity

    def setMaxLines(self, lines):
        self._max_lines = int(lines)
        self._text_measure_cache = None
        self.requestLayout()
        native_views.properties_changed(self)

    def getMaxLines(self):
        return self._max_lines

    def setMinLines(self, lines):
        self._min_lines = int(lines)
        self.requestLayout()

    def setLines(self, lines):
        self._lines = int(lines)
        self._max_lines = int(lines)
        self._text_measure_cache = None
        self.requestLayout()
        native_views.properties_changed(self)

    def setSingleLine(self, single=True):
        self._single_line = bool(single)
        if single:
            self._max_lines = 1
            self._lines = 1
        else:
            self._max_lines = 0
            self._lines = 0
        self._text_measure_cache = None
        self.requestLayout()
        native_views.properties_changed(self)

    def setMaxWidth(self, width):
        self._max_width = int(width)
        self.requestLayout()

    def getMaxWidth(self):
        return self._max_width

    def setMinWidth(self, width):
        self.setMinimumWidth(width)

    def getMinWidth(self):
        return self.getMinimumWidth()

    def setMinHeight(self, height):
        self.setMinimumHeight(height)

    def getMinHeight(self):
        return self.getMinimumHeight()

    def setWidth(self, width):
        self._max_width = int(width)
        self.setMinimumWidth(width)

    def setMaxHeight(self, height):
        self._max_height = int(height)
        self.requestLayout()

    def getMaxHeight(self):
        return self.__dict__.get('_max_height', 0)

    def setHeight(self, height):
        self.setMinimumHeight(height)
        self.setMaxHeight(height)

    def setMinEms(self, ems):
        self.setMinimumWidth(int(ems * self._text_size))

    def setEms(self, ems):
        self.setWidth(int(ems * self._text_size))

    def setMaxEms(self, ems):
        self._max_width = int(ems * self._text_size)
        self.requestLayout()

    def setEllipsize(self, where):
        self._ellipsize = where
        native_views.properties_changed(self)

    def getEllipsize(self):
        return self._ellipsize

    def setLineSpacing(self, extra, multiplier):
        self._line_spacing_extra = float(extra)
        self._line_spacing_multiplier = float(multiplier)
        self._text_measure_cache = None
        self.requestLayout()
        native_views.properties_changed(self)

    def getLineHeight(self):
        font = _font_for(self)
        return int(round(float(font.send('lineHeight')) * uikit.screen_scale() * self._line_spacing_multiplier + self._line_spacing_extra)) if native_views.available() else int(self._text_size * 1.2)

    def setAllCaps(self, value):
        self._all_caps = bool(value)
        self._text_measure_cache = None
        self.requestLayout()
        native_views.properties_changed(self)

    def setIncludeFontPadding(self, value):
        self._include_padding = bool(value)

    def setShadowLayer(self, radius, dx, dy, color):
        self._shadow = (float(radius), float(dx), float(dy), int(color))
        native_views.properties_changed(self)

    def setTextIsSelectable(self, value):
        self._selectable = bool(value)
        if value:
            self.setLongClickable(True)

    def setMovementMethod(self, method):
        self._movement = method
        if method is not None:
            self.setClickable(True)

    def getMovementMethod(self):
        return self._movement

    def setLinksClickable(self, value):
        self._links_clickable = bool(value)

    def getLinksClickable(self):
        return self._links_clickable

    def setAutoLinkMask(self, mask):
        self._auto_link_mask = int(mask)

    def getAutoLinkMask(self):
        return self._auto_link_mask

    def addTextChangedListener(self, watcher):
        self._watchers.append(watcher)

    def removeTextChangedListener(self, watcher):
        if watcher in self._watchers:
            self._watchers.remove(watcher)

    def setOnEditorActionListener(self, listener):
        self._editor_listener = listener

    def onEditorAction(self, action):
        if self._editor_listener is not None:
            _call_listener(self._editor_listener, 'onEditorAction', self, action, None)

    def setImeOptions(self, options):
        self._ime_options = int(options)
        native_views.properties_changed(self)

    def getImeOptions(self):
        return self._ime_options

    def setInputType(self, input_type):
        self._input_type = int(input_type)
        native_views.properties_changed(self)

    def getInputType(self):
        return self._input_type

    def setFilters(self, filters):
        self._filters = list(filters or [])

    def getFilters(self):
        return list(self._filters)

    def setCompoundDrawablesWithIntrinsicBounds(self, left, top, right, bottom):
        from onegram.emulation import android_resources
        drawables = []
        for drawable in (left, top, right, bottom):
            if isinstance(drawable, int) and not isinstance(drawable, bool):
                drawable = android_resources.drawable(drawable) if drawable else None
            if drawable is not None:
                drawable.setBounds(0, 0, max(0, drawable.getIntrinsicWidth()), max(0, drawable.getIntrinsicHeight()))
                drawable.setCallback(self)
            drawables.append(drawable)
        self._compound = drawables
        self.requestLayout()
        native_views.properties_changed(self)

    def setCompoundDrawables(self, left, top, right, bottom):
        self._compound = [left, top, right, bottom]
        for drawable in self._compound:
            if drawable is not None:
                drawable.setCallback(self)
        self.requestLayout()
        native_views.properties_changed(self)

    def setCompoundDrawablesRelativeWithIntrinsicBounds(self, start, top, end, bottom):
        self.setCompoundDrawablesWithIntrinsicBounds(start, top, end, bottom)

    def getCompoundDrawables(self):
        return list(self._compound)

    def setCompoundDrawablePadding(self, padding):
        self._compound_padding = int(padding)
        self.requestLayout()

    def getCompoundDrawablePadding(self):
        return self._compound_padding

    def _compound_insets(self):
        left, top, right, bottom = self._compound
        inset_left = (left.getBounds().width() + self._compound_padding) if left is not None else 0
        inset_right = (right.getBounds().width() + self._compound_padding) if right is not None else 0
        inset_top = (top.getBounds().height() + self._compound_padding) if top is not None else 0
        inset_bottom = (bottom.getBounds().height() + self._compound_padding) if bottom is not None else 0
        return inset_left, inset_top, inset_right, inset_bottom

    def _measure_text(self, width_px):
        text = self._display_text()
        hint = self._hint or ''
        sample = text if text else hint
        key = (sample, width_px, self._max_lines, self._text_size, id(self._typeface), self._typeface_style, self._line_spacing_extra)
        if self._text_measure_cache is not None and self._text_measure_cache[0] == key:
            return self._text_measure_cache[1]
        if not native_views.available():
            line = self._text_size * 1.2
            count = max(1, self._lines or sample.count('\n') + 1)
            if self._max_lines:
                count = min(count, self._max_lines)
            result = (len(sample) * self._text_size * 0.55, line * count)
            self._text_measure_cache = (key, result)
            return result
        factor = uikit.screen_scale()
        font = _font_for(self)
        max_lines = self._max_lines
        width_pt = width_px / factor if width_px and width_px > 0 else 0
        width, height = uikit.text_size(sample or ' ', font, width_pt, max_lines)
        if not sample:
            width = 0
        line_height = float(font.send('lineHeight'))
        lines = max(1, int(round(height / line_height))) if line_height else 1
        height += uikit.px_to_pt(self._line_spacing_extra) * max(0, lines - 1)
        if self._lines:
            height = line_height * self._lines + uikit.px_to_pt(self._line_spacing_extra) * (self._lines - 1)
        elif self._min_lines:
            height = max(height, line_height * self._min_lines)
        result = (math.ceil(width * factor), math.ceil(height * factor))
        self._text_measure_cache = (key, result)
        return result

    def onMeasure(self, width_spec, height_spec):
        width_mode, width_size = MeasureSpec.getMode(width_spec), MeasureSpec.getSize(width_spec)
        height_mode, height_size = MeasureSpec.getMode(height_spec), MeasureSpec.getSize(height_spec)
        inset_left, inset_top, inset_right, inset_bottom = self._compound_insets()
        horizontal_padding = self.mPaddingLeft + self.mPaddingRight + inset_left + inset_right
        vertical_padding = self.mPaddingTop + self.mPaddingBottom + inset_top + inset_bottom
        if width_mode == MeasureSpec.EXACTLY:
            available = width_size - horizontal_padding
        elif width_mode == MeasureSpec.AT_MOST:
            available = width_size - horizontal_padding
        else:
            available = 0
        if self._max_width:
            available = min(available, self._max_width - horizontal_padding) if available > 0 else self._max_width - horizontal_padding
        text_width, text_height = self._measure_text(max(0, available) if available > 0 else 0)
        left, top, right, bottom = self._compound
        side_height = max((left.getBounds().height() if left is not None else 0), (right.getBounds().height() if right is not None else 0))
        if width_mode == MeasureSpec.EXACTLY:
            width = width_size
        else:
            width = text_width + horizontal_padding
            vertical_width = max((top.getBounds().width() if top is not None else 0), (bottom.getBounds().width() if bottom is not None else 0))
            width = max(width, vertical_width + self.mPaddingLeft + self.mPaddingRight)
            if self._max_width:
                width = min(width, self._max_width)
            width = max(width, self.getSuggestedMinimumWidth())
            if width_mode == MeasureSpec.AT_MOST:
                width = min(width, width_size)
        if height_mode == MeasureSpec.EXACTLY:
            height = height_size
        else:
            height = max(text_height, side_height) + vertical_padding
            if self.__dict__.get('_max_height'):
                height = min(height, self._max_height)
            height = max(height, self.getSuggestedMinimumHeight())
            if height_mode == MeasureSpec.AT_MOST:
                height = min(height, height_size)
        self.setMeasuredDimension(int(width), int(height))

    def _content_box(self):
        inset_left, inset_top, inset_right, inset_bottom = self._compound_insets()
        return (self.mPaddingLeft + inset_left, self.mPaddingTop + inset_top,
                self.getWidth() - self.mPaddingRight - inset_right, self.getHeight() - self.mPaddingBottom - inset_bottom)

    def _create_control(self):
        label = uikit.cls('UILabel').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
        label.send('setBackgroundColor:', uikit.clear_color())
        label.send('setUserInteractionEnabled:', False)
        return label

    def _apply_native(self, native):
        control = self.__dict__.get('_control')
        if control is None:
            return
        text = self._display_text()
        showing_hint = not text and bool(self._hint)
        color = self._hint_color.getDefaultColor() if showing_hint else self.getCurrentTextColor()
        attributed = None if showing_hint else _attributed(self._text if not self._all_caps else self._display_text(), self, color)
        control.send('setFont:', _font_for(self))
        control.send('setTextColor:', uikit.color(color))
        control.send('setNumberOfLines:', self._max_lines if self._max_lines else 0)
        control.send('setLineBreakMode:', _line_break_mode(self))
        control.send('setTextAlignment:', _alignment(self))
        if attributed is not None:
            control.send('setAttributedText:', attributed)
        else:
            control.send('setText:', uikit.string(self._hint if showing_hint else text))
        if self._shadow is not None:
            radius, dx, dy, shadow_color = self._shadow
            control.send('setShadowColor:', uikit.color(shadow_color))
            control.send('setShadowOffset:', objc.CGSize(uikit.px_to_pt(dx), uikit.px_to_pt(dy)))
        control.send('setEnabled:', self._enabled)
        self._native_frame_changed()

    def _native_frame_changed(self):
        control = self.__dict__.get('_control')
        if control is None:
            return
        left, top, right, bottom = self._content_box()
        width = max(0, right - left)
        height = max(0, bottom - top)
        text_height, offset = self._text_placement(width, height)
        factor = uikit.screen_scale()
        control.send('setFrame:', objc.CGRect.make(left / factor, (top + offset) / factor, width / factor, text_height / factor))

    def _layout_alignment(self):
        from onegram.emulation.android_text_layout import Alignment
        horizontal = self._gravity & Gravity.HORIZONTAL_GRAVITY_MASK
        if horizontal == Gravity.CENTER_HORIZONTAL:
            return Alignment.ALIGN_CENTER
        return Alignment.ALIGN_OPPOSITE if horizontal == Gravity.RIGHT else Alignment.ALIGN_NORMAL

    def getLayout(self):
        from onegram.emulation.android_text_static import StaticLayoutBuilder
        left, top, right, bottom = self._content_box()
        if right <= left:
            return None
        text = self._display_text() if self._all_caps else self._text
        builder = StaticLayoutBuilder.obtain(text, 0, android_text.length(text), self.getPaint(), right - left)
        builder.setAlignment(self._layout_alignment()).setLineSpacing(self._line_spacing_extra, self._line_spacing_multiplier)
        if self._max_lines:
            builder.setMaxLines(self._max_lines)
        if self._ellipsize is not None:
            builder.setEllipsize(self._ellipsize)
        return builder.build()

    def getLineCount(self):
        layout = self.getLayout()
        return layout.getLineCount() if layout is not None else 0

    def _text_placement(self, width, height):
        _, text_height = self._measure_text(width)
        text_height = min(text_height, height)
        vertical = self._gravity & Gravity.VERTICAL_GRAVITY_MASK
        if vertical == Gravity.CENTER_VERTICAL:
            return text_height, (height - text_height) // 2
        if vertical == Gravity.BOTTOM:
            return text_height, height - text_height
        return text_height, 0

    def getBaseline(self):
        inset_left, inset_top, inset_right, inset_bottom = self._compound_insets()
        top = self.mPaddingTop + inset_top
        width = max(0, self.getMeasuredWidth() - self.mPaddingLeft - self.mPaddingRight - inset_left - inset_right)
        height = max(0, self.getMeasuredHeight() - top - self.mPaddingBottom - inset_bottom)
        _, offset = self._text_placement(width, height)
        if native_views.available():
            ascent = float(_font_for(self).send('ascender')) * uikit.screen_scale()
        else:
            ascent = -self.getPaint().getFontMetrics().ascent
        return int(top + offset + math.ceil(ascent))

    def onDraw(self, canvas):
        left, top, right, bottom = self._compound
        content_left, content_top, content_right, content_bottom = self._content_box()
        center_y = (content_top + content_bottom) // 2
        center_x = (content_left + content_right) // 2
        if left is not None:
            bounds = left.getBounds()
            canvas.save()
            canvas.translate(self.mPaddingLeft, center_y - bounds.height() // 2)
            left.draw(canvas)
            canvas.restore()
        if right is not None:
            bounds = right.getBounds()
            canvas.save()
            canvas.translate(self.getWidth() - self.mPaddingRight - bounds.width(), center_y - bounds.height() // 2)
            right.draw(canvas)
            canvas.restore()
        if top is not None:
            bounds = top.getBounds()
            canvas.save()
            canvas.translate(center_x - bounds.width() // 2, self.mPaddingTop)
            top.draw(canvas)
            canvas.restore()
        if bottom is not None:
            bounds = bottom.getBounds()
            canvas.save()
            canvas.translate(center_x - bounds.width() // 2, self.getHeight() - self.mPaddingBottom - bounds.height())
            bottom.draw(canvas)
            canvas.restore()

    def onTouchEvent(self, event):
        if self._movement is not None and isinstance(self._text, android_text.SpannableStringBuilder):
            if event.getActionMasked() == MotionEvent.ACTION_UP:
                span = self._span_at(event.getX(), event.getY())
                if span is not None:
                    span.onClick(self)
                    return True
        return View.onTouchEvent(self, event)

    def _span_at(self, x, y):
        clickables = [entry for entry in _span_entries(self._text) if isinstance(entry.span, android_text.ClickableSpan)]
        if not clickables:
            return None
        control = self.__dict__.get('_control')
        index = _character_index(control, self, x, y) if control is not None else None
        if index is None:
            return clickables[0].span if len(clickables) == 1 else None
        for entry in clickables:
            if entry.start <= index < entry.end:
                return entry.span
        return None

    def drawableStateChanged(self):
        View.drawableStateChanged(self)
        if self._text_color.isStateful():
            native_views.properties_changed(self)

    def invalidateDrawable(self, drawable):
        View.invalidateDrawable(self, drawable)


def _character_index(control, view, x, y):
    if not uikit.at_least(7):
        return None
    attributed = control.send('attributedText')
    if attributed is None:
        return None
    factor = uikit.screen_scale()
    frame = control.send('frame')
    storage = uikit.cls('NSTextStorage').send('alloc').send('initWithAttributedString:', attributed)
    manager = uikit.cls('NSLayoutManager').send('alloc').send('init')
    container = uikit.cls('NSTextContainer').send('alloc').send('initWithSize:', frame.size)
    container.send('setLineFragmentPadding:', 0.0)
    container.send('setMaximumNumberOfLines:', control.send('numberOfLines'))
    container.send('setLineBreakMode:', control.send('lineBreakMode'))
    manager.send('addTextContainer:', container)
    storage.send('addLayoutManager:', manager)
    point = objc.CGPoint(x / factor - frame.origin.x, y / factor - frame.origin.y)
    index = manager.send('characterIndexForPoint:inTextContainer:fractionOfDistanceBetweenInsertionPoints:', point, container, None)
    plain = android_text.plain(view._text)
    encoded = plain.encode('utf-16-le')
    return len(encoded[:index * 2].decode('utf-16-le', 'ignore'))


@java_class('android.widget.Button')
class Button(TextView):
    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        TextView.__init__(self, context, attributes, style, style_resource)
        self._gravity = Gravity.CENTER
        self._clickable = True
        self._all_caps = True
        density = _scaled_density()
        self._minimum = [int(64 * density), int(48 * density)]
        self.mPaddingLeft = self.mPaddingRight = int(16 * density)
        self.mPaddingTop = self.mPaddingBottom = int(4 * density)


@java_class('android.widget.EditText')
class EditText(TextView):
    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        TextView.__init__(self, context, attributes, style, style_resource)
        self._text = android_text.Editable.Factory.getInstance().newEditable('')
        self._focusable = True
        self._clickable = True
        self._cursor_color = None
        self._selection = (0, 0)
        self._suppress_native = False
        density = _scaled_density()
        self.mPaddingTop = self.mPaddingBottom = int(8 * density)
        self.mPaddingLeft = self.mPaddingRight = int(4 * density)

    def _multiline(self):
        if self._single_line or self._max_lines == 1:
            return False
        if self._input_type & android_text.InputType.TYPE_TEXT_FLAG_MULTI_LINE:
            return True
        return self._max_lines != 1 and (self._max_lines > 1 or self._min_lines > 1 or self._lines > 1 or not self._single_line)

    def getText(self):
        return self._text

    def setText(self, text, *arguments):
        if not isinstance(text, android_text.Editable):
            text = android_text.Editable.Factory.getInstance().newEditable('' if text is None else text)
        TextView.setText(self, text)

    def setSelection(self, start, end=None):
        length = len(self._text)
        start = max(0, min(length, int(start)))
        end = start if end is None else max(0, min(length, int(end)))
        self._selection = (start, end)
        native_views.properties_changed(self)

    def selectAll(self):
        self.setSelection(0, len(self._text))

    def getSelectionStart(self):
        return self._selection[0]

    def getSelectionEnd(self):
        return self._selection[1]

    def setCursorColor(self, color):
        self._cursor_color = int(color)
        native_views.properties_changed(self)

    def setTextCursorDrawable(self, drawable):
        if isinstance(drawable, int) and not isinstance(drawable, bool):
            from onegram.emulation import android_resources
            drawable = android_resources.drawable(drawable) if drawable else None
        self.__dict__['_cursor_drawable'] = drawable
        if drawable is None:
            self._cursor_color = self.getCurrentTextColor()
        else:
            from onegram.emulation.uikit_graphics import average_drawable_color, background_description
            description = background_description(drawable)
            color = description.get('color') if description is not None else None
            if color is None:
                color = average_drawable_color(drawable)
            self._cursor_color = int(color)
        native_views.properties_changed(self)

    def getTextCursorDrawable(self):
        return self.__dict__.get('_cursor_drawable')

    def setBackgroundDrawable(self, drawable):
        self.setBackground(drawable)

    def _create_control(self):
        delegate = _widget_classes()['text_delegate'].create()
        objc.peer(delegate).view_reference = weakref.ref(self)
        self.__dict__['_text_delegate'] = delegate
        if self._multiline():
            control = uikit.cls('UITextView').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
            control.send('setBackgroundColor:', uikit.clear_color())
            control.send('setDelegate:', delegate)
            if control.responds('setTextContainerInset:'):
                control.send('setTextContainerInset:', objc.UIEdgeInsets(0.0, 0.0, 0.0, 0.0))
            placeholder = uikit.cls('UILabel').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
            placeholder.send('setBackgroundColor:', uikit.clear_color())
            placeholder.send('setUserInteractionEnabled:', False)
            placeholder.send('setNumberOfLines:', 0)
            control.send('addSubview:', placeholder)
            self.__dict__['_placeholder'] = placeholder
            self.__dict__['_control_multiline'] = True
        else:
            control = uikit.cls('UITextField').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
            control.send('setDelegate:', delegate)
            control.send('setBorderStyle:', 0)
            control.send('setContentVerticalAlignment:', 0)
            control.send('addTarget:action:forControlEvents:', delegate, objc.selector('editingChanged:'), 1 << 17)
            self.__dict__['_control_multiline'] = False
        return control

    def _apply_native(self, native):
        control = self.__dict__.get('_control')
        if control is None:
            return
        if self.__dict__.get('_control_multiline') != self._multiline():
            control.send('removeFromSuperview')
            self.__dict__['_control'] = None
            self.__dict__['_placeholder'] = None
            replacement = self._create_control()
            self.__dict__['_control'] = replacement
            native.send('insertSubview:atIndex:', replacement, 0)
            control = replacement
        font = _font_for(self)
        control.send('setFont:', font)
        control.send('setTextColor:', uikit.color(self.getCurrentTextColor()))
        control.send('setTextAlignment:', _alignment(self))
        current = objc.to_python(control.send('text')) or ''
        value = android_text.plain(self._text)
        if current != value:
            self._suppress_native = True
            control.send('setText:', uikit.string(value))
            self._suppress_native = False
        input_class = self._input_type & android_text.InputType.TYPE_MASK_CLASS
        variation = self._input_type & android_text.InputType.TYPE_MASK_VARIATION
        keyboard = 0
        if input_class == android_text.InputType.TYPE_CLASS_NUMBER:
            keyboard = 8 if self._input_type & android_text.InputType.TYPE_NUMBER_FLAG_DECIMAL else 4
        elif input_class == android_text.InputType.TYPE_CLASS_PHONE:
            keyboard = 5
        elif variation == android_text.InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS:
            keyboard = 7
        elif variation == android_text.InputType.TYPE_TEXT_VARIATION_URI:
            keyboard = 3
        control.send('setKeyboardType:', keyboard)
        secure = input_class == android_text.InputType.TYPE_CLASS_TEXT and variation in (0x80, 0xe0) or (input_class == android_text.InputType.TYPE_CLASS_NUMBER and variation == 0x10)
        if control.responds('setSecureTextEntry:'):
            control.send('setSecureTextEntry:', bool(secure))
        if self._input_type & android_text.InputType.TYPE_TEXT_FLAG_CAP_SENTENCES:
            capitalization = 2
        elif self._input_type & android_text.InputType.TYPE_TEXT_FLAG_CAP_WORDS:
            capitalization = 1
        elif self._input_type & android_text.InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS:
            capitalization = 3
        else:
            capitalization = 0
        control.send('setAutocapitalizationType:', capitalization)
        control.send('setAutocorrectionType:', 1 if self._input_type & android_text.InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS else 0)
        action = self._ime_options & 0xff
        control.send('setReturnKeyType:', {2: 1, 3: 6, 4: 7, 5: 4, 6: 9}.get(action, 0))
        control.send('setEnabled:' if control.responds('setEnabled:') else 'setEditable:', self._enabled)
        tint = self._cursor_color if self._cursor_color is not None else (self._highlight_color | 0xff000000 if self.__dict__.get('_highlight_set') else None)
        if tint is not None and control.responds('setTintColor:'):
            control.send('setTintColor:', uikit.color(tint))
        hint = self._hint or ''
        if self.__dict__.get('_control_multiline'):
            placeholder = self.__dict__.get('_placeholder')
            if placeholder is not None:
                placeholder.send('setFont:', font)
                placeholder.send('setTextColor:', uikit.color(self._hint_color.getDefaultColor()))
                placeholder.send('setText:', uikit.string(hint))
                placeholder.send('setHidden:', bool(value) or not hint)
        else:
            if control.responds('setAttributedPlaceholder:') and uikit.at_least(6):
                placeholder = uikit.cls('NSAttributedString').send('alloc').send('initWithString:attributes:', uikit.string(hint),
                                                                                    uikit.foundation_dictionary({'NSColor': uikit.color(self._hint_color.getDefaultColor()), 'NSFont': font}))
                control.send('setAttributedPlaceholder:', placeholder)
            else:
                control.send('setPlaceholder:', uikit.string(hint))
        self._native_frame_changed()

    def _native_frame_changed(self):
        control = self.__dict__.get('_control')
        if control is None:
            return
        left, top, right, bottom = self._content_box()
        factor = uikit.screen_scale()
        control.send('setFrame:', objc.CGRect.make(left / factor, top / factor, max(0, right - left) / factor, max(0, bottom - top) / factor))
        placeholder = self.__dict__.get('_placeholder')
        if placeholder is not None:
            width = max(0, right - left) / factor
            size = placeholder.send('sizeThatFits:', objc.CGSize(width, 10000.0))
            placeholder.send('setFrame:', objc.CGRect.make(0.0, 0.0, width, size.height))

    def _native_text_changed(self):
        if self._suppress_native:
            return
        control = self.__dict__.get('_control')
        if control is None:
            return
        value = objc.to_python(control.send('text')) or ''
        filtered = value
        for input_filter in self._filters:
            previous = android_text.plain(self._text)
            replacement = input_filter.filter(filtered, 0, len(filtered), previous, 0, len(previous))
            if replacement is not None:
                filtered = android_text.plain(replacement)
        if filtered != value:
            self._suppress_native = True
            control.send('setText:', uikit.string(filtered))
            self._suppress_native = False
        before = android_text.plain(self._text)
        for watcher in self._watchers:
            _call_listener(watcher, 'beforeTextChanged', before, 0, len(before), len(filtered))
        self._text = android_text.Editable.Factory.getInstance().newEditable(filtered)
        self._selection = (len(filtered), len(filtered))
        for watcher in self._watchers:
            _call_listener(watcher, 'onTextChanged', filtered, 0, len(before), len(filtered))
        for watcher in self._watchers:
            _call_listener(watcher, 'afterTextChanged', self._text)
        placeholder = self.__dict__.get('_placeholder')
        if placeholder is not None:
            placeholder.send('setHidden:', bool(filtered) or not self._hint)
        if self._multiline() and self.getLayoutParams() is not None and self.getLayoutParams().height == LayoutParams.WRAP_CONTENT:
            self._text_measure_cache = None
            self.requestLayout()

    def _native_return(self):
        action = self._ime_options & 0xff
        if self._editor_listener is not None:
            handled = _call_listener(self._editor_listener, 'onEditorAction', self, action or 6, None)
            if handled:
                return False
        control = self.__dict__.get('_control')
        if control is not None:
            control.send('resignFirstResponder')
        return False

    def _native_focus(self, focused):
        self._focused = bool(focused)
        if self._focus_listener is not None:
            _call_listener(self._focus_listener, 'onFocusChange', self, self._focused)

    def requestFocus(self, *arguments):
        control = self.__dict__.get('_control')
        if control is not None:
            native_views._main(lambda: control.send('becomeFirstResponder'))
            return True
        self.post(lambda: self.requestFocus())
        return True

    def clearFocus(self):
        control = self.__dict__.get('_control')
        if control is not None:
            native_views._main(lambda: control.send('resignFirstResponder'))

    def onTouchEvent(self, event):
        return View.onTouchEvent(self, event)

    def _measure_text(self, width_px):
        if not self._multiline():
            sample = android_text.plain(self._text) or self._hint or ' '
            if not native_views.available():
                return len(sample) * self._text_size * 0.55, self._text_size * 1.2
            font = _font_for(self)
            factor = uikit.screen_scale()
            width, _ = uikit.text_size(sample, font, 0, 1)
            return math.ceil(width * factor), math.ceil(float(font.send('lineHeight')) * factor + 2)
        return TextView._measure_text(self, width_px)


jvm.register(type('EditTextBoldCursor', (EditText,), {'__module__': 'org.telegram.ui.Components'}), 'org.telegram.ui.Components.EditTextBoldCursor')


@java_class('android.widget.ImageView')
class ImageView(View):
    @java_class('android.widget.ImageView$ScaleType')
    class ScaleType(JavaObject):
        def __init__(self, name, content_mode):
            self._name = name
            self.content_mode = content_mode

        def name(self):
            return self._name

    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        View.__init__(self, context, attributes, style, style_resource)
        self._drawable = None
        self._scale_type = ImageView.ScaleType.FIT_CENTER
        self._color_filter = None
        self._adjust_bounds = False
        self._max_size = [0x7fffffff, 0x7fffffff]
        self._image_alpha = 255
        self._image_matrix = None

    def setImageDrawable(self, drawable):
        if self._drawable is drawable:
            native_views.properties_changed(self)
            return
        if self._drawable is not None and self._drawable.getCallback() is self:
            self._drawable.setCallback(None)
        self._drawable = drawable
        if drawable is not None:
            drawable.setCallback(self)
        self.requestLayout()
        native_views.properties_changed(self)
        self.invalidate()

    def getDrawable(self):
        return self._drawable

    def setImageBitmap(self, bitmap):
        from onegram.emulation.android_graphics_drawable_bitmap import BitmapDrawable
        self.setImageDrawable(BitmapDrawable(None, bitmap) if bitmap is not None else None)

    def setImageResource(self, identifier):
        from onegram.emulation import android_resources
        self.setImageDrawable(android_resources.drawable(identifier) if identifier else None)

    def setImageURI(self, uri):
        from onegram.emulation.android_graphics_drawable_bitmap import BitmapDrawable
        from onegram.emulation.android_graphics_factory import BitmapFactory
        path = uri.getPath() if uri is not None else None
        self.setImageDrawable(BitmapDrawable(None, BitmapFactory.decodeFile(path)) if path else None)

    def setScaleType(self, scale_type):
        self._scale_type = scale_type
        native_views.properties_changed(self)

    def getScaleType(self):
        return self._scale_type

    def setAdjustViewBounds(self, value):
        self._adjust_bounds = bool(value)
        self.requestLayout()

    def setMaxWidth(self, width):
        self._max_size[0] = int(width)
        self.requestLayout()

    def setMaxHeight(self, height):
        self._max_size[1] = int(height)
        self.requestLayout()

    def setColorFilter(self, color_filter, mode=None):
        from onegram.emulation.android_graphics_color import PorterDuff, PorterDuffColorFilter
        if isinstance(color_filter, int) and not isinstance(color_filter, bool):
            color_filter = PorterDuffColorFilter(color_filter, mode or PorterDuff.Mode.SRC_ATOP)
        self._color_filter = color_filter
        native_views.properties_changed(self)
        self.invalidate()

    def clearColorFilter(self):
        self.setColorFilter(None)

    def getColorFilter(self):
        return self._color_filter

    def setImageAlpha(self, alpha):
        self._image_alpha = max(0, min(255, int(alpha)))
        native_views.properties_changed(self)

    def setImageMatrix(self, matrix):
        self._image_matrix = matrix
        self.invalidate()

    def setImageTintList(self, tint):
        if tint is not None:
            self.setColorFilter(tint.getDefaultColor())

    def onMeasure(self, width_spec, height_spec):
        drawable = self._drawable
        intrinsic_width = max(0, drawable.getIntrinsicWidth()) if drawable is not None else 0
        intrinsic_height = max(0, drawable.getIntrinsicHeight()) if drawable is not None else 0
        width = intrinsic_width + self.mPaddingLeft + self.mPaddingRight
        height = intrinsic_height + self.mPaddingTop + self.mPaddingBottom
        width = max(width, self.getSuggestedMinimumWidth())
        height = max(height, self.getSuggestedMinimumHeight())
        if self._adjust_bounds and intrinsic_width > 0 and intrinsic_height > 0:
            ratio = intrinsic_width / float(intrinsic_height)
            width_mode, height_mode = MeasureSpec.getMode(width_spec), MeasureSpec.getMode(height_spec)
            if width_mode == MeasureSpec.EXACTLY and height_mode != MeasureSpec.EXACTLY:
                content = MeasureSpec.getSize(width_spec) - self.mPaddingLeft - self.mPaddingRight
                height = int(content / ratio) + self.mPaddingTop + self.mPaddingBottom
            elif height_mode == MeasureSpec.EXACTLY and width_mode != MeasureSpec.EXACTLY:
                content = MeasureSpec.getSize(height_spec) - self.mPaddingTop - self.mPaddingBottom
                width = int(content * ratio) + self.mPaddingLeft + self.mPaddingRight
        width = min(width, self._max_size[0])
        height = min(height, self._max_size[1])
        self.setMeasuredDimension(View.resolveSizeAndState(width, width_spec, 0), View.resolveSizeAndState(height, height_spec, 0))

    def _native_image(self):
        drawable = self._drawable
        if drawable is None:
            return None
        from onegram.emulation.uikit_graphics import drawable_image
        return drawable_image(drawable, self._color_filter)

    def _create_control(self):
        image_view = uikit.cls('UIImageView').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
        image_view.send('setUserInteractionEnabled:', False)
        return image_view

    def _apply_native(self, native):
        control = self.__dict__.get('_control')
        if control is None:
            return
        image = self._native_image()
        control.send('setImage:', image)
        control.send('setHidden:', image is None)
        control.send('setContentMode:', self._scale_type.content_mode)
        control.send('setAlpha:', self._image_alpha / 255.0)
        if self._scale_type is ImageView.ScaleType.CENTER_INSIDE and image is not None:
            image_width, image_height = uikit.image_size_px(image)
            left, top, right, bottom = self._content_rect()
            fits = image_width <= right - left and image_height <= bottom - top
            control.send('setContentMode:', 4 if fits else 1)
        control.send('setClipsToBounds:', self._scale_type is ImageView.ScaleType.CENTER_CROP or self._scale_type is ImageView.ScaleType.CENTER)
        self._native_frame_changed()

    def _content_rect(self):
        return self.mPaddingLeft, self.mPaddingTop, self.getWidth() - self.mPaddingRight, self.getHeight() - self.mPaddingBottom

    def _native_frame_changed(self):
        control = self.__dict__.get('_control')
        if control is None:
            return
        left, top, right, bottom = self._content_rect()
        factor = uikit.screen_scale()
        control.send('setFrame:', objc.CGRect.make(left / factor, top / factor, max(0, right - left) / factor, max(0, bottom - top) / factor))

    def onDraw(self, canvas):
        drawable = self._drawable
        from onegram.emulation.android_graphics_drawable_bitmap import BitmapDrawable
        if drawable is None or isinstance(drawable, BitmapDrawable):
            return
        left, top, right, bottom = self._content_rect()
        width, height = right - left, bottom - top
        intrinsic_width, intrinsic_height = drawable.getIntrinsicWidth(), drawable.getIntrinsicHeight()
        name = self._scale_type.name()
        if intrinsic_width <= 0 or intrinsic_height <= 0 or name == 'FIT_XY':
            drawable.setBounds(0, 0, width, height)
            bounds_left, bounds_top = 0, 0
        else:
            if name in ('CENTER_CROP',):
                factor = max(width / float(intrinsic_width), height / float(intrinsic_height))
            elif name == 'CENTER':
                factor = 1.0
            elif name == 'CENTER_INSIDE':
                factor = min(1.0, width / float(intrinsic_width), height / float(intrinsic_height))
            else:
                factor = min(width / float(intrinsic_width), height / float(intrinsic_height))
            scaled_width, scaled_height = int(intrinsic_width * factor), int(intrinsic_height * factor)
            if name == 'FIT_START':
                bounds_left, bounds_top = 0, 0
            elif name == 'FIT_END':
                bounds_left, bounds_top = width - scaled_width, height - scaled_height
            else:
                bounds_left, bounds_top = (width - scaled_width) // 2, (height - scaled_height) // 2
            drawable.setBounds(0, 0, scaled_width, scaled_height)
        canvas.save()
        canvas.clipRect(left, top, right, bottom)
        canvas.translate(left + bounds_left, top + bounds_top)
        if self._color_filter is not None:
            drawable.setColorFilter(self._color_filter)
        drawable.draw(canvas)
        canvas.restore()

    def invalidateDrawable(self, drawable):
        native_views.properties_changed(self)
        self.invalidate()


ImageView.ScaleType.MATRIX = ImageView.ScaleType('MATRIX', 9)
ImageView.ScaleType.FIT_XY = ImageView.ScaleType('FIT_XY', 0)
ImageView.ScaleType.FIT_START = ImageView.ScaleType('FIT_START', 1)
ImageView.ScaleType.FIT_CENTER = ImageView.ScaleType('FIT_CENTER', 1)
ImageView.ScaleType.FIT_END = ImageView.ScaleType('FIT_END', 1)
ImageView.ScaleType.CENTER = ImageView.ScaleType('CENTER', 4)
ImageView.ScaleType.CENTER_CROP = ImageView.ScaleType('CENTER_CROP', 2)
ImageView.ScaleType.CENTER_INSIDE = ImageView.ScaleType('CENTER_INSIDE', 1)


@java_class('android.widget.ImageButton')
class ImageButton(ImageView):
    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        ImageView.__init__(self, context, attributes, style, style_resource)
        self._clickable = True
        self._focusable = True


@java_interface('android.widget.CompoundButton$OnCheckedChangeListener')
class OnCheckedChangeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onCheckedChanged(self, button, checked):
        pass


@java_class('android.widget.CompoundButton')
class CompoundButton(Button):
    OnCheckedChangeListener = OnCheckedChangeListener

    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        Button.__init__(self, context, attributes, style, style_resource)
        self._checked = False
        self._checked_listener = None
        self._all_caps = False
        self._gravity = Gravity.CENTER_VERTICAL | Gravity.START
        self._minimum = [0, 0]
        self.mPaddingLeft = self.mPaddingRight = self.mPaddingTop = self.mPaddingBottom = 0
        self._button_tint = None

    def isChecked(self):
        return self._checked

    def setChecked(self, checked):
        checked = bool(checked)
        if checked == self._checked:
            return
        self._checked = checked
        native_views.properties_changed(self)
        self.invalidate()
        if self._checked_listener is not None:
            _call_listener(self._checked_listener, 'onCheckedChanged', self, checked)

    def toggle(self):
        self.setChecked(not self._checked)

    def performClick(self):
        self.toggle()
        return Button.performClick(self) or True

    def setOnCheckedChangeListener(self, listener):
        self._checked_listener = listener

    def setButtonTintList(self, tint):
        self._button_tint = tint
        native_views.properties_changed(self)


def _accent():
    from onegram.emulation import telegram_theme
    return telegram_theme.color('checkbox')


@java_class('android.widget.CheckBox')
class CheckBox(CompoundButton):
    def _box_size(self):
        return int(20 * _scaled_density())

    def _compound_insets(self):
        return self._box_size() + int(8 * _scaled_density()) if self.length() or self._hint else self._box_size(), 0, 0, 0

    def onMeasure(self, width_spec, height_spec):
        CompoundButton.onMeasure(self, width_spec, height_spec)
        minimum_height = self._box_size() + self.mPaddingTop + self.mPaddingBottom
        if MeasureSpec.getMode(height_spec) != MeasureSpec.EXACTLY and self.getMeasuredHeight() < minimum_height:
            self.setMeasuredDimension(self.getMeasuredWidth(), minimum_height)

    def onDraw(self, canvas):
        from onegram.emulation.android_graphics_paint import Paint
        from onegram.emulation.android_graphics_geometry import Path
        from onegram.emulation.android_graphics_rect import RectF
        size = self._box_size()
        top = (self.getHeight() - size) // 2
        rect = RectF(self.mPaddingLeft + 1, top + 1, self.mPaddingLeft + size - 1, top + size - 1)
        paint = Paint(Paint.ANTI_ALIAS_FLAG)
        color = self._button_tint.getDefaultColor() if self._button_tint is not None else _accent()
        if self._checked:
            paint.setColor(color)
            canvas.drawRoundRect(rect, size * 0.15, size * 0.15, paint)
            check = Paint(Paint.ANTI_ALIAS_FLAG)
            check.setStyle(Paint.Style.STROKE)
            check.setStrokeWidth(size * 0.12)
            check.setStrokeCap(Paint.Cap.ROUND)
            check.setColor(Color.WHITE)
            path = Path()
            path.moveTo(rect.left + size * 0.25, rect.top + size * 0.52)
            path.lineTo(rect.left + size * 0.42, rect.top + size * 0.68)
            path.lineTo(rect.left + size * 0.75, rect.top + size * 0.32)
            canvas.drawPath(path, check)
        else:
            paint.setStyle(Paint.Style.STROKE)
            paint.setStrokeWidth(max(2, size // 10))
            paint.setColor(Color.argb(255, 0x8e, 0x8e, 0x93))
            canvas.drawRoundRect(rect, size * 0.15, size * 0.15, paint)


@java_class('android.widget.RadioButton')
class RadioButton(CheckBox):
    def setChecked(self, checked):
        previous = self._checked
        CheckBox.setChecked(self, checked)
        if previous != self._checked and isinstance(self.mParent, RadioGroup):
            self.mParent._child_checked(self, self._checked)

    def toggle(self):
        if not self._checked:
            self.setChecked(True)

    def onDraw(self, canvas):
        from onegram.emulation.android_graphics_paint import Paint
        size = self._box_size()
        center_x = self.mPaddingLeft + size / 2.0
        center_y = self.getHeight() / 2.0
        paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.setStyle(Paint.Style.STROKE)
        paint.setStrokeWidth(max(2, size // 10))
        color = self._button_tint.getDefaultColor() if self._button_tint is not None else _accent()
        paint.setColor(color if self._checked else Color.argb(255, 0x8e, 0x8e, 0x93))
        canvas.drawCircle(center_x, center_y, size / 2.0 - 1, paint)
        if self._checked:
            fill = Paint(Paint.ANTI_ALIAS_FLAG)
            fill.setColor(color)
            canvas.drawCircle(center_x, center_y, size * 0.28, fill)


@java_interface('android.widget.RadioGroup$OnCheckedChangeListener')
class RadioGroupCheckedChangeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onCheckedChanged(self, group, checked_id):
        pass


@java_class('android.widget.RadioGroup')
class RadioGroup(LinearLayout):
    OnCheckedChangeListener = RadioGroupCheckedChangeListener

    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        LinearLayout.__init__(self, context, attributes, style, style_resource)
        self._orientation = LinearLayout.VERTICAL
        self._checked_id = View.NO_ID
        self._checked_change_listener = None

    def _set_checked_id(self, identifier):
        if self._checked_id == identifier:
            return
        self._checked_id = identifier
        if self._checked_change_listener is not None:
            _call_listener(self._checked_change_listener, 'onCheckedChanged', self, identifier)

    def _child_checked(self, child, checked):
        identifier = child.getId()
        if checked:
            for other in self._children:
                if other is not child and isinstance(other, RadioButton) and other.isChecked():
                    CheckBox.setChecked(other, False)
            self._set_checked_id(identifier)
        elif self._checked_id == identifier:
            self._set_checked_id(View.NO_ID)

    def onViewAdded(self, child):
        if isinstance(child, RadioButton):
            if child.getId() == View.NO_ID:
                child.setId(View.generateViewId())
            if child.isChecked():
                self._child_checked(child, True)

    def onViewRemoved(self, child):
        if isinstance(child, RadioButton) and child.getId() == self._checked_id:
            self._set_checked_id(View.NO_ID)

    def check(self, identifier):
        identifier = int(identifier)
        if identifier == View.NO_ID:
            self.clearCheck()
            return
        child = self.findViewById(identifier)
        if not isinstance(child, RadioButton) or child.mParent is not self:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class(
                'RadioGroup has no direct RadioButton child with id %d' % identifier)
        child.setChecked(True)

    def clearCheck(self):
        for child in self._children:
            if isinstance(child, RadioButton) and child.isChecked():
                child.setChecked(False)
        self._set_checked_id(View.NO_ID)

    def getCheckedRadioButtonId(self):
        return self._checked_id

    def setOnCheckedChangeListener(self, listener):
        self._checked_change_listener = listener


@java_class('android.widget.Switch')
class Switch(CompoundButton):
    def _switch_size(self):
        return int(51 * _scaled_density()), int(31 * _scaled_density())

    def _compound_insets(self):
        width, _ = self._switch_size()
        return 0, 0, width + (int(8 * _scaled_density()) if self.length() else 0), 0

    def onMeasure(self, width_spec, height_spec):
        CompoundButton.onMeasure(self, width_spec, height_spec)
        width, height = self._switch_size()
        measured_height = max(self.getMeasuredHeight(), height + self.mPaddingTop + self.mPaddingBottom)
        if MeasureSpec.getMode(height_spec) == MeasureSpec.EXACTLY:
            measured_height = MeasureSpec.getSize(height_spec)
        self.setMeasuredDimension(self.getMeasuredWidth(), measured_height)

    def _create_control(self):
        container = TextView._create_control(self)
        switch = uikit.cls('UISwitch').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
        target = native_views.control_target(lambda sender: self._native_switched())
        self.__dict__['_switch_target'] = target
        switch.send('addTarget:action:forControlEvents:', target, objc.selector('controlEvent:'), 1 << 12)
        self.__dict__['_switch'] = switch
        container.send('setUserInteractionEnabled:', True)
        self.__dict__['_label'] = container
        holder = uikit.cls('UIView').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
        holder.send('addSubview:', container)
        holder.send('addSubview:', switch)
        return holder

    def _native_switched(self):
        switch = self.__dict__.get('_switch')
        if switch is None:
            return
        value = bool(switch.send('isOn'))
        if value != self._checked:
            self._checked = value
            if self._checked_listener is not None:
                _call_listener(self._checked_listener, 'onCheckedChanged', self, value)
            if self._click_listener is not None:
                _call_listener(self._click_listener, 'onClick', self)

    def _apply_native(self, native):
        holder = self.__dict__.get('_control')
        label = self.__dict__.get('_label')
        switch = self.__dict__.get('_switch')
        if holder is None or switch is None:
            return
        self.__dict__['_control'] = label
        try:
            TextView._apply_native(self, native)
        finally:
            self.__dict__['_control'] = holder
        if bool(switch.send('isOn')) != self._checked:
            switch.send('setOn:animated:', self._checked, self._attached)
        switch.send('setEnabled:', self._enabled)
        if self._button_tint is not None and switch.responds('setOnTintColor:'):
            switch.send('setOnTintColor:', uikit.color(self._button_tint.getDefaultColor()))
        self._native_frame_changed()

    def _native_frame_changed(self):
        holder = self.__dict__.get('_control')
        label = self.__dict__.get('_label')
        switch = self.__dict__.get('_switch')
        if holder is None or switch is None:
            return
        factor = uikit.screen_scale()
        holder.send('setFrame:', objc.CGRect.make(0, 0, self.getWidth() / factor, self.getHeight() / factor))
        self.__dict__['_control'] = label
        try:
            TextView._native_frame_changed(self)
        finally:
            self.__dict__['_control'] = holder
        size = switch.send('frame').size
        switch.send('setFrame:', objc.CGRect.make((self.getWidth() - self.mPaddingRight) / factor - size.width,
                                                  (self.getHeight() / factor - size.height) / 2.0, size.width, size.height))

    def onTouchEvent(self, event):
        return View.onTouchEvent(self, event)

    def performClick(self):
        self.setChecked(not self._checked)
        if self._click_listener is not None:
            _call_listener(self._click_listener, 'onClick', self)
        return True


SwitchCompat = jvm.register(type('SwitchCompat', (Switch,), {'__module__': 'androidx.appcompat.widget'}), 'androidx.appcompat.widget.SwitchCompat')


@java_class('android.widget.ProgressBar')
class ProgressBar(View):
    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        View.__init__(self, context, attributes, style, style_resource)
        horizontal = (isinstance(style, int) and style == 16842872) or (isinstance(style_resource, int) and style_resource == 16973855)
        self._indeterminate = not horizontal
        self._progress = 0
        self._max = 100
        self._tint = None

    def setIndeterminate(self, value):
        self._indeterminate = bool(value)
        native_views.properties_changed(self)

    def isIndeterminate(self):
        return self._indeterminate

    def setProgress(self, value, animate=False):
        self._progress = max(0, min(self._max, int(value)))
        native_views.properties_changed(self)

    def getProgress(self):
        return self._progress

    def setMax(self, value):
        self._max = max(1, int(value))
        native_views.properties_changed(self)

    def getMax(self):
        return self._max

    def setIndeterminateTintList(self, tint):
        self._tint = tint
        native_views.properties_changed(self)

    def setProgressTintList(self, tint):
        self._tint = tint
        native_views.properties_changed(self)

    def onMeasure(self, width_spec, height_spec):
        density = _scaled_density()
        size = int(48 * density) if self._indeterminate else int(4 * density)
        width = size if self._indeterminate else int(200 * density)
        self.setMeasuredDimension(View.resolveSizeAndState(width + self.mPaddingLeft + self.mPaddingRight, width_spec, 0),
                                  View.resolveSizeAndState(size + self.mPaddingTop + self.mPaddingBottom, height_spec, 0))

    def _create_control(self):
        holder = uikit.cls('UIView').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
        holder.send('setUserInteractionEnabled:', False)
        return holder

    def _apply_native(self, native):
        holder = self.__dict__.get('_control')
        if holder is None:
            return
        indicator = self.__dict__.get('_indicator')
        bar = self.__dict__.get('_bar')
        if self._indeterminate:
            if bar is not None:
                bar.send('removeFromSuperview')
                self.__dict__['_bar'] = None
            if indicator is None:
                indicator = uikit.cls('UIActivityIndicatorView').send('alloc').send('initWithActivityIndicatorStyle:', 2)
                holder.send('addSubview:', indicator)
                self.__dict__['_indicator'] = indicator
            if self._tint is not None and indicator.responds('setColor:'):
                indicator.send('setColor:', uikit.color(self._tint.getDefaultColor()))
            if self._visibility == View.VISIBLE:
                indicator.send('startAnimating')
            else:
                indicator.send('stopAnimating')
        else:
            if indicator is not None:
                indicator.send('removeFromSuperview')
                self.__dict__['_indicator'] = None
            if bar is None:
                bar = uikit.cls('UIProgressView').send('alloc').send('initWithProgressViewStyle:', 0)
                holder.send('addSubview:', bar)
                self.__dict__['_bar'] = bar
            bar.send('setProgress:', self._progress / float(self._max))
            if self._tint is not None and bar.responds('setProgressTintColor:'):
                bar.send('setProgressTintColor:', uikit.color(self._tint.getDefaultColor()))
        self._native_frame_changed()

    def _native_frame_changed(self):
        holder = self.__dict__.get('_control')
        if holder is None:
            return
        factor = uikit.screen_scale()
        width, height = self.getWidth() / factor, self.getHeight() / factor
        holder.send('setFrame:', objc.CGRect.make(0, 0, width, height))
        indicator = self.__dict__.get('_indicator')
        if indicator is not None:
            size = indicator.send('frame').size
            indicator.send('setFrame:', objc.CGRect.make((width - size.width) / 2.0, (height - size.height) / 2.0, size.width, size.height))
        bar = self.__dict__.get('_bar')
        if bar is not None:
            size = bar.send('frame').size
            bar.send('setFrame:', objc.CGRect.make(self.mPaddingLeft / factor, (height - size.height) / 2.0, width - (self.mPaddingLeft + self.mPaddingRight) / factor, size.height))


@java_interface('android.widget.SeekBar$OnSeekBarChangeListener')
class OnSeekBarChangeListener(JavaObject):
    def onProgressChanged(self, seek_bar, progress, from_user):
        pass

    def onStartTrackingTouch(self, seek_bar):
        pass

    def onStopTrackingTouch(self, seek_bar):
        pass


@java_class('android.widget.SeekBar')
class SeekBar(ProgressBar):
    OnSeekBarChangeListener = OnSeekBarChangeListener

    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        ProgressBar.__init__(self, context, attributes, style, style_resource)
        self._indeterminate = False
        self._seek_listener = None
        self._minimum_value = 0

    def setOnSeekBarChangeListener(self, listener):
        self._seek_listener = listener

    def setMin(self, value):
        self._minimum_value = int(value)
        native_views.properties_changed(self)

    def onMeasure(self, width_spec, height_spec):
        density = _scaled_density()
        self.setMeasuredDimension(View.resolveSizeAndState(int(200 * density), width_spec, 0),
                                  View.resolveSizeAndState(int(34 * density) + self.mPaddingTop + self.mPaddingBottom, height_spec, 0))

    def _create_control(self):
        slider = uikit.cls('UISlider').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
        target = native_views.control_target(lambda sender: self._native_changed(sender))
        self.__dict__['_slider_target'] = target
        slider.send('addTarget:action:forControlEvents:', target, objc.selector('controlEvent:'), 1 << 12)
        start = native_views.control_target(lambda sender: _call_listener(self._seek_listener, 'onStartTrackingTouch', self) if self._seek_listener else None)
        stop = native_views.control_target(lambda sender: _call_listener(self._seek_listener, 'onStopTrackingTouch', self) if self._seek_listener else None)
        self.__dict__['_slider_start'] = start
        self.__dict__['_slider_stop'] = stop
        slider.send('addTarget:action:forControlEvents:', start, objc.selector('controlEvent:'), 1 << 0)
        slider.send('addTarget:action:forControlEvents:', stop, objc.selector('controlEvent:'), (1 << 6) | (1 << 7) | (1 << 8))
        return slider

    def _native_changed(self, slider):
        value = int(round(float(slider.send('value'))))
        if value != self._progress:
            self._progress = value
            if self._seek_listener is not None:
                _call_listener(self._seek_listener, 'onProgressChanged', self, value, True)

    def _apply_native(self, native):
        slider = self.__dict__.get('_control')
        if slider is None:
            return
        slider.send('setMinimumValue:', float(self._minimum_value))
        slider.send('setMaximumValue:', float(self._max))
        slider.send('setValue:', float(self._progress))
        slider.send('setEnabled:', self._enabled)
        if self._tint is not None and slider.responds('setMinimumTrackTintColor:'):
            slider.send('setMinimumTrackTintColor:', uikit.color(self._tint.getDefaultColor()))
        self._native_frame_changed()

    def _native_frame_changed(self):
        slider = self.__dict__.get('_control')
        if slider is None:
            return
        factor = uikit.screen_scale()
        slider.send('setFrame:', objc.CGRect.make(self.mPaddingLeft / factor, self.mPaddingTop / factor,
                                                  max(0, self.getWidth() - self.mPaddingLeft - self.mPaddingRight) / factor,
                                                  max(0, self.getHeight() - self.mPaddingTop - self.mPaddingBottom) / factor))

    def setProgress(self, value, animate=False):
        ProgressBar.setProgress(self, value)
        if self._seek_listener is not None:
            _call_listener(self._seek_listener, 'onProgressChanged', self, self._progress, False)


@java_class('android.widget.Space')
class Space(View):
    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        View.__init__(self, context, attributes, style, style_resource)
        self._visibility = View.INVISIBLE

    def draw(self, canvas):
        pass


@java_class('android.widget.Toast')
class Toast(JavaObject):
    LENGTH_SHORT = 0
    LENGTH_LONG = 1

    @java_class('android.widget.Toast$Callback')
    class Callback(JavaObject):
        def onToastShown(self):
            pass

        def onToastHidden(self):
            pass

    _queue = []
    _current = None

    def __init__(self, context=None):
        self._context = context
        self._text = ''
        self._duration = Toast.LENGTH_SHORT
        self._view = None
        self._gravity = Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL
        self._offset = None
        self._margins = (0.0, 0.0)
        self._callbacks = []
        self._shown_view = None
        self._hide_token = None

    @staticmethod
    def makeText(context, text, duration):
        if isinstance(text, int) and not isinstance(text, bool):
            from onegram.emulation import android_resources
            text = android_resources.string(text)
        toast = Toast(context)
        toast._text = android_text.plain(text)
        toast._duration = int(duration)
        return toast

    def setText(self, text):
        if isinstance(text, int) and not isinstance(text, bool):
            from onegram.emulation import android_resources
            text = android_resources.string(text)
        self._text = android_text.plain(text)

    def setDuration(self, duration):
        self._duration = int(duration)

    def getDuration(self):
        return self._duration

    def setView(self, view):
        self._view = view

    def getView(self):
        return self._view

    def setGravity(self, gravity, x_offset, y_offset):
        self._gravity = int(gravity)
        self._offset = (int(x_offset), int(y_offset))

    def getGravity(self):
        return self._gravity

    def getXOffset(self):
        return self._offset[0] if self._offset is not None else 0

    def getYOffset(self):
        return self._offset[1] if self._offset is not None else _to_px(1, 64)

    def setMargin(self, horizontal, vertical):
        self._margins = (float(horizontal), float(vertical))

    def getHorizontalMargin(self):
        return self._margins[0]

    def getVerticalMargin(self):
        return self._margins[1]

    def addCallback(self, callback):
        self._callbacks.append(callback)

    def removeCallback(self, callback):
        self._callbacks = [item for item in self._callbacks if item is not callback]

    def _content(self):
        if self._view is not None:
            return self._view
        from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
        label = TextView(self._context)
        label.setText(self._text)
        label.setTextColor(0xffffffff)
        label.setTextSize(1, 14)
        label.setMaxLines(2)
        label.setGravity(Gravity.CENTER)
        horizontal, vertical = _to_px(1, 16), _to_px(1, 10)
        label.setPadding(horizontal, vertical, horizontal, vertical)
        background = GradientDrawable()
        background.setColor(0xe6323232)
        background.setCornerRadius(_to_px(1, 22))
        label.setBackground(background)
        return label

    def show(self):
        native_views.post(lambda: Toast._enqueue(self))

    @staticmethod
    def _enqueue(toast):
        if toast is Toast._current or toast in Toast._queue:
            return
        Toast._queue.append(toast)
        if Toast._current is None:
            Toast._next()

    @staticmethod
    def _next():
        if not Toast._queue:
            Toast._current = None
            return
        toast = Toast._queue.pop(0)
        Toast._current = toast
        toast._present()

    def _present(self):
        from onegram.emulation.android_view_extra import WindowManager
        view = self._content()
        params = WindowManager.LayoutParams(-2, -2, WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                                            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE | WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE, -3)
        top, left, bottom, right = native_views.safe_area_px()
        width, height = native_views.screen_size_px()
        params.gravity = self._gravity
        params.x = self.getXOffset() + int(self._margins[0] * width)
        vertical = self._gravity & Gravity.VERTICAL_GRAVITY_MASK
        inset = bottom if vertical == Gravity.BOTTOM else (top if vertical == Gravity.TOP else 0)
        params.y = self.getYOffset() + inset + int(self._margins[1] * height)
        maximum = width - _to_px(1, 32)
        if self._view is None:
            view.setMaxWidth(maximum)
        view.setAlpha(0.0)
        WindowManager().addView(view, params)
        self._shown_view = view
        view.animate().alpha(1.0).setDuration(200).start()
        for callback in list(self._callbacks):
            _call_listener(callback, 'onToastShown')
        token = object()
        self._hide_token = token
        delay = 3.5 if self._duration == Toast.LENGTH_LONG else 2.0
        native_views.post(lambda: self._hide(token), delay)

    def _hide(self, token):
        if self._hide_token is not token:
            return
        self._hide_token = None
        view = self._shown_view
        if view is None:
            return

        def removed():
            from onegram.emulation.android_view_extra import WindowManager
            if self._shown_view is view:
                self._shown_view = None
                WindowManager().removeView(view)
                for callback in list(self._callbacks):
                    _call_listener(callback, 'onToastHidden')
                if Toast._current is self:
                    Toast._next()
        view.animate().alpha(0.0).setDuration(200).withEndAction(removed).start()

    def cancel(self):
        def apply():
            if self in Toast._queue:
                Toast._queue.remove(self)
                return
            if self._hide_token is not None:
                self._hide(self._hide_token)
        native_views.post(apply)


@java_class('android.widget.AbsoluteLayout')
class AbsoluteLayout(ViewGroup):
    @java_class('android.widget.AbsoluteLayout$LayoutParams')
    class LayoutParams(LayoutParams):
        def __init__(self, width=-2, height=-2, x=0, y=0):
            LayoutParams.__init__(self, width, height)
            self.x = int(x)
            self.y = int(y)

    def onMeasure(self, width_spec, height_spec):
        self.measureChildren(width_spec, height_spec)
        width = 0
        height = 0
        for child in self._children:
            if child.getVisibility() != View.GONE:
                params = child.getLayoutParams()
                width = max(width, params.x + child.getMeasuredWidth())
                height = max(height, params.y + child.getMeasuredHeight())
        width = max(width + self.mPaddingLeft + self.mPaddingRight, self.getSuggestedMinimumWidth())
        height = max(height + self.mPaddingTop + self.mPaddingBottom, self.getSuggestedMinimumHeight())
        self.setMeasuredDimension(View.resolveSizeAndState(width, width_spec, 0), View.resolveSizeAndState(height, height_spec, 0))

    def onLayout(self, changed, left, top, right, bottom):
        for child in self._children:
            if child.getVisibility() != View.GONE:
                params = child.getLayoutParams()
                child_left = self.mPaddingLeft + params.x
                child_top = self.mPaddingTop + params.y
                child.layout(child_left, child_top, child_left + child.getMeasuredWidth(), child_top + child.getMeasuredHeight())

    def generateDefaultLayoutParams(self):
        return AbsoluteLayout.LayoutParams(-2, -2, 0, 0)

    def generateLayoutParams(self, params):
        return AbsoluteLayout.LayoutParams(params)

    def checkLayoutParams(self, params):
        return isinstance(params, AbsoluteLayout.LayoutParams)

    def shouldDelayChildPressedState(self):
        return False
