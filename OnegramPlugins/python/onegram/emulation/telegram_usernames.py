import threading

from onegram.emulation.android_app import _call
from onegram.jvm import JavaObject, java_class

_CACHE_LIMIT = 100


@java_class('org.telegram.messenger.UserNameResolver')
class UserNameResolver(JavaObject):
    def __init__(self, account):
        self.currentAccount = int(account)
        self._lock = threading.Lock()
        self._peers = {}

    @staticmethod
    def _normalized(username):
        return str(username or '').strip().lstrip('@').lower()

    def _remember(self, username, peer_id):
        with self._lock:
            self._peers.pop(username, None)
            self._peers[username] = peer_id
            while len(self._peers) > _CACHE_LIMIT:
                del self._peers[next(iter(self._peers))]

    def update(self, old, new):
        for name in (getattr(old, 'username', None), getattr(new, 'username', None)):
            with self._lock:
                self._peers.pop(self._normalized(name), None)

    def _known(self, username, controller):
        with self._lock:
            peer_id = self._peers.get(username)
        if peer_id is not None:
            return peer_id
        value = controller.getUserOrChatByUsername(username)
        if value is None:
            return None
        from onegram import tl
        return int(value.id) if isinstance(value, tl.containers()['TLRPC']['User']) else -int(value.id)

    def resolve(self, username, *arguments):
        from onegram import tl
        from onegram.emulation.telegram_messages import DialogObject, MessagesController
        from onegram.emulation.telegram_messenger import AndroidUtilities
        from onegram.emulation.telegram_tgnet import ConnectionsManager
        consumer = arguments[-1]
        referrer = arguments[0] if len(arguments) > 1 else None
        name = self._normalized(username)
        controller = MessagesController.getInstance(self.currentAccount)
        known = self._known(name, controller) if name and not referrer else None
        if known is not None or not name:
            _call(consumer, 'accept', known)
            return None
        request = tl.containers()['TLRPC']['TL_contacts_resolveUsername'](username=name)
        if referrer:
            request.flags |= 1
            request.referer = str(referrer)

        def finished(response, error):
            peer_id = None
            if response is not None:
                controller.putUsers(response.users)
                controller.putChats(response.chats)
                peer_id = DialogObject.getPeerDialogId(response.peer)
                self._remember(name, peer_id)
            _call(consumer, 'accept', peer_id)
        connections = ConnectionsManager.getInstance(self.currentAccount)
        identifier = connections.sendRequest(
            request, lambda response, error: AndroidUtilities.runOnUIThread(lambda: finished(response, error)))
        return lambda: connections.cancelRequest(identifier, True)
