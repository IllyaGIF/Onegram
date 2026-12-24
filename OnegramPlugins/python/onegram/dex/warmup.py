import collections
import queue
import threading
import time
import weakref

from onegram.dex import opcodes


_jobs = queue.Queue(maxsize=256)
_lock = threading.Lock()
_compile_lock = threading.RLock()
_worker = None
_compiled = weakref.WeakSet()
_counts = weakref.WeakKeyDictionary()
_INVOKES = frozenset((0x6e, 0x6f, 0x70, 0x71, 0x72, 0x74, 0x75, 0x76, 0x77, 0x78))


def _methods(callback_type):
    for cls in callback_type.__mro__:
        dex = cls.__dict__.get('__dex_class__')
        if dex is None:
            continue
        for name in ('beforeHookedMethod', 'afterHookedMethod', 'replaceHookedMethod'):
            for method in dex.methods_by_name.get(name, ()):
                if method.code is not None:
                    yield method


def _dependencies(method):
    code = method.code
    linker = method.owner.linker
    for instruction in opcodes.decode(code.insns):
        if instruction.op not in _INVOKES:
            continue
        reference = code.dex.method(instruction.b)
        owner = linker.classes.get(reference.class_type)
        if owner is None:
            continue
        target = owner.methods.get(reference.key)
        if target is not None and target.code is not None:
            yield target


def _prepare(callback_type, limit=96, valid=None, record=None, cap=None):
    pending = collections.deque((method, 0) for method in _methods(callback_type))
    visited = set()
    prepared = 0
    while pending and len(visited) < 96 and prepared < limit:
        if valid is not None and not valid():
            break
        method, depth = pending.popleft()
        if method in visited:
            continue
        visited.add(method)
        with _compile_lock:
            if method not in _compiled:
                if record is not None:
                    generation = record.thread_generation
                    previous_generation, used = _counts.get(record, (None, 0))
                    if previous_generation is not generation:
                        used = 0
                    if used >= cap or (valid is not None and not valid()):
                        break
                try:
                    method.compile()
                except Exception:
                    continue
                _compiled.add(method)
                prepared += 1
                if record is not None:
                    _counts[record] = (generation, used + 1)
        if depth < 6:
            try:
                pending.extend((target, depth + 1) for target in _dependencies(method) if target not in visited)
            except Exception:
                continue
    return prepared


def _run():
    while True:
        record, generation, callback_types = _jobs.get()
        try:
            started = time.monotonic()
            prepared = 0
            valid = lambda: record.thread_generation is generation and record.state == 'loaded' and not record.quarantined
            for callback_type in callback_types:
                if not valid():
                    break
                count = _prepare(callback_type, 96, valid, record, 192)
                prepared += count
            if prepared:
                record.logger.debug('DEX hook warmup compiled %d methods in %d ms', prepared, int((time.monotonic() - started) * 1000))
        except Exception as error:
            record.logger.warning('DEX warmup failed: %s', error)
        finally:
            _jobs.task_done()


def prepare_critical(record, callback):
    generation = record.thread_generation
    valid = lambda: record.thread_generation is generation and record.state == 'loaded' and not record.quarantined
    if not valid():
        return
    started = time.monotonic()
    count = _prepare(type(callback), 96, valid, record, 320)
    if count:
        record.logger.debug('DEX draw hook prepared %d methods in %d ms', count, int((time.monotonic() - started) * 1000))


def schedule(record, callbacks):
    global _worker
    types = []
    seen = set()
    for callback in callbacks:
        callback_type = type(callback)
        if callback_type in seen or not any(True for _ in _methods(callback_type)):
            continue
        seen.add(callback_type)
        types.append(callback_type)
    if not types:
        return
    try:
        _jobs.put_nowait((record, record.thread_generation, tuple(types)))
    except queue.Full:
        return
    with _lock:
        if _worker is None or not _worker.is_alive():
            _worker = threading.Thread(target=_run, name='OnegramDexWarmup', daemon=True)
            _worker.start()
