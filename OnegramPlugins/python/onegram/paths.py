import os

_paths = {}


def configure(config):
    for key in ('home', 'stdlib', 'runtime', 'data', 'plugins', 'settings', 'site_packages', 'files', 'logs', 'cache', 'documents'):
        value = config.get(key)
        if value:
            _paths[key] = value
    for key in ('data', 'plugins', 'settings', 'site_packages', 'files', 'logs', 'cache'):
        if key in _paths:
            os.makedirs(_paths[key], exist_ok=True)


def get(key):
    try:
        return _paths[key]
    except KeyError:
        raise RuntimeError('Plugin runtime path %r is not configured' % key) from None


def has(key):
    return key in _paths
