from typing import Callable, Dict, List, Optional

from onegram import scope


def _ui(function):
    from onegram.native import native_views
    if native_views.on_main() or not native_views.available():
        return function()
    from onegram import objc
    return objc.run_on_main_sync(function)


class AlertDialogBuilder(object):
    ALERT_TYPE_MESSAGE = 0
    ALERT_TYPE_LOADING = 2
    ALERT_TYPE_SPINNER = 3
    BUTTON_POSITIVE = -1
    BUTTON_NEGATIVE = -2
    BUTTON_NEUTRAL = -3

    def __init__(self, context, progress_style: int = ALERT_TYPE_MESSAGE, resources_provider=None):
        from onegram.emulation.telegram_alert import AlertDialog
        self._context = context
        self._builder = AlertDialog.Builder(context, int(progress_style), resources_provider)
        self._dialog = None
        self._scope = scope.capture()

    def _wrap(self, listener, with_which=True):
        if listener is None:
            return None
        context = scope.capture()
        builder = self

        def callback(dialog, which=None, *arguments):
            if with_which:
                return context.run(listener, builder, which)
            return context.run(listener, builder)
        return callback

    def set_title(self, title: str):
        self._builder.setTitle(title)
        return self

    def set_message(self, message: str):
        self._builder.setMessage(message)
        return self

    def set_message_text_view_clickable(self, clickable: bool):
        self._builder.setMessageTextViewClickable(bool(clickable))
        return self

    def set_view(self, view, height: int = -2):
        self._builder.setView(view, height)
        return self

    def set_items(self, items: List[str], listener: Optional[Callable] = None, icons: Optional[List[int]] = None):
        callback = self._wrap(listener)
        if icons is not None:
            self._builder.setItems(list(items), list(icons), callback)
        else:
            self._builder.setItems(list(items), callback)
        return self

    def set_positive_button(self, text: str, listener: Optional[Callable] = None):
        self._builder.setPositiveButton(text, self._wrap(listener))
        return self

    def set_negative_button(self, text: str, listener: Optional[Callable] = None):
        self._builder.setNegativeButton(text, self._wrap(listener))
        return self

    def set_neutral_button(self, text: str, listener: Optional[Callable] = None):
        self._builder.setNeutralButton(text, self._wrap(listener))
        return self

    def make_button_red(self, button_type: int):
        if self._dialog is not None:
            self._dialog.makeRed(button_type)
        else:
            self._builder.makeRed(button_type)
        return self

    def set_on_back_button_listener(self, listener: Optional[Callable] = None):
        self._builder.setOnBackButtonListener(self._wrap(listener))
        return self

    def set_on_dismiss_listener(self, listener: Optional[Callable] = None):
        self._builder.setOnDismissListener(self._wrap(listener, False))
        return self

    def set_on_cancel_listener(self, listener: Optional[Callable] = None):
        self._builder.setOnCancelListener(self._wrap(listener, False))
        return self

    def set_top_image(self, res_id: int, background_color: int):
        self._builder.setTopImage(res_id, background_color)
        return self

    def set_top_drawable(self, drawable, background_color: int):
        self._builder.setTopImage(drawable, background_color)
        return self

    def set_top_animation(self, res_id: int, size: int, auto_repeat: bool, background_color: int, layer_colors: Optional[Dict[str, int]] = None):
        self._builder.setTopAnimation(res_id, size, auto_repeat, background_color)
        return self

    def set_top_animation_is_new(self, is_new: bool):
        self._builder.setTopAnimationIsNew(bool(is_new))
        return self

    def set_dim_enabled(self, enabled: bool):
        self._builder.setDimEnabled(bool(enabled))
        return self

    def set_dialog_button_color_key(self, theme_key: int):
        self._builder.setDialogButtonColorKey(theme_key)
        return self

    def set_blurred_background(self, blur: bool, blur_behind_if_possible: bool = True):
        self._builder.setBlurredBackground(bool(blur))
        return self

    def set_cancelable(self, cancelable: bool):
        dialog = self._dialog if self._dialog is not None else self._builder.create()
        dialog.setCancelable(bool(cancelable))
        return self

    def set_canceled_on_touch_outside(self, cancel: bool):
        dialog = self._dialog if self._dialog is not None else self._builder.create()
        dialog.setCanceledOnTouchOutside(bool(cancel))
        return self

    def create(self):
        if self._dialog is None:
            self._dialog = self._builder.create()
        return self

    def show(self):
        self.create()
        dialog = self._dialog
        _ui(dialog.show)
        return self

    def dismiss(self):
        dialog = self._dialog
        if dialog is not None:
            _ui(dialog.dismiss)

    def get_dialog(self):
        dialog = self._dialog
        if dialog is not None and dialog.isDismissed() and getattr(dialog, '_created', False):
            return None
        return dialog

    def get_button(self, button_type: int):
        return self._dialog.getButton(button_type) if self._dialog is not None else None

    def set_progress(self, progress: int):
        dialog = self._dialog if self._dialog is not None else self._builder.create()
        _ui(lambda: dialog.setProgress(int(progress)))
        return self

    def set_icon(self, res_id: int):
        return self.set_top_image(res_id, 0)

    def get_builder(self):
        return self._builder
