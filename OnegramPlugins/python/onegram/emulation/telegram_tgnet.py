import threading

from onegram.protected_updates import contains_protected_data
from onegram import jvm, scope, tl
from onegram.jvm import JavaObject, java_class, java_interface

try:
    import _onegram
except ImportError:
    _onegram = None


tl.install()
TLRPC = jvm.python_class('org.telegram.tgnet.TLRPC')


@java_interface('org.telegram.tgnet.RequestDelegate')
class RequestDelegate(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def run(self, response, error):
        pass


@java_interface('org.telegram.tgnet.RequestDelegateTimestamp')
class RequestDelegateTimestamp(JavaObject):
    def run(self, response, error, timestamp):
        pass


@java_interface('org.telegram.tgnet.QuickAckDelegate')
class QuickAckDelegate(JavaObject):
    def run(self):
        pass


def _invoke_delegate(delegate, response, error, timestamp):
    if delegate is None:
        return
    if isinstance(delegate, RequestDelegateTimestamp):
        delegate.run(response, error, timestamp)
    elif hasattr(delegate, 'run') and not isinstance(delegate, type):
        delegate.run(response, error)
    else:
        delegate(response, error)


@java_class('org.telegram.tgnet.ConnectionsManager')
class ConnectionsManager(JavaObject):
    RequestFlagEnableUnauthorized = 1
    RequestFlagFailOnServerErrors = 2
    RequestFlagCanCompress = 4
    RequestFlagWithoutLogin = 8
    RequestFlagTryDifferentDc = 16
    RequestFlagForceDownload = 32
    RequestFlagInvokeAfter = 64
    RequestFlagNeedQuickAck = 128
    RequestFlagDoNotWaitFloodWait = 1024
    RequestFlagListenAfterCancel = 2048
    RequestFlagFailOnServerErrorsExceptFloodWait = 65536
    ConnectionTypeGeneric = 1
    ConnectionTypeDownload = 2
    ConnectionTypeUpload = 4
    ConnectionTypePush = 8
    ConnectionTypeDownload2 = 2 | (1 << 16)
    FileTypePhoto = 0x01000000
    FileTypeVideo = 0x02000000
    FileTypeAudio = 0x03000000
    FileTypeFile = 0x04000000
    ConnectionStateConnecting = 1
    ConnectionStateWaitingForNetwork = 2
    ConnectionStateConnected = 3
    ConnectionStateConnectingToProxy = 4
    ConnectionStateUpdating = 5
    DEFAULT_DATACENTER_ID = 2147483647

    _instances = {}
    _lock = threading.Lock()

    def __init__(self, account=0):
        self.currentAccount = account
        self._requests = {}

    @staticmethod
    def getInstance(account):
        with ConnectionsManager._lock:
            instance = ConnectionsManager._instances.get(account)
            if instance is None:
                instance = ConnectionsManager(account)
                ConnectionsManager._instances[account] = instance
            return instance

    def sendRequest(self, request, delegate=None, *arguments):
        flags = 0
        for argument in arguments:
            if isinstance(argument, int) and not isinstance(argument, bool):
                flags = argument
                break
        if _onegram is None:
            raise RuntimeError('The Telegram connection is not available')
        if contains_protected_data(request):
            raise PermissionError('Protected Telegram request')
        payload = request.toByteArray()
        account = self.currentAccount
        context = scope.capture()

        def complete(data, error_code, error_text):
            response = None
            error = None
            if error_text is not None:
                error = tl.make_error(error_code, error_text)
            elif data is not None:
                try:
                    response = tl.deserialize_response(request, data)
                    if contains_protected_data(response):
                        response = None
                        error = tl.make_error(403, 'PLUGIN_PROTECTED_RESPONSE')
                except Exception as failure:
                    error = tl.make_error(500, 'TL_PARSING_ERROR: %s' % failure)
            import time as _time
            context.run(_run_delegate, account, delegate, response, error, int(_time.time()))

        return _onegram.send_request(account, payload, complete, flags)

    def cancelRequest(self, token, notify_server=True):
        if _onegram is not None:
            _onegram.cancel_request(int(token))

    def getCurrentTime(self):
        import time as _time
        return int(_time.time())

    def getCurrentTimeMillis(self):
        import time as _time
        return int(_time.time() * 1000)

    def getConnectionState(self):
        return ConnectionsManager.ConnectionStateConnected

    def getCurrentDatacenterId(self):
        return 2

    def isTestBackend(self):
        return False

    @staticmethod
    def generateClassGuid():
        with ConnectionsManager._lock:
            ConnectionsManager._guid = getattr(ConnectionsManager, '_guid', 0) + 1
            return ConnectionsManager._guid


def _run_delegate(account, delegate, response, error, timestamp):
    from onegram import sink
    try:
        with scope.account(account):
            _invoke_delegate(delegate, response, error, timestamp)
    except Exception:
        import traceback
        sink.write(6, 'pysdk', 'Request callback failed\n' + traceback.format_exc())
