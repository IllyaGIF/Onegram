from onegram import jcollections
from onegram.emulation.android_graphics_rect import Rect
from onegram.emulation.android_view_config import Gravity, MeasureSpec
from onegram.emulation.android_view_group import LayoutParams as GroupLayoutParams, MarginLayoutParams, ViewGroup, _attribute, _is_context
from onegram.emulation.android_view_view import View, _java_div
from onegram.jvm import java_class


def _exc(name, message=None):
    return jcollections._exc(name, message)


_GRAVITY_FLAGS = {'top': 0x30, 'bottom': 0x50, 'left': 0x03, 'right': 0x05, 'center_vertical': 0x10, 'fill_vertical': 0x70,
                  'center_horizontal': 0x01, 'fill_horizontal': 0x07, 'center': 0x11, 'fill': 0x77, 'clip_vertical': 0x80,
                  'clip_horizontal': 0x08, 'start': 0x00800003, 'end': 0x00800005}


def parse_gravity(value, default):
    if value is None:
        return default
    text = value.strip()
    try:
        return int(text, 0)
    except ValueError:
        result = 0
        for name in text.split('|'):
            flag = _GRAVITY_FLAGS.get(name.strip())
            if flag is None:
                raise _exc('java.lang.NumberFormatException', 'Invalid gravity flag: ' + name.strip())
            result |= flag
        return result


@java_class('android.widget.FrameLayout$LayoutParams')
class FrameLayoutParams(MarginLayoutParams):
    UNSPECIFIED_GRAVITY = -1

    def __init__(self, *arguments):
        if len(arguments) == 2 and _is_context(arguments[0]):
            MarginLayoutParams.__init__(self, *arguments)
            self.gravity = parse_gravity(_attribute(arguments[1], 'layout_gravity'), FrameLayoutParams.UNSPECIFIED_GRAVITY) \
                if arguments[1] is not None else FrameLayoutParams.UNSPECIFIED_GRAVITY
            return
        if len(arguments) == 3:
            MarginLayoutParams.__init__(self, arguments[0], arguments[1])
            self.gravity = int(arguments[2])
            return
        MarginLayoutParams.__init__(self, *arguments)
        if len(arguments) == 1 and isinstance(arguments[0], FrameLayoutParams):
            self.gravity = arguments[0].gravity
        else:
            self.gravity = FrameLayoutParams.UNSPECIFIED_GRAVITY


@java_class('android.widget.FrameLayout')
class FrameLayout(ViewGroup):
    DEFAULT_CHILD_GRAVITY = Gravity.TOP | Gravity.START
    LayoutParams = FrameLayoutParams

    def __init__(self, context, *arguments):
        ViewGroup.__init__(self, context, *arguments)
        self.mMeasureAllChildren = False
        self.mForegroundPaddingLeft = 0
        self.mForegroundPaddingTop = 0
        self.mForegroundPaddingRight = 0
        self.mForegroundPaddingBottom = 0
        self.mMatchParentChildren = []
        if arguments and arguments[0] is not None:
            value = _attribute(arguments[0], 'measureAllChildren')
            if value is not None and value.strip().lower() == 'true':
                self.setMeasureAllChildren(True)

    def setForegroundGravity(self, foreground_gravity):
        if self.getForegroundGravity() != foreground_gravity:
            ViewGroup.setForegroundGravity(self, foreground_gravity)
            foreground = self.getForeground()
            if self.getForegroundGravity() == Gravity.FILL and foreground is not None:
                padding = Rect()
                if foreground.getPadding(padding):
                    self.mForegroundPaddingLeft = padding.left
                    self.mForegroundPaddingTop = padding.top
                    self.mForegroundPaddingRight = padding.right
                    self.mForegroundPaddingBottom = padding.bottom
            else:
                self.mForegroundPaddingLeft = 0
                self.mForegroundPaddingTop = 0
                self.mForegroundPaddingRight = 0
                self.mForegroundPaddingBottom = 0
            self.requestLayout()

    def generateDefaultLayoutParams(self):
        return FrameLayoutParams(GroupLayoutParams.MATCH_PARENT, GroupLayoutParams.MATCH_PARENT)

    def _get_padding_left_with_foreground(self):
        if self.isForegroundInsidePadding():
            return max(self.mPaddingLeft, self.mForegroundPaddingLeft)
        return self.mPaddingLeft + self.mForegroundPaddingLeft

    def _get_padding_right_with_foreground(self):
        if self.isForegroundInsidePadding():
            return max(self.mPaddingRight, self.mForegroundPaddingRight)
        return self.mPaddingRight + self.mForegroundPaddingRight

    def _get_padding_top_with_foreground(self):
        if self.isForegroundInsidePadding():
            return max(self.mPaddingTop, self.mForegroundPaddingTop)
        return self.mPaddingTop + self.mForegroundPaddingTop

    def _get_padding_bottom_with_foreground(self):
        if self.isForegroundInsidePadding():
            return max(self.mPaddingBottom, self.mForegroundPaddingBottom)
        return self.mPaddingBottom + self.mForegroundPaddingBottom

    def onMeasure(self, width_measure_spec, height_measure_spec):
        count = self.getChildCount()
        measure_match_parent_children = MeasureSpec.getMode(width_measure_spec) != MeasureSpec.EXACTLY \
            or MeasureSpec.getMode(height_measure_spec) != MeasureSpec.EXACTLY
        self.mMatchParentChildren = []
        max_height = 0
        max_width = 0
        child_state = 0
        for index in range(count):
            child = self.getChildAt(index)
            if self.mMeasureAllChildren or child.getVisibility() != View.GONE:
                self.measureChildWithMargins(child, width_measure_spec, 0, height_measure_spec, 0)
                params = child.getLayoutParams()
                max_width = max(max_width, child.getMeasuredWidth() + params.leftMargin + params.rightMargin)
                max_height = max(max_height, child.getMeasuredHeight() + params.topMargin + params.bottomMargin)
                child_state = View.combineMeasuredStates(child_state, child.getMeasuredState())
                if measure_match_parent_children and (params.width == GroupLayoutParams.MATCH_PARENT or params.height == GroupLayoutParams.MATCH_PARENT):
                    self.mMatchParentChildren.append(child)
        max_width += self._get_padding_left_with_foreground() + self._get_padding_right_with_foreground()
        max_height += self._get_padding_top_with_foreground() + self._get_padding_bottom_with_foreground()
        max_height = max(max_height, self.getSuggestedMinimumHeight())
        max_width = max(max_width, self.getSuggestedMinimumWidth())
        drawable = self.getForeground()
        if drawable is not None:
            max_height = max(max_height, drawable.getMinimumHeight())
            max_width = max(max_width, drawable.getMinimumWidth())
        self.setMeasuredDimension(View.resolveSizeAndState(max_width, width_measure_spec, child_state),
                                  View.resolveSizeAndState(max_height, height_measure_spec, child_state << View.MEASURED_HEIGHT_STATE_SHIFT))
        if len(self.mMatchParentChildren) > 1:
            for child in self.mMatchParentChildren:
                params = child.getLayoutParams()
                if params.width == GroupLayoutParams.MATCH_PARENT:
                    width = max(0, self.getMeasuredWidth() - self._get_padding_left_with_foreground() - self._get_padding_right_with_foreground()
                                - params.leftMargin - params.rightMargin)
                    child_width_measure_spec = MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY)
                else:
                    child_width_measure_spec = ViewGroup.getChildMeasureSpec(
                        width_measure_spec, self._get_padding_left_with_foreground() + self._get_padding_right_with_foreground()
                        + params.leftMargin + params.rightMargin, params.width)
                if params.height == GroupLayoutParams.MATCH_PARENT:
                    height = max(0, self.getMeasuredHeight() - self._get_padding_top_with_foreground() - self._get_padding_bottom_with_foreground()
                                 - params.topMargin - params.bottomMargin)
                    child_height_measure_spec = MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY)
                else:
                    child_height_measure_spec = ViewGroup.getChildMeasureSpec(
                        height_measure_spec, self._get_padding_top_with_foreground() + self._get_padding_bottom_with_foreground()
                        + params.topMargin + params.bottomMargin, params.height)
                child.measure(child_width_measure_spec, child_height_measure_spec)

    def onLayout(self, changed, left, top, right, bottom):
        self._layout_children(left, top, right, bottom, False)

    def _layout_children(self, left, top, right, bottom, force_left_gravity):
        parent_left = self._get_padding_left_with_foreground()
        parent_right = right - left - self._get_padding_right_with_foreground()
        parent_top = self._get_padding_top_with_foreground()
        parent_bottom = bottom - top - self._get_padding_bottom_with_foreground()
        for index in range(self.getChildCount()):
            child = self.getChildAt(index)
            if child.getVisibility() == View.GONE:
                continue
            params = child.getLayoutParams()
            width = child.getMeasuredWidth()
            height = child.getMeasuredHeight()
            gravity = params.gravity
            if gravity == -1:
                gravity = FrameLayout.DEFAULT_CHILD_GRAVITY
            absolute_gravity = Gravity.getAbsoluteGravity(gravity, self.getLayoutDirection())
            vertical_gravity = gravity & Gravity.VERTICAL_GRAVITY_MASK
            horizontal = absolute_gravity & Gravity.HORIZONTAL_GRAVITY_MASK
            if horizontal == Gravity.CENTER_HORIZONTAL:
                child_left = parent_left + _java_div(parent_right - parent_left - width, 2) + params.leftMargin - params.rightMargin
            elif horizontal == Gravity.RIGHT and not force_left_gravity:
                child_left = parent_right - width - params.rightMargin
            else:
                child_left = parent_left + params.leftMargin
            if vertical_gravity == Gravity.CENTER_VERTICAL:
                child_top = parent_top + _java_div(parent_bottom - parent_top - height, 2) + params.topMargin - params.bottomMargin
            elif vertical_gravity == Gravity.BOTTOM:
                child_top = parent_bottom - height - params.bottomMargin
            else:
                child_top = parent_top + params.topMargin
            child.layout(child_left, child_top, child_left + width, child_top + height)

    def setMeasureAllChildren(self, measure_all):
        self.mMeasureAllChildren = bool(measure_all)

    def getConsiderGoneChildrenWhenMeasuring(self):
        return self.getMeasureAllChildren()

    def getMeasureAllChildren(self):
        return self.mMeasureAllChildren

    def generateLayoutParams(self, value):
        if isinstance(value, GroupLayoutParams):
            if View.sPreserveMarginParamsInLayoutParamConversion and isinstance(value, MarginLayoutParams):
                return FrameLayoutParams(value)
            return FrameLayoutParams(value.width, value.height) if isinstance(value, MarginLayoutParams) else FrameLayoutParams(value)
        return FrameLayoutParams(self.getContext(), value)

    def shouldDelayChildPressedState(self):
        return False

    def checkLayoutParams(self, params):
        return isinstance(params, FrameLayoutParams)

    def getAccessibilityClassName(self):
        return 'android.widget.FrameLayout'
