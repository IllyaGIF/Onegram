import ctypes
import itertools
import os
import threading
import weakref

from onegram import objc, paths, scope
from onegram.native import native_views, uikit

_lock = threading.RLock()
_pending = {}
_delegates = None
_sequence = itertools.count(1)


class Request(object):
    def __init__(self, activity, request_code, owner):
        self.activity = activity
        self.code = int(request_code)
        self.owner = weakref.ref(owner) if owner is not None else None
        self.context = scope.capture()
        self.delegate = None
        self.picker = None
        self.presenter = None


def _classes():
    global _delegates
    if _delegates is not None:
        return _delegates
    from onegram.objc import ObjCPeer, define, method

    @define('OGAndroidActivityResultDelegate', 'NSObject', protocols=('UIImagePickerControllerDelegate', 'UINavigationControllerDelegate', 'UIDocumentPickerDelegate'))
    class ResultDelegate(ObjCPeer):
        request = None

        @method('v@:@@')
        def imagePickerController_didFinishPickingMediaWithInfo_(self, picker, info):
            request = self.request
            media_url = info.send('objectForKey:', objc.ns_string('UIImagePickerControllerMediaURL'))
            image_url = info.send('objectForKey:', objc.ns_string('UIImagePickerControllerImageURL'))
            url = media_url if media_url is not None else image_url
            if url is not None:
                _complete_url(request, url)
                return
            image = info.send('objectForKey:', objc.ns_string('UIImagePickerControllerOriginalImage'))
            if image is None:
                _complete(request, 0, None)
                return
            encoder = uikit.uikit_library().UIImagePNGRepresentation
            encoder.restype = ctypes.c_void_p
            encoder.argtypes = [ctypes.c_void_p]
            pointer = encoder(image.pointer)
            if not pointer:
                _complete(request, 0, None)
                return
            data = objc.ObjCInstance(pointer)
            directory = paths.get('cache')
            filename = os.path.join(directory, 'activity-image-%d.png' % next(_sequence))
            if not data.send('writeToFile:atomically:', objc.ns_string(filename), True):
                _complete(request, 0, None)
                return
            _complete_url(request, objc.ObjCClass('NSURL').send('fileURLWithPath:', objc.ns_string(filename)))

        @method('v@:@')
        def imagePickerControllerDidCancel_(self, picker):
            _complete(self.request, 0, None)

        @method('v@:@@')
        def documentPicker_didPickDocumentAtURL_(self, picker, url):
            _complete_url(self.request, url)

        @method('v@:@@')
        def documentPicker_didPickDocumentsAtURLs_(self, picker, urls):
            if urls.send('count'):
                _complete_url(self.request, urls.send('objectAtIndex:', 0))
            else:
                _complete(self.request, 0, None)

        @method('v@:@')
        def documentPickerWasCancelled_(self, picker):
            _complete(self.request, 0, None)

    _delegates = ResultDelegate
    return ResultDelegate


def _complete_url(request, url):
    from onegram.emulation.android_content import Intent
    from onegram.emulation.android_net import Uri
    intent = Intent()
    intent.setData(Uri.parse(str(objc.to_python(url.send('absoluteString')))))
    _complete(request, -1, intent)


def _complete(request, result_code, data):
    if request is None:
        return
    picker = request.picker
    presenter = request.presenter
    if picker is not None:
        picker.send('setDelegate:', None)
    if presenter is not None:
        if presenter.responds('dismissViewControllerAnimated:completion:'):
            presenter.send('dismissViewControllerAnimated:completion:', True, None)
        else:
            presenter.send('dismissModalViewControllerAnimated:', True)
    try:
        request.context.run(request.activity.onActivityResult, request.code, int(result_code), data)
    finally:
        with _lock:
            _pending.pop((id(request.activity), request.code), None)
        request.delegate = None
        request.picker = None


def take_owner(activity, request_code):
    with _lock:
        request = _pending.pop((id(activity), int(request_code)), None)
    if request is None:
        return None
    owner = request.owner() if request.owner is not None else None
    request.delegate = None
    request.picker = None
    return owner


def start(activity, intent, request_code, owner=None):
    from onegram.emulation.android_content import ActivityNotFoundException, Intent
    action = intent.getAction()
    if action not in (Intent.ACTION_GET_CONTENT, Intent.ACTION_OPEN_DOCUMENT, Intent.ACTION_PICK):
        activity.startActivity(intent)
        return
    if not native_views.available():
        raise ActivityNotFoundException('Activity result pickers require UIKit')
    request = Request(activity, request_code, owner)
    key = (id(activity), int(request_code))
    with _lock:
        if key in _pending:
            raise RuntimeError('Activity request %d is already pending' % request.code)
        _pending[key] = request

    def present():
        mime = intent.getType() or '*/*'
        delegate = _classes().create()
        objc.peer(delegate).request = request
        request.delegate = delegate
        if action == Intent.ACTION_PICK or mime.startswith('image/') or mime.startswith('video/'):
            picker = uikit.cls('UIImagePickerController').send('alloc').send('init')
            picker.send('setSourceType:', 0)
            types = ['public.movie'] if mime.startswith('video/') else ['public.image']
            picker.send('setMediaTypes:', objc.to_foundation(types))
        elif uikit.has_class('UIDocumentPickerViewController'):
            uti = {'audio/': 'public.audio', 'text/': 'public.text', 'application/pdf': 'com.adobe.pdf'}.get(mime, 'public.data')
            if mime.startswith('audio/'):
                uti = 'public.audio'
            elif mime.startswith('text/'):
                uti = 'public.text'
            picker = uikit.cls('UIDocumentPickerViewController').send('alloc').send('initWithDocumentTypes:inMode:', objc.to_foundation([uti]), 0)
        else:
            with _lock:
                _pending.pop(key, None)
            raise ActivityNotFoundException('Document selection requires iOS 8 or later')
        request.picker = picker
        picker.send('setDelegate:', delegate)
        request.presenter = uikit.top_view_controller()
        if request.presenter is None:
            with _lock:
                _pending.pop(key, None)
            raise ActivityNotFoundException('No controller available to present activity')
        if request.presenter.responds('presentViewController:animated:completion:'):
            request.presenter.send('presentViewController:animated:completion:', picker, True, None)
        else:
            request.presenter.send('presentModalViewController:animated:', picker, True)

    try:
        if native_views.on_main():
            present()
        else:
            objc.run_on_main_sync(present)
    except Exception:
        with _lock:
            _pending.pop(key, None)
        request.delegate = None
        request.picker = None
        raise
