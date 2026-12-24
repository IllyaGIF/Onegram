import math
import os
import time

from onegram import objc
from onegram.jvm import JavaObject, java_class


@java_class('android.media.MediaRecorder')
class MediaRecorder(JavaObject):
    @java_class('android.media.MediaRecorder$AudioSource')
    class AudioSource:
        DEFAULT = 0
        MIC = 1
        VOICE_UPLINK = 2
        VOICE_DOWNLINK = 3
        VOICE_CALL = 4
        CAMCORDER = 5
        VOICE_RECOGNITION = 6
        VOICE_COMMUNICATION = 7

    @java_class('android.media.MediaRecorder$OutputFormat')
    class OutputFormat:
        DEFAULT = 0
        THREE_GPP = 1
        MPEG_4 = 2
        AMR_NB = 3
        AMR_WB = 4
        AAC_ADTS = 6
        OGG = 11

    @java_class('android.media.MediaRecorder$AudioEncoder')
    class AudioEncoder:
        DEFAULT = 0
        AMR_NB = 1
        AMR_WB = 2
        AAC = 3
        HE_AAC = 4
        AAC_ELD = 5
        OPUS = 7

    @java_class('android.media.MediaRecorder$VideoSource')
    class VideoSource:
        DEFAULT = 0
        CAMERA = 1
        SURFACE = 2

    @java_class('android.media.MediaRecorder$VideoEncoder')
    class VideoEncoder:
        DEFAULT = 0
        H263 = 1
        H264 = 2
        MPEG_4_SP = 3

    AudioSource = AudioSource
    OutputFormat = OutputFormat
    AudioEncoder = AudioEncoder
    VideoSource = VideoSource
    VideoEncoder = VideoEncoder

    MEDIA_RECORDER_ERROR_UNKNOWN = 1
    MEDIA_RECORDER_INFO_MAX_DURATION_REACHED = 800
    MEDIA_RECORDER_INFO_MAX_FILESIZE_REACHED = 801

    def __init__(self):
        self._state = 'initial'
        self._output = None
        self._audio_source = None
        self._output_format = self.OutputFormat.DEFAULT
        self._audio_encoder = self.AudioEncoder.DEFAULT
        self._sample_rate = 44100
        self._channels = 1
        self._bit_rate = 64000
        self._recorder = None
        self._opus = False
        self._opus_ready = None
        self._mic_callback = None
        self._level = 0.0
        self._video_source = None
        self._video_settings = {}
        self._error_listener = None
        self._info_listener = None

    def _configurable(self):
        if self._state not in ('initial', 'configured'):
            raise RuntimeError('MediaRecorder cannot be configured in state ' + self._state)
        self._state = 'configured'

    def setAudioSource(self, source):
        self._configurable()
        source = int(source)
        if source not in (0, 1, 5, 6, 7):
            raise ValueError('Audio source is unavailable on iOS: %s' % source)
        self._audio_source = source

    def setOutputFormat(self, format):
        self._configurable()
        self._output_format = int(format)

    def setAudioEncoder(self, encoder):
        self._configurable()
        self._audio_encoder = int(encoder)

    def setAudioSamplingRate(self, rate):
        self._configurable()
        if int(rate) <= 0:
            raise ValueError('Invalid audio sampling rate')
        self._sample_rate = int(rate)

    def setAudioChannels(self, channels):
        self._configurable()
        if int(channels) not in (1, 2):
            raise ValueError('Unsupported channel count')
        self._channels = int(channels)

    def setAudioEncodingBitRate(self, rate):
        self._configurable()
        if int(rate) <= 0:
            raise ValueError('Invalid audio bit rate')
        self._bit_rate = int(rate)

    def setOutputFile(self, destination):
        self._configurable()
        if isinstance(destination, int):
            raise ValueError('File descriptor output is unsupported by AVAudioRecorder')
        self._output = os.fspath(destination)

    def setVideoSource(self, source):
        self._configurable()
        self._video_source = int(source)

    def setVideoEncodingBitRate(self, rate):
        self._configurable()
        self._video_settings['bitrate'] = int(rate)

    def setVideoFrameRate(self, rate):
        self._configurable()
        self._video_settings['framerate'] = int(rate)

    def setVideoSize(self, width, height):
        self._configurable()
        self._video_settings['size'] = (int(width), int(height))

    def setVideoEncoder(self, encoder):
        self._configurable()
        self._video_settings['encoder'] = int(encoder)

    def setPreviewDisplay(self, surface):
        self._configurable()
        self._video_settings['surface'] = surface

    def setOrientationHint(self, degrees):
        self._configurable()
        self._video_settings['orientation'] = int(degrees)

    def setMaxDuration(self, milliseconds):
        self._configurable()
        self._max_duration = int(milliseconds)

    def setMaxFileSize(self, size):
        raise NotImplementedError('Native recorder output size limits are unavailable')

    def setOnErrorListener(self, listener):
        self._error_listener = listener

    def setOnInfoListener(self, listener):
        self._info_listener = listener

    def prepare(self):
        if self._state != 'configured' or self._audio_source is None or not self._output:
            raise RuntimeError('Audio source and output must be configured before prepare')
        if self._video_source is not None:
            raise NotImplementedError('Video recording requires AVCaptureSession and AVAssetWriter')
        if not objc.available():
            raise RuntimeError('AVAudioRecorder requires the iOS runtime')
        from onegram.emulation.android_media_backend_ios import _framework
        from onegram.native import uikit
        if _framework('AVFoundation') is None:
            raise RuntimeError('AVFoundation is unavailable')
        if self._output_format == self.OutputFormat.OGG and self._audio_encoder == self.AudioEncoder.OPUS:
            if not uikit.has_class('TGOpusAudioRecorder'):
                raise RuntimeError('The native Telegram Opus recorder is unavailable')
            recorder = uikit.cls('TGOpusAudioRecorder').send('alloc').send('initWithFileEncryption:', False)
            encoding = 'vd' if objc.encoding.POINTER_SIZE == 8 else 'vf'
            self._mic_callback = objc.Block(lambda level: setattr(self, '_level', float(level)), encoding)
            recorder.send('setMicLevel:', self._mic_callback)
            recorder.send('_beginAudioSession:', False)
            self._opus_ready = objc.Block(lambda: None, 'v')
            recorder.send('prepareRecord:completion:', False, self._opus_ready)
            self._recorder = recorder
            self._opus = True
            self._state = 'prepared'
            return
        if self._output_format not in (self.OutputFormat.DEFAULT, self.OutputFormat.MPEG_4):
            raise ValueError('Output container is not supported by AVAudioRecorder')
        if self._audio_encoder not in (self.AudioEncoder.DEFAULT, self.AudioEncoder.AAC):
            raise ValueError('Audio encoder is not supported by AVAudioRecorder')
        url = uikit.cls('NSURL').send('fileURLWithPath:', os.path.abspath(self._output))
        settings = uikit.foundation_dictionary({'AVFormatIDKey': 0x61616320,
                                                'AVSampleRateKey': self._sample_rate,
                                                'AVNumberOfChannelsKey': self._channels,
                                                'AVEncoderBitRateKey': self._bit_rate})
        recorder = uikit.cls('AVAudioRecorder').send('alloc').send('initWithURL:settings:error:', url, settings, None)
        if recorder is None or not recorder.send('prepareToRecord'):
            raise OSError('AVAudioRecorder could not prepare the output file')
        recorder.send('setMeteringEnabled:', True)
        self._recorder = recorder
        self._state = 'prepared'

    def start(self):
        if self._state != 'prepared':
            raise RuntimeError('MediaRecorder.start requires prepare')
        if not self._opus and not self._recorder.send('record'):
            raise OSError('AVAudioRecorder could not start recording')
        if self._opus:
            self._recorder.send('record')
        self._state = 'recording'
        if getattr(self, '_max_duration', 0) > 0:
            self._deadline = time.monotonic() + self._max_duration / 1000.0
            self._monitor()

    def _monitor(self):
        if self._state != 'recording' or not getattr(self, '_deadline', 0):
            return
        if time.monotonic() >= self._deadline:
            try:
                self.stop()
            except OSError:
                listener = self._error_listener
                if listener is not None:
                    callback = getattr(listener, 'onError', listener)
                    callback(self, self.MEDIA_RECORDER_ERROR_UNKNOWN, 0)
                return
            listener = self._info_listener
            if listener is not None:
                callback = getattr(listener, 'onInfo', listener)
                callback(self, self.MEDIA_RECORDER_INFO_MAX_DURATION_REACHED, 0)
        else:
            from onegram.native import native_views
            native_views.post(self._monitor, min(0.25, self._deadline - time.monotonic()))

    def stop(self):
        if self._state != 'recording':
            raise RuntimeError('MediaRecorder.stop requires recording')
        if self._opus:
            result = self._recorder.send('stopRecording:liveData:waveform:', None, None, None)
            if result is None:
                raise OSError('Telegram Opus recorder failed to create a recording')
            result.send('moveToPath:', os.path.abspath(self._output))
        else:
            self._recorder.send('stop')
        self._state = 'stopped'
        self._deadline = 0

    def pause(self):
        if self._state != 'recording':
            raise RuntimeError('MediaRecorder.pause requires recording')
        if self._opus:
            raise NotImplementedError('The Telegram Opus recorder does not support pause')
        self._recorder.send('pause')
        self._state = 'paused'

    def resume(self):
        if self._state != 'paused':
            raise RuntimeError('MediaRecorder.resume requires pause')
        if not self._recorder.send('record'):
            raise OSError('AVAudioRecorder could not resume recording')
        self._state = 'recording'

    def getMaxAmplitude(self):
        if self._recorder is None or self._state not in ('recording', 'paused'):
            return 0
        if self._opus:
            return int(max(0, min(32767, round(32767 * self._level))))
        self._recorder.send('updateMeters')
        peak = max(float(self._recorder.send('peakPowerForChannel:', channel)) for channel in range(self._channels))
        return int(max(0, min(32767, round(32767 * math.pow(10, peak / 20.0)))))

    def reset(self):
        if self._recorder is not None:
            if self._opus and self._state == 'recording':
                self._recorder.send('stopRecording:liveData:waveform:', None, None, None)
            elif not self._opus:
                self._recorder.send('stop')
        self.__init__()

    def release(self):
        if self._recorder is not None:
            if self._opus and self._state == 'recording':
                self._recorder.send('stopRecording:liveData:waveform:', None, None, None)
            elif not self._opus:
                self._recorder.send('stop')
            self._recorder = None
        self._state = 'released'
