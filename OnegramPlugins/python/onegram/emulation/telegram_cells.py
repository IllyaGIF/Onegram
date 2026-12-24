from onegram.emulation import android_resources
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_text_typeface import Typeface
from onegram.emulation.android_text import TextUtils
from onegram.emulation.android_view import Gravity, MeasureSpec, MotionEvent, View
from onegram.emulation.android_widget import CheckBox, FrameLayout, ImageView, LinearLayout, RadioButton, Switch, TextView
from onegram.emulation.telegram_components import LayoutHelper
from onegram.emulation.telegram_theme import Theme, color_by_name
from onegram.emulation.telegram_theme import key_name as theme_key_name
from onegram.jvm import java_class, signature


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


def _rtl():
    from onegram.emulation import telegram_locale
    return telegram_locale.is_rtl()


def _start():
    return Gravity.RIGHT if _rtl() else Gravity.LEFT


def _end():
    return Gravity.LEFT if _rtl() else Gravity.RIGHT


def _themed(provider, name):
    if provider is not None and hasattr(provider, 'getColor'):
        key = getattr(Theme, 'key_' + name, None)
        if key is not None:
            value = provider.getColor(key)
            if value is not None:
                return value
    return color_by_name(name)


def _text(value):
    if isinstance(value, int) and not isinstance(value, bool):
        return android_resources.string(value)
    return value


class _DividerMixin(object):
    def _init_divider(self):
        self.needDivider = False
        self._divider_inset = 20
        self.setWillNotDraw(False)

    def setDivider(self, divider):
        self.needDivider = bool(divider)
        self.setWillNotDraw(not self.needDivider)
        self.invalidate()

    def setNeedDivider(self, divider):
        self.setDivider(divider)

    def _draw_divider(self, canvas):
        if not self.needDivider:
            return
        inset = _dp(self._divider_inset)
        left, right = (0, self.getMeasuredWidth() - inset) if _rtl() else (inset, self.getMeasuredWidth())
        canvas.drawLine(float(left), float(self.getMeasuredHeight() - 1), float(right), float(self.getMeasuredHeight() - 1), Theme.dividerPaint)


@java_class('org.telegram.ui.Cells.HeaderCell')
class HeaderCell(FrameLayout):
    def __init__(self, context, *arguments):
        FrameLayout.__init__(self, context)
        color_key, padding, top, bottom, provider = 'windowBackgroundWhiteBlueHeader', 20, 7, 0, None
        values = [argument for argument in arguments if isinstance(argument, int) and not isinstance(argument, bool)]
        provider = next((argument for argument in arguments if argument is not None and hasattr(argument, 'getColor')), None)
        if len(values) == 1:
            padding = values[0]
        elif len(values) >= 3:
            color_key = theme_key_name(values[0]) or color_key
            padding, top = values[1], values[2]
            if len(values) >= 4:
                bottom = values[3]
        self.resourcesProvider = provider
        self._height = 40
        self._top = top
        self.textView = TextView(context)
        self.textView.setTextSize(1, 14)
        self.textView.setTypeface(Typeface.DEFAULT_BOLD)
        self.textView.setEllipsize(TextUtils.TruncateAt.END)
        self.textView.setGravity(_start() | Gravity.CENTER_VERTICAL)
        self.textView.setMinHeight(_dp(self._height - top))
        self.textView.setTextColor(_themed(provider, color_key))
        self.addView(self.textView, LayoutHelper.createFrame(-1, -1, _start() | Gravity.TOP, padding, top, padding, bottom))

    def setHeight(self, value):
        self._height = int(value)
        self.textView.setMinHeight(_dp(self._height - self._top))
        self.requestLayout()

    def setTopMargin(self, value):
        params = self.textView.getLayoutParams()
        params.topMargin = _dp(value)
        self.textView.setLayoutParams(params)

    def setBottomMargin(self, value):
        params = self.textView.getLayoutParams()
        params.bottomMargin = _dp(value)
        self.textView.setLayoutParams(params)

    def setText(self, text, *arguments):
        self.textView.setText(_text(text))

    def setTextColor(self, color):
        self.textView.setTextColor(int(color))

    def setTextSize(self, size):
        self.textView.setTextSize(1, float(size))

    def getTextView(self):
        return self.textView

    def onMeasure(self, width_spec, height_spec):
        FrameLayout.onMeasure(self, MeasureSpec.makeMeasureSpec(MeasureSpec.getSize(width_spec), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))


@java_class('org.telegram.ui.Cells.ShadowSectionCell')
class ShadowSectionCell(View):
    def __init__(self, context, *arguments):
        View.__init__(self, context)
        values = [argument for argument in arguments if isinstance(argument, int) and not isinstance(argument, bool)]
        self._size = values[0] if values else 12
        self.setBackgroundColor(color_by_name('windowBackgroundGray'))
        self._top = True
        self._bottom = True
        self.setWillNotDraw(False)

    def setSize(self, size):
        self._size = int(size)
        self.requestLayout()

    def setTopBottom(self, top, bottom):
        self._top, self._bottom = bool(top), bool(bottom)
        self.invalidate()

    def onDraw(self, canvas):
        paint = Paint()
        paint.setColor(color_by_name('windowBackgroundGrayShadow'))
        if self._top:
            canvas.drawRect(0.0, 0.0, float(self.getWidth()), 1.0, paint)
        if self._bottom:
            canvas.drawRect(0.0, float(self.getHeight() - 1), float(self.getWidth()), float(self.getHeight()), paint)

    def onMeasure(self, width_spec, height_spec):
        self.setMeasuredDimension(MeasureSpec.getSize(width_spec), _dp(self._size))


@java_class('org.telegram.ui.Cells.TextInfoPrivacyCell')
class TextInfoPrivacyCell(FrameLayout):
    def __init__(self, context, *arguments):
        FrameLayout.__init__(self, context)
        values = [argument for argument in arguments if isinstance(argument, int) and not isinstance(argument, bool)]
        padding = values[0] if values else 21
        self._fixed = 0
        self.textView = TextView(context)
        self.textView.setTextSize(1, 14)
        self.textView.setGravity(_start())
        self.textView.setPadding(0, _dp(10), 0, _dp(17))
        self.textView.setTextColor(color_by_name('windowBackgroundWhiteGrayText4'))
        self.textView.setLinkTextColor(color_by_name('windowBackgroundWhiteLinkText'))
        self.textView.setMovementMethod(_link_movement())
        self.addView(self.textView, LayoutHelper.createFrame(-1, -2, _start() | Gravity.TOP, padding, 0, padding, 0))
        self.setBackgroundColor(color_by_name('windowBackgroundGray'))

    def setText(self, text):
        self.textView.setText(_text(text))
        self.textView.setVisibility(View.GONE if not text else View.VISIBLE)

    def getText(self):
        return self.textView.getText()

    def getTextView(self):
        return self.textView

    def setTextColor(self, color):
        self.textView.setTextColor(int(color))

    def setTextColorByKey(self, key):
        self.textView.setTextColor(Theme.getColor(key))

    def setTextGravity(self, gravity):
        self.textView.setGravity(int(gravity))

    def setTopPadding(self, value):
        self.textView.setPadding(0, _dp(value), 0, self.textView.getPaddingBottom())

    def setBottomPadding(self, value):
        self.textView.setPadding(0, self.textView.getPaddingTop(), 0, _dp(value))

    def setFixedSize(self, size):
        self._fixed = int(size)
        self.requestLayout()

    def onMeasure(self, width_spec, height_spec):
        width = MeasureSpec.makeMeasureSpec(MeasureSpec.getSize(width_spec), MeasureSpec.EXACTLY)
        if self._fixed:
            FrameLayout.onMeasure(self, width, MeasureSpec.makeMeasureSpec(_dp(self._fixed), MeasureSpec.EXACTLY))
        else:
            FrameLayout.onMeasure(self, width, MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))


def _link_movement():
    from onegram.emulation.android_text import LinkMovementMethod
    return LinkMovementMethod.getInstance()


@java_class('org.telegram.ui.Cells.TextCheckCell')
class TextCheckCell(FrameLayout, _DividerMixin):
    def __init__(self, context, *arguments):
        FrameLayout.__init__(self, context)
        self._init_divider()
        values = [argument for argument in arguments if isinstance(argument, int) and not isinstance(argument, bool)]
        self._padding = values[0] if values else 21
        self._height = 50
        self.resourcesProvider = next((argument for argument in arguments if argument is not None and hasattr(argument, 'getColor')), None)
        self.textView = TextView(context)
        self.textView.setTextColor(_themed(self.resourcesProvider, 'windowBackgroundWhiteBlackText'))
        self.textView.setTextSize(1, 16)
        self.textView.setLines(1)
        self.textView.setMaxLines(1)
        self.textView.setSingleLine(True)
        self.textView.setGravity(_start() | Gravity.CENTER_VERTICAL)
        self.addView(self.textView, LayoutHelper.createFrame(-1, -1, _start() | Gravity.TOP, 70 if _rtl() else self._padding, 0, self._padding if _rtl() else 70, 0))
        self.valueTextView = TextView(context)
        self.valueTextView.setTextColor(_themed(self.resourcesProvider, 'windowBackgroundWhiteGrayText2'))
        self.valueTextView.setTextSize(1, 13)
        self.valueTextView.setGravity(_start())
        self.valueTextView.setLines(1)
        self.valueTextView.setMaxLines(1)
        self.valueTextView.setSingleLine(True)
        self.valueTextView.setPadding(0, 0, 0, 0)
        self.valueTextView.setVisibility(View.GONE)
        self.addView(self.valueTextView, LayoutHelper.createFrame(-2, -2, _start() | Gravity.TOP, 70 if _rtl() else self._padding, 35, self._padding if _rtl() else 70, 0))
        self.checkBox = Switch(context)
        self.checkBox.setClickable(False)
        self.addView(self.checkBox, LayoutHelper.createFrame(51, 31, _end() | Gravity.CENTER_VERTICAL, 22, 0, 22, 0))
        self.setClipChildren(False)

    def onMeasure(self, width_spec, height_spec):
        width = MeasureSpec.makeMeasureSpec(MeasureSpec.getSize(width_spec), MeasureSpec.EXACTLY)
        multiline = self.valueTextView.getVisibility() == View.VISIBLE and self.valueTextView.getMaxLines() != 1
        if multiline:
            FrameLayout.onMeasure(self, width, MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))
        else:
            height = _dp(64 if self.valueTextView.getVisibility() == View.VISIBLE else self._height) + (1 if self.needDivider else 0)
            FrameLayout.onMeasure(self, width, MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))

    def setHeight(self, value):
        self._height = int(value)
        self.requestLayout()

    def setTextAndCheck(self, text, checked, divider):
        self.textView.setText(_text(text))
        self.checkBox.setChecked(bool(checked))
        self.valueTextView.setVisibility(View.GONE)
        params = self.textView.getLayoutParams()
        params.height = -1
        params.topMargin = 0
        self.textView.setLayoutParams(params)
        self.setDivider(divider)

    def setTextAndValueAndCheck(self, text, value, checked, multiline, divider):
        self.textView.setText(_text(text))
        self.valueTextView.setText(_text(value))
        self.checkBox.setChecked(bool(checked))
        self.valueTextView.setVisibility(View.VISIBLE)
        if multiline:
            self.valueTextView.setLines(0)
            self.valueTextView.setMaxLines(0)
            self.valueTextView.setSingleLine(False)
            self.valueTextView.setPadding(0, 0, 0, _dp(11))
        else:
            self.valueTextView.setLines(1)
            self.valueTextView.setMaxLines(1)
            self.valueTextView.setSingleLine(True)
            self.valueTextView.setPadding(0, 0, 0, 0)
        params = self.textView.getLayoutParams()
        params.height = -2
        params.topMargin = _dp(10)
        self.textView.setLayoutParams(params)
        self.setDivider(divider)

    def setChecked(self, checked):
        self.checkBox.setChecked(bool(checked))

    def isChecked(self):
        return self.checkBox.isChecked()

    def getCheckBox(self):
        return self.checkBox

    def getTextView(self):
        return self.textView

    def getValueTextView(self):
        return self.valueTextView

    def setEnabled(self, enabled, *arguments):
        FrameLayout.setEnabled(self, enabled)
        alpha = 1.0 if enabled else 0.5
        self.textView.setAlpha(alpha)
        self.valueTextView.setAlpha(alpha)
        self.checkBox.setAlpha(alpha)

    def setColors(self, key, *arguments):
        self.textView.setTextColor(Theme.getColor(key))

    def onDraw(self, canvas):
        self._draw_divider(canvas)


@java_class('org.telegram.ui.Cells.TextCheckCell2')
class TextCheckCell2(TextCheckCell):
    def __init__(self, context, *arguments):
        TextCheckCell.__init__(self, context, *arguments)
        self.collapsed = False

    def setCollapsed(self, collapsed):
        self.collapsed = bool(collapsed)
        self.requestLayout()


@java_class('org.telegram.ui.Cells.TextSettingsCell')
class TextSettingsCell(FrameLayout, _DividerMixin):
    def __init__(self, context, *arguments):
        FrameLayout.__init__(self, context)
        self._init_divider()
        values = [argument for argument in arguments if isinstance(argument, int) and not isinstance(argument, bool)]
        self._padding = values[0] if values else 21
        self.resourcesProvider = next((argument for argument in arguments if argument is not None and hasattr(argument, 'getColor')), None)
        self.textView = TextView(context)
        self.textView.setTextColor(_themed(self.resourcesProvider, 'windowBackgroundWhiteBlackText'))
        self.textView.setTextSize(1, 16)
        self.textView.setLines(1)
        self.textView.setMaxLines(1)
        self.textView.setSingleLine(True)
        self.textView.setGravity(_start() | Gravity.CENTER_VERTICAL)
        self.addView(self.textView, LayoutHelper.createFrame(-1, -1, _start() | Gravity.TOP, self._padding, 0, self._padding, 0))
        self.valueTextView = TextView(context)
        self.valueTextView.setTextColor(_themed(self.resourcesProvider, 'windowBackgroundWhiteValueText'))
        self.valueTextView.setTextSize(1, 16)
        self.valueTextView.setLines(1)
        self.valueTextView.setMaxLines(1)
        self.valueTextView.setSingleLine(True)
        self.valueTextView.setGravity(_end() | Gravity.CENTER_VERTICAL)
        self.addView(self.valueTextView, LayoutHelper.createFrame(-2, -1, _end() | Gravity.TOP, self._padding, 0, self._padding, 0))
        self.imageView = ImageView(context)
        self.imageView.setVisibility(View.GONE)
        self.addView(self.imageView, LayoutHelper.createFrame(-2, -2, _start() | Gravity.CENTER_VERTICAL, 21, 0, 21, 0))

    def onMeasure(self, width_spec, height_spec):
        width = MeasureSpec.getSize(width_spec)
        height = _dp(50) + (1 if self.needDivider else 0)
        available = width - self.getPaddingLeft() - self.getPaddingRight() - _dp(2 * self._padding)
        self.valueTextView.measure(MeasureSpec.makeMeasureSpec(available // 2, MeasureSpec.AT_MOST), MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))
        text_width = available - self.valueTextView.getMeasuredWidth() - _dp(8)
        if self.imageView.getVisibility() == View.VISIBLE:
            self.imageView.measure(MeasureSpec.makeMeasureSpec(_dp(28), MeasureSpec.AT_MOST), MeasureSpec.makeMeasureSpec(height, MeasureSpec.AT_MOST))
            text_width -= _dp(37)
        self.textView.measure(MeasureSpec.makeMeasureSpec(max(0, text_width), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))
        self.setMeasuredDimension(width, height)

    def _shift_text(self, icon):
        params = self.textView.getLayoutParams()
        inset = _dp(58 if icon else self._padding)
        if _rtl():
            params.rightMargin = inset
        else:
            params.leftMargin = inset
        self.textView.setLayoutParams(params)

    def setText(self, text, divider):
        self.textView.setText(_text(text))
        self.valueTextView.setVisibility(View.INVISIBLE)
        self.imageView.setVisibility(View.GONE)
        self._shift_text(False)
        self.setDivider(divider)

    def setTextAndValue(self, text, value, *arguments):
        divider = bool(arguments[-1]) if arguments else False
        self.textView.setText(_text(text))
        self.imageView.setVisibility(View.GONE)
        self._shift_text(False)
        if value is not None:
            self.valueTextView.setText(_text(value))
            self.valueTextView.setVisibility(View.VISIBLE)
        else:
            self.valueTextView.setVisibility(View.INVISIBLE)
        self.setDivider(divider)
        self.requestLayout()

    def setTextAndIcon(self, text, resource, divider):
        self.textView.setText(_text(text))
        self.valueTextView.setVisibility(View.INVISIBLE)
        self.setIcon(resource)
        self.setDivider(divider)

    def setIcon(self, resource):
        if resource:
            self.imageView.setImageResource(int(resource))
            self.imageView.setColorFilter(color_by_name('windowBackgroundWhiteGrayIcon'))
            self.imageView.setVisibility(View.VISIBLE)
            self._shift_text(True)
        else:
            self.imageView.setVisibility(View.GONE)
            self._shift_text(False)

    def setValue(self, value, animated=False):
        self.valueTextView.setText(_text(value))
        self.valueTextView.setVisibility(View.VISIBLE if value is not None else View.INVISIBLE)
        self.requestLayout()

    def setTextColor(self, color):
        self.textView.setTextColor(int(color))

    def setTextValueColor(self, color):
        self.valueTextView.setTextColor(int(color))

    def getTextView(self):
        return self.textView

    def getValueTextView(self):
        return self.valueTextView

    def setEnabled(self, enabled, *arguments):
        FrameLayout.setEnabled(self, enabled)
        alpha = 1.0 if enabled else 0.5
        self.textView.setAlpha(alpha)
        self.valueTextView.setAlpha(alpha)

    def onDraw(self, canvas):
        self._draw_divider(canvas)


@java_class('org.telegram.ui.Cells.TextCell')
class TextCell(FrameLayout, _DividerMixin):
    def __init__(self, context, *arguments):
        FrameLayout.__init__(self, context)
        self._init_divider()
        values = [argument for argument in arguments if isinstance(argument, int) and not isinstance(argument, bool)]
        self._left_padding = values[0] if values else 23
        self.resourcesProvider = next((argument for argument in arguments if argument is not None and hasattr(argument, 'getColor')), None)
        self._height = 50
        self.textView = TextView(context)
        self.textView.setTextColor(_themed(self.resourcesProvider, 'windowBackgroundWhiteBlackText'))
        self.textView.setTextSize(1, 16)
        self.textView.setSingleLine(True)
        self.textView.setGravity(_start() | Gravity.CENTER_VERTICAL)
        self.addView(self.textView)
        self.subtitleView = TextView(context)
        self.subtitleView.setTextColor(_themed(self.resourcesProvider, 'windowBackgroundWhiteGrayText'))
        self.subtitleView.setTextSize(1, 13)
        self.subtitleView.setSingleLine(True)
        self.subtitleView.setVisibility(View.GONE)
        self.addView(self.subtitleView)
        self.valueTextView = TextView(context)
        self.valueTextView.setTextColor(_themed(self.resourcesProvider, 'windowBackgroundWhiteValueText'))
        self.valueTextView.setTextSize(1, 16)
        self.valueTextView.setSingleLine(True)
        self.valueTextView.setGravity(_end() | Gravity.CENTER_VERTICAL)
        self.valueTextView.setVisibility(View.GONE)
        self.addView(self.valueTextView)
        self.imageView = ImageView(context)
        self.imageView.setScaleType(ImageView.ScaleType.CENTER)
        self.imageView.setColorFilter(_themed(self.resourcesProvider, 'windowBackgroundWhiteGrayIcon'))
        self.imageView.setVisibility(View.GONE)
        self.addView(self.imageView)
        self.checkBox = None
        self._offset_from_image = 71
        self._multiline_subtitle = False

    def _ensure_check(self):
        if self.checkBox is None:
            self.checkBox = Switch(self.getContext())
            self.checkBox.setClickable(False)
            self.addView(self.checkBox)
        self.checkBox.setVisibility(View.VISIBLE)
        return self.checkBox

    def onMeasure(self, width_spec, height_spec):
        width = MeasureSpec.getSize(width_spec)
        self.valueTextView.measure(MeasureSpec.makeMeasureSpec(width // 2, MeasureSpec.AT_MOST), MeasureSpec.makeMeasureSpec(_dp(20), MeasureSpec.EXACTLY))
        right = _dp(23)
        if self.checkBox is not None and self.checkBox.getVisibility() == View.VISIBLE:
            self.checkBox.measure(MeasureSpec.makeMeasureSpec(_dp(51), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(_dp(31), MeasureSpec.EXACTLY))
            right += _dp(51) + _dp(8)
        if self.valueTextView.getVisibility() == View.VISIBLE:
            right += self.valueTextView.getMeasuredWidth() + _dp(8)
        left = _dp(self._offset_from_image if self.imageView.getVisibility() == View.VISIBLE else self._left_padding)
        text_width = max(0, width - left - right)
        self.textView.measure(MeasureSpec.makeMeasureSpec(text_width, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(_dp(20), MeasureSpec.EXACTLY))
        subtitle_height = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED) if self._multiline_subtitle else MeasureSpec.makeMeasureSpec(_dp(18), MeasureSpec.EXACTLY)
        self.subtitleView.measure(MeasureSpec.makeMeasureSpec(text_width, MeasureSpec.EXACTLY), subtitle_height)
        height = _dp(self._height)
        if self.subtitleView.getVisibility() == View.VISIBLE:
            height = max(_dp(60), self.textView.getMeasuredHeight() + self.subtitleView.getMeasuredHeight() + _dp(22))
        height += 1 if self.needDivider else 0
        self.imageView.measure(MeasureSpec.makeMeasureSpec(_dp(50), MeasureSpec.AT_MOST), MeasureSpec.makeMeasureSpec(height, MeasureSpec.AT_MOST))
        self.setMeasuredDimension(width, height)

    def onLayout(self, changed, left, top, right, bottom):
        width = right - left
        height = bottom - top
        rtl = _rtl()
        text_left = _dp(self._offset_from_image if self.imageView.getVisibility() == View.VISIBLE else self._left_padding)
        text_height = self.textView.getMeasuredHeight()
        if self.subtitleView.getVisibility() == View.VISIBLE:
            text_top = (height - text_height - self.subtitleView.getMeasuredHeight()) // 2
        else:
            text_top = (height - text_height) // 2
        x = width - text_left - self.textView.getMeasuredWidth() if rtl else text_left
        self.textView.layout(x, text_top, x + self.textView.getMeasuredWidth(), text_top + text_height)
        if self.subtitleView.getVisibility() == View.VISIBLE:
            sub_top = text_top + text_height
            self.subtitleView.layout(x, sub_top, x + self.subtitleView.getMeasuredWidth(), sub_top + self.subtitleView.getMeasuredHeight())
        edge = _dp(23)
        if self.checkBox is not None and self.checkBox.getVisibility() == View.VISIBLE:
            check_left = edge if rtl else width - edge - self.checkBox.getMeasuredWidth()
            check_top = (height - self.checkBox.getMeasuredHeight()) // 2
            self.checkBox.layout(check_left, check_top, check_left + self.checkBox.getMeasuredWidth(), check_top + self.checkBox.getMeasuredHeight())
            edge += self.checkBox.getMeasuredWidth() + _dp(8)
        if self.valueTextView.getVisibility() == View.VISIBLE:
            value_left = edge if rtl else width - edge - self.valueTextView.getMeasuredWidth()
            value_top = (height - self.valueTextView.getMeasuredHeight()) // 2
            self.valueTextView.layout(value_left, value_top, value_left + self.valueTextView.getMeasuredWidth(), value_top + self.valueTextView.getMeasuredHeight())
        if self.imageView.getVisibility() == View.VISIBLE:
            image_width = self.imageView.getMeasuredWidth()
            image_left = width - _dp(21) - image_width if rtl else _dp(21)
            image_top = (height - self.imageView.getMeasuredHeight()) // 2
            self.imageView.layout(image_left, image_top, image_left + image_width, image_top + self.imageView.getMeasuredHeight())

    def setHeight(self, value):
        self._height = int(value)
        self.requestLayout()

    def setColors(self, icon_key, text_key):
        self.textView.setTextColor(Theme.getColor(text_key) if isinstance(text_key, int) else color_by_name(text_key))
        if icon_key is not None and icon_key >= 0:
            self.imageView.setColorFilter(Theme.getColor(icon_key))

    def _set_icon(self, resource):
        if resource:
            if isinstance(resource, int):
                self.imageView.setImageResource(resource)
            else:
                self.imageView.setImageDrawable(resource)
            self.imageView.setVisibility(View.VISIBLE)
        else:
            self.imageView.setVisibility(View.GONE)

    def setText(self, text, divider):
        self.textView.setText(_text(text))
        self.valueTextView.setVisibility(View.GONE)
        self.subtitleView.setVisibility(View.GONE)
        self._set_icon(0)
        if self.checkBox is not None:
            self.checkBox.setVisibility(View.GONE)
        self.setDivider(divider)
        self.requestLayout()

    def setTextAndIcon(self, text, icon, divider):
        self.setText(text, divider)
        self._set_icon(icon)
        self.requestLayout()

    def setTextAndValue(self, text, value, *arguments):
        divider = bool(arguments[-1]) if arguments else False
        self.setText(text, divider)
        self.valueTextView.setText(_text(value))
        self.valueTextView.setVisibility(View.VISIBLE if value is not None else View.GONE)
        self.requestLayout()

    def setTextAndValueAndIcon(self, text, value, *arguments):
        icon = arguments[-2] if len(arguments) >= 2 else 0
        divider = bool(arguments[-1]) if arguments else False
        self.setTextAndValue(text, value, divider)
        self._set_icon(icon)
        self.requestLayout()

    def setTextAndCheck(self, text, checked, divider):
        self.setText(text, divider)
        self._ensure_check().setChecked(bool(checked))
        self.requestLayout()

    def setTextAndCheckAndIcon(self, text, checked, icon, divider):
        self.setTextAndCheck(text, checked, divider)
        self._set_icon(icon)
        self.requestLayout()

    def setMultilineSubtitle(self, subtitle):
        self._multiline_subtitle = True
        self.subtitleView.setSingleLine(False)
        self.subtitleView.setText(_text(subtitle))
        self.subtitleView.setVisibility(View.VISIBLE)
        self.requestLayout()

    def setValue(self, value, animated=False):
        self.valueTextView.setText(_text(value))
        self.valueTextView.setVisibility(View.VISIBLE if value is not None else View.GONE)
        self.requestLayout()

    def setTextAndSubtitle(self, text, subtitle, divider=False):
        self.setText(text, divider)
        self.subtitleView.setText(_text(subtitle))
        self.subtitleView.setVisibility(View.VISIBLE if subtitle else View.GONE)
        self.requestLayout()

    def setTextAndSubtitleAndIcon(self, text, subtitle, icon, divider=False):
        self.setTextAndSubtitle(text, subtitle, divider)
        self._set_icon(icon)
        self.requestLayout()

    def setChecked(self, checked):
        self._ensure_check().setChecked(bool(checked))

    def isChecked(self):
        return self.checkBox is not None and self.checkBox.isChecked()

    def getCheckBox(self):
        return self.checkBox

    def getTextView(self):
        return self.textView

    def getValueTextView(self):
        return self.valueTextView

    def getImageView(self):
        return self.imageView

    def setEnabled(self, enabled, *arguments):
        FrameLayout.setEnabled(self, enabled)
        alpha = 1.0 if enabled else 0.5
        for view in (self.textView, self.valueTextView, self.subtitleView, self.imageView):
            view.setAlpha(alpha)

    def onDraw(self, canvas):
        self._draw_divider(canvas)



def _color(name):
    from onegram.emulation.telegram_theme import color_by_name
    return color_by_name(name)


def _invoke(target, method, *args):
    from onegram.emulation.android_app import _call
    return _call(target, method, *args) if target is not None else None


@java_class('org.telegram.ui.Cells.ChatActionCell')
class ChatActionCell(FrameLayout):
    def __init__(self, context, *args):
        FrameLayout.__init__(self, context)
        from onegram.emulation.telegram_theme import color_by_name
        self.currentMessageObject = None
        self.resourcesProvider = args[-1] if args else None
        self.isForum = False
        self.isMonoForum = False
        self._topic = False
        self._label = TextView(context)
        self._label.setGravity(Gravity.CENTER)
        self._label.setTextSize(1, 13)
        self._label.setTextColor(color_by_name('chat_serviceText'))
        self._label.setPadding(_dp(14), _dp(6), _dp(14), _dp(6))
        self.addView(self._label, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
        self._image = None

    def setMessageObject(self, message, *args):
        self.currentMessageObject = message
        content = getattr(message, 'messageText', None)
        if content is None:
            owner = getattr(message, 'messageOwner', None)
            content = getattr(owner, 'message', '') if owner is not None else ''
        self._label.setText(str(content or ''))
        self.requestLayout()

    def getMessageObject(self):
        return self.currentMessageObject

    def getPhotoImage(self):
        if self._image is None:
            from onegram.emulation.telegram_image import ImageReceiver
            self._image = ImageReceiver(self)
        return self._image

    def setShowTopic(self, enabled):
        self._topic = bool(enabled)

    @signature('android.graphics.Canvas')
    def onDraw(self, canvas):
        FrameLayout.onDraw(self, canvas)

    def onTouchEvent(self, event):
        return FrameLayout.onTouchEvent(self, event)

    def onAttachedToWindow(self):
        FrameLayout.onAttachedToWindow(self)
        if self._image is not None:
            self._image.onAttachedToWindow()

    def onDetachedFromWindow(self):
        if self._image is not None:
            self._image.onDetachedFromWindow()
        FrameLayout.onDetachedFromWindow(self)



@java_class('org.telegram.ui.Cells.CheckBoxCell')
class CheckBoxCell(LinearLayout):
    def __init__(self, context, *args):
        LinearLayout.__init__(self, context)
        self.setOrientation(LinearLayout.HORIZONTAL)
        self.setGravity(Gravity.CENTER_VERTICAL)
        self.setPadding(_dp(16), 0, _dp(16), 0)
        self.textView = TextView(context)
        self.textView.setTextSize(1, 16)
        self.textView.setTextColor(_color('windowBackgroundWhiteBlackText'))
        self.valueTextView = TextView(context)
        self.checkBox = CheckBox(context)
        self.addView(self.textView, LinearLayout.LayoutParams(0, -2, 1.0))
        self.addView(self.valueTextView, LinearLayout.LayoutParams(-2, -2))
        self.addView(self.checkBox, LinearLayout.LayoutParams(_dp(48), _dp(48)))
        self.setOnClickListener(lambda view: self.setChecked(not self.isChecked(), True))

    def setText(self, text, value=None, checked=None, divider=False, *args):
        self.textView.setText(text)
        if isinstance(value, bool) and checked is None:
            checked = value
        elif value is not None:
            self.valueTextView.setText(value)
        if checked is not None:
            self.setChecked(checked, False)

    def setTextAndCheck(self, text, checked, divider=False, *args):
        self.setText(text, checked)

    def setChecked(self, value, animated=False):
        self.checkBox.setChecked(bool(value))

    def isChecked(self):
        return self.checkBox.isChecked()

    def setCheckBoxColor(self, *colors):
        if colors:
            from onegram.emulation.android_color_state import ColorStateList
            self.checkBox.setButtonTintList(ColorStateList.valueOf(int(colors[-1])))

    def setEnabled(self, enabled, *args):
        LinearLayout.setEnabled(self, enabled)
        self.checkBox.setEnabled(enabled)
        self.textView.setEnabled(enabled)



@java_class('org.telegram.ui.Cells.RadioColorCell')
class RadioColorCell(LinearLayout):
    def __init__(self, context, *args):
        LinearLayout.__init__(self, context)
        self.setOrientation(LinearLayout.HORIZONTAL)
        self.setGravity(Gravity.CENTER_VERTICAL)
        self.setPadding(_dp(16), 0, _dp(16), 0)
        self.textView = TextView(context)
        self.textView.setTextSize(1, 16)
        self.radioButton = RadioButton(context)
        self.addView(self.textView, LinearLayout.LayoutParams(0, -2, 1.0))
        self.addView(self.radioButton, LinearLayout.LayoutParams(_dp(48), _dp(48)))
        self.setOnClickListener(lambda view: self.setChecked(True, True))

    def setTextAndValue(self, text, checked, divider=False):
        self.textView.setText(text)
        self.setChecked(checked, False)

    def setText(self, text, checked=False, divider=False):
        self.setTextAndValue(text, checked, divider)

    def setChecked(self, checked, animated=False):
        self.radioButton.setChecked(bool(checked))

    def isChecked(self):
        return self.radioButton.isChecked()

    def setCheckColor(self, color):
        self.radioButton.setTextColor(int(color))
