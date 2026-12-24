from onegram import paths, plugins


class _ManagerType(type):
    @property
    def _plugins(cls):
        return {record.id: record for record in plugins.manager().records()}

    @property
    def _plugins_dir(cls):
        return paths.get('plugins')


class PluginsManager(metaclass=_ManagerType):
    @staticmethod
    def set_plugin_enabled(identifier, enabled):
        try:
            return bool(plugins.manager().set_enabled(str(identifier), bool(enabled), wait=False))
        except plugins.PluginError:
            return False

    @staticmethod
    def delete_plugin(identifier):
        return plugins.manager().delete(str(identifier))

    @staticmethod
    def shutdown():
        plugins.manager().set_engine_enabled(False, wait=False)

    @staticmethod
    def init(directory=None):
        if directory is not None and str(directory) != paths.get('plugins'):
            raise ValueError('The plugin directory is managed by Onegram')
        plugins.manager().set_engine_enabled(True, wait=False)
