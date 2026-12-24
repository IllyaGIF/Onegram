import enum
import threading


class AppEvent(str, enum.Enum):
    START = 'START'
    STOP = 'STOP'
    PAUSE = 'PAUSE'
    RESUME = 'RESUME'
    LOW_MEMORY = 'LOW_MEMORY'

    def __str__(self):
        return self.value

    @classmethod
    def from_java(cls, event):
        name = str(event).removeprefix('app_').upper()
        return cls.__members__.get(name)


class HookStrategy(str, enum.Enum):
    DEFAULT = 'DEFAULT'
    NONE = 'DEFAULT'
    CANCEL = 'CANCEL'
    MODIFY = 'MODIFY'
    MODIFY_FINAL = 'MODIFY_FINAL'

    def __str__(self):
        return self.value


class HookResult(object):
    __slots__ = ('strategy', 'request', 'response', 'update', 'updates', 'params', 'result')

    def __init__(self, strategy=HookStrategy.DEFAULT, request=None, response=None, update=None, updates=None, params=None, result=None):
        self.strategy = strategy
        self.request = request
        self.response = response
        self.update = update
        self.updates = updates
        self.params = params
        self.result = result

    def __repr__(self):
        return 'HookResult(strategy=%s)' % getattr(self.strategy, 'name', self.strategy)


class MenuItemType(str, enum.Enum):
    MESSAGE_CONTEXT_MENU = 'MESSAGE_CONTEXT_MENU'
    CHAT_CONTEXT = 'MESSAGE_CONTEXT_MENU'
    DRAWER_MENU = 'DRAWER_MENU'
    MAIN_MENU = 'MAIN_MENU'
    CHAT_ACTION_MENU = 'CHAT_ACTION_MENU'
    PROFILE_ACTION_MENU = 'PROFILE_ACTION_MENU'

    def __str__(self):
        return self.value


class MenuItemData(object):
    __slots__ = ('menu_type', 'text', 'on_click', 'item_id', 'icon', 'subtext', 'condition', 'priority', 'on_long_click')

    def __init__(self, menu_type, text, on_click, item_id=None, icon=None, subtext=None, condition=None, priority=0, on_long_click=None):
        if not isinstance(menu_type, MenuItemType):
            try:
                menu_type = MenuItemType.__members__.get(str(menu_type)) or MenuItemType(menu_type)
            except (ValueError, TypeError):
                raise ValueError('Unknown menu type %r' % (menu_type,)) from None
        if not callable(on_click):
            raise TypeError('on_click must be callable')
        if on_long_click is not None and not callable(on_long_click):
            raise TypeError('on_long_click must be callable')
        self.menu_type = menu_type
        self.text = str(text)
        self.on_click = on_click
        self.item_id = item_id
        self.icon = icon
        self.subtext = subtext
        self.condition = condition
        self.priority = int(priority or 0)
        self.on_long_click = on_long_click

    def __repr__(self):
        return 'MenuItemData(%s, %r)' % (self.menu_type.name, self.text)


class IntentHookType(enum.Enum):
    BEFORE = 0
    AFTER = 1


class PluginCleanup(object):
    def __init__(self, record, callback):
        if not callable(callback):
            raise TypeError('cleanup must be callable')
        self._record = record
        self._callback = callback
        self._lock = threading.Lock()
        record.add_cleanup(self)

    def __call__(self):
        with self._lock:
            callback, self._callback = self._callback, None
        if callback is not None:
            callback()

    def cancel(self):
        self._record.remove_cleanup(self)
        self()
