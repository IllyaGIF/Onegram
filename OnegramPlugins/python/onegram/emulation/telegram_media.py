import os
import threading
import uuid

from onegram import objc, scope, sink, tl
from onegram.emulation import telegram_bridge, telegram_core
from onegram.emulation.android_graphics_drawable import Drawable
from onegram.emulation.android_graphics_paint import Paint
from onegram.jcollections import ArrayList, HashMap
from onegram.jvm import JavaObject, java_class, java_interface, signature, variants
from onegram import ui_bridge

_native_browser_call = threading.local()


def _containers():
    return tl.containers()['TLRPC']


def _is(value, *names):
    containers = _containers()
    return value is not None and any(isinstance(value, containers[name]) for name in names if name in containers)


class _PerAccount(JavaObject):
    _instances = None
    _registry_lock = threading.Lock()

    @classmethod
    def getInstance(cls, account):
        account = int(account)
        with cls._registry_lock:
            if cls.__dict__.get('_instances') is None:
                cls._instances = {}
            instance = cls._instances.get(account)
            if instance is None:
                instance = cls(account)
                cls._instances[account] = instance
            return instance

    def __init__(self, account):
        self.currentAccount = int(account)


def _notify(account, name, *arguments):
    from onegram.emulation.telegram_messenger import NotificationCenter
    NotificationCenter.getInstance(account).postNotificationName(getattr(NotificationCenter, name), *arguments)


@java_interface('org.telegram.messenger.FileLoader$FileLoaderDelegate')
class FileLoaderDelegate(JavaObject):
    pass


@java_class('org.telegram.messenger.FileLoader')
class FileLoader(_PerAccount):
    MEDIA_DIR_IMAGE = 0
    MEDIA_DIR_AUDIO = 1
    MEDIA_DIR_VIDEO = 2
    MEDIA_DIR_DOCUMENT = 3
    MEDIA_DIR_CACHE = 4
    MEDIA_DIR_FILES = 5
    MEDIA_DIR_IMAGE_PUBLIC = 100
    MEDIA_DIR_VIDEO_PUBLIC = 101
    MEDIA_DIR_STORIES = 6
    IMAGE_TYPE_LOTTIE = 1
    IMAGE_TYPE_ANIMATION = 2
    IMAGE_TYPE_SVG = 3
    IMAGE_TYPE_SVG_WHITE = 4
    IMAGE_TYPE_THEME_PREVIEW = 5
    PRIORITY_STREAM = 4
    PRIORITY_HIGH = 3
    PRIORITY_NORMAL_UP = 2
    PRIORITY_NORMAL = 1
    PRIORITY_LOW = 0
    PRELOAD_CACHE_TYPE = 11
    _DIRECTORIES = {0: 'Telegram Images', 1: 'Telegram Audio', 2: 'Telegram Video', 3: 'Telegram Documents', 4: 'cache', 5: 'Telegram Files', 6: 'Telegram Stories', 100: 'Telegram Images', 101: 'Telegram Video'}

    MAX_CONCURRENT_LOADS = 4

    def __init__(self, account):
        _PerAccount.__init__(self, account)
        self._loading = {}
        self._queue = []
        self._active = set()
        self._sequence = 0
        self._lock = threading.Lock()

    @staticmethod
    def getDirectory(kind):
        from onegram import paths
        from onegram.emulation.java_io import File
        kind = int(kind)
        base = paths.get('cache') if kind == FileLoader.MEDIA_DIR_CACHE else os.path.join(paths.get('files'), 'media', FileLoader._DIRECTORIES.get(kind, 'Telegram Files'))
        os.makedirs(base, exist_ok=True)
        return File(base)

    @staticmethod
    def getInternalCacheDir():
        return FileLoader.getDirectory(FileLoader.MEDIA_DIR_CACHE)

    @staticmethod
    def getDocumentFileName(document):
        from onegram.emulation.telegram_messages import FileLoaderNames
        return FileLoaderNames.document_name(document)

    @staticmethod
    def getDocumentExtension(document):
        from onegram.emulation.telegram_messages import FileLoaderNames
        return FileLoaderNames.extension(document)

    @staticmethod
    def getExtensionByMimeType(mime):
        import mimetypes
        extension = mimetypes.guess_extension(str(mime or '')) or ''
        return extension

    @staticmethod
    def getFileExtension(file):
        name = file.getName() if hasattr(file, 'getName') else str(file)
        return name.rsplit('.', 1)[1] if '.' in name else ''

    @staticmethod
    def getAttachFileName(attachment, *arguments):
        from onegram.emulation.telegram_messages import FileLoaderNames
        extension = None
        for argument in arguments:
            if isinstance(argument, str):
                extension = argument
        if _is(attachment, 'PhotoSize'):
            location = getattr(attachment, 'location', None)
            if location is None:
                return ''
            return '%d_%d.%s' % (int(getattr(location, 'volume_id', 0)), int(getattr(location, 'local_id', 0)), extension or 'jpg')
        name = FileLoaderNames.attach_name(attachment)
        if extension and name and '.' not in name:
            name += '.' + extension
        return name

    @staticmethod
    def getClosestPhotoSizeWithSize(sizes, side, by_min_side=False, *arguments):
        if not sizes:
            return None
        side = int(side)
        best = None
        best_dimension = 0
        for size in sizes:
            if size is None or _is(size, 'TL_photoSizeEmpty', 'TL_photoPathSize', 'TL_videoSize'):
                continue
            width, height = int(getattr(size, 'w', 0) or 0), int(getattr(size, 'h', 0) or 0)
            dimension = min(width, height) if by_min_side else max(width, height)
            if best is None or side > 100 and getattr(best, 'location', None) is not None and getattr(best.location, 'dc_id', 0) == -2147483648 or _is(size, 'TL_photoCachedSize') or side > best_dimension and best_dimension < dimension:
                best = size
                best_dimension = dimension
            elif dimension >= side and dimension < best_dimension:
                best = size
                best_dimension = dimension
        return best

    def getPathToAttach(self, attachment, *arguments):
        from onegram.emulation.java_io import File
        if attachment is None:
            return File('')
        local = getattr(attachment, 'local_path', None)
        if local and os.path.exists(local):
            return File(local)
        if _is(attachment, 'Document'):
            native = telegram_core.document_path(attachment)
            if native:
                return File(native)
        name = FileLoader.getAttachFileName(attachment, *[argument for argument in arguments if isinstance(argument, str)])
        force_cache = bool(arguments[-1]) if arguments and isinstance(arguments[-1], bool) else False
        if force_cache:
            directory = FileLoader.MEDIA_DIR_CACHE
        elif _is(attachment, 'Document'):
            from onegram.emulation.telegram_messages import MessageObject
            if MessageObject.isVoiceDocument(attachment):
                directory = FileLoader.MEDIA_DIR_AUDIO
            elif MessageObject.isVideoDocument(attachment):
                directory = FileLoader.MEDIA_DIR_VIDEO
            else:
                directory = FileLoader.MEDIA_DIR_DOCUMENT
        else:
            directory = FileLoader.MEDIA_DIR_IMAGE
        return File(FileLoader.getDirectory(directory), name)

    def getPathToMessage(self, message, *arguments):
        from onegram.emulation.java_io import File
        from onegram.emulation.telegram_messages import MessageObject
        if message is None:
            return File('')
        attach = getattr(message, 'attachPath', None)
        if attach and os.path.exists(attach):
            return File(attach)
        document = MessageObject.getDocument(message)
        if document is not None:
            return self.getPathToAttach(document, *arguments)
        photo = MessageObject.getPhoto(message)
        if photo is not None:
            if getattr(photo, 'local_path', None):
                return File(photo.local_path)
            size = FileLoader.getClosestPhotoSizeWithSize(list(photo.sizes), 2560)
            return self.getPathToAttach(size if size is not None else photo, *arguments)
        return File('')

    def isLoadingFile(self, name):
        with self._lock:
            return str(name) in self._loading

    @staticmethod
    def _target(attachment):
        if hasattr(attachment, 'document') and getattr(attachment, 'document', None) is not None and not _is(attachment, 'Document'):
            return attachment.document
        return attachment

    def loadFile(self, attachment, parent=None, extension=None, priority=1, cache_type=0, *arguments):
        target = FileLoader._target(attachment)
        destination = self.getPathToAttach(target, extension, cache_type == 1)
        name = FileLoader.getAttachFileName(target)
        if destination.exists():
            _notify(self.currentAccount, 'fileLoaded', name, destination)
            return
        with self._lock:
            if name in self._loading:
                for entry in self._queue:
                    if entry[2] == name and int(priority) > -entry[0]:
                        entry[0] = -int(priority)
                self._queue.sort()
                return
            self._loading[name] = destination
            self._sequence += 1
            self._queue.append([-int(priority), self._sequence, name, target, destination])
            self._queue.sort()
        self._pump()

    def _pump(self):
        while True:
            with self._lock:
                if len(self._active) >= FileLoader.MAX_CONCURRENT_LOADS or not self._queue:
                    return
                entry = self._queue.pop(0)
                name, target, destination = entry[2], entry[3], entry[4]
                self._active.add(name)
            self._start(name, target, destination)

    def _start(self, name, target, destination):
        account = self.currentAccount

        def progress(loaded, total):
            _notify(account, 'fileLoadProgressChanged', name, int(loaded), int(total))

        def finished(path, error):
            with self._lock:
                self._loading.pop(name, None)
                self._active.discard(name)
            if error is None and path:
                from onegram.emulation.java_io import File
                _notify(account, 'fileLoaded', name, File(path))
            else:
                _notify(account, 'fileLoadFailed', name, 0)
            self._pump()
        telegram_core.download(target, destination.getAbsolutePath(), progress, finished)

    def cancelLoadFile(self, attachment, *arguments):
        name = FileLoader.getAttachFileName(FileLoader._target(attachment))
        with self._lock:
            destination = self._loading.pop(name, None)
            queued = any(entry[2] == name for entry in self._queue)
            self._queue = [entry for entry in self._queue if entry[2] != name]
            active = name in self._active
            self._active.discard(name)
        if destination is not None and active and not queued:
            telegram_core.cancel_download(destination.getAbsolutePath())
        self._pump()

    def cancelFileUpload(self, path, encrypted=False):
        telegram_core.cancel_upload(str(path))

    def changePriority(self, priority, *attachments):
        names = set()
        for attachment in attachments:
            if attachment is not None and not isinstance(attachment, (str, int)):
                names.add(FileLoader.getAttachFileName(FileLoader._target(attachment)))
        with self._lock:
            for entry in self._queue:
                if entry[2] in names:
                    entry[0] = -int(priority)
            self._queue.sort()

    def checkUploadNewDataAvailable(self, location, encrypted, available, final_size, *arguments):
        from onegram.emulation import telegram_sending
        telegram_sending.upload_data_available(str(location), int(available), int(final_size))

    def uploadFile(self, path, encrypted=False, small=False, *arguments):
        from onegram.emulation import telegram_sending
        account = self.currentAccount
        estimated = int(arguments[0]) if len(arguments) >= 2 else 0
        force_small = bool(arguments[2]) if len(arguments) >= 3 else False

        def progress(uploaded, total):
            _notify(account, 'fileUploadProgressChanged', str(path), int(uploaded), int(total), bool(encrypted))

        def done(input_file, error):
            if input_file is not None:
                _notify(account, 'fileUploaded', str(path), input_file, None, None, None, 0)
            else:
                _notify(account, 'fileUploadFailed', str(path), bool(encrypted))
        telegram_sending.upload(account, str(path), done, estimated, progress, force_small)


@java_class('org.telegram.messenger.ImageLocation')
class ImageLocation(JavaObject):
    TYPE_BIG = 0
    TYPE_SMALL = 1
    TYPE_STRIPPED = 2
    TYPE_VIDEO_SMALL = 3
    TYPE_VIDEO_BIG = 4

    def __init__(self):
        self.dc_id = 0
        self.document = None
        self.photo = None
        self.photoSize = None
        self.location = None
        self.path = None
        self.photoId = 0
        self.documentId = 0
        self.currentSize = 0
        self.imageType = 0

    @staticmethod
    def getForDocument(*arguments):
        location = ImageLocation()
        for argument in arguments:
            if _is(argument, 'Document'):
                location.document = argument
                location.documentId = argument.id
                location.dc_id = getattr(argument, 'dc_id', 0)
                location.currentSize = int(getattr(argument, 'size', 0) or 0)
            elif _is(argument, 'PhotoSize'):
                location.photoSize = argument
                location.location = getattr(argument, 'location', None)
        return location if location.document is not None or location.photoSize is not None else None

    @staticmethod
    def getForPhoto(size, photo):
        if size is None or photo is None:
            return None
        location = ImageLocation()
        location.photo = photo
        location.photoSize = size
        location.photoId = photo.id
        location.dc_id = getattr(photo, 'dc_id', 0)
        location.currentSize = int(getattr(size, 'size', 0) or 0)
        return location

    @staticmethod
    def getForPath(path):
        if path is None:
            return None
        location = ImageLocation()
        location.path = str(path)
        return location

    @staticmethod
    def getForUser(user, kind):
        if user is None or getattr(user, 'photo', None) is None or _is(user.photo, 'TL_userProfilePhotoEmpty'):
            return None
        location = ImageLocation()
        location.dc_id = getattr(user.photo, 'dc_id', 0)
        location.photoId = getattr(user.photo, 'photo_id', 0)
        location.peer_dialog = int(user.id)
        location.imageType = int(kind)
        return location

    @staticmethod
    def getForObject(size, value):
        if _is(value, 'Photo'):
            return ImageLocation.getForPhoto(size, value)
        if _is(value, 'Document'):
            return ImageLocation.getForDocument(size, value)
        return None

    @staticmethod
    def getForUserOrChat(value, kind):
        if _is(value, 'User'):
            return ImageLocation.getForUser(value, kind)
        return ImageLocation.getForChat(value, kind)

    @staticmethod
    def getForChat(chat, kind):
        if chat is None or getattr(chat, 'photo', None) is None or _is(chat.photo, 'TL_chatPhotoEmpty'):
            return None
        location = ImageLocation()
        location.dc_id = getattr(chat.photo, 'dc_id', 0)
        location.photoId = getattr(chat.photo, 'photo_id', 0)
        location.peer_dialog = -int(chat.id)
        location.imageType = int(kind)
        return location

    def getKey(self, *arguments):
        if self.path is not None:
            return self.path
        if self.document is not None:
            return '%d_%d' % (self.dc_id, self.document.id)
        if self.photoSize is not None and getattr(self.photoSize, 'location', None) is not None:
            return '%d_%d' % (self.photoSize.location.volume_id, self.photoSize.location.local_id)
        return '%d_%d' % (self.dc_id, self.photoId)

    def isEncrypted(self):
        return False

    def getSize(self):
        return self.currentSize


@java_class('org.telegram.messenger.ImageLoader')
class ImageLoader(JavaObject):
    _instance = None
    _instance_lock = threading.Lock()

    def __init__(self):
        self._memory = {}
        self._lock = threading.Lock()

    @staticmethod
    def getInstance():
        with ImageLoader._instance_lock:
            if ImageLoader._instance is None:
                ImageLoader._instance = ImageLoader()
            return ImageLoader._instance

    def putImageToCache(self, drawable, key, *arguments):
        with self._lock:
            self._memory[str(key)] = drawable

    def getImageFromMemory(self, *arguments):
        key = arguments[0] if arguments and isinstance(arguments[0], str) else (arguments[0].getKey() if arguments and hasattr(arguments[0], 'getKey') else None)
        with self._lock:
            return self._memory.get(str(key)) if key is not None else None

    def isInMemCache(self, key, animated=False):
        with self._lock:
            return str(key) in self._memory

    def removeImage(self, key):
        with self._lock:
            self._memory.pop(str(key), None)

    def clearMemory(self):
        with self._lock:
            self._memory.clear()

    @staticmethod
    def getStrippedPhotoBitmap(data, kind=None):
        from onegram.emulation import telegram_media_data
        from onegram.emulation.android_graphics_factory import BitmapFactory
        payload = bytes(bytearray(value & 0xff for value in data)) if isinstance(data, (list, tuple)) else bytes(data or b'')
        if len(payload) < 3:
            return None
        image = bytearray(telegram_media_data.STRIPPED_HEADER + payload[3:] + telegram_media_data.STRIPPED_FOOTER)
        image[164] = payload[1]
        image[166] = payload[2]
        return BitmapFactory.decodeByteArray(bytes(image), 0, len(image))

    @staticmethod
    def loadBitmap(path, uri, max_width, max_height, use_max_scale):
        from onegram.emulation.android_graphics_factory import BitmapFactory
        if path is None:
            path = uri.getPath() if uri is not None else None
        if path is None or not os.path.isfile(str(path)):
            return None
        path = str(path)
        options = BitmapFactory.Options()
        options.inJustDecodeBounds = True
        BitmapFactory.decodeFile(path, options)
        if options.outWidth <= 0 or options.outHeight <= 0:
            return None
        ratios = (options.outWidth / float(max_width), options.outHeight / float(max_height))
        scale = max(1.0, max(ratios) if use_max_scale else min(ratios))
        sample = 1
        while sample * 2 <= scale:
            sample *= 2
        options.inJustDecodeBounds = False
        options.inSampleSize = sample
        return BitmapFactory.decodeFile(path, options)

    @staticmethod
    def scaleAndSaveImage(bitmap, max_width, max_height, quality, cache, min_width=0, min_height=0):
        from onegram.emulation.android_graphics_bitmap import Bitmap
        from onegram.emulation.java_io import File, FileOutputStream
        if bitmap is None or not bitmap.getWidth() or not bitmap.getHeight():
            return None
        source_width, source_height = bitmap.getWidth(), bitmap.getHeight()
        scale = max(source_width / float(max_width), source_height / float(max_height))
        if min_width and min_height and (source_width < min_width or source_height < min_height):
            horizontal, vertical = source_width / float(min_width), source_height / float(min_height)
            if source_width < min_width and source_height > min_height:
                scale = horizontal
            elif source_width > min_width and source_height < min_height:
                scale = vertical
            else:
                scale = max(horizontal, vertical)
        enlarge = bool(min_width and min_height) and scale < 1
        width, height = source_width, source_height
        if scale > 1 or enlarge:
            width, height = max(1, int(source_width / scale)), max(1, int(source_height / scale))
        scaled = bitmap if (width, height) == (source_width, source_height) else Bitmap.createScaledBitmap(bitmap, width, height, True)
        containers = _containers()
        location = containers['TL_fileLocationToBeDeprecated']()
        location.volume_id = -2147483648
        location.dc_id = -2147483648
        location.local_id = -(uuid.uuid4().int & 0x3fffffff) - 1
        size = containers['TL_photoSize']()
        size.location = location
        size.w, size.h = width, height
        size.type = next((name for limit, name in ((100, 's'), (320, 'm'), (800, 'x'), (1280, 'y')) if width <= limit and height <= limit), 'w')
        directory = FileLoader.getDirectory(FileLoader.MEDIA_DIR_CACHE if cache else FileLoader.MEDIA_DIR_IMAGE)
        target = File(directory, FileLoader.getAttachFileName(size))
        stream = FileOutputStream(target)
        try:
            encoded = scaled.compress(Bitmap.CompressFormat.JPEG, int(quality), stream)
        finally:
            stream.close()
            if scaled is not bitmap:
                scaled.recycle()
        if not encoded:
            target.delete()
            return None
        size.size = int(target.length())
        return size


@java_class('org.telegram.messenger.MediaDataController')
class MediaDataController(_PerAccount):
    @staticmethod
    def calcHash(hash_value, identifier):
        hash_value = int(hash_value) & 0xffffffffffffffff
        hash_value ^= hash_value >> 21
        hash_value ^= (hash_value << 35) & 0xffffffffffffffff
        hash_value ^= hash_value >> 4
        from onegram.emulation.java_lang_core import wrap
        return wrap(hash_value + int(identifier), 64)

    @staticmethod
    def entitiesEqual(first, second):
        from onegram.jcollections import ArrayList
        if isinstance(first, (ArrayList, list)):
            if first.size() != second.size():
                return False
            return all(MediaDataController.entitiesEqual(first.get(index), second.get(index)) for index in range(first.size()))
        from onegram.emulation.android_text import TextUtils
        if type(first) is not type(second) or first.offset != second.offset or first.length != second.length or \
                not TextUtils.equals(first.url, second.url) or not TextUtils.equals(first.language, second.language):
            return False
        for name, field in (('TL_inputMessageEntityMentionName', 'user_id'), ('TL_messageEntityMentionName', 'user_id'),
                            ('TL_messageEntityCustomEmoji', 'document_id')):
            cls = tl.class_by_java_name(name)
            if cls is not None and isinstance(first, cls) and getattr(first, field) != getattr(second, field):
                return False
        return True

    TYPE_IMAGE = 0
    TYPE_MASK = 1
    TYPE_FAVE = 2
    TYPE_FEATURED = 3
    TYPE_EMOJI = 4
    TYPE_EMOJIPACKS = 5
    TYPE_FEATURED_EMOJIPACKS = 6
    TYPE_PREMIUM_STICKERS = 7
    TYPE_GREETINGS = 3

    def __init__(self, account):
        _PerAccount.__init__(self, account)
        self._sets = {}
        self._sets_by_name = {}
        self._lists = {}
        self._recent = {}
        self._reactions = []
        self._lock = threading.RLock()

    def _request(self, request, callback):
        from onegram.emulation.telegram_tgnet import ConnectionsManager
        return ConnectionsManager.getInstance(self.currentAccount).sendRequest(request, callback)

    def putStickerSet(self, stickerset, *arguments):
        if stickerset is None or getattr(stickerset, 'set', None) is None:
            return
        with self._lock:
            self._sets[int(stickerset.set.id)] = stickerset
            if getattr(stickerset.set, 'short_name', None):
                self._sets_by_name[stickerset.set.short_name.lower()] = stickerset

    def getStickerSetById(self, identifier):
        with self._lock:
            return self._sets.get(int(identifier))

    def getStickerSetByName(self, name):
        with self._lock:
            return self._sets_by_name.get(str(name).lower())

    def getStickerSet(self, input_set, *arguments):
        cached = None
        if hasattr(input_set, 'id') and getattr(input_set, 'id', 0):
            cached = self.getStickerSetById(input_set.id)
        elif getattr(input_set, 'short_name', None):
            cached = self.getStickerSetByName(input_set.short_name)
        if cached is not None:
            return cached
        callback = arguments[-1] if arguments and (callable(arguments[-1]) or hasattr(arguments[-1], 'run')) else None
        request = _containers()['TL_messages_getStickerSet'](stickerset=input_set, hash=0)
        context = scope.capture()

        def complete(response, error):
            if response is not None and _is(response, 'TL_messages_stickerSet'):
                self.putStickerSet(response)
                _notify(self.currentAccount, 'groupStickersDidLoad', response.set.id, response)
            if callback is not None:
                handler = getattr(callback, 'run', callback)
                context.run(handler, response if error is None else None)
        self._request(request, complete)
        return None

    def getStickerSets(self, kind):
        with self._lock:
            return ArrayList(self._lists.get(int(kind), []))

    def loadStickers(self, kind, cache, force, *arguments):
        containers = _containers()
        kind = int(kind)
        if kind == MediaDataController.TYPE_EMOJIPACKS:
            request = containers['TL_messages_getEmojiStickers'](hash=0)
        elif kind == MediaDataController.TYPE_MASK:
            request = containers['TL_messages_getMaskStickers'](hash=0)
        else:
            request = containers['TL_messages_getAllStickers'](hash=0)

        def complete(response, error):
            if response is None or not hasattr(response, 'sets'):
                return
            loaded = []
            pending = [len(response.sets)]
            if not response.sets:
                with self._lock:
                    self._lists[kind] = []
                _notify(self.currentAccount, 'stickersDidLoad', kind, True)
            for covered in response.sets:
                def got(full, covered=covered):
                    if full is not None:
                        loaded.append(full)
                    pending[0] -= 1
                    if pending[0] == 0:
                        with self._lock:
                            self._lists[kind] = loaded
                        _notify(self.currentAccount, 'stickersDidLoad', kind, True)
                existing = self.getStickerSetById(covered.id)
                if existing is not None:
                    got(existing)
                else:
                    self.getStickerSet(containers['TL_inputStickerSetID'](id=covered.id, access_hash=covered.access_hash), got)
        self._request(request, complete)

    def getRecentStickers(self, kind, *arguments):
        with self._lock:
            return ArrayList(self._recent.get(int(kind), []))

    def getRecentStickersNoCopy(self, kind):
        return self.getRecentStickers(kind)

    def loadRecents(self, kind, gif=False, cache=True, force=False):
        containers = _containers()
        kind = int(kind)
        if kind == MediaDataController.TYPE_FAVE:
            request = containers['TL_messages_getFavedStickers'](hash=0)
        elif gif:
            request = containers['TL_messages_getSavedGifs'](hash=0)
        else:
            request = containers['TL_messages_getRecentStickers'](hash=0, attached=kind == MediaDataController.TYPE_MASK)

        def complete(response, error):
            documents = list(getattr(response, 'stickers', None) or getattr(response, 'gifs', None) or ()) if response is not None else []
            with self._lock:
                self._recent[2 if gif else kind] = documents
            _notify(self.currentAccount, 'recentDocumentsDidLoad', bool(gif), kind)
        self._request(request, complete)

    def addRecentSticker(self, kind, parent, document, date, remove):
        containers = _containers()
        kind = int(kind)
        with self._lock:
            items = [item for item in self._recent.get(kind, []) if item.id != document.id]
            if not remove:
                items.insert(0, document)
            self._recent[kind] = items
        input_document = containers['TL_inputDocument'](id=document.id, access_hash=document.access_hash, file_reference=getattr(document, 'file_reference', b'') or b'')
        if kind == MediaDataController.TYPE_FAVE:
            request = containers['TL_messages_faveSticker'](id=input_document, unfave=bool(remove))
        else:
            request = containers['TL_messages_saveRecentSticker'](id=input_document, unsave=bool(remove), attached=kind == MediaDataController.TYPE_MASK)
        self._request(request, None)
        _notify(self.currentAccount, 'recentDocumentsDidLoad', False, kind)

    def isStickerInFavorites(self, document):
        with self._lock:
            return any(item.id == document.id for item in self._recent.get(MediaDataController.TYPE_FAVE, []))

    def getEnabledReactionsList(self):
        with self._lock:
            return ArrayList(self._reactions)

    def getReactionsList(self):
        return self.getEnabledReactionsList()

    def loadReactions(self, cache=False, *arguments):
        request = _containers()['TL_messages_getAvailableReactions'](hash=0)

        def complete(response, error):
            reactions = [item for item in getattr(response, 'reactions', None) or () if not getattr(item, 'inactive', False)]
            with self._lock:
                self._reactions = reactions
            _notify(self.currentAccount, 'reactionsDidLoad')
        self._request(request, complete)

    def getDoubleTapReaction(self):
        preferences = self._preferences()
        value = preferences.getString('reaction_on_double_tap', None)
        if value:
            return value
        with self._lock:
            return self._reactions[0].reaction if self._reactions else '❤'

    def setDoubleTapReaction(self, reaction):
        self._preferences().edit().putString('reaction_on_double_tap', str(reaction)).apply()

    def _preferences(self):
        from onegram.emulation.telegram_messages import MessagesController
        return MessagesController.getInstance(self.currentAccount).getMainSettings()

    def setPlaceholderImageByIndex(self, *arguments):
        self._placeholder = arguments

    def getEmojiAnimatedSticker(self, emoji):
        return None

    def getAllStickers(self):
        with self._lock:
            return HashMap({name: value for name, value in self._sets_by_name.items()})

    def checkStickers(self, kind):
        if int(kind) not in self._lists:
            self.loadStickers(kind, True, False)

    def checkReactions(self):
        if not self._reactions:
            self.loadReactions()


@java_class('org.telegram.messenger.MediaController$AudioInfo')
class AudioInfo(JavaObject):
    def __init__(self, title, performer, duration):
        self._title = title
        self._performer = performer
        self._duration = duration

    def getTitle(self):
        return self._title

    def getArtist(self):
        return self._performer

    def getAlbum(self):
        return None

    def getDuration(self):
        return int(self._duration * 1000)

    def getCover(self):
        return None

    def getSmallCover(self):
        return None


@java_class('org.telegram.messenger.MediaController')
class MediaController(JavaObject):
    _instance = None
    AudioInfo = AudioInfo

    @staticmethod
    def getInstance():
        if MediaController._instance is None:
            MediaController._instance = MediaController()
        return MediaController._instance

    @staticmethod
    def saveFile(path, context, kind, name, mime, on_saved=None, show_progress=True):
        import mimetypes
        import shutil
        from onegram.emulation.android_app import _call
        from onegram.emulation.android_os import Environment
        from onegram.emulation.android_provider_media import _publish_to_library
        from onegram.emulation.java_io import File
        from onegram.emulation.telegram_messenger import AndroidUtilities, Utilities
        from onegram.emulation.android_net import Uri
        if path is None or not os.path.isfile(str(path)):
            return
        source, kind = str(path), int(kind)
        mime = str(mime) if mime else mimetypes.guess_type(source)[0] or {0: 'image/jpeg', 1: 'video/mp4'}.get(kind, 'application/octet-stream')

        def save():
            if kind in (0, 1):
                if not _publish_to_library(source, mime if mime.startswith(('image/', 'video/')) else ('image/jpeg' if kind == 0 else 'video/mp4')):
                    sink.write(6, 'pysdk', 'The photo library is unavailable for ' + source)
                    return
                saved = File(source)
            else:
                directory = str(Environment.getExternalStoragePublicDirectory(
                    Environment.DIRECTORY_MUSIC if kind == 3 else Environment.DIRECTORY_DOWNLOADS).getAbsolutePath())
                os.makedirs(directory, exist_ok=True)
                stem, extension = os.path.splitext(os.path.basename(str(name or source)))
                target = os.path.join(directory, stem + extension)
                number = 1
                while os.path.exists(target):
                    target = os.path.join(directory, '%s (%d)%s' % (stem, number, extension))
                    number += 1
                shutil.copyfile(source, target)
                saved = File(target)
            if on_saved is not None:
                AndroidUtilities.runOnUIThread(lambda: _call(on_saved, 'run', Uri.fromFile(saved)))

        Utilities.globalQueue.postRunnable(save)

    def _player(self):
        if not telegram_core.available():
            return None
        return telegram_core.music_player()

    def getPlayingMessageObject(self):
        from onegram.emulation.telegram_messages import MessageObject
        player = self._player()
        item = player.send('item') if player is not None else None
        if item is None:
            return None
        key = objc.to_python(item.send('key'))
        peer = int(item.send('peerId')) if item.responds('peerId') else int(item.send('conversationId'))
        native = telegram_core.message(int(key), peer) if isinstance(key, int) else None
        message = telegram_bridge.message_from_native(native) if native is not None else None
        if message is None:
            return None
        return MessageObject(telegram_core.selected_account(), message)

    @signature(returns='java.util.ArrayList')
    def getPlaylist(self):
        from onegram.emulation.java_lang import UnsupportedOperationException
        player = self._player()
        if player is None or not player.responds('item') or player.send('item') is None:
            return ArrayList()
        raise UnsupportedOperationException('The native music playlist is an asynchronous signal and has no synchronous snapshot API')

    def isPlayingMessage(self, message_object):
        playing = self.getPlayingMessageObject()
        return playing is not None and message_object is not None and playing.getId() == message_object.getId() and playing.getDialogId() == message_object.getDialogId()

    def isMessagePaused(self):
        player = self._player()
        return bool(player.send('paused')) if player is not None else True

    def _control(self, selector):
        player = self._player()
        if player is None:
            return False
        from onegram.native import native_views
        native_views._main(lambda: player.send(selector))
        return True

    def playNextMessage(self):
        return self._control('controlNext')

    def playPreviousMessage(self):
        return self._control('controlPrevious')

    def pauseMessage(self, message_object=None):
        player = self._player()
        if player is not None:
            from onegram.native import native_views
            native_views._main(lambda: player.send('controlPause'))
            return True
        return False

    @signature('org.telegram.messenger.MessageObject', returns='boolean')
    def _play_message(self, message_object):
        return self.playMessage(message_object, False)

    @signature('org.telegram.messenger.MessageObject', 'boolean', returns='boolean')
    def _play_message_silent(self, message_object, silent):
        player = self._player()
        if player is not None and self.isPlayingMessage(message_object):
            from onegram import method_bridges
            from onegram.native import native_views
            if self.isMessagePaused() and ui_bridge.wants(ui_bridge.INTEREST_PLAYBACK):
                method_bridges.approve('playback', (message_object.getId(), telegram_core.peer_id_for_dialog(message_object.getDialogId())))
            native_views._main(lambda: player.send('controlPlay'))
            return True
        return False

    playMessage = variants(_play_message, _play_message_silent)

    @signature('org.telegram.messenger.MessageObject', returns='float')
    def getProgressMs(self, message_object):
        return float(message_object.audioProgressMs) if message_object is not None else 0.0

    def getAudioInfo(self):
        from onegram.emulation.telegram_audioinfo import AudioInfo as NativeAudioInfo
        player = self._player()
        item = player.send('item') if player is not None else None
        if item is None:
            return None
        title = objc.to_python(item.send('title')) if item.responds('title') else None
        performer = objc.to_python(item.send('performer')) if item.responds('performer') else None
        duration = float(player.send('duration')) if player.responds('duration') else 0.0
        return NativeAudioInfo(title, performer, duration)

    def getPlaybackSpeed(self, music=True):
        player = self._player()
        return float(player.send('rate')) if player is not None and player.responds('rate') else 1.0

    def seekToProgress(self, message_object, progress):
        player = self._player()
        if player is not None:
            from onegram.native import native_views
            native_views._main(lambda: player.send('controlSeekToPosition:', float(progress)))
            return True
        return False

    def cleanupPlayer(self, *arguments):
        self.pauseMessage()

    def isRecordingAudio(self):
        return False

    def canRecordAudio(self):
        return True


class _Controller(_PerAccount):
    pass


ui_bridge.register_interest_members(MediaController, ('playMessage',), ui_bridge.INTEREST_PLAYBACK)


@java_class('org.telegram.messenger.DownloadController')
class DownloadController(_Controller):
    AUTODOWNLOAD_TYPE_PHOTO = 1
    AUTODOWNLOAD_TYPE_AUDIO = 2
    AUTODOWNLOAD_TYPE_VIDEO = 4
    AUTODOWNLOAD_TYPE_DOCUMENT = 8

    def canDownloadMedia(self, *arguments):
        return True

    def getAutodownloadMask(self):
        return 15


@java_class('org.telegram.messenger.NotificationsController')
class NotificationsController(_Controller):
    SETTING_MUTE_HOUR = 0
    SETTING_MUTE_8_HOURS = 1
    SETTING_MUTE_2_DAYS = 2
    SETTING_MUTE_FOREVER = 3
    SETTING_MUTE_UNMUTE = 4
    SETTING_MUTE_CUSTOM = 5

    TYPE_PRIVATE = 1
    TYPE_GROUP = 0
    TYPE_CHANNEL = 2
    TYPE_STORIES = 3

    @staticmethod
    def _muted(mute_until):
        import time
        return mute_until > int(time.time())

    def isGlobalNotificationsEnabled(self, target, *arguments):
        if not telegram_core.available():
            return True
        host = telegram_core.host()
        target = int(target)
        if not arguments and 0 <= target <= 3:
            defaults = host.send('notificationDefaultsPeerIdForType:', target)
        elif target > 0:
            defaults = host.send('notificationDefaultsPeerIdForType:', NotificationsController.TYPE_PRIVATE)
        elif arguments and arguments[0] is not None:
            defaults = host.send('notificationDefaultsPeerIdForType:', NotificationsController.TYPE_CHANNEL if arguments[0] else NotificationsController.TYPE_GROUP)
        else:
            defaults = host.send('notificationDefaultsPeerIdForPeerId:', telegram_core.peer_id_for_dialog(target))
        return not NotificationsController._muted(int(host.send('notificationsMuteUntilForPeerId:', int(defaults))))

    def isDialogMuted(self, dialog_id, *arguments):
        if not telegram_core.available():
            return False
        host = telegram_core.host()
        peer = telegram_core.peer_id_for_dialog(int(dialog_id))
        mute_until = int(host.send('notificationsMuteUntilForPeerId:', int(peer)))
        if mute_until >= 0:
            return NotificationsController._muted(mute_until)
        return not self.isGlobalNotificationsEnabled(int(dialog_id))

    def setDialogNotificationsSettings(self, dialog_id, topic_id, setting):
        from onegram.emulation.telegram_messages import MessagesController
        containers = _containers()
        import time
        mute_until = {0: 3600, 1: 8 * 3600, 2: 2 * 86400, 3: 2147483647}.get(int(setting))
        settings = containers['TL_inputPeerNotifySettings']()
        settings.mute_until = 0 if mute_until is None else (mute_until if mute_until == 2147483647 else int(time.time()) + mute_until)
        request = containers['TL_account_updateNotifySettings'](peer=containers['TL_inputNotifyPeer'](peer=MessagesController.getInstance(self.currentAccount).getInputPeer(dialog_id)), settings=settings)
        from onegram.emulation.telegram_tgnet import ConnectionsManager
        ConnectionsManager.getInstance(self.currentAccount).sendRequest(request, None)

    def showNotifications(self):
        if telegram_core.available():
            telegram_core.host().send('refreshNotifications')

    @signature('java.util.ArrayList', 'boolean', 'boolean', 'java.util.concurrent.CountDownLatch', returns='void')
    def processNewMessages(self, message_objects, is_last, is_fcm, count_down_latch):
        from onegram.native import native_views
        try:
            if not telegram_core.available():
                return
            for message_object in list(message_objects or ()):
                peer = telegram_core.peer_id_for_dialog(message_object.getDialogId())
                native = telegram_core.message(message_object.getId(), peer)
                if native is not None:
                    native_views._main(lambda native=native, peer=peer: objc.ObjCClass('TGInterfaceManager').send('instance').send('displayBannerIfNeeded:conversationId:', native, peer))
        finally:
            if count_down_latch is not None:
                count_down_latch.countDown()


ui_bridge.register_interest_members(NotificationsController, ('processNewMessages',), ui_bridge.INTEREST_NOTIFICATIONS)


@java_class('org.telegram.messenger.LocationController')
class LocationController(_Controller):
    def isSharingLocation(self, dialog_id, *arguments):
        return False


@java_class('org.telegram.messenger.SecretChatHelper')
class SecretChatHelper(_Controller):
    pass


@java_class('org.telegram.messenger.LiteMode')
class LiteMode(JavaObject):
    FLAG_ANIMATED_STICKERS_KEYBOARD = 1
    FLAG_ANIMATED_STICKERS_CHAT = 2
    FLAG_ANIMATED_EMOJI_KEYBOARD_PREMIUM = 4
    FLAG_ANIMATED_EMOJI_KEYBOARD_NOT_PREMIUM = 16384
    FLAG_ANIMATED_EMOJI_KEYBOARD = 16388
    FLAG_ANIMATED_EMOJI_REACTIONS_PREMIUM = 8
    FLAG_ANIMATED_EMOJI_REACTIONS_NOT_PREMIUM = 8192
    FLAG_ANIMATED_EMOJI_REACTIONS = 8200
    FLAG_ANIMATED_EMOJI_CHAT_PREMIUM = 16
    FLAG_ANIMATED_EMOJI_CHAT_NOT_PREMIUM = 4096
    FLAG_ANIMATED_EMOJI_CHAT = 4112
    FLAG_CHAT_BACKGROUND = 32
    FLAG_CHAT_FORUM_TWOCOLUMN = 64
    FLAG_CHAT_SPOILER = 128
    FLAG_CHAT_BLUR = 256
    FLAG_CHAT_SCALE = 32768
    FLAG_CALLS_ANIMATIONS = 512
    FLAG_AUTOPLAY_VIDEOS = 1024
    FLAG_AUTOPLAY_GIFS = 2048
    FLAG_ALL = 65535
    _instance = None

    @staticmethod
    def instance():
        if LiteMode._instance is None:
            LiteMode._instance = LiteMode()
        return LiteMode._instance

    @staticmethod
    def _preferences():
        from onegram.emulation import telegram_core as core
        return core.application_context().getSharedPreferences('mainconfig', 0)

    @staticmethod
    def getValue(*arguments):
        return LiteMode._preferences().getInt('lite_mode2', LiteMode.FLAG_ALL)

    @staticmethod
    def isEnabled(flag):
        return (LiteMode.getValue() & int(flag)) != 0

    @staticmethod
    def isEnabledSetting(flag):
        return LiteMode.isEnabled(flag)

    @staticmethod
    def toggleFlag(flag, *arguments):
        value = LiteMode.getValue() ^ int(flag)
        LiteMode._preferences().edit().putInt('lite_mode2', value).apply()

    @staticmethod
    def isPowerSaverApplied():
        from onegram.native import native_views
        if not native_views.available():
            return False
        info = objc.ObjCClass('NSProcessInfo').send('processInfo')
        return bool(info.send('isLowPowerModeEnabled')) if info.responds('isLowPowerModeEnabled') else False


@java_class('org.telegram.messenger.Emoji')
class Emoji(JavaObject):
    @staticmethod
    def replaceEmoji(text, *arguments):
        return text

    @staticmethod
    def isValidEmoji(text):
        import unicodedata
        return bool(text) and all(unicodedata.category(character) in ('So', 'Sk', 'Mn', 'Cf') or character in '‍️' for character in str(text))

    @staticmethod
    def fixEmoji(text):
        return text

    @staticmethod
    def getEmojiDrawable(emoji):
        if not emoji:
            return None
        return _EmojiDrawable(str(emoji))


@java_class('org.telegram.messenger.browser.Browser')
class Browser(JavaObject):
    @staticmethod
    def openUrl(context, url, *arguments):
        target = url.toString() if hasattr(url, 'toString') and not isinstance(url, str) else str(url)
        previous = getattr(_native_browser_call, 'active', False)
        _native_browser_call.active = True
        try:
            if not telegram_core.open_url(target):
                sink.write(5, 'pysdk', 'Unable to open %s' % target)
        finally:
            _native_browser_call.active = previous

    @staticmethod
    def openInTelegramBrowser(context, url, progress=None):
        return bool(telegram_core.open_url(str(url)))

    @staticmethod
    def openInExternalBrowser(context, url, *arguments):
        from onegram.native import uikit
        uikit.open_url(str(url))

    @staticmethod
    def openAsInternalIntent(context, url, *arguments):
        Browser.openUrl(context, url)

    @staticmethod
    def isInternalUrl(url, *arguments):
        text = str(url).lower()
        return text.startswith('tg:') or '//t.me/' in text or '//telegram.me/' in text or '//telegram.dog/' in text

    @staticmethod
    def isTelegraphUrl(url, *arguments):
        text = str(url).lower()
        return '//telegra.ph/' in text or '//te.legra.ph/' in text or '//graph.org/' in text


ui_bridge.register_interest_class(Browser, ui_bridge.INTEREST_BROWSER)



class _EmojiDrawable(Drawable):
    def __init__(self, emoji):
        Drawable.__init__(self)
        self._emoji = emoji
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG)

    def getIntrinsicWidth(self):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        return AndroidUtilities.dp(20)

    def getIntrinsicHeight(self):
        return self.getIntrinsicWidth()

    def draw(self, canvas):
        bounds = self.getBounds()
        size = min(bounds.width(), bounds.height()) or self.getIntrinsicWidth()
        self._paint.setTextSize(size * 0.85)
        width = self._paint.measureText(self._emoji)
        metrics = self._paint.getFontMetrics()
        baseline = bounds.top + (bounds.height() - (metrics.descent - metrics.ascent)) / 2.0 - metrics.ascent
        canvas.drawText(self._emoji, bounds.left + (bounds.width() - width) / 2.0, baseline, self._paint)




@java_class('org.telegram.messenger.VideoEditedInfo')
class VideoEditedInfo(JavaObject):
    __java_instance_fields__ = {
        'startTime': 'long', 'endTime': 'long', 'start': 'float', 'end': 'float',
        'rotationValue': 'int', 'originalWidth': 'int', 'originalHeight': 'int',
        'resultWidth': 'int', 'resultHeight': 'int', 'originalDuration': 'long',
        'estimatedDuration': 'long', 'estimatedSize': 'long', 'bitrate': 'int',
        'framerate': 'int', 'roundVideo': 'boolean', 'muted': 'boolean',
        'originalPath': 'java.lang.String',
    }

    def __init__(self):
        self.startTime = -1
        self.endTime = -1
        self.start = 0.0
        self.end = 1.0
        self.rotationValue = 0
        self.originalWidth = 0
        self.originalHeight = 0
        self.resultWidth = 0
        self.resultHeight = 0
        self.originalDuration = 0
        self.estimatedDuration = 0
        self.estimatedSize = 0
        self.bitrate = 0
        self.framerate = 30
        self.roundVideo = False
        self.muted = False
        self.originalPath = None
        self.avatarStartTime = -1
        self.cropState = None
        self.filterState = None

    def needConvert(self):
        return bool(self.roundVideo or self.muted or self.cropState is not None or self.filterState is not None or
                    self.startTime >= 0 or self.endTime >= 0 or self.start > 0.0 or self.end < 1.0 or self.rotationValue or
                    (self.resultWidth and self.resultWidth != self.originalWidth) or
                    (self.resultHeight and self.resultHeight != self.originalHeight))



@java_class('org.telegram.messenger.browser.Browser$Progress')
class BrowserProgress(JavaObject):
    def __init__(self, *args):
        self._progress = 0.0
        self._cancelled = False
        self._callback = None

    def setProgress(self, progress):
        self._progress = max(0.0, min(1.0, float(progress)))
        if self._callback is not None:
            from onegram.emulation.android_app import _call
            _call(self._callback, 'onProgress', self._progress)

    def getProgress(self):
        return self._progress

    def setOnProgressChangedListener(self, callback):
        self._callback = callback

    def cancel(self):
        self._cancelled = True

    def isCancelled(self):
        return self._cancelled
