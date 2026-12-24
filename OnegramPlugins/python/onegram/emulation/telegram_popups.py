from onegram.emulation.android_app import Dialog, _call
from onegram.emulation.android_view import Gravity, View
from onegram.emulation.android_widget import FrameLayout, LinearLayout, TextView
from onegram.jvm import JavaObject, java_class


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


def _context(owner):
    if owner is None:
        from onegram.emulation.android_app import current_activity
        return current_activity()
    if hasattr(owner, 'getParentActivity'):
        return owner.getParentActivity() or _context(None)
    if hasattr(owner, 'getContext'):
        return owner.getContext() or _context(None)
    return owner


def _color(name):
    from onegram.emulation.telegram_theme import color_by_name
    return color_by_name(name)


@java_class('android.widget.PopupWindow')
class PopupWindow(JavaObject):
    INPUT_METHOD_FROM_FOCUSABLE = 0
    INPUT_METHOD_NEEDED = 1
    INPUT_METHOD_NOT_NEEDED = 2

    def __init__(self, *args):
        self._content = args[0] if args and isinstance(args[0], View) else None
        dimensions = args[1:] if self._content is not None else args
        self._width = int(dimensions[0]) if len(dimensions) > 0 and isinstance(dimensions[0], (int, float)) else -2
        self._height = int(dimensions[1]) if len(dimensions) > 1 and isinstance(dimensions[1], (int, float)) else -2
        self._focusable = bool(dimensions[2]) if len(dimensions) > 2 else False
        self._outside = False
        self._clipping = True
        self._touchable = True
        self._background = None
        self._animation = 0
        self._elevation = 0
        self._dim_amount = 0.0
        self._input_mode = self.INPUT_METHOD_FROM_FOCUSABLE
        self._dismiss_listener = None
        self._dialog = None
        self._x = 0
        self._y = 0

    def setContentView(self, view):
        if self.isShowing():
            raise self._error('Cannot replace content of a showing PopupWindow')
        self._content = view

    @staticmethod
    def _error(message):
        from onegram.emulation.java_lang import IllegalStateException
        return IllegalStateException(message)

    def getContentView(self):
        return self._content

    def setWidth(self, width):
        self._width = int(width)

    def getWidth(self):
        return self._width

    def setHeight(self, height):
        self._height = int(height)

    def getHeight(self):
        return self._height

    def setFocusable(self, enabled):
        self._focusable = bool(enabled)

    def isFocusable(self):
        return self._focusable

    def setOutsideTouchable(self, enabled):
        self._outside = bool(enabled)

    def isOutsideTouchable(self):
        return self._outside

    def setTouchable(self, enabled):
        self._touchable = bool(enabled)

    def isTouchable(self):
        return self._touchable

    def setClippingEnabled(self, enabled):
        self._clipping = bool(enabled)

    def isClippingEnabled(self):
        return self._clipping

    def setBackgroundDrawable(self, background):
        self._background = background
        if self._content is not None:
            self._content.setBackground(background)

    def getBackground(self):
        return self._background

    def setAnimationStyle(self, style):
        self._animation = int(style)

    def getAnimationStyle(self):
        return self._animation

    def setElevation(self, elevation):
        self._elevation = float(elevation)

    def getElevation(self):
        return self._elevation

    def setDimAmount(self, amount):
        self._dim_amount = max(0.0, min(1.0, float(amount)))
        if self._dialog is not None:
            self._dialog.getWindow().setDimAmount(self._dim_amount)

    def setInputMethodMode(self, mode):
        self._input_mode = int(mode)

    def getInputMethodMode(self):
        return self._input_mode

    def setOnDismissListener(self, listener):
        self._dismiss_listener = listener

    def isShowing(self):
        return self._dialog is not None and self._dialog.isShowing()

    def _show(self, anchor, gravity, x, y):
        if self._content is None:
            raise self._error('PopupWindow has no content view')
        if self.isShowing():
            self.update(x, y, self._width, self._height)
            return
        context = _context(anchor)
        if self._content.getParent() is not None:
            self._content.getParent().removeView(self._content)
        popup = Dialog(context)
        popup.setCancelable(self._outside or self._focusable)
        popup.setCanceledOnTouchOutside(self._outside)
        root = FrameLayout(context)
        width = self._width
        height = self._height
        params = FrameLayout.LayoutParams(width, height, Gravity.TOP | Gravity.LEFT)
        params.leftMargin = max(0, int(x))
        params.topMargin = max(0, int(y))
        root.addView(self._content, params)
        if self._background is not None:
            self._content.setBackground(self._background)
        popup.setContentView(root, FrameLayout.LayoutParams(-1, -1))
        popup.getWindow().setDimAmount(self._dim_amount)
        popup.setOnDismissListener(lambda dialog: self._closed())
        self._dialog = popup
        self._x, self._y = int(x), int(y)
        popup.show()

    def _closed(self):
        self._dialog = None
        if self._dismiss_listener is not None:
            _call(self._dismiss_listener, 'onDismiss')

    def showAtLocation(self, parent, gravity, x, y):
        self._show(parent, gravity, x, y)

    def showAsDropDown(self, anchor, xoff=0, yoff=0, gravity=Gravity.START):
        position = [0, 0]
        anchor.getLocationInWindow(position)
        self._show(anchor, gravity, position[0] + int(xoff), position[1] + anchor.getHeight() + int(yoff))

    def update(self, *args):
        if len(args) == 4:
            x, y, width, height = args
        elif len(args) == 2:
            x, y = self._x, self._y
            width, height = args
        elif len(args) >= 5:
            _, x, y, width, height = args[:5]
        else:
            return
        self._x, self._y = int(x), int(y)
        if int(width) >= 0:
            self._width = int(width)
        if int(height) >= 0:
            self._height = int(height)
        if self.isShowing():
            params = self._content.getLayoutParams()
            params.width, params.height = self._width, self._height
            params.leftMargin, params.topMargin = max(0, self._x), max(0, self._y)
            self._content.setLayoutParams(params)

    def dismiss(self):
        if self._dialog is not None:
            self._dialog.dismiss()


@java_class('org.telegram.ui.ActionBar.ActionBarPopupWindow$ActionBarPopupWindowLayout')
class ActionBarPopupWindowLayout(LinearLayout):
    def __init__(self, context, *args):
        LinearLayout.__init__(self, context)
        self.setOrientation(LinearLayout.VERTICAL)
        from onegram.emulation.telegram_theme import Theme, surface_radius
        from onegram.emulation.telegram_messenger import AndroidUtilities
        self.setBackground(Theme.createRoundRectDrawable(AndroidUtilities.dp(surface_radius('sheet', 6)),
                                                         _color('actionBarDefaultSubmenuBackground')))
        self.setClipToOutline(True)
        self._fit = False

    def setFitItems(self, enabled):
        self._fit = bool(enabled)

    def getItemsCount(self):
        return self.getChildCount()

    def getItemAt(self, position):
        return self.getChildAt(int(position))

    def scrollToTop(self):
        self.scrollTo(0, 0)


@java_class('org.telegram.ui.ActionBar.ActionBarPopupWindow')
class ActionBarPopupWindow(PopupWindow):
    ActionBarPopupWindowLayout = ActionBarPopupWindowLayout

    def __init__(self, *args):
        PopupWindow.__init__(self, *args)
        self.actionBarPopupWindowLayout = self._content

    def startAnimation(self):
        if self._content is not None:
            self._content.invalidate()


@java_class('org.telegram.ui.Components.ItemOptions')
class ItemOptions(JavaObject):
    def __init__(self, fragment=None, anchor=None, *args):
        self.fragment = fragment
        self.anchor = anchor
        self.context = _context(fragment or anchor)
        self.layout = ActionBarPopupWindowLayout(self.context)
        self.actionBarPopupWindow = None
        self._items = []
        self._last = None
        self._dim = 0.5
        self._draw_scrim = True
        self._min_width = _dp(196)
        self._gravity = Gravity.RIGHT

    @staticmethod
    def makeOptions(fragment, anchor=None, *args):
        return ItemOptions(fragment, anchor, *args)

    def add(self, *args):
        from onegram.emulation.telegram_ui import ActionBarMenuSubItem
        if len(args) < 2:
            raise ValueError('ItemOptions.add requires a title and action')
        action = args[-1]
        if len(args) >= 3 and isinstance(args[0], int):
            icon, title = args[0], args[1]
            colors = args[2:-1]
        else:
            icon, title = 0, args[0]
            colors = args[1:-1]
        item = ActionBarMenuSubItem(self.context, len(self._items), icon, title)
        if len(colors) >= 2:
            item.setColors(int(colors[0]), int(colors[1]))
        item.setMinimumWidth(self._min_width)
        item.setOnClickListener(lambda view, callback=action: self._choose(callback))
        self.layout.addView(item, LinearLayout.LayoutParams(-1, _dp(48)))
        self._items.append((item, action))
        self._last = item
        return self

    def _choose(self, action):
        self.dismiss()
        _call(action, 'run')

    def addGap(self, *args):
        gap = View(self.context)
        gap.setBackgroundColor(_color('divider'))
        self.layout.addView(gap, LinearLayout.LayoutParams(-1, _dp(8)))
        return self

    def getLast(self):
        return self._last

    def setDrawScrim(self, enabled):
        self._draw_scrim = bool(enabled)
        return self

    def setDimAlpha(self, alpha):
        value = float(alpha)
        self._dim = max(0.0, min(1.0, value if value <= 1 else value / 255.0))
        return self

    def setGravity(self, gravity):
        self._gravity = int(gravity)
        return self

    def setMinWidth(self, value):
        self._min_width = _dp(value)
        return self

    def show(self):
        if self.actionBarPopupWindow is None:
            self.actionBarPopupWindow = ActionBarPopupWindow(self.layout, -2, -2, True)
        self.actionBarPopupWindow.setOutsideTouchable(True)
        self.actionBarPopupWindow.setDimAmount(self._dim if self._draw_scrim else 0.0)
        anchor = self.anchor
        if anchor is not None and hasattr(anchor, 'getLocationInWindow'):
            location = [0, 0]
            anchor.getLocationInWindow(location)
            self.actionBarPopupWindow.showAtLocation(anchor, self._gravity, location[0], location[1] + anchor.getHeight())
        else:
            self.actionBarPopupWindow.showAtLocation(self.context, self._gravity, 0, 0)
        return self

    def dismiss(self):
        if self.actionBarPopupWindow is not None:
            self.actionBarPopupWindow.dismiss()

    def isShowing(self):
        return self.actionBarPopupWindow is not None and self.actionBarPopupWindow.isShowing()
