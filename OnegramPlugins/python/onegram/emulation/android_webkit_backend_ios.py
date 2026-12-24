import json
from functools import lru_cache
import weakref
from urllib.parse import unquote, urlsplit

from onegram import jcollections, jvm, objc, scope
from onegram.native import native_views, uikit

_delegate_class = None
_webview_class = None
_backends = weakref.WeakSet()


def _text(value):
    return objc.to_python(value) if value is not None else None


@lru_cache(maxsize=1)
def default_user_agent():
    def read():
        webview = uikit.cls('UIWebView').send('alloc').send('initWithFrame:', objc.CGRect.make(0, 0, 0, 0))
        return _text(webview.send('stringByEvaluatingJavaScriptFromString:', 'navigator.userAgent'))
    return objc.run_on_main_sync(read)


class CookieStore:
    def __init__(self):
        self.storage = uikit.cls('NSHTTPCookieStorage').send('sharedHTTPCookieStorage')

    def set_accept(self, accept):
        self.storage.send('setCookieAcceptPolicy:', 0 if accept else 1)

    def set(self, url, value):
        address = uikit.cls('NSURL').send('URLWithString:', url)
        if address is None:
            return False
        cookies = uikit.cls('NSHTTPCookie').send('cookiesWithResponseHeaderFields:forURL:',
                                              objc.to_foundation({'Set-Cookie': value}), address)
        if not cookies or int(cookies.send('count')) == 0:
            return False
        self.storage.send('setCookies:forURL:mainDocumentURL:', cookies, address, address)
        return True

    def get(self, url):
        address = uikit.cls('NSURL').send('URLWithString:', url)
        if address is None:
            return None
        cookies = self.storage.send('cookiesForURL:', address)
        if not cookies or int(cookies.send('count')) == 0:
            return None
        fields = uikit.cls('NSHTTPCookie').send('requestHeaderFieldsWithCookies:', cookies)
        return _text(fields.send('objectForKey:', 'Cookie'))

    def remove(self, session_only=False):
        cookies = self.storage.send('cookies')
        removed = False
        for index in range(int(cookies.send('count'))):
            cookie = cookies.send('objectAtIndex:', index)
            if not session_only or cookie.send('isSessionOnly'):
                self.storage.send('deleteCookie:', cookie)
                removed = True
        return removed

    def has_cookies(self):
        return int(self.storage.send('cookies').send('count')) > 0

    def expire(self):
        now = uikit.cls('NSDate').send('date')
        cookies = self.storage.send('cookies')
        for index in range(int(cookies.send('count'))):
            cookie = cookies.send('objectAtIndex:', index)
            date = cookie.send('expiresDate')
            if date is not None and date.send('compare:', now) <= 0:
                self.storage.send('deleteCookie:', cookie)

    def flush(self):
        if self.storage.responds('_saveCookies'):
            self.storage.send('_saveCookies')
        else:
            raise jcollections._exc('java.lang.UnsupportedOperationException', 'This NSHTTPCookieStorage cannot synchronously flush cookies')


def _storage_managers():
    managers = []
    for name, selector in (('WebStorageManager', 'sharedWebStorageManager'), ('WebDatabaseManager', 'sharedWebDatabaseManager')):
        if uikit.has_class(name):
            cls = uikit.cls(name)
            if cls.responds(selector):
                managers.append(cls.send(selector))
    if not managers:
        raise jcollections._exc('java.lang.UnsupportedOperationException', 'WebKit storage managers are unavailable on this iOS version')
    return managers


def read_storage():
    def read():
        origins = {}
        for manager in _storage_managers():
            if not manager.responds('origins'):
                continue
            items = manager.send('origins')
            for index in range(int(items.send('count'))):
                origin = items.send('objectAtIndex:', index)
                if not origin.responds('stringValue'):
                    continue
                key = _text(origin.send('stringValue'))
                quota, usage = origins.get(key, (0, 0))
                if origin.responds('quota'):
                    quota = max(quota, int(origin.send('quota')))
                if manager.responds('diskUsageForOrigin:'):
                    usage += int(manager.send('diskUsageForOrigin:', origin))
                elif origin.responds('usage'):
                    usage += int(origin.send('usage'))
                origins[key] = quota, usage
        return origins
    return objc.run_on_main_sync(read)


def delete_storage(origin):
    def remove():
        for manager in _storage_managers():
            if origin is None:
                for selector in ('deleteAllOrigins', 'deleteAllDatabases', 'deleteAllIndexedDatabases'):
                    if manager.responds(selector):
                        manager.send(selector)
                continue
            if not manager.responds('origins') or not manager.responds('deleteOrigin:'):
                continue
            items = manager.send('origins')
            for index in range(int(items.send('count'))):
                native_origin = items.send('objectAtIndex:', index)
                if native_origin.responds('stringValue') and _text(native_origin.send('stringValue')) == origin:
                    manager.send('deleteOrigin:', native_origin)
    objc.run_on_main_sync(remove)


def _delegate():
    global _delegate_class
    if _delegate_class is not None:
        return _delegate_class
    from onegram.objc import ObjCPeer, define, method
    integer = 'q' if objc.encoding.POINTER_SIZE == 8 else 'i'

    @define('OGPluginWebViewDelegate', 'NSObject', protocols=('UIWebViewDelegate',))
    class Delegate(ObjCPeer):
        backend = None

        @method(native_views.BOOL_ENCODING + '@:@@' + integer)
        def webView_shouldStartLoadWithRequest_navigationType_(self, webview, request, navigation):
            backend = self.backend() if self.backend is not None else None
            return backend.invoke(backend.should_start, request, navigation) if backend is not None else False

        @method('v@:@')
        def webViewDidStartLoad_(self, webview):
            backend = self.backend() if self.backend is not None else None
            if backend is not None:
                backend.invoke(backend.did_start)

        @method('v@:@')
        def webViewDidFinishLoad_(self, webview):
            backend = self.backend() if self.backend is not None else None
            if backend is not None:
                backend.invoke(backend.did_finish)

        @method('v@:@@')
        def webView_didFailLoadWithError_(self, webview, error):
            backend = self.backend() if self.backend is not None else None
            if backend is not None:
                backend.invoke(backend.did_fail, error)

    _delegate_class = Delegate
    return Delegate


class _DialogReceiver:
    def __init__(self):
        self.completed = False

    def onJsResultComplete(self, result):
        self.completed = True

    def wait(self, backend):
        loop = uikit.cls('NSRunLoop').send('currentRunLoop')
        while not self.completed and not backend.view._destroyed:
            date = uikit.cls('NSDate').send('dateWithTimeIntervalSinceNow:', 0.01)
            loop.send('runMode:beforeDate:', 'kCFRunLoopDefaultMode', date)


def _control_class():
    global _webview_class
    if _webview_class is not None:
        return _webview_class
    from onegram.objc import ObjCPeer, define, method

    def optional(selector, encoding):
        return method(encoding) if uikit.cls('UIWebView').instances_respond(selector) else lambda function: function

    @define('OGPluginUIWebView', 'UIWebView')
    class NativeWebView(ObjCPeer):
        backend = None

        def owner(self):
            return self.backend() if self.backend is not None else None

        @method()
        def hitTest_withEvent_(self, point, event):
            backend = self.owner()
            if backend is not None:
                backend._last_hit = (point.x, point.y)
            return self.send_super('hitTest:withEvent:', point, event)

        @optional('webView:didClearWindowObject:forFrame:', 'v@:@@@')
        def webView_didClearWindowObject_forFrame_(self, webview, window, frame):
            self.send_super('webView:didClearWindowObject:forFrame:', webview, window, frame)
            backend = self.owner()
            if backend is not None:
                backend._apply_preferences()
                backend.install_bridge(frame)

        @optional('webView:didReceiveTitle:forFrame:', 'v@:@@@')
        def webView_didReceiveTitle_forFrame_(self, webview, title, frame):
            self.send_super('webView:didReceiveTitle:forFrame:', webview, title, frame)
            backend = self.owner()
            if backend is not None and backend.view._loading and frame.responds('isMainFrame') and frame.send('isMainFrame'):
                backend.invoke(backend.view._received_title, _text(title) or '')

        @optional('webView:runJavaScriptAlertPanelWithMessage:initiatedByFrame:', 'v@:@@@')
        def webView_runJavaScriptAlertPanelWithMessage_initiatedByFrame_(self, webview, message, frame):
            backend = self.owner()
            if backend is None or not backend.invoke(backend.dialog, 'alert', _text(message), None):
                self.send_super('webView:runJavaScriptAlertPanelWithMessage:initiatedByFrame:', webview, message, frame)

        @optional('webView:runJavaScriptConfirmPanelWithMessage:initiatedByFrame:', native_views.BOOL_ENCODING + '@:@@@')
        def webView_runJavaScriptConfirmPanelWithMessage_initiatedByFrame_(self, webview, message, frame):
            backend = self.owner()
            result = backend.invoke(backend.dialog, 'confirm', _text(message), None) if backend is not None else None
            if result is not None:
                return result.getResult()
            return self.send_super('webView:runJavaScriptConfirmPanelWithMessage:initiatedByFrame:', webview, message, frame)

        @optional('webView:runJavaScriptTextInputPanelWithPrompt:defaultText:initiatedByFrame:', '@@:@@@@')
        def webView_runJavaScriptTextInputPanelWithPrompt_defaultText_initiatedByFrame_(self, webview, prompt, default, frame):
            backend = self.owner()
            result = backend.invoke(backend.dialog, 'prompt', _text(prompt), _text(default)) if backend is not None else None
            if result is not None:
                return result.getStringResult() if result.getResult() else None
            return self.send_super('webView:runJavaScriptTextInputPanelWithPrompt:defaultText:initiatedByFrame:',
                                   webview, prompt, default, frame)

        @optional('webView:decidePolicyForMIMEType:request:frame:decisionListener:', 'v@:@@@@@')
        def webView_decidePolicyForMIMEType_request_frame_decisionListener_(self, webview, mime, request, frame, listener):
            backend = self.owner()
            if backend is not None and backend.invoke(backend.handle_mime, webview, _text(mime), request, frame):
                listener.send('ignore')
                return
            self.send_super('webView:decidePolicyForMIMEType:request:frame:decisionListener:', webview, mime, request, frame, listener)

    _webview_class = NativeWebView
    return NativeWebView


_BRIDGE = r'''
(function(spec, frameToken) {
    if (window.__onegramBridge) return;
    var serial = 0, pending = {}, queue = [], sending = false;
    function pump() {
        if (sending || !queue.length) return;
        sending = true;
        var frame = document.createElement('iframe');
        frame.style.display = 'none';
        frame.src = queue.shift();
        (document.documentElement || document.body).appendChild(frame);
        setTimeout(function() { if (frame.parentNode) frame.parentNode.removeChild(frame); sending = false; pump(); }, 0);
    }
    function send(name, method, args) {
        var id = String(++serial), state = {done:false, value:null, error:null, callbacks:[]};
        pending[id] = state;
        var result = {then:function(resolve, reject) {
            if (state.done) { if (state.error) { if (reject) reject(state.error); } else if (resolve) resolve(state.value); }
            else state.callbacks.push([resolve, reject]);
            return result;
        }};
        queue.push('onegram-js://call/' + frameToken + '/' + id + '?payload=' + encodeURIComponent(JSON.stringify([name, method, args])));
        pump();
        return result;
    }
    var consoleObject = window.console || {};
    var levels = {log:'LOG',info:'LOG',warn:'WARNING',error:'ERROR',debug:'DEBUG'};
    for (var level in levels) if (Object.prototype.hasOwnProperty.call(levels, level)) (function(method, kind) {
        var original = consoleObject[method];
        consoleObject[method] = function() {
            var values = [];
            for (var i=0;i<arguments.length;i++) {
                try { values.push(typeof arguments[i] === 'string' ? arguments[i] : JSON.stringify(arguments[i])); }
                catch (e) { values.push(String(arguments[i])); }
            }
            try { if (original && original.apply) original.apply(consoleObject, arguments); } catch (e) {}
            queue.push('onegram-console://message?payload=' + encodeURIComponent(JSON.stringify([values.join(' '),
                window.location ? String(window.location.href) : '', 0, kind])));
            pump();
        };
    })(level, levels[level]);
    window.console = consoleObject;
    window.__onegramBridge = {resolve:function(id, value, error) {
        var state = pending[id]; if (!state) return;
        state.done = true; state.value = value; state.error = error;
        for (var i=0; i<state.callbacks.length; i++) {
            var callback = state.callbacks[i][error ? 1 : 0]; if (callback) callback(error || value);
        }
        delete pending[id];
    }};
    for (var name in spec) if (Object.prototype.hasOwnProperty.call(spec, name)) {
        var object = {};
        for (var i=0; i<spec[name].length; i++) (function(n, m) {
            object[m] = function() { return send(n, m, Array.prototype.slice.call(arguments)); };
        })(name, spec[name][i]);
        window[name] = object;
    }
})(%s, %s);
'''

_JSON_POLYFILL = r'''
if (!window.JSON) window.JSON = {};
if (!JSON.stringify) JSON.stringify = function(value) {
    function encode(v) {
        if (v === null) return 'null';
        var type = typeof v;
        if (type === 'string') return '"' + v.replace(/["\\\u0000-\u001f]/g, function(c) {
            var map = {'"':'\\"','\\':'\\\\','\b':'\\b','\f':'\\f','\n':'\\n','\r':'\\r','\t':'\\t'};
            return map[c] || '\\u' + ('0000' + c.charCodeAt(0).toString(16)).slice(-4);
        }) + '"';
        if (type === 'number') return isFinite(v) ? String(v) : 'null';
        if (type === 'boolean') return v ? 'true' : 'false';
        if (type === 'object') {
            var list = [], i, item;
            if (Object.prototype.toString.call(v) === '[object Array]') {
                for (i=0; i<v.length; i++) list.push(encode(v[i]) || 'null');
                return '[' + list.join(',') + ']';
            }
            for (i in v) if (Object.prototype.hasOwnProperty.call(v,i)) {
                item = encode(v[i]); if (item !== undefined) list.push(encode(i) + ':' + item);
            }
            return '{' + list.join(',') + '}';
        }
    }
    return encode(value);
};
'''


class Backend:
    def __init__(self, view):
        self.view = view
        self.context = scope.capture()
        self.control = None
        self.delegate = None
        self.pending = None
        self.is_reload = False
        self.started = False
        self.programmatic = None
        self.expecting_programmatic = False
        self.generation = 0
        self._matches = []
        self._preferences_ready = False
        self._bridge_frames = {}
        self._history_items = {}
        self._last_hit = None
        _backends.add(self)

    def invoke(self, function, *arguments):
        return self.context.copy().run(function, *arguments)

    def create_control(self):
        if self.control is not None:
            return self.control
        if self.view._destroyed:
            raise jcollections._exc('java.lang.IllegalStateException', 'WebView has been destroyed')
        self.control = _control_class().create(initializer='initWithFrame:', initializer_arguments=(objc.CGRect.make(0, 0, 0, 0),))
        objc.peer(self.control).backend = weakref.ref(self)
        self.delegate = _delegate().create()
        objc.peer(self.delegate).backend = weakref.ref(self)
        self.control.send('setDelegate:', self.delegate)
        self.apply_native()
        if self.pending is not None:
            page, mode = self.pending
            self.pending = None
            self._load(page, mode)
        return self.control

    def load(self, page, mode):
        self.pending = (page, mode)
        def run():
            if self.view._destroyed:
                return
            if self.control is None:
                self.create_control()
            else:
                current = self.pending
                self.pending = None
                if current is not None:
                    self._load(*current)
        objc.run_on_main_sync(run)

    def _load(self, page, mode):
        from onegram.emulation.android_webkit import _ResourceRequest, _client_request, _read_response
        self.is_reload = mode == 'reload'
        self.started = False
        self._bridge_frames.clear()
        self.generation = self.view._generation
        self.programmatic = page.base_url if page.data is not None else page.url
        self.expecting_programmatic = True
        self.apply_native()
        if mode == 'reload' and self.control.send('request') is not None:
            self.control.send('reload')
            return
        webview = self.web_view()
        item = self._history_items.get(id(page))
        if mode == 'history' and item is not None and webview is not None and webview.responds('goToBackForwardItem:'):
            webview.send('goToBackForwardItem:', item)
            return
        if page.data is not None:
            self._load_data(page.data, page.mime_type, page.encoding, page.base_url)
            return
        response = _client_request(self.view._client, 'shouldInterceptRequest', self.view,
                                   _ResourceRequest(page.url, page.method, page.headers))
        if self.generation != self.view._generation:
            return
        if response is not None:
            data = _read_response(response)
            self._load_data(data, response.getMimeType() or 'text/html', response.getEncoding() or 'UTF-8', page.url)
            return
        parts = urlsplit(page.url)
        if parts.scheme in ('http', 'https') and self.view.getSettings().getBlockNetworkLoads():
            self.view._started()
            self.view._failed(-1, 'net::ERR_ACCESS_DENIED', page.url)
            return
        if parts.scheme == 'file' and not self.view.getSettings().getAllowFileAccess():
            self.view._started()
            self.view._failed(-1, 'net::ERR_ACCESS_DENIED', page.url)
            return
        url = uikit.cls('NSURL').send('URLWithString:', page.url)
        if url is None:
            self.view._started()
            self.view._failed(-12, 'net::ERR_INVALID_URL', page.url)
            return
        cache_mode = self.view.getSettings().getCacheMode()
        policy = {1: 2, 2: 1, 3: 3}.get(cache_mode, 0)
        request = uikit.cls('NSMutableURLRequest').send('requestWithURL:cachePolicy:timeoutInterval:', url, policy, 60.0)
        request.send('setHTTPMethod:', page.method)
        headers = dict(page.headers)
        headers.setdefault('User-Agent', self.view.getSettings().getUserAgentString())
        for name, value in headers.items():
            request.send('setValue:forHTTPHeaderField:', str(value), str(name))
        if page.post_data is not None:
            request.send('setHTTPBody:', objc.to_foundation(page.post_data))
        self.control.send('loadRequest:', request)

    def _load_data(self, data, mime, encoding, base_url):
        url = uikit.cls('NSURL').send('URLWithString:', base_url)
        self.control.send('loadData:MIMEType:textEncodingName:baseURL:', objc.to_foundation(data), mime, encoding, url)

    def should_start(self, request, navigation):
        from onegram.emulation.android_webkit import _Page, _ResourceRequest, _client_request
        url = _text(request.send('URL').send('absoluteString'))
        if url.startswith('onegram-console:'):
            self._console_message(url)
            return False
        if url.startswith('onegram-js:'):
            self._bridge_call(url)
            return False
        main_url = _text(request.send('mainDocumentURL').send('absoluteString')) if request.send('mainDocumentURL') is not None else url
        main_frame = url == main_url
        headers = objc.to_python(request.send('allHTTPHeaderFields')) or {}
        method = _text(request.send('HTTPMethod')) or 'GET'
        resource = _ResourceRequest(url, method, headers, main_frame, navigation in (0, 1), navigation == 5 and self.started)
        if main_frame and not self.expecting_programmatic:
            if method != 'POST' and _client_request(self.view._client, 'shouldOverrideUrlLoading', self.view, resource):
                return False
            if self.started and self.view._loading:
                if self.view._page.data is None:
                    self.view._page.url = url
            else:
                page = _Page(url, url, base_url=url, method=method, headers=headers)
                self.view._generation += 1
                self.generation = self.view._generation
                self.view._loading = True
                self.view._progress = 0
                del self.view._history[self.view._index + 1:]
                self.view._history.append(page)
                self.view._index = len(self.view._history) - 1
                self.view._page = page
                self.started = False
                from onegram.emulation.android_webkit import _interface_methods
                self.view._active_interfaces = {name: (instance, _interface_methods(instance))
                                                 for name, instance in self.view._interfaces.items()}
        if main_frame:
            self.programmatic = None
            self.expecting_programmatic = False
        self.view._client.onLoadResource(self.view, url)
        return not self.view._destroyed

    def did_start(self):
        if self.view._destroyed or not self.view._loading:
            return
        if not self.started:
            self.started = True
            self.view._started()
            self._poll_progress(self.view._generation)
        self.update_settings('DocumentStarted')
        self.install_bridge()

    def did_finish(self):
        if self.control is None or self.control.send('isLoading') or self.view._destroyed or not self.view._loading:
            return
        self.install_bridge()
        self.update_settings('DocumentReady')
        webview = self.web_view()
        title = _text(webview.send('mainFrameTitle')) if webview is not None and webview.responds('mainFrameTitle') else self.raw('document.title')
        document = webview.send('mainFrameDocument') if webview is not None and webview.responds('mainFrameDocument') else None
        body = document.send('body') if document is not None and document.responds('body') else None
        if body is not None and body.responds('innerText'):
            text = _text(body.send('innerText')) or ''
        else:
            text = self.raw('document.body ? (document.body.innerText || document.body.textContent || "") : ""') or ''
        root = document.send('documentElement') if document is not None and document.responds('documentElement') else None
        width = root.send('scrollWidth') if root is not None and root.responds('scrollWidth') else self.raw('String(document.documentElement.scrollWidth || 0)') or '0'
        height = root.send('scrollHeight') if root is not None and root.responds('scrollHeight') else self.raw('String(document.documentElement.scrollHeight || 0)') or '0'
        if webview is not None and webview.responds('backForwardList'):
            history = webview.send('backForwardList')
            if history is not None and history.responds('currentItem'):
                item = history.send('currentItem')
                if item is not None:
                    self._history_items[id(self.view._page)] = item
        self.view._finished(title or '', text, int(float(width)), int(float(height)))

    def did_fail(self, error):
        if self.view._destroyed or not self.view._loading:
            return
        code = int(error.send('code'))
        if code == -999:
            return
        description = _text(error.send('localizedDescription')) or 'Unknown error'
        mapped = {-1000: -12, -1001: -8, -1002: -10, -1003: -2, -1004: -6, -1005: -7,
                  -1006: -2, -1007: -9, -1009: -6, -1011: -7, -1100: -14, -1102: -13}
        android_code = -11 if -1206 <= code <= -1200 else mapped.get(code, -1)
        self.view._failed(android_code, description, self.view.getUrl())

    def raw(self, script):
        def run():
            if self.control is None or self.view._destroyed:
                return None
            return _text(self.control.send('stringByEvaluatingJavaScriptFromString:', script))
        return objc.run_on_main_sync(run)

    def evaluate(self, script, callback):
        if script is None:
            raise jcollections._exc('java.lang.IllegalArgumentException', 'script must not be null')
        def run():
            from onegram.emulation.android_webkit import _deliver
            self.create_control()
            wrapped = _JSON_POLYFILL + '\n(function(){try{var r=(0,eval)(' + json.dumps(script) + ');return JSON.stringify(r) || "null";}catch(e){return "null";}})()'
            result = self.raw(wrapped)
            if callback is not None:
                native_views.post(lambda: self.invoke(_deliver, callback, result if result else 'null'))
        objc.run_on_main_sync(run)

    def _frame_script(self, frame, script):
        if frame is not None:
            for selector in ('_stringByEvaluatingJavaScriptFromString:', 'stringByEvaluatingJavaScriptFromString:'):
                if frame.responds(selector):
                    return _text(frame.send(selector, script))
            if frame.responds('windowObject'):
                window = frame.send('windowObject')
                if window is not None and window.responds('evaluateWebScript:'):
                    return window.send('evaluateWebScript:', script)
        return self.raw(script)

    def install_bridge(self, frame=None):
        if not self.view.getSettings().getJavaScriptEnabled():
            return
        spec = {name: list(methods) for name, (instance, methods) in self.view._active_interfaces.items()}
        token = str(frame.pointer) if frame is not None else 'main'
        self._bridge_frames[token] = frame
        script = _JSON_POLYFILL + '\n' + _BRIDGE % (json.dumps(spec), json.dumps(token))
        self._frame_script(frame, script)

    def _console_message(self, url):
        from onegram.emulation.android_webkit import ConsoleMessage, _console_callback
        if self.view._chrome is None or self.view._destroyed:
            return
        parts = urlsplit(url)
        if parts.netloc != 'message' or not parts.query.startswith('payload='):
            return
        try:
            text, source, line, level = json.loads(unquote(parts.query[8:]))
            message = ConsoleMessage(str(text), str(source), int(line), ConsoleMessage.MessageLevel.valueOf(level))
        except (ValueError, TypeError):
            return
        _console_callback(self.view._chrome, message)

    def _bridge_call(self, url):
        if not self.view.getSettings().getJavaScriptEnabled() or self.view._destroyed:
            return
        parts = urlsplit(url)
        path = parts.path.strip('/').split('/')
        if parts.netloc != 'call' or len(path) != 2 or not path[1].isdigit() or not parts.query.startswith('payload='):
            return
        token, ticket = path
        if token not in self._bridge_frames:
            return
        frame = self._bridge_frames[token]
        generation = self.view._generation
        try:
            name, method, arguments = json.loads(unquote(parts.query[8:]))
            if not isinstance(name, str) or not isinstance(method, str) or not isinstance(arguments, list):
                raise TypeError('Invalid JavascriptInterface call')
            result = self.view._dispatch_interface(name, method, arguments)
            if isinstance(result, jvm.JavaArray):
                result = list(result)
            encoded = json.dumps(result, allow_nan=False)
            error = 'null'
        except Exception as exception:
            encoded = 'null'
            error = json.dumps(str(exception))
        if generation == self.view._generation and not self.view._destroyed:
            self._frame_script(frame, 'window.__onegramBridge && window.__onegramBridge.resolve(' + json.dumps(ticket) + ',' + encoded + ',' + error + ');')

    def dialog(self, kind, message, default):
        from onegram.emulation.android_webkit import JsPromptResult, JsResult
        client = self.view._chrome
        if client is None or self.view._destroyed:
            return None
        receiver = _DialogReceiver()
        if kind == 'prompt':
            result = JsPromptResult(receiver)
            handled = client.onJsPrompt(self.view, self.view.getUrl(), message, default, result)
        else:
            result = JsResult(receiver)
            handled = (client.onJsAlert if kind == 'alert' else client.onJsConfirm)(self.view, self.view.getUrl(), message, result)
        if not handled:
            return None
        receiver.wait(self)
        return result

    def handle_mime(self, webview, mime, request, frame):
        listener = self.view._download_listener
        if listener is None or self.view._destroyed:
            return False
        source = frame.send('provisionalDataSource') if frame.responds('provisionalDataSource') else None
        if source is None and frame.responds('dataSource'):
            source = frame.send('dataSource')
        response = source.send('response') if source is not None and source.responds('response') else None
        disposition = ''
        length = -1
        if response is not None:
            if response.responds('allHeaderFields'):
                headers = objc.to_python(response.send('allHeaderFields')) or {}
                disposition = next((str(value) for key, value in headers.items() if key.lower() == 'content-disposition'), '')
            if response.responds('expectedContentLength'):
                length = int(response.send('expectedContentLength'))
        can_show = webview.send('_canShowMIMEType:', mime) if webview.responds('_canShowMIMEType:') else True
        if can_show and not disposition.lower().startswith('attachment'):
            return False
        url = _text(request.send('URL').send('absoluteString'))
        listener.onDownloadStart(url, self.view.getSettings().getUserAgentString(), disposition, mime, length)
        self.view._loading = False
        return True

    def apply_native(self):
        if self.control is None:
            return
        def run():
            self.control.send('setBackgroundColor:', uikit.color(self.view._background_color))
            self.control.send('setOpaque:', ((int(self.view._background_color) >> 24) & 255) == 255)
            self.control.send('setScalesPageToFit:', self.view.getSettings().getLoadWithOverviewMode())
            self.update_settings('NativeProperties')
        objc.run_on_main_sync(run)

    def web_view(self):
        if self.control is None:
            return None
        for selector in ('_documentView', '_browserView'):
            if self.control.responds(selector):
                document = self.control.send(selector)
                if document is not None and document.responds('webView'):
                    return document.send('webView')
        return None

    def _third_party_cookies(self):
        from onegram.emulation.android_webkit import CookieManager
        return CookieManager.getInstance().acceptThirdPartyCookies(self.view)

    def _apply_preferences(self):
        settings = self.view.getSettings()
        webview = self.web_view()
        if webview is None or not webview.responds('preferences'):
            return
        if not self._preferences_ready and webview.responds('setPreferencesIdentifier:'):
            webview.send('setPreferencesIdentifier:', 'onegram.webkit.' + str(id(self)))
            self._preferences_ready = True
        preferences = webview.send('preferences')
        if preferences is None:
            return
        values = (
            ('setJavaScriptEnabled:', settings.getJavaScriptEnabled()),
            ('setJavaScriptCanOpenWindowsAutomatically:', settings.getJavaScriptCanOpenWindowsAutomatically()),
            ('setLocalStorageEnabled:', settings.getDomStorageEnabled()),
            ('setStorageBlockingPolicy:', 0 if self._third_party_cookies() else 1),
            ('setDatabasesEnabled:', settings.getDatabaseEnabled()),
            ('setLoadsImagesAutomatically:', settings.getLoadsImagesAutomatically()),
            ('setAllowUniversalAccessFromFileURLs:', settings.getAllowUniversalAccessFromFileURLs()),
            ('setAllowFileAccessFromFileURLs:', settings.getAllowFileAccessFromFileURLs()),
            ('setStandardFontFamily:', settings.getStandardFontFamily()),
            ('setFixedFontFamily:', settings.getFixedFontFamily()),
            ('setSansSerifFontFamily:', settings.getSansSerifFontFamily()),
            ('setSerifFontFamily:', settings.getSerifFontFamily()),
            ('setCursiveFontFamily:', settings.getCursiveFontFamily()),
            ('setFantasyFontFamily:', settings.getFantasyFontFamily()),
            ('setMinimumFontSize:', settings.getMinimumFontSize()),
            ('setMinimumLogicalFontSize:', settings.getMinimumLogicalFontSize()),
            ('setDefaultFontSize:', settings.getDefaultFontSize()),
            ('setDefaultFixedFontSize:', settings.getDefaultFixedFontSize()),
            ('setDefaultTextEncodingName:', settings.getDefaultTextEncodingName()),
            ('setAllowDisplayOfInsecureContent:', settings.getMixedContentMode() != 1),
            ('setAllowRunningOfInsecureContent:', settings.getMixedContentMode() == 0),
            ('setDeveloperExtrasEnabled:', self.view._debugging),
        )
        for selector, value in values:
            if preferences.responds(selector):
                preferences.send(selector, value)
        if webview.responds('setCustomUserAgent:'):
            webview.send('setCustomUserAgent:', settings.getUserAgentString())
        if webview.responds('setTextSizeMultiplier:'):
            webview.send('setTextSizeMultiplier:', settings.getTextZoom() / 100.0)

    def _poll_progress(self, generation):
        if self.view._destroyed or not self.view._loading or generation != self.view._generation:
            return
        webview = self.web_view()
        if webview is not None and webview.responds('estimatedProgress'):
            progress = max(self.view._progress, min(99, int(float(webview.send('estimatedProgress')) * 100)))
            self.view._set_progress(progress)
        native_views.post(lambda: self._poll_progress(generation), 0.1)

    def update_settings(self, name):
        if self.control is None:
            return
        def run():
            settings = self.view.getSettings()
            self._apply_preferences()
            selectors = [('setMediaPlaybackRequiresUserAction:', settings.getMediaPlaybackRequiresUserGesture()),
                         ('setAllowsInlineMediaPlayback:', True), ('setSuppressesIncrementalRendering:', False)]
            for selector, value in selectors:
                if self.control.responds(selector):
                    self.control.send(selector, value)
            self.control.send('setScalesPageToFit:', settings.getLoadWithOverviewMode())
            if name == 'NetworkAvailable':
                self.raw('if(document.createEvent){var e=document.createEvent("Event");e.initEvent(' +
                         json.dumps('online' if self.view._network_available else 'offline') + ',false,false);window.dispatchEvent(e);}')
        objc.run_on_main_sync(run)

    def stop(self):
        self.pending = None
        if self.control is not None:
            objc.run_on_main_sync(lambda: self.control.send('stopLoading'))

    def destroy(self):
        def run():
            if self.control is not None:
                self.control.send('stopLoading')
                self.control.send('setDelegate:', None)
                self.control.send('removeFromSuperview')
                webview = self.web_view()
                if webview is not None and webview.responds('close'):
                    webview.send('close')
            if self.delegate is not None:
                objc.peer(self.delegate).backend = None
            self.view.__dict__.pop('_control', None)
            self.control = None
            self.delegate = None
            self.pending = None
            self._bridge_frames.clear()
            self._history_items.clear()
            _backends.discard(self)
        objc.run_on_main_sync(run)

    def clear_history(self):
        current = self._history_items.get(id(self.view._page))
        self._history_items.clear()
        if current is not None:
            self._history_items[id(self.view._page)] = current

    def clear_cache(self, include_disk):
        def run():
            cache = uikit.cls('NSURLCache').send('sharedURLCache')
            if include_disk:
                cache.send('removeAllCachedResponses')
            else:
                size = cache.send('memoryCapacity')
                cache.send('setMemoryCapacity:', 0)
                cache.send('setMemoryCapacity:', size)
        objc.run_on_main_sync(run)

    def pause(self, paused):
        if paused:
            self.raw('(function(){var m=document.getElementsByTagName("video"),a=document.getElementsByTagName("audio");'
                     'for(var i=0;i<m.length;i++)m[i].pause();for(var j=0;j<a.length;j++)a[j].pause();})()')

    def pause_timers(self, paused):
        raise jcollections._exc('java.lang.UnsupportedOperationException', 'UIWebView cannot suspend JavaScript timers through its public API')

    def find(self, text):
        script = r'''(function(needle) {
            var old = document.querySelectorAll ? document.querySelectorAll('span[data-onegram-find]') : [];
            for(var i=old.length-1;i>=0;i--){var n=old[i];n.parentNode.replaceChild(document.createTextNode(n.textContent || n.innerText),n);}
            if(!needle || !document.body) return 0;
            var count=0, nodes=[];
            function walk(n){if(n.nodeType===3)nodes.push(n);else if(n.nodeType===1 && !/^(SCRIPT|STYLE|TEXTAREA|INPUT)$/.test(n.tagName))
                for(var c=n.firstChild;c;c=c.nextSibling)walk(c);}
            walk(document.body);
            for(var i=0;i<nodes.length;i++){
                var node=nodes[i], value=node.nodeValue, lower=value.toLowerCase(), pos=0, at=lower.indexOf(needle.toLowerCase());
                if(at<0)continue;
                var fragment=document.createDocumentFragment();
                while(at>=0){fragment.appendChild(document.createTextNode(value.substring(pos,at)));var mark=document.createElement('span');
                    mark.setAttribute('data-onegram-find',String(count++));mark.style.backgroundColor='yellow';
                    mark.appendChild(document.createTextNode(value.substr(at,needle.length)));fragment.appendChild(mark);
                    pos=at+needle.length;at=lower.indexOf(needle.toLowerCase(),pos);}
                fragment.appendChild(document.createTextNode(value.substring(pos)));node.parentNode.replaceChild(fragment,node);
            }
            return count;
        })(%s)'''
        result = self.raw(script % json.dumps(text))
        if not result and self.view._page is not None and text:
            return self.view._page.text.casefold().count(text.casefold())
        return int(result or '0')

    def select_match(self, ordinal):
        self.raw('(function(){var n=document.querySelector(\'span[data-onegram-find="' + str(ordinal) + '"]\');if(n)n.scrollIntoView();})()')

    def hit_test(self):
        from onegram.emulation.android_webkit import WebView
        result = WebView.HitTestResult()
        point = self._last_hit
        node = 'document.elementFromPoint(' + str(point[0]) + ',' + str(point[1]) + ')' if point is not None else 'document.activeElement'
        value = self.raw(_JSON_POLYFILL + r'''(function(){var n=''' + node + r''';
            if(!n)return JSON.stringify([0,null]);
            if(/^(INPUT|TEXTAREA)$/.test(n.tagName))return JSON.stringify([9,null]);
            var image=n.tagName==='IMG'?n:null, anchor=n;
            while(anchor && anchor.tagName!=='A')anchor=anchor.parentNode;
            if(anchor){var href=anchor.href || '';
                if(href.indexOf('tel:')===0)return JSON.stringify([2,href.substring(4)]);
                if(href.indexOf('mailto:')===0)return JSON.stringify([4,href.substring(7)]);
                if(href.indexOf('geo:0,0?q=')===0)return JSON.stringify([3,decodeURIComponent(href.substring(10))]);
                return JSON.stringify(image?[8,image.src]:[7,href]);}
            return JSON.stringify(image?[5,image.src]:[0,null]);})()''')
        if value:
            kind, extra = json.loads(value)
            result.setType(kind)
            result.setExtra(extra)
        return result

    def zoom(self, scale):
        def run():
            if self.control is not None and self.control.responds('scrollView'):
                scroll = self.control.send('scrollView')
                if scroll.responds('setZoomScale:animated:'):
                    scroll.send('setZoomScale:animated:', float(scale), False)
                    return
            self.raw('if(document.body)document.body.style.zoom=' + json.dumps(str(scale)))
        objc.run_on_main_sync(run)

    def scroll_page(self, down, edge):
        direction = 1 if down else -1
        value = self.raw('(function(){var y=window.pageYOffset;window.' +
                         ('scrollTo(0,' + ('document.documentElement.scrollHeight' if down else '0') if edge else
                          'scrollBy(0,' + str(direction) + '*window.innerHeight*0.8') +
                         ');return window.pageYOffset!==y ? "1":"0";})()')
        return value == '1'

    def clear_view(self):
        objc.run_on_main_sync(lambda: self._load_data(b'', 'text/html', 'UTF-8', 'about:blank'))

    def clear_form_data(self):
        if self.control is not None and self.control.responds('endEditing:'):
            objc.run_on_main_sync(lambda: self.control.send('endEditing:', True))

    def has_images(self):
        return self.raw('document.images && document.images.length ? "1":"0"') == '1'

    def fling(self, vx, vy):
        self.raw('window.scrollBy(' + str(vx / 4.0) + ',' + str(vy / 4.0) + ')')

    def set_debugging(self, enabled):
        def run():
            self._apply_preferences()
            if self.control is not None and self.control.responds('setInspectable:'):
                self.control.send('setInspectable:', bool(enabled))
        objc.run_on_main_sync(run)
