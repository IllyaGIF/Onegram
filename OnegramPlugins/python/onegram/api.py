from onegram import plugins, sink, versions


def _manager():
    return plugins.manager()


def engine():
    manager = _manager()
    return {'enabled': manager.engine_enabled, 'developer_mode': manager.developer_mode,
            'sdk_version': versions.SDK_VERSION, 'app_version': versions.APP_VERSION}


def set_engine_enabled(value):
    _manager().set_engine_enabled(bool(value), wait=False)
    return engine()


def set_developer_mode(value):
    _manager().set_developer_mode(bool(value))
    return engine()


def list_plugins():
    return [record.describe(analyze=False) for record in _manager().records()]


def plugin(identifier):
    record = _manager().record(identifier)
    return record.describe() if record is not None else None


def set_enabled(identifier, value):
    _manager().set_enabled(identifier, bool(value), wait=False)
    return plugin(identifier)


def set_allow_slow_render(identifier, value):
    record = _manager().record(identifier)
    if record is None:
        raise plugins.PluginError('Unknown plugin: %s' % identifier)
    record.settings.set('allow_slow_render', bool(value))
    if value:
        record.suspended_hooks.clear()
    record.render_hook_times.clear()
    from onegram import events
    events.post('changed')
    return plugin(identifier)


def set_capability_granted(identifier, capability, value):
    manager = _manager()
    manager.set_capability_granted(identifier, capability, bool(value))
    if manager.engine_enabled and manager.is_enabled(identifier):
        manager.reload(identifier, wait=False)
    return plugin(identifier)


def reload(identifier):
    _manager().reload(identifier, wait=False)
    return plugin(identifier)


def delete(identifier):
    return _manager().delete(identifier)


def preview(path):
    from onegram import structured
    if structured.is_encrypted(path):
        return {'password_required': True}
    return _manager().preview(path)


def unlock(path, password):
    from onegram import structured
    return structured.unlock_archive(path, password)


def inspect(path):
    return _manager().inspect(path)


def install(path, enable=True, expected_sha256=None, permissions=None):
    record = _manager().install(path, bool(enable), wait=False, expected_sha256=expected_sha256, permissions=permissions)
    return record.describe()


def approve(identifier):
    record = _manager().approve(identifier, wait=False)
    return record.describe()


def app_event(name):
    from onegram import runtime
    runtime.dispatcher().app_event(name)
    return True


def logs():
    return sink.read_tail()


def clear_logs():
    sink.clear()
    return True


def menu_items(menu_type, context=None):
    from onegram import runtime
    return runtime.dispatcher().menu_items(menu_type, context or {})


def menu_click(menu_type, plugin_id, item_id, context=None, long_press=False):
    from onegram import runtime
    return runtime.dispatcher().menu_click(menu_type, plugin_id, item_id, context or {}, bool(long_press))


def open_settings(identifier, link_alias=None):
    from onegram import plugins
    record = plugins.manager().record(str(identifier))
    if record is None or not record.loaded or not record.has_settings():
        return False
    if record.platform == 'onegram':
        from onegram import scope, settings_ui
        from onegram.native import native_views, settings
        from onegram_sdk import _core

        def prepare():
            description = settings_ui.open_page(record.id)
            native_views.post(lambda: settings.present(description, link_alias=link_alias), system=True)

        with scope.plugin(record):
            _core.run_in_background(prepare)
        return True
    from onegram.emulation import exteragram
    return exteragram.open_plugin_settings(identifier, link_alias)


def notification_event(identifier, event, payload):
    from onegram import runtime
    if not runtime.emulation_ready():
        return False
    from onegram.emulation.android_notifications import handle_native_event
    return handle_native_event(identifier, event, payload)


def catalog():
    from onegram import catalog as repositories
    return repositories.describe()


def catalog_add(address):
    from onegram import catalog as repositories
    return repositories.add(address)


def catalog_remove(identifier):
    from onegram import catalog as repositories
    return repositories.remove(identifier)


def catalog_refresh(force=False):
    from onegram import catalog as repositories
    return repositories.refresh(bool(force))


def catalog_store_channel(identifier, title, documents):
    from onegram import catalog as repositories
    return repositories.store_channel(identifier, title, documents)


def catalog_channel_failed(identifier, message):
    from onegram import catalog as repositories
    return repositories.channel_failed(identifier, message)


def catalog_verify(identifier, message_id, path):
    from onegram import catalog as repositories
    return repositories.verify(identifier, message_id, path)


def catalog_download(identifier, key, token):
    from onegram import catalog as repositories
    return repositories.download(identifier, key, token)
