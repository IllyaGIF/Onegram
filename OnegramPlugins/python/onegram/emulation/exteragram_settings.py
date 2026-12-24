import os
import threading
from onegram import paths, plugins, sink
from onegram.jvm import JavaObject, JavaType, java_class, signature
from onegram.settings_store import SettingsStore


_preferences = None


_preferences_lock = threading.RLock()


def _settings():
    global _preferences
    with _preferences_lock:
        filename = os.path.join(paths.get('settings'), 'exteragram-emulation.json')
        if _preferences is None or _preferences.path != filename:
            _preferences = SettingsStore(filename)
        return _preferences


class _Editor(JavaObject):
    def __init__(self):
        self._pending = {}

    def putBoolean(self, name, value):
        self._pending[str(name)] = bool(value)
        return self

    def putInt(self, name, value):
        self._pending[str(name)] = int(value)
        return self

    def putString(self, name, value):
        self._pending[str(name)] = str(value)
        return self

    def putFloat(self, name, value):
        self._pending[str(name)] = float(value)
        return self

    def apply(self):
        for name, value in self._pending.items():
            _settings().set(name, value)
        self._pending.clear()

    def commit(self):
        self.apply()
        return True



class _ExteraConfigType(JavaType):
    def __getattribute__(cls, name):
        if name == 'pluginsEngine':
            return plugins.manager().engine_enabled
        if name == 'editor':
            return _Editor()
        defaults = type.__getattribute__(cls, '_defaults')
        if name in defaults:
            return _settings().get(name, defaults[name])
        return super().__getattribute__(name)

    def __setattr__(cls, name, value):
        if name == 'pluginsEngine':
            plugins.manager().set_engine_enabled(bool(value), wait=False)
        elif name in type.__getattribute__(cls, '_defaults'):
            _settings().set(name, value)
            if name == 'pluginsSafeMode':
                plugins.manager().set_engine_enabled(not bool(value), wait=False)
        else:
            super().__setattr__(name, value)



@java_class('com.exteragram.messenger.ExteraConfig')
class ExteraConfig(JavaObject, metaclass=_ExteraConfigType):
    _defaults = {'pluginsSafeMode': False, 'inAppVibration': True, 'extendedFramesPerSecond': False,
                 'groupMessageMenu': False, 'hideFloatingButton': False, 'avatarCorners': 0}

    @staticmethod
    def getExtendedFramesPerSecond():
        return ExteraConfig.extendedFramesPerSecond

    @staticmethod
    def getGroupMessageMenu():
        return ExteraConfig.groupMessageMenu

    @staticmethod
    def getHideFloatingButton():
        return ExteraConfig.hideFloatingButton

    @staticmethod
    def getAvatarCorners(size, *arguments):
        radius = int(ExteraConfig.avatarCorners)
        return int(round(float(size) / 2.0)) if radius == 0 else radius

    @staticmethod
    def getIconPack():
        return _IconPack(_settings().get('iconPack', 'DEFAULT'))



class _IconPack(JavaObject):
    def __init__(self, name):
        self._name = str(name)

    def name(self):
        return self._name



@java_class('com.exteragram.messenger.plugins.models.Setting')
class Setting(JavaObject):
    def __init__(self, *arguments):
        self.key = arguments[0] if arguments else None
        self.text = arguments[1] if len(arguments) > 1 else self.key
        self.arguments = tuple(arguments)



@java_class('com.exteragram.messenger.plugins.models.HeaderSetting')
class HeaderSetting(Setting):
    def __init__(self, text):
        Setting.__init__(self, text)



@java_class('com.exteragram.messenger.plugins.models.DividerSetting')
class DividerSetting(Setting):
    pass



@java_class('com.exteragram.messenger.plugins.models.TextSetting')
class TextSetting(Setting):
    pass



@java_class('com.exteragram.messenger.plugins.models.SwitchSetting')
class SwitchSetting(Setting):
    pass



@java_class('com.exteragram.messenger.plugins.models.SelectorSetting')
class SelectorSetting(Setting):
    pass



@java_class('com.exteragram.messenger.plugins.models.InputSetting')
class InputSetting(Setting):
    pass



@java_class('com.exteragram.messenger.plugins.models.EditTextSetting')
class EditTextSetting(Setting):
    pass



@java_class('com.exteragram.messenger.plugins.models.CustomSetting')
class CustomSetting(Setting):
    def __init__(self, key, view=None, *arguments):
        Setting.__init__(self, key, view, *arguments)
        self.view = view



@java_class('com.exteragram.messenger.plugins.models.CustomSetting$Factory')
class CustomSettingFactory(JavaObject):
    def __init__(self):
        from onegram.emulation.exteragram import UItemFactory
        self.viewType = UItemFactory._next_type
        UItemFactory._next_type += 1

    def create(self, plugin, setting, arguments):
        raise NotImplementedError

    def createView(self, context, list_view, current_account, class_guid, resources_provider):
        raise NotImplementedError

    def bindView(self, view, item, divider, adapter, list_view):
        raise NotImplementedError



CustomSetting.Factory = CustomSettingFactory
