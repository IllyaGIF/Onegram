from onegram_sdk._core import SDKError
from onegram_sdk import net_transport
from onegram_sdk.net_transport import Response

__all__ = ('Response', 'request', 'get', 'post', 'download', 'upload_multipart', 'websocket')


def _requests():
    try:
        import requests
    except ImportError as error:
        raise SDKError('The bundled requests package is not installed') from error
    return requests


def request(method, url, *, params=None, data=None, json=None, headers=None, timeout=20,
            retries=2, cache=True, max_bytes=4 * 1024 * 1024, backoff=0.25,
            retry_non_idempotent=False, verify=None, **options):
    return net_transport.request(_requests, method, url, params=params, data=data, json_data=json,
                                 headers=headers, timeout=timeout, retries=retries, cache=cache,
                                 max_bytes=max_bytes, backoff=backoff,
                                 retry_non_idempotent=retry_non_idempotent, verify=verify, options=options)


def get(url, **options):
    return request('GET', url, **options)


def post(url, *, data=None, json=None, **options):
    return request('POST', url, data=data, json=json, **options)


def download(url, path, *, progress=None, headers=None, timeout=30, chunk_size=65536,
             retries=2, backoff=0.25, max_bytes=128 * 1024 * 1024, etag=None, verify=None,
             allow_redirects=True, allowed_redirect_hosts=None, max_redirects=5):
    return net_transport.download(_requests, url, path, progress=progress, headers=headers,
                                  timeout=timeout, chunk_size=chunk_size, retries=retries,
                                  backoff=backoff, max_bytes=max_bytes, etag=etag, verify=verify,
                                  allow_redirects=allow_redirects, allowed_redirect_hosts=allowed_redirect_hosts,
                                  max_redirects=max_redirects)


def upload_multipart(url, fields=None, files=None, *, headers=None, timeout=30, retries=0,
                     backoff=0.25, max_bytes=4 * 1024 * 1024, verify=None, progress=None):
    if not files:
        raise ValueError('Multipart upload requires at least one file')
    if progress is not None and not callable(progress):
        raise TypeError('Progress callback must be callable')

    def body_factory(task):
        body = net_transport.MultipartBody(fields, files, task, progress=progress)
        return body, {'Content-Type': body.content_type, 'Content-Length': str(body.length)}

    return net_transport.request(_requests, 'POST', url, headers=headers, timeout=timeout,
                                 retries=retries, backoff=backoff, max_bytes=max_bytes,
                                 retry_non_idempotent=retries > 0, verify=verify,
                                 body_factory=body_factory)


def websocket(url, on_message, **options):
    raise SDKError('This Onegram runtime has no bundled WebSocket client; the SDK cannot open WebSocket connections')
