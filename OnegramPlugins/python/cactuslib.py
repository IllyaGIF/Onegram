from dataclasses import dataclass
import locale

from base_plugin import BasePlugin, HookResult, HookStrategy, MethodHook


@dataclass(frozen=True)
class Command:
    name: str
    args: tuple
    params: object


def command(name, enabled=None):
    if not isinstance(name, str) or not name.strip():
        raise ValueError('Command name must be a nonempty string')

    def decorate(function):
        function.__cactus_command__ = (name.strip().lstrip('.'), enabled)
        return function

    return decorate


class _Utils:
    def __init__(self, plugin):
        self.plugin = plugin

    def send_message(self, peer, text, parse_message=False, parse_mode=None, **options):
        from client_utils import send_text
        if parse_message and parse_mode is None:
            parse_mode = 'MARKDOWN'
        return send_text(peer, text, parse_mode=parse_mode, **options)

    def show_info(self, message):
        from ui.bulletin import BulletinHelper
        return BulletinHelper.show_info(message)


class _Plugin(BasePlugin):
    def __init__(self):
        super().__init__()
        self.utils = _Utils(self)

    def on_plugin_load(self):
        if any(getattr(value, '__cactus_command__', None) for value in vars(type(self)).values()):
            self.add_on_send_message_hook()

    def on_send_message_hook(self, account, params):
        message = getattr(params, 'message', None)
        if not isinstance(message, str):
            return HookResult()
        words = message.strip().split()
        if not words or not words[0].startswith('.'):
            return HookResult()
        requested = words[0][1:].lower()
        for owner in type(self).__mro__:
            for value in vars(owner).values():
                metadata = getattr(value, '__cactus_command__', None)
                if metadata is None or metadata[0].lower() != requested:
                    continue
                setting = metadata[1]
                if setting is not None and not self.get_setting(setting, True):
                    return HookResult()
                return value(self, Command(metadata[0], tuple(words[1:]), params))
        return HookResult()

    def string(self, key, *arguments):
        strings = getattr(self, 'strings', {})
        language = (locale.getlocale()[0] or 'en').split('_', 1)[0]
        translated = strings.get(language) or strings.get('en') or {}
        value = translated.get(key, strings.get('en', {}).get(key, key))
        return str(value).format(*arguments) if arguments else str(value)

    def info(self, message):
        self.log(message)

    def warn(self, message):
        self.log(message)

    def error(self, message):
        self.log(message)

    def debug(self, message):
        self.log(message)


class CactusUtils:
    Plugin = _Plugin
    Command = Command
