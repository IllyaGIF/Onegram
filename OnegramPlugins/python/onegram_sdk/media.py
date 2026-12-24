import ctypes
import concurrent.futures
import math
import os
import shutil
import struct
import tempfile
import threading
import uuid
import zlib
from urllib.parse import urlsplit

from onegram import lifecycle, objc, paths, scope
from onegram.native import native_image, native_views, uikit
from onegram_sdk import _core
from onegram_sdk._core import SDKError, PluginUnloadedError, add_cleanup, run_in_background, run_on_main

__all__ = ('Image', 'qr_generate', 'qr_read', 'AudioPlayer', 'StreamAudioPlayer', 'play_audio', 'pick_image', 'pick_file', 'share', 'open_in',
           'capture_scene', 'record_scene', 'capture_view', 'record_view', 'save_to_photos', 'compress_video')

_MAX_PIXELS = 12000000
_delegate_class = None
_delegate_lock = threading.RLock()
_pending = set()
_pending_lock = threading.RLock()


class _CaptureTask(_core.Task):
    def __init__(self):
        super().__init__(_core.current_plugin(), lifecycle.capture(), scope.capture())
        self._abort = None
        self._capture_cancelled = False

    def cancel(self):
        if self.done():
            return False
        self._capture_cancelled = True
        if self._abort is not None:
            self._abort()
        self._future.cancel()
        return True

    def cancelled(self):
        return self._capture_cancelled or super().cancelled()


def _capture_size(size):
    if not isinstance(size, (list, tuple)) or len(size) != 2:
        raise ValueError('Capture size must be [width, height]')
    if any(isinstance(value, bool) or not isinstance(value, (int, float)) or
           not math.isfinite(value) or value != int(value) for value in size):
        raise ValueError('Capture dimensions must be finite positive integers')
    width, height = (int(value) for value in size)
    from onegram_sdk import system
    try:
        hardware = system.device_info().get('hardware', '')
    except (SDKError, RuntimeError, OSError):
        hardware = ''
    constrained = hardware in ('iPhone4,1', 'iPad2,1', 'iPad2,2', 'iPad2,3', 'iPad2,4')
    limit = 480 if constrained else 720
    if not 1 <= width <= limit or not 1 <= height <= limit or width * height > limit * limit:
        raise SDKError('Scene capture exceeds the device pixel budget')
    return width, height, 8 if constrained else 12


def _capture_scene(scene, size, format_name, duration, fps, destination=None, view=False):
    from onegram_sdk.ui import Scene
    if view:
        if not isinstance(scene, objc.ObjCInstance):
            raise TypeError('View capture requires an attached native UIView')
    elif not isinstance(scene, Scene):
        scene = Scene(scene)
    width, height, tier_fps = _capture_size(size)
    if fps is None:
        fps = tier_fps
    if format_name not in ('png', 'gif', 'apng', 'mov'):
        raise ValueError('Scene recording format must be PNG, GIF, APNG, or MOV')
    if isinstance(duration, bool) or not isinstance(duration, (int, float)) or not math.isfinite(duration):
        raise ValueError('Invalid scene capture duration')
    if isinstance(fps, bool) or not isinstance(fps, int) or not 1 <= fps <= tier_fps:
        raise ValueError('Scene recording frame rate exceeds the device budget')
    if format_name == 'png':
        if duration != 0:
            raise ValueError('PNG snapshots must have zero duration')
        frames = 1
    else:
        if not 0 < duration <= 60:
            raise ValueError('Animated scene recording duration must be 0–60 seconds')
        frames = int(math.ceil(duration * fps))
        if frames > 720:
            raise SDKError('Scene recording exceeds the frame budget')
    record = _core.current_plugin()
    task = _CaptureTask()
    path = (os.path.join(paths.get('files'), 'scene-' + uuid.uuid4().hex + '.' + format_name)
            if destination is None else os.path.abspath(os.fspath(destination)))
    if not path.endswith('.' + format_name) or os.path.exists(path):
        raise ValueError('Capture destination must be a new file with the requested extension')
    options = {'width': width, 'height': height, 'format': format_name,
               'path': path, 'fps': fps, 'frames': frames}
    if not view:
        description = scene.description
        description['digest'] = scene.digest
    state = {'native': None, 'block': None, 'completed': False}

    def completed(filename, error):
        if state['completed']:
            return
        state['completed'] = True
        if not task.done():
            if task._capture_cancelled:
                task._future.set_exception(concurrent.futures.CancelledError())
            elif error is not None:
                task._future.set_exception(SDKError(str(error)))
            elif filename is None:
                task._future.set_exception(SDKError('Scene capture did not produce a file'))
            else:
                task._future.set_result(str(filename))
        block = state['block']
        state['block'] = None
        state['native'] = None
        if block is not None:
            block.release()

    def begin():
        if not task._start():
            return
        try:
            if not objc.available():
                raise SDKError('Native scene capture requires an iOS device')
            block = objc.Block(completed, 'v@@')
            state['block'] = block
            operation = objc.ObjCClass('OGPluginMediaCapture').send(
                'captureView:options:completion:' if view else 'captureDescription:options:completion:',
                scene if view else objc.to_foundation(description), objc.to_foundation(options), block)
            if operation is None:
                raise SDKError('Native scene capture rejected the requested media')
            state['native'] = operation
        except BaseException as error:
            completed(None, str(error))

    def cancel():
        operation = state['native']
        if operation is not None:
            native_views.post(lambda: operation.send('cancel'), system=True)
        elif not task.done():
            task._future.cancel()
    task._abort = cancel

    record.add_cleanup(cancel)
    native_views.post(begin)
    return task


def capture_scene(scene, size, *, path=None):
    return _capture_scene(scene, size, 'png', 0, 1, path)


def record_scene(scene, size, duration, *, format='mov', fps=None, path=None):
    return _capture_scene(scene, size, str(format).lower(), duration, fps, path)


def capture_view(view, size, *, path=None):
    return _capture_scene(view, size, 'png', 0, 1, path, True)


def record_view(view, size, duration, *, format='mov', fps=None, path=None):
    return _capture_scene(view, size, str(format).lower(), duration, fps, path, True)


def compress_video(source, *, include_audio=True, path=None):
    filename = os.path.abspath(os.fspath(source))
    if os.path.splitext(filename)[1].lower() not in ('.mp4', '.m4v', '.mov') or not os.path.isfile(filename):
        raise ValueError('Video compression requires an existing MP4 or QuickTime file')
    if not isinstance(include_audio, bool):
        raise TypeError('include_audio must be boolean')
    destination = (os.path.join(paths.get('files'), 'compressed-' + uuid.uuid4().hex + '.mp4')
                   if path is None else os.path.abspath(os.fspath(path)))
    if os.path.splitext(destination)[1].lower() != '.mp4' or os.path.exists(destination) or filename == destination:
        raise ValueError('Compressed video requires a new MP4 destination')
    record = _core.current_plugin()
    task = _CaptureTask()
    state = {'operation': None, 'block': None, 'completed': False}

    def completed(result, error):
        if state['completed']:
            return
        state['completed'] = True
        if not task.done():
            if task._capture_cancelled:
                task._future.set_exception(concurrent.futures.CancelledError())
            elif error is not None:
                task._future.set_exception(SDKError(str(error)))
            elif result is None:
                task._future.set_exception(SDKError('Video compression returned no media'))
            else:
                task._future.set_result(str(result))
        block = state['block']
        state['block'] = None
        state['operation'] = None
        if block is not None:
            block.release()

    def begin():
        if not task._start():
            return
        try:
            if not objc.available():
                raise SDKError('Video compression requires AVFoundation on an iOS device')
            block = objc.Block(completed, 'v@@')
            state['block'] = block
            operation = objc.ObjCClass('OGPluginMediaCompression').send(
                'compressVideo:options:completion:', objc.to_foundation(filename),
                objc.to_foundation({'path': destination, 'include_audio': include_audio}), block)
            if operation is None:
                raise SDKError('Native video compression rejected this media file')
            state['operation'] = operation
        except BaseException as error:
            completed(None, str(error))

    def cancel():
        operation = state['operation']
        if operation is not None:
            native_views.post(lambda: operation.send('cancel'), system=True)
        elif not task.done():
            task._future.cancel()

    task._abort = cancel
    record.add_cleanup(cancel)
    native_views.post(begin)
    return task


def save_to_photos(path):
    filename = os.path.abspath(os.fspath(path))
    if os.path.splitext(filename)[1].lower() not in ('.png', '.mov') or not os.path.isfile(filename):
        raise ValueError('Photo Library accepts an existing PNG or MOV file')
    record = _core.current_plugin()
    task = _core.Task(record, lifecycle.capture(), scope.capture())
    state = {'block': None}

    def completed(error):
        if not task.done():
            if error is None:
                task._future.set_result(filename)
            else:
                task._future.set_exception(SDKError(str(error)))
        block = state['block']
        state['block'] = None
        if block is not None:
            block.release()

    def begin():
        if not task._start():
            return
        try:
            if not objc.available():
                raise SDKError('Saving to Photos requires an iOS device')
            block = objc.Block(completed, 'v@')
            state['block'] = block
            success = objc.ObjCClass('OGPluginMediaCapture').send('saveToPhotos:completion:',
                                                                 objc.to_foundation(filename), block)
            if not success:
                raise SDKError('Photo Library rejected the media file')
        except BaseException as error:
            completed(str(error))

    native_views.post(begin)
    return task


def _dimensions(width, height):
    width, height = int(width), int(height)
    if width < 1 or height < 1 or width * height > _MAX_PIXELS:
        raise SDKError('Image dimensions exceed the Onegram SDK memory limit')
    return width, height


def _chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)


def _png(width, height, pixels):
    compressor = zlib.compressobj(6)
    pieces = []
    stride = width * 4
    for offset in range(0, len(pixels), stride):
        line = bytearray(pixels[offset:offset + stride])
        for position in range(0, stride, 4):
            alpha = line[position + 3]
            if 0 < alpha < 255:
                for channel in range(3):
                    line[position + channel] = min(255, (line[position + channel] * 255 + alpha // 2) // alpha)
        pieces.append(compressor.compress(b'\x00' + line))
    pieces.append(compressor.flush())
    header = struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0)
    return b'\x89PNG\r\n\x1a\n' + _chunk(b'IHDR', header) + _chunk(b'IDAT', b''.join(pieces)) + _chunk(b'IEND', b'')


class Image:
    def __init__(self, source):
        if hasattr(source, 'read'):
            data = source.read()
        elif isinstance(source, (str, os.PathLike)):
            with open(source, 'rb') as stream:
                data = stream.read()
        elif isinstance(source, (bytes, bytearray, memoryview)):
            data = bytes(source)
        else:
            raise SDKError('Image expects encoded bytes, a path, or a readable binary stream; PIL images are not supported on iOS')
        info = native_image.probe(data)
        if info is None:
            raise SDKError('Unsupported or damaged image; install-free decoding uses ImageIO, not PIL')
        _dimensions(info[0], info[1])
        try:
            decoded = native_image.decode(data)
        except (ValueError, IndexError, struct.error, zlib.error) as error:
            raise SDKError('Invalid image data') from error
        if decoded is None:
            raise SDKError('The image format cannot be decoded by ImageIO')
        self.width, self.height, self._pixels, self.has_alpha, self.format = decoded

    @classmethod
    def from_bytes(cls, data):
        return cls(data)

    @classmethod
    def open(cls, path):
        return cls(path)

    @classmethod
    def _from_pixels(cls, width, height, pixels, has_alpha=True, image_format=None):
        _dimensions(width, height)
        instance = cls.__new__(cls)
        instance.width, instance.height = width, height
        instance._pixels = pixels
        instance.has_alpha = bool(has_alpha)
        instance.format = image_format
        return instance

    def crop(self, x, y, width, height):
        x, y = int(x), int(y)
        width, height = _dimensions(width, height)
        if x < 0 or y < 0 or x + width > self.width or y + height > self.height:
            raise ValueError('Crop rectangle lies outside image bounds')
        stride = self.width * 4
        size = width * 4
        result = bytearray(width * height * 4)
        for row in range(height):
            start = (y + row) * stride + x * 4
            result[row * size:(row + 1) * size] = self._pixels[start:start + size]
        return self._from_pixels(width, height, result, self.has_alpha, self.format)

    def has_transparency(self):
        return self.has_alpha and any(self._pixels[offset] < 255 for offset in range(3, len(self._pixels), 4))

    def resize(self, width, height, *, nearest=False):
        width, height = _dimensions(width, height)
        if (width, height) == (self.width, self.height):
            return self._from_pixels(width, height, bytearray(self._pixels), self.has_alpha, self.format)
        if native_image.available():
            from onegram.native.native_frameworks import function
            source = native_image.cg_image(self._pixels, self.width, self.height, self.width * 4, not self.has_alpha)
            if not source:
                raise SDKError('CoreGraphics could not create the source image')
            output = bytearray(width * height * 4)
            buffer = (ctypes.c_char * len(output)).from_buffer(output)
            try:
                space = function('CoreGraphics', 'CGColorSpaceCreateDeviceRGB', ctypes.c_void_p)()
                try:
                    context = function('CoreGraphics', 'CGBitmapContextCreate', ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t,
                                       ctypes.c_size_t, ctypes.c_size_t, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_uint32)(
                        buffer, width, height, 8, width * 4, space, 1 | (4 << 12))
                finally:
                    function('CoreGraphics', 'CGColorSpaceRelease', None, ctypes.c_void_p)(space)
                if not context:
                    raise SDKError('CoreGraphics could not allocate the resized image')
                try:
                    function('CoreGraphics', 'CGContextSetInterpolationQuality', None, ctypes.c_void_p, ctypes.c_int)(
                        context, 1 if nearest else 3)
                    function('CoreGraphics', 'CGContextDrawImage', None, ctypes.c_void_p, native_image.CGRect,
                             ctypes.c_void_p)(context, native_image.CGRect(0, 0, width, height), source)
                finally:
                    function('CoreGraphics', 'CGContextRelease', None, ctypes.c_void_p)(context)
            finally:
                native_image.release_image(source)
        else:
            output = bytearray(width * height * 4)
            x_index = [min(self.width - 1, x * self.width // width) * 4 for x in range(width)]
            for y in range(height):
                row = y * width * 4
                source_row = (y * self.height // height) * self.width * 4
                for x, offset in enumerate(x_index):
                    output[row + x * 4:row + x * 4 + 4] = self._pixels[source_row + offset:source_row + offset + 4]
        return self._from_pixels(width, height, output, self.has_alpha, self.format)

    def to_png(self):
        if not native_image.available():
            return _png(self.width, self.height, self._pixels)
        image = native_image.cg_image(self._pixels, self.width, self.height, self.width * 4, not self.has_alpha)
        if not image:
            raise SDKError('CoreGraphics failed to encode PNG')
        try:
            result = native_image._encode('public.png', image, None)
        finally:
            native_image.release_image(image)
        if not result:
            raise SDKError('ImageIO failed to encode PNG')
        return bytes(result)

    def to_jpeg(self, quality=85):
        quality = int(quality)
        if not 1 <= quality <= 100:
            raise ValueError('JPEG quality must be between 1 and 100')
        if not native_image.available():
            raise SDKError('JPEG encoding requires iOS ImageIO; PIL is not bundled with Onegram')
        result = native_image.encode_jpeg(self._pixels, self.width, self.height, quality)
        if not result:
            raise SDKError('ImageIO failed to encode JPEG')
        return bytes(result)

    def save(self, path, *, format=None, quality=85):
        destination = os.fspath(path)
        kind = (format or os.path.splitext(destination)[1].lstrip('.')).lower()
        if kind in ('jpg', 'jpeg'):
            data = self.to_jpeg(quality)
        elif kind == 'png':
            data = self.to_png()
        else:
            raise SDKError('Image output format must be PNG or JPEG')
        with open(destination, 'wb') as output:
            output.write(data)
        return destination


def _core_image():
    if not objc.available():
        raise SDKError('CoreImage requires an iOS device')
    ctypes.CDLL('/System/Library/Frameworks/CoreImage.framework/CoreImage')


def qr_generate(text, size=256):
    _core_image()
    size, _ = _dimensions(size, size)
    generator = objc.ObjCClass('CIFilter').send('filterWithName:', 'CIQRCodeGenerator')
    if generator is None:
        raise SDKError('QR generation is unavailable: CIQRCodeGenerator requires iOS 7 or later')
    generator.send('setValue:forKey:', objc.to_foundation(str(text).encode('utf-8')), 'inputMessage')
    result = generator.send('outputImage')
    if result is None:
        raise SDKError('CoreImage could not generate a QR code')
    extent = result.send('extent')
    width, height = _dimensions(round(extent.size.width), round(extent.size.height))
    context = objc.ObjCClass('CIContext').send('contextWithOptions:', None)
    image = context.send('createCGImage:fromRect:', result, extent)
    if image is None:
        raise SDKError('CoreImage could not render the QR code')
    pointer = image.pointer if hasattr(image, 'pointer') else image
    try:
        pixels = bytearray(width * height * 4)
        native_image._render(pointer, pixels, width, height)
    finally:
        native_image.release_image(pointer)
    return Image._from_pixels(width, height, pixels).resize(size, size, nearest=True)


def qr_read(source):
    _core_image()
    image = source if isinstance(source, Image) else Image(source)
    detector = objc.ObjCClass('CIDetector').send('detectorOfType:context:options:', 'CIDetectorTypeQRCode', None, None)
    if detector is None:
        raise SDKError('QR detection is unavailable: this iOS version has no CIDetectorTypeQRCode')
    data = objc.to_foundation(image.to_png())
    ci_image = objc.ObjCClass('CIImage').send('imageWithData:', data)
    if ci_image is None:
        raise SDKError('CoreImage could not read the image')
    features = detector.send('featuresInImage:', ci_image)
    found = []
    for index in range(int(features.send('count'))):
        feature = features.send('objectAtIndex:', index)
        if feature.responds('messageString'):
            message = objc.to_python(feature.send('messageString'))
            if message is not None:
                found.append(message)
    return found


class AudioPlayer:
    def __init__(self, path):
        self.path = os.fspath(path)
        self._player = None
        self._lock = threading.RLock()
        self._closed = False
        add_cleanup(self._cleanup)

    def _prepare(self):
        if self._closed:
            raise PluginUnloadedError('AudioPlayer belongs to an unloaded plugin')
        if not objc.available():
            raise SDKError('AVAudioPlayer requires an iOS device')
        player = self._player
        if player is None:
            ctypes.CDLL('/System/Library/Frameworks/AVFoundation.framework/AVFoundation')
            url = objc.ObjCClass('NSURL').send('fileURLWithPath:', self.path)
            player = objc.ObjCClass('AVAudioPlayer').send('alloc').send('initWithContentsOfURL:error:', url, None)
            if player is None:
                raise SDKError('AVAudioPlayer could not open %s' % self.path)
            player.send('prepareToPlay')
            self._player = player
        if self._closed:
            player.send('stop')
            raise PluginUnloadedError('AudioPlayer belongs to an unloaded plugin')
        return player

    def play(self, *, volume=None, looping=None, position=None):
        if volume is not None:
            volume = float(volume)
            if not math.isfinite(volume) or not 0 <= volume <= 1:
                raise ValueError('Audio volume must be between 0 and 1')
        if position is not None:
            position = float(position)
            if not math.isfinite(position) or position < 0:
                raise ValueError('Audio seek time must be finite and nonnegative')

        def action():
            with self._lock:
                player = self._prepare()
                if volume is not None:
                    player.send('setVolume:', volume)
                if looping is not None:
                    player.send('setNumberOfLoops:', -1 if looping else 0)
                if position is not None:
                    player.send('setCurrentTime:', min(position, float(player.send('duration'))))
                if not player.send('play'):
                    raise SDKError('AVAudioPlayer could not start playback')
                return self
        return run_in_background(action)

    def stop(self):
        def action():
            with self._lock:
                if self._player is not None:
                    self._player.send('stop')
                    self._player.send('setCurrentTime:', 0.0)
                return True
        return run_in_background(action)

    def set_volume(self, volume):
        value = float(volume)
        if not math.isfinite(value) or not 0.0 <= value <= 1.0:
            raise ValueError('Audio volume must be between 0 and 1')

        def action():
            with self._lock:
                self._prepare().send('setVolume:', value)
                return self
        return run_in_background(action)

    def set_looping(self, enabled):
        def action():
            with self._lock:
                self._prepare().send('setNumberOfLoops:', -1 if bool(enabled) else 0)
                return self
        return run_in_background(action)

    def seek(self, seconds):
        position = float(seconds)
        if not math.isfinite(position) or position < 0:
            raise ValueError('Audio seek time must be finite and nonnegative')

        def action():
            with self._lock:
                player = self._prepare()
                player.send('setCurrentTime:', min(position, float(player.send('duration'))))
                return self
        return run_in_background(action)

    def duration(self):
        def action():
            with self._lock:
                return float(self._prepare().send('duration'))
        return run_in_background(action)

    def _cleanup(self):
        self._closed = True
        player = self._player
        self._player = None
        if player is not None:
            native_views.post(lambda: player.send('stop'), system=True)


class StreamAudioPlayer:
    def __init__(self, url):
        if not isinstance(url, str):
            raise TypeError('Stream URL must be a string')
        parts = urlsplit(url)
        if (parts.scheme != 'https' or not parts.hostname or parts.username is not None or
                parts.password is not None or parts.fragment or len(url) > 4096):
            raise ValueError('Streaming audio requires a secure HTTPS URL without credentials')
        self.url = url
        self._player = None
        self._lock = threading.RLock()
        self._closed = False
        self._error = None
        add_cleanup(self._cleanup)

    class _Events:
        def __init__(self, owner):
            self.owner = owner

        def completed(self):
            return None

        def seeked(self):
            return None

        def failed(self):
            self.owner._error = SDKError('Streaming audio playback failed')

    def _prepare(self):
        if self._closed:
            raise PluginUnloadedError('StreamAudioPlayer belongs to an unloaded plugin')
        if not objc.available():
            raise SDKError('Streaming audio requires an iOS device')
        if self._player is None:
            from onegram.emulation import android_media_backend_ios
            player = android_media_backend_ios.Player(self.url, self._Events(self))
            try:
                player.prepare()
            except BaseException:
                player.release()
                raise
            self._player = player
        if self._closed:
            player, self._player = self._player, None
            if player is not None:
                native_views.post(player.release, system=True)
            raise PluginUnloadedError('StreamAudioPlayer belongs to an unloaded plugin')
        if self._error is not None:
            raise self._error
        return self._player

    def play(self, *, volume=None, looping=None, position=None):
        if volume is not None:
            volume = float(volume)
            if not math.isfinite(volume) or not 0 <= volume <= 1:
                raise ValueError('Audio volume must be between 0 and 1')
        if position is not None:
            position = float(position)
            if not math.isfinite(position) or position < 0:
                raise ValueError('Audio seek time must be finite and nonnegative')

        def action():
            with self._lock:
                player = self._prepare()
                if volume is not None:
                    player.set_volume(volume, volume)
                if looping is not None:
                    player.set_looping(bool(looping))
                if position is not None:
                    player.seek(int(position * 1000))
                player.play()
                return self
        return run_in_background(action)

    def duration(self):
        def action():
            with self._lock:
                return max(0, self._prepare().duration_ms()) / 1000.0
        return run_in_background(action)

    def set_volume(self, volume):
        value = float(volume)
        if not math.isfinite(value) or not 0 <= value <= 1:
            raise ValueError('Audio volume must be between 0 and 1')

        def action():
            with self._lock:
                self._prepare().set_volume(value, value)
                return self
        return run_in_background(action)

    def set_looping(self, enabled):
        def action():
            with self._lock:
                self._prepare().set_looping(bool(enabled))
                return self
        return run_in_background(action)

    def seek(self, seconds):
        position = float(seconds)
        if not math.isfinite(position) or position < 0:
            raise ValueError('Audio seek time must be finite and nonnegative')

        def action():
            with self._lock:
                self._prepare().seek(int(position * 1000))
                return self
        return run_in_background(action)

    def stop(self):
        def action():
            with self._lock:
                player, self._player = self._player, None
                if player is not None:
                    player.release()
                return True
        return run_in_background(action)

    def _cleanup(self):
        self._closed = True
        player, self._player = self._player, None
        if player is not None:
            native_views.post(player.release, system=True)


def play_audio(path):
    return AudioPlayer(path).play()


def _picker_delegate():
    global _delegate_class
    with _delegate_lock:
        if _delegate_class is not None:
            return _delegate_class

        @objc.define('OGSDKMediaSelectionDelegate', 'NSObject', protocols=('UIImagePickerControllerDelegate', 'UINavigationControllerDelegate', 'UIDocumentPickerDelegate'))
        class Delegate(objc.ObjCPeer):
            operation = None

            @objc.method('v@:@@')
            def imagePickerController_didFinishPickingMediaWithInfo_(self, picker, info):
                try:
                    image = info.send('objectForKey:', objc.ns_string('UIImagePickerControllerOriginalImage'))
                    if image is None:
                        raise SDKError('The image picker did not provide an image')
                    self.operation.image(image)
                except Exception as error:
                    self.operation.finish(error=error)

            @objc.method('v@:@')
            def imagePickerControllerDidCancel_(self, picker):
                self.operation.finish(None)

            @objc.method('v@:@@')
            def documentPicker_didPickDocumentAtURL_(self, picker, url):
                self.operation.document(url)

            @objc.method('v@:@@')
            def documentPicker_didPickDocumentsAtURLs_(self, picker, urls):
                url = urls.send('objectAtIndex:', 0) if urls.send('count') else None
                self.operation.document(url)

            @objc.method('v@:@')
            def documentPickerWasCancelled_(self, picker):
                self.operation.finish(None)

        _delegate_class = Delegate
        return Delegate


class _Operation:
    def __init__(self, kind, files=None, text=None):
        self.kind = kind
        self.files = files
        self.text = text
        self.task = _core._task()
        self.plugin_id = self.task._record.id
        self.presenter = None
        self.controller = None
        self.delegate = None
        self.block = None
        self.document_url = None
        self.security_access = False
        self.presented = False
        self._lock = threading.RLock()
        self._finished = False
        with _pending_lock:
            _pending.add(self)
        add_cleanup(self.unload)
        run_on_main(self.present)

    def _transfer(self, function):
        with scope.plugin(self.task._record):
            task = _core.run_in_background(function)

        def completed(finished):
            try:
                result = finished.result()
            except Exception as error:
                native_views.post(lambda error=error: self.finish(error=error), system=True)
            else:
                native_views.post(lambda: self.finish(result), system=True)

        task.add_done_callback(completed)

    def image(self, image):
        target = os.path.join(paths.get('files'), self.plugin_id, uuid.uuid4().hex + '.png')

        def encode():
            with objc.AutoreleasePool():
                encoder = uikit.uikit_library().UIImagePNGRepresentation
                encoder.restype = ctypes.c_void_p
                encoder.argtypes = [ctypes.c_void_p]
                pointer = encoder(image.pointer)
                if not pointer:
                    raise SDKError('UIImagePNGRepresentation failed')
                data = objc.ObjCInstance(pointer)
                os.makedirs(os.path.dirname(target), exist_ok=True)
                if not data.send('writeToFile:atomically:', target, True):
                    raise SDKError('Unable to save the selected image')
                return target

        self._transfer(encode)

    def document(self, url):
        if url is None:
            self.finish(None)
            return
        source = objc.to_python(url.send('path'))
        if not source:
            self.finish(error=SDKError('Document picker did not return a local file URL'))
            return
        self.document_url = url
        if url.responds('startAccessingSecurityScopedResource'):
            self.security_access = bool(url.send('startAccessingSecurityScopedResource'))
        filename = os.path.basename(source)
        target = os.path.join(paths.get('files'), self.plugin_id, uuid.uuid4().hex + '-' + filename)

        def transfer():
            os.makedirs(os.path.dirname(target), exist_ok=True)
            temporary = None
            try:
                with tempfile.NamedTemporaryFile(dir=os.path.dirname(target), prefix='.onegram-document-', delete=False) as output:
                    temporary = output.name
                    with open(source, 'rb') as input_file:
                        shutil.copyfileobj(input_file, output, 65536)
                os.replace(temporary, target)
                temporary = None
            finally:
                if temporary is not None and os.path.exists(temporary):
                    os.unlink(temporary)
            return target

        self._transfer(transfer)

    def present(self):
        if not self.task._start():
            self.finish()
            return
        try:
            if not objc.available():
                raise SDKError('Media selection and sharing require UIKit')
            self.presenter = uikit.top_view_controller()
            if self.presenter is None:
                raise SDKError('No visible controller is available to present the picker')
            if self.kind == 'image':
                self.controller = objc.ObjCClass('UIImagePickerController').send('alloc').send('init')
                self.controller.send('setSourceType:', 0)
                self.controller.send('setMediaTypes:', objc.to_foundation(['public.image']))
            elif self.kind == 'file':
                if not uikit.has_class('UIDocumentPickerViewController'):
                    raise SDKError('Document selection requires iOS 8 or later; iOS 6 has only the photo library picker')
                self.controller = objc.ObjCClass('UIDocumentPickerViewController').send('alloc').send('initWithDocumentTypes:inMode:',
                                                                                       objc.to_foundation(['public.data']), 0)
            else:
                if not uikit.has_class('UIActivityViewController'):
                    raise SDKError('The system share sheet requires iOS 6 or later')
                items = []
                if self.text is not None:
                    items.append(self.text)
                for path in self.files:
                    if not os.path.isfile(path):
                        raise SDKError('File does not exist: %s' % path)
                    items.append(objc.ObjCClass('NSURL').send('fileURLWithPath:', path))
                if not items:
                    raise ValueError('share requires text or at least one file')
                self.controller = objc.ObjCClass('UIActivityViewController').send('alloc').send('initWithActivityItems:applicationActivities:',
                                                                                    objc.to_foundation(items), None)
                if self.controller.responds('setCompletionWithItemsHandler:'):
                    self.block = objc.Block(lambda kind, done, returned, error: self.finish(bool(done)),
                                            'v@' + native_views.BOOL_ENCODING + '@@')
                    self.controller.send('setCompletionWithItemsHandler:', self.block)
                elif self.controller.responds('setCompletionHandler:'):
                    self.block = objc.Block(lambda kind, done: self.finish(bool(done)), 'v@' + native_views.BOOL_ENCODING)
                    self.controller.send('setCompletionHandler:', self.block)
                else:
                    raise SDKError('The system share sheet has no completion handler')
                if self.controller.responds('popoverPresentationController'):
                    popover = self.controller.send('popoverPresentationController')
                    if popover is not None:
                        view = self.presenter.send('view')
                        bounds = view.send('bounds')
                        popover.send('setSourceView:', view)
                        popover.send('setSourceRect:', objc.CGRect.make(bounds.size.width / 2, bounds.size.height / 2, 1, 1))
            if self.kind in ('image', 'file'):
                self.delegate = _picker_delegate().create()
                objc.peer(self.delegate).operation = self
                self.controller.send('setDelegate:', self.delegate)
            if self.presenter.responds('presentViewController:animated:completion:'):
                self.presenter.send('presentViewController:animated:completion:', self.controller, True, None)
            else:
                self.presenter.send('presentModalViewController:animated:', self.controller, True)
            self.presented = True
        except Exception as error:
            self.finish(error=error)

    def _dismiss(self):
        controller, presenter = self.controller, self.presenter
        if controller is not None and self.kind in ('image', 'file'):
            controller.send('setDelegate:', None)
        if presenter is not None and controller is not None and self.presented:
            if presenter.responds('dismissViewControllerAnimated:completion:'):
                presenter.send('dismissViewControllerAnimated:completion:', True, None)
            else:
                presenter.send('dismissModalViewControllerAnimated:', True)
        self.presented = False
        if self.document_url is not None and self.security_access:
            self.document_url.send('stopAccessingSecurityScopedResource')
        self.document_url = None
        self.security_access = False
        self.controller = None
        self.presenter = None
        self.delegate = None
        if self.block is not None:
            self.block.release()
            self.block = None

    def finish(self, value=None, error=None):
        with self._lock:
            if self._finished:
                return
            self._finished = True
            if not self.task.done():
                if error is not None:
                    self.task._future.set_exception(error)
                else:
                    self.task._future.set_result(value)
        with _pending_lock:
            _pending.discard(self)
        self.task._record.remove_cleanup(self.unload)
        self._dismiss()

    def unload(self):
        with self._lock:
            if self._finished:
                return
            self._finished = True
            if not self.task.done():
                if not self.task.cancel():
                    self.task._future.set_exception(PluginUnloadedError('Plugin unloaded during a UIKit operation'))
        with _pending_lock:
            _pending.discard(self)
        native_views.post(self._dismiss, system=True)


def pick_image():
    return _Operation('image').task


def pick_file():
    return _Operation('file').task


def share(text=None, files=None):
    return _Operation('share', [os.fspath(path) for path in (files or ())], text).task


_open_delegate_class = None


def _open_delegate():
    global _open_delegate_class
    with _delegate_lock:
        if _open_delegate_class is not None:
            return _open_delegate_class

        @objc.define('OGSDKDocumentOpenDelegate', 'NSObject', protocols=('UIDocumentInteractionControllerDelegate',))
        class Delegate(objc.ObjCPeer):
            operation = None

            @objc.method('v@:@')
            def documentInteractionControllerDidDismissOpenInMenu_(self, controller):
                operation = self.operation
                native_views.post(lambda: operation.finish(True), system=True)

            @objc.method('v@:@@')
            def documentInteractionController_didEndSendingToApplication_(self, controller, application):
                operation = self.operation
                native_views.post(lambda: operation.finish(True), system=True)

        _open_delegate_class = Delegate
        return Delegate


class _DocumentOpenOperation:
    def __init__(self, path):
        self.path = os.fspath(path)
        self.task = _core._task()
        self.controller = None
        self.delegate = None
        self.finished = False
        self.lock = threading.RLock()
        add_cleanup(self.unload)
        run_on_main(self.present)

    def present(self):
        if not self.task._start():
            return
        try:
            if not os.path.isfile(self.path):
                raise FileNotFoundError(self.path)
            if not objc.available():
                raise SDKError('Open In requires UIKit')
            if not uikit.has_class('UIDocumentInteractionController'):
                raise SDKError('Open In requires iOS 3.2 or later')
            controller = uikit.top_view_controller()
            if controller is None:
                raise SDKError('No visible controller is available')
            self.controller = objc.ObjCClass('UIDocumentInteractionController').send('interactionControllerWithURL:', objc.ObjCClass('NSURL').send('fileURLWithPath:', self.path))
            self.delegate = _open_delegate().create()
            objc.peer(self.delegate).operation = self
            self.controller.send('setDelegate:', self.delegate)
            view = controller.send('view')
            bounds = view.send('bounds')
            rect = objc.CGRect.make(bounds.size.width / 2, bounds.size.height / 2, 1, 1)
            if not self.controller.send('presentOpenInMenuFromRect:inView:animated:', rect, view, True):
                raise SDKError('No application can open this document')
        except BaseException as error:
            self.finish(error=error)

    def finish(self, value=None, error=None):
        with self.lock:
            if self.finished:
                return
            self.finished = True
        if not self.task.done():
            if error is not None:
                self.task._future.set_exception(error)
            else:
                self.task._future.set_result(value)
        self.task._record.remove_cleanup(self.unload)
        if self.controller is not None:
            self.controller.send('setDelegate:', None)
            self.controller = None
        self.delegate = None

    def unload(self):
        if not self.task.done():
            self.task.cancel()

        def dismiss():
            if self.controller is not None:
                self.controller.send('dismissMenuAnimated:', False)
            self.finish(False)

        native_views.post(dismiss, system=True)


def open_in(path):
    return _DocumentOpenOperation(path).task
