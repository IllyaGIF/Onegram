from functools import lru_cache


def _schema_constructors(schema):
    constructors = []
    for row in schema.CLASSES:
        name, constructor, tl_name, tl_type, is_method = row[2], row[6], row[7], row[8], row[9]
        if tl_name is None or constructor is None:
            continue
        if is_method:
            category = 'request'
        elif tl_type == 'Update':
            category = 'update'
        elif tl_type == 'Updates':
            category = 'updates'
        else:
            continue
        constructors.append((constructor & 0xffffffff, name, category))
    return tuple(constructors)


@lru_cache(maxsize=1)
def _bundled_constructors():
    from onegram import tl_schema
    return _schema_constructors(tl_schema)


def hookable_constructors(schema=None):
    return _bundled_constructors() if schema is None else _schema_constructors(schema)


@lru_cache(maxsize=1)
def constructors_by_name():
    index = {}
    for entry in hookable_constructors():
        index.setdefault(entry[1], []).append(entry)
    return index
