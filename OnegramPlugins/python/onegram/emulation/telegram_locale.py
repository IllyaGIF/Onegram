import json
import os
import threading
import time

from onegram import sink

QUANTITY_OTHER = 0
QUANTITY_ZERO = 1
QUANTITY_ONE = 2
QUANTITY_TWO = 4
QUANTITY_FEW = 8
QUANTITY_MANY = 16
_QUANTITY_NAMES = {QUANTITY_ZERO: 'zero', QUANTITY_ONE: 'one', QUANTITY_TWO: 'two', QUANTITY_FEW: 'few', QUANTITY_MANY: 'many', QUANTITY_OTHER: 'other'}


def _one(count):
    return QUANTITY_ONE if count == 1 else QUANTITY_OTHER


def _none(count):
    return QUANTITY_OTHER


def _czech(count):
    if count == 1:
        return QUANTITY_ONE
    if 2 <= count <= 4:
        return QUANTITY_FEW
    return QUANTITY_OTHER


def _french(count):
    return QUANTITY_ONE if 0 <= count < 2 else QUANTITY_OTHER


def _balkan(count):
    rem100 = count % 100
    rem10 = count % 10
    if rem10 == 1 and rem100 != 11:
        return QUANTITY_ONE
    if 2 <= rem10 <= 4 and not 12 <= rem100 <= 14:
        return QUANTITY_FEW
    if rem10 == 0 or 5 <= rem10 <= 9 or 11 <= rem100 <= 14:
        return QUANTITY_MANY
    return QUANTITY_OTHER


def _serbian(count):
    rem100 = count % 100
    rem10 = count % 10
    if rem10 == 1 and rem100 != 11:
        return QUANTITY_ONE
    if 2 <= rem10 <= 4 and not 12 <= rem100 <= 14:
        return QUANTITY_FEW
    return QUANTITY_OTHER


def _latvian(count):
    if count == 0:
        return QUANTITY_ZERO
    if count % 10 == 1 and count % 100 != 11:
        return QUANTITY_ONE
    return QUANTITY_OTHER


def _lithuanian(count):
    rem100 = count % 100
    rem10 = count % 10
    if rem10 == 1 and not 11 <= rem100 <= 19:
        return QUANTITY_ONE
    if 2 <= rem10 <= 9 and not 11 <= rem100 <= 19:
        return QUANTITY_FEW
    return QUANTITY_OTHER


def _polish(count):
    rem100 = count % 100
    rem10 = count % 10
    if count == 1:
        return QUANTITY_ONE
    if 2 <= rem10 <= 4 and not 12 <= rem100 <= 14:
        return QUANTITY_FEW
    if 0 <= rem10 <= 1 or 5 <= rem10 <= 9 or 12 <= rem100 <= 14:
        return QUANTITY_MANY
    return QUANTITY_OTHER


def _romanian(count):
    rem100 = count % 100
    if count == 1:
        return QUANTITY_ONE
    if count == 0 or 1 <= rem100 <= 19:
        return QUANTITY_FEW
    return QUANTITY_OTHER


def _slovenian(count):
    rem100 = count % 100
    if rem100 == 1:
        return QUANTITY_ONE
    if rem100 == 2:
        return QUANTITY_TWO
    if 3 <= rem100 <= 4:
        return QUANTITY_FEW
    return QUANTITY_OTHER


def _arabic(count):
    rem100 = count % 100
    if count == 0:
        return QUANTITY_ZERO
    if count == 1:
        return QUANTITY_ONE
    if count == 2:
        return QUANTITY_TWO
    if 3 <= rem100 <= 10:
        return QUANTITY_FEW
    if 11 <= rem100 <= 99:
        return QUANTITY_MANY
    return QUANTITY_OTHER


def _macedonian(count):
    return QUANTITY_ONE if count % 10 == 1 and count != 11 else QUANTITY_OTHER


def _welsh(count):
    return {0: QUANTITY_ZERO, 1: QUANTITY_ONE, 2: QUANTITY_TWO, 3: QUANTITY_FEW, 6: QUANTITY_MANY}.get(count, QUANTITY_OTHER)


def _langi(count):
    return {0: QUANTITY_ZERO, 1: QUANTITY_ONE}.get(count, QUANTITY_OTHER)


def _tachelhit(count):
    if 0 <= count <= 1:
        return QUANTITY_ONE
    if 2 <= count <= 10:
        return QUANTITY_FEW
    return QUANTITY_OTHER


def _maltese(count):
    rem100 = count % 100
    if count == 1:
        return QUANTITY_ONE
    if count == 0 or 2 <= rem100 <= 10:
        return QUANTITY_FEW
    if 11 <= rem100 <= 19:
        return QUANTITY_MANY
    return QUANTITY_OTHER


def _two(count):
    return {1: QUANTITY_ONE, 2: QUANTITY_TWO}.get(count, QUANTITY_OTHER)


def _zero(count):
    return QUANTITY_ONE if count in (0, 1) else QUANTITY_OTHER


_RULES = {}
for _codes, _rule in (
        (('bem', 'brx', 'da', 'de', 'el', 'en', 'eo', 'es', 'et', 'fi', 'fo', 'gl', 'he', 'iw', 'it', 'nb', 'nl', 'nn', 'no', 'sv', 'af', 'bg', 'bn', 'ca', 'eu', 'fur', 'fy', 'gu', 'ha', 'is', 'ku', 'lb', 'ml', 'mr', 'nah', 'ne', 'om', 'or', 'pa', 'pap', 'ps', 'so', 'sq', 'sw', 'ta', 'te', 'tk', 'ur', 'zu', 'mn', 'gsw', 'chr', 'rm', 'pt', 'an', 'ast'), _one),
        (('cs', 'sk'), _czech),
        (('ff', 'fr', 'kab'), _french),
        (('ru', 'uk', 'be'), _balkan),
        (('sr', 'hr', 'bs', 'sh'), _serbian),
        (('lv',), _latvian),
        (('lt',), _lithuanian),
        (('pl',), _polish),
        (('ro', 'mo'), _romanian),
        (('sl',), _slovenian),
        (('ar',), _arabic),
        (('mk',), _macedonian),
        (('cy',), _welsh),
        (('br',), _welsh),
        (('lag',), _langi),
        (('shi',), _tachelhit),
        (('mt',), _maltese),
        (('ga', 'se', 'sma', 'smi', 'smj', 'smn', 'sms'), _two),
        (('ak', 'am', 'bh', 'fil', 'tl', 'guw', 'hi', 'ln', 'mg', 'nso', 'ti', 'wa'), _zero),
        (('az', 'bm', 'fa', 'ig', 'hu', 'ja', 'kde', 'kea', 'ko', 'my', 'ses', 'sg', 'to', 'tr', 'vi', 'wo', 'yo', 'zh', 'bo', 'dz', 'id', 'jv', 'jw', 'ka', 'km', 'kn', 'ms', 'th', 'in'), _none)):
    for _code in _codes:
        _RULES[_code] = _rule

_RTL = frozenset(('ar', 'fa', 'he', 'iw', 'ur', 'ps', 'ku', 'ckb', 'yi', 'dv', 'sd', 'ug'))
_lock = threading.RLock()
_state = {'code': None, 'pack': None, 'loading': False, 'listeners': []}


def _native_code():
    from onegram.native import language
    return language.code()


def normalize(code):
    code = str(code or 'en').strip().lower().replace('_', '-')
    if code.endswith('-raw'):
        code = code[:-4]
    return code or 'en'


def code():
    with _lock:
        if _state['code'] is None:
            _state['code'] = normalize(_native_code())
        return _state['code']


def base_code():
    return code().split('-', 1)[0]


def is_rtl():
    return base_code() in _RTL


def set_code(value):
    value = normalize(value)
    from onegram.native import language
    language.set_code(value)
    with _lock:
        if value == _state['code']:
            return
        _state['code'] = value
        _state['pack'] = None
        listeners = list(_state['listeners'])
    for listener in listeners:
        listener()
    refresh()


def add_listener(listener):
    with _lock:
        _state['listeners'].append(listener)


def _cache_path(locale):
    from onegram import paths
    directory = os.path.join(paths.get('cache'), 'langpack')
    os.makedirs(directory, exist_ok=True)
    return os.path.join(directory, 'android_%s.json' % locale)


def _load_cached(locale):
    from onegram import paths
    if not paths.has('cache'):
        return {'version': 0, 'strings': {}}
    try:
        with open(_cache_path(locale), 'r', encoding='utf-8') as handle:
            value = json.load(handle)
        if isinstance(value.get('strings'), dict):
            return value
    except (OSError, ValueError):
        pass
    return {'version': 0, 'strings': {}}


def _pack():
    with _lock:
        pack = _state['pack']
        if pack is None:
            pack = _load_cached(code()) if code() != 'en' else {'version': 0, 'strings': {}}
            _state['pack'] = pack
        return pack


def get(key):
    if not key:
        return None
    locale = code()
    if locale != 'en':
        value = _pack()['strings'].get(key)
        if value is not None:
            return value
        from onegram.emulation import android_resources
        bundled = android_resources.bundled_strings(locale) if locale in android_resources.bundled_locales() else {}
        value = bundled.get(key)
        if value is None and '-' in locale:
            base = locale.split('-', 1)[0]
            if base in android_resources.bundled_locales():
                value = android_resources.bundled_strings(base).get(key)
        if value is not None:
            return value
    from onegram.emulation import android_resources
    return android_resources.bundled_strings('en').get(key)


def quantity(count):
    rule = _RULES.get(base_code(), _one)
    return rule(int(count))


def quantity_name(count):
    return _QUANTITY_NAMES[quantity(count)]


def plural(key, count):
    value = get('%s_%s' % (key, quantity_name(count)))
    if value is None:
        value = get(key + '_other')
    return value


def _apply_difference(locale, difference):
    pack = _load_cached(locale) if difference.from_version else {'version': 0, 'strings': {}}
    strings = dict(pack['strings'])
    for item in difference.strings:
        name = type(item).__name__
        if name == 'TL_langPackString':
            strings[item.key] = item.value
        elif name == 'TL_langPackStringPluralized':
            for suffix in ('zero', 'one', 'two', 'few', 'many', 'other'):
                value = getattr(item, suffix + '_value', None)
                target = '%s_%s' % (item.key, suffix)
                if value:
                    strings[target] = value
                else:
                    strings.pop(target, None)
        elif name == 'TL_langPackStringDeleted':
            for suffix in ('', '_zero', '_one', '_two', '_few', '_many', '_other'):
                strings.pop(item.key + suffix, None)
    result = {'version': int(difference.version), 'strings': strings, 'updated': int(time.time())}
    path = _cache_path(locale)
    temporary = path + '.tmp'
    with open(temporary, 'w', encoding='utf-8') as handle:
        json.dump(result, handle, ensure_ascii=False, separators=(',', ':'))
    os.replace(temporary, path)
    with _lock:
        if code() == locale:
            _state['pack'] = result


def refresh():
    locale = code()
    if locale == 'en':
        return
    with _lock:
        if _state['loading']:
            return
        _state['loading'] = True
    try:
        from onegram import accounts, tl
        from onegram.emulation.telegram_tgnet import ConnectionsManager
        containers = tl.containers()['TLRPC']
        cached = _load_cached(locale)
        if cached['version']:
            request = containers['TL_langpack_getDifference']()
            request.lang_pack = 'android'
            request.lang_code = locale
            request.from_version = cached['version']
        else:
            request = containers['TL_langpack_getLangPack']()
            request.lang_pack = 'android'
            request.lang_code = locale

        def complete(response, error):
            with _lock:
                _state['loading'] = False
            if error is not None or response is None:
                sink.write(5, 'pysdk', 'Language pack %s was not loaded: %s' % (locale, getattr(error, 'text', error)))
                return
            try:
                _apply_difference(locale, response)
            except Exception as failure:
                sink.write(6, 'pysdk', 'Language pack %s could not be stored: %s' % (locale, failure))

        ConnectionsManager.getInstance(accounts.selected_account()).sendRequest(request, complete)
    except Exception as failure:
        with _lock:
            _state['loading'] = False
        sink.write(5, 'pysdk', 'Language pack %s request failed: %s' % (locale, failure))
