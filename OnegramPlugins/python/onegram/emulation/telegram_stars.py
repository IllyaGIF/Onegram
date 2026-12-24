import threading
import time

from onegram.emulation.android_app import _call
from onegram.jvm import JavaObject, java_class, java_interface, signature, variants

_BALANCE_LIFETIME = 60.0


@java_interface('org.telegram.ui.Stars.StarsController$IGiftsList')
class IGiftsList(JavaObject):
    pass


@java_class('org.telegram.ui.Stars.StarsController')
class StarsController(JavaObject):
    IGiftsList = IGiftsList
    _instances = {}
    _instances_lock = threading.Lock()

    def __init__(self, account, ton=False):
        self.currentAccount = int(account)
        self.ton = bool(ton)
        self._lock = threading.Lock()
        self._balance = self._empty()
        self._loaded_at = None
        self._loading = False
        self._waiting = []

    @staticmethod
    def getInstance(account, ton=False):
        key = (int(account), bool(ton))
        with StarsController._instances_lock:
            instance = StarsController._instances.get(key)
            if instance is None:
                instance = StarsController._instances[key] = StarsController(*key)
            return instance

    def _empty(self):
        from onegram import tl
        return tl.containers()['TL_stars']['TL_starsTonAmount' if self.ton else 'TL_starsAmount']()

    def balanceAvailable(self):
        return self._loaded_at is not None

    def invalidateBalance(self, loaded=None):
        with self._lock:
            self._loaded_at = None
        self._load(loaded)

    def updateBalance(self, balance):
        from onegram.emulation.telegram_messenger import NotificationCenter
        with self._lock:
            self._balance = balance
            self._loaded_at = time.monotonic()
        NotificationCenter.getInstance(self.currentAccount).postNotificationName(NotificationCenter.starBalanceUpdated)

    def _load(self, loaded):
        from onegram import sink, tl
        from onegram.emulation.telegram_messenger import AndroidUtilities
        from onegram.emulation.telegram_tgnet import ConnectionsManager
        with self._lock:
            if loaded is not None:
                self._waiting.append(loaded)
            if self._loading:
                return
            self._loading = True
        request = tl.containers()['TL_stars']['TL_payments_getStarsStatus']()
        request.peer = tl.containers()['TLRPC']['TL_inputPeerSelf']()
        request.ton = self.ton

        def finished(response, error):
            with self._lock:
                self._loading = False
                waiting, self._waiting = self._waiting, []
            if response is None:
                sink.write(6, 'pysdk', 'Unable to load the balance: %s' % (getattr(error, 'text', None) or error))
            else:
                self.updateBalance(response.balance)
            for callback in waiting:
                _call(callback, 'run')
        ConnectionsManager.getInstance(self.currentAccount).sendRequest(
            request, lambda response, error: AndroidUtilities.runOnUIThread(lambda: finished(response, error)))

    @signature(returns='org.telegram.tgnet.tl.TL_stars$StarsAmount')
    def _get_balance(self):
        return self._request_balance(None)

    @signature('java.lang.Runnable', returns='org.telegram.tgnet.tl.TL_stars$StarsAmount')
    def _get_balance_loaded(self, loaded):
        return self._request_balance(loaded)

    @signature('boolean', 'java.lang.Runnable', 'boolean', returns='org.telegram.tgnet.tl.TL_stars$StarsAmount')
    def _get_balance_forced(self, with_minus, loaded, force):
        return self._request_balance(loaded, bool(force))

    getBalance = variants(_get_balance, _get_balance_loaded, _get_balance_forced)

    def _request_balance(self, loaded, force=False):
        loaded_at = self._loaded_at
        if force or loaded_at is None or time.monotonic() - loaded_at > _BALANCE_LIFETIME:
            self._load(loaded)
        return self._balance
