from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.jcollections import ArrayList
from onegram.jvm import JavaObject, java_class, java_interface, signature


@java_class('org.telegram.messenger.BotInlineKeyboard$BackgroundColor')
class BackgroundColor(Enum):
    pass


define_enum(BackgroundColor, ('NONE', 'PRIMARY', 'SUCCESS', 'DANGER'))


@java_class('org.telegram.messenger.BotInlineKeyboard$Button')
class Button(JavaObject):
    __java_abstract__ = True

    def getText(self):
        raise NotImplementedError

    @signature(returns='org.telegram.messenger.BotInlineKeyboard$BackgroundColor')
    def getColor(self):
        return BackgroundColor.NONE

    def getIconRes(self):
        return 0

    def getIconEmoji(self):
        return 0


@java_class('org.telegram.messenger.BotInlineKeyboard$ButtonBot')
class ButtonBot(Button):
    def __init__(self, button):
        self.button = button

    def getText(self):
        return self.button.text

    @signature(returns='org.telegram.messenger.BotInlineKeyboard$BackgroundColor')
    def getColor(self):
        style = getattr(self.button, 'style', None)
        for flag, color in (('bg_success', BackgroundColor.SUCCESS), ('bg_danger', BackgroundColor.DANGER), ('bg_primary', BackgroundColor.PRIMARY)):
            if getattr(style, flag, False):
                return color
        return BackgroundColor.NONE

    def getIconEmoji(self):
        style = getattr(self.button, 'style', None)
        return int(getattr(style, 'icon', 0) or 0)


@java_class('org.telegram.messenger.BotInlineKeyboard$ButtonCustom')
class ButtonCustom(Button):
    SUGGESTION_DECLINE = 1
    SUGGESTION_ACCEPT = 2
    SUGGESTION_EDIT = 3
    OPEN_MESSAGE_THREAD = 4
    GIFT_OFFER_DECLINE = 5
    GIFT_OFFER_ACCEPT = 6
    SHARING_OFFER_DECLINE = 7
    SHARING_OFFER_ACCEPT = 8

    def __init__(self, identifier, text, icon):
        self.id = int(identifier)
        self.text = text
        self.icon = int(icon)

    def getText(self):
        from onegram.emulation.telegram_messenger import LocaleController
        return LocaleController.getString(self.text)

    def getIconRes(self):
        return self.icon


@java_interface('org.telegram.messenger.BotInlineKeyboard$Source')
class Source(JavaObject):
    def getRowsCount(self):
        raise NotImplementedError

    def getColumnsCount(self, row):
        raise NotImplementedError

    def getButton(self, row, column):
        raise NotImplementedError

    def hasSeparator(self, row):
        raise NotImplementedError

    def isEmpty(self):
        return self.getRowsCount() == 0


class _ArraySource(Source):
    def __init__(self, rows, separators):
        self._rows = rows
        self._separators = separators

    def getRowsCount(self):
        return len(self._rows)

    def getColumnsCount(self, row):
        return len(self._rows[row])

    def getButton(self, row, column):
        return self._rows[row][column]

    def hasSeparator(self, row):
        return bool(self._separators & (1 << row))


@java_class('org.telegram.messenger.BotInlineKeyboard$Builder')
class Builder(JavaObject):
    def __init__(self):
        self._rows = ArrayList()
        self._separators = 0

    def addBotKeyboard(self, markup):
        for row in getattr(markup, 'rows', None) or ():
            self._rows.add([ButtonBot(button) for button in row.buttons])
        return self

    def addKeyboardButton(self, *buttons):
        self._rows.add(list(buttons))
        return self

    def addSeparator(self):
        if not self._rows.isEmpty():
            self._separators |= 1 << (self._rows.size() - 1)
        return self

    def isNotEmpty(self):
        return not self._rows.isEmpty()

    def build(self):
        return _ArraySource(list(self._rows.toArray()), self._separators)


@java_class('org.telegram.messenger.BotInlineKeyboard')
class BotInlineKeyboard(JavaObject):
    BackgroundColor = BackgroundColor
    Button = Button
    ButtonBot = ButtonBot
    ButtonCustom = ButtonCustom
    Source = Source
    Builder = Builder
