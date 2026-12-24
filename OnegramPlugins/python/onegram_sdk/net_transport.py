import base64
import hashlib
import heapq
import itertools
import json
import math
import mimetypes
import os
import secrets
import socket
import ssl
import tempfile
import threading
import time
import weakref
from urllib.parse import urljoin, urlsplit

from onegram import lifecycle, paths, scope
from onegram_sdk import _core
from onegram_sdk._core import SDKError, Task


_HOST_LOCK = threading.Lock()
_HOST_SEMAPHORES = {}
_ACTIVE_LOCK = threading.Lock()
_ACTIVE = weakref.WeakKeyDictionary()
_CACHE_LOCK = threading.RLock()
_CACHE_LIMIT = 16 * 1024 * 1024
_CACHE_ENTRY_LIMIT = 2 * 1024 * 1024
_HOST_PARALLEL = 2
_BODY_DEADLINE_MINIMUM = 30.0
_BODY_DEADLINE_FACTOR = 4.0


def _abort(response):
    raw = getattr(response, 'raw', None)
    connection = getattr(raw, 'connection', None)
    sock = getattr(connection, 'sock', None)
    if sock is not None:
        try:
            sock.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
    response.close()


class _Expiry:
    def __init__(self, response):
        self.response = response
        self.fired = False
        self.cancelled = False


class _ExpiryScheduler:
    def __init__(self):
        self._condition = threading.Condition()
        self._heap = []
        self._order = itertools.count()
        self._thread = None

    def schedule(self, seconds, response):
        expiry = _Expiry(response)
        with self._condition:
            heapq.heappush(self._heap, (time.monotonic() + seconds, next(self._order), expiry))
            if self._thread is None:
                self._thread = threading.Thread(target=self._run, name='onegram-net-deadlines', daemon=True)
                self._thread.start()
            self._condition.notify()
        return expiry

    def cancel(self, expiry):
        with self._condition:
            expiry.cancelled = True
            expiry.response = None

    def _run(self):
        while True:
            with self._condition:
                while not self._heap or self._heap[0][2].cancelled or self._heap[0][0] > time.monotonic():
                    if self._heap and self._heap[0][2].cancelled:
                        heapq.heappop(self._heap)
                        continue
                    self._condition.wait(self._heap[0][0] - time.monotonic() if self._heap else None)
                _, _, expiry = heapq.heappop(self._heap)
                response = expiry.response
                expiry.fired = True
                expiry.response = None
            if response is not None:
                try:
                    _abort(response)
                except Exception:
                    pass


_EXPIRIES = _ExpiryScheduler()


def _body_deadline(timeout):
    read = timeout[1] if isinstance(timeout, (tuple, list)) else timeout
    return max(_BODY_DEADLINE_MINIMUM, float(read) * _BODY_DEADLINE_FACTOR)


class Cancelled(SDKError):
    pass


class NetworkTask(Task):
    def __init__(self):
        super().__init__(_core.current_plugin(), lifecycle.capture(), scope.capture())
        self._cancelled = threading.Event()
        self._lock = threading.Lock()
        self._response = None

    def check(self):
        if self._cancelled.is_set() or not lifecycle.active(self._token):
            raise Cancelled('Network operation cancelled')

    def cancelled(self):
        return self._cancelled.is_set() or super().cancelled()

    def bind(self, response):
        with self._lock:
            self._response = response
            cancelled = self._cancelled.is_set()
        if cancelled:
            _abort(response)
            self.check()

    def unbind(self, response):
        with self._lock:
            if self._response is response:
                self._response = None

    def cancel(self):
        if self.done() or self._cancelled.is_set():
            return False
        self._cancelled.set()
        with self._lock:
            response = self._response
        if response is not None:
            _abort(response)
        self._future.cancel()
        return True

    def wait(self, seconds):
        if self._cancelled.wait(seconds):
            self.check()


def _cancel_all(record):
    with _ACTIVE_LOCK:
        tasks = list(_ACTIVE.pop(record, ()))
    for task in tasks:
        task.cancel()


def run(operation):
    task = NetworkTask()
    with _ACTIVE_LOCK:
        tasks = _ACTIVE.get(task._record)
        if tasks is None:
            tasks = weakref.WeakSet()
            _ACTIVE[task._record] = tasks
            task._record.add_cleanup(lambda record=task._record: _cancel_all(record))
        tasks.add(task)
    _core._io_executor().submit(task._context.copy().run, task._finish, operation, (task,), {},
                             _core._background_runner(task))
    return task


def hostname(url):
    parsed = urlsplit(url)
    if parsed.scheme not in ('http', 'https') or not parsed.hostname:
        raise ValueError('HTTP URL must use http:// or https:// with a hostname')
    if parsed.username is not None or parsed.password is not None:
        raise ValueError('HTTP URL credentials must be supplied as headers')
    try:
        port = parsed.port
    except ValueError as error:
        raise ValueError('Invalid HTTP URL port') from error
    return parsed.hostname.lower(), port


def acquire(url, task):
    host, _ = hostname(url)
    with _HOST_LOCK:
        semaphore = _HOST_SEMAPHORES.setdefault(host, threading.BoundedSemaphore(_HOST_PARALLEL))
    while True:
        task.check()
        if semaphore.acquire(timeout=0.1):
            try:
                task.check()
            except BaseException:
                semaphore.release()
                raise
            return semaphore


def cache_key(url, params, headers):
    from onegram import accounts
    record = _core.current_plugin()
    account = scope.current_account()
    if account is None:
        account = accounts.selected_account()
    material = json.dumps((record.id, account, url, params,
                           sorted((str(k).lower(), str(v)) for k, v in (headers or {}).items()
                                  if str(k).lower() != 'if-none-match')),
                          sort_keys=True, separators=(',', ':'), default=str).encode('utf-8')
    return hashlib.sha256(material).hexdigest(), hashlib.sha256(record.id.encode('utf-8')).hexdigest()


def _cache_path(key, namespace):
    return os.path.join(paths.get('cache'), 'onegram-http', namespace, key + '.json')


def cache_get(key, namespace):
    name = _cache_path(key, namespace)
    with _CACHE_LOCK:
        try:
            if os.path.getsize(name) > _CACHE_ENTRY_LIMIT * 2:
                return None
            with open(name, 'rb') as stream:
                entry = json.load(stream)
            content = base64.b64decode(entry['body'], validate=True)
            if len(content) > _CACHE_ENTRY_LIMIT or not entry['etag']:
                return None
            os.utime(name, None)
            return entry['etag'], entry['headers'], content, entry['url'], entry.get('encoding', 'utf-8')
        except (OSError, ValueError, KeyError, TypeError):
            return None


def cache_put(key, namespace, etag, response):
    content = response.content
    if not etag or len(content) > _CACHE_ENTRY_LIMIT:
        return
    name = _cache_path(key, namespace)
    directory = os.path.dirname(name)
    entry = {'etag': etag, 'headers': response.headers, 'body': base64.b64encode(content).decode('ascii'),
             'url': response.url, 'encoding': response.encoding}
    with _CACHE_LOCK:
        os.makedirs(directory, mode=0o700, exist_ok=True)
        temporary = None
        try:
            with tempfile.NamedTemporaryFile(dir=directory, delete=False) as output:
                temporary = output.name
                os.chmod(temporary, 0o600)
                output.write(json.dumps(entry, separators=(',', ':')).encode('utf-8'))
            os.replace(temporary, name)
            temporary = None
            files = sorted((item for item in os.scandir(directory) if item.is_file() and item.name.endswith('.json')),
                           key=lambda item: item.stat().st_mtime, reverse=True)
            total = 0
            for item in files:
                total += item.stat().st_size
                if total > _CACHE_LIMIT:
                    os.unlink(item.path)
        finally:
            if temporary is not None and os.path.exists(temporary):
                os.unlink(temporary)


def _part_name(value):
    value = str(value)
    if '\r' in value or '\n' in value or '"' in value:
        raise ValueError('Multipart field names and filenames cannot contain line breaks or quotes')
    return value


def _file_signature(value):
    return value.st_dev, value.st_ino, value.st_size, value.st_mtime_ns


class MultipartBody:
    def __init__(self, fields, files, task, chunk_size=64 * 1024, progress=None):
        self.boundary = 'onegram-' + secrets.token_hex(16)
        self.content_type = 'multipart/form-data; boundary=' + self.boundary
        self._parts = []
        self._task = task
        self._chunk_size = chunk_size
        self._progress = progress
        total = 0
        for name, value in (fields or {}).items():
            header = ('--%s\r\nContent-Disposition: form-data; name="%s"\r\n\r\n' %
                      (self.boundary, _part_name(name))).encode('utf-8')
            data = str(value).encode('utf-8')
            self._parts.append((header, data, None, None))
            total += len(header) + len(data) + 2
        for name, value in (files or {}).items():
            if isinstance(value, tuple):
                filename, filename_path = value[:2]
                content_type = value[2] if len(value) > 2 else None
            else:
                filename_path = os.fspath(value)
                filename = os.path.basename(filename_path)
                content_type = None
            path = os.fspath(filename_path)
            if not os.path.isfile(path):
                raise FileNotFoundError(path)
            mime = _part_name(content_type or mimetypes.guess_type(str(filename))[0] or 'application/octet-stream')
            header = ('--%s\r\nContent-Disposition: form-data; name="%s"; filename="%s"\r\n'
                      'Content-Type: %s\r\n\r\n' %
                      (self.boundary, _part_name(name), _part_name(filename), mime)).encode('utf-8')
            signature = _file_signature(os.stat(path))
            self._parts.append((header, None, path, signature))
            total += len(header) + signature[2] + 2
        self._end = ('--%s--\r\n' % self.boundary).encode('ascii')
        self.length = total + len(self._end)

    def __len__(self):
        return self.length

    def __iter__(self):
        sent = 0
        for header, data, path, signature in self._parts:
            self._task.check()
            yield header
            sent += len(header)
            if path is None:
                yield data
                sent += len(data)
            else:
                with open(path, 'rb') as stream:
                    if _file_signature(os.fstat(stream.fileno())) != signature:
                        raise SDKError('Multipart source file changed during upload')
                    remaining = signature[2]
                    while remaining:
                        self._task.check()
                        chunk = stream.read(min(self._chunk_size, remaining))
                        if not chunk:
                            raise SDKError('Multipart source file changed during upload')
                        yield chunk
                        sent += len(chunk)
                        remaining -= len(chunk)
                        if self._progress is not None:
                            self._progress(sent, self.length)
                    if _file_signature(os.fstat(stream.fileno())) != signature:
                        raise SDKError('Multipart source file changed during upload')
            yield b'\r\n'
            sent += 2
        self._task.check()
        yield self._end
        if self._progress is not None:
            self._progress(self.length, self.length)


class Response:
    def __init__(self, response, content=None):
        self.status = int(response.status_code)
        self.headers = dict(response.headers)
        self.content = bytes(response.content if content is None else content)
        self.url = str(response.url)
        self.encoding = response.encoding or 'utf-8'
        self.not_modified = False
        self.from_cache = False

    @classmethod
    def cached(cls, entry, headers):
        etag, cached_headers, content, url, encoding = entry
        result = cls.__new__(cls)
        result.status = 200
        result.headers = dict(cached_headers)
        result.headers.update(headers)
        result.content = content
        result.url = url
        result.encoding = encoding
        result.not_modified = True
        result.from_cache = True
        return result

    @property
    def text(self):
        try:
            return self.content.decode(self.encoding, 'replace')
        except LookupError:
            return self.content.decode('utf-8', 'replace')

    def json(self):
        return json.loads(self.text)


def _header(headers, name):
    return next((value for key, value in headers.items() if key.lower() == name.lower()), None)


def _timeout(value):
    if isinstance(value, (tuple, list)):
        if len(value) != 2 or any(not math.isfinite(float(item)) or float(item) <= 0 for item in value):
            raise ValueError('Connect and read timeouts must be positive')
    elif not math.isfinite(float(value)) or float(value) <= 0:
        raise ValueError('HTTP timeout must be positive')
    return value


def _verify(url, library, override):
    if override is False:
        raise ValueError('Disabling TLS certificate validation is not supported')
    if urlsplit(url).scheme != 'https':
        return override if override is not None else True
    if isinstance(override, str):
        if not os.path.isfile(override):
            raise SDKError('The selected CA bundle does not exist')
        return override
    for name in ('REQUESTS_CA_BUNDLE', 'SSL_CERT_FILE'):
        candidate = os.environ.get(name)
        if candidate and os.path.isfile(candidate):
            return candidate
    try:
        import certifi
        candidate = certifi.where()
        if os.path.isfile(candidate):
            return candidate
    except ImportError:
        pass
    if hasattr(library, '__version__'):
        raise SDKError('HTTPS requires the bundled certifi CA roots')
    return True


def _retryable(error, library):
    exceptions = getattr(library, 'exceptions', None)
    if isinstance(error, ssl.SSLError) or isinstance(getattr(error, 'reason', None), ssl.SSLError):
        return False
    if isinstance(error, OSError):
        if getattr(error, 'code', None) is not None:
            return False
        return True
    ssl_error = getattr(exceptions, 'SSLError', None)
    if ssl_error is not None and isinstance(error, ssl_error):
        return False
    for name in ('ConnectionError', 'Timeout', 'ChunkedEncodingError'):
        error_type = getattr(exceptions, name, None)
        if error_type is not None and isinstance(error, error_type):
            return True
    return False


def _retry_delay(attempt, response, backoff):
    if response is not None:
        value = _header(response.headers, 'Retry-After')
        if value is not None:
            try:
                return min(15.0, max(0.0, float(value)))
            except ValueError:
                pass
    return min(8.0, float(backoff) * (2 ** attempt))


def _read_response(response, task, max_bytes):
    declared = _header(response.headers, 'Content-Length')
    if declared is not None:
        try:
            if int(declared) > max_bytes:
                raise SDKError('HTTP response exceeds the memory limit')
        except ValueError:
            pass
    if not hasattr(response, 'iter_content'):
        content = bytes(response.content)
        if len(content) > max_bytes:
            raise SDKError('HTTP response exceeds the memory limit')
        return content
    chunks = []
    size = 0
    for chunk in response.iter_content(chunk_size=64 * 1024):
        task.check()
        if chunk:
            size += len(chunk)
            if size > max_bytes:
                raise SDKError('HTTP response exceeds the memory limit')
            chunks.append(chunk)
    return b''.join(chunks)


def _options(method, retries, retry_non_idempotent, max_bytes, backoff):
    method = str(method).upper()
    if not method or not method.isalpha():
        raise ValueError('HTTP method must contain letters')
    retries = int(retries)
    if retries < 0 or retries > 5:
        raise ValueError('Retries must be between 0 and 5')
    if method not in ('GET', 'HEAD', 'PUT', 'DELETE', 'OPTIONS') and not retry_non_idempotent:
        retries = 0
    if not 1 <= int(max_bytes) <= 128 * 1024 * 1024:
        raise ValueError('Invalid maximum response size')
    if not math.isfinite(float(backoff)) or float(backoff) < 0:
        raise ValueError('Retry backoff must not be negative')
    return method, retries


def request(library_factory, method, url, *, params=None, data=None, json_data=None, headers=None,
            timeout=20, retries=2, cache=True, max_bytes=4 * 1024 * 1024, backoff=0.25,
            retry_non_idempotent=False, verify=None, body_factory=None, options=None):
    hostname(url)
    _timeout(timeout)
    method, retries = _options(method, retries, retry_non_idempotent, max_bytes, backoff)
    if data is not None and json_data is not None:
        raise ValueError('Use either data or json, not both')
    rewind = None
    if retries and body_factory is None and data is not None and not isinstance(data, (bytes, bytearray, str, dict, list, tuple)):
        if not hasattr(data, 'seek') or not hasattr(data, 'tell'):
            raise ValueError('Retrying a request with streaming data requires a seekable source')
        rewind = data.tell()
    options = dict(options or {})
    if 'stream' in options:
        raise ValueError('Use download() for streaming responses')
    headers = dict(headers or {})

    def perform(task):
        library = library_factory()
        verification = _verify(url, library, verify)
        key = namespace = cached = None
        if method == 'GET' and cache:
            key, namespace = cache_key(url, params, headers)
            cached = cache_get(key, namespace)
        for attempt in range(retries + 1):
            task.check()
            if rewind is not None and attempt:
                data.seek(rewind)
            request_headers = dict(headers)
            if cached is not None and _header(request_headers, 'If-None-Match') is None:
                request_headers['If-None-Match'] = cached[0]
            body = data
            if body_factory is not None:
                body, specific_headers = body_factory(task)
                request_headers.update(specific_headers)
            semaphore = acquire(url, task)
            response = None
            delay = None
            try:
                try:
                    response = library.request(method, url, params=params, data=body, json=json_data,
                                               headers=request_headers, timeout=timeout, stream=True,
                                               verify=verification, **options)
                    task.bind(response)
                    status = int(response.status_code)
                    if status == 304 and cached is not None:
                        return Response.cached(cached, response.headers)
                    if status in (429, 500, 502, 503, 504) and attempt < retries:
                        delay = _retry_delay(attempt, response, backoff)
                    else:
                        deadline = _body_deadline(timeout)
                        expiry = _EXPIRIES.schedule(deadline, response)
                        try:
                            body = _read_response(response, task, int(max_bytes))
                        except Exception as error:
                            if expiry.fired:
                                raise SDKError('HTTP response body was not received within %g seconds' % deadline) from error
                            raise
                        finally:
                            _EXPIRIES.cancel(expiry)
                        if expiry.fired:
                            raise SDKError('HTTP response body was not received within %g seconds' % deadline)
                        value = Response(response, body)
                        if key is not None and 200 <= status < 300:
                            etag = _header(value.headers, 'ETag')
                            if etag:
                                try:
                                    cache_put(key, namespace, etag, value)
                                except OSError:
                                    pass
                        return value
                except Exception as error:
                    task.check()
                    if attempt >= retries or not _retryable(error, library):
                        raise
                    delay = _retry_delay(attempt, response, backoff)
            finally:
                task.unbind(response)
                if response is not None:
                    response.close()
                semaphore.release()
            task.wait(delay)

    return run(perform)


def download(library_factory, url, path, *, headers=None, progress=None, timeout=30,
             chunk_size=65536, retries=2, backoff=0.25, max_bytes=128 * 1024 * 1024,
             etag=None, verify=None, allow_redirects=True, allowed_redirect_hosts=None, max_redirects=5):
    original_host, _ = hostname(url)
    _timeout(timeout)
    if not isinstance(allow_redirects, bool) or isinstance(max_redirects, bool) or not isinstance(max_redirects, int) or not 0 <= max_redirects <= 10:
        raise ValueError('Invalid redirect policy')
    if allowed_redirect_hosts is None:
        allowed_hosts = frozenset((original_host,))
    else:
        if not isinstance(allowed_redirect_hosts, (list, tuple, set, frozenset)):
            raise TypeError('Allowed redirect hosts must be a collection')
        allowed_hosts = {original_host}
        for host in allowed_redirect_hosts:
            if not isinstance(host, str) or not host or urlsplit('https://' + host).hostname != host.lower() or '/' in host or '@' in host or ':' in host:
                raise ValueError('Invalid allowed redirect host')
            allowed_hosts.add(host.lower())
        allowed_hosts = frozenset(allowed_hosts)
    destination = os.fspath(path)
    if not destination:
        raise ValueError('Download path is empty')
    if progress is not None and not callable(progress):
        raise TypeError('Progress callback must be callable')
    if not 1 <= int(chunk_size) <= 1024 * 1024:
        raise ValueError('Invalid download chunk size')
    _, retries = _options('GET', retries, False, max_bytes, backoff)

    def perform(task):
        library = library_factory()
        verification = _verify(url, library, verify)
        request_headers = dict(headers or {})
        if etag is not None:
            request_headers['If-None-Match'] = str(etag)
        for attempt in range(retries + 1):
            task.check()
            current_url = url
            redirect_count = 0
            current_headers = dict(request_headers)
            response = None
            temporary = None
            delay = None
            try:
                while True:
                    semaphore = acquire(current_url, task)
                    response = None
                    try:
                        response = library.get(current_url, headers=current_headers, timeout=timeout, stream=True,
                                               verify=_verify(current_url, library, verify), allow_redirects=False)
                        task.bind(response)
                        status = int(getattr(response, 'status_code', 200))
                        if status in (301, 302, 303, 307, 308):
                            if not allow_redirects or redirect_count >= max_redirects:
                                raise SDKError('Download redirect is not permitted')
                            location = _header(response.headers, 'Location')
                            if not location:
                                raise SDKError('Download redirect has no destination')
                            target = urljoin(current_url, location)
                            target_host, _ = hostname(target)
                            if target_host not in allowed_hosts or (urlsplit(current_url).scheme == 'https' and urlsplit(target).scheme != 'https'):
                                raise SDKError('Download redirect target is not permitted')
                            if target_host != hostname(current_url)[0]:
                                for key in list(current_headers):
                                    if key.lower() in ('authorization', 'proxy-authorization', 'cookie', 'if-none-match'):
                                        current_headers.pop(key)
                            current_url = target
                            redirect_count += 1
                            continue
                        if status == 304:
                            if _header(current_headers, 'If-None-Match') and os.path.isfile(destination):
                                return destination
                            raise SDKError('Unexpected HTTP 304 without a usable cached download')
                        if status in (429, 500, 502, 503, 504) and attempt < retries:
                            delay = _retry_delay(attempt, response, backoff)
                            break
                        response.raise_for_status()
                        declared = _header(response.headers, 'Content-Length')
                        total = int(declared) if declared is not None and declared.isdecimal() else None
                        if total is not None and total > max_bytes:
                            raise SDKError('Download exceeds the size limit')
                        directory = os.path.dirname(os.path.abspath(destination))
                        with tempfile.NamedTemporaryFile(dir=directory, prefix='.onegram-download-', delete=False) as output:
                            temporary = output.name
                            received = 0
                            deadline = _body_deadline(timeout)
                            expiry = _EXPIRIES.schedule(deadline, response)
                            try:
                                for chunk in response.iter_content(chunk_size=int(chunk_size)):
                                    task.check()
                                    if chunk:
                                        received += len(chunk)
                                        if received > max_bytes:
                                            raise SDKError('Download exceeds the size limit')
                                        output.write(chunk)
                                        if progress is not None:
                                            progress(received, total)
                            except Exception as error:
                                if expiry.fired:
                                    raise SDKError('Download response body was not received within %g seconds' % deadline) from error
                                raise
                            finally:
                                _EXPIRIES.cancel(expiry)
                            if expiry.fired:
                                raise SDKError('Download response body was not received within %g seconds' % deadline)
                        if total is not None and received != total:
                            raise SDKError('Download incomplete: received %d of %d bytes' % (received, total))
                        task.check()
                        os.replace(temporary, destination)
                        temporary = None
                        return destination
                    finally:
                        task.unbind(response)
                        if response is not None:
                            response.close()
                        semaphore.release()
            except Exception as error:
                task.check()
                if attempt >= retries or not _retryable(error, library):
                    raise
                delay = _retry_delay(attempt, response, backoff)
            finally:
                if temporary is not None and os.path.exists(temporary):
                    os.unlink(temporary)
            task.wait(delay)

    return run(perform)
