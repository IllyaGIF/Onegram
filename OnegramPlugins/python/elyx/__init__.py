from onegram.elyx_environment import (
    Asset,
    AssetNotFoundException,
    Assets,
    AssetsDirNotFoundException,
    LazyDict,
    SettingsController,
    Strings,
)
from onegram.elyx_callbacks import Callback, Callback2, Callback3, CallbackReturn, OnClickListener, Runnable, gen, gen2

__all__ = (
    'Asset',
    'AssetNotFoundException',
    'Assets',
    'AssetsDirNotFoundException',
    'Callback',
    'Callback2',
    'Callback3',
    'CallbackReturn',
    'LazyDict',
    'OnClickListener',
    'Runnable',
    'SettingsController',
    'Strings',
    'gen',
    'gen2',
    'get_environment',
    'import_module',
    'mvel_execute',
)

_DYNAMIC = ('assets', 'metainfo', 'refmap', 'settings', 'strings')


def get_environment():
    from onegram.elyx_environment import caller_record
    record = caller_record()
    if record is None or record.environment is None:
        raise RuntimeError('Elyx environment is only available from plugin code')
    return dict(record.environment)


def import_module(name, package=None):
    import importlib
    from onegram import structured
    from onegram.elyx_environment import caller_record
    record = caller_record()
    if record is None or not record.is_structured:
        return importlib.import_module(name, package)
    return structured.import_local(record, name, package)


def mvel_execute(script, data, to_type=None, java_instance=None):
    from onegram import mvel
    if not isinstance(data, dict):
        raise TypeError('data must be a dict or java.util.HashMap')
    variables = dict(data)
    if java_instance is not None:
        variables.setdefault('this', java_instance)
    from onegram import jvm
    result = mvel.execute(script, variables, jvm.resolve_qualified_name, java_instance)
    if to_type is not None:
        result = jvm.convert(result, to_type)
    return result


def __getattr__(name):
    if name in _DYNAMIC:
        from onegram.elyx_environment import caller_record
        record = caller_record()
        environment = record.environment if record is not None else None
        if environment is not None and name in environment:
            return environment[name]
        raise ImportError('Elyx environment value %r is not available for this plugin' % name)
    raise AttributeError(name)
