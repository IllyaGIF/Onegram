from onegram.emulation.android_app import Dialog, _call
from onegram.emulation.android_widget import FrameLayout as _FrameLayout, ImageView as _ImageView, TextView as _TextView
from onegram.emulation.telegram_theme import ResourcesProvider
from onegram.jvm import JavaObject, java_class, java_interface


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


def _color(name, provider=None):
    from onegram.emulation.telegram_theme import Theme, key
    return Theme.getColor(key(name), provider)


def _text(value):
    if value is None:
        return None
    if isinstance(value, int) and not isinstance(value, bool):
        from onegram.emulation import android_resources
        return android_resources.string(value)
    return value


@java_interface('org.telegram.ui.ActionBar.AlertDialog$OnButtonClickListener')
class OnButtonClickListener(JavaObject):
    def onClick(self, dialog, which):
        pass


def _invoke_button(listener, dialog, which):
    if listener is None:
        return
    handler = getattr(listener, 'onClick', None)
    if handler is not None and not isinstance(listener, type):
        handler(dialog, which)
    else:
        listener(dialog, which)


@java_class('org.telegram.ui.ActionBar.AlertDialog')
class AlertDialog(Dialog):
    ALERT_TYPE_MESSAGE = 0
    ALERT_TYPE_LOADING = 2
    ALERT_TYPE_SPINNER = 3
    BUTTON_POSITIVE = -1
    BUTTON_NEGATIVE = -2
    BUTTON_NEUTRAL = -3
    BUTTON_NEGATIVE_2 = -4
    OnButtonClickListener = OnButtonClickListener

    def __init__(self, context=None, progress_style=0, provider=None):
        Dialog.__init__(self, context)
        if isinstance(progress_style, ResourcesProvider):
            progress_style, provider = 0, progress_style
        self._progress_style = int(progress_style or 0)
        self._provider = provider
        self._title = None
        self._subtitle = None
        self._message = None
        self._items = None
        self._item_icons = None
        self._items_listener = None
        self._custom_view = None
        self._custom_height = -2
        self._custom_offset = 12
        self._above_message = None
        self._bottom_view = None
        self._top_view = None
        self._top_image = None
        self._top_background = 0
        self._top_height = 132
        self._top_animation_is_new = False
        self._buttons = {}
        self._red = set()
        self._vertical_buttons = False
        self._dismiss_by_buttons = True
        self._can_cancel = True
        self._message_clickable = False
        self._width = None
        self._dim_alpha = 0.5
        self._dim_enabled = True
        self._back_listener = None
        self._pre_dismiss = None
        self._button_views = {}
        self._message_view = None
        self._progress_view = None
        self._percent_view = None
        self._progress = 0
        self._background_color = None
        self._text_color = None
        self._title_size = 20
        self._message_size = 16
        self._line_spacing = None
        self._item_colors = {}
        self._button_color_key = 'dialogButton'
        self._additional_padding = 0
        self._choice_mode = None
        self._checked = set()
        self._dismiss_override = None
        self._ios_layout = False
        if self._progress_style in (AlertDialog.ALERT_TYPE_SPINNER,):
            self._cancel_outside = False

    def _build(self):
        from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
        from onegram.emulation.android_view import Gravity, View
        from onegram.emulation.android_widget import FrameLayout, LinearLayout, ProgressBar, ScrollView, TextView
        from onegram.emulation.telegram_messenger import AndroidUtilities
        from onegram.emulation.telegram_theme import surface_radius, uses_ios_dialogs
        context = self._context
        self._ios_layout = uses_ios_dialogs()
        corner_radius = _dp(surface_radius('alert', 10))
        centered = self._ios_layout and self._items is None
        background = GradientDrawable()
        background.setCornerRadius(corner_radius)
        background.setColor(self._background_color if self._background_color is not None else _color('dialogBackground', self._provider))
        if self._progress_style == AlertDialog.ALERT_TYPE_SPINNER:
            box = FrameLayout(context)
            box.setBackground(background)
            spinner = ProgressBar(context)
            box.addView(spinner, FrameLayout.LayoutParams(_dp(32), _dp(32), Gravity.CENTER))
            box.setLayoutParams(FrameLayout.LayoutParams(_dp(86), _dp(86), Gravity.CENTER))
            self._progress_view = spinner
            return box
        root = LinearLayout(context)
        root.setOrientation(LinearLayout.VERTICAL)
        root.setBackground(background)
        root.setClipToOutline(self._ios_layout)
        padding = _dp(24) + self._additional_padding
        text_color = self._text_color if self._text_color is not None else _color('dialogTextBlack', self._provider)
        if self._top_view is not None or self._top_image is not None:
            top = FrameLayout(context)
            top_background = GradientDrawable()
            top_background.setCornerRadii([corner_radius] * 4 + [0, 0, 0, 0])
            top_background.setColor(self._top_background)
            top.setBackground(top_background)
            if self._top_view is not None:
                if self._top_view.getParent() is not None:
                    self._top_view.getParent().removeView(self._top_view)
                top.addView(self._top_view, FrameLayout.LayoutParams(-1, -1))
            else:
                from onegram.emulation.android_widget import ImageView
                image = ImageView(context)
                if isinstance(self._top_image, int):
                    image.setImageResource(self._top_image)
                else:
                    image.setImageDrawable(self._top_image)
                image.setScaleType(ImageView.ScaleType.CENTER)
                if self._top_animation_is_new:
                    image.setTranslationY(_dp(16))
                top.addView(image, FrameLayout.LayoutParams(-1, -1))
            root.addView(top, LinearLayout.LayoutParams(-1, _dp(self._top_height)))
        if self._title is not None:
            title = TextView(context)
            title.setText(self._title)
            title.setTextColor(text_color)
            title.setTextSize(1, 17 if self._ios_layout and self._title_size == 20 else self._title_size)
            title.setTypeface(AndroidUtilities.bold())
            title.setGravity((Gravity.CENTER_HORIZONTAL if self._top_animation_is_new or centered else Gravity.LEFT) | Gravity.TOP)
            params = LinearLayout.LayoutParams(-1, -2)
            params.setMargins(padding, _dp(19), padding, _dp(4 if self._top_animation_is_new else 2 if self._subtitle is not None else 14 if self._items is not None else 10))
            root.addView(title, params)
            self._title_view = title
        if self._subtitle is not None:
            subtitle = TextView(context)
            subtitle.setText(self._subtitle)
            subtitle.setTextColor(_color('dialogIcon', self._provider))
            subtitle.setTextSize(1, 14)
            params = LinearLayout.LayoutParams(-1, -2)
            params.setMargins(padding, 0, padding, _dp(14) if self._items is not None else _dp(10))
            root.addView(subtitle, params)
        loading = self._progress_style == AlertDialog.ALERT_TYPE_LOADING
        has_message = self._has_message()
        extended = self._custom_view is not None or self._items is not None
        if loading:
            body = root
        else:
            body = LinearLayout(context)
            body.setOrientation(LinearLayout.VERTICAL)
            scroll = ScrollView(context)
            scroll.setVerticalScrollBarEnabled(False)
            scroll.addView(body, FrameLayout.LayoutParams(-1, -2))
            params = LinearLayout.LayoutParams(-1, -2, 1.0)
            headless = self._title is None and not has_message
            if self._custom_view is not None:
                params.topMargin = _dp(16) if headless and self._items is None else 0
                params.bottomMargin = 0 if self._buttons else _dp(8)
            elif self._items is not None:
                params.topMargin = _dp(8) if headless else 0
                params.bottomMargin = _dp(8)
            elif has_message:
                params.topMargin = _dp(19) if self._title is None else 0
                params.bottomMargin = _dp(20)
            root.addView(scroll, params)
        if self._above_message is not None:
            params = LinearLayout.LayoutParams(-1, -2)
            params.setMargins(_dp(22), _dp(4), _dp(22), _dp(12))
            body.addView(self._above_message, params)
        message = TextView(context)
        message.setText(self._message if has_message else '')
        message.setVisibility(View.VISIBLE if has_message else View.GONE)
        message.setTextColor(_color('windowBackgroundWhiteGrayText', self._provider) if self._top_animation_is_new and self._text_color is None else text_color)
        message.setTextSize(1, 13 if centered and self._message_size == 16 else self._message_size)
        message.setGravity((Gravity.CENTER_HORIZONTAL if self._top_animation_is_new or centered else Gravity.LEFT) | Gravity.TOP)
        message.setLinkTextColor(_color('dialogTextLink', self._provider))
        if self._line_spacing is not None:
            message.setLineSpacing(_dp(self._line_spacing), 1.0)
        if self._message_clickable:
            from onegram.emulation.android_text import LinkMovementMethod
            message.setMovementMethod(LinkMovementMethod.getInstance())
        params = LinearLayout.LayoutParams(-1, -2)
        if loading:
            params.setMargins(padding, _dp(19) if self._title is None else 0, padding, _dp(20))
        else:
            params.setMargins(padding, 0, padding, _dp(self._custom_offset) if extended else 0)
        body.addView(message, params)
        self._message_view = message
        if loading:
            line = ProgressBar(context, None, 16842872)
            line.setMax(100)
            line.setProgress(self._progress)
            params = LinearLayout.LayoutParams(-1, _dp(4))
            params.setMargins(padding, 0, padding, 0)
            root.addView(line, params)
            self._progress_view = line
            percent = TextView(context)
            percent.setText('%d%%' % self._progress)
            percent.setTextColor(_color('dialogTextGray2', self._provider))
            percent.setTextSize(1, 14)
            percent.setTypeface(AndroidUtilities.bold())
            params = LinearLayout.LayoutParams(-1, -2)
            params.setMargins(_dp(23), _dp(4), _dp(23), _dp(24))
            root.addView(percent, params)
            self._percent_view = percent
        if self._bottom_view is not None:
            params = LinearLayout.LayoutParams(-1, -2)
            params.setMargins(_dp(22), _dp(12), _dp(22), 0)
            body.addView(self._bottom_view, params)
        if self._items is not None:
            for index, item in enumerate(self._items):
                if item is None:
                    continue
                cell = _AlertItemCell(context, self, index)
                icon = self._item_icons[index] if self._item_icons is not None and index < len(self._item_icons) else 0
                color, icon_color = self._item_colors.get(index, (None, None))
                cell.set_content(_text(item), icon, color, icon_color)
                if self._choice_mode is not None:
                    cell.set_checked(index in self._checked)
                body.addView(cell, LinearLayout.LayoutParams(-1, _dp(50)))
        if self._custom_view is not None:
            if self._custom_view.getParent() is not None:
                self._custom_view.getParent().removeView(self._custom_view)
            body.addView(self._custom_view, LinearLayout.LayoutParams(-1, self._custom_height))
        if self._buttons:
            build_buttons = self._ios_buttons_layout if self._ios_layout else self._buttons_layout
            root.addView(build_buttons(context), LinearLayout.LayoutParams(-1, -2))
        compact = centered and self._custom_view is None and self._bottom_view is None
        width = self._width if self._width is not None else min(_dp(270 if compact else 356), AndroidUtilities.displaySize.x - _dp(48))
        params = FrameLayout.LayoutParams(int(width), -2, Gravity.CENTER)
        params.topMargin = params.bottomMargin = _dp(24)
        root.setLayoutParams(params)
        return root

    def _buttons_layout(self, context):
        from onegram.emulation.android_view import Gravity, View
        from onegram.emulation.android_widget import LinearLayout
        vertical = self._vertical_buttons or self._buttons_overflow()
        layout = LinearLayout(context)
        layout.setOrientation(LinearLayout.VERTICAL if vertical else LinearLayout.HORIZONTAL)
        layout.setPadding(_dp(8), _dp(8), _dp(8), _dp(8))
        order = [AlertDialog.BUTTON_NEUTRAL] + ([] if vertical else ['space']) + [AlertDialog.BUTTON_NEGATIVE_2, AlertDialog.BUTTON_NEGATIVE, AlertDialog.BUTTON_POSITIVE]
        if vertical:
            order = [AlertDialog.BUTTON_POSITIVE, AlertDialog.BUTTON_NEGATIVE, AlertDialog.BUTTON_NEGATIVE_2, AlertDialog.BUTTON_NEUTRAL]
        for which in order:
            if which == 'space':
                layout.addView(View(context), LinearLayout.LayoutParams(0, 1, 1.0))
                continue
            if which not in self._buttons:
                continue
            text, listener = self._buttons[which]
            button = _AlertButton(context, self, which, listener)
            button.setText(_text(text))
            red = which in self._red
            button.setTextColor(_color('text_RedBold' if red else self._button_color_key, self._provider))
            params = LinearLayout.LayoutParams(-1 if vertical else -2, _dp(36))
            if not vertical:
                params.leftMargin = _dp(8) if which != AlertDialog.BUTTON_NEUTRAL else 0
            params.gravity = Gravity.RIGHT if vertical else Gravity.CENTER_VERTICAL
            layout.addView(button, params)
            self._button_views[which] = button
        return layout

    def _buttons_overflow(self):
        from onegram.emulation.android_text_layout import TextPaint
        from onegram.emulation.telegram_messenger import AndroidUtilities
        paint = TextPaint()
        paint.setTextSize(_dp(16))
        paint.setTypeface(AndroidUtilities.bold())
        widths = [paint.measureText(str(_text(text))) + _dp(24) for text, listener in self._buttons.values()]
        return sum(widths) + _dp(8) * (len(widths) - 1) > AndroidUtilities.displaySize.x - _dp(64)

    def _ios_buttons_layout(self, context):
        from onegram.emulation.android_view import View
        from onegram.emulation.android_widget import LinearLayout
        from onegram.emulation.telegram_messenger import AndroidUtilities
        from onegram.emulation.telegram_theme import Theme
        order = (AlertDialog.BUTTON_POSITIVE, AlertDialog.BUTTON_NEUTRAL, AlertDialog.BUTTON_NEGATIVE_2, AlertDialog.BUTTON_NEGATIVE)
        present = [which for which in order if which in self._buttons]
        buttons = []
        for which in present:
            text, listener = self._buttons[which]
            button = _AlertButton(context, self, which, listener)
            button.setText(_text(text))
            button.setTextSize(1, 17)
            if which != present[-1]:
                button.setTypeface(None)
            button.setTextColor(_color('text_RedBold' if which in self._red else self._button_color_key, self._provider))
            button.setBackground(Theme.createSelectorDrawable(_color('dialogButtonSelector', self._provider), 2))
            self._button_views[which] = button
            buttons.append(button)
        fits = all(button.getPaint().measureText(str(button.getText())) <= _dp(115) for button in buttons)
        side_by_side = len(buttons) == 2 and fits and not self._vertical_buttons
        line_color = _color('dialogShadowLine', self._provider)
        thickness = max(1, int(AndroidUtilities.density / 2))

        def separator():
            line = View(context)
            line.setBackgroundColor(line_color)
            return line

        layout = LinearLayout(context)
        layout.setOrientation(LinearLayout.VERTICAL)
        layout.addView(separator(), LinearLayout.LayoutParams(-1, thickness))
        if side_by_side:
            row = LinearLayout(context)
            row.setOrientation(LinearLayout.HORIZONTAL)
            row.addView(buttons[1], LinearLayout.LayoutParams(0, _dp(44), 1.0))
            row.addView(separator(), LinearLayout.LayoutParams(thickness, _dp(44)))
            row.addView(buttons[0], LinearLayout.LayoutParams(0, _dp(44), 1.0))
            layout.addView(row, LinearLayout.LayoutParams(-1, _dp(44)))
            return layout
        for index, button in enumerate(buttons):
            if index:
                layout.addView(separator(), LinearLayout.LayoutParams(-1, thickness))
            layout.addView(button, LinearLayout.LayoutParams(-1, _dp(44)))
        return layout

    def onCreate(self, state):
        content = self._build()
        self.setContentView(content)
        self._window.setDimAmount(self._dim_alpha if self._dim_enabled else 0.0)

    def animate_in(self, frame, content):
        frame.setAlpha(0.0)
        content.setScaleX(0.9)
        content.setScaleY(0.9)
        frame.animate().alpha(1.0).setDuration(180).start()
        content.animate().scaleX(1.0).scaleY(1.0).setDuration(180).start()

    def animate_out(self, frame, content, finish):
        frame.animate().alpha(0.0).setDuration(150).withEndAction(finish).start()

    def show(self):
        Dialog.show(self)
        return self

    def showDelayed(self, delay):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        AndroidUtilities.runOnUIThread(self.show, delay)

    def dismiss(self):
        if self._dismiss_override is not None:
            override = self._dismiss_override
            self._dismiss_override = None
            _call(override, 'run', self._finish_dismiss)
            return
        self._finish_dismiss()

    def _finish_dismiss(self):
        if self._pre_dismiss is not None:
            _call(self._pre_dismiss, 'onDismiss', self)
        Dialog.dismiss(self)

    def dismissUnless(self, minimum):
        self.dismiss()

    def isDismissed(self):
        return not self._showing

    def onBackPressed(self):
        if self._back_listener is not None:
            _invoke_button(self._back_listener, self, AlertDialog.BUTTON_NEGATIVE)
        if self._can_cancel and self._cancelable:
            self.cancel()

    def setCanCancel(self, value):
        self._can_cancel = bool(value)
        self.setCancelable(value)

    def setCancelDialog(self, value):
        self._can_cancel = bool(value)

    def setDismissDialogByButtons(self, value):
        self._dismiss_by_buttons = bool(value)

    def setTitle(self, title):
        self._title = _text(title)
        view = getattr(self, '_title_view', None)
        if view is not None:
            view.setText(self._title)

    def setSecondTitle(self, text):
        self._subtitle = _text(text)

    def setMessage(self, message):
        self._message = _text(message)
        if self._message_view is not None:
            from onegram.emulation.android_view import View
            has_message = self._has_message()
            self._message_view.setText(self._message if has_message else '')
            self._message_view.setVisibility(View.VISIBLE if has_message else View.GONE)

    def _has_message(self):
        return self._message is not None and str(self._message) != ''

    def setMessageTextViewClickable(self, value):
        self._message_clickable = bool(value)

    def getMessageTextView(self):
        return self._message_view

    def setProgress(self, value):
        self._progress = max(0, min(100, int(value)))
        if self._progress_view is not None and self._progress_style == AlertDialog.ALERT_TYPE_LOADING:
            self._progress_view.setProgress(self._progress)
            self._percent_view.setText('%d%%' % self._progress)

    def setButton(self, which, text, listener):
        self._buttons[int(which)] = (text, listener)

    def setPositiveButton(self, text, listener):
        self.setButton(AlertDialog.BUTTON_POSITIVE, text, listener)

    def setNegativeButton(self, text, listener):
        self.setButton(AlertDialog.BUTTON_NEGATIVE, text, listener)

    def setNeutralButton(self, text, listener):
        self.setButton(AlertDialog.BUTTON_NEUTRAL, text, listener)

    def setPositiveButtonListener(self, listener):
        text = self._buttons.get(AlertDialog.BUTTON_POSITIVE, (None, None))[0]
        self._buttons[AlertDialog.BUTTON_POSITIVE] = (text, listener)

    def getButton(self, which):
        return self._button_views.get(int(which))

    def getButtonsLayout(self):
        button = next(iter(self._button_views.values()), None)
        return button.getParent() if button is not None else None

    def makeRed(self, which):
        self._red.add(int(which))
        button = self._button_views.get(int(which))
        if button is not None:
            button.setTextColor(_color('text_RedBold', self._provider))

    def redPositive(self):
        self.makeRed(AlertDialog.BUTTON_POSITIVE)

    def setItemColor(self, item, color, icon_color):
        self._item_colors[int(item)] = (int(color), int(icon_color))

    def getItemsCount(self):
        return len(self._items) if self._items is not None else 0

    def setTopImage(self, image, background):
        self._top_image = image
        self._top_background = int(background)

    def setTopAnimation(self, resource, *arguments):
        self._top_image = resource
        self._top_background = int(arguments[-1]) if arguments else 0

    def setTopAnimationIsNew(self, value):
        self._top_animation_is_new = bool(value)

    def setTopHeight(self, value):
        self._top_height = int(value)

    def setBackgroundColor(self, color):
        self._background_color = int(color)

    def setTextColor(self, color):
        self._text_color = int(color)

    def setTextSize(self, title, message):
        self._title_size = int(title)
        self._message_size = int(message)

    def setMessageLineSpacing(self, value):
        self._line_spacing = float(value)

    def setFocusable(self, value):
        self._focusable = bool(value)

    def setBlurParams(self, alpha, behind, background):
        if behind:
            self._dim_alpha = max(self._dim_alpha, float(alpha) * 0.5)

    def getContainerView(self):
        return self._content

    def showCancelAlert(self):
        dialog = AlertDialog(self._context)
        from onegram.emulation.telegram_messenger import LocaleController
        dialog.setTitle(LocaleController.getString('StopLoadingTitle'))
        dialog.setMessage(LocaleController.getString('StopLoading'))
        dialog.setPositiveButton(LocaleController.getString('WaitMore'), None)
        dialog.setNegativeButton(LocaleController.getString('Stop'), lambda alert, which: self.cancel())
        dialog.show()

    @java_class('org.telegram.ui.ActionBar.AlertDialog$Builder')
    class Builder(JavaObject):
        def __init__(self, context, progress_style=0, provider=None):
            if isinstance(progress_style, ResourcesProvider):
                progress_style, provider = 0, progress_style
            self._dialog = AlertDialog(context, progress_style, provider)
            self._context = context

        def getContext(self):
            return self._context

        def forceVerticalButtons(self):
            self._dialog._vertical_buttons = True
            return self

        def twoRowsButtonsWhenNeeded(self):
            return self

        def setButtonsVertical(self, value):
            self._dialog._vertical_buttons = bool(value)

        def setItems(self, items, *arguments):
            icons = None
            listener = None
            for argument in arguments:
                if isinstance(argument, (list, tuple)) or hasattr(argument, '__len__') and not callable(argument) and not hasattr(argument, 'onClick'):
                    icons = list(argument)
                else:
                    listener = argument
            self._dialog._items = list(items)
            self._dialog._item_icons = icons
            self._dialog._items_listener = listener
            return self

        def setSingleChoiceItems(self, items, checked, listener):
            self._dialog._choice_mode = 'single'
            self._dialog._checked = {int(checked)} if int(checked) >= 0 else set()
            return self.setItems(items, listener)

        def setMultiChoiceItems(self, items, checked, listener):
            self._dialog._choice_mode = 'multi'
            self._dialog._checked = {index for index, value in enumerate(checked or ()) if value}
            self._dialog._multi_listener = listener
            return self.setItems(items, None)

        def setCheckFocusable(self, value):
            return self

        def setView(self, view, height=-2):
            self._dialog._custom_view = view
            self._dialog._custom_height = int(height)
            return self

        def setWidth(self, width):
            self._dialog._width = int(width)
            return self

        def aboveMessageView(self, view):
            self._dialog._above_message = view
            return self

        def addBottomView(self, view):
            self._dialog._bottom_view = view
            return self

        def setTitle(self, title):
            self._dialog.setTitle(title)
            return self

        def setSubtitle(self, subtitle):
            self._dialog.setSecondTitle(subtitle)
            return self

        def setTopImage(self, image, background):
            self._dialog.setTopImage(image, background)
            return self

        def setTopView(self, view):
            self._dialog._top_view = view
            return self

        def setDialogButtonColorKey(self, color_key):
            from onegram.emulation.telegram_theme import key_name
            self._dialog._button_color_key = key_name(color_key) or 'dialogButton'
            return self

        def setTopAnimation(self, resource, *arguments):
            self._dialog.setTopAnimation(resource, *arguments)
            return self

        def setTopAnimationIsNew(self, value):
            self._dialog.setTopAnimationIsNew(value)
            return self

        def setMessage(self, message):
            self._dialog.setMessage(message)
            return self

        def setButton(self, which, text, listener):
            self._dialog.setButton(which, text, listener)
            return self

        def setPositiveButton(self, text, listener=None):
            self._dialog.setPositiveButton(text, listener)
            return self

        def setNegativeButton(self, text, listener=None):
            self._dialog.setNegativeButton(text, listener)
            return self

        def setNeutralButton(self, text, listener=None):
            self._dialog.setNeutralButton(text, listener)
            return self

        def setOnBackButtonListener(self, listener):
            self._dialog._back_listener = listener
            return self

        def setOnCancelListener(self, listener):
            self._dialog.setOnCancelListener(listener)
            return self

        def setOnDismissListener(self, listener):
            self._dialog.setOnDismissListener(listener)
            return self

        def setOnPreDismissListener(self, listener):
            self._dialog._pre_dismiss = listener
            return self

        def overrideDismissListener(self, listener):
            self._dialog._dismiss_override = listener
            return self

        def setCustomViewOffset(self, offset):
            self._dialog._custom_offset = int(offset)
            return self

        def setMessageTextViewClickable(self, value):
            self._dialog.setMessageTextViewClickable(value)
            return self

        def setDimEnabled(self, value):
            self._dialog._dim_enabled = bool(value)
            return self

        def setDimAlpha(self, value):
            self._dialog._dim_alpha = float(value)
            return self

        def setBlurredBackground(self, value):
            return self

        def setAdditionalHorizontalPadding(self, padding):
            self._dialog._additional_padding = int(padding)
            return self

        def makeCustomMaxHeight(self):
            return self

        def setTopViewAspectRatio(self, ratio):
            self._dialog._top_height = int(356 * float(ratio))

        def notDrawBackgroundOnTopView(self, value):
            if value:
                self._dialog._top_background = 0

        def makeRed(self, which):
            self._dialog.makeRed(which)
            return self

        def getDismissRunnable(self):
            return self._dialog.dismiss

        def create(self):
            return self._dialog

        def show(self):
            self._dialog.show()
            return self._dialog


class _AlertButton(_TextView):
    def __init__(self, context, dialog, which, listener):
        from onegram.emulation.android_view import Gravity
        from onegram.emulation.telegram_messenger import AndroidUtilities
        from onegram.emulation.telegram_theme import Theme
        _TextView.__init__(self, context)
        self._dialog = dialog
        self._which = which
        self._listener = listener
        self.setTextSize(1, 14)
        self.setTypeface(AndroidUtilities.bold())
        self.setGravity(Gravity.CENTER)
        self.setMinWidth(_dp(64))
        self.setPadding(_dp(10), 0, _dp(10), 0)
        self.setBackground(Theme.getRoundRectSelectorDrawable(_dp(6), _color(dialog._button_color_key, dialog._provider)))
        self.setOnClickListener(self._clicked)

    def _clicked(self, view):
        dialog = self._dialog
        _invoke_button(self._listener, dialog, self._which)
        if dialog._dismiss_by_buttons:
            dialog.dismiss()


class _AlertItemCell(_FrameLayout):
    def __init__(self, context, dialog, index):
        from onegram.emulation.telegram_theme import Theme
        _FrameLayout.__init__(self, context)
        self._dialog = dialog
        self._index = index
        self.setBackground(Theme.createSelectorDrawable(_color('dialogButtonSelector', dialog._provider), 2))
        self.setPadding(_dp(23), 0, _dp(23), 0)
        self.setOnClickListener(self._clicked)

    def set_content(self, text, icon, color, icon_color):
        from onegram.emulation.android_graphics_color import PorterDuff, PorterDuffColorFilter
        from onegram.emulation.android_view import Gravity
        from onegram.emulation.telegram_messenger import LocaleController
        context = self.getContext()
        rtl = LocaleController.isRTL
        if icon:
            image = _ImageView(context)
            image.setImageResource(int(icon)) if isinstance(icon, int) else image.setImageDrawable(icon)
            image.setScaleType(_ImageView.ScaleType.CENTER)
            image.setColorFilter(PorterDuffColorFilter(icon_color if icon_color is not None else _color('dialogIcon', self._dialog._provider), PorterDuff.Mode.MULTIPLY))
            self.addView(image, _FrameLayout.LayoutParams(_dp(24), _dp(24), (Gravity.RIGHT if rtl else Gravity.LEFT) | Gravity.CENTER_VERTICAL))
        label = _TextView(context)
        label.setText(text)
        label.setTextSize(1, 16)
        label.setTextColor(color if color is not None else _color('dialogTextBlack', self._dialog._provider))
        label.setSingleLine(True)
        label.setGravity(Gravity.CENTER_VERTICAL | (Gravity.RIGHT if rtl else Gravity.LEFT))
        params = _FrameLayout.LayoutParams(-1, -1, Gravity.CENTER_VERTICAL)
        if icon:
            if rtl:
                params.rightMargin = _dp(49)
            else:
                params.leftMargin = _dp(49)
        self.addView(label, params)
        self._label = label

    def set_checked(self, checked):
        from onegram.emulation.android_graphics_color import PorterDuff, PorterDuffColorFilter
        from onegram.emulation.android_view import Gravity, View
        from onegram.emulation.telegram_messenger import LocaleController
        indicator = getattr(self, '_indicator', None)
        if indicator is None:
            indicator = _ImageView(self.getContext())
            indicator.setImageResource(_check_drawable())
            indicator.setScaleType(_ImageView.ScaleType.CENTER)
            indicator.setColorFilter(PorterDuffColorFilter(_color('dialogRadioBackgroundChecked', self._dialog._provider), PorterDuff.Mode.SRC_IN))
            self.addView(indicator, _FrameLayout.LayoutParams(_dp(24), _dp(24), (Gravity.LEFT if LocaleController.isRTL else Gravity.RIGHT) | Gravity.CENTER_VERTICAL))
            self._indicator = indicator
        indicator.setVisibility(View.VISIBLE if checked else View.INVISIBLE)

    def _clicked(self, view):
        dialog = self._dialog
        if dialog._choice_mode == 'multi':
            checked = self._index not in dialog._checked
            if checked:
                dialog._checked.add(self._index)
            else:
                dialog._checked.discard(self._index)
            self.set_checked(checked)
            listener = getattr(dialog, '_multi_listener', None)
            if listener is not None:
                _call(listener, 'onClick', dialog, self._index, checked)
            return
        if dialog._choice_mode == 'single':
            dialog._checked = {self._index}
            parent = self.getParent()
            for position in range(parent.getChildCount()):
                child = parent.getChildAt(position)
                if isinstance(child, _AlertItemCell):
                    child.set_checked(child._index == self._index)
        listener = dialog._items_listener
        if listener is not None:
            handler = getattr(listener, 'onClick', None)
            if handler is not None and not isinstance(listener, type):
                handler(dialog, self._index)
            else:
                listener(dialog, self._index)
        if dialog._choice_mode is None:
            dialog.dismiss()


def _check_drawable():
    from onegram.emulation import android_resources
    return android_resources.identifier('list_check', 'drawable')
