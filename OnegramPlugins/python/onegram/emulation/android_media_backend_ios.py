import ctypes
import threading

from onegram import objc, sink
from onegram.native import native_views, uikit

_lock = threading.RLock()
_state = {}
_PORT_OVERRIDE_SPEAKER = 0x73706b72
_PORT_OVERRIDE_NONE = 0


def _framework(name):
    with _lock:
        library = _state.get(name)
        if library is None:
            try:
                library = ctypes.CDLL('/System/Library/Frameworks/%s.framework/%s' % (name, name))
            except OSError:
                library = False
            _state[name] = library
        return library or None


def _main(function):
    if objc.is_main_thread():
        return function()
    result = []
    objc.run_on_main_sync(lambda: result.append(function()))
    return result[0] if result else None


def _classes():
    with _lock:
        classes = _state.get('classes')
        if classes is not None:
            return classes
        _framework('AVFoundation')
        from onegram.objc import ObjCPeer, define, method

        @define('OGMediaPlayerDelegate', 'NSObject')
        class Delegate(ObjCPeer):
            target = None

            @method('v@:@' + native_views.BOOL_ENCODING)
            def audioPlayerDidFinishPlaying_successfully_(self, player, successfully):
                target = self.target
                if target is not None:
                    target._finished(bool(successfully))

            @method('v@:@@')
            def audioPlayerDecodeErrorDidOccur_error_(self, player, error):
                target = self.target
                if target is not None:
                    target._failed()

            @method('v@:@')
            def itemDidFinish_(self, notification):
                target = self.target
                if target is not None:
                    target._finished(True)

            @method('v@:@')
            def itemDidFail_(self, notification):
                target = self.target
                if target is not None:
                    target._failed()

        classes = {'delegate': Delegate}
        _state['classes'] = classes
        return classes


def _url(source):
    if '://' in source:
        return uikit.cls('NSURL').send('URLWithString:', source)
    return uikit.cls('NSURL').send('fileURLWithPath:', source)


def _seconds(value):
    names = [field[0] for field in value._fields_]
    if 'value' in names:
        amount, scale = value.value, value.timescale
    else:
        amount, scale = getattr(value, names[0]), getattr(value, names[1])
    return float(amount) / float(scale) if scale else 0.0


class Player(object):
    def __init__(self, source, events):
        self._source = source
        self._events = events
        self._audio = None
        self._player = None
        self._item = None
        self._delegate = None
        self._duration_ms = -1
        self._video_size = (0, 0)
        self._looping = False
        self._volume = (1.0, 1.0)
        self._rate = 1.0
        self._surface = None
        self._video_layer = None

    def _remote(self):
        return '://' in self._source and not self._source.startswith('file://')

    def prepare(self):
        def create():
            classes = _classes()
            delegate = classes['delegate'].create()
            objc.peer(delegate).target = self
            self._delegate = delegate
            url = _url(self._source)
            if url is None:
                return False
            has_video = False
            if uikit.has_class('AVURLAsset'):
                asset = uikit.cls('AVURLAsset').send('URLAssetWithURL:options:', url, None)
                tracks = asset.send('tracksWithMediaType:', objc.ns_string('vide')) if asset is not None else None
                has_video = tracks is not None and tracks.send('count') > 0
                if has_video:
                    track = tracks.send('objectAtIndex:', 0)
                    size = track.send('naturalSize')
                    transform = track.send('preferredTransform')
                    width, height = abs(size.width), abs(size.height)
                    if abs(transform.b) == 1.0 and abs(transform.c) == 1.0:
                        width, height = height, width
                    self._video_size = (int(width), int(height))
            if not self._remote() and not has_video:
                player = uikit.cls('AVAudioPlayer').send('alloc').send('initWithContentsOfURL:error:', url, None)
                if player is None:
                    return False
                player.send('setDelegate:', delegate)
                if player.responds('setEnableRate:'):
                    player.send('setEnableRate:', True)
                player.send('prepareToPlay')
                self._audio = player
                self._duration_ms = int(round(float(player.send('duration')) * 1000.0))
                return True
            if not uikit.has_class('AVPlayer'):
                return False
            item = uikit.cls('AVPlayerItem').send('playerItemWithURL:', url)
            player = uikit.cls('AVPlayer').send('playerWithPlayerItem:', item)
            if player is None:
                return False
            center = uikit.cls('NSNotificationCenter').send('defaultCenter')
            center.send('addObserver:selector:name:object:', delegate, objc.selector('itemDidFinish:'),
                        objc.ns_string('AVPlayerItemDidPlayToEndTimeNotification'), item)
            center.send('addObserver:selector:name:object:', delegate, objc.selector('itemDidFail:'),
                        objc.ns_string('AVPlayerItemFailedToPlayToEndTimeNotification'), item)
            self._player = player
            self._item = item
            self._attach_surface()
            asset = item.send('asset')
            duration = _seconds(asset.send('duration')) if asset is not None else 0.0
            self._duration_ms = int(round(duration * 1000.0)) if duration > 0 else -1
            return True
        if not _main(create):
            raise IOError('Prepare failed.: status=0x1')
        return self._duration_ms

    def _attach_surface(self):
        if self._video_layer is not None:
            self._video_layer.send('removeFromSuperlayer')
            self._video_layer = None
        if self._player is None or self._surface is None or not uikit.has_class('AVPlayerLayer'):
            return
        try:
            parent = self._surface.getNativeLayer()
        except RuntimeError:
            return
        layer = uikit.cls('AVPlayerLayer').send('playerLayerWithPlayer:', self._player)
        layer.send('setFrame:', parent.send('bounds'))
        layer.send('setVideoGravity:', objc.ns_string('AVLayerVideoGravityResizeAspect'))
        parent.send('addSublayer:', layer)
        self._video_layer = layer

    def set_surface(self, surface):
        self._surface = surface
        _main(self._attach_surface)

    def video_size(self):
        return self._video_size

    def duration_ms(self):
        return self._duration_ms

    def _finished(self, successfully):
        if self._audio is not None and self._looping:
            return
        if self._player is not None and self._looping:
            self._player.send('seekToTime:', (0, 1, 1, 0))
            self._player.send('play')
            return
        if successfully:
            self._events.completed()
        else:
            self._events.failed()

    def _failed(self):
        self._events.failed()

    def position_ms(self):
        def read():
            if self._audio is not None:
                return int(round(float(self._audio.send('currentTime')) * 1000.0))
            if self._player is not None:
                return int(round(_seconds(self._player.send('currentTime')) * 1000.0))
            return 0
        return _main(read)

    def play(self):
        def apply():
            if self._audio is not None:
                self._audio.send('play')
            elif self._player is not None:
                if self._player.responds('setRate:'):
                    self._player.send('setRate:', self._rate)
                else:
                    self._player.send('play')
        _main(apply)

    def pause(self):
        def apply():
            target = self._audio or self._player
            if target is not None:
                target.send('pause')
        _main(apply)

    def stop(self):
        def apply():
            if self._audio is not None:
                self._audio.send('stop')
                self._audio.send('setCurrentTime:', 0.0)
            elif self._player is not None:
                self._player.send('pause')
                self._player.send('seekToTime:', (0, 1, 1, 0))
        _main(apply)

    def seek(self, milliseconds):
        def apply():
            if self._audio is not None:
                self._audio.send('setCurrentTime:', max(0.0, milliseconds / 1000.0))
            elif self._player is not None:
                self._player.send('seekToTime:', (int(milliseconds), 1000, 1, 0))
        _main(apply)
        self._events.seeked()

    def playing(self):
        def read():
            if self._audio is not None:
                return bool(self._audio.send('isPlaying'))
            if self._player is not None:
                return float(self._player.send('rate')) != 0.0
            return False
        return _main(read)

    def set_volume(self, left, right):
        self._volume = (float(left), float(right))

        def apply():
            level = max(self._volume)
            if self._audio is not None:
                self._audio.send('setVolume:', level)
                if self._audio.responds('setPan:') and level > 0:
                    self._audio.send('setPan:', (self._volume[1] - self._volume[0]) / level)
            elif self._player is not None and self._player.responds('setVolume:'):
                self._player.send('setVolume:', level)
        _main(apply)

    def volume(self):
        return self._volume

    def set_looping(self, looping):
        self._looping = bool(looping)

        def apply():
            if self._audio is not None:
                self._audio.send('setNumberOfLoops:', -1 if self._looping else 0)
        _main(apply)

    def set_rate(self, rate):
        self._rate = float(rate)

        def apply():
            if self._audio is not None and self._audio.responds('setRate:'):
                self._audio.send('setRate:', self._rate)
                return True
            if self._player is not None and self._player.responds('setRate:'):
                if float(self._player.send('rate')) != 0.0:
                    self._player.send('setRate:', self._rate)
                return True
            return self._rate == 1.0
        return bool(_main(apply))

    def release(self):
        def apply():
            if self._video_layer is not None:
                self._video_layer.send('removeFromSuperlayer')
                self._video_layer = None
            if self._audio is not None:
                self._audio.send('stop')
                self._audio.send('setDelegate:', None)
            if self._player is not None:
                self._player.send('pause')
                uikit.cls('NSNotificationCenter').send('defaultCenter').send('removeObserver:', self._delegate)
            if self._delegate is not None:
                objc.peer(self._delegate).target = None
            self._audio = self._player = self._item = self._delegate = None
        _main(apply)


class Route(object):
    def __init__(self, outputs, inputs):
        self._outputs = outputs
        self._inputs = inputs

    def outputs(self):
        return self._outputs

    def inputs(self):
        return self._inputs


def _session():
    _framework('AVFoundation')
    return uikit.cls('AVAudioSession').send('sharedInstance') if uikit.has_class('AVAudioSession') else None


def _audio_toolbox():
    return _framework('AudioToolbox')


def _session_property(identifier, kind=ctypes.c_uint32):
    toolbox = _audio_toolbox()
    if toolbox is None or not hasattr(toolbox, 'AudioSessionGetProperty'):
        return None
    function = toolbox.AudioSessionGetProperty
    function.restype = ctypes.c_int32
    function.argtypes = [ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32), ctypes.c_void_p]
    value = kind()
    size = ctypes.c_uint32(ctypes.sizeof(value))
    if function(identifier, ctypes.byref(size), ctypes.byref(value)) != 0:
        return None
    return value.value


def _fourcc(text):
    return int.from_bytes(text.encode('latin-1'), 'big')


def route():
    def read():
        session = _session()
        if session is not None and session.responds('currentRoute'):
            current = session.send('currentRoute')
            outputs = [objc.to_python(port.send('portType')) for port in _iterate(current.send('outputs'))]
            inputs = [objc.to_python(port.send('portType')) for port in _iterate(current.send('inputs'))]
            mapping = {'Speaker': 'speaker', 'Receiver': 'receiver', 'Headphones': 'headphones', 'BluetoothA2DPOutput': 'bluetooth_a2dp',
                       'BluetoothHFP': 'bluetooth_sco', 'BluetoothLE': 'bluetooth_le', 'HDMIOutput': 'hdmi', 'USBAudio': 'usb', 'LineOut': 'line',
                       'AirPlay': 'airplay', 'CarAudio': 'car', 'MicrophoneBuiltIn': 'microphone', 'HeadsetMicrophone': 'headset_microphone',
                       'MicrophoneWired': 'headset_microphone', 'LineIn': 'line_in'}
            return Route([mapping.get(name, name) for name in outputs], [mapping.get(name, name) for name in inputs])
        name = _session_property(_fourcc('rout'), ctypes.c_void_p)
        text = objc.to_python(objc.ObjCInstance(name)) if name else ''
        outputs = ['speaker'] if 'Speaker' in text else ['headphones'] if 'Head' in text else ['receiver']
        inputs = ['headset_microphone'] if 'HeadsetInOut' in text else ['microphone']
        return Route(outputs, inputs)
    return _main(read)


def _iterate(array):
    if array is None:
        return []
    return [array.send('objectAtIndex:', index) for index in range(array.send('count'))]


def set_speaker(enabled):
    def apply():
        session = _session()
        if session is not None and session.responds('overrideOutputAudioPort:error:'):
            return bool(session.send('overrideOutputAudioPort:error:', _PORT_OVERRIDE_SPEAKER if enabled else _PORT_OVERRIDE_NONE, None))
        toolbox = _audio_toolbox()
        if toolbox is None or not hasattr(toolbox, 'AudioSessionSetProperty'):
            return False
        function = toolbox.AudioSessionSetProperty
        function.restype = ctypes.c_int32
        function.argtypes = [ctypes.c_uint32, ctypes.c_uint32, ctypes.c_void_p]
        value = ctypes.c_uint32(_fourcc('spkr') if enabled else 0)
        return function(_fourcc('ovrd'), ctypes.sizeof(value), ctypes.byref(value)) == 0
    return bool(_main(apply))


def _music_player():
    _framework('MediaPlayer')
    if not uikit.has_class('MPMusicPlayerController'):
        return None
    controller = uikit.cls('MPMusicPlayerController')
    if controller.responds('systemMusicPlayer'):
        return controller.send('systemMusicPlayer')
    return controller.send('iPodMusicPlayer')


def output_volume():
    def read():
        session = _session()
        if session is not None and session.responds('outputVolume'):
            return float(session.send('outputVolume'))
        player = _music_player()
        if player is not None and player.responds('volume'):
            return float(player.send('volume'))
        return None
    return _main(read)


def set_output_volume(value):
    def apply():
        _framework('MediaPlayer')
        if not uikit.has_class('MPMusicPlayerController'):
            return False
        player = uikit.cls('MPMusicPlayerController').send('applicationMusicPlayer')
        if player is None or not player.responds('setVolume:'):
            return False
        player.send('setVolume:', max(0.0, min(1.0, float(value))))
        return True
    return bool(_main(apply))


def other_audio_playing():
    def read():
        session = _session()
        if session is not None and session.responds('isOtherAudioPlaying'):
            return bool(session.send('isOtherAudioPlaying'))
        value = _session_property(_fourcc('othr'))
        return bool(value)
    return bool(_main(read))


def output_sample_rate():
    def read():
        session = _session()
        if session is not None:
            for selector in ('sampleRate', 'currentHardwareSampleRate'):
                if session.responds(selector):
                    value = float(session.send(selector))
                    if value > 0:
                        return int(value)
        return 44100
    return _main(read)


def frames_per_buffer():
    def read():
        session = _session()
        if session is not None and session.responds('IOBufferDuration'):
            duration = float(session.send('IOBufferDuration'))
            if duration > 0:
                return max(1, int(round(duration * output_sample_rate())))
        return 1024
    return _main(read)


def media_key(code):
    def apply():
        player = _music_player()
        if player is None:
            return False
        state = int(player.send('playbackState')) if player.responds('playbackState') else 0
        if code == 85:
            player.send('pause' if state == 1 else 'play')
        elif code in (126, 79):
            player.send('play')
        elif code == 127:
            player.send('pause')
        elif code == 86:
            player.send('stop')
        elif code == 87:
            player.send('skipToNextItem')
        elif code == 88:
            player.send('skipToPreviousItem')
        elif code == 90 and player.responds('beginSeekingForward'):
            player.send('beginSeekingForward')
        elif code == 89 and player.responds('beginSeekingBackward'):
            player.send('beginSeekingBackward')
        else:
            return False
        return True
    return bool(_main(apply))


def configure_session(mode):
    def apply():
        session = _session()
        if session is None or not session.responds('setCategory:error:'):
            return False
        category = 'AVAudioSessionCategoryPlayAndRecord' if mode in (2, 3) else 'AVAudioSessionCategoryAmbient' if mode == -1 else 'AVAudioSessionCategoryPlayback'
        session.send('setCategory:error:', objc.ns_string(category), None)
        if mode in (2, 3) and session.responds('setMode:error:'):
            session.send('setMode:error:', objc.ns_string('AVAudioSessionModeVoiceChat'), None)
        elif session.responds('setMode:error:'):
            session.send('setMode:error:', objc.ns_string('AVAudioSessionModeDefault'), None)
        return True
    return bool(_main(apply))


def video_frame(path, time_us, option, width, height):
    def capture():
        _framework('AVFoundation')
        _framework('CoreMedia')
        url = _url(path)
        if uikit.has_class('AVAssetImageGenerator'):
            asset = uikit.cls('AVURLAsset').send('URLAssetWithURL:options:', url, None)
            if asset is None:
                return None
            generator = uikit.cls('AVAssetImageGenerator').send('assetImageGeneratorWithAsset:', asset)
            generator.send('setAppliesPreferredTrackTransform:', True)
            if option == 3 and generator.responds('setRequestedTimeToleranceBefore:'):
                generator.send('setRequestedTimeToleranceBefore:', (0, 1, 1, 0))
                generator.send('setRequestedTimeToleranceAfter:', (0, 1, 1, 0))
            if width > 0 and height > 0:
                generator.send('setMaximumSize:', objc.CGSize(width, height))
            if time_us < 0:
                seconds = 0.0
            else:
                seconds = time_us / 1000000.0
            image = generator.send('copyCGImageAtTime:actualTime:error:', (int(seconds * 600), 600, 1, 0), None, None)
            pointer = image.pointer if isinstance(image, objc.ObjCInstance) else image
            if not pointer:
                return None
            try:
                ui_image = uikit.cls('UIImage').send('imageWithCGImage:', objc.ObjCInstance(pointer))
                return _encode(ui_image)
            finally:
                function = ctypes.CDLL('/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics').CGImageRelease
                function.argtypes = [ctypes.c_void_p]
                function.restype = None
                function(pointer)
        _framework('MediaPlayer')
        if uikit.has_class('MPMoviePlayerController'):
            controller = uikit.cls('MPMoviePlayerController').send('alloc').send('initWithContentURL:', url)
            if controller is None or not controller.responds('thumbnailImageAtTime:timeOption:'):
                return None
            if controller.responds('setShouldAutoplay:'):
                controller.send('setShouldAutoplay:', False)
            image = controller.send('thumbnailImageAtTime:timeOption:', max(0.0, time_us / 1000000.0), 1 if option == 3 else 0)
            controller.send('stop')
            return _encode(image) if image is not None else None
        return None
    try:
        return _main(capture)
    except Exception:
        sink.report_exception('MediaMetadataRetriever frame')
        return None


def _encode(image):
    library = uikit.uikit_library()
    function = library.UIImagePNGRepresentation
    function.restype = ctypes.c_void_p
    function.argtypes = [ctypes.c_void_p]
    data = function(image.pointer)
    if not data:
        return None
    return bytes(objc.to_python(objc.ObjCInstance(data)))
