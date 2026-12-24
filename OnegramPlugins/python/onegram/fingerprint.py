import hashlib
import types


def _canonical(value):
    if isinstance(value, types.CodeType):
        return ('code', value.co_code, value.co_names, value.co_varnames, value.co_freevars, value.co_cellvars,
                value.co_argcount, value.co_posonlyargcount, value.co_kwonlyargcount, value.co_flags,
                tuple(_canonical(constant) for constant in value.co_consts))
    if isinstance(value, (set, frozenset)):
        return ('set', tuple(sorted(repr(_canonical(item)) for item in value)))
    if isinstance(value, dict):
        return ('dict', tuple(sorted((repr(_canonical(key)), repr(_canonical(item))) for key, item in value.items())))
    if isinstance(value, (list, tuple)):
        return (type(value).__name__, tuple(_canonical(item) for item in value))
    return value


def code_fingerprint(functions, values=()):
    digest = hashlib.sha256(repr(_canonical(values)).encode('utf-8'))
    for function in functions:
        digest.update(function.__qualname__.encode('utf-8'))
        digest.update(repr(_canonical(function.__code__)).encode('utf-8'))
    return digest.hexdigest()
