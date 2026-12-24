import ctypes
import functools
import threading

from onegram.emulation import native_icu

UNUM_DECIMAL = 1
UNUM_CURRENCY = 2
UNUM_PERCENT = 3
UNUM_SCIENTIFIC = 4
UNUM_SYMBOLS = ('decimal', 'grouping', 'pattern_separator', 'percent', 'zero_digit', 'digit', 'minus', 'plus', 'currency', 'international_currency',
                'monetary_separator', 'exponential', 'permill', 'pad_escape', 'infinity', 'nan', 'significant_digit', 'monetary_grouping')
UDAT_SYMBOLS = {'eras': 0, 'months': 1, 'short_months': 2, 'weekdays': 3, 'short_weekdays': 4, 'am_pms': 5, 'localized_chars': 6, 'era_names': 7,
                'narrow_months': 8, 'narrow_weekdays': 9, 'standalone_months': 10, 'standalone_short_months': 11, 'standalone_narrow_months': 12,
                'standalone_weekdays': 13, 'standalone_short_weekdays': 14, 'standalone_narrow_weekdays': 15}
UCAL_FIRST_DAY_OF_WEEK = 1
UCAL_MINIMAL_DAYS_IN_FIRST_WEEK = 2
_ZONE_TYPES = {(False, False): 0, (False, True): 1, (True, False): 2, (True, True): 3}

_pointer = ctypes.c_void_p
_status_pointer = ctypes.POINTER(ctypes.c_int32)
_lock = threading.Lock()


def _api(name, restype, *argtypes):
    return native_icu.function(name, restype, *argtypes)


def _read_string(call):
    size = 64
    while True:
        buffer = ctypes.create_string_buffer(size * 2)
        status = native_icu.status()
        length = call(buffer, size, ctypes.byref(status))
        if status.value == native_icu.U_BUFFER_OVERFLOW_ERROR or length > size:
            size = length + 1
            continue
        native_icu.check(status)
        return buffer.raw[:length * 2].decode('utf-16-le', 'surrogatepass')


def _encode_locale(identifier):
    return (identifier or '').encode('ascii', 'replace')


@functools.lru_cache(maxsize=64)
def decimal_symbols(identifier):
    status = native_icu.status()
    open_format = _api('unum_open', _pointer, ctypes.c_int, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, _pointer, _status_pointer)
    handle = open_format(UNUM_DECIMAL, None, 0, _encode_locale(identifier), None, ctypes.byref(status))
    native_icu.check(status)
    get_symbol = _api('unum_getSymbol', ctypes.c_int32, _pointer, ctypes.c_int, ctypes.c_char_p, ctypes.c_int32, _status_pointer)
    try:
        symbols = {}
        for index, name in enumerate(UNUM_SYMBOLS):
            symbols[name] = _read_string(lambda buffer, size, status, index=index: get_symbol(handle, index, buffer, size, status))
        return symbols
    finally:
        _api('unum_close', None, _pointer)(handle)


@functools.lru_cache(maxsize=128)
def number_pattern(identifier, style):
    status = native_icu.status()
    open_format = _api('unum_open', _pointer, ctypes.c_int, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, _pointer, _status_pointer)
    handle = open_format(style, None, 0, _encode_locale(identifier), None, ctypes.byref(status))
    native_icu.check(status)
    to_pattern = _api('unum_toPattern', ctypes.c_int32, _pointer, ctypes.c_int8, ctypes.c_char_p, ctypes.c_int32, _status_pointer)
    try:
        return _read_string(lambda buffer, size, status: to_pattern(handle, 0, buffer, size, status))
    finally:
        _api('unum_close', None, _pointer)(handle)


def _open_date(identifier, time_style, date_style):
    status = native_icu.status()
    zone, zone_length = native_icu.uchars('UTC')
    open_format = _api('udat_open', _pointer, ctypes.c_int, ctypes.c_int, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32,
                       _status_pointer)
    handle = open_format(time_style, date_style, _encode_locale(identifier), zone, zone_length, None, 0, ctypes.byref(status))
    native_icu.check(status)
    return handle


@functools.lru_cache(maxsize=64)
def date_symbols(identifier):
    handle = _open_date(identifier, 2, 2)
    count = _api('udat_countSymbols', ctypes.c_int32, _pointer, ctypes.c_int)
    get_symbol = _api('udat_getSymbols', ctypes.c_int32, _pointer, ctypes.c_int, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, _status_pointer)
    try:
        symbols = {}
        for name, kind in UDAT_SYMBOLS.items():
            values = []
            for index in range(count(handle, kind)):
                values.append(_read_string(lambda buffer, size, status, kind=kind, index=index: get_symbol(handle, kind, index, buffer, size, status)))
            symbols[name] = tuple(values)
        return symbols
    finally:
        _api('udat_close', None, _pointer)(handle)


@functools.lru_cache(maxsize=128)
def date_pattern(identifier, date_style, time_style):
    handle = _open_date(identifier, time_style, date_style)
    to_pattern = _api('udat_toPattern', ctypes.c_int32, _pointer, ctypes.c_int8, ctypes.c_char_p, ctypes.c_int32, _status_pointer)
    try:
        return _read_string(lambda buffer, size, status: to_pattern(handle, 0, buffer, size, status))
    finally:
        _api('udat_close', None, _pointer)(handle)


@functools.lru_cache(maxsize=256)
def best_pattern(identifier, skeleton):
    status = native_icu.status()
    generator = _api('udatpg_open', _pointer, ctypes.c_char_p, _status_pointer)(_encode_locale(identifier), ctypes.byref(status))
    native_icu.check(status)
    text, length = native_icu.uchars(skeleton)
    best = _api('udatpg_getBestPattern', ctypes.c_int32, _pointer, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, _status_pointer)
    try:
        return _read_string(lambda buffer, size, status: best(generator, text, length, buffer, size, status))
    finally:
        _api('udatpg_close', None, _pointer)(generator)


def _open_calendar(zone, identifier):
    status = native_icu.status()
    text, length = native_icu.uchars(zone)
    handle = _api('ucal_open', _pointer, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int, _status_pointer)(
        text, length, _encode_locale(identifier), 1, ctypes.byref(status))
    native_icu.check(status)
    return handle


@functools.lru_cache(maxsize=512)
def zone_display_name(zone, daylight, short, identifier):
    handle = _open_calendar(zone, identifier)
    display = _api('ucal_getTimeZoneDisplayName', ctypes.c_int32, _pointer, ctypes.c_int, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int32, _status_pointer)
    try:
        return _read_string(lambda buffer, size, status: display(handle, _ZONE_TYPES[(bool(daylight), bool(short))], _encode_locale(identifier), buffer, size, status))
    finally:
        _api('ucal_close', None, _pointer)(handle)


@functools.lru_cache(maxsize=64)
def week_data(identifier):
    handle = _open_calendar('UTC', identifier)
    attribute = _api('ucal_getAttribute', ctypes.c_int32, _pointer, ctypes.c_int)
    try:
        return attribute(handle, UCAL_FIRST_DAY_OF_WEEK), attribute(handle, UCAL_MINIMAL_DAYS_IN_FIRST_WEEK)
    finally:
        _api('ucal_close', None, _pointer)(handle)


def default_zone():
    getter = _api('ucal_getDefaultTimeZone', ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, _status_pointer)
    with _lock:
        return _read_string(lambda buffer, size, status: getter(buffer, size, status))


@functools.lru_cache(maxsize=256)
def zone_aliases(zone):
    text, length = native_icu.uchars(zone)
    aliases = []
    canonical = _api('ucal_getCanonicalTimeZoneID', ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, ctypes.POINTER(ctypes.c_int8),
                     _status_pointer)
    try:
        aliases.append(_read_string(lambda buffer, size, status: canonical(text, length, buffer, size, None, status)))
    except native_icu.ICUError:
        return ()
    try:
        iana = _api('ucal_getIanaTimeZoneID', ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32, _status_pointer)
        aliases.append(_read_string(lambda buffer, size, status: iana(text, length, buffer, size, status)))
    except (OSError, native_icu.ICUError):
        pass
    return tuple(alias for index, alias in enumerate(aliases) if alias and alias != zone and alias not in aliases[:index])


@functools.lru_cache(maxsize=1)
def zone_identifiers():
    status = native_icu.status()
    enumeration = _api('ucal_openTimeZones', _pointer, _status_pointer)(ctypes.byref(status))
    native_icu.check(status)
    following = _api('uenum_unext', _pointer, _pointer, ctypes.POINTER(ctypes.c_int32), _status_pointer)
    names = []
    try:
        while True:
            length = ctypes.c_int32(0)
            status = native_icu.status()
            pointer = following(enumeration, ctypes.byref(length), ctypes.byref(status))
            native_icu.check(status)
            if not pointer:
                break
            names.append(native_icu.from_uchars(pointer, length.value))
    finally:
        _api('uenum_close', None, _pointer)(enumeration)
    return tuple(names)
