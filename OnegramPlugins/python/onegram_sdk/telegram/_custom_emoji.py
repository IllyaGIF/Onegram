import concurrent.futures
import os
import threading
import time

from onegram import accounts as _accounts, scope
from onegram_sdk import _core, storage


MAX_EMOJI_BYTES = 4 * 1024 * 1024
RETRY_SECONDS = 60
_FORMATS = {'application/x-tgsticker': 'tgs', 'video/webm': 'webm',
            'image/webp': 'webp', 'image/png': 'png', 'image/jpeg': 'jpg'}
_lock = threading.RLock()
_pending = {}
_queues = {}
_workers = set()
_failed = {}
_ready = {}
_downloads = threading.BoundedSemaphore(2)
_executor = concurrent.futures.ThreadPoolExecutor(max_workers=2, thread_name_prefix='onegram-emoji')


def _identity(document_id, account):
    from onegram_sdk import telegram
    identifier = int(document_id)
    if isinstance(document_id, bool) or identifier <= 0 or identifier > 9223372036854775807:
        raise ValueError('Custom emoji document ID must be a positive signed 64-bit integer')
    index = telegram._account(account)
    user = int(_accounts.client_user_id(index) or 0)
    record = _core.current_plugin()
    return (record, index, user, identifier)


def _file(identity, extension):
    _, index, user, identifier = identity
    return storage.files.path('telegram-custom-emoji/%s-%s/%s.%s' %
                              (index, user, identifier, extension))


def _cached(identity):
    with _lock:
        entry = _ready.get(identity)
    if entry is not None:
        path, extension = entry
        if os.path.isfile(path) and 0 < os.path.getsize(path) <= MAX_EMOJI_BYTES:
            return path, extension
    for extension in _FORMATS.values():
        path = _file(identity, extension)
        if os.path.isfile(path) and 0 < os.path.getsize(path) <= MAX_EMOJI_BYTES:
            with _lock:
                _ready[identity] = (path, extension)
            return path, extension
    return None


def cached_custom_emoji_file(document_id, *, account=None):
    return _cached(_identity(document_id, account))


def _finish(identity, result=None, error=None):
    from onegram_sdk import telegram
    with _lock:
        tasks = _pending.pop(identity, ())
        if error is not None:
            _failed[identity] = time.monotonic() + RETRY_SECONDS
        elif result is not None:
            _ready[identity] = result
            _failed.pop(identity, None)
    for task in tasks:
        telegram._settle(task, result=result, error=error)


def _drain(bucket, record):
    with scope.plugin(record), scope.account(bucket[1]):
        _drain_scoped(bucket)


def _drain_scoped(bucket):
    from onegram_sdk import telegram
    while True:
        with _lock:
            queue = _queues.get(bucket, [])
            batch = queue[:100]
            del queue[:len(batch)]
            if not batch:
                _queues.pop(bucket, None)
                _workers.discard(bucket)
                return
        try:
            with _downloads:
                response = telegram.call(telegram.TLRPC.TL_messages_getCustomEmojiDocuments(
                    document_id=[item[3] for item in batch]), account=bucket[1]).result(timeout=30)
            documents = {int(document.id): document for document in response}
        except Exception as error:
            for identity in batch:
                _finish(identity, error=error)
            continue
        for identity in batch:
            try:
                document = documents.get(identity[3])
                if document is None:
                    raise _core.SDKError('Telegram custom emoji document is missing')
                extension = _FORMATS.get(str(getattr(document, 'mime_type', '')).lower())
                size = int(getattr(document, 'size', 0) or 0)
                if extension is None or size <= 0 or size > MAX_EMOJI_BYTES:
                    raise _core.SDKError('Unsupported custom emoji format or size')
                cached = _cached(identity)
                if cached is not None:
                    _finish(identity, result=cached)
                    continue
                destination = _file(identity, extension)
                temporary = destination + '.partial'
                with _downloads:
                    try:
                        telegram.download(document, temporary, account=bucket[1]).result(timeout=90)
                        length = os.path.getsize(temporary)
                        if length <= 0 or length > MAX_EMOJI_BYTES:
                            raise _core.SDKError('Downloaded custom emoji exceeds size limit')
                        os.replace(temporary, destination)
                    finally:
                        if os.path.exists(temporary):
                            os.unlink(temporary)
                _finish(identity, result=(destination, extension))
            except Exception as error:
                _finish(identity, error=error)


def custom_emoji_file(document_id, *, account=None):
    from onegram_sdk import telegram
    identity = _identity(document_id, account)
    task = telegram._new_task()
    cached = _cached(identity)
    if cached is not None:
        telegram._settle(task, result=cached)
        return task
    with _lock:
        if _failed.get(identity, 0) > time.monotonic():
            telegram._settle(task, error=_core.SDKError('Custom emoji retry is temporarily limited'))
            return task
        waiting = _pending.get(identity)
        if waiting is not None:
            waiting.append(task)
            return task
        _pending[identity] = [task]
        bucket = identity[:3]
        _queues.setdefault(bucket, []).append(identity)
        if bucket not in _workers:
            _workers.add(bucket)
            _executor.submit(_drain, bucket, identity[0])
    return task
