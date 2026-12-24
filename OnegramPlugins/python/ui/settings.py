from dataclasses import dataclass, field
from typing import Any, Callable, List, Optional


@dataclass
class Header:
    text: str


@dataclass
class Divider:
    text: Optional[str] = None


@dataclass
class Switch:
    key: Optional[str] = None
    text: str = ''
    default: bool = False
    subtext: Optional[str] = None
    icon: Optional[str] = None
    on_change: Optional[Callable[[bool], None]] = None
    on_long_click: Optional[Callable[[Any], Any]] = None
    link_alias: Optional[str] = None
    enabled: bool = True
    get_value: Optional[Callable[[], bool]] = None


@dataclass
class Selector:
    key: str
    text: str
    default: int
    items: List[str] = field(default_factory=list)
    icon: Optional[str] = None
    on_change: Optional[Callable[[int], None]] = None
    on_long_click: Optional[Callable[[Any], Any]] = None
    link_alias: Optional[str] = None
    subtext: Optional[str] = None
    enabled: bool = True


@dataclass
class Input:
    key: str
    text: str
    default: Optional[str] = ''
    subtext: Optional[str] = None
    icon: Optional[str] = None
    on_change: Optional[Callable[[str], None]] = None
    on_long_click: Optional[Callable[[Any], Any]] = None
    link_alias: Optional[str] = None
    enabled: bool = True


@dataclass
class Text:
    text: str
    icon: Optional[str] = None
    accent: bool = False
    red: bool = False
    on_click: Optional[Callable[[Any], None]] = None
    create_sub_fragment: Optional[Callable[[], List[Any]]] = None
    subtext: Optional[str] = None
    on_long_click: Optional[Callable[[Any], Any]] = None
    link_alias: Optional[str] = None


@dataclass
class EditText:
    key: str
    hint: str
    default: Optional[str] = ''
    multiline: bool = False
    max_length: Optional[int] = None
    mask: Optional[str] = None
    on_change: Optional[Callable[[str], None]] = None


@dataclass
class Custom:
    item: Any = None
    view: Any = None
    factory: Any = None
    factory_args: Any = None
    on_click: Optional[Callable[[Any], None]] = None
    on_long_click: Optional[Callable[[Any], Any]] = None
    create_sub_fragment: Optional[Callable[[], List[Any]]] = None
    link_alias: Optional[str] = None


class SimpleSettingFactory(object):
    def __init__(self, create_view, bind_view, is_clickable=False, is_shadow=False, create_item=None, on_click=None,
                 on_long_click=None, attached_view=None, equals=None, content_equals=None):
        from onegram import settings_ui
        self.create_view = create_view
        self.bind_view = bind_view
        self.is_clickable = bool(is_clickable)
        self.is_shadow = bool(is_shadow)
        self.create_item = create_item
        self.on_click = on_click
        self.on_long_click = on_long_click
        self.attached_view = attached_view
        self.equals = equals
        self.content_equals = content_equals
        self.instance = settings_ui.register_factory(self)

    def __call__(self, *factory_args, **keywords):
        options = {}
        for name in ('on_click', 'on_long_click', 'create_sub_fragment', 'link_alias'):
            if name in keywords:
                options[name] = keywords.pop(name)
        if keywords:
            arguments = dict(keywords)
            if factory_args:
                arguments['args'] = factory_args
            factory_args = arguments
        elif len(factory_args) == 1:
            factory_args = factory_args[0]
        elif not factory_args:
            factory_args = None
        return Custom(factory=self.instance.java, factory_args=factory_args, **options)

    def release(self):
        from onegram import settings_ui
        settings_ui.release_factory(self)


PluginItemFactory = SimpleSettingFactory


__all__ = ['Header', 'Divider', 'Switch', 'Selector', 'Input', 'Text', 'EditText', 'Custom', 'SimpleSettingFactory', 'PluginItemFactory', 'Slider']


@dataclass
class Slider:
    key: str
    text: str
    default: float = 0
    min: float = 0
    max: float = 100
    step: float = 1
    subtext: Optional[str] = None
    icon: Optional[str] = None
    on_change: Optional[Callable[[float], None]] = None
    on_long_click: Optional[Callable[[Any], Any]] = None
    link_alias: Optional[str] = None

    def __post_init__(self):
        import math
        values = tuple(float(value) for value in (self.default, self.min, self.max, self.step))
        if not all(math.isfinite(value) for value in values):
            raise ValueError('Slider values must be finite')
        self.default, self.min, self.max, self.step = values
        span = self.max - self.min
        count = span / self.step if self.step > 0 else 0
        if span <= 0 or self.step <= 0 or not math.isfinite(count) or math.ceil(count) > 2147483647:
            raise ValueError('Slider range and step are invalid')
        self.default = self.normalize(self.default)

    def normalize(self, value):
        import math
        try:
            number = float(value)
        except (TypeError, ValueError, OverflowError):
            number = float(self.default)
        if not math.isfinite(number):
            number = float(self.default)
        number = max(self.min, min(self.max, number))
        position = math.floor((number - self.min) / self.step + 0.5)
        number = max(self.min, min(self.max, self.min + position * self.step))
        return int(number) if all(value.is_integer() for value in (self.min, self.max, self.step)) else number
