import ast
import math
import re
import types

METADATA_KEYS = ('__id__', '__name__', '__description__', '__author__', '__version__', '__icon__',
                 '__app_version__', '__sdk_version__', '__requirements__', '__min_version__', '__min_sdk__', '__load_timeout__')
SINGLE_FILE_ID = re.compile(r'^[A-Za-z][A-Za-z0-9_-]{1,31}$')
STRUCTURED_ID = re.compile(r'^[A-Za-z0-9_]{2,32}$')


class MetadataError(ValueError):
    pass


def _literal(node):
    try:
        return ast.literal_eval(node)
    except (ValueError, TypeError, SyntaxError, MemoryError, RecursionError):
        return None


def parse_metadata(source, filename='<plugin>'):
    if isinstance(source, bytes):
        try:
            source = source.decode('utf-8-sig')
        except UnicodeDecodeError as error:
            raise MetadataError('%s has invalid UTF-8 encoding' % filename) from error
    from onegram import source_parsing
    try:
        tree = source_parsing.parse(source, filename)
    except RecursionError as error:
        raise MetadataError('%s: statement is nested deeper than the parser allows' % filename) from error
    except MemoryError as error:
        raise MetadataError('%s is too complex to read its metadata' % filename) from error
    except SyntaxError as error:
        raise MetadataError('Syntax error in %s, line %s: %s' % (filename, error.lineno, error.msg)) from error
    values = {}
    for node in tree.body:
        targets = []
        value = None
        if isinstance(node, ast.Assign):
            targets = [target.id for target in node.targets if isinstance(target, ast.Name)]
            value = node.value
        elif isinstance(node, ast.AnnAssign) and isinstance(node.target, ast.Name) and node.value is not None:
            targets = [node.target.id]
            value = node.value
        for name in targets:
            if name in METADATA_KEYS:
                values[name] = _literal(value)
    return normalize_single_file(values)


def _text(value):
    if value is None:
        return None
    if isinstance(value, str):
        return value
    return str(value)


def _requirements(value):
    if value is None:
        return []
    if isinstance(value, str):
        return [item.strip() for item in value.split(',') if item.strip()]
    if isinstance(value, (list, tuple)):
        return [str(item).strip() for item in value if str(item).strip()]
    raise MetadataError('__requirements__ must be a list of strings')


def _load_timeout(value):
    if value is None:
        return None
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not 0 < value <= 120 or not math.isfinite(value):
        raise MetadataError('__load_timeout__ must be a finite number between 0 and 120 seconds')
    return float(value)


def normalize_single_file(values):
    identifier = _text(values.get('__id__'))
    name = _text(values.get('__name__'))
    if not identifier:
        raise MetadataError('Plugin __id__ is missing')
    if not SINGLE_FILE_ID.match(identifier):
        raise MetadataError('Invalid plugin __id__ %r: 2-32 characters, starting with a letter; only letters, digits, "_" and "-"' % identifier)
    if not name:
        raise MetadataError('Plugin __name__ is missing')
    app_version = _text(values.get('__app_version__'))
    minimum = _text(values.get('__min_version__'))
    if not app_version and minimum:
        app_version = '>=' + minimum.lstrip('>=')
    return {
        'id': identifier,
        'name': name,
        'description': _text(values.get('__description__')) or '',
        'author': _text(values.get('__author__')) or '',
        'version': _text(values.get('__version__')) or '1.0',
        'icon': _text(values.get('__icon__')) or '',
        'app_version': app_version or '',
        'sdk_version': _text(values.get('__sdk_version__')) or '',
        'min_sdk': _text(values.get('__min_sdk__')) or '',
        'min_sdk_declared': '__min_sdk__' in values,
        'load_timeout': _load_timeout(values.get('__load_timeout__')),
        'requirements': _requirements(values.get('__requirements__')),
        'requires': {},
    }


_REQUIRES_KEY = re.compile(r'^\s*([A-Za-z0-9_]+)\s*(?:\(\s*([^)]*?)\s*\))?\s*$')


def normalize_structured(values):
    if not isinstance(values, dict):
        raise MetadataError('Metadata must be a mapping')
    normalized = {}
    for key, value in values.items():
        key = str(key)
        if len(key) > 4 and key.startswith('__') and key.endswith('__'):
            key = key[2:-2]
        normalized[key] = value
    identifier = _text(normalized.get('id'))
    name = _text(normalized.get('name'))
    if not identifier:
        raise MetadataError('Metadata id is missing')
    if not STRUCTURED_ID.match(identifier):
        raise MetadataError('Invalid plugin id %r: 2-32 characters; only ASCII letters, digits and "_"' % identifier)
    if not name:
        raise MetadataError('Metadata name is missing')
    requires = {}
    raw_requires = normalized.get('requires') or {}
    if not isinstance(raw_requires, dict):
        raise MetadataError('requires must be a mapping')
    for key, link in raw_requires.items():
        match = _REQUIRES_KEY.match(str(key))
        if match is None or not STRUCTURED_ID.match(match.group(1)):
            raise MetadataError('Invalid required plugin %r' % key)
        requires[match.group(1)] = {'version': match.group(2) or '', 'link': _text(link) or ''}
    app_version = _text(normalized.get('app_version'))
    minimum = _text(normalized.get('min_version'))
    if not app_version and minimum:
        app_version = '>=' + minimum.lstrip('>=')
    result = dict(normalized)
    result.update({
        'id': identifier,
        'name': name,
        'description': _text(normalized.get('description')) or 'Description not provided',
        'author': _text(normalized.get('author')) or 'Unknown author',
        'version': _text(normalized.get('version')) or '1.0.0',
        'icon': _text(normalized.get('icon')) or '',
        'app_version': app_version or '',
        'sdk_version': _text(normalized.get('sdk_version')) or '',
        'min_sdk': _text(normalized.get('min_sdk')) or '',
        'min_sdk_declared': bool(normalized.get('min_sdk_declared', 'min_sdk' in normalized)),
        'load_timeout': _load_timeout(normalized.get('load_timeout')),
        'requirements': _requirements(normalized.get('requirements')),
        'requires': requires,
    })
    return result



def parser_fingerprint():
    from onegram.fingerprint import code_fingerprint
    functions = [value for name, value in sorted(globals().items()) if isinstance(value, types.FunctionType) and value.__module__ == __name__]
    return code_fingerprint(functions, METADATA_KEYS)
