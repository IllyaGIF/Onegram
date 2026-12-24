import threading

from onegram import ui_bridge
from onegram.emulation.android_app import _call
from onegram.emulation.android_view import Gravity, View
from onegram.emulation.android_widget import FrameLayout, ImageView, LinearLayout, RelativeLayout, ScrollView, TextView
from onegram.jvm import JavaObject, java_class
import math
import random
from onegram.emulation.android_view import Gravity, MotionEvent, View
from onegram.emulation.android_widget import CheckBox, FrameLayout, ImageView, LinearLayout, RadioButton, TextView
from onegram.jvm import JavaObject, java_class, java_interface, signature, variants


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


def _size(value):
    value = float(value)
    return int(value) if value < 0 else _dp(value)


def _rtl():
    from onegram.emulation.telegram_messenger import LocaleController
    return bool(LocaleController.isRTL)


def _absolute(gravity):
    return Gravity.getAbsoluteGravity(int(gravity), 1 if _rtl() else 0)


@java_class('org.telegram.ui.Components.LinkSpanDrawable$LinksTextView')
class LinksTextView(TextView):
    def __init__(self, context, resources_provider=None):
        TextView.__init__(self, context)
        self._resources_provider = resources_provider

    def getTextPaddingTop(self):
        return self.getPaddingTop()


@java_class('org.telegram.ui.Components.LinkSpanDrawable')
class LinkSpanDrawable(JavaObject):
    LinksTextView = LinksTextView


@java_class('org.telegram.ui.Components.ViewHelper')
class ViewHelper(JavaObject):
    @signature('android.view.View', 'float', returns='void')
    def _uniform(view, padding):
        value = _dp(padding)
        view.setPadding(value, value, value, value)

    @signature('android.view.View', 'float', 'float', 'float', 'float', returns='void')
    def _sides(view, left, top, right, bottom):
        view.setPadding(_dp(left), _dp(top), _dp(right), _dp(bottom))

    setPadding = staticmethod(variants(_uniform, _sides))

    @staticmethod
    @signature('android.view.View', 'float', 'float', 'float', 'float', returns='void')
    def setPaddingRelative(view, start, top, end, bottom):
        view.setPaddingRelative(_dp(start), _dp(top), _dp(end), _dp(bottom))

    @staticmethod
    @signature('android.view.View', returns='int')
    def getPaddingStart(view):
        return view.getPaddingRight() if _rtl() else view.getPaddingLeft()

    @staticmethod
    @signature('android.view.View', returns='int')
    def getPaddingEnd(view):
        return view.getPaddingLeft() if _rtl() else view.getPaddingRight()


@java_class('org.telegram.ui.Components.LayoutHelper')
class LayoutHelper(JavaObject):
    MATCH_PARENT = -1
    WRAP_CONTENT = -2

    @staticmethod
    def getAbsoluteGravityStart():
        return Gravity.RIGHT if _rtl() else Gravity.LEFT

    @staticmethod
    def getAbsoluteGravityEnd():
        return Gravity.LEFT if _rtl() else Gravity.RIGHT

    @staticmethod
    def _margins(params, left, top, right, bottom):
        params.leftMargin = _dp(left)
        params.topMargin = _dp(top)
        params.rightMargin = _dp(right)
        params.bottomMargin = _dp(bottom)
        return params

    @staticmethod
    def createScroll(width, height, gravity, *margins):
        params = ScrollView.LayoutParams(_size(width), _size(height), int(gravity))
        if margins:
            LayoutHelper._margins(params, *margins)
        return params

    @staticmethod
    def createFrame(width, height, gravity=None, *margins):
        if gravity is None:
            return FrameLayout.LayoutParams(_size(width), _size(height))
        params = FrameLayout.LayoutParams(_size(width), _size(height), int(gravity))
        if margins:
            LayoutHelper._margins(params, *margins)
        return params

    @staticmethod
    def createFrameMarginPx(width, height, gravity, left, top, right, bottom):
        params = FrameLayout.LayoutParams(_size(width), _size(height), int(gravity))
        params.setMargins(int(left), int(top), int(right), int(bottom))
        return params

    @staticmethod
    def createFrameMatchParent():
        return LayoutHelper.createFrame(-1, -1)

    @staticmethod
    def createFrameRelatively(width, height, gravity, *margins):
        params = FrameLayout.LayoutParams(_size(width), _size(height), _absolute(gravity))
        if margins:
            start, top, end, bottom = margins
            params.leftMargin = _dp(end if _rtl() else start)
            params.topMargin = _dp(top)
            params.rightMargin = _dp(start if _rtl() else end)
            params.bottomMargin = _dp(bottom)
        return params

    @staticmethod
    def createRelative(width, height, *arguments):
        params = RelativeLayout.LayoutParams(_size(width), _size(height))
        count = len(arguments)
        margins = None
        align_parent = -1
        align_relative = -1
        anchor = -1
        if count >= 4:
            margins = arguments[:4]
            rest = arguments[4:]
            if len(rest) == 1:
                align_parent = rest[0]
            elif len(rest) == 2:
                align_relative, anchor = rest
            elif len(rest) == 3:
                align_parent, align_relative, anchor = rest
        elif count == 1:
            align_parent = arguments[0]
        elif count == 2:
            align_relative, anchor = arguments
        elif count == 3:
            align_parent, align_relative, anchor = arguments
        if align_parent >= 0:
            params.addRule(int(align_parent))
        if align_relative >= 0 and anchor >= 0:
            params.addRule(int(align_relative), int(anchor))
        if margins is not None:
            LayoutHelper._margins(params, *margins)
        return params

    @staticmethod
    def createLinear(width, height, *arguments):
        weight = 0.0
        gravity = -1
        margins = None
        values = list(arguments)
        if len(values) in (1, 2, 5, 6) and values and isinstance(values[0], float):
            weight = values.pop(0)
        if len(values) == 6 and isinstance(values[0], float):
            weight = values.pop(0)
        if len(values) in (1, 5):
            gravity = int(values.pop(0))
        if len(values) == 4:
            margins = values
        elif len(values) == 1:
            gravity = int(values[0])
        params = LinearLayout.LayoutParams(_size(width), _size(height), float(weight))
        if gravity != -1:
            params.gravity = gravity
        if margins is not None:
            LayoutHelper._margins(params, *margins)
        return params

    @staticmethod
    def createLinearRelatively(width, height, gravity, *margins):
        params = LinearLayout.LayoutParams(_size(width), _size(height))
        params.gravity = _absolute(gravity)
        if margins:
            start, top, end, bottom = margins
            params.leftMargin = _dp(end if _rtl() else start)
            params.topMargin = _dp(top)
            params.rightMargin = _dp(start if _rtl() else end)
            params.bottomMargin = _dp(bottom)
        return params

    @staticmethod
    def measureSpecExactly(px):
        from onegram.emulation.android_view import MeasureSpec
        return MeasureSpec.makeMeasureSpec(int(px), MeasureSpec.EXACTLY)

    @staticmethod
    def measureSpecExactlyDp(value):
        return LayoutHelper.measureSpecExactly(_dp(value))


_RAW_ICONS = {
    'info': 'msg_info', 'chats_infotip': 'msg_info', 'error': 'msg_warning', 'done': 'floating_check',
    'contact_check': 'floating_check', 'copy': 'msg_copy', 'forward': 'msg_forward', 'ic_pin': 'msg_pin',
    'ic_unpin': 'msg_unpin', 'ic_delete': 'msg_delete', 'ic_download': 'msg_download', 'ic_save_to_gallery': 'msg_gallery',
    'ic_save_to_music': 'msg_download', 'saved_messages': 'msg_saved', 'ic_ban': 'msg_block', 'ic_admin': 'msg_admins',
    'fire_on': 'msg_secret', 'voip_invite': 'msg_link', 'filter_new': 'msg_addfolder', 'link': 'msg_link',
    'ic_mute': 'msg_mute', 'ic_unmute': 'msg_unmute', 'ic_save_to_gifs': 'msg_gif',
}


def bulletin_icon(value):
    from onegram.emulation import android_resources
    if value is None or value == 0:
        return None
    if hasattr(value, 'draw'):
        return value
    raw_name = android_resources.name_of(value, 'raw') if isinstance(value, int) else str(value)
    if raw_name is not None and raw_name in _RAW_ICONS:
        return android_resources.drawable(_RAW_ICONS[raw_name])
    drawable_name = raw_name if raw_name is not None else android_resources.name_of(value, 'drawable')
    if drawable_name is not None:
        return android_resources.drawable(drawable_name)
    return android_resources.drawable(value)


@java_class('org.telegram.ui.Components.Bulletin$Layout')
class BulletinLayout(FrameLayout):
    def __init__(self, context=None, provider=None):
        from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
        from onegram.emulation.telegram_theme import Theme, key, surface_radius
        FrameLayout.__init__(self, context)
        self.resourcesProvider = provider
        self._background = GradientDrawable()
        self._background.setCornerRadius(_dp(surface_radius('notice', 10)))
        self._background.setColor(Theme.getColor(key('undo_background'), provider))
        self.setBackground(self._background)
        self.setMinimumHeight(_dp(48))
        self.bulletin = None

    def getThemedColor(self, identifier):
        from onegram.emulation.telegram_theme import Theme
        return Theme.getColor(identifier, self.resourcesProvider)

    def setBackground(self, *arguments):
        if len(arguments) == 2 and isinstance(arguments[0], int):
            self._background.setColor(int(arguments[0]))
            self._background.setCornerRadius(_dp(arguments[1]))
            FrameLayout.setBackground(self, self._background)
            return
        FrameLayout.setBackground(self, arguments[0])

    def onShow(self):
        pass

    def onHide(self):
        pass

    def onEnterTransitionEnd(self):
        pass

    def onExitTransitionEnd(self):
        pass

    def isTransitionRunning(self):
        return False

    def getAccessibilityText(self):
        return None


@java_class('org.telegram.ui.Components.Bulletin$Button')
class BulletinButton(FrameLayout):
    def onAttach(self, layout, bulletin):
        pass

    def onDetach(self, layout):
        pass


@java_class('org.telegram.ui.Components.Bulletin$UndoButton')
class UndoButton(BulletinButton):
    def __init__(self, context, text=False, *arguments):
        from onegram.emulation.telegram_messenger import AndroidUtilities, LocaleController
        from onegram.emulation.telegram_theme import Theme, key
        FrameLayout.__init__(self, context)
        self._undo = None
        self._delegate = None
        self._is_undone = False
        self._bulletin = None
        label = TextView(context)
        label.setText(LocaleController.getString('Undo'))
        label.setTextColor(Theme.getColor(key('undo_cancelColor')))
        label.setTextSize(1, 14)
        label.setTypeface(AndroidUtilities.bold())
        label.setGravity(Gravity.CENTER)
        label.setPadding(_dp(12), 0, _dp(12), 0)
        self._label = label
        self.addView(label, LayoutHelper.createFrameRelatively(-2, -2, Gravity.CENTER_VERTICAL, 8, 0, 8, 0))
        self.setOnClickListener(lambda view: self.undo())

    def setText(self, text):
        self._label.setText(text)
        return self

    def setUndoAction(self, runnable):
        self._undo = runnable
        return self

    def setDelayedAction(self, runnable):
        self._delegate = runnable
        return self

    def undo(self):
        if self._bulletin is not None:
            self._is_undone = True
            if self._undo is not None:
                _call(self._undo, 'run')
            self._bulletin.hide()

    def onAttach(self, layout, bulletin):
        self._bulletin = bulletin

    def onDetach(self, layout):
        self._bulletin = None
        if self._delegate is not None and not self._is_undone:
            _call(self._delegate, 'run')

    def isUndone(self):
        return self._is_undone


@java_class('org.telegram.ui.Components.Bulletin$ButtonLayout')
class ButtonLayout(BulletinLayout):
    def __init__(self, context=None, provider=None):
        BulletinLayout.__init__(self, context, provider)
        self._button = None

    def setButton(self, button):
        if self._button is not None:
            self.removeView(self._button)
        self._button = button
        if button is not None:
            self.addView(button, FrameLayout.LayoutParams(-2, -1, (Gravity.LEFT if _rtl() else Gravity.RIGHT) | Gravity.CENTER_VERTICAL))
            for child_index in range(self.getChildCount()):
                child = self.getChildAt(child_index)
                if child is not button and isinstance(child, TextView):
                    params = child.getLayoutParams()
                    if _rtl():
                        params.leftMargin = max(params.leftMargin, _dp(80))
                    else:
                        params.rightMargin = max(params.rightMargin, _dp(80))
                    child.setLayoutParams(params)

    def getButton(self):
        return self._button


def _icon_view(context, color):
    from onegram.emulation.android_graphics_color import PorterDuff, PorterDuffColorFilter
    image = ImageView(context)
    image.setScaleType(ImageView.ScaleType.CENTER)
    image.setColorFilter(PorterDuffColorFilter(color, PorterDuff.Mode.SRC_IN))
    return image


@java_class('org.telegram.ui.Components.Bulletin$SimpleLayout')
class SimpleLayout(ButtonLayout):
    def __init__(self, context=None, provider=None):
        from onegram.emulation.telegram_theme import key
        ButtonLayout.__init__(self, context, provider)
        color = self.getThemedColor(key('undo_infoColor'))
        self.imageView = _icon_view(context, color)
        self.addView(self.imageView, LayoutHelper.createFrameRelatively(24, 24, Gravity.START | Gravity.CENTER_VERTICAL, 16, 12, 16, 12))
        self.textView = TextView(context)
        self.textView.setSingleLine(True)
        self.textView.setTextColor(color)
        self.textView.setTextSize(1, 15)
        self.addView(self.textView, LayoutHelper.createFrameRelatively(-2, -2, Gravity.START | Gravity.CENTER_VERTICAL, 56, 0, 16, 0))

    def getAccessibilityText(self):
        return self.textView.getText()


@java_class('org.telegram.ui.Components.Bulletin$LottieLayout')
class LottieLayout(ButtonLayout):
    def __init__(self, context=None, provider=None, *arguments):
        from onegram.emulation.telegram_theme import key
        ButtonLayout.__init__(self, context, provider)
        if arguments and isinstance(arguments[0], int):
            self._background.setColor(int(arguments[0]))
        color = int(arguments[1]) if len(arguments) > 1 else self.getThemedColor(key('undo_infoColor'))
        self.imageView = _icon_view(context, color)
        self.addView(self.imageView, LayoutHelper.createFrameRelatively(56, 48, Gravity.START | Gravity.CENTER_VERTICAL))
        self.textView = TextView(context)
        self.textView.setTextColor(color)
        self.textView.setTextSize(1, 15)
        self.textView.setMaxLines(2)
        self.addView(self.textView, LayoutHelper.createFrameRelatively(-2, -2, Gravity.START | Gravity.CENTER_VERTICAL, 56, 8, 16, 8))
        self._text_color = color

    def setAnimation(self, resource, *arguments):
        drawable = bulletin_icon(resource)
        self.imageView.setImageDrawable(drawable)

    def setIconPaddingBottom(self, padding):
        self.imageView.setPadding(0, 0, 0, _dp(padding))

    def setTextColor(self, color):
        self.textView.setTextColor(color)
        self._text_color = color

    def getAccessibilityText(self):
        return self.textView.getText()


@java_class('org.telegram.ui.Components.Bulletin$TwoLineLottieLayout')
class TwoLineLottieLayout(ButtonLayout):
    def __init__(self, context=None, provider=None, *arguments):
        from onegram.emulation.telegram_theme import key
        from onegram.emulation.telegram_messenger import AndroidUtilities
        ButtonLayout.__init__(self, context, provider)
        color = self.getThemedColor(key('undo_infoColor'))
        self.imageView = _icon_view(context, color)
        self.addView(self.imageView, LayoutHelper.createFrameRelatively(56, 48, Gravity.START | Gravity.CENTER_VERTICAL))
        column = LinearLayout(context)
        column.setOrientation(LinearLayout.VERTICAL)
        self.titleTextView = TextView(context)
        self.titleTextView.setSingleLine(True)
        self.titleTextView.setTextColor(color)
        self.titleTextView.setTextSize(1, 14)
        self.titleTextView.setTypeface(AndroidUtilities.bold())
        column.addView(self.titleTextView)
        self.subtitleTextView = TextView(context)
        self.subtitleTextView.setTextColor(color)
        self.subtitleTextView.setTextSize(1, 13)
        self.subtitleTextView.setMaxLines(2)
        column.addView(self.subtitleTextView)
        self.addView(column, LayoutHelper.createFrameRelatively(-2, -2, Gravity.START | Gravity.CENTER_VERTICAL, 56, 8, 12, 8))

    def setAnimation(self, resource, *arguments):
        self.imageView.setImageDrawable(bulletin_icon(resource))

    def hideImage(self):
        self.imageView.setVisibility(View.GONE)
        column = self.titleTextView.getParent()
        params = column.getLayoutParams()
        if _rtl():
            params.rightMargin = _dp(12)
        else:
            params.leftMargin = _dp(12)
        column.setLayoutParams(params)

    def getAccessibilityText(self):
        return '%s.\n%s' % (self.titleTextView.getText(), self.subtitleTextView.getText())


@java_class('org.telegram.ui.Components.Bulletin$TwoLineLayout')
class TwoLineLayout(TwoLineLottieLayout):
    pass


@java_class('org.telegram.ui.Components.Bulletin$MultiLineLayout')
class MultiLineLayout(ButtonLayout):
    def __init__(self, context=None, provider=None):
        from onegram.emulation.telegram_theme import key
        ButtonLayout.__init__(self, context, provider)
        color = self.getThemedColor(key('undo_infoColor'))
        self.imageView = _icon_view(context, color)
        self.addView(self.imageView, LayoutHelper.createFrameRelatively(30, 30, Gravity.START | Gravity.CENTER_VERTICAL, 12, 8, 12, 8))
        self.textView = TextView(context)
        self.textView.setPadding(0, _dp(8), 0, _dp(8))
        self.textView.setTextColor(color)
        self.textView.setTextSize(1, 15)
        self.addView(self.textView, LayoutHelper.createFrameRelatively(-1, -2, Gravity.START | Gravity.CENTER_VERTICAL, 56, 0, 16, 0))


class _BulletinState(object):
    lock = threading.RLock()
    visible = None


@java_class('org.telegram.ui.Components.Bulletin')
class Bulletin(JavaObject):
    DURATION_SHORT = 1500
    DURATION_LONG = 2750
    DURATION_PROLONG = 5000
    TYPE_STICKER = 0
    TYPE_ERROR = 1
    TYPE_BIO_CHANGED = 2
    TYPE_NAME_CHANGED = 3
    TYPE_ERROR_SUBTITLE = 4
    TYPE_APP_ICON = 5
    TYPE_SUCCESS = 6
    Layout = BulletinLayout
    ButtonLayout = ButtonLayout
    SimpleLayout = SimpleLayout
    LottieLayout = LottieLayout
    TwoLineLottieLayout = TwoLineLottieLayout
    TwoLineLayout = TwoLineLayout
    MultiLineLayout = MultiLineLayout
    UndoButton = UndoButton
    Button = BulletinButton

    def __init__(self, container, layout, duration):
        self._container = container
        self.layout = layout
        self.duration = int(duration)
        self._showing = False
        self._overlay = None
        self._hide_listener = None
        self._can_hide = True
        self._token = None
        self.tag = 0
        layout.bulletin = self

    @staticmethod
    def make(container, layout, duration):
        return Bulletin(container, layout, duration)

    @staticmethod
    def getVisibleBulletin():
        with _BulletinState.lock:
            return _BulletinState.visible

    @staticmethod
    def hideVisible(*arguments):
        visible = Bulletin.getVisibleBulletin()
        if visible is not None:
            visible.hide()

    def setDuration(self, duration):
        self.duration = int(duration)
        return self

    def setTag(self, tag):
        self.tag = int(tag)
        return self

    def hideAfterBottomSheet(self, value):
        return self

    def setOnHideListener(self, listener):
        self._hide_listener = listener
        return self

    def setCanHide(self, value):
        self._can_hide = bool(value)
        if value and self._showing and self._token is None:
            self._schedule_hide()

    def getLayout(self):
        return self.layout

    def isShowing(self):
        return self._showing

    def show(self, *arguments):
        from onegram.emulation import android_window
        from onegram.native import native_views
        if native_views.available() and not native_views.on_main():
            native_views.post(lambda: self.show(*arguments))
            return self
        with _BulletinState.lock:
            previous = _BulletinState.visible
            _BulletinState.visible = self
        if previous is not None and previous is not self:
            previous.hide()
        self._showing = True
        self._overlay = android_window.BottomOverlay(self.layout, _dp(8), self._swiped)
        self._overlay.show()
        button = self.layout.getButton() if hasattr(self.layout, 'getButton') else None
        if isinstance(button, BulletinButton):
            button.onAttach(self.layout, self)
        self.layout.onShow()
        self.layout.setTranslationY(_dp(80))
        self.layout.animate().translationY(0).setDuration(250).start()
        self._schedule_hide()
        return self

    def _schedule_hide(self):
        if self.duration < 0 or not self._can_hide:
            return
        from onegram.native import native_views
        token = object()
        self._token = token

        def expire():
            if self._token is token:
                self.hide()
        native_views.post(expire, self.duration / 1000.0)

    def _swiped(self):
        self.hide()

    def hide(self, *arguments):
        if not self._showing:
            return
        from onegram.native import native_views
        if native_views.available() and not native_views.on_main():
            native_views.post(self.hide)
            return
        self._showing = False
        self._token = None
        with _BulletinState.lock:
            if _BulletinState.visible is self:
                _BulletinState.visible = None
        overlay = self._overlay
        self._overlay = None
        layout = self.layout

        def finish():
            if overlay is not None:
                overlay.dismiss()
            button = layout.getButton() if hasattr(layout, 'getButton') else None
            if isinstance(button, BulletinButton):
                button.onDetach(layout)
            layout.onHide()
            if self._hide_listener is not None:
                _call(self._hide_listener, 'run')
        animated = arguments[0] if arguments and isinstance(arguments[0], bool) else True
        if animated and native_views.available():
            layout.animate().translationY(_dp(80)).alpha(0.0).setDuration(200).withEndAction(finish).start()
        else:
            finish()


def _reading_duration(text, subtitle=None):
    length = len(str(text)) + (len(str(subtitle)) if subtitle is not None else 0)
    return Bulletin.DURATION_SHORT if length < 20 else Bulletin.DURATION_LONG


def _tagged(text):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.replaceTags(str(text)) if text is not None else text


def _strings():
    from onegram.emulation.telegram_messenger import LocaleController
    return LocaleController


@java_class('org.telegram.ui.Components.BulletinFactory')
class BulletinFactory(JavaObject):
    @java_class('org.telegram.ui.Components.BulletinFactory$FileType')
    class FileType(JavaObject):
        def __init__(self, name, key, icon):
            self._name = name
            self._key = key
            self._icon = icon

        def name(self):
            return self._name

    def __init__(self, container=None, provider=None):
        self._container = container
        self._provider = provider

    @staticmethod
    def of(container, provider=None):
        return BulletinFactory(container, provider)

    @staticmethod
    def global_():
        return BulletinFactory(None, None)

    @staticmethod
    def canShowBulletin(fragment):
        return True

    def _context(self):
        from onegram.emulation import telegram_core
        return telegram_core.application_context()

    def create(self, layout, duration):
        return Bulletin(self._container, layout, duration)

    def _simple(self, icon, text, subtitle=None, button=None, action=None, duration=None, max_lines=None):
        if duration is None:
            duration = _reading_duration(text, subtitle)
        if subtitle is not None:
            layout = TwoLineLottieLayout(self._context(), self._provider)
            layout.titleTextView.setText(text)
            layout.subtitleTextView.setText(subtitle)
        else:
            layout = LottieLayout(self._context(), self._provider)
            layout.textView.setText(text)
            if max_lines is not None:
                layout.textView.setMaxLines(int(max_lines))
        if icon is not None:
            layout.setAnimation(icon)
        else:
            layout.imageView.setVisibility(View.GONE)
        if button is not None:
            undo = UndoButton(self._context(), True)
            undo.setText(button)
            undo.setUndoAction(action)
            layout.setButton(undo)
        return Bulletin(self._container, layout, duration)

    def createSimpleBulletin(self, *arguments):
        values = list(arguments)
        icon = None
        if values and (isinstance(values[0], int) and not isinstance(values[0], bool) or hasattr(values[0], 'draw')):
            icon = values.pop(0)
        elif values and hasattr(values[0], 'getConstructor'):
            values.pop(0)
        text = values.pop(0) if values else ''

        def kind(value):
            if isinstance(value, bool):
                return 'B'
            if isinstance(value, int):
                return 'I'
            if isinstance(value, str) or hasattr(value, 'getSpans') or value is None:
                return 'S'
            return 'R'
        signature = ''.join(kind(value) for value in values)
        subtitle = button = action = max_lines = None
        duration = None
        if signature in ('', 'SR', 'SIR', 'SIBR'):
            text = _tagged(text)
        if icon is None:
            duration = Bulletin.DURATION_PROLONG
        elif not isinstance(icon, int):
            duration = Bulletin.DURATION_LONG
        if signature == 'I':
            max_lines = values[0]
        elif signature == 'II':
            max_lines, duration = values
        elif signature == 'S':
            subtitle = values[0]
        elif signature == 'SR':
            button, action = values
        elif signature == 'SSR':
            subtitle, button, action = values
        elif signature == 'SIR':
            button, duration, action = values
        elif signature == 'SIBR':
            button, duration, _flag, action = values
        elif signature:
            raise TypeError('createSimpleBulletin has no overload for (%s)' % signature)
        return self._simple(icon, text, subtitle, button, action, duration, max_lines)

    def createSimpleBulletinWithIconSize(self, icon, text, size):
        return self._simple(icon, _tagged(text))

    def createSimpleBulletinDetail(self, icon, text):
        return self._simple(icon, text, max_lines=4)

    def createImageBulletin(self, icon, title):
        return self._simple(icon, title, duration=Bulletin.DURATION_PROLONG, max_lines=4)

    def createSimpleLargeBulletin(self, icon, title, subtitle):
        return self._simple(icon, title, subtitle, duration=Bulletin.DURATION_PROLONG)

    def createUndoBulletin(self, text, *arguments):
        subtitle = None
        values = list(arguments)
        if values and (isinstance(values[0], str) or hasattr(values[0], 'getSpans')):
            subtitle = values.pop(0)
        if values and isinstance(values[0], bool):
            values.pop(0)
        on_undo = values[0] if values else None
        on_action = values[1] if len(values) > 1 else None
        layout = TwoLineLottieLayout(self._context(), self._provider) if subtitle is not None else LottieLayout(self._context(), self._provider)
        if subtitle is not None:
            layout.titleTextView.setText(text)
            layout.subtitleTextView.setText(subtitle)
            layout.hideImage()
        else:
            layout.textView.setText(text)
            layout.imageView.setVisibility(View.GONE)
        button = UndoButton(self._context(), True)
        button.setUndoAction(on_undo)
        button.setDelayedAction(on_action)
        layout.setButton(button)
        return Bulletin(self._container, layout, Bulletin.DURATION_PROLONG)

    def createErrorBulletin(self, message, provider=None):
        return self._simple(_raw('chats_infotip'), _tagged(message), duration=Bulletin.DURATION_SHORT)

    def createErrorBulletinSubtitle(self, message, description, provider=None):
        return self._simple(_raw('chats_infotip'), message, description, duration=Bulletin.DURATION_SHORT)

    def createSuccessBulletin(self, message, provider=None):
        return self._simple(_raw('contact_check'), message, duration=Bulletin.DURATION_SHORT)

    def createCopyBulletin(self, message, provider=None):
        return self._simple(_raw('copy'), message, duration=Bulletin.DURATION_SHORT)

    def createCopyLinkBulletin(self, *arguments):
        strings = _strings()
        if arguments and isinstance(arguments[0], str):
            return self._simple(_raw('voip_invite'), arguments[0], duration=Bulletin.DURATION_SHORT)
        private = bool(arguments[0]) if arguments else False
        if private:
            return self._simple(_raw('voip_invite'), strings.getString('LinkCopied'), strings.getString('LinkCopiedPrivateInfo'), duration=Bulletin.DURATION_LONG)
        return self._simple(_raw('voip_invite'), strings.getString('LinkCopied'), duration=Bulletin.DURATION_SHORT)

    def createReportSent(self, provider=None):
        return self._simple(_raw('chats_infotip'), _strings().getString('ReportChatSent'), duration=Bulletin.DURATION_SHORT)

    def createDownloadBulletin(self, file_type, *arguments):
        strings = _strings()
        count = arguments[0] if arguments and isinstance(arguments[0], int) else 1
        key = getattr(file_type, '_key', 'PhotoSavedHint')
        text = strings.formatPluralString(key + 's', count) if count > 1 and strings.getString(key + 's_one') != 'LOC_ERR:' + key + 's_one' else strings.getString(key)
        return self._simple(getattr(file_type, '_icon', _raw('ic_download')), text, duration=Bulletin.DURATION_SHORT)

    def createUsersBulletin(self, users, text, *arguments):
        subtitle = arguments[0] if arguments and (isinstance(arguments[0], str) or hasattr(arguments[0], 'getSpans')) else None
        return self._simple(_raw('contact_check'), text, subtitle)

    def createChatsBulletin(self, chats, text, subtitle=None):
        return self._simple(_raw('contact_check'), text, subtitle)

    def createEmojiBulletin(self, emoji, text, *arguments):
        subtitle = None
        button = None
        action = None
        for argument in arguments:
            if callable(argument) or hasattr(argument, 'run'):
                action = argument
            elif subtitle is None and len(arguments) == 1:
                subtitle = argument
            elif button is None:
                button = argument
        return self._simple(None, _tagged(text), subtitle, button, action, Bulletin.DURATION_LONG if subtitle is None else None)

    def createStaticEmojiBulletin(self, document, text):
        return self._simple(None, text, duration=Bulletin.DURATION_LONG, max_lines=3)

    def createCaptionLimitBulletin(self, count, callback):
        strings = _strings()
        return self._simple(None, strings.formatPluralString('ChannelCaptionLimitPremiumPromo', count), None, strings.getString('PremiumMore'), callback, Bulletin.DURATION_PROLONG)

    def createRestrictVoiceMessagesPremiumBulletin(self):
        return self._simple(_raw('voip_invite'), _strings().getString('PrivacyVoiceMessagesPremiumOnly'))

    @staticmethod
    def createMuteBulletin(fragment, *arguments):
        strings = _strings()
        muted = arguments[0] if arguments and isinstance(arguments[0], bool) else True
        if arguments and isinstance(arguments[0], int) and not isinstance(arguments[0], bool):
            muted = arguments[0] != 4
        text = strings.getString('NotificationsMutedHint' if muted else 'NotificationsUnmutedHint')
        return BulletinFactory()._simple(_raw('ic_mute' if muted else 'ic_unmute'), text, duration=Bulletin.DURATION_SHORT)

    @staticmethod
    def createPinMessageBulletin(fragment, pinned, *arguments):
        strings = _strings()
        return BulletinFactory()._simple(_raw('ic_pin' if pinned else 'ic_unpin'), strings.getString('MessagePinnedHint' if pinned else 'MessageUnpinnedHint'), duration=Bulletin.DURATION_SHORT)

    @staticmethod
    def createSaveToGalleryBulletin(fragment, video, *arguments):
        strings = _strings()
        return BulletinFactory()._simple(_raw('ic_save_to_gallery'), strings.getString('VideoSavedHint' if video else 'PhotoSavedHint'), duration=Bulletin.DURATION_SHORT)



setattr(BulletinFactory, 'global', staticmethod(BulletinFactory.global_))


def _raw(name):
    return name


for _name, _key, _icon in (('PHOTO', 'PhotoSavedHint', 'ic_save_to_gallery'), ('PHOTOS', 'PhotosSavedHint', 'ic_save_to_gallery'),
                           ('VIDEO', 'VideoSavedHint', 'ic_save_to_gallery'), ('VIDEOS', 'VideosSavedHint', 'ic_save_to_gallery'),
                           ('MEDIA', 'MediaSavedHint', 'ic_save_to_gallery'), ('PHOTO_TO_DOWNLOADS', 'PhotoSavedToDownloadsHint', 'ic_download'),
                           ('VIDEO_TO_DOWNLOADS', 'VideoSavedToDownloadsHint', 'ic_download'), ('GIF', 'GifSavedHint', 'ic_save_to_gifs'),
                           ('GIF_TO_DOWNLOADS', 'GifSavedToDownloadsHint', 'ic_download'), ('AUDIO', 'AudioSavedHint', 'ic_save_to_music'),
                           ('AUDIOS', 'AudiosSavedHint', 'ic_save_to_music'), ('UNKNOWN', 'FileSavedHint', 'ic_download'),
                           ('UNKNOWNS', 'FilesSavedHint', 'ic_download')):
    setattr(BulletinFactory.FileType, _name, BulletinFactory.FileType(_name, _key, _icon))



def _color(name):
    from onegram.emulation.telegram_theme import color_by_name
    return color_by_name(name)


def _invoke(target, method, *args):
    from onegram.emulation.android_app import _call
    return _call(target, method, *args) if target is not None else None


@java_interface('org.telegram.ui.Components.SeekBarView$SeekBarViewDelegate')
class SeekBarViewDelegate(JavaObject):
    def onSeekBarDrag(self, stop, progress):
        raise NotImplementedError

    def onSeekBarPressed(self, pressed):
        raise NotImplementedError

    def getContentDescription(self):
        return None



@java_class('org.telegram.ui.Components.SeekBarView')
class SeekBarView(View):
    SeekBarViewDelegate = SeekBarViewDelegate

    def __init__(self, context, provider=None):
        from onegram.emulation.android_graphics_paint import Paint
        View.__init__(self, context)
        self._progress = 0.0
        self._delegate = None
        self._report_changes = False
        self._pressed = False
        self._track_color = _color('switchTrack')
        self._fill_color = _color('windowBackgroundWhiteBlueText')
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self.setWillNotDraw(False)

    def setDelegate(self, delegate):
        self._delegate = delegate

    def setReportChanges(self, report):
        self._report_changes = bool(report)

    def setColors(self, track_color, fill_color, *args):
        self._track_color = int(track_color)
        self._fill_color = int(fill_color)
        self.invalidate()

    def setProgress(self, value, animated=False):
        self._progress = max(0.0, min(1.0, float(value)))
        self.invalidate()

    def getProgress(self):
        return self._progress

    def isDragging(self):
        return self._pressed

    def onTouchEvent(self, event):
        if not self.isEnabled():
            return False
        action = event.getAction() & 255
        if action == MotionEvent.ACTION_DOWN:
            self._pressed = True
            _invoke(self._delegate, 'onSeekBarPressed', True)
        elif action not in (MotionEvent.ACTION_MOVE, MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL) or not self._pressed:
            return False
        if action != MotionEvent.ACTION_CANCEL:
            left, right = _dp(12), max(_dp(12) + 1, self.getWidth() - _dp(12))
            progress = max(0.0, min(1.0, (event.getX() - left) / (right - left)))
            changed = progress != self._progress
            self.setProgress(progress)
            if changed and self._report_changes and action != MotionEvent.ACTION_UP:
                _invoke(self._delegate, 'onSeekBarDrag', False, progress)
            if action == MotionEvent.ACTION_UP:
                _invoke(self._delegate, 'onSeekBarDrag', True, progress)
        if action in (MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL):
            self._pressed = False
            _invoke(self._delegate, 'onSeekBarPressed', False)
        return True

    def onDraw(self, canvas):
        width = self.getWidth()
        center = self.getHeight() / 2.0
        left, right = _dp(12), max(_dp(12), width - _dp(12))
        self._paint.setColor(self._track_color)
        canvas.drawRoundRect(float(left), float(center - _dp(1)), float(right), float(center + _dp(1)), float(_dp(1)), float(_dp(1)), self._paint)
        pos = left + (right - left) * self._progress
        self._paint.setColor(self._fill_color)
        canvas.drawRoundRect(float(left), float(center - _dp(1)), float(pos), float(center + _dp(1)), float(_dp(1)), float(_dp(1)), self._paint)
        canvas.drawCircle(float(pos), float(center), float(_dp(7 if self._pressed else 6)), self._paint)



@java_class('org.telegram.ui.Components.LineProgressView')
class LineProgressView(View):
    def __init__(self, context, *args):
        from onegram.emulation.android_graphics_paint import Paint
        View.__init__(self, context)
        self._progress = 0.0
        self._color = _color('windowBackgroundWhiteBlueText')
        self._background_color = _color('divider')
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)
        self.setWillNotDraw(False)

    def setProgress(self, progress, animated=False):
        self._progress = max(0.0, min(1.0, float(progress)))
        self.invalidate()

    def getProgress(self):
        return self._progress

    def setProgressColor(self, color):
        self._color = int(color)
        self.invalidate()

    def setBackColor(self, color):
        self._background_color = int(color)
        self.invalidate()

    def onDraw(self, canvas):
        width, height = float(self.getWidth()), float(self.getHeight())
        top = (height - _dp(3)) / 2
        self._paint.setColor(self._background_color)
        canvas.drawRect(0.0, top, width, top + _dp(3), self._paint)
        self._paint.setColor(self._color)
        canvas.drawRect(0.0, top, width * self._progress, top + _dp(3), self._paint)



@java_class('org.telegram.ui.Components.AnimatedTextView')
class AnimatedTextView(TextView):
    def __init__(self, context, *args):
        TextView.__init__(self, context)
        self._duration = 220
        self._diff_threshold = 0

    def setText(self, text, animated=False, *args):
        previous = self.getText()
        TextView.setText(self, text)
        if animated and str(previous) != str(text):
            self.setAlpha(0.65)
            self.animate().alpha(1.0).setDuration(self._duration).start()

    def setAnimationProperties(self, duration, delay=0, interpolator=None):
        self._duration = max(0, int(duration))

    def setTextSize(self, *args):
        TextView.setTextSize(self, *args)

    def setMaxWidth(self, width):
        TextView.setMaxWidth(self, width)



@java_class('org.telegram.ui.Components.ChatAvatarContainer')
class ChatAvatarContainer(FrameLayout):
    def __init__(self, context, parent=None, *args):
        FrameLayout.__init__(self, context)
        self.parentFragment = parent
        self.avatarImageView = ImageView(context)
        self.titleTextView = TextView(context)
        self.subtitleTextView = TextView(context)
        self.titleTextView.setTextSize(1, 18)
        self.subtitleTextView.setTextSize(1, 13)
        self.addView(self.avatarImageView, FrameLayout.LayoutParams(_dp(40), _dp(40), Gravity.LEFT | Gravity.CENTER_VERTICAL))
        self.addView(self.titleTextView, FrameLayout.LayoutParams(-2, _dp(23), Gravity.LEFT | Gravity.TOP))
        self.addView(self.subtitleTextView, FrameLayout.LayoutParams(-2, _dp(20), Gravity.LEFT | Gravity.BOTTOM))
        self._native_status = ''
        self._native_typing = ''
        self._native_event = False
        self._native_click = None

    def setTitle(self, text, *args):
        self.titleTextView.setText(text)

    def setSubtitle(self, text, *args):
        self.subtitleTextView.setText(text)
        self._publish_subtitle()

    @signature(returns='void')
    def _update_subtitle(self):
        self.updateSubtitle(False)

    @signature('boolean', returns='void')
    def _update_subtitle_animated(self, animated):
        self.subtitleTextView.setText(self._native_typing or self._native_status)
        self._publish_subtitle()

    updateSubtitle = variants(_update_subtitle, _update_subtitle_animated)

    @signature(returns='boolean')
    def onAvatarClick(self):
        return False

    @signature('boolean', returns='void')
    def _open_profile(self, by_avatar):
        self.openProfile(by_avatar, True, False)

    @signature('boolean', 'boolean', 'boolean', returns='void')
    def _open_profile_full(self, by_avatar, from_chat_animation, remove_last):
        if self._native_click is not None:
            self._native_click.append(bool(by_avatar))
            return
        controller = self._bridged_controller()
        if controller is None:
            from onegram.emulation.java_lang import UnsupportedOperationException
            raise UnsupportedOperationException('ChatAvatarContainer.openProfile requires a ChatActivity bridged to a native conversation')
        port = ui_bridge.port()
        port.post_to_main(lambda: port.open_chat_profile(controller))

    openProfile = variants(_open_profile, _open_profile_full)

    def _bridged_controller(self):
        from onegram.emulation.telegram_native_fragment import BridgedFragment
        fragment = self.parentFragment
        return fragment._controller if isinstance(fragment, BridgedFragment) else None

    def _subtitle_text(self):
        text = self.subtitleTextView.getText()
        return '' if text is None else str(text)

    def _publish_subtitle(self):
        if self._native_event:
            return
        controller = self._bridged_controller()
        if controller is None:
            return
        text = self._subtitle_text()
        override = None if text == (self._native_typing or self._native_status) else text
        port = ui_bridge.port()
        port.post_to_main(lambda: port.apply_header_subtitle(controller, override))

    def _native_subtitle(self, status, typing):
        self._native_status = '' if status is None else str(status)
        self._native_typing = '' if typing is None else str(typing)
        previous = self._native_event
        self._native_event = True
        try:
            self.updateSubtitle(False)
        finally:
            self._native_event = previous
        text = self._subtitle_text()
        return {'subtitle': text} if text != (self._native_typing or self._native_status) else {}

    def _native_avatar_click(self):
        previous = self._native_click
        click = []
        self._native_click = click
        try:
            if not self.onAvatarClick():
                self.openProfile(True)
        finally:
            self._native_click = previous
        return {} if click else {'cancelled': True}



ui_bridge.register_interest_class(ChatAvatarContainer, ui_bridge.INTEREST_CHAT_HEADER)
