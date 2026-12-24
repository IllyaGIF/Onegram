import inspect
import json
import os
import threading
import weakref
from dataclasses import dataclass, field
from urllib.parse import unquote, urlsplit

from onegram import jcollections, jvm, objc, runtime
from onegram.native import native_views, uikit
from onegram.emulation.android_net import Uri
from onegram.emulation.android_view import View
from onegram.emulation.android_widget import AbsoluteLayout
from onegram.emulation.android_webkit_mime import MimeTypeMap, URLUtil
from onegram.emulation.java_lang import Annotation
from onegram.emulation.android_os import Handler
from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.jvm import JavaObject, java_class, java_interface

__all__ = ['WebView', 'WebViewClient', 'WebChromeClient', 'WebSettings', 'ValueCallback', 'CookieManager',
           'JavascriptInterface', 'WebResourceRequest', 'WebResourceResponse', 'WebResourceError', 'URLUtil',
           'MimeTypeMap', 'DownloadListener', 'WebStorage', 'ConsoleMessage', 'JsResult', 'JsPromptResult', 'SslErrorHandler']


def _unsupported(feature):
    raise jcollections._exc('java.lang.UnsupportedOperationException', feature + ' is unavailable in the UIWebView backend')


def _abstract(name):
    raise jcollections._exc('java.lang.AbstractMethodError', 'android.webkit.' + name)


def _deliver(callback, value):
    if callback is not None:
        callback.onReceiveValue(value)


def _map(value):
    if value is None:
        return {}
    if isinstance(value, dict):
        return dict(value)
    return {entry.getKey(): entry.getValue() for entry in value.entrySet()}


def _data_directory():
    suffix = WebView._data_suffix
    return os.path.join(runtime.config()['data'], 'webkit' + ('_' + suffix if suffix is not None else ''))


def _bytes(value):
    return bytes(int(octet) & 255 for octet in value)


def _read_response(response):
    stream = response.getData()
    if stream is None:
        return b''
    result = bytearray()
    buffer = jvm.array_type('byte')(8192)
    try:
        while True:
            count = stream.read(buffer)
            if count == -1:
                break
            if count == 0:
                value = stream.read()
                if value == -1:
                    break
                result.append(value & 255)
            else:
                result.extend(int(value) & 255 for value in buffer[:count])
    finally:
        stream.close()
    return bytes(result)


@java_interface('android.webkit.ValueCallback')
class ValueCallback(JavaObject):
    def onReceiveValue(self, value):
        _abstract('ValueCallback.onReceiveValue')


@java_interface('android.webkit.DownloadListener')
class DownloadListener(JavaObject):
    def onDownloadStart(self, url, userAgent, contentDisposition, mimetype, contentLength):
        _abstract('DownloadListener.onDownloadStart')


@java_interface('android.webkit.JavascriptInterface')
class JavascriptInterface(Annotation):
    def __new__(cls, function=None, *arguments):
        if inspect.isfunction(function):
            function.__javascript_interface__ = True
            function.__java_annotations__ = function.__dict__.get('__java_annotations__', ()) + (cls(),)
            return function
        return super().__new__(cls)

    def __call__(self, function):
        function.__javascript_interface__ = True
        function.__java_annotations__ = function.__dict__.get('__java_annotations__', ()) + (self,)
        return function

    def annotationType(self):
        return JavascriptInterface.__javaclass__


@java_interface('android.webkit.WebResourceRequest')
class WebResourceRequest(JavaObject):
    def getUrl(self):
        _abstract('WebResourceRequest.getUrl')

    def isForMainFrame(self):
        _abstract('WebResourceRequest.isForMainFrame')

    def isRedirect(self):
        return False

    def hasGesture(self):
        _abstract('WebResourceRequest.hasGesture')

    def getMethod(self):
        _abstract('WebResourceRequest.getMethod')

    def getRequestHeaders(self):
        _abstract('WebResourceRequest.getRequestHeaders')


class _ResourceRequest(WebResourceRequest):
    def __init__(self, url, method='GET', headers=None, main_frame=True, gesture=False, redirect=False):
        self.url = Uri.parse(url)
        self.method = method
        self.headers = jcollections.HashMap(_map(headers))
        self.main_frame = main_frame
        self.gesture = gesture
        self.redirect = redirect

    def getUrl(self):
        return self.url

    def isForMainFrame(self):
        return self.main_frame

    def isRedirect(self):
        return self.redirect

    def hasGesture(self):
        return self.gesture

    def getMethod(self):
        return self.method

    def getRequestHeaders(self):
        return self.headers


@java_class('android.webkit.WebResourceError')
class WebResourceError(JavaObject):
    def getErrorCode(self):
        _abstract('WebResourceError.getErrorCode')

    def getDescription(self):
        _abstract('WebResourceError.getDescription')


class _ResourceError(WebResourceError):
    def __init__(self, code, description):
        self.code = code
        self.description = description

    def getErrorCode(self):
        return self.code

    def getDescription(self):
        return self.description


@java_class('android.webkit.WebResourceResponse')
class WebResourceResponse(JavaObject):
    def __init__(self, mimeType, encoding, *arguments):
        self._immutable = False
        self._mime_type = mimeType
        self._encoding = encoding
        self._status_code = 0
        self._reason_phrase = None
        self._headers = None
        if len(arguments) == 1:
            self.setData(arguments[0])
        elif len(arguments) == 4:
            status, reason, headers, data = arguments
            self.setData(data)
            self.setStatusCodeAndReasonPhrase(status, reason)
            self.setResponseHeaders(headers)
        else:
            raise TypeError('WebResourceResponse expects 3 or 6 arguments')

    def _check_immutable(self):
        if self._immutable:
            raise jcollections._exc('java.lang.IllegalStateException', 'This WebResourceResponse instance is immutable')

    def setMimeType(self, mimeType):
        self._check_immutable()
        self._mime_type = mimeType

    def getMimeType(self):
        return self._mime_type

    def setEncoding(self, encoding):
        self._check_immutable()
        self._encoding = encoding

    def getEncoding(self):
        return self._encoding

    def setStatusCodeAndReasonPhrase(self, statusCode, reasonPhrase):
        self._check_immutable()
        message = None
        if statusCode < 100:
            message = "statusCode can't be less than 100."
        elif statusCode > 599:
            message = "statusCode can't be greater than 599."
        elif 299 < statusCode < 400:
            message = "statusCode can't be in the [300, 399] range."
        elif reasonPhrase is None:
            message = "reasonPhrase can't be null."
        elif not reasonPhrase.strip(''.join(chr(value) for value in range(33))):
            message = "reasonPhrase can't be empty."
        elif any(ord(character) > 127 for character in reasonPhrase):
            message = "reasonPhrase can't contain non-ASCII characters."
        if message is not None:
            raise jcollections._exc('java.lang.IllegalArgumentException', message)
        self._status_code = statusCode
        self._reason_phrase = reasonPhrase

    def getStatusCode(self):
        return self._status_code

    def getReasonPhrase(self):
        return self._reason_phrase

    def setResponseHeaders(self, headers):
        self._check_immutable()
        self._headers = headers

    def getResponseHeaders(self):
        return self._headers

    def setData(self, data):
        self._check_immutable()
        if data is not None:
            cls = data.getClass()
            while cls is not None:
                if cls.getName() == 'java.io.StringBufferInputStream':
                    raise jcollections._exc('java.lang.IllegalArgumentException',
                                            'StringBufferInputStream is deprecated and must not be passed to a WebResourceResponse')
                cls = cls.getSuperclass()
        self._data = data

    def getData(self):
        return self._data


@java_class('android.webkit.JsResult')
class JsResult(JavaObject):
    @java_interface('android.webkit.JsResult$ResultReceiver')
    class ResultReceiver(JavaObject):
        def onJsResultComplete(self, result):
            _abstract('JsResult.ResultReceiver.onJsResultComplete')

    def __init__(self, receiver):
        self._receiver = receiver
        self._result = False

    def cancel(self):
        self._result = False
        self._receiver.onJsResultComplete(self)

    def confirm(self):
        self._result = True
        self._receiver.onJsResultComplete(self)

    def getResult(self):
        return self._result


@java_class('android.webkit.JsPromptResult')
class JsPromptResult(JsResult):
    def __init__(self, receiver):
        JsResult.__init__(self, receiver)
        self._string_result = None

    def confirm(self, result=None):
        if result is not None:
            self._string_result = result
        JsResult.confirm(self)

    def getStringResult(self):
        return self._string_result


@java_class('android.webkit.SslErrorHandler')
class SslErrorHandler(Handler):
    def __init__(self, decision=None):
        Handler.__init__(self)
        self._decision = decision

    def proceed(self):
        if self._decision is None:
            _unsupported('Overriding TLS certificate validation')
        self._decision(True)

    def cancel(self):
        if self._decision is not None:
            self._decision(False)


@java_class('android.webkit.ConsoleMessage$MessageLevel')
class MessageLevel(Enum):
    pass


define_enum(MessageLevel, ('TIP', 'LOG', 'WARNING', 'ERROR', 'DEBUG'))


@java_class('android.webkit.ConsoleMessage')
class ConsoleMessage(JavaObject):
    MessageLevel = MessageLevel

    def __init__(self, message, sourceId, lineNumber, msgLevel):
        self._message = message
        self._source = sourceId
        self._line = lineNumber
        self._level = msgLevel

    def messageLevel(self):
        return self._level

    def message(self):
        return self._message

    def sourceId(self):
        return self._source

    def lineNumber(self):
        return self._line


@java_class('android.webkit.WebViewClient')
class WebViewClient(JavaObject):
    ERROR_UNKNOWN = -1
    ERROR_HOST_LOOKUP = -2
    ERROR_UNSUPPORTED_AUTH_SCHEME = -3
    ERROR_AUTHENTICATION = -4
    ERROR_PROXY_AUTHENTICATION = -5
    ERROR_CONNECT = -6
    ERROR_IO = -7
    ERROR_TIMEOUT = -8
    ERROR_REDIRECT_LOOP = -9
    ERROR_UNSUPPORTED_SCHEME = -10
    ERROR_FAILED_SSL_HANDSHAKE = -11
    ERROR_BAD_URL = -12
    ERROR_FILE = -13
    ERROR_FILE_NOT_FOUND = -14
    ERROR_TOO_MANY_REQUESTS = -15
    ERROR_UNSAFE_RESOURCE = -16
    SAFE_BROWSING_THREAT_UNKNOWN = 0
    SAFE_BROWSING_THREAT_MALWARE = 1
    SAFE_BROWSING_THREAT_PHISHING = 2
    SAFE_BROWSING_THREAT_UNWANTED_SOFTWARE = 3
    SAFE_BROWSING_THREAT_BILLING = 4

    def shouldOverrideUrlLoading(self, view, request):
        if isinstance(request, WebResourceRequest):
            return self.shouldOverrideUrlLoading(view, request.getUrl().toString())
        return False

    def onPageStarted(self, view, url, favicon):
        pass

    def onPageFinished(self, view, url):
        pass

    def onLoadResource(self, view, url):
        pass

    def onPageCommitVisible(self, view, url):
        pass

    def shouldInterceptRequest(self, view, request):
        if isinstance(request, WebResourceRequest):
            return self.shouldInterceptRequest(view, request.getUrl().toString())
        return None

    def onTooManyRedirects(self, view, cancelMsg, continueMsg):
        cancelMsg.sendToTarget()

    def onReceivedError(self, view, *arguments):
        if len(arguments) == 2:
            request, error = arguments
            if request.isForMainFrame():
                self.onReceivedError(view, error.getErrorCode(), error.getDescription(), request.getUrl().toString())

    def onReceivedHttpError(self, view, request, errorResponse):
        pass

    def onFormResubmission(self, view, dontResend, resend):
        dontResend.sendToTarget()

    def doUpdateVisitedHistory(self, view, url, isReload):
        pass

    def onReceivedSslError(self, view, handler, error):
        handler.cancel()

    def onReceivedClientCertRequest(self, view, request):
        request.cancel()

    def onReceivedHttpAuthRequest(self, view, handler, host, realm):
        handler.cancel()

    def shouldOverrideKeyEvent(self, view, event):
        return False

    def onUnhandledKeyEvent(self, view, event):
        pass

    def onUnhandledInputEvent(self, view, event):
        pass

    def onScaleChanged(self, view, oldScale, newScale):
        pass

    def onReceivedLoginRequest(self, view, realm, account, args):
        pass

    def onRenderProcessGone(self, view, detail):
        return False

    def onSafeBrowsingHit(self, view, request, threatType, callback):
        callback.showInterstitial(True)


@java_class('android.webkit.WebChromeClient')
class WebChromeClient(JavaObject):
    @java_interface('android.webkit.WebChromeClient$CustomViewCallback')
    class CustomViewCallback(JavaObject):
        def onCustomViewHidden(self):
            _abstract('WebChromeClient.CustomViewCallback.onCustomViewHidden')

    @java_class('android.webkit.WebChromeClient$FileChooserParams')
    class FileChooserParams(JavaObject):
        MODE_OPEN = 0
        MODE_OPEN_MULTIPLE = 1
        MODE_OPEN_FOLDER = 2
        MODE_SAVE = 3

        @staticmethod
        def parseResult(resultCode, data):
            if resultCode != -1 or data is None:
                return None
            clip = data.getClipData()
            if clip is not None:
                return jvm.array_type('android.net.Uri')([clip.getItemAt(index).getUri() for index in range(clip.getItemCount())])
            uri = data.getData()
            return jvm.array_type('android.net.Uri')([uri]) if uri is not None else None

        def getMode(self):
            _abstract('WebChromeClient.FileChooserParams.getMode')

        def getAcceptTypes(self):
            _abstract('WebChromeClient.FileChooserParams.getAcceptTypes')

        def isCaptureEnabled(self):
            _abstract('WebChromeClient.FileChooserParams.isCaptureEnabled')

        def getTitle(self):
            _abstract('WebChromeClient.FileChooserParams.getTitle')

        def getFilenameHint(self):
            _abstract('WebChromeClient.FileChooserParams.getFilenameHint')

        def createIntent(self):
            _abstract('WebChromeClient.FileChooserParams.createIntent')

    def onProgressChanged(self, view, newProgress):
        pass

    def onReceivedTitle(self, view, title):
        pass

    def onReceivedIcon(self, view, icon):
        pass

    def onReceivedTouchIconUrl(self, view, url, precomposed):
        pass

    def onShowCustomView(self, view, *arguments):
        pass

    def onHideCustomView(self):
        pass

    def onCreateWindow(self, view, isDialog, isUserGesture, resultMsg):
        return False

    def onRequestFocus(self, view):
        pass

    def onCloseWindow(self, window):
        pass

    def onJsAlert(self, view, url, message, result):
        return False

    def onJsConfirm(self, view, url, message, result):
        return False

    def onJsPrompt(self, view, url, message, defaultValue, result):
        return False

    def onJsBeforeUnload(self, view, url, message, result):
        return False

    def onExceededDatabaseQuota(self, url, databaseIdentifier, quota, estimatedDatabaseSize, totalQuota, quotaUpdater):
        quotaUpdater.updateQuota(quota)

    def onReachedMaxAppCacheSize(self, requiredStorage, quota, quotaUpdater):
        quotaUpdater.updateQuota(quota)

    def onGeolocationPermissionsShowPrompt(self, origin, callback):
        pass

    def onGeolocationPermissionsHidePrompt(self):
        pass

    def onPermissionRequest(self, request):
        request.deny()

    def onPermissionRequestCanceled(self, request):
        pass

    def onJsTimeout(self):
        return True

    def onConsoleMessage(self, *arguments):
        if len(arguments) == 1:
            message = arguments[0]
            self.onConsoleMessage(message.message(), message.lineNumber(), message.sourceId())
            return False

    def getDefaultVideoPoster(self):
        return None

    def getVideoLoadingProgressView(self):
        return None

    def getVisitedHistory(self, callback):
        pass

    def onShowFileChooser(self, webView, filePathCallback, fileChooserParams):
        return False

    def openFileChooser(self, uploadFile, acceptType, capture):
        uploadFile.onReceiveValue(None)


@java_class('android.webkit.WebSettings$LayoutAlgorithm')
class LayoutAlgorithm(Enum):
    pass


define_enum(LayoutAlgorithm, ('NORMAL', 'SINGLE_COLUMN', 'NARROW_COLUMNS', 'TEXT_AUTOSIZING'))


@java_class('android.webkit.WebSettings$TextSize')
class TextSize(Enum):
    pass


define_enum(TextSize, ('SMALLEST', 'SMALLER', 'NORMAL', 'LARGER', 'LARGEST'))


@java_class('android.webkit.WebSettings$ZoomDensity')
class ZoomDensity(Enum):
    def getValue(self):
        return self.value


define_enum(ZoomDensity, ('FAR', 'MEDIUM', 'CLOSE'))


@java_class('android.webkit.WebSettings$RenderPriority')
class RenderPriority(Enum):
    pass


define_enum(RenderPriority, ('NORMAL', 'HIGH', 'LOW'))


@java_class('android.webkit.WebSettings$PluginState')
class PluginState(Enum):
    pass


define_enum(PluginState, ('ON', 'ON_DEMAND', 'OFF'))

for _item, _value in zip(TextSize.values(), (50, 75, 100, 150, 200)):
    _item.value = _value
for _item, _value in zip(ZoomDensity.values(), (150, 100, 75)):
    _item.value = _value


@java_class('android.webkit.WebSettings')
class WebSettings(JavaObject):
    LOAD_DEFAULT = -1
    LOAD_NORMAL = 0
    LOAD_CACHE_ELSE_NETWORK = 1
    LOAD_NO_CACHE = 2
    LOAD_CACHE_ONLY = 3
    MIXED_CONTENT_ALWAYS_ALLOW = 0
    MIXED_CONTENT_NEVER_ALLOW = 1
    MIXED_CONTENT_COMPATIBILITY_MODE = 2
    FORCE_DARK_OFF = 0
    FORCE_DARK_AUTO = 1
    FORCE_DARK_ON = 2
    MENU_ITEM_NONE = 0
    MENU_ITEM_SHARE = 1
    MENU_ITEM_WEB_SEARCH = 2
    MENU_ITEM_PROCESS_TEXT = 4
    LayoutAlgorithm = LayoutAlgorithm
    TextSize = TextSize
    ZoomDensity = ZoomDensity
    RenderPriority = RenderPriority
    PluginState = PluginState

    def __init__(self, view=None):
        self._view = weakref.ref(view) if view is not None else None
        self._NavDump = False
        self._SupportZoom = True
        self._MediaPlaybackRequiresUserGesture = True
        self._BuiltInZoomControls = False
        self._DisplayZoomControls = True
        self._AllowFileAccess = False
        self._AllowContentAccess = True
        self._LoadWithOverviewMode = False
        self._EnableSmoothTransition = False
        self._UseWebViewBackgroundForOverscrollBackground = True
        self._SaveFormData = True
        self._SavePassword = True
        self._TextZoom = 100
        self._AcceptThirdPartyCookies = False
        self._DefaultZoom = ZoomDensity.MEDIUM
        self._LightTouchEnabled = False
        self._UserAgent = 0
        self._UseWideViewPort = False
        self._SupportMultipleWindows = False
        self._LayoutAlgorithm = LayoutAlgorithm.NARROW_COLUMNS
        self._StandardFontFamily = 'sans-serif'
        self._FixedFontFamily = 'monospace'
        self._SansSerifFontFamily = 'sans-serif'
        self._SerifFontFamily = 'serif'
        self._CursiveFontFamily = 'cursive'
        self._FantasyFontFamily = 'fantasy'
        self._MinimumFontSize = 8
        self._MinimumLogicalFontSize = 8
        self._DefaultFontSize = 16
        self._DefaultFixedFontSize = 13
        self._LoadsImagesAutomatically = True
        self._BlockNetworkImage = False
        self._BlockNetworkLoads = False
        self._JavaScriptEnabled = False
        self._AllowUniversalAccessFromFileURLs = False
        self._AllowFileAccessFromFileURLs = False
        self._PluginState = PluginState.OFF
        self._DatabasePath = None
        self._GeolocationDatabasePath = None
        self._DatabaseEnabled = False
        self._DomStorageEnabled = False
        self._GeolocationEnabled = True
        self._JavaScriptCanOpenWindowsAutomatically = False
        self._DefaultTextEncodingName = 'UTF-8'
        self._UserAgentString = self.getDefaultUserAgent(None)
        self._NeedInitialFocus = True
        self._RenderPriority = RenderPriority.NORMAL
        self._CacheMode = -1
        self._MixedContentMode = 1
        self._VideoOverlayForEmbeddedEncryptedVideoEnabled = False
        self._OffscreenPreRaster = False
        self._SafeBrowsingEnabled = True
        self._ForceDark = 1
        self._AlgorithmicDarkeningAllowed = False
        self._DisabledActionModeMenuItems = 0
        if view is not None:
            target = view.getContext().getApplicationInfo().targetSdkVersion
            self._AllowFileAccess = target < 30
            self._AllowFileAccessFromFileURLs = target < 16
            self._AllowUniversalAccessFromFileURLs = target < 16
            self._AcceptThirdPartyCookies = target < 21
            self._MixedContentMode = 0 if target < 21 else 1

    def _changed(self, name):
        view = self._view() if self._view is not None else None
        if view is not None:
            view._backend.update_settings(name)

    @staticmethod
    def getDefaultUserAgent(context):
        if objc.available():
            from onegram.emulation.android_webkit_backend_ios import default_user_agent
            return default_user_agent()
        return 'Onegram/1.0 (host; JavaScript unavailable)'

    def setTextSize(self, size):
        self.setTextZoom(size.value)

    def getTextSize(self):
        return min(TextSize.values(), key=lambda size: abs(size.value - self._TextZoom))

    def setPluginsEnabled(self, enabled):
        self.setPluginState(PluginState.ON if enabled else PluginState.OFF)

    def getPluginsEnabled(self):
        return self._PluginState != PluginState.OFF

    def setUseDoubleTree(self, use):
        pass

    def getUseDoubleTree(self):
        return False

    def setPluginsPath(self, path):
        pass

    def getPluginsPath(self):
        return ''

    def setAppCacheEnabled(self, enabled):
        pass

    def setAppCachePath(self, path):
        pass

    def setAppCacheMaxSize(self, size):
        pass

    def setNavDump(self, value):
        self._NavDump = bool(value)
        self._changed('NavDump')

    def getNavDump(self):
        return self._NavDump

    def setSupportZoom(self, value):
        self._SupportZoom = bool(value)
        self._changed('SupportZoom')

    def supportZoom(self):
        return self._SupportZoom

    def setMediaPlaybackRequiresUserGesture(self, value):
        self._MediaPlaybackRequiresUserGesture = bool(value)
        self._changed('MediaPlaybackRequiresUserGesture')

    def getMediaPlaybackRequiresUserGesture(self):
        return self._MediaPlaybackRequiresUserGesture

    def setBuiltInZoomControls(self, value):
        self._BuiltInZoomControls = bool(value)
        self._changed('BuiltInZoomControls')

    def getBuiltInZoomControls(self):
        return self._BuiltInZoomControls

    def setDisplayZoomControls(self, value):
        self._DisplayZoomControls = bool(value)
        self._changed('DisplayZoomControls')

    def getDisplayZoomControls(self):
        return self._DisplayZoomControls

    def setAllowFileAccess(self, value):
        self._AllowFileAccess = bool(value)
        self._changed('AllowFileAccess')

    def getAllowFileAccess(self):
        return self._AllowFileAccess

    def setAllowContentAccess(self, value):
        self._AllowContentAccess = bool(value)
        self._changed('AllowContentAccess')

    def getAllowContentAccess(self):
        return self._AllowContentAccess

    def setLoadWithOverviewMode(self, value):
        self._LoadWithOverviewMode = bool(value)
        self._changed('LoadWithOverviewMode')

    def getLoadWithOverviewMode(self):
        return self._LoadWithOverviewMode

    def setEnableSmoothTransition(self, value):
        self._EnableSmoothTransition = bool(value)
        self._changed('EnableSmoothTransition')

    def enableSmoothTransition(self):
        return self._EnableSmoothTransition

    def setUseWebViewBackgroundForOverscrollBackground(self, value):
        self._UseWebViewBackgroundForOverscrollBackground = bool(value)
        self._changed('UseWebViewBackgroundForOverscrollBackground')

    def getUseWebViewBackgroundForOverscrollBackground(self):
        return self._UseWebViewBackgroundForOverscrollBackground

    def setSaveFormData(self, value):
        self._SaveFormData = bool(value)
        self._changed('SaveFormData')

    def getSaveFormData(self):
        return self._SaveFormData

    def setSavePassword(self, value):
        self._SavePassword = bool(value)
        self._changed('SavePassword')

    def getSavePassword(self):
        return self._SavePassword

    def setTextZoom(self, value):
        self._TextZoom = value
        self._changed('TextZoom')

    def getTextZoom(self):
        return self._TextZoom

    def setAcceptThirdPartyCookies(self, value):
        self._AcceptThirdPartyCookies = bool(value)
        self._changed('AcceptThirdPartyCookies')

    def getAcceptThirdPartyCookies(self):
        return self._AcceptThirdPartyCookies

    def setDefaultZoom(self, value):
        self._DefaultZoom = value
        self._changed('DefaultZoom')

    def getDefaultZoom(self):
        return self._DefaultZoom

    def setLightTouchEnabled(self, value):
        self._LightTouchEnabled = bool(value)
        self._changed('LightTouchEnabled')

    def getLightTouchEnabled(self):
        return self._LightTouchEnabled

    def setUserAgent(self, value):
        self._UserAgent = value
        self._changed('UserAgent')

    def getUserAgent(self):
        return self._UserAgent

    def setUseWideViewPort(self, value):
        self._UseWideViewPort = bool(value)
        self._changed('UseWideViewPort')

    def getUseWideViewPort(self):
        return self._UseWideViewPort

    def setSupportMultipleWindows(self, value):
        self._SupportMultipleWindows = bool(value)
        self._changed('SupportMultipleWindows')

    def supportMultipleWindows(self):
        return self._SupportMultipleWindows

    def setLayoutAlgorithm(self, value):
        self._LayoutAlgorithm = value
        self._changed('LayoutAlgorithm')

    def getLayoutAlgorithm(self):
        return self._LayoutAlgorithm

    def setStandardFontFamily(self, value):
        self._StandardFontFamily = value
        self._changed('StandardFontFamily')

    def getStandardFontFamily(self):
        return self._StandardFontFamily

    def setFixedFontFamily(self, value):
        self._FixedFontFamily = value
        self._changed('FixedFontFamily')

    def getFixedFontFamily(self):
        return self._FixedFontFamily

    def setSansSerifFontFamily(self, value):
        self._SansSerifFontFamily = value
        self._changed('SansSerifFontFamily')

    def getSansSerifFontFamily(self):
        return self._SansSerifFontFamily

    def setSerifFontFamily(self, value):
        self._SerifFontFamily = value
        self._changed('SerifFontFamily')

    def getSerifFontFamily(self):
        return self._SerifFontFamily

    def setCursiveFontFamily(self, value):
        self._CursiveFontFamily = value
        self._changed('CursiveFontFamily')

    def getCursiveFontFamily(self):
        return self._CursiveFontFamily

    def setFantasyFontFamily(self, value):
        self._FantasyFontFamily = value
        self._changed('FantasyFontFamily')

    def getFantasyFontFamily(self):
        return self._FantasyFontFamily

    def setMinimumFontSize(self, value):
        self._MinimumFontSize = max(1, min(72, int(value)))
        self._changed('MinimumFontSize')

    def getMinimumFontSize(self):
        return self._MinimumFontSize

    def setMinimumLogicalFontSize(self, value):
        self._MinimumLogicalFontSize = max(1, min(72, int(value)))
        self._changed('MinimumLogicalFontSize')

    def getMinimumLogicalFontSize(self):
        return self._MinimumLogicalFontSize

    def setDefaultFontSize(self, value):
        self._DefaultFontSize = max(1, min(72, int(value)))
        self._changed('DefaultFontSize')

    def getDefaultFontSize(self):
        return self._DefaultFontSize

    def setDefaultFixedFontSize(self, value):
        self._DefaultFixedFontSize = max(1, min(72, int(value)))
        self._changed('DefaultFixedFontSize')

    def getDefaultFixedFontSize(self):
        return self._DefaultFixedFontSize

    def setLoadsImagesAutomatically(self, value):
        self._LoadsImagesAutomatically = bool(value)
        self._changed('LoadsImagesAutomatically')

    def getLoadsImagesAutomatically(self):
        return self._LoadsImagesAutomatically

    def setBlockNetworkImage(self, value):
        self._BlockNetworkImage = bool(value)
        self._changed('BlockNetworkImage')

    def getBlockNetworkImage(self):
        return self._BlockNetworkImage

    def setBlockNetworkLoads(self, value):
        self._BlockNetworkLoads = bool(value)
        self._changed('BlockNetworkLoads')

    def getBlockNetworkLoads(self):
        return self._BlockNetworkLoads

    def setJavaScriptEnabled(self, value):
        self._JavaScriptEnabled = bool(value)
        self._changed('JavaScriptEnabled')

    def getJavaScriptEnabled(self):
        return self._JavaScriptEnabled

    def setAllowUniversalAccessFromFileURLs(self, value):
        self._AllowUniversalAccessFromFileURLs = bool(value)
        self._changed('AllowUniversalAccessFromFileURLs')

    def getAllowUniversalAccessFromFileURLs(self):
        return self._AllowUniversalAccessFromFileURLs

    def setAllowFileAccessFromFileURLs(self, value):
        self._AllowFileAccessFromFileURLs = bool(value)
        self._changed('AllowFileAccessFromFileURLs')

    def getAllowFileAccessFromFileURLs(self):
        return self._AllowFileAccessFromFileURLs

    def setPluginState(self, value):
        self._PluginState = value
        self._changed('PluginState')

    def getPluginState(self):
        return self._PluginState

    def setDatabasePath(self, value):
        self._DatabasePath = value
        self._changed('DatabasePath')

    def getDatabasePath(self):
        return self._DatabasePath

    def setGeolocationDatabasePath(self, value):
        self._GeolocationDatabasePath = value
        self._changed('GeolocationDatabasePath')

    def setDatabaseEnabled(self, value):
        self._DatabaseEnabled = bool(value)
        self._changed('DatabaseEnabled')

    def getDatabaseEnabled(self):
        return self._DatabaseEnabled

    def setDomStorageEnabled(self, value):
        self._DomStorageEnabled = bool(value)
        self._changed('DomStorageEnabled')

    def getDomStorageEnabled(self):
        return self._DomStorageEnabled

    def setGeolocationEnabled(self, value):
        self._GeolocationEnabled = bool(value)
        self._changed('GeolocationEnabled')

    def setJavaScriptCanOpenWindowsAutomatically(self, value):
        self._JavaScriptCanOpenWindowsAutomatically = bool(value)
        self._changed('JavaScriptCanOpenWindowsAutomatically')

    def getJavaScriptCanOpenWindowsAutomatically(self):
        return self._JavaScriptCanOpenWindowsAutomatically

    def setDefaultTextEncodingName(self, value):
        self._DefaultTextEncodingName = value
        self._changed('DefaultTextEncodingName')

    def getDefaultTextEncodingName(self):
        return self._DefaultTextEncodingName

    def setUserAgentString(self, value):
        self._UserAgentString = value or self.getDefaultUserAgent(None)
        self._changed('UserAgentString')

    def getUserAgentString(self):
        return self._UserAgentString

    def setNeedInitialFocus(self, value):
        self._NeedInitialFocus = bool(value)
        self._changed('NeedInitialFocus')

    def setRenderPriority(self, value):
        self._RenderPriority = value
        self._changed('RenderPriority')

    def setCacheMode(self, value):
        self._CacheMode = value
        self._changed('CacheMode')

    def getCacheMode(self):
        return self._CacheMode

    def setMixedContentMode(self, value):
        self._MixedContentMode = value
        self._changed('MixedContentMode')

    def getMixedContentMode(self):
        return self._MixedContentMode

    def setVideoOverlayForEmbeddedEncryptedVideoEnabled(self, value):
        self._VideoOverlayForEmbeddedEncryptedVideoEnabled = bool(value)
        self._changed('VideoOverlayForEmbeddedEncryptedVideoEnabled')

    def getVideoOverlayForEmbeddedEncryptedVideoEnabled(self):
        return self._VideoOverlayForEmbeddedEncryptedVideoEnabled

    def setOffscreenPreRaster(self, value):
        self._OffscreenPreRaster = bool(value)
        self._changed('OffscreenPreRaster')

    def getOffscreenPreRaster(self):
        return self._OffscreenPreRaster

    def setSafeBrowsingEnabled(self, value):
        self._SafeBrowsingEnabled = bool(value)
        self._changed('SafeBrowsingEnabled')

    def getSafeBrowsingEnabled(self):
        return self._SafeBrowsingEnabled

    def setForceDark(self, value):
        self._ForceDark = value
        self._changed('ForceDark')

    def getForceDark(self):
        return self._ForceDark

    def setAlgorithmicDarkeningAllowed(self, value):
        self._AlgorithmicDarkeningAllowed = bool(value)
        self._changed('AlgorithmicDarkeningAllowed')

    def isAlgorithmicDarkeningAllowed(self):
        return self._AlgorithmicDarkeningAllowed

    def setDisabledActionModeMenuItems(self, value):
        self._DisabledActionModeMenuItems = value
        self._changed('DisabledActionModeMenuItems')

    def getDisabledActionModeMenuItems(self):
        return self._DisabledActionModeMenuItems


@java_class('android.webkit.CookieManager')
class CookieManager(JavaObject):
    _instance = None
    _file_scheme = False
    _lock = threading.RLock()

    def __init__(self):
        self._accept = True
        self._third_party = weakref.WeakKeyDictionary()
        if objc.available():
            from onegram.emulation.android_webkit_backend_ios import CookieStore
        else:
            from onegram.emulation.android_webkit_backend_host import CookieStore
        self._store = CookieStore()

    @staticmethod
    def getInstance():
        with CookieManager._lock:
            if CookieManager._instance is None:
                CookieManager._instance = CookieManager()
                WebView._initialized = True
            return CookieManager._instance

    def clone(self):
        raise jcollections._exc('java.lang.CloneNotSupportedException', "doesn't implement Cloneable")

    def setAcceptCookie(self, accept):
        self._accept = bool(accept)
        self._store.set_accept(self._accept)

    def acceptCookie(self):
        return self._accept

    def setAcceptThirdPartyCookies(self, webview, accept):
        self._third_party[webview] = bool(accept)
        webview._backend.update_settings('AcceptThirdPartyCookies')

    def acceptThirdPartyCookies(self, webview):
        return self._third_party.get(webview, webview.getSettings().getAcceptThirdPartyCookies())

    def _url(self, url):
        if url is None:
            return None
        if url.startswith('file:'):
            return 'http://file.local/' + urlsplit(url).path.lstrip('/') if self._file_scheme else None
        return url

    def setCookie(self, url, value, callback=None):
        with self._lock:
            url = self._url(url)
            success = bool(self._accept and url is not None and value is not None and self._store.set(url, value))
        _deliver(callback, success)

    def getCookie(self, url, privateBrowsing=False):
        if not isinstance(url, str) and url is not None:
            url = url.toString()
        url = self._url(url)
        with self._lock:
            return self._store.get(url) if url is not None else None

    def removeSessionCookie(self):
        self.removeSessionCookies(None)

    def removeSessionCookies(self, callback):
        with self._lock:
            removed = self._store.remove(session_only=True)
        _deliver(callback, removed)

    def removeAllCookie(self):
        self.removeAllCookies(None)

    def removeAllCookies(self, callback):
        with self._lock:
            removed = self._store.remove()
        _deliver(callback, removed)

    def hasCookies(self, privateBrowsing=False):
        with self._lock:
            return self._store.has_cookies()

    def removeExpiredCookie(self):
        with self._lock:
            self._store.expire()

    def flush(self):
        with self._lock:
            self._store.flush()

    @staticmethod
    def allowFileSchemeCookies():
        return CookieManager._file_scheme

    @staticmethod
    def setAcceptFileSchemeCookies(accept):
        if CookieManager._instance is None:
            CookieManager._file_scheme = bool(accept)


@java_class('android.webkit.WebStorage')
class WebStorage(JavaObject):
    _instance = None

    @java_interface('android.webkit.WebStorage$QuotaUpdater')
    class QuotaUpdater(JavaObject):
        def updateQuota(self, newQuota):
            _abstract('WebStorage.QuotaUpdater.updateQuota')

    @java_class('android.webkit.WebStorage$Origin')
    class Origin(JavaObject):
        def __init__(self, origin, quota=0, usage=0):
            self._origin = origin
            self._quota = quota
            self._usage = usage

        def getOrigin(self):
            return self._origin

        def getQuota(self):
            return self._quota

        def getUsage(self):
            return self._usage

    def __init__(self):
        self._origins = {}

    @staticmethod
    def getInstance():
        if WebStorage._instance is None:
            WebStorage._instance = WebStorage()
            WebView._initialized = True
        return WebStorage._instance

    def _read_origins(self):
        if objc.available():
            from onegram.emulation.android_webkit_backend_ios import read_storage
            return {origin: WebStorage.Origin(origin, quota, usage) for origin, (quota, usage) in read_storage().items()}
        return self._origins

    def getOrigins(self, callback):
        _deliver(callback, jcollections.HashMap(self._read_origins()))

    def getUsageForOrigin(self, origin, callback):
        item = self._read_origins().get(origin)
        _deliver(callback, item.getUsage() if item is not None else 0)

    def getQuotaForOrigin(self, origin, callback):
        item = self._read_origins().get(origin)
        _deliver(callback, item.getQuota() if item is not None else 0)

    def setQuotaForOrigin(self, origin, quota):
        pass

    def deleteOrigin(self, origin):
        if objc.available():
            from onegram.emulation.android_webkit_backend_ios import delete_storage
            delete_storage(origin)
        self._origins.pop(origin, None)

    def deleteAllData(self):
        if objc.available():
            from onegram.emulation.android_webkit_backend_ios import delete_storage
            delete_storage(None)
        self._origins.clear()


@java_class('android.webkit.WebHistoryItem')
class WebHistoryItem(JavaObject):
    def __init__(self, url, original_url, title, favicon=None):
        self._url = url
        self._original_url = original_url
        self._title = title
        self._favicon = favicon

    def getUrl(self):
        return self._url

    def getOriginalUrl(self):
        return self._original_url

    def getTitle(self):
        return self._title

    def getFavicon(self):
        return self._favicon

    def getId(self):
        return -1

    def clone(self):
        return WebHistoryItem(self._url, self._original_url, self._title, self._favicon)


@java_class('android.webkit.WebBackForwardList')
class WebBackForwardList(JavaObject):
    def __init__(self, entries=(), index=-1):
        self._items = tuple(WebHistoryItem(entry.url, entry.original_url, entry.title) for entry in entries)
        self._index = index

    def getCurrentItem(self):
        return self.getItemAtIndex(self._index)

    def getCurrentIndex(self):
        return self._index

    def getItemAtIndex(self, index):
        return self._items[index] if 0 <= index < len(self._items) else None

    def getSize(self):
        return len(self._items)

    def clone(self):
        result = WebBackForwardList()
        result._items = tuple(item.clone() for item in self._items)
        result._index = self._index
        return result


@dataclass
class _Page:
    url: str
    original_url: str
    base_url: str = 'about:blank'
    data: bytes | None = None
    mime_type: str = 'text/html'
    encoding: str = 'UTF-8'
    method: str = 'GET'
    headers: dict = field(default_factory=dict)
    post_data: bytes | None = None
    title: str = ''
    text: str = ''
    content_width: int = 0
    content_height: int = 0


def _interface_methods(instance):
    methods = {}
    signatures = set()
    python_names = set()
    for cls in type(instance).__mro__:
        for member in cls.__dict__.get('__java_methods__', ()):
            name = member.getName()
            signature = (name, member.parameter_types)
            if name in python_names or signature in signatures or not (member.getModifiers() & jvm.Modifier.PUBLIC):
                continue
            signatures.add(signature)
            if member.isAnnotationPresent(JavascriptInterface.__javaclass__):
                methods.setdefault(name, []).append(member)
        for name, value in cls.__dict__.items():
            if name in python_names or any(signature[0] == name for signature in signatures):
                continue
            function = value.__func__ if isinstance(value, (staticmethod, classmethod)) else value
            if not inspect.isfunction(function):
                continue
            python_names.add(name)
            if function.__dict__.get('__javascript_interface__', False) and not name.startswith('_'):
                methods[name] = [value.__get__(instance, type(instance))]
    return methods


def _client_request(client, name, view, request):
    for cls in type(client).__mro__:
        value = cls.__dict__.get(name)
        if inspect.isfunction(value):
            signature = value.__dict__.get('__java_signature__')
            if signature is not None and len(signature[0]) == 2 and jvm.find_class(signature[0][1]) == WebResourceRequest.__javaclass__:
                return value(client, view, request)
            parameters = tuple(inspect.signature(value).parameters.values())
            if len(parameters) == 3 and parameters[2].annotation is WebResourceRequest:
                return value(client, view, request)
            return value(client, view, request.getUrl().toString())
        if value is not None:
            for member in cls.__dict__.get('__java_methods__', ()):
                if member.getName() == name and member.parameter_types == ('android.webkit.WebView', 'android.webkit.WebResourceRequest'):
                    return member.invoke(client, view, request)
            return getattr(client, name)(view, request.getUrl().toString())
    raise TypeError('Invalid WebViewClient: ' + name)


def _client_error(client, view, code, description, url):
    for cls in type(client).__mro__:
        value = cls.__dict__.get('onReceivedError')
        if inspect.isfunction(value):
            parameters = tuple(inspect.signature(value).parameters.values())
            if len(parameters) == 4:
                return value(client, view, _ResourceRequest(url), _ResourceError(code, description))
            return value(client, view, code, description, url)
        if value is not None:
            for member in cls.__dict__.get('__java_methods__', ()):
                if member.getName() == 'onReceivedError' and member.getParameterCount() == 3:
                    return member.invoke(client, view, _ResourceRequest(url), _ResourceError(code, description))
            return client.onReceivedError(view, code, description, url)
    raise TypeError('Invalid WebViewClient: onReceivedError')


def _console_callback(client, message):
    for cls in type(client).__mro__:
        value = cls.__dict__.get('onConsoleMessage')
        if inspect.isfunction(value):
            if len(inspect.signature(value).parameters) == 4:
                return value(client, message.message(), message.lineNumber(), message.sourceId())
            return value(client, message)
        if value is not None:
            for member in cls.__dict__.get('__java_methods__', ()):
                if member.getName() == 'onConsoleMessage' and member.getParameterCount() == 1:
                    return member.invoke(client, message)
            return client.onConsoleMessage(message.message(), message.lineNumber(), message.sourceId())
    raise TypeError('Invalid WebChromeClient: onConsoleMessage')


@java_class('android.webkit.WebView')
class WebView(AbsoluteLayout):
    SCHEME_TEL = 'tel:'
    SCHEME_MAILTO = 'mailto:'
    SCHEME_GEO = 'geo:0,0?q='
    RENDERER_PRIORITY_WAIVED = 0
    RENDERER_PRIORITY_BOUND = 1
    RENDERER_PRIORITY_IMPORTANT = 2
    _instances = weakref.WeakSet()
    _timers_paused = False
    _debugging = False
    _disabled = False
    _initialized = False
    _data_suffix = None

    @java_class('android.webkit.WebView$HitTestResult')
    class HitTestResult(JavaObject):
        UNKNOWN_TYPE = 0
        ANCHOR_TYPE = 1
        PHONE_TYPE = 2
        GEO_TYPE = 3
        EMAIL_TYPE = 4
        IMAGE_TYPE = 5
        IMAGE_ANCHOR_TYPE = 6
        SRC_ANCHOR_TYPE = 7
        SRC_IMAGE_ANCHOR_TYPE = 8
        EDIT_TEXT_TYPE = 9

        def __init__(self):
            self._type = 0
            self._extra = None

        def getType(self):
            return self._type

        def getExtra(self):
            return self._extra

        def setType(self, value):
            self._type = value

        def setExtra(self, extra):
            self._extra = extra

    @java_class('android.webkit.WebView$WebViewTransport')
    class WebViewTransport(JavaObject):
        def __init__(self):
            self._webview = None

        def setWebView(self, webview):
            self._webview = webview

        def getWebView(self):
            return self._webview

    @java_interface('android.webkit.WebView$FindListener')
    class FindListener(JavaObject):
        def onFindResultReceived(self, activeMatchOrdinal, numberOfMatches, isDoneCounting):
            _abstract('WebView.FindListener.onFindResultReceived')

    @java_class('android.webkit.WebView$VisualStateCallback')
    class VisualStateCallback(JavaObject):
        def onComplete(self, requestId):
            _abstract('WebView.VisualStateCallback.onComplete')

    @java_interface('android.webkit.WebView$PictureListener')
    class PictureListener(JavaObject):
        def onNewPicture(self, view, picture):
            _abstract('WebView.PictureListener.onNewPicture')

    def __init__(self, context, attributes=None, style=0, style_resource=0, privateBrowsing=False):
        if context is None:
            raise jcollections._exc('java.lang.IllegalArgumentException', 'Invalid context argument')
        if self._disabled:
            raise jcollections._exc('java.lang.IllegalStateException', 'WebView.disableWebView() was called: WebView is disabled')
        AbsoluteLayout.__init__(self, context, attributes, style, style_resource)
        self._settings = WebSettings(self)
        self._client = WebViewClient()
        self._chrome = None
        self._download_listener = None
        self._find_listener = None
        self._picture_listener = None
        self._interfaces = {}
        self._active_interfaces = {}
        self._history = []
        self._index = -1
        self._page = None
        self._progress = 0
        self._destroyed = False
        self._paused = False
        self._loading = False
        self._generation = 0
        self._scale_factor = 1.0
        self._initial_scale = 0
        self._background_color = 0xffffffff
        self._find_matches = 0
        self._find_ordinal = 0
        self._find_text = ''
        self._certificate = None
        self._http_auth = {}
        self._renderer_priority = 2
        self._waive_priority = False
        self._render_client = None
        self._text_classifier = None
        self._network_available = True
        self._horizontal_overlay = True
        self._vertical_overlay = False
        self._visual_callbacks = []
        self._last_title = None
        if objc.available():
            from onegram.emulation.android_webkit_backend_ios import Backend
        else:
            from onegram.emulation.android_webkit_backend_host import Backend
        self._backend = Backend(self)
        WebView._initialized = True
        self._instances.add(self)
        self.setFocusable(True)

    def _create_control(self):
        return self._backend.create_control()

    def _apply_native(self, native):
        self._backend.apply_native()
        self._native_frame_changed()

    def _native_frame_changed(self):
        control = self.__dict__.get('_control')
        if control is not None:
            control.send('setFrame:', uikit.rect_px(self.mPaddingLeft, self.mPaddingTop,
                         max(self.mPaddingLeft, self.getWidth() - self.mPaddingRight),
                         max(self.mPaddingTop, self.getHeight() - self.mPaddingBottom)))

    def _navigate(self, page, mode='new', index=None):
        if self._destroyed:
            return
        self._generation += 1
        self._loading = True
        self._progress = 0
        self._last_title = None
        self._active_interfaces = {name: (instance, _interface_methods(instance)) for name, instance in self._interfaces.items()}
        if mode == 'new':
            del self._history[self._index + 1:]
            self._history.append(page)
            self._index = len(self._history) - 1
        elif mode == 'history':
            self._index = index
        self._page = page
        self._backend.load(page, mode)

    def _started(self):
        if self._destroyed or not self._loading:
            return
        generation = self._generation
        self._client.onPageStarted(self, self._page.url, None)
        if generation == self._generation and self._loading:
            self._set_progress(10)

    def _set_progress(self, progress):
        if progress != self._progress:
            self._progress = progress
            if self._chrome is not None:
                self._chrome.onProgressChanged(self, progress)

    def _received_title(self, title):
        if self._page is not None:
            self._page.title = title
        if title != self._last_title:
            self._last_title = title
            if self._chrome is not None:
                self._chrome.onReceivedTitle(self, title)

    def _finished(self, title, text='', width=0, height=0):
        if self._destroyed or not self._loading:
            return
        generation = self._generation
        self._page.title = title
        self._page.text = text
        self._page.content_width = width
        self._page.content_height = height
        self._loading = False
        self._received_title(title)
        if generation != self._generation:
            return
        self._set_progress(100)
        if generation != self._generation:
            return
        self._client.onPageCommitVisible(self, self._page.url)
        if generation != self._generation:
            return
        self._client.doUpdateVisitedHistory(self, self._page.url, self._backend.is_reload)
        if generation != self._generation:
            return
        callbacks, self._visual_callbacks = self._visual_callbacks, []
        self._client.onPageFinished(self, self._page.url)
        for request_id, callback in callbacks:
            callback.onComplete(request_id)

    def _failed(self, code, description, url):
        if self._destroyed or not self._loading:
            return
        generation = self._generation
        _client_error(self._client, self, code, description, url)
        if generation == self._generation:
            self._finished(self._page.title)

    def loadUrl(self, url, additionalHttpHeaders=None):
        if url is None:
            return
        url = str(url)
        if url.startswith('javascript:'):
            if self._settings.getJavaScriptEnabled():
                self._backend.evaluate(unquote(url[11:]), None)
            return
        self._navigate(_Page(url or 'about:blank', url or 'about:blank', base_url=url or 'about:blank', headers=_map(additionalHttpHeaders)))

    def postUrl(self, url, postData):
        if not URLUtil.isNetworkUrl(url):
            self.loadUrl(url)
            return
        self._navigate(_Page(url, url, base_url=url, method='POST', post_data=_bytes(postData),
                             headers={'Content-Type': 'application/x-www-form-urlencoded'}))

    def loadData(self, data, mimeType=None, encoding=None):
        self._load_data(None, data, mimeType, encoding, None, True)

    def loadDataWithBaseURL(self, baseUrl, data, mimeType=None, encoding=None, historyUrl=None):
        self._load_data(baseUrl, data, mimeType, encoding, historyUrl, False)

    def _load_data(self, baseUrl, data, mimeType, encoding, historyUrl, _plain_data):
        import base64
        mime = mimeType or 'text/html'
        data = data or ''
        is_data = bool(baseUrl and baseUrl.startswith('data:'))
        if _plain_data or is_data:
            if encoding == 'base64':
                try:
                    payload = base64.b64decode(data, validate=False)
                except ValueError:
                    payload = b''
                url = 'data:' + mime + ';base64,' + data
            else:
                payload = unquote(data.split('#', 1)[0]).encode('UTF-8')
                url = 'data:' + mime + ',' + data
            page = _Page(url, url, base_url=url, data=payload, mime_type=mime)
        else:
            base_url = baseUrl or 'about:blank'
            url = historyUrl or 'about:blank'
            page = _Page(url, url, base_url=base_url, data=data.encode('UTF-8'), mime_type=mime)
        self._navigate(page)

    def evaluateJavascript(self, script, resultCallback=None):
        if not self._destroyed:
            self._backend.evaluate(script, resultCallback)

    def addJavascriptInterface(self, object, name):
        if object is not None:
            self._interfaces[str(name)] = object

    def removeJavascriptInterface(self, name):
        self._interfaces.pop(name, None)

    def _dispatch_interface(self, name, method, arguments):
        instance, methods = self._active_interfaces[name]
        candidates = methods[method]
        for candidate in candidates:
            if isinstance(candidate, jvm.Method):
                if candidate.accepts(arguments):
                    return candidate.invoke(instance, *arguments)
            else:
                inspect.signature(candidate).bind(*arguments)
                return candidate(*arguments)
        raise TypeError('No matching JavascriptInterface overload: ' + method)

    def reload(self):
        if self._page is not None:
            self._navigate(self._page, 'reload')

    def stopLoading(self):
        self._generation += 1
        self._loading = False
        self._backend.stop()

    def canGoBack(self):
        return self.canGoBackOrForward(-1)

    def canGoForward(self):
        return self.canGoBackOrForward(1)

    def canGoBackOrForward(self, steps):
        return not self._destroyed and 0 <= self._index + steps < len(self._history)

    def goBack(self):
        self.goBackOrForward(-1)

    def goForward(self):
        self.goBackOrForward(1)

    def goBackOrForward(self, steps):
        if self.canGoBackOrForward(steps):
            index = self._index + steps
            self._navigate(self._history[index], 'history', index)

    def getUrl(self):
        return self._page.url if self._page is not None else None

    def getOriginalUrl(self):
        return self._page.original_url if self._page is not None else None

    def getTitle(self):
        return self._page.title if self._page is not None else None

    def getProgress(self):
        return self._progress

    def getSettings(self):
        return self._settings

    def setWebViewClient(self, client):
        self._client = client if client is not None else WebViewClient()

    def getWebViewClient(self):
        return self._client

    def setWebChromeClient(self, client):
        self._chrome = client

    def getWebChromeClient(self):
        return self._chrome

    def setDownloadListener(self, listener):
        self._download_listener = listener

    def clearCache(self, includeDiskFiles):
        self._backend.clear_cache(includeDiskFiles)

    def clearHistory(self):
        self._history = [self._page] if self._page is not None else []
        self._index = len(self._history) - 1
        self._backend.clear_history()

    def destroy(self):
        if self._destroyed:
            return
        self.stopLoading()
        self._destroyed = True
        self._backend.destroy()
        self._interfaces.clear()
        self._active_interfaces.clear()
        self._visual_callbacks.clear()
        self._instances.discard(self)
        self._client = WebViewClient()
        self._chrome = None
        self._download_listener = None

    def setBackgroundColor(self, color):
        self._background_color = color
        View.setBackgroundColor(self, color)
        self._backend.apply_native()

    def onPause(self):
        self._paused = True
        self._backend.pause(True)

    def onResume(self):
        self._paused = False
        self._backend.pause(False)

    def isPaused(self):
        return self._paused

    def pauseTimers(self):
        for view in tuple(self._instances):
            view._backend.pause_timers(True)
        WebView._timers_paused = True

    def resumeTimers(self):
        for view in tuple(self._instances):
            view._backend.pause_timers(False)
        WebView._timers_paused = False

    def setFindListener(self, listener):
        self._find_listener = listener

    def findAllAsync(self, find):
        self._find_text = find or ''
        self._find_matches = self._backend.find(self._find_text)
        self._find_ordinal = 0
        if self._find_listener is not None:
            self._find_listener.onFindResultReceived(0, self._find_matches, True)

    def findAll(self, find):
        self.findAllAsync(find)
        return self._find_matches

    def findNext(self, forward):
        if self._find_matches:
            self._find_ordinal = (self._find_ordinal + (1 if forward else -1)) % self._find_matches
            self._backend.select_match(self._find_ordinal)
        if self._find_listener is not None:
            self._find_listener.onFindResultReceived(self._find_ordinal, self._find_matches, True)

    def clearMatches(self):
        self._find_text = ''
        self._find_matches = 0
        self._find_ordinal = 0
        self._backend.find('')

    def copyBackForwardList(self):
        return WebBackForwardList(self._history, self._index)

    def getHitTestResult(self):
        return self._backend.hit_test()

    def getContentHeight(self):
        return self._page.content_height if self._page is not None else 0

    def getContentWidth(self):
        return self._page.content_width if self._page is not None else 0

    def getScale(self):
        return self._scale_factor

    def setInitialScale(self, scaleInPercent):
        self._initial_scale = scaleInPercent
        self._backend.update_settings('InitialScale')

    def zoomBy(self, zoomFactor):
        if zoomFactor < 0.01:
            raise jcollections._exc('java.lang.IllegalArgumentException', 'zoomFactor must be greater than 0.01.')
        if zoomFactor > 100:
            raise jcollections._exc('java.lang.IllegalArgumentException', 'zoomFactor must be less than 100.')
        old = self._scale_factor
        self._scale_factor = max(0.25, min(5.0, old * zoomFactor))
        self._backend.zoom(self._scale_factor)
        if old != self._scale_factor:
            self._client.onScaleChanged(self, old, self._scale_factor)

    def canZoomIn(self):
        return self._scale_factor < 5.0

    def canZoomOut(self):
        return self._scale_factor > 0.25

    def zoomIn(self):
        if not self.canZoomIn():
            return False
        self.zoomBy(1.25)
        return True

    def zoomOut(self):
        if not self.canZoomOut():
            return False
        self.zoomBy(0.8)
        return True

    def postVisualStateCallback(self, requestId, callback):
        if self._loading:
            self._visual_callbacks.append((requestId, callback))
        else:
            native_views.post(lambda: callback.onComplete(requestId))

    def setNetworkAvailable(self, networkUp):
        self._network_available = bool(networkUp)
        self._backend.update_settings('NetworkAvailable')

    def saveState(self, outState):
        if outState is None or not self._history:
            return None
        from dataclasses import asdict
        import base64
        pages = []
        for page in self._history:
            row = asdict(page)
            row['data'] = base64.b64encode(page.data).decode('ASCII') if page.data is not None else None
            row['post_data'] = base64.b64encode(page.post_data).decode('ASCII') if page.post_data is not None else None
            pages.append(row)
        outState.putString('onegram.webkit.history', json.dumps({'pages': pages, 'index': self._index}))
        return self.copyBackForwardList()

    def restoreState(self, inState):
        import base64
        if inState is None:
            return None
        state = inState.getString('onegram.webkit.history')
        if state is None:
            return None
        try:
            saved = json.loads(state)
            pages = []
            for row in saved['pages']:
                for name in ('data', 'post_data'):
                    row[name] = base64.b64decode(row[name]) if row[name] is not None else None
                pages.append(_Page(**row))
            index = saved['index']
            if not isinstance(index, int) or not 0 <= index < len(pages):
                return None
        except (ValueError, KeyError, TypeError):
            return None
        self._history = pages
        self._navigate(pages[index], 'history', index)
        return self.copyBackForwardList()

    def pageUp(self, top):
        return self._backend.scroll_page(False, top)

    def pageDown(self, bottom):
        return self._backend.scroll_page(True, bottom)

    def clearView(self):
        self._backend.clear_view()

    def capturePicture(self):
        _unsupported('Capturing an Android Picture')

    def createPrintDocumentAdapter(self, documentName=None):
        _unsupported('Android PrintDocumentAdapter')

    def createWebMessageChannel(self):
        _unsupported('WebMessagePort')

    def postWebMessage(self, message, targetOrigin):
        _unsupported('WebMessagePort')

    def saveWebArchive(self, filename, autoname=False, callback=None):
        _unsupported('Saving an MHTML WebArchive')

    def getFavicon(self):
        return None

    def getCertificate(self):
        return self._certificate

    def setCertificate(self, certificate):
        self._certificate = certificate

    def getTouchIconUrl(self):
        return None

    def getVisibleTitleHeight(self):
        return 0

    def setHttpAuthUsernamePassword(self, host, realm, username, password):
        self._http_auth[host, realm] = (username, password)

    def getHttpAuthUsernamePassword(self, host, realm):
        pair = self._http_auth.get((host, realm))
        return jvm.array_type('java.lang.String')(pair) if pair is not None else None

    def savePassword(self, host, username, password):
        pass

    def clearFormData(self):
        self._backend.clear_form_data()

    def clearSslPreferences(self):
        pass

    @staticmethod
    def clearClientCertPreferences(onCleared):
        if onCleared is not None:
            onCleared.run()

    def freeMemory(self):
        self.clearCache(False)

    def setPictureListener(self, listener):
        if listener is not None:
            _unsupported('PictureListener')
        self._picture_listener = None

    def requestFocusNodeHref(self, hrefMsg):
        if hrefMsg is not None:
            result = self.getHitTestResult()
            bundle = hrefMsg.getData()
            bundle.putString('url', result.getExtra() if result.getType() in (7, 8) else None)
            bundle.putString('title', self.getTitle())
            bundle.putString('src', result.getExtra() if result.getType() in (5, 8) else None)
            hrefMsg.sendToTarget()

    def requestImageRef(self, msg):
        if msg is not None:
            result = self.getHitTestResult()
            msg.getData().putString('url', result.getExtra() if result.getType() in (5, 8) else None)
            msg.sendToTarget()

    def documentHasImages(self, response):
        response.arg1 = 1 if self._backend.has_images() else 0
        response.sendToTarget()

    def setHorizontalScrollbarOverlay(self, overlay):
        self._horizontal_overlay = bool(overlay)

    def setVerticalScrollbarOverlay(self, overlay):
        self._vertical_overlay = bool(overlay)

    def overlayHorizontalScrollbar(self):
        return self._horizontal_overlay

    def overlayVerticalScrollbar(self):
        return self._vertical_overlay

    def isPrivateBrowsingEnabled(self):
        return False

    def showFindDialog(self, text, showIme):
        if text is not None:
            self.findAllAsync(text)
        return False

    def invokeZoomPicker(self):
        if self._settings.getBuiltInZoomControls():
            self._backend.update_settings('ZoomPicker')

    def setMapTrackballToArrowKeys(self, setMap):
        pass

    def flingScroll(self, vx, vy):
        self._backend.fling(vx, vy)

    def shouldDelayChildPressedState(self):
        return True

    def onChildViewAdded(self, parent, child):
        pass

    def onChildViewRemoved(self, parent, child):
        pass

    def onGlobalFocusChanged(self, oldFocus, newFocus):
        pass

    def setRendererPriorityPolicy(self, rendererRequestedPriority, waivedWhenNotVisible):
        self._renderer_priority = rendererRequestedPriority
        self._waive_priority = bool(waivedWhenNotVisible)

    def getRendererRequestedPriority(self):
        return self._renderer_priority

    def getRendererPriorityWaivedWhenNotVisible(self):
        return self._waive_priority

    def getWebViewRenderProcess(self):
        return None

    def setWebViewRenderProcessClient(self, *arguments):
        self._render_client = arguments[-1]

    def getWebViewRenderProcessClient(self):
        return self._render_client

    def setTextClassifier(self, classifier):
        self._text_classifier = classifier

    def getTextClassifier(self):
        if self._text_classifier is None:
            _unsupported('Android TextClassifier')
        return self._text_classifier

    def getWebViewLooper(self):
        from onegram.emulation.android_os import Looper
        return Looper.getMainLooper()

    @staticmethod
    def getWebViewClassLoader():
        from onegram.emulation.java_lang import ClassLoader
        return ClassLoader.getSystemClassLoader()

    @staticmethod
    def getCurrentWebViewPackage():
        return None

    @staticmethod
    def setWebContentsDebuggingEnabled(enabled):
        WebView._debugging = bool(enabled)
        for view in tuple(WebView._instances):
            view._backend.set_debugging(enabled)

    @staticmethod
    def setDataDirectorySuffix(suffix):
        if WebView._initialized:
            raise jcollections._exc('java.lang.IllegalStateException', "Can't set data directory suffix: WebView already initialized")
        if '/' in suffix:
            raise jcollections._exc('java.lang.IllegalArgumentException', 'Suffix ' + suffix + ' contains a path separator')
        if objc.available():
            _unsupported('Isolating UIWebView data directories')
        WebView._data_suffix = suffix

    @staticmethod
    def disableWebView():
        if WebView._initialized:
            raise jcollections._exc('java.lang.IllegalStateException', "Can't disable WebView: WebView already initialized")
        WebView._disabled = True

    @staticmethod
    def enableSlowWholeDocumentDraw():
        pass

    @staticmethod
    def startSafeBrowsing(context, callback):
        _deliver(callback, False)

    @staticmethod
    def setSafeBrowsingWhitelist(hosts, callback):
        _deliver(callback, False)

    @staticmethod
    def getSafeBrowsingPrivacyPolicyUrl():
        return Uri.parse('https://www.google.com/chrome/browser/privacy/whitepaper.html#malware')

    @staticmethod
    def findAddress(addr):
        if addr is None:
            raise jcollections._exc('java.lang.NullPointerException', 'addr is null')
        _unsupported('Detecting US postal addresses')
