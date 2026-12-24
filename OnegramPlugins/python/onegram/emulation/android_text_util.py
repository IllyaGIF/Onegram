from onegram import jcollections, jvm
from onegram.emulation.android_text import SpannableString, Spannable, Spanned, char_at, length, to_string
from onegram.emulation.android_text_style import URLSpan
from onegram.emulation.java_lang_core import Character
from onegram.jvm import JavaObject, java_class, java_interface

_LOG_TAG = 'Linkify'
_PHONE_NUMBER_MINIMUM_DIGITS = 5
_UNSUPPORTED_CHARACTERS = (('\u202c', 'u202C'), ('\u202d', 'u202D'), ('\u202e', 'u202E'))


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _patterns():
    return jvm.require_class('android.util.Patterns')._python_class


@java_interface('android.text.util.Linkify$MatchFilter')
class MatchFilter(JavaObject):
    def acceptMatch(self, text, start, end):
        raise _exc('java.lang.AbstractMethodError', 'acceptMatch')


@java_interface('android.text.util.Linkify$TransformFilter')
class TransformFilter(JavaObject):
    def transformUrl(self, match, url):
        raise _exc('java.lang.AbstractMethodError', 'transformUrl')


@java_class('android.text.util.Linkify$1')
class _UrlMatchFilter(MatchFilter):
    def acceptMatch(self, text, start, end):
        if start == 0:
            return True
        return char_at(text, start - 1) != '@'


@java_class('android.text.util.Linkify$2')
class _PhoneNumberMatchFilter(MatchFilter):
    def acceptMatch(self, text, start, end):
        digit_count = 0
        for index in range(start, end):
            if Character.isDigit(char_at(text, index)):
                digit_count += 1
                if digit_count >= _PHONE_NUMBER_MINIMUM_DIGITS:
                    return True
        return False


@java_class('android.text.util.Linkify$3')
class _PhoneNumberTransformFilter(TransformFilter):
    def transformUrl(self, match, url):
        return _patterns().digitsAndPlusOnly(match)


class _LinkSpec(object):
    __slots__ = ('url', 'start', 'end')

    def __init__(self, url, start, end):
        self.url = url
        self.start = start
        self.end = end


def _accept(match_filter, text, start, end):
    return bool(jcollections._call(match_filter, text, start, end, method='acceptMatch'))


def _transform(transform_filter, match, url):
    return jcollections._call(transform_filter, match, url, method='transformUrl')


def _region_matches(text, prefix, ignore_case):
    from onegram.emulation.java_lang_core import String
    return String.regionMatches(text, ignore_case, 0, prefix, 0, String.length(prefix))


def _make_url(url, prefixes, matcher, transform_filter):
    from onegram.emulation.java_lang_core import String
    if transform_filter is not None:
        url = _transform(transform_filter, matcher, url)
    has_prefix = False
    for prefix in prefixes:
        if _region_matches(url, prefix, True):
            has_prefix = True
            if not _region_matches(url, prefix, False):
                url = prefix + String.substring(url, String.length(prefix))
            break
    if not has_prefix and len(prefixes) > 0:
        url = prefixes[0] + url
    return url


def _gather_links(links, text, pattern, schemes, match_filter, transform_filter):
    matcher = pattern.matcher(text)
    while matcher.find():
        start = matcher.start()
        end = matcher.end()
        if match_filter is None or _accept(match_filter, text, start, end):
            links.append(_LinkSpec(_make_url(matcher.group(0), schemes, matcher, transform_filter), start, end))


def _gather_tel_links(links, text):
    _gather_links(links, text, _patterns().PHONE, ('tel:',), Linkify.sPhoneNumberMatchFilter, Linkify.sPhoneNumberTransformFilter)


def _gather_map_links(links, text):
    from onegram.emulation.java_lang_core import String
    from onegram.emulation.java_net_uri import URLEncoder
    web_view = jvm.find_class('android.webkit.WebView')
    if web_view is None:
        return
    string = to_string(text)
    base = 0
    while True:
        address = web_view._python_class.findAddress(string)
        if address is None:
            break
        start = String.indexOf(string, address)
        if start < 0:
            break
        end = start + String.length(address)
        spec = _LinkSpec(None, base + start, base + end)
        string = String.substring(string, end)
        base += end
        spec.url = 'geo:0,0?q=' + URLEncoder.encode(address, 'UTF-8')
        links.append(spec)


def _link_order(spec):
    return (spec.start, -spec.end)


def _prune_overlaps(links):
    links.sort(key=_link_order)
    size = len(links)
    index = 0
    while index < size - 1:
        first = links[index]
        second = links[index + 1]
        remove = -1
        if first.start <= second.start and first.end > second.start:
            if second.end <= first.end:
                remove = index + 1
            elif first.end - first.start > second.end - second.start:
                remove = index + 1
            elif first.end - first.start < second.end - second.start:
                remove = index
            if remove != -1:
                del links[remove]
                size -= 1
                continue
        index += 1


def _apply_link(url, start, end, text, url_span_factory):
    span = URLSpan(url) if url_span_factory is None else jcollections._call(url_span_factory, url, method='apply')
    text.setSpan(span, start, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)


def _is_text_view(value):
    text_view = jvm.find_class('android.widget.TextView')
    return text_view is not None and text_view.isInstance(value)


def _is_pattern(value):
    return jvm.require_class('java.util.regex.Pattern').isInstance(value)


@java_class('android.text.util.Linkify')
class Linkify(JavaObject):
    WEB_URLS = 0x01
    EMAIL_ADDRESSES = 0x02
    PHONE_NUMBERS = 0x04
    MAP_ADDRESSES = 0x08
    ALL = WEB_URLS | EMAIL_ADDRESSES | PHONE_NUMBERS | MAP_ADDRESSES
    MatchFilter = MatchFilter
    TransformFilter = TransformFilter
    sUrlMatchFilter = _UrlMatchFilter()
    sPhoneNumberMatchFilter = _PhoneNumberMatchFilter()
    sPhoneNumberTransformFilter = _PhoneNumberTransformFilter()

    @staticmethod
    def containsUnsupportedCharacters(text):
        from onegram.emulation.android_util import Log
        for character, name in _UNSUPPORTED_CHARACTERS:
            if character in text:
                Log.e(_LOG_TAG, 'Unsupported character for applying links: ' + name)
                return True
        return False

    @staticmethod
    def addLinks(target, *arguments):
        if _is_pattern(arguments[0]):
            pattern = arguments[0]
            rest = list(arguments[1:])
            scheme = rest[0] if rest else None
            if len(rest) <= 1:
                schemes, match_filter, transform_filter, factory = None, None, None, None
            elif len(rest) == 3:
                schemes, match_filter, transform_filter, factory = None, rest[1], rest[2], None
            elif len(rest) == 4:
                schemes, match_filter, transform_filter, factory = rest[1], rest[2], rest[3], None
            else:
                schemes, match_filter, transform_filter, factory = rest[1], rest[2], rest[3], rest[4]
            if _is_text_view(target):
                spannable = SpannableString.valueOf(target.getText())
                if Linkify._add_pattern_links(spannable, pattern, scheme, schemes, match_filter, transform_filter, None):
                    target.setText(spannable)
                    Linkify._add_link_movement_method(target)
                return None
            return Linkify._add_pattern_links(target, pattern, scheme, schemes, match_filter, transform_filter, factory)
        mask = int(arguments[0])
        if _is_text_view(target):
            if mask == 0:
                return False
            context = target.getContext()
            text = target.getText()
            if isinstance(text, Spannable):
                if Linkify._add_mask_links(text, mask, context, None):
                    Linkify._add_link_movement_method(target)
                    return True
                return False
            spannable = SpannableString.valueOf(text)
            if Linkify._add_mask_links(spannable, mask, context, None):
                Linkify._add_link_movement_method(target)
                target.setText(spannable)
                return True
            return False
        return Linkify._add_mask_links(target, mask, None, arguments[1] if len(arguments) > 1 else None)

    @staticmethod
    def _add_mask_links(text, mask, context, url_span_factory):
        if text is not None and Linkify.containsUnsupportedCharacters(to_string(text)):
            Linkify._write_security_event()
            return False
        if mask == 0:
            return False
        old = text.getSpans(0, length(text), URLSpan.__javaclass__)
        for index in range(len(old) - 1, -1, -1):
            text.removeSpan(old[index])
        links = []
        if mask & Linkify.WEB_URLS:
            _gather_links(links, text, _patterns().AUTOLINK_WEB_URL, ('http://', 'https://', 'rtsp://', 'ftp://'), Linkify.sUrlMatchFilter, None)
        if mask & Linkify.EMAIL_ADDRESSES:
            _gather_links(links, text, _patterns().AUTOLINK_EMAIL_ADDRESS, ('mailto:',), None, None)
        if mask & Linkify.PHONE_NUMBERS:
            _gather_tel_links(links, text)
        if mask & Linkify.MAP_ADDRESSES:
            _gather_map_links(links, text)
        _prune_overlaps(links)
        if not links:
            return False
        for link in links:
            _apply_link(link.url, link.start, link.end, text, url_span_factory)
        return True

    @staticmethod
    def _write_security_event():
        found = jvm.find_class('android.util.EventLog')
        if found is not None:
            found._python_class.writeEvent(0x534e4554, '116321860', -1, '')

    @staticmethod
    def _add_link_movement_method(view):
        from onegram.emulation.android_text_method import LinkMovementMethod
        method = view.getMovementMethod()
        if method is None or not isinstance(method, LinkMovementMethod):
            if view.getLinksClickable():
                view.setMovementMethod(LinkMovementMethod.getInstance())

    @staticmethod
    def _add_pattern_links(spannable, pattern, default_scheme, schemes, match_filter, transform_filter, url_span_factory):
        from onegram.emulation.java_lang_core import String
        from onegram.emulation.java_locale import Locale
        if spannable is not None and Linkify.containsUnsupportedCharacters(to_string(spannable)):
            Linkify._write_security_event()
            return False
        if default_scheme is None:
            default_scheme = ''
        if schemes is None or len(schemes) < 1:
            schemes = ()
        schemes_copy = [String.toLowerCase(default_scheme, Locale.ROOT)]
        for scheme in schemes:
            schemes_copy.append('' if scheme is None else String.toLowerCase(scheme, Locale.ROOT))
        has_matches = False
        matcher = pattern.matcher(spannable)
        while matcher.find():
            start = matcher.start()
            end = matcher.end()
            allowed = True
            if match_filter is not None:
                allowed = _accept(match_filter, spannable, start, end)
            if allowed:
                url = _make_url(matcher.group(0), schemes_copy, matcher, transform_filter)
                _apply_link(url, start, end, spannable, url_span_factory)
                has_matches = True
        return has_matches
