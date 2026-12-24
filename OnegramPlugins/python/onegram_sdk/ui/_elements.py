import calendar
import os
from dataclasses import dataclass

from ui import settings as _settings

from onegram import lifecycle, scope
from onegram_sdk import _core


Header = _settings.Header
Divider = _settings.Divider


def _callback(function):
    if function is None:
        return None
    if not callable(function):
        raise TypeError('UI callback must be callable')
    record = _core.current_plugin()
    token = lifecycle.capture()

    def dispatch(*arguments):
        if not lifecycle.active(token):
            return None
        with scope.plugin(record):
            return _core.run_in_background(function, *arguments)

    return dispatch


def _row(kind, *arguments, **keywords):
    item = kind(*arguments, **keywords)
    for attribute in ('on_click', 'on_change', 'on_long_click', 'on_like'):
        function = getattr(item, attribute, None)
        if function is not None:
            setattr(item, attribute, _callback(function))
    return item


def Text(*arguments, **keywords):
    return _row(_settings.Text, *arguments, **keywords)


def Switch(*arguments, **keywords):
    return _row(_settings.Switch, *arguments, **keywords)


def Selector(*arguments, **keywords):
    return _row(_settings.Selector, *arguments, **keywords)


def Slider(*arguments, **keywords):
    return _row(_settings.Slider, *arguments, **keywords)


def Input(*arguments, **keywords):
    return _row(_settings.Input, *arguments, **keywords)


def Button(text, on_click, *, icon=None, subtext=None, accent=True, red=False):
    return Text(text=text, icon=icon, subtext=subtext, accent=accent, red=red, on_click=on_click)


def Row(text, *, subtext=None, icon=None, on_click=None, on_long_click=None):
    return Text(text=text, subtext=subtext, icon=icon, on_click=on_click, on_long_click=on_long_click)


@dataclass
class Detail:
    text: str
    value: str = ''
    subtext: str = ''
    on_click: object = None
    disabled: bool = False
    red: bool = False


@dataclass
class Choice:
    text: str
    checked: bool
    on_click: object
    value: str = ''
    subtext: str = ''


@dataclass
class Toggle:
    text: str
    checked: bool
    on_change: object
    subtext: str = ''
    disabled: bool = False


@dataclass
class Field:
    text: str
    value: str
    on_change: object
    max_length: int = 0


@dataclass
class EmojiLevel:
    text: str
    document_id: int
    color: object
    on_click: object = None
    changed: bool = False
    path: str = None


@dataclass
class Month:
    year: int
    month: int
    days: tuple
    on_select: object


@dataclass
class AnimatedMedia:
    path: str
    size: int = 240


@dataclass
class CommentRow:
    name: str
    text: str
    timestamp: str
    likes: int
    liked: bool = False
    depth: int = 0
    reply_name: str = ''
    avatar_path: str = None
    on_click: object = None
    on_like: object = None


def comment_row(name, text, timestamp, likes=0, *, liked=False, depth=0,
                reply_name='', avatar_path=None, on_click=None, on_like=None):
    name = str(name)[:128]
    text = str(text)[:500]
    timestamp = str(timestamp)[:64]
    likes = max(0, int(likes))
    depth = min(3, max(0, int(depth)))
    if avatar_path is not None:
        avatar_path = os.path.abspath(os.fspath(avatar_path))
        if not os.path.isfile(avatar_path) or os.path.getsize(avatar_path) > 262144 or os.path.splitext(avatar_path)[1].lower() not in ('.png', '.jpg', '.jpeg'):
            raise ValueError('Comment avatar must be a small local image')
    return _row(CommentRow, name, text, timestamp, likes, bool(liked), depth,
                str(reply_name)[:128], avatar_path, on_click, on_like)


def detail(text, value='', *, subtext='', on_click=None, disabled=False, red=False):
    return Detail(str(text), str(value), str(subtext), on_click, bool(disabled), bool(red))


def choice(text, checked, on_click, *, value='', subtext=''):
    return Choice(str(text), bool(checked), on_click, str(value), str(subtext))


def toggle(text, checked, on_change, *, subtext='', disabled=False):
    return Toggle(str(text), bool(checked), on_change, str(subtext), bool(disabled))


def field(text, value, on_change, *, max_length=0):
    return Field(str(text), str(value), on_change, int(max_length))


def emoji_level(text, document_id, color=None, *, on_click=None, changed=False, path=None):
    document_id = int(document_id)
    if document_id <= 0 or document_id > 9223372036854775807:
        raise ValueError('Document ID must be a positive signed 64-bit integer')
    if color is not None:
        color = int(color)
        if not 0 <= color <= 0xffffffff:
            raise ValueError('Color must be an ARGB integer')
    if path is not None:
        path = os.path.abspath(os.fspath(path))
        if not os.path.isfile(path) or os.path.splitext(path)[1].lower() not in ('.tgs', '.webm', '.png', '.webp', '.jpg', '.jpeg'):
            raise ValueError('Emoji preview must be a supported local file')
    return EmojiLevel(str(text), document_id, color, on_click, bool(changed), path)


def month(year, month_number, days, on_select):
    year = int(year)
    month_number = int(month_number)
    if not 1 <= year <= 9999 or not 1 <= month_number <= 12:
        raise ValueError('Invalid calendar year or month')
    records = tuple((int(day), str(state)) for day, state in days)
    length = calendar.monthrange(year, month_number)[1]
    if any(not 1 <= day <= length or state not in ('empty', 'active', 'restored', 'available')
           for day, state in records) or len({day for day, _ in records}) != len(records):
        raise ValueError('Invalid calendar day')
    return Month(year, month_number, records, on_select)


def animation(path, *, size=240):
    path = os.path.abspath(os.fspath(path))
    size = int(size)
    if not os.path.isfile(path) or os.path.splitext(path)[1].lower() not in ('.webm', '.tgs'):
        raise ValueError('Animated media must be a local WebM or TGS file')
    if not 32 <= size <= 512:
        raise ValueError('Animated media size must be 32–512 points')
    return AnimatedMedia(path, size)
