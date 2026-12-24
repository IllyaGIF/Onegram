import base64
import http.cookiejar
import os
import socket
import ssl
import urllib.error
import urllib.request
from email.message import Message
from html.parser import HTMLParser
from urllib.parse import unquote_to_bytes, urlsplit

from onegram import jcollections


class _CookieResponse:
    def __init__(self, value):
        self.headers = Message()
        self.headers.add_header('Set-Cookie', value)

    def info(self):
        return self.headers


class CookieStore:
    def __init__(self):
        from onegram.emulation.android_webkit import _data_directory
        self.path = os.path.join(_data_directory(), 'cookies.txt')
        self.policy = http.cookiejar.DefaultCookiePolicy(strict_ns_domain=http.cookiejar.DefaultCookiePolicy.DomainStrictNonDomain)
        self.jar = http.cookiejar.LWPCookieJar(self.path, policy=self.policy)
        if os.path.isfile(self.path):
            try:
                self.jar.load(ignore_discard=False, ignore_expires=False)
            except (OSError, http.cookiejar.LoadError):
                self.jar.clear()

    def set_accept(self, accept):
        pass

    def set(self, url, value):
        try:
            parts = urlsplit(url)
            if parts.scheme not in ('http', 'https') or not parts.hostname:
                return False
            fields = [item.strip().lower() for item in value.split(';')[1:]]
            if 'secure' in fields and parts.scheme != 'https':
                return False
            name = value.split(';', 1)[0].split('=', 1)
            if len(name) != 2 or not name[0].strip():
                return False
            request = urllib.request.Request(url)
            cookies = self.jar.make_cookies(_CookieResponse(value), request)
            accepted = False
            for cookie in cookies:
                if name[0].startswith('__Secure-') and ('secure' not in fields or parts.scheme != 'https'):
                    continue
                if name[0].startswith('__Host-') and ('secure' not in fields or 'path=/' not in fields or
                                                    any(item.startswith('domain=') for item in fields)):
                    continue
                if self.policy.set_ok(cookie, request):
                    self.jar.set_cookie(cookie)
                    accepted = True
            if not cookies and any(item.startswith('max-age=') or item.startswith('expires=') for item in fields):
                return True
            self.jar.clear_expired_cookies()
            return accepted
        except (ValueError, TypeError):
            return False

    def get(self, url):
        try:
            request = urllib.request.Request(url)
            self.jar.add_cookie_header(request)
            return request.get_header('Cookie')
        except ValueError:
            return None

    def remove(self, session_only=False):
        self.jar.clear_expired_cookies()
        removed = False
        for cookie in tuple(self.jar):
            if not session_only or cookie.discard:
                self.jar.clear(cookie.domain, cookie.path, cookie.name)
                removed = True
        return removed

    def has_cookies(self):
        self.jar.clear_expired_cookies()
        return any(True for _ in self.jar)

    def expire(self):
        self.jar.clear_expired_cookies()

    def flush(self):
        os.makedirs(os.path.dirname(self.path), exist_ok=True)
        self.jar.save(ignore_discard=False, ignore_expires=False)


class _Document(HTMLParser):
    def __init__(self, html):
        super().__init__(convert_charrefs=True)
        self.title = []
        self.text = []
        self.in_title = False
        self.hidden = 0
        self.images = []
        self.feed(html)
        self.close()

    def handle_starttag(self, tag, attrs):
        if tag == 'title':
            self.in_title = True
        if tag in ('script', 'style'):
            self.hidden += 1
        if tag == 'img':
            self.images.append(dict(attrs).get('src', ''))
        if tag in ('p', 'br', 'div', 'li', 'tr'):
            self.text.append('\n')

    def handle_endtag(self, tag):
        if tag == 'title':
            self.in_title = False
        if tag in ('script', 'style'):
            self.hidden = max(0, self.hidden - 1)

    def handle_data(self, data):
        if self.in_title:
            self.title.append(data)
        elif not self.hidden:
            self.text.append(data)


def decode_data_url(url):
    header, separator, body = url[5:].partition(',')
    if not separator:
        raise ValueError('Invalid data URL')
    fields = header.split(';')
    mime = fields[0] or 'text/plain'
    encoding = 'US-ASCII'
    for value in fields[1:]:
        if value.lower().startswith('charset='):
            encoding = value[8:]
    payload = unquote_to_bytes(body.split('#', 1)[0])
    if fields[-1].lower() == 'base64':
        payload = base64.b64decode(payload)
    return payload, mime, encoding


class _LoadFailure(Exception):
    def __init__(self, code, description):
        super().__init__(description)
        self.code = code
        self.description = description


class Backend:
    def __init__(self, view):
        self.view = view
        self.is_reload = False
        self.cache = {}
        self.document = None
        self.generation = 0

    def load(self, page, mode):
        from onegram.emulation.android_webkit import CookieManager, _ResourceRequest, _client_request, _read_response
        view = self.view
        self.is_reload = mode == 'reload'
        generation = view._generation
        self.generation = generation
        view._started()
        if generation != view._generation or not view._loading:
            return
        request = _ResourceRequest(page.base_url if page.data is not None else page.url, page.method, page.headers)
        response = _client_request(view._client, 'shouldInterceptRequest', view, request)
        if generation != view._generation or not view._loading:
            return
        http_error = None
        download = None
        try:
            if response is not None:
                payload = _read_response(response)
                page.mime_type = response.getMimeType() or 'text/html'
                page.encoding = response.getEncoding() or 'UTF-8'
                if response.getStatusCode() >= 400:
                    http_error = response
            elif page.data is not None:
                payload = page.data
            else:
                parts = urlsplit(page.url)
                if parts.scheme in ('http', 'https'):
                    settings = view.getSettings()
                    cache_mode = settings.getCacheMode()
                    if cache_mode in (1, 3) and page.url in self.cache:
                        payload, page.mime_type, page.encoding, page.title = self.cache[page.url]
                    elif cache_mode == 3:
                        raise _LoadFailure(-1, 'net::ERR_CACHE_MISS')
                    elif settings.getBlockNetworkLoads():
                        raise _LoadFailure(-1, 'net::ERR_ACCESS_DENIED')
                    else:
                        headers = dict(page.headers)
                        headers.setdefault('User-Agent', settings.getUserAgentString())
                        cookie_manager = CookieManager.getInstance()
                        cookie = cookie_manager.getCookie(page.url)
                        if cookie is not None:
                            headers.setdefault('Cookie', cookie)
                        network_request = urllib.request.Request(page.url, data=page.post_data, headers=headers, method=page.method)
                        try:
                            received = urllib.request.urlopen(network_request, timeout=15)
                        except urllib.error.HTTPError as error:
                            received = error
                        with received:
                            page.url = received.geturl()
                            page.mime_type = received.headers.get_content_type()
                            page.encoding = received.headers.get_content_charset() or 'UTF-8'
                            for value in received.headers.get_all('Set-Cookie', []):
                                cookie_manager.setCookie(page.url, value)
                            disposition = received.headers.get('Content-Disposition', '')
                            if disposition.lower().startswith('attachment') and view._download_listener is not None:
                                download = (page.url, settings.getUserAgentString(), disposition,
                                            page.mime_type, int(received.headers.get('Content-Length', '-1')))
                            payload = received.read() if download is None else b''
                            if received.status >= 400:
                                from onegram.emulation.android_webkit import WebResourceResponse
                                error_response = WebResourceResponse(page.mime_type, page.encoding, received.status,
                                                                     received.reason, jcollections.HashMap(dict(received.headers)), None)
                                error_response._immutable = True
                                http_error = error_response
                        if cache_mode != 2 and page.method == 'GET':
                            self.cache[page.url] = (payload, page.mime_type, page.encoding, page.title)
                elif parts.scheme == 'data':
                    payload, page.mime_type, page.encoding = decode_data_url(page.url)
                elif parts.scheme == 'about':
                    payload = b''
                elif parts.scheme == 'file':
                    if not view.getSettings().getAllowFileAccess():
                        raise _LoadFailure(-1, 'net::ERR_ACCESS_DENIED')
                    with open(unquote_to_bytes(parts.path).decode('UTF-8'), 'rb') as source:
                        payload = source.read()
                else:
                    raise _LoadFailure(-10 if parts.scheme else -12,
                                       'net::ERR_UNKNOWN_URL_SCHEME' if parts.scheme else 'net::ERR_INVALID_URL')
        except _LoadFailure as error:
            view._failed(error.code, error.description, page.url)
            return
        except FileNotFoundError:
            view._failed(-14, 'net::ERR_FILE_NOT_FOUND', page.url)
            return
        except (socket.timeout, TimeoutError):
            view._failed(-8, 'net::ERR_TIMED_OUT', page.url)
            return
        except urllib.error.URLError as error:
            code = -2 if isinstance(error.reason, socket.gaierror) else -6
            if isinstance(error.reason, ssl.SSLError):
                code = -11
            view._failed(code, str(error.reason), page.url)
            return
        except (OSError, ValueError, LookupError) as error:
            view._failed(-7, str(error), page.url)
            return
        if generation != view._generation or not view._loading:
            return
        if http_error is not None:
            view._client.onReceivedHttpError(view, request, http_error)
        if generation != view._generation or not view._loading:
            return
        if download is not None:
            view._download_listener.onDownloadStart(*download)
            if generation == view._generation:
                view._loading = False
            return
        view._client.onLoadResource(view, request.getUrl().toString())
        if generation != view._generation or not view._loading:
            return
        try:
            html = payload.decode(page.encoding, 'replace')
        except LookupError:
            html = payload.decode('UTF-8', 'replace')
        self.document = _Document(html) if 'html' in page.mime_type else None
        title = ' '.join(''.join(self.document.title).split()) if self.document is not None else ''
        text = ''.join(self.document.text) if self.document is not None else html
        if generation == view._generation and view._loading:
            view._finished(title, text)

    def navigate_url(self, url, gesture=False):
        from onegram.emulation.android_webkit import _ResourceRequest, _client_request
        request = _ResourceRequest(url, gesture=gesture)
        if not _client_request(self.view._client, 'shouldOverrideUrlLoading', self.view, request):
            self.view.loadUrl(url)
            return True
        return False

    def evaluate(self, script, callback):
        raise jcollections._exc('java.lang.UnsupportedOperationException', 'JavaScript is unavailable in the host WebView backend')

    def create_control(self):
        raise jcollections._exc('java.lang.UnsupportedOperationException', 'UIKit is unavailable on the host')

    def apply_native(self):
        pass

    def update_settings(self, name):
        pass

    def stop(self):
        self.generation += 1

    def destroy(self):
        self.document = None
        self.cache.clear()

    def clear_history(self):
        pass

    def clear_cache(self, include_disk):
        self.cache.clear()

    def pause(self, paused):
        pass

    def pause_timers(self, paused):
        pass

    def find(self, text):
        if not text or self.view._page is None:
            return 0
        return self.view._page.text.casefold().count(text.casefold())

    def select_match(self, ordinal):
        pass

    def hit_test(self):
        from onegram.emulation.android_webkit import WebView
        return WebView.HitTestResult()

    def zoom(self, scale):
        pass

    def scroll_page(self, down, edge):
        return False

    def clear_view(self):
        self.document = None

    def clear_form_data(self):
        pass

    def has_images(self):
        return self.document is not None and bool(self.document.images)

    def fling(self, vx, vy):
        pass

    def set_debugging(self, enabled):
        pass
