import threading

from onegram import lifecycle, scope

_installed = False
_requests = threading.local()


class _RequestTask:
    def __init__(self):
        self._token = lifecycle.capture()

    def check(self):
        if not lifecycle.active(self._token):
            from onegram_sdk.net_transport import Cancelled
            raise Cancelled('Network operation cancelled because the plugin is no longer active')


def install():
    global _installed
    if _installed:
        return
    try:
        import requests
    except ImportError:
        return
    from onegram_sdk import net_transport
    original = requests.sessions.Session.send

    def send(session, request, **options):
        record = scope.current_plugin()
        if record is None or record.platform != 'exteragram':
            return original(session, request, **options)
        options['verify'] = net_transport._verify(request.url, requests, options.get('verify'))
        options['timeout'] = net_transport._timeout(20 if options.get('timeout') is None else options['timeout'])
        task = _RequestTask()
        host, _ = net_transport.hostname(request.url)
        active = getattr(_requests, 'hosts', None)
        if active is None:
            active = set()
            _requests.hosts = active
        if host in active:
            task.check()
            return original(session, request, **options)
        semaphore = net_transport.acquire(request.url, task)
        active.add(host)
        try:
            task.check()
            return original(session, request, **options)
        finally:
            active.remove(host)
            semaphore.release()

    requests.sessions.Session.send = send
    _installed = True
