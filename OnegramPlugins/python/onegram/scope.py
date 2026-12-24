import contextvars

_account = contextvars.ContextVar('onegram_hook_account', default=None)
_plugin = contextvars.ContextVar('onegram_plugin', default=None)
_generation = contextvars.ContextVar('onegram_plugin_generation', default=None)


def current_account():
    return _account.get()


def current_plugin():
    from onegram import plugins
    return plugins.current_plugin() or _plugin.get()


def current_generation():
    record = current_plugin()
    if record is not None and record is not _plugin.get():
        return record.thread_generation
    return _generation.get()


class account(object):
    __slots__ = ('_value', '_token')

    def __init__(self, value):
        self._value = value

    def __enter__(self):
        self._token = _account.set(self._value)

    def __exit__(self, kind, error, traceback):
        _account.reset(self._token)


class plugin(object):
    __slots__ = ('_record', '_requested_generation', '_token', '_generation_token')

    def __init__(self, record, generation=None):
        self._record = record
        self._requested_generation = generation

    def __enter__(self):
        record = self._record
        generation = self._requested_generation
        if generation is None and _plugin.get() is record:
            generation = _generation.get()
        if generation is None and record is not None:
            generation = record.thread_generation
        self._token = _plugin.set(record)
        self._generation_token = _generation.set(generation)

    def __exit__(self, kind, error, traceback):
        _generation.reset(self._generation_token)
        _plugin.reset(self._token)


def capture():
    context = contextvars.copy_context()
    record = current_plugin()
    if record is not None and record is not _plugin.get():
        context.run(_plugin.set, record)
        context.run(_generation.set, record.thread_generation)
    return context
