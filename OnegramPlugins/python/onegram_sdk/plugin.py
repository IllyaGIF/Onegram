import hashlib
import os
import re

from onegram import plugins
from onegram.plugin_api import AppEvent

from onegram_sdk import _core

__all__ = ('Plugin', 'AppEvent')


class Plugin(object):
    @property
    def _record(self):
        return plugins.record_for_instance(self)

    def create_settings(self):
        return []

    def on_app_event(self, event_type):
        pass

    def export_settings(self):
        return self.settings.export()

    def import_settings(self, settings, reload_settings=True):
        self.settings.import_values(settings)
        if reload_settings:
            self._record.manager.reload_settings(self.id)

    @property
    def settings(self):
        return self._record.settings

    @property
    def log(self):
        from onegram_sdk.log import Logger
        logger = self.__dict__.get('_sdk_logger')
        if logger is None:
            logger = Logger(self._record)
            self.__dict__['_sdk_logger'] = logger
        return logger

    @property
    def storage(self):
        from onegram_sdk.storage import Storage
        storage = self.__dict__.get('_sdk_storage')
        if storage is None:
            storage = Storage(self._record)
            self.__dict__['_sdk_storage'] = storage
        return storage

    def on_load(self):
        pass

    def on_unload(self):
        pass

    def on_account_changed(self, account):
        pass

    def on_plugin_load(self):
        self.on_load()

    def on_plugin_unload(self):
        self.on_unload()

    def get_setting(self, key, default=None):
        from plugin_settings import coerce_value
        return coerce_value(self.settings.get(str(key), default), default)

    def set_setting(self, key, value, reload_settings=False):
        self.settings.set(str(key), value)
        if reload_settings:
            (self._record.manager).reload_settings(self.id)


def _record():
    return _core.current_plugin()


def _cleanup(function):
    return _core.add_cleanup(function)


def update_self(path, expected_sha256, *, title=None, message=None, yes=None, no=None, on_finished=None):
    record = _record()
    path = os.path.realpath(os.fspath(path))
    digest = str(expected_sha256).lower()
    if not re.fullmatch(r'[0-9a-f]{64}', digest):
        raise ValueError('An expected SHA-256 digest is required')
    if not os.path.isfile(path) or not 0 < os.path.getsize(path) <= 32 * 1048576:
        raise ValueError('The plugin update must be a local file of at most 32 MiB')
    actual = hashlib.sha256()
    with open(path, 'rb') as source:
        for chunk in iter(lambda: source.read(65536), b''):
            actual.update(chunk)
    if actual.hexdigest() != digest:
        raise ValueError('The plugin update checksum does not match')
    manager = plugins.manager()
    inspection = manager.inspect(path)
    if inspection.get('id') != record.id:
        raise ValueError('The update belongs to another plugin')
    if inspection.get('problems'):
        raise ValueError('Plugin update failed compatibility inspection: ' + '; '.join(inspection['problems'][:5]))
    from onegram_sdk import ui
    prompt = message or ('Install the verified update for %s?' % record.id)
    decision = ui.confirm(prompt, title=title or record.id,
                          yes=yes or 'Install', no=no or 'Cancel')

    def finished(done):
        installed = None
        error = None
        try:
            if not done.cancelled() and done.result():
                if not os.path.isfile(path):
                    raise FileNotFoundError(path)
                installed = manager.install(path, wait=False, expected_sha256=digest)
        except Exception as failure:
            error = failure
        if on_finished is not None:
            on_finished(installed, error)

    decision.add_done_callback(finished)
    return decision
