from onegram.emulation.android_text import Spanned
from onegram.emulation.android_text_style import StrikethroughSpan, StyleSpan, TypefaceSpan, UnderlineSpan, URLSpan

_BOLD = 1
_ITALIC = 2
_FLAGS = Spanned.SPAN_EXCLUSIVE_EXCLUSIVE


def _web_address(value):
    return value if '://' in value else 'http://' + value


def _quote():
    from onegram.emulation.telegram_compat_text import QuoteSpan
    return QuoteSpan()


def _mention(entity):
    from onegram.emulation.telegram_compat_text import URLSpanUserMention
    user = entity.user_id
    return URLSpanUserMention(str(getattr(user, 'user_id', user)), 3)


_FACTORIES = {
    'TL_messageEntityBold': lambda entity, value: StyleSpan(_BOLD),
    'TL_messageEntityItalic': lambda entity, value: StyleSpan(_ITALIC),
    'TL_messageEntityCode': lambda entity, value: TypefaceSpan('monospace'),
    'TL_messageEntityPre': lambda entity, value: TypefaceSpan('monospace'),
    'TL_messageEntityUnderline': lambda entity, value: UnderlineSpan(),
    'TL_messageEntityStrike': lambda entity, value: StrikethroughSpan(),
    'TL_messageEntityBlockquote': lambda entity, value: _quote(),
    'TL_messageEntityTextUrl': lambda entity, value: URLSpan(entity.url),
    'TL_messageEntityUrl': lambda entity, value: URLSpan(_web_address(value)),
    'TL_messageEntityEmail': lambda entity, value: URLSpan('mailto:' + value),
    'TL_messageEntityPhone': lambda entity, value: URLSpan('tel:' + value),
    'TL_messageEntityMention': lambda entity, value: URLSpan('https://t.me/' + value.lstrip('@')),
    'TL_messageEntityMentionName': lambda entity, value: _mention(entity),
    'TL_inputMessageEntityMentionName': lambda entity, value: _mention(entity),
}


def _range(text, entity):
    start = int(entity.offset)
    end = min(text.length(), start + int(entity.length))
    return (start, end) if 0 <= start < end else None


def apply(text, entities):
    linked = False
    for entity in entities or ():
        factory = _FACTORIES.get(type(entity).__name__)
        bounds = _range(text, entity)
        if factory is None or bounds is None:
            continue
        span = factory(entity, text.subSequence(*bounds).toString())
        text.setSpan(span, bounds[0], bounds[1], _FLAGS)
        linked = linked or isinstance(span, URLSpan)
    return linked


def animated_emoji(text, entities, metrics):
    from onegram.emulation.android_text import SpannableStringBuilder
    from onegram.emulation.telegram_compat_stickers import AnimatedEmojiSpan
    result = SpannableStringBuilder(text if text is not None else '')
    for entity in entities or ():
        if type(entity).__name__ != 'TL_messageEntityCustomEmoji':
            continue
        bounds = _range(result, entity)
        if bounds is not None:
            document = getattr(entity, 'document', None)
            result.setSpan(AnimatedEmojiSpan(document if document is not None else entity.document_id, metrics), bounds[0], bounds[1], _FLAGS)
    return result
