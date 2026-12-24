import ctypes
import threading

from onegram import host, objc, sink
from onegram.jvm import JavaObject, java_class

GRANTED = 0
DENIED = -1

_CAMERA = 'camera'
_MICROPHONE = 'microphone'
_CONTACTS = 'contacts'
_LOCATION = 'location'
_LOCATION_ALWAYS = 'location_always'
_PHOTOS = 'photos'
_NOTIFICATIONS = 'notifications'
_NONE = 'none'
_UNSUPPORTED = 'unsupported'

_KINDS = {
    'android.permission.CAMERA': _CAMERA,
    'android.permission.RECORD_AUDIO': _MICROPHONE,
    'android.permission.READ_CONTACTS': _CONTACTS,
    'android.permission.WRITE_CONTACTS': _CONTACTS,
    'android.permission.GET_ACCOUNTS': _CONTACTS,
    'android.permission.ACCESS_FINE_LOCATION': _LOCATION,
    'android.permission.ACCESS_COARSE_LOCATION': _LOCATION,
    'android.permission.ACCESS_BACKGROUND_LOCATION': _LOCATION_ALWAYS,
    'android.permission.READ_MEDIA_IMAGES': _PHOTOS,
    'android.permission.READ_MEDIA_VIDEO': _PHOTOS,
    'android.permission.READ_MEDIA_VISUAL_USER_SELECTED': _PHOTOS,
    'android.permission.ACCESS_MEDIA_LOCATION': _PHOTOS,
    'android.permission.POST_NOTIFICATIONS': _NOTIFICATIONS,
    'android.permission.READ_EXTERNAL_STORAGE': _NONE,
    'android.permission.WRITE_EXTERNAL_STORAGE': _NONE,
    'android.permission.READ_MEDIA_AUDIO': _NONE,
    'android.permission.CALL_PHONE': _NONE,
    'android.permission.INTERNET': _NONE,
    'android.permission.ACCESS_NETWORK_STATE': _NONE,
    'android.permission.ACCESS_WIFI_STATE': _NONE,
    'android.permission.VIBRATE': _NONE,
    'android.permission.WAKE_LOCK': _NONE,
    'android.permission.FOREGROUND_SERVICE': _NONE,
    'android.permission.MODIFY_AUDIO_SETTINGS': _NONE,
    'android.permission.USE_BIOMETRIC': _NONE,
    'android.permission.USE_FINGERPRINT': _NONE,
    'android.permission.NFC': _NONE,
    'android.permission.RECEIVE_BOOT_COMPLETED': _NONE,
    'android.permission.SYSTEM_ALERT_WINDOW': _NONE,
}

_lock = threading.Lock()
_pending = []


def _available():
    return host.DARWIN


def _class(name):
    try:
        return objc.ObjCClass(name)
    except objc.ObjCError:
        return None


def _framework(path):
    try:
        return ctypes.CDLL(path)
    except OSError:
        return None


def kind(permission):
    return _KINDS.get(str(permission), _UNSUPPORTED)


def _camera_status(media):
    device = _class('AVCaptureDevice')
    if device is None or not device.responds('authorizationStatusForMediaType:'):
        return True, False
    value = int(device.send('authorizationStatusForMediaType:', objc.ns_string(media)))
    return value == 3, value == 0


def _microphone_status():
    session_class = _class('AVAudioSession')
    session = session_class.send('sharedInstance') if session_class is not None else None
    if session is None or not session.responds('recordPermission'):
        return True, session is not None and session.responds('requestRecordPermission:')
    value = int(session.send('recordPermission'))
    return value == 0x67726e74, value == 0x756e6474


def _contacts_status():
    library = _framework('/System/Library/Frameworks/AddressBook.framework/AddressBook')
    if library is None or not hasattr(library, 'ABAddressBookGetAuthorizationStatus'):
        return True, False
    library.ABAddressBookGetAuthorizationStatus.restype = ctypes.c_long
    value = int(library.ABAddressBookGetAuthorizationStatus())
    return value == 3, value == 0


def _location_status(always):
    manager = _class('CLLocationManager')
    if manager is None:
        return False, False
    if manager.responds('locationServicesEnabled') and not manager.send('locationServicesEnabled'):
        return False, False
    if not manager.responds('authorizationStatus'):
        return True, False
    value = int(manager.send('authorizationStatus'))
    granted = value == 3 or (value == 4 and not always)
    return granted, value == 0 or (value == 4 and always)


def _photos_status():
    library = _class('PHPhotoLibrary')
    if library is not None and library.responds('authorizationStatus'):
        value = int(library.send('authorizationStatus'))
        return value in (3, 4), value == 0
    assets = _class('ALAssetsLibrary')
    if assets is not None and assets.responds('authorizationStatus'):
        value = int(assets.send('authorizationStatus'))
        return value == 3, value == 0
    return True, False


def _notifications_status():
    from onegram.emulation.android_notifications import notification_backend
    return notification_backend().permission_status()


def _status(permission_kind):
    if permission_kind == _NOTIFICATIONS:
        return _notifications_status()
    if permission_kind == _NONE:
        return True, False
    if permission_kind == _UNSUPPORTED or not _available():
        return permission_kind != _UNSUPPORTED and not _available(), False
    if permission_kind == _CAMERA:
        return _camera_status('vide')
    if permission_kind == _MICROPHONE:
        return _microphone_status()
    if permission_kind == _CONTACTS:
        return _contacts_status()
    if permission_kind in (_LOCATION, _LOCATION_ALWAYS):
        return _location_status(permission_kind == _LOCATION_ALWAYS)
    if permission_kind == _PHOTOS:
        return _photos_status()
    return False, False


def check(permission):
    granted, _undetermined = _status(kind(permission))
    return GRANTED if granted else DENIED


def _keep(item):
    with _lock:
        _pending.append(item)


def _drop(item):
    with _lock:
        if item in _pending:
            _pending.remove(item)


def _send_block(function, signature, send):
    block = objc.Block(function, signature)
    try:
        send(block)
    finally:
        block.release()


def _ask_camera(done):
    device = _class('AVCaptureDevice')
    _send_block(lambda granted: done(bool(granted)), 'v' + _bool(),
                lambda block: device.send('requestAccessForMediaType:completionHandler:', objc.ns_string('vide'), block))


def _ask_microphone(done):
    session = _class('AVAudioSession').send('sharedInstance')
    _send_block(lambda granted: done(bool(granted)), 'v' + _bool(), lambda block: session.send('requestRecordPermission:', block))


def _ask_contacts(done):
    library = _framework('/System/Library/Frameworks/AddressBook.framework/AddressBook')
    library.ABAddressBookCreateWithOptions.restype = ctypes.c_void_p
    library.ABAddressBookCreateWithOptions.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
    library.ABAddressBookRequestAccessWithCompletion.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
    core = _framework('/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation')
    core.CFRelease.argtypes = [ctypes.c_void_p]
    book = library.ABAddressBookCreateWithOptions(None, None)
    if not book:
        done(False)
        return

    def finished(granted, error):
        core.CFRelease(book)
        done(bool(granted))
    _send_block(finished, 'v' + _bool() + '^v', lambda block: library.ABAddressBookRequestAccessWithCompletion(book, block.pointer))


def _ask_photos(done):
    library = _class('PHPhotoLibrary')
    if library is not None and library.responds('requestAuthorization:'):
        _send_block(lambda status: done(int(status) in (3, 4)), 'vq' if objc.encoding.POINTER_SIZE == 8 else 'vi',
                    lambda block: library.send('requestAuthorization:', block))
        return
    assets = _class('ALAssetsLibrary').send('alloc').send('init')
    state = {'finished': False}

    def finish(granted):
        if not state['finished']:
            state['finished'] = True
            _drop(assets)
            done(granted)

    def group(item, stop):
        if item is None:
            finish(True)
    enumerate_block = objc.Block(group, 'v@^' + _bool())
    failure_block = objc.Block(lambda error: finish(False), 'v@')
    _keep(assets)
    try:
        assets.send('enumerateGroupsWithTypes:usingBlock:failureBlock:', 0xFFFFFFFF, enumerate_block, failure_block)
    finally:
        enumerate_block.release()
        failure_block.release()


def _location_classes():
    classes = _location_classes.__dict__.get('value')
    if classes is None:
        from onegram.objc import ObjCPeer, define, method

        @define('OGAndroidLocationPermission', 'NSObject', ('CLLocationManagerDelegate',))
        class LocationDelegate(ObjCPeer):
            callback = None

            @method()
            def locationManager_didChangeAuthorizationStatus_(self, manager, status):
                callback = self.callback
                if callback is not None and int(status) != 0:
                    self.callback = None
                    callback(int(status))

        classes = _location_classes.__dict__['value'] = LocationDelegate
    return classes


def _ask_location(always, done):
    delegate = _location_classes().create()
    manager = objc.ObjCClass('CLLocationManager').send('alloc').send('init')

    def changed(status):
        if manager.responds('stopUpdatingLocation'):
            manager.send('stopUpdatingLocation')
        manager.send('setDelegate:', None)
        _drop(manager)
        _drop(delegate)
        done(status == 3 or (status == 4 and not always))
    objc.peer(delegate).callback = changed
    _keep(manager)
    _keep(delegate)
    manager.send('setDelegate:', delegate)
    selector = 'requestAlwaysAuthorization' if always else 'requestWhenInUseAuthorization'
    if manager.responds(selector):
        manager.send(selector)
    else:
        manager.send('startUpdatingLocation')


def _bool():
    from onegram.native import native_views
    return native_views.BOOL_ENCODING


def _ask(permission_kind, done):
    try:
        if permission_kind == _CAMERA:
            _ask_camera(done)
        elif permission_kind == _MICROPHONE:
            _ask_microphone(done)
        elif permission_kind == _CONTACTS:
            _ask_contacts(done)
        elif permission_kind == _PHOTOS:
            _ask_photos(done)
        elif permission_kind in (_LOCATION, _LOCATION_ALWAYS):
            _ask_location(permission_kind == _LOCATION_ALWAYS, done)
        elif permission_kind == _NOTIFICATIONS:
            from onegram.emulation.android_notifications import notification_backend
            notification_backend().request_authorization(done)
        else:
            done(_status(permission_kind)[0])
    except Exception:
        sink.report_exception('Permission request %s' % permission_kind)
        done(False)


def request(permissions, callback):
    from onegram import scope
    from onegram.native import native_views
    permissions = [str(item) for item in permissions or ()]
    context = scope.capture()
    results = [DENIED] * len(permissions)
    decided = {}

    def deliver():
        native_views.post(lambda: context.copy().run(callback, permissions, list(results)))

    def step(index):
        if index >= len(permissions):
            deliver()
            return
        permission_kind = kind(permissions[index])
        if permission_kind in decided:
            results[index] = decided[permission_kind]
            step(index + 1)
            return
        granted, undetermined = _status(permission_kind)
        if granted or not undetermined:
            decided[permission_kind] = GRANTED if granted else DENIED
            results[index] = decided[permission_kind]
            step(index + 1)
            return

        def answered(value):
            decided[permission_kind] = GRANTED if value else DENIED
            results[index] = decided[permission_kind]
            native_views.post(lambda: step(index + 1))
        native_views.post(lambda: _ask(permission_kind, answered))
    step(0)


def should_show_rationale(permission):
    granted, undetermined = _status(kind(permission))
    return not granted and not undetermined


@java_class('android.Manifest$permission')
class ManifestPermission(JavaObject):
    pass


for _name in _KINDS:
    setattr(ManifestPermission, _name.rsplit('.', 1)[-1], _name)


@java_class('android.Manifest')
class Manifest(JavaObject):
    permission = ManifestPermission


@java_class('androidx.core.content.ContextCompat')
class ContextCompat(JavaObject):
    @staticmethod
    def checkSelfPermission(context, permission):
        return check(permission)

    @staticmethod
    def getColor(context, identifier):
        return context.getResources().getColor(identifier)

    @staticmethod
    def getDrawable(context, identifier):
        return context.getResources().getDrawable(identifier)


@java_class('androidx.core.app.ActivityCompat')
class ActivityCompat(ContextCompat):
    @staticmethod
    def requestPermissions(activity, permissions, request_code):
        activity.requestPermissions(permissions, request_code)

    @staticmethod
    def shouldShowRequestPermissionRationale(activity, permission):
        return should_show_rationale(permission)
