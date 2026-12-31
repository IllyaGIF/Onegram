from onegram_sdk import _core


def _present(description, link_alias=None):
    from onegram import settings_ui
    from onegram.native import native_views
    plugin_id = description['plugin']
    page_id = description['page']

    def show():
        from onegram import plugins
        from onegram.native import settings
        record = plugins.manager().record(plugin_id)
        if record is None or not record.loaded:
            settings_ui.close_page(page_id)
            return
        settings.present(description, link_alias=link_alias)

    native_views.post(show, system=True)
    return description


def open_settings(plugin_id=None, link_alias=None):
    record = _core.current_plugin()
    identifier = record.id if plugin_id is None else str(plugin_id)

    def prepare():
        from onegram import settings_ui
        return _present(settings_ui.open_page(identifier), link_alias)

    return _core.run_in_background(prepare)


def _screen(title, build, static_layout):
    record = _core.current_plugin()
    if not callable(build):
        items = tuple(build)
        build = lambda: items

    def prepare():
        from onegram import settings_ui
        description = settings_ui.open_custom_page(record.id, title, build)
        description['static_layout'] = static_layout
        return _present(description)

    return _core.run_in_background(prepare)


def screen(title, build):
    return _screen(title, build, False)


def native_screen(title, build):
    return _screen(title, build, True)


def refresh_screens():
    record = _core.current_plugin()
    from onegram.native import settings
    settings.refresh_plugin_pages(record.id)


def open_message(peer, message_id):
    peer = int(peer)
    message_id = int(message_id)
    if peer <= 0 or message_id <= 0:
        raise ValueError('A positive peer and message id are required')

    def navigate():
        from onegram.ui_bridge import port
        port().open_conversation(peer, message_id)

    from onegram.native import native_views
    native_views.post(navigate, system=True)
