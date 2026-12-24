import re
import threading

from onegram import jcollections, jvm
from onegram.emulation import java_lang, java_locale_data as _data, native_locale
from onegram.emulation.java_io import Serializable
from onegram.emulation.java_lang_core import Cloneable, Double, Enum, define_enum, double_string
from onegram.jvm import JavaObject, java_class

_OLD_CODES = {'he': 'iw', 'yi': 'ji', 'id': 'in'}
_NEW_CODES = {'iw': 'he', 'ji': 'yi', 'in': 'id'}
_ALPHA = frozenset('abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ')
_DIGITS = frozenset('0123456789')
_ALPHANUMERIC = _ALPHA | _DIGITS
_UNDETERMINED = 'und'
_PRIVATE_USE_VARIANT = 'lvariant'
_GRANDFATHERED = {
    'art-lojban': 'jbo',
    'cel-gaulish': 'xtg-x-cel-gaulish',
    'en-gb-oed': 'en-GB-x-oed',
    'i-ami': 'ami',
    'i-bnn': 'bnn',
    'i-default': 'en-x-i-default',
    'i-enochian': 'und-x-i-enochian',
    'i-hak': 'hak',
    'i-klingon': 'tlh',
    'i-lux': 'lb',
    'i-mingo': 'see-x-i-mingo',
    'i-navajo': 'nv',
    'i-pwn': 'pwn',
    'i-tao': 'tao',
    'i-tay': 'tay',
    'i-tsu': 'tsu',
    'no-bok': 'nb',
    'no-nyn': 'nn',
    'sgn-be-fr': 'sfb',
    'sgn-be-nl': 'vgt',
    'sgn-ch-de': 'sgg',
    'zh-guoyu': 'cmn',
    'zh-hakka': 'hak',
    'zh-min': 'nan-x-zh-min',
    'zh-min-nan': 'nan',
    'zh-xiang': 'hsn',
}
_EQUIVALENT_LANGUAGES = (
    ('he', 'iw'),
    ('id', 'in'),
    ('yi', 'ji'),
    ('jv', 'jw'),
    ('ro', 'mo'),
    ('jbo', 'art-lojban'),
    ('ami', 'i-ami'),
    ('bnn', 'i-bnn'),
    ('hak', 'i-hak', 'zh-hakka', 'zh-hak'),
    ('tlh', 'i-klingon'),
    ('lb', 'i-lux'),
    ('nv', 'i-navajo'),
    ('pwn', 'i-pwn'),
    ('tao', 'i-tao'),
    ('tay', 'i-tay'),
    ('tsu', 'i-tsu'),
    ('nb', 'no-bok'),
    ('nn', 'no-nyn'),
    ('sfb', 'sgn-be-fr'),
    ('vgt', 'sgn-be-nl'),
    ('sgg', 'sgn-ch-de'),
    ('cmn', 'zh-guoyu', 'zh-cmn'),
    ('cmn-hans', 'zh-cmn-hans'),
    ('cmn-hant', 'zh-cmn-hant'),
    ('nan', 'zh-min-nan', 'zh-nan'),
    ('hsn', 'zh-xiang', 'zh-hsn'),
    ('yue', 'zh-yue'),
    ('gan', 'zh-gan'),
    ('wuu', 'zh-wuu'),
)
_EQUIVALENT_REGIONS = {
    '-alalc97': '-heploc',
    '-bu': '-mm',
    '-cd': '-zr',
    '-de': '-dd',
    '-dd': '-de',
    '-fr': '-fx',
    '-fx': '-fr',
    '-heploc': '-alalc97',
    '-mm': '-bu',
    '-tl': '-tp',
    '-tp': '-tl',
    '-ye': '-yd',
    '-yd': '-ye',
    '-zr': '-cd',
}


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _lower(text):
    return ''.join(chr(ord(character) + 32) if 'A' <= character <= 'Z' else character for character in text)


def _upper(text):
    return ''.join(chr(ord(character) - 32) if 'a' <= character <= 'z' else character for character in text)


def _title(text):
    return _upper(text[:1]) + _lower(text[1:])


def _alpha(text):
    return bool(text) and all(character in _ALPHA for character in text)


def _numeric(text):
    return bool(text) and all(character in _DIGITS for character in text)


def _alphanumeric(text):
    return bool(text) and all(character in _ALPHANUMERIC for character in text)


def _is_language(text):
    return 2 <= len(text) <= 8 and _alpha(text)


def _is_extlang(text):
    return len(text) == 3 and _alpha(text)


def _is_script(text):
    return len(text) == 4 and _alpha(text)


def _is_region(text):
    return (len(text) == 2 and _alpha(text)) or (len(text) == 3 and _numeric(text))


def _is_variant(text):
    if 5 <= len(text) <= 8:
        return _alphanumeric(text)
    return len(text) == 4 and text[0] in _DIGITS and _alphanumeric(text)


def _is_singleton(text):
    return len(text) == 1 and text in _ALPHANUMERIC and text not in 'xX'


def _is_private_use_prefix(text):
    return len(text) == 1 and text in 'xX'


def _is_extension_subtag(text):
    return 2 <= len(text) <= 8 and _alphanumeric(text)


def _is_private_use_subtag(text):
    return 1 <= len(text) <= 8 and _alphanumeric(text)


def _is_unicode_key(text):
    return len(text) == 2 and _alphanumeric(text)


def _is_unicode_attribute(text):
    return 3 <= len(text) <= 8 and _alphanumeric(text)


_is_unicode_type = _is_unicode_attribute


def _old_language(language):
    language = _lower(language)
    return _OLD_CODES.get(language, language)


def _new_language(language):
    return _NEW_CODES.get(language, language)


class _Extensions(object):
    __slots__ = ('values', 'attributes', 'keywords', 'identifier')

    def __init__(self, values=None, attributes=(), keywords=None):
        values = {_lower(key): _lower(value) for key, value in (values or {}).items() if _lower(key) != 'u'}
        self.attributes = tuple(sorted(set(_lower(attribute) for attribute in attributes)))
        self.keywords = dict(sorted((_lower(key), _lower(kind)) for key, kind in (keywords or {}).items()))
        if self.attributes or self.keywords:
            parts = list(self.attributes)
            for key, kind in self.keywords.items():
                parts.append(key)
                if kind:
                    parts.append(kind)
            values['u'] = '-'.join(parts)
        self.values = dict(sorted(values.items()))
        parts = [key + '-' + value for key, value in self.values.items() if key != 'x']
        if 'x' in self.values:
            parts.append('x-' + self.values['x'])
        self.identifier = '-'.join(parts)

    def __bool__(self):
        return bool(self.values)

    def __eq__(self, other):
        return isinstance(other, _Extensions) and other.identifier == self.identifier

    def __hash__(self):
        return hash(self.identifier)


_NO_EXTENSIONS = _Extensions()


def _unicode_parts(subtags):
    attributes = []
    keywords = {}
    index = 0
    while index < len(subtags) and _is_unicode_attribute(subtags[index]):
        if _lower(subtags[index]) not in attributes:
            attributes.append(_lower(subtags[index]))
        index += 1
    key = None
    types = []
    while index < len(subtags):
        subtag = subtags[index]
        if _is_unicode_key(subtag):
            if key is not None:
                keywords[key] = '-'.join(types)
            key = _lower(subtag)
            if key in keywords:
                key = None
            types = []
        elif key is not None:
            types.append(subtag)
        index += 1
    if key is not None:
        keywords[key] = '-'.join(types)
    return attributes, keywords


def _compatibility(language, script, region, variant):
    if _lower(language) == 'ja' and not script and _upper(region) == 'JP' and variant == 'JP':
        return _Extensions(keywords={'ca': 'japanese'})
    if _lower(language) == 'th' and not script and _upper(region) == 'TH' and variant == 'TH':
        return _Extensions(keywords={'nu': 'thai'})
    return _NO_EXTENSIONS


class _ParseStatus(object):
    __slots__ = ('index', 'message')

    def __init__(self):
        self.index = 0
        self.message = None


class _Tokens(object):
    __slots__ = ('text', 'parts', 'position', 'starts')

    def __init__(self, text):
        self.text = text
        self.parts = text.split('-')
        self.starts = []
        offset = 0
        for part in self.parts:
            self.starts.append(offset)
            offset += len(part) + 1
        self.position = 0

    def done(self):
        return self.position >= len(self.parts)

    def current(self):
        return self.parts[self.position]

    def start(self):
        return self.starts[self.position]

    def end(self):
        return self.starts[self.position] + len(self.parts[self.position])

    def next(self):
        self.position += 1


class _LanguageTag(object):
    __slots__ = ('language', 'extlangs', 'script', 'region', 'variants', 'extensions', 'privateuse')

    def __init__(self):
        self.language = ''
        self.extlangs = []
        self.script = ''
        self.region = ''
        self.variants = []
        self.extensions = []
        self.privateuse = ''


def _parse_tag(text, status):
    grandfathered = _GRANDFATHERED.get(_lower(text))
    if grandfathered is not None:
        text = grandfathered
    tag = _LanguageTag()
    tokens = _Tokens(text)
    if not tokens.done() and _is_language(tokens.current()):
        tag.language = tokens.current()
        status.index = tokens.end()
        tokens.next()
        while not tokens.done() and len(tag.extlangs) < 3 and _is_extlang(tokens.current()):
            tag.extlangs.append(tokens.current())
            status.index = tokens.end()
            tokens.next()
        if not tokens.done() and _is_script(tokens.current()):
            tag.script = tokens.current()
            status.index = tokens.end()
            tokens.next()
        if not tokens.done() and _is_region(tokens.current()):
            tag.region = tokens.current()
            status.index = tokens.end()
            tokens.next()
        while not tokens.done() and _is_variant(tokens.current()):
            tag.variants.append(tokens.current())
            status.index = tokens.end()
            tokens.next()
        while not tokens.done() and _is_singleton(tokens.current()):
            start = tokens.start()
            parts = [tokens.current()]
            tokens.next()
            while not tokens.done() and _is_extension_subtag(tokens.current()):
                parts.append(tokens.current())
                status.index = tokens.end()
                tokens.next()
            if len(parts) == 1:
                status.index = start
                status.message = 'Incomplete extension \'%s\'' % parts[0]
                break
            tag.extensions.append('-'.join(parts))
    if status.message is None and not tokens.done() and _is_private_use_prefix(tokens.current()):
        start = tokens.start()
        parts = [tokens.current()]
        tokens.next()
        while not tokens.done() and _is_private_use_subtag(tokens.current()):
            parts.append(tokens.current())
            status.index = tokens.end()
            tokens.next()
        if len(parts) == 1:
            status.index = start
            status.message = 'Incomplete privateuse'
        else:
            tag.privateuse = '-'.join(parts)
    if status.message is None and not tokens.done():
        status.index = tokens.start()
        subtag = tokens.current()
        status.message = 'Empty subtag' if not subtag else 'Invalid subtag: ' + subtag
    return tag


def _ill_formed(message, index=-1):
    return IllformedLocaleException(message, index)


def _check_variants(variant, separator):
    offset = 0
    for part in variant.split(separator):
        if not _is_variant(part):
            return offset
        offset += len(part) + 1
    return -1


class _State(object):
    def __init__(self):
        self.clear()

    def clear(self):
        self.language = ''
        self.script = ''
        self.region = ''
        self.variant = ''
        self.clear_extensions()

    def clear_extensions(self):
        self.extensions = {}
        self.attributes = []
        self.keywords = {}

    def set_language(self, language):
        if language and not _is_language(language):
            raise _ill_formed('Ill-formed language: ' + language, 0)
        self.language = language

    def set_script(self, script):
        if script and not _is_script(script):
            raise _ill_formed('Ill-formed script: ' + script, 0)
        self.script = script

    def set_region(self, region):
        if region and not _is_region(region):
            raise _ill_formed('Ill-formed region: ' + region, 0)
        self.region = region

    def set_variant(self, variant):
        if variant:
            variant = variant.replace('-', '_')
            index = _check_variants(variant, '_')
            if index != -1:
                raise _ill_formed('Ill-formed variant: ' + variant, index)
        self.variant = variant

    def set_unicode(self, subtags):
        self.attributes, self.keywords = _unicode_parts(subtags)

    def set_extension(self, key, value):
        if not (_is_singleton(key) or _is_private_use_prefix(key)):
            raise _ill_formed('Ill-formed extension key: ' + key)
        key = _lower(key)
        if not value:
            if key == 'u':
                self.attributes = []
                self.keywords = {}
            else:
                self.extensions.pop(key, None)
            return
        value = value.replace('_', '-')
        offset = 0
        for subtag in value.split('-'):
            valid = _is_private_use_subtag(subtag) if key == 'x' else _is_extension_subtag(subtag)
            if not valid:
                raise _ill_formed('Ill-formed extension value: ' + subtag, offset)
            offset += len(subtag) + 1
        if key == 'u':
            self.set_unicode(value.split('-'))
        else:
            self.extensions[key] = value

    def set_keyword(self, key, kind):
        if not _is_unicode_key(key):
            raise _ill_formed('Ill-formed Unicode locale keyword key: ' + key)
        key = _lower(key)
        if kind is None:
            self.keywords.pop(key, None)
            return
        if kind:
            kind = kind.replace('_', '-')
            offset = 0
            for subtag in kind.split('-'):
                if not _is_unicode_type(subtag):
                    raise _ill_formed('Ill-formed Unicode locale keyword type: ' + kind, offset)
                offset += len(subtag) + 1
        self.keywords[key] = _lower(kind)

    def add_attribute(self, attribute):
        if not _is_unicode_attribute(attribute):
            raise _ill_formed('Ill-formed Unicode locale attribute: ' + attribute)
        attribute = _lower(attribute)
        if attribute not in self.attributes:
            self.attributes.append(attribute)

    def remove_attribute(self, attribute):
        if not _is_unicode_attribute(attribute):
            raise _ill_formed('Ill-formed Unicode locale attribute: ' + attribute)
        attribute = _lower(attribute)
        if attribute in self.attributes:
            self.attributes.remove(attribute)

    def set_tag(self, tag):
        self.clear()
        if tag.extlangs:
            self.language = tag.extlangs[0]
        elif _lower(tag.language) != _UNDETERMINED:
            self.language = tag.language
        self.script = tag.script
        self.region = tag.region
        self.variant = '_'.join(tag.variants)
        done = set()
        for extension in tag.extensions:
            key = _lower(extension[0])
            if key not in done:
                if key == 'u':
                    self.set_unicode(extension[2:].split('-'))
                else:
                    self.extensions[key] = extension[2:]
            done.add(key)
        if tag.privateuse:
            self.extensions['x'] = tag.privateuse[2:]

    def set_locale(self, locale):
        language = locale._language
        script = locale._script
        region = locale._region
        variant = locale._variant
        if (language == 'ja' and region == 'JP' and variant == 'JP') or (language == 'th' and region == 'TH' and variant == 'TH'):
            variant = ''
        if language and not _is_language(language):
            raise _ill_formed('Ill-formed language: ' + language)
        if script and not _is_script(script):
            raise _ill_formed('Ill-formed script: ' + script)
        if region and not _is_region(region):
            raise _ill_formed('Ill-formed region: ' + region)
        if variant:
            index = _check_variants(variant, '_')
            if index != -1:
                raise _ill_formed('Ill-formed variant: ' + variant, index)
        self.language = language
        self.script = script
        self.region = region
        self.variant = variant
        extensions = locale._extensions
        self.extensions = {key: value for key, value in extensions.values.items() if key != 'u'}
        self.attributes = list(extensions.attributes)
        self.keywords = dict(extensions.keywords)

    def _private_use_split(self):
        private = self.extensions.get('x')
        if private is None:
            return None, None
        parts = private.split('-')
        for index, part in enumerate(parts):
            if _lower(part) == _PRIVATE_USE_VARIANT:
                return '-'.join(parts[:index]), '_'.join(parts[index + 1:])
        return private, None

    def base(self):
        variant = self.variant
        _private, extra = self._private_use_split()
        if extra:
            variant = variant + '_' + extra if variant else extra
        return self.language, self.script, self.region, variant

    def locale_extensions(self):
        values = dict(self.extensions)
        private, _extra = self._private_use_split()
        if private is not None:
            if private:
                values['x'] = private
            else:
                values.pop('x', None)
        extensions = _Extensions(values, self.attributes, self.keywords)
        return extensions

    def build(self):
        language, script, region, variant = self.base()
        extensions = self.locale_extensions()
        if not extensions and variant:
            extensions = _compatibility(language, script, region, variant)
        return Locale._create(language, script, region, variant, extensions)


@java_class('java.util.IllformedLocaleException')
class IllformedLocaleException(java_lang.RuntimeException):
    java_name = 'java.util.IllformedLocaleException'

    def __init__(self, message=None, index=-1):
        if message is None:
            java_lang.RuntimeException.__init__(self)
        else:
            java_lang.RuntimeException.__init__(self, message + ('' if index < 0 else ' [at index %d]' % index))
        self._error_index = int(index)

    def getErrorIndex(self):
        return self._error_index


@java_class('java.util.MissingResourceException')
class MissingResourceException(java_lang.RuntimeException):
    java_name = 'java.util.MissingResourceException'

    def __init__(self, message, class_name=None, key=None, *cause):
        java_lang.RuntimeException.__init__(self, message, *cause)
        self._class_name = class_name
        self._key = key

    def getClassName(self):
        return self._class_name

    def getKey(self):
        return self._key


def icu_identifier(locale):
    parts = [_new_language(locale._language) or 'und']
    if locale._script:
        parts.append(locale._script)
    if locale._region:
        parts.append(locale._region)
    if locale._variant:
        if not locale._region:
            parts.append('')
        parts.append(_upper(locale._variant))
    identifier = '_'.join(parts)
    keywords = ['%s=%s' % (_ICU_KEYWORDS[key], value) for key, value in sorted(locale._extensions.keywords.items()) if key in _ICU_KEYWORDS and value]
    return identifier + '@' + ';'.join(keywords) if keywords else identifier


_ICU_KEYWORDS = {'co': 'collation', 'kn': 'colnumeric', 'ks': 'colstrength', 'nu': 'numbers'}


_TABLES = {
    'language': _data.LANGUAGE_NAMES,
    'script': _data.SCRIPT_NAMES,
    'region': _data.REGION_NAMES,
    'variant': _data.VARIANT_NAMES,
}
_NATIVE_KEYS = {
    'language': 'NSLocaleLanguageCode',
    'script': 'NSLocaleScriptCode',
    'region': 'NSLocaleCountryCode',
    'variant': 'NSLocaleVariantCode',
}


def _display(kind, code, in_locale):
    if in_locale is None:
        raise _exc('java.lang.NullPointerException', 'locale == null')
    language = _new_language(in_locale._language)
    if not language:
        return code
    if language == 'en' or not native_locale.available():
        return _TABLES[kind].get(code, code)
    name = native_locale.display_name(_NATIVE_KEYS[kind], code, icu_identifier(in_locale))
    return name if name else code


@java_class('java.util.Locale')
class Locale(Cloneable, Serializable):
    PRIVATE_USE_EXTENSION = 'x'
    UNICODE_LOCALE_EXTENSION = 'u'

    def __init__(self, language, country='', variant=''):
        if language is None or country is None or variant is None:
            raise _exc('java.lang.NullPointerException')
        language = str(language)
        country = str(country)
        variant = str(variant)
        self._assign(language, '', country, variant, _compatibility(language, '', country, variant))

    def _assign(self, language, script, region, variant, extensions):
        self._language = _old_language(language)
        self._script = _title(script)
        self._region = _upper(region)
        self._variant = variant
        self._extensions = extensions or _NO_EXTENSIONS
        self._hash = None

    @classmethod
    def _create(cls, language, script, region, variant, extensions=_NO_EXTENSIONS):
        locale = cls.__new__(cls)
        locale._assign(language, script, region, variant, extensions)
        return locale

    @staticmethod
    def of(language, country='', variant=''):
        return Locale(language, country, variant)

    @staticmethod
    def getDefault(category=None):
        with _defaults_lock:
            if category is not None:
                chosen = _defaults.get(category.name())
                if chosen is not None:
                    return chosen
            chosen = _defaults.get(None)
        return chosen if chosen is not None else _system_default()

    @staticmethod
    def setDefault(*arguments):
        if len(arguments) == 1:
            locale = arguments[0]
            if locale is None:
                raise _exc('java.lang.NullPointerException', "Can't set default locale to NULL")
            with _defaults_lock:
                _defaults[None] = locale
                _defaults['DISPLAY'] = locale
                _defaults['FORMAT'] = locale
            return
        category, locale = arguments
        if category is None:
            raise _exc('java.lang.NullPointerException', 'Category cannot be NULL')
        if locale is None:
            raise _exc('java.lang.NullPointerException', "Can't set default locale to NULL")
        with _defaults_lock:
            _defaults[category.name()] = locale

    @staticmethod
    def getAvailableLocales():
        identifiers = native_locale.available_identifiers()
        if identifiers is None:
            locales = [Locale._create(code, '', '', '') for code in sorted(_data.ISO3_LANGUAGES)]
        else:
            locales = [_from_icu(identifier) for identifier in sorted(identifiers)]
        return jvm.array_type(Locale)(locales)

    @staticmethod
    def getISOCountries(kind=None):
        if kind is None:
            return jvm.array_type('java.lang.String')(sorted(_data.COUNTRIES))
        name = kind.name()
        if name == 'PART1_ALPHA2':
            values = sorted(_data.COUNTRIES)
        elif name == 'PART1_ALPHA3':
            values = sorted(alpha3 for alpha3, _numeric in _data.COUNTRIES.values())
        else:
            values = list(_data.WITHDRAWN_COUNTRIES)
        return jcollections.UnmodifiableSet(jcollections.LinkedHashSet(values))

    @staticmethod
    def getISOLanguages():
        return jvm.array_type('java.lang.String')(sorted(_data.ISO3_LANGUAGES))

    @staticmethod
    def forLanguageTag(tag):
        if tag is None:
            raise _exc('java.lang.NullPointerException')
        state = _State()
        state.set_tag(_parse_tag(str(tag), _ParseStatus()))
        return state.build()

    def getLanguage(self):
        return self._language

    def getScript(self):
        return self._script

    def getCountry(self):
        return self._region

    def getVariant(self):
        return self._variant

    def hasExtensions(self):
        return bool(self._extensions)

    def stripExtensions(self):
        if not self._extensions:
            return self
        return Locale._create(self._language, self._script, self._region, self._variant)

    def getExtension(self, key):
        key = str(key)
        if not (_is_singleton(key) or _is_private_use_prefix(key)):
            raise _exc('java.lang.IllegalArgumentException', 'Ill-formed extension key: ' + key)
        return self._extensions.values.get(_lower(key))

    def getExtensionKeys(self):
        return jcollections.UnmodifiableSet(jcollections.LinkedHashSet(self._extensions.values.keys()))

    def getUnicodeLocaleAttributes(self):
        return jcollections.UnmodifiableSet(jcollections.LinkedHashSet(self._extensions.attributes))

    def getUnicodeLocaleType(self, key):
        key = str(key)
        if not _is_unicode_key(key):
            raise _exc('java.lang.IllegalArgumentException', 'Ill-formed Unicode locale key: ' + key)
        return self._extensions.keywords.get(_lower(key))

    def getUnicodeLocaleKeys(self):
        return jcollections.UnmodifiableSet(jcollections.LinkedHashSet(self._extensions.keywords.keys()))

    def toString(self):
        language = bool(self._language)
        script = bool(self._script)
        region = bool(self._region)
        variant = bool(self._variant)
        extensions = self._extensions.identifier
        result = self._language
        if region or (language and (variant or script or extensions)):
            result += '_' + self._region
        if variant and (language or region):
            result += '_' + self._variant
        if script and (language or region):
            result += '_#' + self._script
        if extensions and (language or region):
            result += '_'
            if not script:
                result += '#'
            result += extensions
        return result

    def toLanguageTag(self):
        language = self._language
        region = self._region
        variant = self._variant
        has_subtag = False
        tag_language = ''
        if _is_language(language):
            tag_language = _new_language(language)
        tag_script = ''
        if _is_script(self._script):
            tag_script = _title(self._script)
            has_subtag = True
        tag_region = ''
        if _is_region(region):
            tag_region = _upper(region)
            has_subtag = True
        if tag_language == 'no' and tag_region == 'NO' and variant == 'NY':
            tag_language = 'nn'
            variant = ''
        variants = []
        private_variant = None
        if variant:
            parts = variant.split('_')
            index = 0
            while index < len(parts) and _is_variant(parts[index]):
                variants.append(parts[index])
                index += 1
            if variants:
                has_subtag = True
            extra = []
            while index < len(parts) and _is_private_use_subtag(parts[index]):
                extra.append(parts[index])
                index += 1
            if extra:
                private_variant = '-'.join(extra)
        extensions = []
        privateuse = None
        for key, value in self._extensions.values.items():
            if key == 'x':
                privateuse = value
            else:
                extensions.append(key + '-' + value)
        if extensions:
            has_subtag = True
        if private_variant is not None:
            if privateuse is None:
                privateuse = _PRIVATE_USE_VARIANT + '-' + private_variant
            else:
                privateuse = privateuse + '-' + _PRIVATE_USE_VARIANT + '-' + private_variant
        if not tag_language and (has_subtag or privateuse is None):
            tag_language = _UNDETERMINED
        result = [_lower(tag_language)] if tag_language else []
        if tag_script:
            result.append(tag_script)
        if tag_region:
            result.append(tag_region)
        result.extend(variants)
        result.extend(_lower(extension) for extension in extensions)
        if privateuse is not None:
            result.append('x-' + privateuse)
        return '-'.join(result)

    def getISO3Language(self):
        language = self._language
        if len(language) == 3:
            return language
        if not language:
            return ''
        found = _data.ISO3_LANGUAGES.get(_new_language(language))
        if found is None:
            raise MissingResourceException("Couldn't find 3-letter language code for " + language,
                                           'FormatData_' + self.toString(), 'ShortLanguage')
        return found

    def getISO3Country(self):
        region = self._region
        if len(region) == 3:
            return region
        if not region:
            return ''
        found = _data.COUNTRIES.get(region)
        if found is None:
            raise MissingResourceException("Couldn't find 3-letter country code for " + region,
                                           'FormatData_' + self.toString(), 'ShortCountry')
        return found[0]

    def _display_default(self, arguments):
        if arguments:
            if arguments[0] is None:
                raise _exc('java.lang.NullPointerException', 'locale == null')
            return arguments[0]
        return Locale.getDefault(Locale.Category.DISPLAY)

    def getDisplayLanguage(self, *arguments):
        in_locale = self._display_default(arguments)
        code = self._language
        if not code:
            return ''
        if not _is_language(code):
            return code
        return _display('language', _new_language(code), in_locale)

    def getDisplayScript(self, *arguments):
        in_locale = self._display_default(arguments)
        if not self._script:
            return ''
        return _display('script', self._script, in_locale)

    def getDisplayCountry(self, *arguments):
        in_locale = self._display_default(arguments)
        code = self._region
        if not code:
            return ''
        if not _is_region(code):
            return code
        return _display('region', code, in_locale)

    def getDisplayVariant(self, *arguments):
        in_locale = self._display_default(arguments)
        code = self._variant
        if not code:
            return ''
        if _check_variants(code.replace('-', '_'), '_') != -1:
            return code
        result = _display('variant', _upper(code), in_locale)
        return result if result else code

    def getDisplayName(self, *arguments):
        in_locale = self._display_default(arguments)
        count = 0
        parts = []
        if self._language:
            name = self.getDisplayLanguage(in_locale)
            parts.append(name if name else self._language)
            count += 1
        if self._script:
            if count == 1:
                parts.append(' (')
            name = self.getDisplayScript(in_locale)
            parts.append(name if name else self._script)
            count += 1
        if self._region:
            if count == 1:
                parts.append(' (')
            elif count == 2:
                parts.append(',')
            name = self.getDisplayCountry(in_locale)
            parts.append(name if name else self._region)
            count += 1
        if self._variant:
            if count == 1:
                parts.append(' (')
            elif count in (2, 3):
                parts.append(',')
            name = self.getDisplayVariant(in_locale)
            parts.append(name if name else self._variant)
            count += 1
        if count > 1:
            parts.append(')')
        return ''.join(parts)

    def clone(self):
        return Locale._create(self._language, self._script, self._region, self._variant, self._extensions)

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, Locale):
            return False
        return (self._language == other._language and self._script == other._script and self._region == other._region
                and self._variant == other._variant and self._extensions == other._extensions)

    def hashCode(self):
        value = self._hash
        if value is None:
            value = jcollections._string_hash(self._language)
            value = jcollections._int32(31 * value + jcollections._string_hash(self._script))
            value = jcollections._int32(31 * value + jcollections._string_hash(self._region))
            value = jcollections._int32(31 * value + jcollections._string_hash(self._variant))
            if self._extensions:
                value ^= jcollections._string_hash(self._extensions.identifier)
            self._hash = value
        return value

    @staticmethod
    def filter(ranges, locales, mode=None):
        if ranges.isEmpty() or locales.isEmpty():
            return jcollections.ArrayList()
        tags = [locale.toLanguageTag() for locale in jcollections._source_items(locales)]
        filtered = _filter_tags(list(jcollections._source_items(ranges)), tags, mode)
        return jcollections.ArrayList(Locale.forLanguageTag(tag) for tag in filtered)

    @staticmethod
    def filterTags(ranges, tags, mode=None):
        if ranges.isEmpty() or tags.isEmpty():
            return jcollections.ArrayList()
        return jcollections.ArrayList(_filter_tags(list(jcollections._source_items(ranges)), list(jcollections._source_items(tags)), mode))

    @staticmethod
    def lookup(ranges, locales):
        if ranges.isEmpty() or locales.isEmpty():
            return None
        tags = [locale.toLanguageTag() for locale in jcollections._source_items(locales)]
        found = _lookup_tag(list(jcollections._source_items(ranges)), tags)
        return None if found is None else Locale.forLanguageTag(found)

    @staticmethod
    def lookupTag(ranges, tags):
        if ranges.isEmpty() or tags.isEmpty():
            return None
        return _lookup_tag(list(jcollections._source_items(ranges)), list(jcollections._source_items(tags)))


def _from_icu(identifier):
    identifier = str(identifier).split('@', 1)[0]
    parts = identifier.split('_')
    language = parts[0]
    script = ''
    region = ''
    variant = ''
    index = 1
    if index < len(parts) and len(parts[index]) == 4 and _alpha(parts[index]):
        script = parts[index]
        index += 1
    if index < len(parts):
        region = parts[index]
        index += 1
    if index < len(parts):
        variant = '_'.join(parts[index:])
    return Locale._create(language, script, region, variant, _compatibility(language, script, region, variant))


_defaults_lock = threading.Lock()
_defaults = {}


def _system_default():
    from onegram.emulation import telegram_locale
    return Locale.forLanguageTag(telegram_locale.code())


@java_class('java.util.Locale$Builder')
class _Builder(JavaObject):
    def __init__(self):
        self._state = _State()

    def setLocale(self, locale):
        if locale is None:
            raise _exc('java.lang.NullPointerException')
        state = _State()
        state.set_locale(locale)
        self._state = state
        return self

    def setLanguageTag(self, tag):
        status = _ParseStatus()
        parsed = _parse_tag('' if tag is None else str(tag), status)
        if tag and status.message is not None:
            raise _ill_formed(status.message, status.index)
        if not tag:
            self._state.clear()
        else:
            self._state.set_tag(parsed)
        return self

    def setLanguage(self, language):
        self._state.set_language('' if language is None else str(language))
        return self

    def setScript(self, script):
        self._state.set_script('' if script is None else str(script))
        return self

    def setRegion(self, region):
        self._state.set_region('' if region is None else str(region))
        return self

    def setVariant(self, variant):
        self._state.set_variant('' if variant is None else str(variant))
        return self

    def setExtension(self, key, value):
        self._state.set_extension(str(key), '' if value is None else str(value))
        return self

    def setUnicodeLocaleKeyword(self, key, kind):
        if key is None:
            raise _exc('java.lang.NullPointerException')
        self._state.set_keyword(str(key), None if kind is None else str(kind))
        return self

    def addUnicodeLocaleAttribute(self, attribute):
        if attribute is None:
            raise _exc('java.lang.NullPointerException', 'Unicode locale attribute cannot be null')
        self._state.add_attribute(str(attribute))
        return self

    def removeUnicodeLocaleAttribute(self, attribute):
        if attribute is None:
            raise _exc('java.lang.NullPointerException', 'Unicode locale attribute cannot be null')
        self._state.remove_attribute(str(attribute))
        return self

    def clear(self):
        self._state.clear()
        return self

    def clearExtensions(self):
        self._state.clear_extensions()
        return self

    def build(self):
        return self._state.build()


Locale.Builder = _Builder


@java_class('java.util.Locale$Category')
class _Category(Enum):
    pass


define_enum(_Category, ('DISPLAY', 'FORMAT'))
Locale.Category = _Category


@java_class('java.util.Locale$IsoCountryCode')
class _IsoCountryCode(Enum):
    pass


define_enum(_IsoCountryCode, ('PART1_ALPHA2', 'PART1_ALPHA3', 'PART3'))
Locale.IsoCountryCode = _IsoCountryCode


@java_class('java.util.Locale$FilteringMode')
class _FilteringMode(Enum):
    pass


define_enum(_FilteringMode, ('AUTOSELECT_FILTERING', 'EXTENDED_FILTERING', 'IGNORE_EXTENDED_RANGES',
                             'MAP_EXTENDED_RANGES', 'REJECT_EXTENDED_RANGES'))
Locale.FilteringMode = _FilteringMode


def _range_subtag_ill_formed(subtag, first):
    if not subtag or len(subtag) > 8:
        return True
    if subtag == '*':
        return False
    if first:
        return any(not ('a' <= character <= 'z') for character in subtag)
    return any(not ('a' <= character <= 'z' or '0' <= character <= '9') for character in subtag)


@java_class('java.util.Locale$LanguageRange')
class _LanguageRange(JavaObject):
    MAX_WEIGHT = 1.0
    MIN_WEIGHT = 0.0

    def __init__(self, language_range, weight=1.0):
        if language_range is None:
            raise _exc('java.lang.NullPointerException')
        weight = float(weight)
        if weight < 0.0 or weight > 1.0:
            raise _exc('java.lang.IllegalArgumentException', 'weight=' + double_string(weight))
        language_range = _lower(str(language_range))
        subtags = language_range.split('-')
        ill_formed = _range_subtag_ill_formed(subtags[0], True) or language_range.endswith('-')
        if not ill_formed:
            ill_formed = any(_range_subtag_ill_formed(subtag, False) for subtag in subtags[1:])
        if ill_formed:
            raise _exc('java.lang.IllegalArgumentException', 'range=' + language_range)
        self._range = language_range
        self._weight = weight

    def getRange(self):
        return self._range

    def getWeight(self):
        return self._weight

    @staticmethod
    def parse(ranges, mapping=None):
        parsed = _parse_ranges(str(ranges))
        if mapping is None:
            return jcollections.ArrayList(parsed)
        return _LanguageRange.mapEquivalents(jcollections.ArrayList(parsed), mapping)

    @staticmethod
    def mapEquivalents(ranges, mapping):
        if ranges.isEmpty():
            return jcollections.ArrayList()
        if mapping is None or mapping.isEmpty():
            return jcollections.ArrayList(jcollections._source_items(ranges))
        keys = {}
        for key in jcollections._source_items(mapping.keySet()):
            keys[_lower(str(key))] = key
        result = []
        for item in jcollections._source_items(ranges):
            text = item.getRange()
            candidate = text
            replaced = False
            while candidate:
                if candidate in keys:
                    replaced = True
                    equivalents = mapping.get(keys[candidate])
                    if equivalents is not None:
                        length = len(candidate)
                        for equivalent in jcollections._source_items(equivalents):
                            result.append(_LanguageRange(_lower(str(equivalent)) + text[length:], item.getWeight()))
                    break
                index = candidate.rfind('-')
                if index == -1:
                    break
                candidate = candidate[:index]
            if not replaced:
                result.append(item)
        return jcollections.ArrayList(result)

    def toString(self):
        return self._range if self._weight == 1.0 else self._range + ';q=' + double_string(self._weight)

    def equals(self, other):
        return isinstance(other, _LanguageRange) and other._range == self._range and other._weight == self._weight

    def hashCode(self):
        value = 17
        value = jcollections._int32(37 * value + jcollections._string_hash(self._range))
        return jcollections._int32(37 * value + jcollections.jhash(self._weight))


Locale.LanguageRange = _LanguageRange
_SINGLE_EQUIVALENTS = {}
_MULTIPLE_EQUIVALENTS = {}
for _group in _EQUIVALENT_LANGUAGES:
    for _member in _group:
        _others = tuple(other for other in _group if other != _member)
        if len(_others) == 1:
            _SINGLE_EQUIVALENTS[_member] = _others[0]
        else:
            _MULTIPLE_EQUIVALENTS[_member] = _others


def _replace_first(text, part, replacement):
    position = text.find(part)
    return text if position == -1 else text[:position] + replacement + text[position + len(part):]


def _language_equivalents(language_range):
    candidate = language_range
    while candidate:
        single = _SINGLE_EQUIVALENTS.get(candidate)
        if single is not None:
            return [_replace_first(language_range, candidate, single)]
        multiple = _MULTIPLE_EQUIVALENTS.get(candidate)
        if multiple is not None:
            return [_replace_first(language_range, candidate, other) for other in multiple]
        index = candidate.rfind('-')
        if index == -1:
            break
        candidate = candidate[:index]
    return None


def _extension_key_index(text):
    index = None
    for position in range(1, len(text)):
        if text[position] == '-':
            if index is not None and position - index == 2:
                return index
            index = position
    return None


def _region_equivalent(language_range):
    extension_index = _extension_key_index(language_range)
    for subtag, replacement in _EQUIVALENT_REGIONS.items():
        index = language_range.find(subtag)
        if index != -1:
            if extension_index is not None and index > extension_index:
                continue
            end = index + len(subtag)
            if len(language_range) == end or language_range[end] == '-':
                return language_range.replace(subtag, replacement)
    return None


def _parse_ranges(text):
    text = _lower(text.replace(' ', ''))
    if text.startswith('accept-language:'):
        text = text[16:]
    result = []
    seen = []
    for part in text.split(','):
        index = part.find(';q=')
        if index == -1:
            language_range = part
            weight = 1.0
        else:
            language_range = part[:index]
            raw = part[index + 3:]
            try:
                weight = Double.parseDouble(raw)
            except Exception:
                raise _exc('java.lang.IllegalArgumentException', 'weight="%s" for language range "%s"' % (raw, language_range))
            if weight < 0.0 or weight > 1.0:
                raise _exc('java.lang.IllegalArgumentException', 'weight=%s for language range "%s". It must be between 0.0 and 1.0.'
                           % (double_string(weight), language_range))
        if language_range in seen:
            continue
        item = _LanguageRange(language_range, weight)
        index = len(result)
        for position, existing in enumerate(result):
            if existing.getWeight() < weight:
                index = position
                break
        result.insert(index, item)
        seen.append(language_range)
        equivalent = _region_equivalent(language_range)
        if equivalent is not None and equivalent not in seen:
            result.insert(index + 1, _LanguageRange(equivalent, weight))
            seen.append(equivalent)
        for other in _language_equivalents(language_range) or ():
            if other not in seen:
                result.insert(index + 1, _LanguageRange(other, weight))
                seen.append(other)
            equivalent = _region_equivalent(other)
            if equivalent is not None and equivalent not in seen:
                result.insert(index + 1, _LanguageRange(equivalent, weight))
                seen.append(equivalent)
    return result


def _filter_basic(ranges, tags):
    result = []
    for item in ranges:
        language_range = item.getRange()
        if language_range == '*':
            return list(tags)
        for tag in tags:
            tag = _lower(tag)
            if tag.startswith(language_range):
                length = len(language_range)
                if (len(tag) == length or tag[length] == '-') and tag not in result:
                    result.append(tag)
    return result


def _filter_extended(ranges, tags):
    result = []
    for item in ranges:
        language_range = item.getRange()
        if language_range == '*':
            return list(tags)
        range_subtags = language_range.split('-')
        for tag in tags:
            tag = _lower(tag)
            tag_subtags = tag.split('-')
            if range_subtags[0] != tag_subtags[0] and range_subtags[0] != '*':
                continue
            range_index = 1
            tag_index = 1
            while range_index < len(range_subtags) and tag_index < len(tag_subtags):
                if range_subtags[range_index] == '*':
                    range_index += 1
                elif range_subtags[range_index] == tag_subtags[tag_index]:
                    range_index += 1
                    tag_index += 1
                elif len(tag_subtags[tag_index]) == 1 and tag_subtags[tag_index] != '*':
                    break
                else:
                    tag_index += 1
            if len(range_subtags) == range_index and tag not in result:
                result.append(tag)
    return result


def _filter_tags(ranges, tags, mode):
    name = 'AUTOSELECT_FILTERING' if mode is None else mode.name()
    if name == 'EXTENDED_FILTERING':
        return _filter_extended(ranges, tags)
    selected = []
    for item in ranges:
        language_range = item.getRange()
        if language_range.startswith('*-') or '-*' in language_range:
            if name == 'AUTOSELECT_FILTERING':
                return _filter_extended(ranges, tags)
            if name == 'MAP_EXTENDED_RANGES':
                language_range = '*' if language_range[0] == '*' else language_range.replace('-*', '')
                selected.append(_LanguageRange(language_range, item.getWeight()))
            elif name == 'REJECT_EXTENDED_RANGES':
                raise _exc('java.lang.IllegalArgumentException',
                           'An extended range "%s" found in REJECT_EXTENDED_RANGES mode.' % language_range)
        else:
            selected.append(item)
    return _filter_basic(selected, tags)


def _lookup_tag(ranges, tags):
    for item in ranges:
        language_range = item.getRange()
        if language_range == '*':
            continue
        pattern = language_range.replace('*', '[A-Za-z0-9]*')
        while pattern:
            expression = re.compile(pattern)
            for tag in tags:
                tag = _lower(tag)
                if expression.fullmatch(tag):
                    return tag
            index = pattern.rfind('-')
            if index >= 0:
                pattern = pattern[:index]
                if pattern.rfind('-') == len(pattern) - 2:
                    pattern = pattern[:-2]
            else:
                pattern = ''
    return None


Locale.ROOT = Locale._create('', '', '', '')
Locale.ENGLISH = Locale._create('en', '', '', '')
Locale.FRENCH = Locale._create('fr', '', '', '')
Locale.GERMAN = Locale._create('de', '', '', '')
Locale.ITALIAN = Locale._create('it', '', '', '')
Locale.JAPANESE = Locale._create('ja', '', '', '')
Locale.KOREAN = Locale._create('ko', '', '', '')
Locale.CHINESE = Locale._create('zh', '', '', '')
Locale.SIMPLIFIED_CHINESE = Locale._create('zh', '', 'CN', '')
Locale.TRADITIONAL_CHINESE = Locale._create('zh', '', 'TW', '')
Locale.FRANCE = Locale._create('fr', '', 'FR', '')
Locale.GERMANY = Locale._create('de', '', 'DE', '')
Locale.ITALY = Locale._create('it', '', 'IT', '')
Locale.JAPAN = Locale._create('ja', '', 'JP', '')
Locale.KOREA = Locale._create('ko', '', 'KR', '')
Locale.CHINA = Locale.SIMPLIFIED_CHINESE
Locale.PRC = Locale.SIMPLIFIED_CHINESE
Locale.TAIWAN = Locale.TRADITIONAL_CHINESE
Locale.UK = Locale._create('en', '', 'GB', '')
Locale.US = Locale._create('en', '', 'US', '')
Locale.CANADA = Locale._create('en', '', 'CA', '')
Locale.CANADA_FRENCH = Locale._create('fr', '', 'CA', '')

_currencies_lock = threading.Lock()
_currencies = {}


def _currency(code):
    with _currencies_lock:
        found = _currencies.get(code)
        if found is None:
            if code not in _data.CURRENCIES:
                return None
            found = Currency.__new__(Currency)
            found._code = code
            _currencies[code] = found
        return found


@java_class('java.util.Currency')
class Currency(Serializable):
    def __init__(self, *arguments):
        raise _exc('java.lang.IllegalAccessError', 'java.util.Currency')

    @staticmethod
    def getInstance(value):
        if value is None:
            raise _exc('java.lang.NullPointerException')
        if isinstance(value, Locale):
            region = value.getCountry()
            if not region:
                raise _exc('java.lang.IllegalArgumentException', 'Unsupported ISO 3166 country: ' + value.toString())
            chosen = value.getUnicodeLocaleType('cu')
            if chosen and _upper(chosen) in _data.CURRENCIES:
                return _currency(_upper(chosen))
            code = _data.TERRITORY_CURRENCY.get(region)
            if code is None:
                if region not in _data.COUNTRIES:
                    raise _exc('java.lang.IllegalArgumentException', 'Unsupported ISO 3166 country: ' + value.toString())
                return None
            return _currency(code)
        code = str(value)
        found = _currency(code)
        if found is None:
            raise _exc('java.lang.IllegalArgumentException', 'Unsupported ISO 4217 currency code: ' + code)
        return found

    @staticmethod
    def getAvailableCurrencies():
        return jcollections.HashSet(_currency(code) for code in _data.CURRENCIES)

    def getCurrencyCode(self):
        return self._code

    def getSymbol(self, *arguments):
        locale = arguments[0] if arguments else Locale.getDefault(Locale.Category.DISPLAY)
        if locale is None:
            raise _exc('java.lang.NullPointerException', 'locale == null')
        language = _new_language(locale.getLanguage())
        if language == 'en' or not native_locale.available():
            return _data.CURRENCIES[self._code][3]
        symbol = native_locale.display_name('NSLocaleCurrencySymbol', self._code, icu_identifier(locale))
        return symbol if symbol else self._code

    def getDisplayName(self, *arguments):
        locale = arguments[0] if arguments else Locale.getDefault(Locale.Category.DISPLAY)
        if locale is None:
            raise _exc('java.lang.NullPointerException', 'locale == null')
        language = _new_language(locale.getLanguage())
        if language == 'en' or not native_locale.available():
            return _data.CURRENCIES[self._code][2]
        name = native_locale.display_name('NSLocaleCurrencyCode', self._code, icu_identifier(locale))
        return name if name else self._code

    def getDefaultFractionDigits(self):
        if self._code == 'XXX':
            return -1
        return _data.CURRENCIES[self._code][1]

    def getNumericCode(self):
        return _data.CURRENCIES[self._code][0]

    def getNumericCodeAsString(self):
        return '%03d' % _data.CURRENCIES[self._code][0]

    def toString(self):
        return self._code

    def equals(self, other):
        return self is other

    def hashCode(self):
        return jcollections._int32(id(self) >> 4)
