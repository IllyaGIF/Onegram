import html
from html.parser import HTMLParser

from onegram.emulation.android_graphics_text_typeface import Typeface
from onegram.emulation.android_text import SpannableStringBuilder, Spanned
from onegram.emulation.android_text_style import (BulletSpan, ForegroundColorSpan, QuoteSpan, RelativeSizeSpan, StrikethroughSpan, StyleSpan,
                                                  SubscriptSpan, SuperscriptSpan, TypefaceSpan, UnderlineSpan, URLSpan)
from onegram.jvm import JavaObject, java_class

_HEADING_SCALES = (1.5, 1.4, 1.3, 1.2, 1.1, 1.0)
_BLOCKS = frozenset(('p', 'div', 'ul', 'ol', 'blockquote', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6'))
_SPANS = {
    'b': lambda values: StyleSpan(Typeface.BOLD), 'strong': lambda values: StyleSpan(Typeface.BOLD),
    'i': lambda values: StyleSpan(Typeface.ITALIC), 'em': lambda values: StyleSpan(Typeface.ITALIC),
    'cite': lambda values: StyleSpan(Typeface.ITALIC), 'dfn': lambda values: StyleSpan(Typeface.ITALIC),
    'u': lambda values: UnderlineSpan(), 'ins': lambda values: UnderlineSpan(),
    's': lambda values: StrikethroughSpan(), 'strike': lambda values: StrikethroughSpan(), 'del': lambda values: StrikethroughSpan(),
    'big': lambda values: RelativeSizeSpan(1.25), 'small': lambda values: RelativeSizeSpan(0.8),
    'tt': lambda values: TypefaceSpan('monospace'), 'code': lambda values: TypefaceSpan('monospace'),
    'sup': lambda values: SuperscriptSpan(), 'sub': lambda values: SubscriptSpan(),
    'a': lambda values: URLSpan(values.get('href') or ''),
    'blockquote': lambda values: QuoteSpan(), 'li': lambda values: BulletSpan(),
}


def _color(value):
    from onegram.emulation.android_graphics_color import Color
    try:
        return Color.parseColor(value)
    except Exception:
        return None


class _Converter(HTMLParser):
    def __init__(self):
        HTMLParser.__init__(self, convert_charrefs=True)
        self.builder = SpannableStringBuilder()
        self._open = []

    def _newlines(self, count):
        text = self.builder.toString()
        if not text:
            return
        present = len(text) - len(text.rstrip('\n'))
        if present < count:
            self.builder.append('\n' * (count - present))

    def handle_starttag(self, tag, attributes):
        if tag == 'br':
            self.builder.append('\n')
            return
        if tag in _BLOCKS:
            self._newlines(1 if tag in ('div', 'ul', 'ol') else 2)
        elif tag == 'li':
            self._newlines(1)
        self._open.append((tag, dict(attributes), self.builder.length()))

    def handle_startendtag(self, tag, attributes):
        if tag == 'br':
            self.builder.append('\n')

    def _styles(self, tag, attributes):
        if tag in _SPANS:
            return (_SPANS[tag](attributes),)
        if tag == 'font' and attributes.get('color'):
            color = _color(attributes['color'])
            return (ForegroundColorSpan(color),) if color is not None else ()
        if len(tag) == 2 and tag[0] == 'h' and tag[1] in '123456':
            return RelativeSizeSpan(_HEADING_SCALES[int(tag[1]) - 1]), StyleSpan(Typeface.BOLD)
        return ()

    def handle_endtag(self, tag):
        index = next((position for position in range(len(self._open) - 1, -1, -1) if self._open[position][0] == tag), None)
        if index is None:
            return
        _, attributes, start = self._open.pop(index)
        end = self.builder.length()
        if end > start:
            for span in self._styles(tag, attributes):
                self.builder.setSpan(span, start, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        if tag in _BLOCKS:
            self._newlines(1 if tag in ('div', 'ul', 'ol') else 2)

    def handle_data(self, data):
        text = self.builder.toString()
        words = ' '.join(data.split())
        if not words:
            if data and text and not text[-1].isspace():
                self.builder.append(' ')
            return
        prefix = ' ' if data[0].isspace() and text and not text[-1].isspace() else ''
        self.builder.append(prefix + words + (' ' if data[-1].isspace() else ''))


@java_class('android.text.Html')
class Html(JavaObject):
    FROM_HTML_MODE_LEGACY = 0
    FROM_HTML_MODE_COMPACT = 63
    TO_HTML_PARAGRAPH_LINES_CONSECUTIVE = 0
    TO_HTML_PARAGRAPH_LINES_INDIVIDUAL = 1

    @staticmethod
    def fromHtml(source, *arguments):
        converter = _Converter()
        converter.feed(str(source))
        converter.close()
        for tag, _, _ in list(reversed(converter._open)):
            converter.handle_endtag(tag)
        return converter.builder

    @staticmethod
    def escapeHtml(text):
        return html.escape(str(text), False)
