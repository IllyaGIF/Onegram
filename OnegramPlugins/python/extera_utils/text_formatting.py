import enum
import html.parser
import re
from typing import Any, Dict, List, Optional


class TLEntityType(enum.Enum):
    CODE = 'code'
    PRE = 'pre'
    STRIKETHROUGH = 'strikethrough'
    TEXT_LINK = 'text_link'
    BOLD = 'bold'
    ITALIC = 'italic'
    UNDERLINE = 'underline'
    SPOILER = 'spoiler'
    CUSTOM_EMOJI = 'custom_emoji'
    BLOCKQUOTE = 'blockquote'


_TL_CLASSES = {
    TLEntityType.CODE: 'TL_messageEntityCode',
    TLEntityType.PRE: 'TL_messageEntityPre',
    TLEntityType.STRIKETHROUGH: 'TL_messageEntityStrike',
    TLEntityType.TEXT_LINK: 'TL_messageEntityTextUrl',
    TLEntityType.BOLD: 'TL_messageEntityBold',
    TLEntityType.ITALIC: 'TL_messageEntityItalic',
    TLEntityType.UNDERLINE: 'TL_messageEntityUnderline',
    TLEntityType.SPOILER: 'TL_messageEntitySpoiler',
    TLEntityType.CUSTOM_EMOJI: 'TL_messageEntityCustomEmoji',
    TLEntityType.BLOCKQUOTE: 'TL_messageEntityBlockquote',
}


def utf16_length(text):
    return len(text.encode('utf-16-le', 'surrogatepass')) // 2


class RawEntity(object):
    def __init__(self, type, offset, length, url=None, language=None, document_id=None, collapsed=False):
        self.type = type
        self.offset = offset
        self.length = length
        self.url = url
        self.language = language
        self.document_id = document_id
        self.collapsed = collapsed

    def to_tlrpc_object(self):
        from onegram import tl
        entity = tl.containers()['TLRPC'][_TL_CLASSES[self.type]]()
        entity.offset = self.offset
        entity.length = self.length
        if self.type == TLEntityType.TEXT_LINK:
            entity.url = self.url or ''
        elif self.type == TLEntityType.PRE:
            entity.language = self.language or ''
        elif self.type == TLEntityType.CUSTOM_EMOJI:
            entity.document_id = int(self.document_id or 0)
        elif self.type == TLEntityType.BLOCKQUOTE:
            entity.collapsed = bool(self.collapsed)
            if entity.collapsed:
                entity.flags |= 1
        return entity

    def __repr__(self):
        return 'RawEntity(%s, %d, %d)' % (self.type.name, self.offset, self.length)


class _Builder(object):
    def __init__(self):
        self.parts = []
        self.position = 0
        self.entities = []

    def append(self, text):
        if text:
            self.parts.append(text)
            self.position += utf16_length(text)

    def add(self, entity_type, start, **attributes):
        length = self.position - start
        if length > 0:
            self.entities.append(RawEntity(entity_type, start, length, **attributes))

    def text(self):
        return ''.join(self.parts)


class _HtmlParser(html.parser.HTMLParser):
    SIMPLE = {
        'b': TLEntityType.BOLD, 'strong': TLEntityType.BOLD,
        'i': TLEntityType.ITALIC, 'em': TLEntityType.ITALIC,
        'u': TLEntityType.UNDERLINE, 'ins': TLEntityType.UNDERLINE,
        's': TLEntityType.STRIKETHROUGH, 'del': TLEntityType.STRIKETHROUGH, 'strike': TLEntityType.STRIKETHROUGH,
        'spoiler': TLEntityType.SPOILER, 'tg-spoiler': TLEntityType.SPOILER,
    }

    def __init__(self):
        html.parser.HTMLParser.__init__(self, convert_charrefs=True)
        self.builder = _Builder()
        self.stack = []

    def handle_starttag(self, tag, attributes):
        attributes = dict(attributes)
        tag = tag.lower()
        start = self.builder.position
        if tag == 'br':
            self.builder.append('\n')
            return
        if tag in self.SIMPLE:
            self.stack.append((tag, self.SIMPLE[tag], start, {}))
        elif tag == 'span' and 'tg-spoiler' in (attributes.get('class') or '').split():
            self.stack.append((tag, TLEntityType.SPOILER, start, {}))
        elif tag == 'a':
            href = attributes.get('href') or ''
            self.stack.append((tag, TLEntityType.TEXT_LINK, start, {'url': href}))
        elif tag == 'code':
            parent = self.stack[-1] if self.stack else None
            language = None
            for name in (attributes.get('class') or '').split():
                if name.startswith('language-'):
                    language = name[len('language-'):]
            if parent is not None and parent[0] == 'pre':
                if language and not parent[3].get('language'):
                    parent[3]['language'] = language
                self.stack.append((tag, None, start, {}))
            else:
                self.stack.append((tag, TLEntityType.CODE, start, {}))
        elif tag == 'pre':
            self.stack.append((tag, TLEntityType.PRE, start, {'language': attributes.get('language') or attributes.get('lang') or ''}))
        elif tag == 'blockquote':
            collapsed = 'expandable' in attributes or 'collapsed' in attributes
            self.stack.append((tag, TLEntityType.BLOCKQUOTE, start, {'collapsed': collapsed}))
        elif tag in ('emoji', 'tg-emoji'):
            identifier = attributes.get('id') or attributes.get('emoji-id') or attributes.get('document_id') or '0'
            self.stack.append((tag, TLEntityType.CUSTOM_EMOJI, start, {'document_id': int(identifier) if identifier.lstrip('-').isdigit() else 0}))
        else:
            self.stack.append((tag, None, start, {}))

    def handle_endtag(self, tag):
        tag = tag.lower()
        for index in range(len(self.stack) - 1, -1, -1):
            if self.stack[index][0] == tag:
                for name, entity_type, start, attributes in reversed(self.stack[index:]):
                    if entity_type is not None:
                        self.builder.add(entity_type, start, **attributes)
                del self.stack[index:]
                return

    def handle_startendtag(self, tag, attributes):
        if tag.lower() == 'br':
            self.builder.append('\n')

    def handle_data(self, data):
        self.builder.append(data)

    def finish(self):
        self.close()
        for name, entity_type, start, attributes in reversed(self.stack):
            if entity_type is not None:
                self.builder.add(entity_type, start, **attributes)
        self.stack = []
        return self.builder


def parse_html(text):
    parser = _HtmlParser()
    parser.feed(text)
    builder = parser.finish()
    return builder.text(), _sorted(builder.entities)


_INLINE_MARKERS = (('||', TLEntityType.SPOILER), ('**', TLEntityType.BOLD), ('__', TLEntityType.UNDERLINE),
                   ('*', TLEntityType.BOLD), ('_', TLEntityType.ITALIC), ('~', TLEntityType.STRIKETHROUGH))
_ESCAPABLE = set('_*[]()~`>#+-=|{}.!\\')
_EMOJI_URL = re.compile(r'^tg://emoji\?id=(-?\d+)$')


class _MarkdownParser(object):
    def __init__(self, text):
        self.text = text
        self.builder = _Builder()

    def _find_closing(self, marker, start):
        position = start
        text = self.text
        while position < len(text):
            character = text[position]
            if character == '\\' and position + 1 < len(text):
                position += 2
                continue
            if character == '`':
                fence = '```' if text.startswith('```', position) else '`'
                end = text.find(fence, position + len(fence))
                if end < 0:
                    return -1
                position = end + len(fence)
                continue
            if text.startswith(marker, position):
                if marker in ('*', '_') and text.startswith(marker * 2, position):
                    nested = self._find_closing(marker * 2, position + 2)
                    if nested < 0:
                        return position
                    position = nested + 2
                    continue
                return position
            position += 1
        return -1

    def _find_bracket(self, start):
        depth = 0
        position = start
        text = self.text
        while position < len(text):
            character = text[position]
            if character == '\\':
                position += 2
                continue
            if character == '[':
                depth += 1
            elif character == ']':
                if depth == 0:
                    return position
                depth -= 1
            position += 1
        return -1

    def parse(self, start, end):
        text = self.text
        builder = self.builder
        position = start
        literal = []

        def flush():
            if literal:
                builder.append(''.join(literal))
                del literal[:]

        while position < end:
            character = text[position]
            if character == '\\' and position + 1 < end and text[position + 1] in _ESCAPABLE:
                literal.append(text[position + 1])
                position += 2
                continue
            if text.startswith('```', position):
                closing = text.find('```', position + 3)
                if 0 <= closing < end:
                    flush()
                    body = text[position + 3:closing]
                    language = ''
                    newline = body.find('\n')
                    if newline >= 0:
                        first = body[:newline].strip()
                        if first and ' ' not in first:
                            language = first
                            body = body[newline + 1:]
                        elif not first:
                            body = body[newline + 1:]
                    if body.endswith('\n'):
                        body = body[:-1]
                    begin = builder.position
                    builder.append(body)
                    builder.add(TLEntityType.PRE, begin, language=language)
                    position = closing + 3
                    continue
            if character == '`':
                closing = text.find('`', position + 1)
                if 0 <= closing < end:
                    flush()
                    begin = builder.position
                    builder.append(text[position + 1:closing])
                    builder.add(TLEntityType.CODE, begin)
                    position = closing + 1
                    continue
            if character == '!' and text.startswith('![', position):
                closing = self._find_bracket(position + 2)
                if 0 <= closing < end and text.startswith('(', closing + 1):
                    url_end = text.find(')', closing + 2)
                    match = _EMOJI_URL.match(text[closing + 2:url_end]) if 0 <= url_end < end else None
                    if match:
                        flush()
                        begin = builder.position
                        self.parse(position + 2, closing)
                        builder.add(TLEntityType.CUSTOM_EMOJI, begin, document_id=int(match.group(1)))
                        position = url_end + 1
                        continue
            if character == '[':
                closing = self._find_bracket(position + 1)
                if 0 <= closing < end and text.startswith('(', closing + 1):
                    url_end = text.find(')', closing + 2)
                    if 0 <= url_end < end:
                        flush()
                        url = text[closing + 2:url_end].replace('\\)', ')').replace('\\\\', '\\')
                        begin = builder.position
                        self.parse(position + 1, closing)
                        match = _EMOJI_URL.match(url)
                        if match:
                            builder.add(TLEntityType.CUSTOM_EMOJI, begin, document_id=int(match.group(1)))
                        else:
                            builder.add(TLEntityType.TEXT_LINK, begin, url=url)
                        position = url_end + 1
                        continue
            matched = False
            for marker, entity_type in _INLINE_MARKERS:
                if text.startswith(marker, position):
                    if len(marker) == 1 and position > 0 and text[position - 1].isalnum():
                        break
                    closing = self._find_closing(marker, position + len(marker))
                    while len(marker) == 1 and 0 <= closing < end - 1 and text[closing + 1].isalnum():
                        closing = self._find_closing(marker, closing + 1)
                    if position + len(marker) < closing <= end - len(marker):
                        flush()
                        begin = builder.position
                        self.parse(position + len(marker), closing)
                        builder.add(entity_type, begin)
                        position = closing + len(marker)
                        matched = True
                    break
            if matched:
                continue
            literal.append(character)
            position += 1
        flush()


def _markdown_blocks(text):
    lines = text.split('\n')
    blocks = []
    pending = []
    index = 0
    in_code = False

    def flush():
        if pending:
            blocks.append(('text', '\n'.join(pending), False))
            del pending[:]

    while index < len(lines):
        line = lines[index]
        if not in_code and (line.startswith('>') or line.startswith('**>')):
            flush()
            collapsed = line.startswith('**>')
            quoted = []
            while index < len(lines) and (lines[index].startswith('>') or (not quoted and lines[index].startswith('**>'))):
                current = lines[index]
                current = current[3:] if current.startswith('**>') else current[1:]
                if current.startswith(' '):
                    current = current[1:]
                quoted.append(current)
                index += 1
            if collapsed and quoted and quoted[-1].endswith('||'):
                quoted[-1] = quoted[-1][:-2]
            blocks.append(('quote', '\n'.join(quoted), collapsed))
            continue
        if line.count('```') % 2 == 1:
            in_code = not in_code
        pending.append(line)
        index += 1
    flush()
    return blocks


def parse_markdown_text(text):
    builder = _Builder()
    blocks = _markdown_blocks(text)
    for index, (kind, content, collapsed) in enumerate(blocks):
        parser = _MarkdownParser(content)
        parser.builder = builder
        begin = builder.position
        parser.parse(0, len(content))
        if kind == 'quote':
            builder.add(TLEntityType.BLOCKQUOTE, begin, collapsed=collapsed)
        if index != len(blocks) - 1:
            builder.append('\n')
    return builder.text(), _sorted(builder.entities)


def _sorted(entities):
    return sorted(entities, key=lambda entity: (entity.offset, -entity.length))


def parse_raw(text, parse_mode='HTML'):
    mode = (parse_mode or '').strip().lower()
    if mode == 'html':
        return parse_html(text or '')
    if mode in ('markdown', 'md', 'markdownv2'):
        return parse_markdown_text(text or '')
    raise ValueError('Unsupported parse_mode %r; use "HTML" or "Markdown"' % (parse_mode,))


def parse_text(text: str, parse_mode: Optional[str] = 'HTML', is_caption: bool = False) -> Dict[str, Any]:
    from onegram.jcollections import ArrayList
    plain, entities = parse_raw(text, parse_mode)
    return {'caption' if is_caption else 'message': plain,
            'entities': ArrayList([entity.to_tlrpc_object() for entity in entities])}


def entities_to_tlrpc(entities: List[RawEntity]):
    return [entity.to_tlrpc_object() for entity in entities]
