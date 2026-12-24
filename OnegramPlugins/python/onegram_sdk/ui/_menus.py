import threading

from onegram.plugin_api import MenuItemData, MenuItemType
from onegram import events, lifecycle, plugins, scope
from onegram_sdk import _core


class MenuHandle:
    def __init__(self, record, identifier):
        self._record = record
        self.id = identifier

    def remove(self):
        return plugins.manager().menus.remove(self._record, self.id)


def _condition(record, token, condition):
    if condition is None:
        return None
    if not callable(condition):
        raise TypeError('Menu condition must be callable')
    lock = threading.RLock()
    cache = {}
    pending = set()

    def evaluate(context):
        with lock:
            key = (context.get('account'), context.get('dialog_id'),
                   context.get('message_id') or getattr(context.get('message'), 'getId', lambda: None)(),
                   context.get('userId'), context.get('chatId'))
            if key not in cache and key not in pending and lifecycle.active(token):
                pending.add(key)

                def calculate():
                    try:
                        result = bool(condition(context))
                    except Exception:
                        record.logger.exception('SDK menu condition failed')
                        result = False
                    with lock:
                        pending.discard(key)
                        if lifecycle.active(token):
                            if len(cache) >= 128:
                                cache.clear()
                            cache[key] = result
                    if lifecycle.active(token):
                        events.post('menus', None)

                with scope.plugin(record):
                    _core.run_in_background(calculate)
            return cache.get(key, False)

    return evaluate


def menu_item(type, text, on_click, *, icon=None, condition=None, priority=0, item_id=None):
    record = _core.current_plugin()
    token = lifecycle.capture()
    if not callable(on_click):
        raise TypeError('Menu action must be callable')

    def clicked(context):
        if lifecycle.active(token):
            with scope.plugin(record):
                _core.run_in_background(on_click, context)

    entry = MenuItemData(type, text, clicked, item_id=item_id, icon=icon,
                         condition=_condition(record, token, condition), priority=priority)
    identifier = plugins.manager().menus.add(record, entry)
    handle = MenuHandle(record, identifier)
    _core.add_cleanup(handle.remove)
    return handle


def remove_menu_item(item):
    if isinstance(item, MenuHandle):
        return item.remove()
    record = _core.current_plugin()
    return plugins.manager().menus.remove(record, item)
