from onegram import plugins as _plugins
from onegram.plugin_api import AppEvent, HookResult, HookStrategy, IntentHookType, MenuItemData, MenuItemType, PluginCleanup
from onegram.plugin_constants import PluginsConstants
from onegram.xposed import BaseHook, HookFilter, MethodHook, MethodReplacement, hook_filters

XposedHook = MethodHook

__all__ = ('BasePlugin', 'AppEvent', 'HookResult', 'HookStrategy', 'IntentHookType', 'MenuItemData', 'MenuItemType',
           'MethodHook', 'XposedHook', 'MethodReplacement', 'BaseHook', 'HookFilter', 'hook_filters', 'PluginsConstants')


class BasePlugin(object):
    MenuType = MenuItemType

    @property
    def plugin_id(self):
        return self._record.id

    def __init__(self):
        pass

    @property
    def _record(self):
        return _plugins.record_for_instance(self)

    @property
    def stop_event(self):
        return self._record.stop_event

    def register_cleanup(self, cleanup):
        return PluginCleanup(self._record, cleanup)

    def getId(self):
        return self.id

    def getName(self):
        return self.name

    def getVersion(self):
        return self.version

    def getAuthor(self):
        return self.author

    def getDescription(self):
        return self.description

    def isEnabled(self):
        return self._record.enabled

    def log(self, message):
        from android_utils import log
        log(message)

    def on_plugin_load(self):
        pass

    def on_plugin_unload(self):
        pass

    def on_app_event(self, event_type):
        pass

    def create_settings(self):
        return []

    def get_setting(self, key, default=None):
        from plugin_settings import get_setting
        return get_setting(self._record.id, key, default)

    def set_setting(self, key, value, reload_settings=False):
        self._record.settings.set(key, value)
        if reload_settings:
            _plugins.manager().reload_settings(self._record.id)

    def export_settings(self):
        return self._record.settings.export()

    def import_settings(self, settings, reload_settings=True):
        self._record.settings.import_values(settings)
        if reload_settings:
            _plugins.manager().reload_settings(self._record.id)

    def client(self, account=None):
        from client_utils import get_client
        return get_client(account)

    def add_menu_item(self, menu_item_data, text=None, *, on_click=None, condition=None, priority=0, icon=None, subtext=None, item_id=None, on_long_click=None):
        if isinstance(menu_item_data, (str, MenuItemType)) and text is not None:
            menu_item_data = MenuItemData(menu_item_data, text, on_click, item_id, icon, subtext, condition, priority, on_long_click)
        elif isinstance(menu_item_data, MenuItemData) and (text is not None or on_click is not None or condition is not None or priority != 0 or icon is not None or subtext is not None or item_id is not None or on_long_click is not None):
            raise TypeError('Use MenuItemData or individual menu fields')
        return _plugins.manager().menus.add(self._record, menu_item_data)

    def remove_menu_item(self, item_id):
        return _plugins.manager().menus.remove(self._record, item_id)

    def add_hook(self, name, match_substring=False, priority=0):
        _plugins.manager().hooks.add(self._record, str(name), bool(match_substring), int(priority or 0))

    def remove_hook(self, name):
        _plugins.manager().hooks.remove(self._record, str(name))

    def add_on_send_message_hook(self, priority=0):
        _plugins.manager().hooks.add_send_message(self._record, int(priority or 0))

    def add_file_hook(self, file_info):
        from file_utils import FilesController
        from onegram import scope
        if not isinstance(file_info, FilesController.FileInfo):
            raise ValueError('file_info must be an instance of FilesController.FileInfo')
        with scope.plugin(self._record):
            return FilesController.register(file_info)

    def remove_file_hook(self, ext, secret):
        from file_utils import FilesController
        if not ext or not secret:
            raise ValueError('ext and secret are required')
        FilesController.unregister(ext, secret)

    def add_intent_hook(self, info, type):
        from intents import IntentsManager
        from onegram import scope
        if not isinstance(info, IntentsManager.HandlerInfo):
            raise ValueError('info must be an instance of IntentsManager.HandlerInfo')
        if not isinstance(type, IntentHookType):
            raise ValueError('type must be an instance of IntentHookType')
        with scope.plugin(self._record):
            if type is IntentHookType.BEFORE:
                return IntentsManager.new_global_before_handler(info)
            return IntentsManager.new_global_after_handler(info)

    def remove_intent_hook(self, handler_id):
        from intents import IntentsManager
        if isinstance(handler_id, IntentsManager.HandlerHandle):
            handler_id = handler_id.handler_id
        if not handler_id or not isinstance(handler_id, str):
            raise ValueError('handler_id must be an instance of IntentsManager.HandlerHandle or its identifier')
        IntentsManager.unhandle(handler_id)

    def pre_request_hook(self, request_name, account, request):
        return HookResult()

    def post_request_hook(self, request_name, account, response, error):
        return HookResult()

    def on_update_hook(self, update_name, account, update):
        return HookResult()

    def on_updates_hook(self, container_name, account, updates):
        return HookResult()

    def on_send_message_hook(self, account, params):
        return HookResult()

    def hook_method(self, hook_method, handler=None, priority=50, filters=None, before=None, after=None, before_filters=None, after_filters=None):
        from onegram import xposed
        return xposed.hook_method(self._record, hook_method, handler, priority, before=before, after=after, before_filters=before_filters, after_filters=after_filters, filters=filters)

    def hook_all_methods(self, hook_class, method_name, handler=None, priority=50, filters=None, before=None, after=None, before_filters=None, after_filters=None):
        from onegram import xposed
        return xposed.hook_all_methods(self._record, hook_class, method_name, handler, priority, before=before, after=after, before_filters=before_filters, after_filters=after_filters, filters=filters)

    def hook_all_constructors(self, hook_class, handler=None, priority=50, filters=None, before=None, after=None, before_filters=None, after_filters=None):
        from onegram import xposed
        return xposed.hook_all_constructors(self._record, hook_class, handler, priority, before=before, after=after, before_filters=before_filters, after_filters=after_filters, filters=filters)

    def unhook_method(self, unhook):
        from onegram import xposed
        return xposed.unhook(self._record, unhook)
