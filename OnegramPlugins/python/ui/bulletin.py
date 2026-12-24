from typing import Callable, Optional

from onegram import scope


def _post(function):
    from onegram.native import native_views
    if native_views.on_main() or not native_views.available():
        function()
    else:
        native_views.post(function)


def _wrap(callback):
    if callback is None:
        return None
    context = scope.capture()
    return lambda *arguments: context.run(callback)


def _factory(fragment=None):
    from onegram.emulation.telegram_components import BulletinFactory
    return BulletinFactory.of(fragment) if fragment is not None else BulletinFactory()


class BulletinHelper(object):
    DURATION_SHORT = 1500
    DURATION_LONG = 2750
    DURATION_PROLONG = 5000

    @staticmethod
    def show_info(message: str, fragment=None):
        _post(lambda: _factory(fragment)._simple('info', str(message)).show())

    @staticmethod
    def show_error(message: str, fragment=None):
        _post(lambda: _factory(fragment).createErrorBulletin(str(message)).show())

    @staticmethod
    def show_success(message: str, fragment=None):
        _post(lambda: _factory(fragment).createSuccessBulletin(str(message)).show())

    @staticmethod
    def show_simple(text: str, icon_res_id: int, fragment=None):
        _post(lambda: _factory(fragment).createSimpleBulletin(icon_res_id, str(text)).show())

    @staticmethod
    def show_two_line(title: str, subtitle: str, icon_res_id: int, fragment=None):
        _post(lambda: _factory(fragment).createSimpleBulletin(icon_res_id, str(title), str(subtitle)).show())

    @staticmethod
    def show_with_button(text: str, icon_res_id: int, button_text: str, on_click: Optional[Callable[[], None]], fragment=None, duration: int = DURATION_PROLONG):
        action = _wrap(on_click) or (lambda *arguments: None)
        _post(lambda: _factory(fragment).createSimpleBulletin(icon_res_id, str(text), str(button_text), int(duration), action).show())

    @staticmethod
    def show_undo(text: str, on_undo: Callable[[], None], on_action: Optional[Callable[[], None]] = None, subtitle: Optional[str] = None, fragment=None):
        undo = _wrap(on_undo)
        action = _wrap(on_action)
        if subtitle is not None:
            _post(lambda: _factory(fragment).createUndoBulletin(str(text), str(subtitle), undo, action).show())
        else:
            _post(lambda: _factory(fragment).createUndoBulletin(str(text), undo, action).show())

    @staticmethod
    def show_copied_to_clipboard(message: Optional[str] = None, fragment=None):
        from onegram.emulation.telegram_messenger import LocaleController
        text = message if message is not None else LocaleController.getString('TextCopied')
        _post(lambda: _factory(fragment).createCopyBulletin(str(text)).show())

    @staticmethod
    def show_link_copied(is_private_link_info: bool = False, fragment=None):
        _post(lambda: _factory(fragment).createCopyLinkBulletin(bool(is_private_link_info)).show())

    @staticmethod
    def show_file_saved_to_gallery(is_video: bool = False, amount: int = 1, fragment=None):
        from onegram.emulation.telegram_components import BulletinFactory
        kind = ('VIDEOS' if amount > 1 else 'VIDEO') if is_video else ('PHOTOS' if amount > 1 else 'PHOTO')
        _post(lambda: _factory(fragment).createDownloadBulletin(getattr(BulletinFactory.FileType, kind), int(amount)).show())

    @staticmethod
    def show_file_saved_to_downloads(file_type_enum_name: str = 'UNKNOWN', amount: int = 1, fragment=None):
        from onegram.emulation.telegram_components import BulletinFactory
        kind = getattr(BulletinFactory.FileType, str(file_type_enum_name), BulletinFactory.FileType.UNKNOWN)
        _post(lambda: _factory(fragment).createDownloadBulletin(kind, int(amount)).show())

    @staticmethod
    def show(bulletin):
        _post(bulletin.show)
