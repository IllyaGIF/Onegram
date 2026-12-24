import ctypes
import platform
import re
import threading
import urllib.parse
import uuid

from onegram import objc, runtime
from onegram.native import intents_bridge, native_views, uikit
from onegram_sdk._core import SDKError, add_cleanup, current_plugin, run_in_background, run_on_main

__all__ = ('copy', 'paste', 'vibrate', 'vibrate_system', 'haptic', 'notify', 'device_info', 'screen_info', 'app_info',
           'plugin_info', 'register_deep_link', 'open_url', 'web_auth', 'web_auth_cookie',
           'free_memory', 'cancel_notification')

_ROUTE = re.compile(r'\{([A-Za-z_][A-Za-z0-9_]*)\}')
_WEB_AUTH_LOCK = threading.RLock()
_WEB_AUTH_BLOCKS = {}


def _on_ui(function):
    if not objc.available() or objc.is_main_thread():
        return function()
    result = []
    error = []

    def invoke():
        try:
            result.append(function())
        except BaseException as failure:
            error.append(failure)

    objc.run_on_main_sync(invoke)
    if error:
        raise error[0]
    return result[0] if result else None


def _pasteboard():
    if not objc.available():
        raise SDKError('UIPasteboard is only available on iOS')
    return uikit.general_pasteboard()


def copy(text):
    if not isinstance(text, str):
        raise TypeError('Clipboard text must be a string')
    return _on_ui(lambda: _pasteboard().send('setString:', text))


def paste():
    def read():
        value = _pasteboard().send('string')
        return objc.to_python(value) if value is not None else ''
    return _on_ui(read)


def vibrate(duration_ms=300):
    duration_ms = int(duration_ms)
    if duration_ms < 1:
        raise ValueError('Vibration duration must be positive')

    def perform():
        if not native_views.has_vibrator():
            raise SDKError('Vibration is unavailable on this device')
        return bool(native_views.vibrate(duration_ms, -1))

    return run_on_main(perform)


def vibrate_system():
    def perform():
        if not native_views.has_vibrator():
            raise SDKError('Vibration is unavailable on this device')
        audio = ctypes.CDLL('/System/Library/Frameworks/AudioToolbox.framework/AudioToolbox')
        sound = audio.AudioServicesPlaySystemSound
        sound.argtypes = [ctypes.c_uint32]
        sound.restype = None
        sound(4095)
        return True
    return run_on_main(perform)


def haptic(style='medium'):
    styles = {'light': 0, 'medium': 1, 'heavy': 2}
    if style not in styles:
        raise ValueError('Haptic style must be light, medium or heavy')

    def perform():
        if not native_views.has_haptics():
            raise SDKError('Taptic Engine feedback is unavailable on this iOS version or device')
        generator = objc.ObjCClass('UIImpactFeedbackGenerator').send('alloc').send('initWithStyle:', styles[style])
        if generator.responds('prepare'):
            generator.send('prepare')
        generator.send('impactOccurred')
        return True

    return run_on_main(perform)


def _cancel_notifications(application, key):
    existing = application.send('scheduledLocalNotifications')
    if existing is None:
        return 0
    count = 0
    for index in range(int(existing.send('count'))):
        candidate = existing.send('objectAtIndex:', index)
        info = candidate.send('userInfo')
        value = info.send('objectForKey:', 'onegram_sdk_notification') if info is not None else None
        if value is not None and objc.to_python(value) == key:
            application.send('cancelLocalNotification:', candidate)
            count += 1
    return count


def cancel_notification(id):
    key = '%s:%s' % (current_plugin().id, id)

    def cancel():
        if not objc.available():
            raise SDKError('Local notifications require UIKit')
        application = objc.ObjCClass('UIApplication').send('sharedApplication')
        if not application.responds('scheduledLocalNotifications'):
            raise SDKError('Local notification scheduling is unavailable')
        return _cancel_notifications(application, key)

    return run_on_main(cancel)


def notify(title, text, *, id=None, fire_at_ms=None):
    plugin_id = current_plugin().id
    key = '%s:%s' % (plugin_id, id) if id is not None else None
    if fire_at_ms is not None and int(fire_at_ms) <= 0:
        raise ValueError('fire_at_ms must be a positive Unix timestamp in milliseconds')

    def deliver():
        if not objc.available():
            raise SDKError('Local notifications require UIKit')
        try:
            notification_class = objc.ObjCClass('UILocalNotification')
        except objc.ObjCError as error:
            raise SDKError('UILocalNotification is unavailable on this iOS version') from error
        application = objc.ObjCClass('UIApplication').send('sharedApplication')
        if not application.responds('scheduleLocalNotification:'):
            raise SDKError('UILocalNotification scheduling is unavailable on this iOS version')
        if key is not None:
            _cancel_notifications(application, key)
        notification = notification_class.send('alloc').send('init')
        body = str(text)
        if not notification.responds('setAlertTitle:') and title:
            body = str(title) + '\n' + body
        if notification.responds('setAlertTitle:'):
            notification.send('setAlertTitle:', str(title))
        notification.send('setAlertBody:', body)
        if key is not None:
            notification.send('setUserInfo:', objc.to_foundation({'onegram_sdk_notification': key}))
        fire_date = (objc.ObjCClass('NSDate').send('dateWithTimeIntervalSince1970:', int(fire_at_ms) / 1000.0)
                     if fire_at_ms is not None else objc.ObjCClass('NSDate').send('dateWithTimeIntervalSinceNow:', 1.0))
        notification.send('setFireDate:', fire_date)
        application.send('scheduleLocalNotification:', notification)
        return True

    return run_on_main(deliver)


def free_memory():
    if not objc.available():
        raise SDKError('Free physical memory requires an iOS Mach host')
    system = ctypes.CDLL('/usr/lib/libSystem.B.dylib')
    system.mach_host_self.restype = ctypes.c_uint32
    system.host_page_size.argtypes = [ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32)]
    system.host_page_size.restype = ctypes.c_int
    system.host_statistics.argtypes = [ctypes.c_uint32, ctypes.c_int, ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_uint32)]
    system.host_statistics.restype = ctypes.c_int
    handle = system.mach_host_self()
    size = ctypes.c_uint32()
    counters = (ctypes.c_int * 32)()
    count = ctypes.c_uint32(len(counters))
    if system.host_page_size(handle, ctypes.byref(size)) or system.host_statistics(handle, 2, counters, ctypes.byref(count)):
        raise SDKError('Unable to read free physical memory from the Mach host')
    return int(ctypes.c_uint32(counters[0]).value) * int(size.value)


def screen_info():
    def read():
        if not objc.available():
            raise SDKError('UIScreen is only available on iOS')
        width, height = uikit.screen_size_points()
        return {'width': width, 'height': height, 'scale': uikit.screen_scale()}
    return _on_ui(read)


def _hardware_model():
    if not objc.available():
        return platform.machine()
    system = ctypes.CDLL('/usr/lib/libSystem.B.dylib')
    getter = system.sysctlbyname
    getter.argtypes = [ctypes.c_char_p, ctypes.c_void_p, ctypes.POINTER(ctypes.c_size_t), ctypes.c_void_p, ctypes.c_size_t]
    getter.restype = ctypes.c_int
    length = ctypes.c_size_t()
    if getter(b'hw.machine', None, ctypes.byref(length), None, 0) or not length.value:
        return platform.machine()
    buffer = ctypes.create_string_buffer(length.value)
    if getter(b'hw.machine', buffer, ctypes.byref(length), None, 0):
        return platform.machine()
    return buffer.value.decode('ascii', 'replace')


def device_info():
    def read():
        if not objc.available():
            raise SDKError('Device information requires iOS')
        device = objc.ObjCClass('UIDevice').send('currentDevice')
        values = runtime.config()
        return {'model': objc.to_python(device.send('model')), 'hardware': _hardware_model(),
                'ios_version': objc.to_python(device.send('systemVersion')),
                'language': values.get('language') or '', 'free_memory': free_memory(),
                'screen': screen_info()}
    return _on_ui(read)


def app_info():
    settings = runtime.config()
    return {'version': settings.get('app_version') or '', 'build': settings.get('app_build') or '',
            'bundle_id': settings.get('bundle_identifier') or ''}


def plugin_info():
    record = current_plugin()
    return {'id': record.id, 'version': record.metadata.get('version') or '',
            'name': record.metadata.get('name') or ''}


def _parse_deep_link(url):
    parts = urllib.parse.urlsplit(str(url))
    if parts.scheme.lower() != 'tg' or parts.netloc.lower() != 'onegram' or parts.fragment:
        return None
    segments = parts.path.split('/')
    if len(segments) < 4 or segments[0] or segments[1] != 'plugin' or not segments[2]:
        return None
    plugin_id = urllib.parse.unquote(segments[2])
    if '/' in plugin_id or '\\' in plugin_id:
        return None
    path = '/'.join(urllib.parse.unquote(segment) for segment in segments[3:])
    if not path or path.startswith('/') or '/../' in '/' + path + '/':
        return None
    query = dict(urllib.parse.parse_qsl(parts.query, keep_blank_values=True))
    return plugin_id, path, query


def _route_regex(template):
    template = str(template).strip('/')
    if not template or template.startswith('plugin/'):
        raise ValueError('Route must be a path relative to the plugin root')
    pieces = []
    start = 0
    for match in _ROUTE.finditer(template):
        pieces.append(re.escape(template[start:match.start()]))
        pieces.append('(?P<%s>[^/]+)' % match.group(1))
        start = match.end()
    pieces.append(re.escape(template[start:]))
    return re.compile('^' + ''.join(pieces) + '$')


def register_deep_link(path, callback):
    if not callable(callback):
        raise TypeError('Deep-link callback must be callable')
    plugin_id = current_plugin().id
    pattern = _route_regex(path)

    def receive(**context):
        url = context.get('url') or ''
        parsed = _parse_deep_link(url)
        if parsed is None or parsed[0] != plugin_id:
            return False
        match = pattern.fullmatch(parsed[1])
        if match is None:
            return False
        arguments = dict(parsed[2])
        arguments.update(match.groupdict())
        task = run_in_background(callback, parsed[1], arguments)

        def report(completed):
            failure = completed.exception()
            if failure is not None:
                current_plugin().logger.error('Deep-link handler failed: %s', failure)

        task.add_done_callback(report)
        return True

    identifier = intents_bridge.add('before', receive, {'scheme': 'tg', 'host': 'onegram'}, -100)
    add_cleanup(lambda: intents_bridge.remove(identifier))
    return identifier


def open_url(url):
    parsed = urllib.parse.urlsplit(str(url))
    if not parsed.scheme:
        raise ValueError('URL must have a scheme')

    def launch():
        if not objc.available():
            raise SDKError('Opening URLs requires UIApplication')
        return uikit.open_url(str(url))

    return run_on_main(launch)


def _web_auth_request(address, prefix=None, service=None):
    from onegram_sdk import _core
    task = _core._task()
    add_cleanup(task.cancel)
    identifier = uuid.uuid4().hex

    def completed(value, reason):
        if task.done():
            return
        message = objc.to_python(reason) if reason is not None else None
        if message == 'cancelled':
            task.cancel()
        elif message:
            task._future.set_exception(SDKError('Web authentication failed: ' + str(message)))
        elif value is None:
            task._future.set_exception(SDKError('Web authentication returned no result'))
        else:
            task._future.set_result(objc.to_python(value))

    def present():
        if not objc.available():
            raise SDKError('Embedded web authentication requires UIKit')
        block = objc.Block(completed, 'v@@')
        with _WEB_AUTH_LOCK:
            _WEB_AUTH_BLOCKS[identifier] = block
        bridge = objc.ObjCClass('OGPluginWebAuth')
        if service is None:
            bridge.send('openURL:callbackPrefix:identifier:completion:', address, prefix, identifier, block)
        else:
            bridge.send('openCookieService:identifier:completion:', service, identifier, block)

    opening = run_on_main(present)

    def opened(done):
        error = done.exception()
        if error is not None and not task.done():
            task._future.set_exception(error)

    opening.add_done_callback(opened)

    def released(done):
        with _WEB_AUTH_LOCK:
            _WEB_AUTH_BLOCKS.pop(identifier, None)
        if done.cancelled() and objc.available():
            objc.run_on_main(lambda: objc.ObjCClass('OGPluginWebAuth').send('cancelIdentifier:', identifier))

    task.add_done_callback(released)
    return task


def web_auth(url, callback_prefix):
    address = urllib.parse.urlsplit(str(url))
    callback = urllib.parse.urlsplit(str(callback_prefix))
    if address.scheme.lower() != 'https' or not address.hostname or address.username or address.password:
        raise ValueError('Web authentication requires an HTTPS URL without embedded credentials')
    if callback.scheme.lower() not in ('https', 'tg') or not callback.hostname or callback.username or callback.password:
        raise ValueError('Callback must be an absolute HTTPS or tg URL')
    if len(str(url)) > 4096 or len(str(callback_prefix)) > 4096:
        raise ValueError('Web authentication URL is too long')
    return _web_auth_request(str(url), str(callback_prefix))


def web_auth_cookie(service):
    if service not in ('spotify', 'soundcloud'):
        raise ValueError('Only approved music services support session-cookie authentication')
    return _web_auth_request(None, service=service)
