import collections
import threading
import time


class AsyncUIQueue:
    def __init__(self, handler, post, apply=None):
        self.handler = handler
        self.post = post
        self.apply = apply or (lambda controller, cell, state: None)
        self._condition = threading.Condition()
        self._ordered = collections.deque()
        self._binds = []
        self._bindings = {}
        self._cache = {}
        self._sequence = 0
        self._busy = False
        self._closed = False
        self._worker = threading.Thread(target=self._run, name='onegram-ui-events', daemon=True)
        self._worker.start()

    def event(self, kind, payload, completion=None):
        with self._condition:
            if self._closed:
                raise RuntimeError('UI event queue is closed')
            self._ordered.append((kind, dict(payload), completion))
            self._condition.notify()

    def bind(self, payload):
        cell = payload['cell']
        controller = payload['controller']
        message_id = int(payload['messageId'])
        peer_id = int(payload['peerId'])
        identity = (id(controller), id(cell))
        with self._condition:
            if self._closed:
                raise RuntimeError('UI event queue is closed')
            self._sequence += 1
            token = (identity, message_id, self._sequence)
            self._bindings[identity] = token
            self._binds[:] = [item for item in self._binds if item[1]['bindingToken'][0] != identity]
            data = dict(payload, event='bind', bindingToken=token)
            self._binds.append(('message_cell', data, None))
            cached = self._cache.get((peer_id, message_id))
            self._condition.notify()
        if cached is not None:
            self.apply(controller, cell, cached)
        return token

    def unbind(self, controller, cell):
        identity = (id(controller), id(cell))
        with self._condition:
            self._bindings.pop(identity, None)
            self._binds[:] = [item for item in self._binds if item[1]['bindingToken'][0] != identity]
            self._ordered.append(('message_cell', {'controller': controller, 'cell': cell, 'event': 'unbind'}, None))
            self._condition.notify()

    def pending(self):
        with self._condition:
            return len(self._ordered) + len(self._binds) + int(self._busy)

    def close(self):
        with self._condition:
            self._closed = True
            self._condition.notify_all()
        self._worker.join(timeout=10.0)
        if self._worker.is_alive():
            raise TimeoutError('UI event worker did not stop')

    def _run(self):
        while True:
            with self._condition:
                while not self._ordered and not self._binds and not self._closed:
                    self._condition.wait()
                if not self._ordered and not self._binds and self._closed:
                    return
                kind, payload, completion = self._ordered.popleft() if self._ordered else self._binds.pop()
                self._busy = True
            try:
                result = self.handler(kind, payload)
            except BaseException as error:
                result = error
            if kind == 'message_cell' and payload.get('event') == 'bind':
                token = payload['bindingToken']
                controller, cell = payload['controller'], payload['cell']
                peer_id, message_id = int(payload['peerId']), int(payload['messageId'])
                def deliver(result=result, token=token, controller=controller, cell=cell, peer_id=peer_id, message_id=message_id):
                    with self._condition:
                        if self._bindings.get(token[0]) != token:
                            return
                        if isinstance(result, dict):
                            self._cache[(peer_id, message_id)] = result
                    if isinstance(result, dict):
                        self.apply(controller, cell, result)
                self.post(deliver)
            if completion is not None:
                self.post(lambda result=result, completion=completion: completion(result))
            with self._condition:
                self._busy = False
                self._condition.notify_all()


class AsyncDecisionQueue:
    def __init__(self, worker, post, timeout=2.0):
        self.worker = worker
        self.post = post
        self.timeout = timeout
        self._chats = {}

    def link(self, url, completion):
        self._decide('browser', {'url': url}, url, completion)

    def send(self, chat, payload, completion):
        pending = self._chats.setdefault(chat, collections.deque())
        pending.append((dict(payload), completion))
        if len(pending) == 1:
            self._next(chat)

    def _next(self, chat):
        pending = self._chats.get(chat)
        if not pending:
            self._chats.pop(chat, None)
            return
        payload, completion = pending[0]
        def finish(result):
            try:
                completion(result)
            finally:
                pending.popleft()
                self._next(chat)
        self._decide('send_message', payload, payload, finish)

    def _decide(self, kind, payload, fallback, completion):
        finished = False
        def complete(value):
            nonlocal finished
            if finished:
                return
            finished = True
            timer.cancel()
            completion(value)
        timer = threading.Timer(self.timeout, lambda: self.post(lambda: complete(fallback)))
        timer.daemon = True
        timer.start()
        self.worker.event(kind, payload, lambda result: complete(fallback if isinstance(result, BaseException) else result))
