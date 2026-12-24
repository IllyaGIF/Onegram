from typing import List, NamedTuple

from extera_utils.text_formatting import RawEntity, TLEntityType, parse_html, parse_markdown_text


class ParsedMessage(NamedTuple):
    text: str
    entities: List[RawEntity]


def parse_markdown(text: str) -> ParsedMessage:
    plain, entities = parse_markdown_text(text or '')
    return ParsedMessage(plain, entities)


def parse_html_text(text: str) -> ParsedMessage:
    plain, entities = parse_html(text or '')
    return ParsedMessage(plain, entities)


__all__ = ['ParsedMessage', 'RawEntity', 'TLEntityType', 'parse_markdown', 'parse_html_text']
