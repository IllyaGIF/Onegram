import os
import threading
import uuid

from onegram import host, objc, runtime
from onegram.emulation.android_graphics_bitmap import Bitmap
from onegram.emulation.android_graphics_drawable_bitmap import Icon
from onegram.emulation.java_io import ByteArrayOutputStream


class Backend:
    def __init__(self, callback):
        if not host.DARWIN:
            raise RuntimeError('The iOS notification backend requires Darwin')
        self.callback = callback
        self.lock = threading.RLock()
        self.files = {}
        native_class = objc.ObjCClass('OGPluginNotifications')
        self.native = objc.run_on_main_sync(lambda: native_class.send('sharedInstance'))

    def permission_status(self):
        status = int(objc.run_on_main_sync(lambda: self.native.send('authorizationStatus')))
        return status in (1, 3), status == 0

    def request_authorization(self, callback):
        boolean = 'B' if objc.encoding.POINTER_SIZE == 8 else 'c'
        block = objc.Block(lambda granted: callback(bool(granted)), 'v' + boolean)
        try:
            objc.run_on_main_sync(lambda: self.native.send('requestAuthorization:', block))
        finally:
            block.release()

    def _image_file(self, payload):
        picture = payload.pop('_picture', None)
        if isinstance(picture, Icon) and picture.getType() in (Icon.TYPE_BITMAP, Icon.TYPE_ADAPTIVE_BITMAP):
            picture = picture.getBitmap()
        if not isinstance(picture, Bitmap):
            return None
        target = os.path.join(runtime.config()['cache'], 'notification-images')
        os.makedirs(target, exist_ok=True)
        path = os.path.join(target, uuid.uuid4().hex + '.png')
        stream = ByteArrayOutputStream()
        if not picture.compress(Bitmap.CompressFormat.PNG, 100, stream):
            raise OSError('Unable to encode notification image')
        with open(path, 'wb') as destination:
            destination.write(bytes(int(value) & 255 for value in stream.toByteArray()))
        return path

    def post(self, identifier, payload):
        payload = dict(payload)
        path = self._image_file(payload)
        if path is not None:
            payload['image_path'] = path
        with self.lock:
            previous = self.files.pop(identifier, None)
            if path is not None:
                self.files[identifier] = payload['package'], path
        try:
            objc.run_on_main_sync(lambda: self.native.send('postNotification:payload:', identifier, objc.to_foundation(payload)))
        except Exception:
            with self.lock:
                self.files.pop(identifier, None)
                if previous is not None:
                    self.files[identifier] = previous
            if path is not None:
                self._remove_file(path)
            raise
        if previous is not None:
            self._remove_file(previous[1])

    def _remove_file(self, path):
        try:
            os.remove(path)
        except FileNotFoundError:
            return

    def cancel(self, identifier):
        objc.run_on_main_sync(lambda: self.native.send('cancelNotification:', identifier))
        with self.lock:
            entry = self.files.pop(identifier, None)
        if entry is not None:
            self._remove_file(entry[1])

    def cancel_package(self, package):
        objc.run_on_main_sync(lambda: self.native.send('cancelPackage:', package))
        with self.lock:
            entries = [(identifier, path) for identifier, (owner, path) in self.files.items() if owner == package]
            for identifier, path in entries:
                del self.files[identifier]
                self._remove_file(path)
