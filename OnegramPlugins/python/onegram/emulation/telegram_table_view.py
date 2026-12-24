from onegram import lifecycle
from onegram.emulation.android_app import _call
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_view import Gravity, View
from onegram.emulation.android_widget import FrameLayout, LinearLayout, TextView
from onegram.emulation.android_widget_table import TableLayout, TableRow
from onegram.emulation.telegram_theme import color_by_name
from onegram.jvm import java_class


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


def _label(context, text, color, size=14):
    view = TextView(context)
    view.setTextColor(color_by_name(color))
    view.setTextSize(1, size)
    view.setText(text)
    return view


class _Cell(FrameLayout):
    _filled = False

    def __init__(self, table, content, padded):
        FrameLayout.__init__(self, table.getContext())
        self._border = Paint(Paint.ANTI_ALIAS_FLAG)
        self._border.setStyle(Paint.Style.STROKE)
        self._border.setStrokeWidth(max(1.0, float(_dp(0.66))))
        self._fill = Paint(Paint.ANTI_ALIAS_FLAG)
        self.setWillNotDraw(False)
        if padded:
            self.setPadding(_dp(12.66), _dp(9.33), _dp(12.66), _dp(9.33))
        self.addView(content, FrameLayout.LayoutParams(-1, -2))

    def onDraw(self, canvas):
        if self._filled:
            self._fill.setColor(color_by_name('graySection'))
            canvas.drawRect(0.0, 0.0, float(self.getWidth()), float(self.getHeight()), self._fill)
        self._border.setColor(color_by_name('table_border'))
        inset = self._border.getStrokeWidth() / 2.0
        canvas.drawRect(inset, inset, self.getWidth() - inset, self.getHeight() - inset, self._border)


@java_class('org.telegram.ui.Components.TableView$TableRowTitle')
class TableRowTitle(_Cell):
    _filled = True

    def __init__(self, table, title):
        self.title = title
        _Cell.__init__(self, table, _label(table.getContext(), title, 'windowBackgroundWhiteBlackText'), True)


@java_class('org.telegram.ui.Components.TableView$TableRowContent')
class TableRowContent(_Cell):
    def __init__(self, table, content, unpadded=False):
        self.content = content
        _Cell.__init__(self, table, content, not unpadded)


@java_class('org.telegram.ui.Components.TableView$TableRowFullContent')
class TableRowFullContent(TableRowContent):
    def setFilled(self, filled):
        self._filled = bool(filled)
        self.invalidate()


@java_class('org.telegram.ui.Components.TableView')
class TableView(TableLayout):
    TableRowTitle = TableRowTitle
    TableRowContent = TableRowContent
    TableRowFullContent = TableRowFullContent

    def __init__(self, context, resources_provider=None):
        TableLayout.__init__(self, context)
        self.resourcesProvider = resources_provider
        self._entries = []
        self._changed = None
        self.setClipToPadding(False)
        self.setColumnStretchable(1, True)

    def _record(self, row, title, text, button=None, action=None):
        self._entries.append((row, '' if title is None else str(title), '' if text is None else str(text), None if button is None else str(button), action, lifecycle.capture()))
        if self._changed is not None:
            self._changed()

    def entries(self):
        return [entry[1:] for entry in self._entries if entry[0].getParent() is self and entry[0].getVisibility() == View.VISIBLE]

    def clear(self):
        self._entries.clear()
        self.removeAllViews()
        if self._changed is not None:
            self._changed()

    def _add(self, title, content, unpadded):
        row = TableRow(self.getContext())
        row.addView(TableRowTitle(self, title), TableRow.LayoutParams(-2, -1))
        row.addView(TableRowContent(self, content, unpadded), TableRow.LayoutParams(0, -1, 1.0))
        self.addView(row)
        return row

    def addRow(self, title, content, *arguments):
        if isinstance(content, View):
            row = self._add(title, content, False)
            self._record(row, title, content.getText() if isinstance(content, TextView) else '')
            return row
        button, action = (arguments[0], arguments[1]) if len(arguments) >= 2 and not isinstance(arguments[0], (list, tuple)) else (None, None)
        label = _label(self.getContext(), content, 'windowBackgroundWhiteBlackText')
        if button is None:
            row = self._add(title, label, False)
        else:
            row = self._add(title, self._with_button(label, button, action), False)
        self._record(row, title, content, button, action)
        return row

    def _with_button(self, label, button, action):
        line = LinearLayout(self.getContext())
        line.addView(label, LinearLayout.LayoutParams(-2, -2))
        pill = _label(self.getContext(), button, 'featuredStickers_addButton', 12)
        pill.setPadding(_dp(8), _dp(1), _dp(8), _dp(1))
        pill.setOnClickListener(lambda view: _call(action, 'run'))
        params = LinearLayout.LayoutParams(-2, -2)
        params.leftMargin = _dp(6)
        params.gravity = Gravity.CENTER_VERTICAL
        line.addView(pill, params)
        return line

    def addRowUnpadded(self, title, content):
        row = self._add(title, content, True)
        self._record(row, title, content.getText() if isinstance(content, TextView) else '')
        return row

    def addRowLink(self, title, value, action, button=None, button_action=None):
        label = _label(self.getContext(), value, 'chat_messageLinkIn')
        label.setOnClickListener(lambda view: _call(action, 'run'))
        row = self._add(title, label if button is None else self._with_button(label, button, button_action), False)
        self._record(row, title, value, value if button is None else button, action if button is None else button_action)
        return row

    def addRowMonospaced(self, title, text, size, copied, button=None, button_action=None):
        from onegram.emulation.telegram_messenger import AndroidUtilities, LocaleController
        label = _label(self.getContext(), text, 'dialogTextBlack', size)
        label.setTypeface(AndroidUtilities.getTypeface(AndroidUtilities.TYPEFACE_ROBOTO_MONO))
        label.setMaxLines(4)

        def copy():
            AndroidUtilities.addToClipboard(text)
            _call(copied, 'run')
        name, action = (button, button_action) if button is not None else (LocaleController.getString('Copy'), copy) if copied is not None else (None, None)
        row = self._add(title, label if name is None else self._with_button(label, name, action), False)
        self._record(row, title, text, name, action)
        return row

    def addWalletAddressRow(self, title, text, copied):
        return self.addRowMonospaced(title, text, 13, copied)

    def addRowUser(self, title, account, dialog_id, clicked, button=None, button_action=None):
        from onegram.emulation.telegram_messages import DialogObject, MessagesController
        name = DialogObject.getDialogTitle(MessagesController.getInstance(account).getUserOrChat(int(dialog_id)))
        return self.addRowLink(title, name, clicked, button, button_action)

    def addRowUserWithEmojiStatus(self, title, account, dialog_id, clicked):
        return self.addRowUser(title, account, dialog_id, clicked)

    def addRowDateTime(self, title, date):
        from onegram.emulation.telegram_messenger import LocaleController
        return self.addRow(title, LocaleController.formatDateTime(int(date), False))

    def addFullRow(self, text, entities=None):
        cell = TableRowFullContent(self, _label(self.getContext(), text, 'windowBackgroundWhiteBlackText'))
        params = TableRow.LayoutParams(-2, -1)
        params.span = 2
        row = TableRow(self.getContext())
        row.addView(cell, params)
        self.addView(row)
        self._record(row, None, text)
        return cell if entities is None else None
