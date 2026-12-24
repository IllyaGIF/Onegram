import enum
import os
import secrets
import shutil
import threading
from dataclasses import dataclass, field
from typing import Any, Callable, List, Optional

from onegram import lifecycle, scope, sink

try:
    import _onegram
except ImportError:
    _onegram = None

__all__ = ('get_plugins_dir', 'get_cache_dir', 'get_files_dir', 'get_images_dir', 'get_videos_dir', 'get_audios_dir',
           'get_documents_dir', 'ensure_dir_exists', 'list_dir', 'read_file', 'read_file_bytes', 'write_file',
           'write_file_bytes', 'delete_file', 'FilesController', 'ExtensionAlreadyRegistered', 'ExtensionNotRegistered',
           'SecretInvalid')


def _log_failure(message):
    record = scope.current_plugin()
    if record is not None:
        record.logger.exception(message)
    else:
        sink.report_exception(message)


def get_plugins_dir() -> str:
    from onegram import paths
    return paths.get('plugins')


def get_cache_dir() -> str:
    from onegram.emulation.telegram_media import FileLoader
    return FileLoader.getDirectory(FileLoader.MEDIA_DIR_CACHE).getAbsolutePath()


def get_files_dir() -> str:
    from onegram.emulation.telegram_media import FileLoader
    return FileLoader.getDirectory(FileLoader.MEDIA_DIR_FILES).getAbsolutePath()


def get_images_dir() -> str:
    from onegram.emulation.telegram_media import FileLoader
    return FileLoader.getDirectory(FileLoader.MEDIA_DIR_IMAGE).getAbsolutePath()


def get_videos_dir() -> str:
    from onegram.emulation.telegram_media import FileLoader
    return FileLoader.getDirectory(FileLoader.MEDIA_DIR_VIDEO).getAbsolutePath()


def get_audios_dir() -> str:
    from onegram.emulation.telegram_media import FileLoader
    return FileLoader.getDirectory(FileLoader.MEDIA_DIR_AUDIO).getAbsolutePath()


def get_documents_dir() -> str:
    from onegram.emulation.telegram_media import FileLoader
    return FileLoader.getDirectory(FileLoader.MEDIA_DIR_DOCUMENT).getAbsolutePath()


def ensure_dir_exists(path: str) -> None:
    os.makedirs(str(path), exist_ok=True)


def list_dir(path: str, recursive: bool = False, include_files: bool = True, include_dirs: bool = False, extensions: Optional[List[str]] = None) -> List[str]:
    path = str(path)
    if not os.path.isdir(path):
        return []
    suffixes = tuple(extension.lower() for extension in extensions) if extensions else None
    result = []

    def accept(name, is_dir):
        if is_dir:
            return include_dirs and (suffixes is None or name.lower().endswith(suffixes))
        return include_files and (suffixes is None or name.lower().endswith(suffixes))
    if recursive:
        for root, directories, files in os.walk(path):
            for name in directories:
                if accept(name, True):
                    result.append(os.path.join(root, name))
            for name in files:
                if accept(name, False):
                    result.append(os.path.join(root, name))
    else:
        for name in sorted(os.listdir(path)):
            full = os.path.join(path, name)
            if accept(name, os.path.isdir(full)):
                result.append(full)
    return result


def read_file(path: str) -> Optional[str]:
    try:
        with open(str(path), 'r', encoding='utf-8') as handle:
            return handle.read()
    except Exception:
        _log_failure('read_file(%s) failed' % path)
        return None


def read_file_bytes(path: str) -> Optional[bytes]:
    try:
        with open(str(path), 'rb') as handle:
            return handle.read()
    except Exception:
        _log_failure('read_file_bytes(%s) failed' % path)
        return None


def write_file(path: str, content: str) -> bool:
    try:
        with open(str(path), 'w', encoding='utf-8') as handle:
            handle.write(content)
        return True
    except Exception:
        _log_failure('write_file(%s) failed' % path)
        return False


def write_file_bytes(path: str, content: bytes) -> bool:
    try:
        with open(str(path), 'wb') as handle:
            handle.write(bytes(content))
        return True
    except Exception:
        _log_failure('write_file_bytes(%s) failed' % path)
        return False


def delete_file(path: str) -> bool:
    path = str(path)
    try:
        if os.path.isdir(path) and not os.path.islink(path):
            shutil.rmtree(path)
            return True
        if os.path.exists(path):
            os.remove(path)
            return True
        return False
    except Exception:
        _log_failure('delete_file(%s) failed' % path)
        return False


class ExtensionAlreadyRegistered(Exception):
    def __init__(self, extension):
        Exception.__init__(self, 'Extension %r is already registered' % extension)
        self.extension = extension


class ExtensionNotRegistered(Exception):
    def __init__(self, extension):
        Exception.__init__(self, 'Extension %r is not registered' % extension)
        self.extension = extension


class SecretInvalid(Exception):
    def __init__(self, extension):
        Exception.__init__(self, 'Invalid secret for extension %r' % extension)
        self.extension = extension


class _Place(enum.Enum):
    UNKNOWN = 'UNKNOWN'
    ChatActivity = 'ChatActivity'
    FilteredSearchView = 'FilteredSearchView'
    SharedMediaLayout = 'SharedMediaLayout'
    SearchDownloadsContainer = 'SearchDownloadsContainer'
    ChannelAdminLogActivity = 'ChannelAdminLogActivity'


@dataclass
class _FileInfo:
    ext: str
    on_click: Callable[[Any], None]
    whitelist_places: List[_Place] = field(default_factory=list)
    blacklist_places: List[_Place] = field(default_factory=list)
    get_icon: Optional[Callable[[], Any]] = None

    def __post_init__(self):
        self.ext = str(self.ext).lower().lstrip('.')
        if not self.ext:
            raise ValueError('FileInfo.ext must not be empty')
        if self.whitelist_places and self.blacklist_places:
            raise ValueError('whitelist_places and blacklist_places cannot be used together')
        if self.get_icon is not None and not FilesController.SUPPORT_ICONS:
            raise ValueError('Custom file icons are not supported by this client')


@dataclass
class _OnClickArgs:
    place: _Place
    file: Any
    file_name: str
    message: Any
    activity: Any
    parent_fragment: Any


class FilesController(object):
    SUPPORT_ICONS = False
    Place = _Place
    FileInfo = _FileInfo
    OnClickArgs = _OnClickArgs
    _lock = threading.Lock()
    _handlers = {}

    @staticmethod
    def register(file_info: _FileInfo) -> str:
        with FilesController._lock:
            if file_info.ext in FilesController._handlers:
                raise ExtensionAlreadyRegistered(file_info.ext)
            secret = secrets.token_hex(16)
            FilesController._handlers[file_info.ext] = (file_info, secret, scope.capture(), scope.current_plugin())
        FilesController._sync_native()
        return secret

    @staticmethod
    def unregister(ext: str, secret: str) -> None:
        extension = str(ext).lower().lstrip('.')
        with FilesController._lock:
            entry = FilesController._handlers.get(extension)
            if entry is None:
                raise ExtensionNotRegistered(extension)
            if entry[1] != secret:
                raise SecretInvalid(extension)
            del FilesController._handlers[extension]
        FilesController._sync_native()

    @staticmethod
    def _stop(record=None):
        with FilesController._lock:
            for extension in list(FilesController._handlers):
                if record is None or FilesController._handlers[extension][3] is record:
                    del FilesController._handlers[extension]
        FilesController._sync_native()

    @staticmethod
    def _sync_native():
        with FilesController._lock:
            extensions = sorted(FilesController._handlers)
        if _onegram is not None:
            _onegram.set_document_extensions(extensions)

    @staticmethod
    def handles(extension):
        with FilesController._lock:
            return str(extension).lower().lstrip('.') in FilesController._handlers

    @staticmethod
    def dispatch_open(place_name, path, file_name, message, account):
        from onegram.emulation.java_io import File
        from onegram.emulation.telegram_messages import MessageObject
        from onegram.emulation import telegram_ui
        extension = os.path.splitext(str(file_name or path))[1].lower().lstrip('.')
        with FilesController._lock:
            entry = FilesController._handlers.get(extension)
        if entry is None:
            return False
        info, _secret, context, _record = entry
        try:
            place = _Place(place_name)
        except ValueError:
            place = _Place.UNKNOWN
        if info.whitelist_places and place not in info.whitelist_places:
            return False
        if place in info.blacklist_places:
            return False
        message_object = MessageObject(account, message) if message is not None and not isinstance(message, MessageObject) else message
        activity = telegram_ui.launch_activity()
        arguments = _OnClickArgs(place, File(str(path)), str(file_name or os.path.basename(str(path))), message_object, activity, activity.getLastFragment())
        try:
            context.run(info.on_click, arguments)
        except Exception:
            sink.report_exception('FilesController handler for .%s' % extension)
        return True


lifecycle.on_release(FilesController._stop)
