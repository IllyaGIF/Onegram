import atexit
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import stat
import time

DIGEST_CACHE = Path(__file__).resolve().parents[1] / 'generated' / 'artifact-digests.json'
DIGEST_SETTLE_NANOSECONDS = 2000000000
PARALLEL_FILES = 32
digest_cache = None
digest_updates = {}


def read_digest_cache():
    try:
        saved = json.loads(DIGEST_CACHE.read_text())
    except (OSError, ValueError):
        return {}
    return saved if isinstance(saved, dict) else {}


def save_digest_cache():
    if not digest_updates:
        return
    saved = read_digest_cache()
    saved.update(digest_updates)
    saved = {key: value for key, value in saved.items() if os.path.exists(key)}
    DIGEST_CACHE.parent.mkdir(parents=True, exist_ok=True)
    temporary = DIGEST_CACHE.with_name(DIGEST_CACHE.name + '.' + str(os.getpid()) + '.tmp')
    temporary.write_text(json.dumps(saved, sort_keys=True) + '\n')
    temporary.replace(DIGEST_CACHE)


def loaded_digest_cache():
    global digest_cache
    if digest_cache is None:
        digest_cache = read_digest_cache()
        atexit.register(save_digest_cache)
    return digest_cache


def content_digest(path, status):
    key = os.path.abspath(path)
    identity = [status.st_ino, status.st_size, status.st_mtime_ns, status.st_ctime_ns]
    saved = loaded_digest_cache().get(key)
    if isinstance(saved, list) and len(saved) == 2 and saved[0] == identity:
        return bytes.fromhex(saved[1])
    content = hashlib.sha256()
    with path.open('rb') as source:
        for block in iter(lambda: source.read(1024 * 1024), b''):
            content.update(block)
    if time.time_ns() - max(status.st_mtime_ns, status.st_ctime_ns) > DIGEST_SETTLE_NANOSECONDS:
        digest_cache[key] = digest_updates[key] = [identity, content.hexdigest()]
    return content.digest()


def fingerprint(paths, values=()):
    digest = hashlib.sha256(json.dumps(values, sort_keys=True).encode())
    parts = []
    def visit(path, relative, parents):
        parts.append(str(relative).encode() + b'\0')
        status = path.stat()
        parts.append(str(stat.S_IMODE(status.st_mode)).encode())
        if stat.S_ISDIR(status.st_mode):
            resolved = path.resolve()
            if resolved in parents:
                raise ValueError('Cyclic artifact directory: ' + str(path))
            parts.append(b'd\0')
            for child in sorted(path.iterdir()):
                visit(child, relative / child.name, parents | {resolved})
        else:
            parts.append(b'f\0')
            parts.append((path, status))
    for original in paths:
        path = Path(original)
        parts.append(str(path).encode() + b'\0')
        visit(path, Path('.'), set())
    files = [part for part in parts if isinstance(part, tuple)]
    loaded_digest_cache()
    if len(files) < PARALLEL_FILES:
        contents = [content_digest(*file) for file in files]
    else:
        with ThreadPoolExecutor(min(16, os.cpu_count() or 4)) as executor:
            contents = list(executor.map(lambda file: content_digest(*file), files))
    contents = iter(contents)
    for part in parts:
        digest.update(next(contents) if isinstance(part, tuple) else part)
    return digest.hexdigest()


def cache_matches(stamp, signature, outputs):
    try:
        saved = json.loads(Path(stamp).read_text())
        return saved['signature'] == signature and saved['outputs'] == fingerprint(outputs)
    except (OSError, ValueError, KeyError):
        return False


def cache_record(stamp, signature, outputs):
    cache_store(stamp, signature, fingerprint(outputs))


def cache_store(stamp, signature, outputs):
    stamp = Path(stamp)
    stamp.parent.mkdir(parents=True, exist_ok=True)
    contents = json.dumps({'signature': signature, 'outputs': outputs}, sort_keys=True)
    temporary = stamp.with_suffix(stamp.suffix + '.tmp')
    temporary.write_text(contents + '\n')
    temporary.replace(stamp)
