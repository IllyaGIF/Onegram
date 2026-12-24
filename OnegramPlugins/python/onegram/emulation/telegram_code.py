import bisect
import re

from onegram.emulation.android_text import Spanned
from onegram.emulation.android_text_style import CharacterStyle
from onegram.jvm import JavaObject, java_class

_GROUP_COLORS = ('code_keyword', 'code_operator', 'code_constant', 'code_string', 'code_number', 'code_comment', 'code_function')
KEYWORD, OPERATOR, CONSTANT, STRING, NUMBER, COMMENT, FUNCTION = range(7)

_C_LIKE = ('abstract as assert async auto await bool boolean break byte case catch char class const constexpr continue crate default defer '
           'delete do double dynamic else enum explicit export extends extern final finally float fn for foreach friend fun func function go '
           'goto guard if impl implements import in inline instanceof int interface internal is let long loop match mod module move mut '
           'mutable namespace native new object of operator out override package private protected pub public ref register return sealed '
           'short signed sizeof static struct super suspend switch synchronized template this throw throws trait transient try type typedef '
           'typename typeof union unsafe unsigned use using val var virtual void volatile when where while with yield')
_KEYWORDS = {
    'python': 'and as assert async await break class continue def del elif else except finally for from global if import in is lambda '
              'match nonlocal not or pass raise return try while with yield',
    'ruby': 'alias and begin break case class def defined do else elsif end ensure for if in module next not or redo rescue retry return '
            'self super then undef unless until when while yield',
    'shell': 'case do done elif else esac export fi for function if in local readonly return select then until while',
    'lua': 'and break do else elseif end for function goto if in local not or repeat return then until while',
    'sql': 'add all alter and as asc between by case constraint create cross database default delete desc distinct drop else end exists '
           'foreign from full group having in index inner insert into is join key left like limit not on or order outer primary references '
           'right select set table then top union unique update values view when where',
    'data': '',
}
_CONSTANTS = 'true false null nil none undefined nan self this True False None NULL YES NO'
_ALIASES = {
    'py': 'python', 'python3': 'python', 'rb': 'ruby', 'sh': 'shell', 'bash': 'shell', 'zsh': 'shell', 'fish': 'shell', 'sqlite': 'sql',
    'mysql': 'sql', 'postgresql': 'sql', 'json': 'data', 'yaml': 'data', 'yml': 'data', 'toml': 'data', 'ini': 'data', 'conf': 'data',
    'html': 'markup', 'xml': 'markup', 'svg': 'markup', 'xhtml': 'markup', 'plist': 'markup',
}
_HASH_COMMENTS = r'#[^\n]*'
_C_COMMENTS = r'//[^\n]*|/\*.*?(?:\*/|\Z)'
_COMMENTS = {'python': _HASH_COMMENTS, 'ruby': _HASH_COMMENTS, 'shell': r'(?<![\w$])#[^\n]*', 'data': r'(?<!\S)[#;][^\n]*',
             'lua': r'--\[\[.*?(?:\]\]|\Z)|--[^\n]*', 'sql': r'--[^\n]*|/\*.*?(?:\*/|\Z)'}
_STRINGS = r'"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\''
_LONG_STRINGS = {'python': r'""".*?(?:"""|\Z)|\'\'\'.*?(?:\'\'\'|\Z)|'}
_MARKUP = re.compile(r'(?P<comment><!--.*?(?:-->|\Z))|(?P<string>(?<==)(?:"[^"]*"|\'[^\']*\'))|(?P<keyword></?[A-Za-z][\w:.-]*|/?>)'
                     r'|(?P<function>[\w:.-]+(?==["\']))|(?P<constant>&[\w#]+;)', re.S)
_patterns = {}


def _pattern(language):
    if language == 'markup':
        return _MARKUP
    cached = _patterns.get(language)
    if cached is None:
        keywords = _KEYWORDS.get(language, _C_LIKE).split()
        flags = re.S | (re.I if language == 'sql' else 0)
        parts = ['(?P<comment>%s)' % _COMMENTS.get(language, _C_COMMENTS),
                 '(?P<string>%s%s%s)' % (_LONG_STRINGS.get(language, ''), _STRINGS, r'|`(?:\\.|[^`\\])*`' if language == 'c' else ''),
                 r'(?P<number>\b(?:0[xX][0-9a-fA-F_]+|0[bB][01_]+|\d[\d_]*(?:\.\d+)?(?:[eE][+-]?\d+)?)[a-zA-Z]{0,3}\b)',
                 r'(?P<constant>\b(?:%s)\b)' % '|'.join(_CONSTANTS.split())]
        if keywords:
            parts.append(r'(?P<keyword>\b(?:%s)\b)' % '|'.join(keywords))
        parts.append(r'(?P<function>\b[A-Za-z_]\w*(?=\())')
        parts.append(r'(?P<operator>[-+*/%=<>!&|^~?:]+)')
        cached = _patterns[language] = re.compile('|'.join(parts), flags)
    return cached


def _language(name):
    name = str(name or '').strip().lower()
    name = _ALIASES.get(name, name)
    return name if name in _KEYWORDS or name == 'markup' else 'c'


_GROUPS = {'keyword': KEYWORD, 'operator': OPERATOR, 'constant': CONSTANT, 'string': STRING, 'number': NUMBER,
           'comment': COMMENT, 'function': FUNCTION}


@java_class('org.telegram.messenger.CodeHighlighting$ColorSpan')
class ColorSpan(CharacterStyle):
    def __init__(self, group):
        self.group = int(group)

    def getColorKey(self):
        from onegram.emulation.telegram_theme import Theme
        return getattr(Theme, 'key_' + _GROUP_COLORS[self.group]) if 0 <= self.group < len(_GROUP_COLORS) else -1

    def updateDrawState(self, paint):
        from onegram.emulation.telegram_theme import color_by_name
        if 0 <= self.group < len(_GROUP_COLORS):
            paint.setColor(color_by_name(_GROUP_COLORS[self.group]))


@java_class('org.telegram.messenger.CodeHighlighting$Span')
class Span(CharacterStyle):
    def __init__(self, smaller_size, current_type, style, language, code):
        self.smallerSize = bool(smaller_size)
        self.currentType = int(current_type)
        self.style = style
        self.lng = None if language is None else str(language)
        self.code = '' if code is None else str(code)

    def updateDrawState(self, paint):
        from onegram.emulation.android_graphics_text_typeface import Typeface
        paint.setTypeface(Typeface.MONOSPACE)
        if self.smallerSize:
            paint.setTextSize(paint.getTextSize() * 0.875)


@java_class('org.telegram.messenger.CodeHighlighting')
class CodeHighlighting(JavaObject):
    ColorSpan = ColorSpan
    Span = Span

    @staticmethod
    def highlight(text, start, end, language, current_type, style, smaller_size):
        if text is None:
            return
        start, end = int(start), int(end)
        source = text.subSequence(start, end).toString()
        wide = [index for index, character in enumerate(source) if ord(character) > 0xffff]

        def position(index):
            return start + index + bisect.bisect_left(wide, index)
        for match in _pattern(_language(language)).finditer(source):
            text.setSpan(ColorSpan(_GROUPS[match.lastgroup]), position(match.start()), position(match.end()), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
