import threading

from onegram import host


class Backend:
    def __init__(self, callback):
        if not host.LINUX:
            raise RuntimeError('The host notification backend requires Linux')
        self.callback = callback
        self.lock = threading.RLock()
        self.foreground = True
        self.authorization = 1
        self.delivered = {}
        self.banners = {}
        self.events = []

    def permission_status(self):
        return self.authorization == 1, self.authorization == 0

    def request_authorization(self, callback):
        callback(self.authorization == 1)

    def post(self, identifier, payload):
        with self.lock:
            replacement = identifier in self.delivered
            self.delivered[identifier] = dict(payload)
            self.banners.pop(identifier, None)
            if self.foreground and payload['heads_up']:
                self.banners[identifier] = dict(payload)
            self.events.append(('replace' if replacement else 'post', identifier))

    def cancel(self, identifier):
        with self.lock:
            self.delivered.pop(identifier, None)
            self.banners.pop(identifier, None)
            self.events.append(('cancel', identifier))

    def cancel_package(self, package):
        with self.lock:
            for identifier, payload in tuple(self.delivered.items()):
                if payload['package'] == package:
                    self.cancel(identifier)

    def tap(self, identifier, action=None):
        with self.lock:
            payload = dict(self.delivered[identifier])
        self.callback(identifier, 'tap' if action is None else 'action:' + str(action), payload)

    def dismiss(self, identifier):
        with self.lock:
            payload = dict(self.delivered[identifier])
        if not payload['ongoing']:
            self.callback(identifier, 'dismiss', payload)
