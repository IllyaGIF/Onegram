import math
import os
import struct
import tempfile
import threading

from onegram import host, jcollections, jvm, lifecycle, scope, sink
from onegram.emulation import android_media_metadata, java_io
from onegram.emulation.android_os import Parcelable
from onegram.emulation.java_lang_core import AutoCloseable
from onegram.jvm import JavaObject, java_class, java_interface

_TAG = 'MediaPlayer'


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _backend():
    from onegram.native import native_views
    if native_views.available():
        from onegram.emulation import android_media_backend_ios
        return android_media_backend_ios
    from onegram.emulation import android_media_backend_host
    return android_media_backend_host


def _handler():
    from onegram.emulation.android_os import Handler, Looper
    looper = Looper.myLooper()
    return Handler(looper if looper is not None else Looper.getMainLooper())


def _post(handler, function, *arguments):
    context = scope.capture()
    handler.post(lambda: context.run(function, *arguments))


def _bitmap_from_bytes(data):
    if not data:
        return None
    factory = jvm.python_class('android.graphics.BitmapFactory')
    return factory.decodeByteArray(jvm.array_type('byte')(bytes(data)), 0, len(data))


def _cache_directory():
    from onegram import paths
    directory = os.path.join(paths.get('cache'), 'media')
    os.makedirs(directory, exist_ok=True)
    return directory


_DARWIN_F_GETPATH = 50
_DARWIN_MAXPATHLEN = 1024


def _fd_path(descriptor):
    number = descriptor.fileno() if hasattr(descriptor, 'fileno') else int(descriptor)
    try:
        if host.DARWIN:
            import fcntl
            buffer = fcntl.fcntl(number, _DARWIN_F_GETPATH, bytes(_DARWIN_MAXPATHLEN))
            return buffer.split(b'\x00', 1)[0].decode('utf-8')
        return os.readlink('/proc/self/fd/%d' % number)
    except OSError:
        return None


def _materialize(descriptor, offset, length, suffix=''):
    number = descriptor.fileno() if hasattr(descriptor, 'fileno') else int(descriptor)
    path = _fd_path(number)
    size = os.fstat(number).st_size
    if path is not None and os.path.isfile(path) and int(offset) == 0 and (int(length) < 0 or int(length) >= size):
        return path
    handle, target = tempfile.mkstemp(prefix='source_', suffix=suffix, dir=_cache_directory())
    with os.fdopen(handle, 'wb') as output:
        remaining = size - int(offset) if int(length) < 0 or int(length) >= 0x7fffffffffffffff else int(length)
        position = int(offset)
        while remaining > 0:
            chunk = os.pread(number, min(1 << 20, remaining), position)
            if not chunk:
                break
            output.write(chunk)
            position += len(chunk)
            remaining -= len(chunk)
    return target


def _materialize_data_source(source):
    handle, target = tempfile.mkstemp(prefix='source_', dir=_cache_directory())
    buffer = jvm.array_type('byte')(65536)
    with os.fdopen(handle, 'wb') as output:
        position = 0
        while True:
            count = source.readAt(position, buffer, 0, len(buffer))
            if count is None or count < 0:
                break
            output.write(bytes(int(value) & 0xff for value in buffer[:count]))
            position += count
            if count == 0:
                break
    return target


def _download(url, headers):
    from onegram.emulation.java_net_url import URL
    connection = URL(url).openConnection()
    if headers is not None:
        for key in headers.keySet():
            connection.setRequestProperty(key, headers.get(key))
    stream = connection.getInputStream()
    handle, target = tempfile.mkstemp(prefix='remote_', dir=_cache_directory())
    try:
        with os.fdopen(handle, 'wb') as output:
            buffer = jvm.array_type('byte')(65536)
            while True:
                count = stream.read(buffer, 0, len(buffer))
                if count < 0:
                    break
                output.write(bytes(int(value) & 0xff for value in buffer[:count]))
    finally:
        stream.close()
    return target


def _uri_source(context, uri):
    from onegram.emulation import android_content_resolver
    scheme = uri.getScheme()
    if scheme is None or scheme == 'file':
        return uri.getPath()
    if scheme in ('http', 'https', 'rtsp'):
        return uri.toString()
    local = android_content_resolver.local_file(uri)
    if local is not None:
        return local
    descriptor = context.getContentResolver().openAssetFileDescriptor(uri, 'r')
    if descriptor is None:
        raise java_io.IOException('Failed to open ' + uri.toString())
    try:
        return _materialize(descriptor.getFileDescriptor(), descriptor.getStartOffset(), descriptor.getDeclaredLength())
    finally:
        descriptor.close()


@java_class('android.media.AudioAttributes')
class AudioAttributes(Parcelable):
    CONTENT_TYPE_UNKNOWN = 0
    CONTENT_TYPE_SPEECH = 1
    CONTENT_TYPE_MUSIC = 2
    CONTENT_TYPE_MOVIE = 3
    CONTENT_TYPE_SONIFICATION = 4
    USAGE_UNKNOWN = 0
    USAGE_MEDIA = 1
    USAGE_VOICE_COMMUNICATION = 2
    USAGE_VOICE_COMMUNICATION_SIGNALLING = 3
    USAGE_ALARM = 4
    USAGE_NOTIFICATION = 5
    USAGE_NOTIFICATION_RINGTONE = 6
    USAGE_NOTIFICATION_COMMUNICATION_REQUEST = 7
    USAGE_NOTIFICATION_COMMUNICATION_INSTANT = 8
    USAGE_NOTIFICATION_COMMUNICATION_DELAYED = 9
    USAGE_NOTIFICATION_EVENT = 10
    USAGE_ASSISTANCE_ACCESSIBILITY = 11
    USAGE_ASSISTANCE_NAVIGATION_GUIDANCE = 12
    USAGE_ASSISTANCE_SONIFICATION = 13
    USAGE_GAME = 14
    USAGE_ASSISTANT = 16
    FLAG_AUDIBILITY_ENFORCED = 1
    FLAG_HW_AV_SYNC = 16
    FLAG_LOW_LATENCY = 256
    ALLOW_CAPTURE_BY_ALL = 1
    ALLOW_CAPTURE_BY_SYSTEM = 2
    ALLOW_CAPTURE_BY_NONE = 3
    SPATIALIZATION_BEHAVIOR_AUTO = 0
    SPATIALIZATION_BEHAVIOR_NEVER = 1

    def __init__(self, usage=0, content_type=0, flags=0, tags=None, bundle=None, allowed_capture=1, spatialization=0):
        self._usage = int(usage)
        self._content_type = int(content_type)
        self._flags = int(flags)
        self._tags = set(tags or ())
        self._bundle = bundle
        self._allowed_capture = allowed_capture
        self._spatialization = spatialization

    def getUsage(self):
        return self._usage

    def getContentType(self):
        return self._content_type

    def getFlags(self):
        return self._flags & 0x1F51

    def getAllFlags(self):
        return self._flags

    def getSpatializationBehavior(self):
        return self._spatialization

    def isContentSpatialized(self):
        return bool(self._flags & AudioAttributes.FLAG_CONTENT_SPATIALIZED) if hasattr(AudioAttributes, 'FLAG_CONTENT_SPATIALIZED') else False

    def getAllowedCapturePolicy(self):
        if self._flags & 0x400:
            return AudioAttributes.ALLOW_CAPTURE_BY_NONE
        if self._flags & 0x2000:
            return AudioAttributes.ALLOW_CAPTURE_BY_SYSTEM
        return AudioAttributes.ALLOW_CAPTURE_BY_ALL

    def areHapticChannelsMuted(self):
        return not self._flags & 0x800

    def getVolumeControlStream(self):
        return AudioAttributes.toLegacyStreamType(self)

    @staticmethod
    def toLegacyStreamType(attributes):
        if attributes._flags & AudioAttributes.FLAG_AUDIBILITY_ENFORCED:
            return 7
        if attributes._flags & 4:
            return 6
        return {AudioAttributes.USAGE_MEDIA: 3, AudioAttributes.USAGE_GAME: 3, AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE: 3,
                AudioAttributes.USAGE_ASSISTANT: 3, AudioAttributes.USAGE_UNKNOWN: 3, AudioAttributes.USAGE_ASSISTANCE_SONIFICATION: 1,
                AudioAttributes.USAGE_VOICE_COMMUNICATION: 0, AudioAttributes.USAGE_VOICE_COMMUNICATION_SIGNALLING: 8,
                AudioAttributes.USAGE_ALARM: 4, AudioAttributes.USAGE_NOTIFICATION_RINGTONE: 2, AudioAttributes.USAGE_NOTIFICATION: 5,
                AudioAttributes.USAGE_NOTIFICATION_COMMUNICATION_REQUEST: 5, AudioAttributes.USAGE_NOTIFICATION_COMMUNICATION_INSTANT: 5,
                AudioAttributes.USAGE_NOTIFICATION_COMMUNICATION_DELAYED: 5, AudioAttributes.USAGE_NOTIFICATION_EVENT: 5,
                AudioAttributes.USAGE_ASSISTANCE_ACCESSIBILITY: 10}.get(attributes._usage, 3)

    @staticmethod
    def usageToString(usage):
        names = {value: name[6:] for name, value in AudioAttributes.__dict__.items() if name.startswith('USAGE_') and isinstance(value, int)}
        return names.get(int(usage), 'unknown usage ' + str(int(usage)))

    def describeContents(self):
        return 0

    def equals(self, other):
        return isinstance(other, AudioAttributes) and (self._usage, self._content_type, self._flags, self._tags) == \
            (other._usage, other._content_type, other._flags, other._tags)

    def hashCode(self):
        return hash((self._usage, self._content_type, self._flags, frozenset(self._tags))) & 0x7fffffff

    def toString(self):
        return 'AudioAttributes: usage=%s content=%s flags=0x%s tags=%s bundle=%s' % (
            AudioAttributes.usageToString(self._usage), {0: 'CONTENT_TYPE_UNKNOWN', 1: 'CONTENT_TYPE_SPEECH', 2: 'CONTENT_TYPE_MUSIC',
                                                          3: 'CONTENT_TYPE_MOVIE', 4: 'CONTENT_TYPE_SONIFICATION'}.get(self._content_type,
                                                                                                                     'unknown content type'),
            ('%X' % self._flags), ';'.join(sorted(self._tags)), 'null' if self._bundle is None else self._bundle.toString())

    @java_class('android.media.AudioAttributes$Builder')
    class Builder(JavaObject):
        def __init__(self, source=None):
            self._usage = AudioAttributes.USAGE_UNKNOWN
            self._content_type = AudioAttributes.CONTENT_TYPE_UNKNOWN
            self._flags = 0
            self._tags = set()
            self._spatialization = 0
            self._legacy_stream = None
            if source is not None:
                self._usage = source._usage
                self._content_type = source._content_type
                self._flags = source._flags
                self._tags = set(source._tags)

        def build(self):
            usage, content_type = self._usage, self._content_type
            if self._legacy_stream is not None and usage == AudioAttributes.USAGE_UNKNOWN:
                usage, content_type = self._legacy_stream
            return AudioAttributes(usage, content_type, self._flags, self._tags, None, 1, self._spatialization)

        def setUsage(self, usage):
            usage = int(usage)
            valid = {value for name, value in AudioAttributes.__dict__.items() if name.startswith('USAGE_') and isinstance(value, int)}
            self._usage = usage if usage in valid else AudioAttributes.USAGE_UNKNOWN
            return self

        def setContentType(self, content_type):
            content_type = int(content_type)
            self._content_type = content_type if 0 <= content_type <= 4 else AudioAttributes.CONTENT_TYPE_UNKNOWN
            return self

        def setFlags(self, flags):
            self._flags |= int(flags) & 0x1F51
            return self

        def setSpatializationBehavior(self, behavior):
            self._spatialization = int(behavior)
            return self

        def setIsContentSpatialized(self, value):
            return self

        def setAllowedCapturePolicy(self, policy):
            policy = int(policy)
            self._flags &= ~(0x400 | 0x2000)
            if policy == AudioAttributes.ALLOW_CAPTURE_BY_NONE:
                self._flags |= 0x400
            elif policy == AudioAttributes.ALLOW_CAPTURE_BY_SYSTEM:
                self._flags |= 0x2000
            return self

        def setHapticChannelsMuted(self, muted):
            if muted:
                self._flags &= ~0x800
            else:
                self._flags |= 0x800
            return self

        def setLegacyStreamType(self, stream_type):
            stream_type = int(stream_type)
            if stream_type == 10:
                raise _exc('java.lang.IllegalArgumentException', 'STREAM_ACCESSIBILITY is not a legacy stream type that was used for audio playback')
            mapping = {0: (AudioAttributes.USAGE_VOICE_COMMUNICATION, AudioAttributes.CONTENT_TYPE_SPEECH),
                       1: (AudioAttributes.USAGE_ASSISTANCE_SONIFICATION, AudioAttributes.CONTENT_TYPE_SONIFICATION),
                       2: (AudioAttributes.USAGE_NOTIFICATION_RINGTONE, AudioAttributes.CONTENT_TYPE_SONIFICATION),
                       3: (AudioAttributes.USAGE_MEDIA, AudioAttributes.CONTENT_TYPE_MUSIC),
                       4: (AudioAttributes.USAGE_ALARM, AudioAttributes.CONTENT_TYPE_SONIFICATION),
                       5: (AudioAttributes.USAGE_NOTIFICATION, AudioAttributes.CONTENT_TYPE_SONIFICATION),
                       6: (AudioAttributes.USAGE_VOICE_COMMUNICATION, AudioAttributes.CONTENT_TYPE_SPEECH),
                       7: (AudioAttributes.USAGE_ASSISTANCE_SONIFICATION, AudioAttributes.CONTENT_TYPE_SONIFICATION),
                       8: (AudioAttributes.USAGE_VOICE_COMMUNICATION_SIGNALLING, AudioAttributes.CONTENT_TYPE_SONIFICATION),
                       9: (AudioAttributes.USAGE_ASSISTANCE_ACCESSIBILITY, AudioAttributes.CONTENT_TYPE_SPEECH)}
            if stream_type == 7:
                self._flags |= AudioAttributes.FLAG_AUDIBILITY_ENFORCED
            if stream_type == 6:
                self._flags |= 4
            self._legacy_stream = mapping.get(stream_type, (AudioAttributes.USAGE_UNKNOWN, AudioAttributes.CONTENT_TYPE_UNKNOWN))
            self._usage, self._content_type = self._legacy_stream
            return self


@java_class('android.media.AudioFormat')
class AudioFormat(Parcelable):
    ENCODING_INVALID = 0
    ENCODING_DEFAULT = 1
    ENCODING_PCM_16BIT = 2
    ENCODING_PCM_8BIT = 3
    ENCODING_PCM_FLOAT = 4
    ENCODING_AC3 = 5
    ENCODING_E_AC3 = 6
    ENCODING_DTS = 7
    ENCODING_DTS_HD = 8
    ENCODING_MP3 = 9
    ENCODING_AAC_LC = 10
    ENCODING_AAC_HE_V1 = 11
    ENCODING_AAC_HE_V2 = 12
    ENCODING_IEC61937 = 13
    ENCODING_DOLBY_TRUEHD = 14
    ENCODING_AAC_ELD = 15
    ENCODING_AAC_XHE = 16
    ENCODING_AC4 = 17
    ENCODING_E_AC3_JOC = 18
    ENCODING_DOLBY_MAT = 19
    ENCODING_OPUS = 20
    ENCODING_PCM_24BIT_PACKED = 21
    ENCODING_PCM_32BIT = 22
    ENCODING_MPEGH_BL_L3 = 23
    ENCODING_MPEGH_BL_L4 = 24
    ENCODING_MPEGH_LC_L3 = 25
    ENCODING_MPEGH_LC_L4 = 26
    ENCODING_DTS_UHD = 27
    ENCODING_DRA = 28
    ENCODING_DTS_HD_MA = 29
    ENCODING_DTS_UHD_P1 = 27
    ENCODING_DTS_UHD_P2 = 30
    ENCODING_DSD = 31
    CHANNEL_CONFIGURATION_INVALID = 0
    CHANNEL_CONFIGURATION_DEFAULT = 1
    CHANNEL_CONFIGURATION_MONO = 2
    CHANNEL_CONFIGURATION_STEREO = 3
    CHANNEL_INVALID = 0
    CHANNEL_OUT_DEFAULT = 1
    CHANNEL_OUT_FRONT_LEFT = 4
    CHANNEL_OUT_FRONT_RIGHT = 8
    CHANNEL_OUT_FRONT_CENTER = 16
    CHANNEL_OUT_LOW_FREQUENCY = 32
    CHANNEL_OUT_BACK_LEFT = 64
    CHANNEL_OUT_BACK_RIGHT = 128
    CHANNEL_OUT_FRONT_LEFT_OF_CENTER = 256
    CHANNEL_OUT_FRONT_RIGHT_OF_CENTER = 512
    CHANNEL_OUT_BACK_CENTER = 1024
    CHANNEL_OUT_SIDE_LEFT = 2048
    CHANNEL_OUT_SIDE_RIGHT = 4096
    CHANNEL_OUT_TOP_CENTER = 8192
    CHANNEL_OUT_TOP_FRONT_LEFT = 16384
    CHANNEL_OUT_TOP_FRONT_CENTER = 32768
    CHANNEL_OUT_TOP_FRONT_RIGHT = 65536
    CHANNEL_OUT_TOP_BACK_LEFT = 131072
    CHANNEL_OUT_TOP_BACK_CENTER = 262144
    CHANNEL_OUT_TOP_BACK_RIGHT = 524288
    CHANNEL_OUT_TOP_SIDE_LEFT = 1048576
    CHANNEL_OUT_TOP_SIDE_RIGHT = 2097152
    CHANNEL_OUT_BOTTOM_FRONT_LEFT = 4194304
    CHANNEL_OUT_BOTTOM_FRONT_CENTER = 8388608
    CHANNEL_OUT_BOTTOM_FRONT_RIGHT = 16777216
    CHANNEL_OUT_LOW_FREQUENCY_2 = 33554432
    CHANNEL_OUT_FRONT_WIDE_LEFT = 67108864
    CHANNEL_OUT_FRONT_WIDE_RIGHT = 134217728
    CHANNEL_OUT_MONO = 4
    CHANNEL_OUT_STEREO = 12
    CHANNEL_OUT_QUAD = 204
    CHANNEL_OUT_SURROUND = 1052
    CHANNEL_OUT_5POINT1 = 252
    CHANNEL_OUT_6POINT1 = 1276
    CHANNEL_OUT_7POINT1 = 1020
    CHANNEL_OUT_7POINT1_SURROUND = 6396
    CHANNEL_OUT_5POINT1POINT2 = 3145980
    CHANNEL_OUT_5POINT1POINT4 = 737532
    CHANNEL_OUT_7POINT1POINT2 = 3152124
    CHANNEL_OUT_7POINT1POINT4 = 743676
    CHANNEL_OUT_9POINT1POINT4 = 202070268
    CHANNEL_OUT_9POINT1POINT6 = 205215996
    SAMPLE_RATE_UNSPECIFIED = 0
    CHANNEL_IN_DEFAULT = 1
    CHANNEL_IN_LEFT = 4
    CHANNEL_IN_RIGHT = 8
    CHANNEL_IN_FRONT = 16
    CHANNEL_IN_BACK = 32
    CHANNEL_IN_LEFT_PROCESSED = 64
    CHANNEL_IN_RIGHT_PROCESSED = 128
    CHANNEL_IN_FRONT_PROCESSED = 256
    CHANNEL_IN_BACK_PROCESSED = 512
    CHANNEL_IN_PRESSURE = 1024
    CHANNEL_IN_X_AXIS = 2048
    CHANNEL_IN_Y_AXIS = 4096
    CHANNEL_IN_Z_AXIS = 8192
    CHANNEL_IN_VOICE_UPLINK = 16384
    CHANNEL_IN_VOICE_DNLINK = 32768
    CHANNEL_IN_MONO = 16
    CHANNEL_IN_STEREO = 12

    def __init__(self, encoding=1, sample_rate=0, channel_mask=0, channel_index_mask=0, property_mask=0):
        self._encoding = int(encoding)
        self._sample_rate = int(sample_rate)
        self._channel_mask = int(channel_mask)
        self._channel_index_mask = int(channel_index_mask)
        self._property_mask = int(property_mask)

    @staticmethod
    def getBytesPerSample(encoding):
        encoding = int(encoding)
        if encoding in (3,):
            return 1
        if encoding in (2, 1, 13):
            return 2
        if encoding == 21:
            return 3
        if encoding in (4, 22):
            return 4
        raise _exc('java.lang.IllegalArgumentException', 'Bad audio format ' + str(encoding))

    @staticmethod
    def isEncodingLinearPcm(encoding):
        encoding = int(encoding)
        if encoding in (2, 3, 4, 1, 21, 22):
            return True
        if encoding in (5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32):
            return False
        raise _exc('java.lang.IllegalArgumentException', 'Bad audio format ' + str(encoding))

    @staticmethod
    def channelCountFromOutChannelMask(mask):
        return bin(int(mask) & 0xffffffff).count('1')

    @staticmethod
    def channelCountFromInChannelMask(mask):
        return bin(int(mask) & 0xffffffff).count('1')

    def getEncoding(self):
        return self._encoding

    def getSampleRate(self):
        return self._sample_rate

    def getChannelMask(self):
        return self._channel_mask

    def getChannelIndexMask(self):
        return self._channel_index_mask

    def getChannelCount(self):
        count = bin(self._channel_index_mask).count('1')
        positional = bin(self._channel_mask & 0xffffffff).count('1')
        if count == 0:
            return positional
        if positional != count and positional != 0:
            return 0
        return count

    def getFrameSizeInBytes(self):
        if AudioFormat.isEncodingLinearPcm(self._encoding):
            return max(1, AudioFormat.getBytesPerSample(self._encoding) * self.getChannelCount())
        return 1

    def getPropertySetMask(self):
        return self._property_mask

    def describeContents(self):
        return 0

    def equals(self, other):
        return isinstance(other, AudioFormat) and (self._encoding, self._sample_rate, self._channel_mask, self._channel_index_mask) == \
            (other._encoding, other._sample_rate, other._channel_mask, other._channel_index_mask)

    def hashCode(self):
        return hash((self._encoding, self._sample_rate, self._channel_mask, self._channel_index_mask)) & 0x7fffffff

    def toString(self):
        return 'AudioFormat: props=%d enc=%d chan=0x%s chan_index=0x%s rate=%d' % (
            self._property_mask, self._encoding, '%x' % (self._channel_mask & 0xffffffff), '%x' % self._channel_index_mask, self._sample_rate)

    @java_class('android.media.AudioFormat$Builder')
    class Builder(JavaObject):
        def __init__(self, source=None):
            self._encoding = AudioFormat.ENCODING_INVALID
            self._sample_rate = 0
            self._channel_mask = AudioFormat.CHANNEL_INVALID
            self._channel_index_mask = 0
            self._property_mask = 0
            if source is not None:
                self._encoding = source._encoding
                self._sample_rate = source._sample_rate
                self._channel_mask = source._channel_mask
                self._channel_index_mask = source._channel_index_mask
                self._property_mask = source._property_mask

        def build(self):
            return AudioFormat(self._encoding, self._sample_rate, self._channel_mask, self._channel_index_mask, self._property_mask)

        def setEncoding(self, encoding):
            encoding = int(encoding)
            if encoding == AudioFormat.ENCODING_DEFAULT:
                encoding = AudioFormat.ENCODING_PCM_16BIT
            valid = {value for name, value in AudioFormat.__dict__.items() if name.startswith('ENCODING_') and isinstance(value, int)}
            if encoding not in valid or encoding == AudioFormat.ENCODING_INVALID:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid encoding ' + str(encoding))
            self._encoding = encoding
            self._property_mask |= 1
            return self

        def setChannelMask(self, mask):
            mask = int(mask)
            if mask == AudioFormat.CHANNEL_INVALID:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid zero channel mask')
            if self._channel_index_mask != 0 and bin(mask & 0xffffffff).count('1') != bin(self._channel_index_mask).count('1'):
                raise _exc('java.lang.IllegalArgumentException', 'Mismatched channel count for mask ' + ('%x' % (mask & 0xffffffff)).upper())
            self._channel_mask = mask
            self._property_mask |= 4
            return self

        def setChannelIndexMask(self, mask):
            mask = int(mask)
            if mask == 0:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid zero channel index mask')
            self._channel_index_mask = mask
            self._property_mask |= 8
            return self

        def setSampleRate(self, rate):
            rate = int(rate)
            if (rate < 4000 or rate > 192000) and rate != 0:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid sample rate ' + str(rate))
            self._sample_rate = rate
            self._property_mask |= 2
            return self


@java_class('android.media.AudioDeviceInfo')
class AudioDeviceInfo(JavaObject):
    TYPE_UNKNOWN = 0
    TYPE_BUILTIN_EARPIECE = 1
    TYPE_BUILTIN_SPEAKER = 2
    TYPE_WIRED_HEADSET = 3
    TYPE_WIRED_HEADPHONES = 4
    TYPE_LINE_ANALOG = 5
    TYPE_LINE_DIGITAL = 6
    TYPE_BLUETOOTH_SCO = 7
    TYPE_BLUETOOTH_A2DP = 8
    TYPE_HDMI = 9
    TYPE_HDMI_ARC = 10
    TYPE_USB_DEVICE = 11
    TYPE_USB_ACCESSORY = 12
    TYPE_DOCK = 13
    TYPE_FM = 14
    TYPE_BUILTIN_MIC = 15
    TYPE_FM_TUNER = 16
    TYPE_TV_TUNER = 17
    TYPE_TELEPHONY = 18
    TYPE_AUX_LINE = 19
    TYPE_IP = 20
    TYPE_BUS = 21
    TYPE_USB_HEADSET = 22
    TYPE_HEARING_AID = 23
    TYPE_BUILTIN_SPEAKER_SAFE = 24
    TYPE_REMOTE_SUBMIX = 25
    TYPE_BLE_HEADSET = 26
    TYPE_BLE_SPEAKER = 27
    TYPE_HDMI_EARC = 29
    TYPE_BLE_BROADCAST = 30
    TYPE_DOCK_ANALOG = 31

    def __init__(self, identifier, device_type, sink_device, name, address=''):
        self._id = identifier
        self._type = device_type
        self._sink = sink_device
        self._name = name
        self._address = address

    def getId(self):
        return self._id

    def getType(self):
        return self._type

    def isSink(self):
        return self._sink

    def isSource(self):
        return not self._sink

    def getProductName(self):
        return self._name

    def getAddress(self):
        return self._address

    def getSampleRates(self):
        return jvm.array_type('int')([_backend().output_sample_rate()])

    def getChannelCounts(self):
        return jvm.array_type('int')([1, 2] if self._sink else [1])

    def getChannelMasks(self):
        return jvm.array_type('int')([AudioFormat.CHANNEL_OUT_MONO, AudioFormat.CHANNEL_OUT_STEREO] if self._sink else [AudioFormat.CHANNEL_IN_MONO])

    def getChannelIndexMasks(self):
        return jvm.array_type('int')([1, 3] if self._sink else [1])

    def getEncodings(self):
        return jvm.array_type('int')([AudioFormat.ENCODING_PCM_16BIT, AudioFormat.ENCODING_PCM_FLOAT])

    def getEncapsulationModes(self):
        return jvm.array_type('int')([])

    def getEncapsulationMetadataTypes(self):
        return jvm.array_type('int')([])

    def getAudioProfiles(self):
        from onegram.jcollections import ArrayList
        return ArrayList()

    def getAudioDescriptors(self):
        from onegram.jcollections import ArrayList
        return ArrayList()

    def equals(self, other):
        return isinstance(other, AudioDeviceInfo) and other._id == self._id

    def hashCode(self):
        return self._id


_ROUTE_TYPES = {'speaker': (2, 'Speaker'), 'receiver': (1, 'Receiver'), 'headphones': (4, 'Headphones'), 'bluetooth_a2dp': (8, 'Bluetooth'),
                'bluetooth_sco': (7, 'Bluetooth'), 'bluetooth_le': (26, 'Bluetooth LE'), 'hdmi': (9, 'HDMI'), 'usb': (11, 'USB Audio'),
                'line': (5, 'Line Out'), 'airplay': (24, 'AirPlay'), 'car': (21, 'Car'), 'microphone': (15, 'Built-In Microphone'),
                'headset_microphone': (3, 'Headset Microphone'), 'line_in': (19, 'Line In')}


@java_interface('android.media.AudioManager$OnAudioFocusChangeListener')
class OnAudioFocusChangeListener(JavaObject):
    def onAudioFocusChange(self, focus_change):
        raise jvm.python_class('java.lang.AbstractMethodError')('onAudioFocusChange')


@java_class('android.media.AudioFocusRequest')
class AudioFocusRequest(JavaObject):
    def __init__(self, listener, handler, attributes, gain, flags):
        self._listener = listener
        self._handler = handler
        self._attributes = attributes
        self._gain = gain
        self._flags = flags

    def getAudioAttributes(self):
        return self._attributes

    def getFocusGain(self):
        return self._gain

    def willPauseWhenDucked(self):
        return bool(self._flags & 2)

    def acceptsDelayedFocusGain(self):
        return bool(self._flags & 1)

    def getOnAudioFocusChangeListener(self):
        return self._listener

    def getOnAudioFocusChangeListenerHandler(self):
        return self._handler

    def locksFocus(self):
        return bool(self._flags & 4)

    @java_class('android.media.AudioFocusRequest$Builder')
    class Builder(JavaObject):
        def __init__(self, source):
            if isinstance(source, AudioFocusRequest):
                self._gain = source._gain
                self._listener = source._listener
                self._handler = source._handler
                self._attributes = source._attributes
                self._flags = source._flags
            else:
                self.setFocusGain(source)
                self._listener = None
                self._handler = None
                self._attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build()
                self._flags = 0

        def setFocusGain(self, gain):
            gain = int(gain)
            if gain not in (1, 2, 3, 4):
                raise _exc('java.lang.IllegalArgumentException', 'Illegal audio focus gain type ' + str(gain))
            self._gain = gain
            return self

        def setOnAudioFocusChangeListener(self, listener, *handler):
            if listener is None:
                raise _exc('java.lang.NullPointerException', 'Illegal null focus listener')
            if handler and handler[0] is None:
                raise _exc('java.lang.NullPointerException', 'Illegal null Handler')
            self._listener = listener
            self._handler = handler[0] if handler else None
            return self

        def setAudioAttributes(self, attributes):
            if attributes is None:
                raise _exc('java.lang.NullPointerException', 'Illegal null AudioAttributes')
            self._attributes = attributes
            return self

        def setWillPauseWhenDucked(self, value):
            self._flags = self._flags | 2 if value else self._flags & ~2
            return self

        def setAcceptsDelayedFocusGain(self, value):
            self._flags = self._flags | 1 if value else self._flags & ~1
            return self

        def setLocksFocus(self, value):
            self._flags = self._flags | 4 if value else self._flags & ~4
            return self

        def setForceDucking(self, value):
            return self

        def build(self):
            if self._flags & 1 and self._listener is None:
                raise _exc('java.lang.IllegalStateException', "Can't use delayed focus gain without a registered focus change listener")
            return AudioFocusRequest(self._listener, self._handler, self._attributes, self._gain, self._flags)


class _FocusEntry(object):
    __slots__ = ('key', 'request', 'owner')

    def __init__(self, key, request, owner):
        self.key = key
        self.request = request
        self.owner = owner


_focus_lock = threading.RLock()
_focus_stack = []
_audio_state = {'mode': 0, 'ringer': 2, 'microphone_mute': False, 'volumes': {}, 'muted': set(), 'speaker': False, 'sco': False}
_STREAM_MAX = (5, 7, 7, 15, 7, 7, 15, 7, 15, 15, 15, 15)
_STREAM_MIN = (1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0)
_STREAM_DEFAULT = (4, 5, 5, 5, 6, 5, 7, 5, 5, 5, 5, 5)


def _dispatch_focus(request, change):
    listener = request.getOnAudioFocusChangeListener()
    if listener is None:
        return
    handler = request.getOnAudioFocusChangeListenerHandler()
    if handler is None:
        handler = _handler()
    _post(handler, listener.onAudioFocusChange, change)


@lifecycle.on_release
def _release_focus(record):
    with _focus_lock:
        _focus_stack[:] = [entry for entry in _focus_stack if not lifecycle.owned_by(entry.owner, record)]


@java_class('android.media.AudioManager')
class AudioManager(JavaObject):
    ACTION_AUDIO_BECOMING_NOISY = 'android.media.AUDIO_BECOMING_NOISY'
    RINGER_MODE_CHANGED_ACTION = 'android.media.RINGER_MODE_CHANGED'
    EXTRA_RINGER_MODE = 'android.media.EXTRA_RINGER_MODE'
    VIBRATE_SETTING_CHANGED_ACTION = 'android.media.VIBRATE_SETTING_CHANGED'
    EXTRA_VIBRATE_SETTING = 'android.media.EXTRA_VIBRATE_SETTING'
    EXTRA_VIBRATE_TYPE = 'android.media.EXTRA_VIBRATE_TYPE'
    ACTION_HEADSET_PLUG = 'android.intent.action.HEADSET_PLUG'
    ACTION_HDMI_AUDIO_PLUG = 'android.media.action.HDMI_AUDIO_PLUG'
    EXTRA_AUDIO_PLUG_STATE = 'android.media.extra.AUDIO_PLUG_STATE'
    EXTRA_MAX_CHANNEL_COUNT = 'android.media.extra.MAX_CHANNEL_COUNT'
    EXTRA_ENCODINGS = 'android.media.extra.ENCODINGS'
    STREAM_VOICE_CALL = 0
    STREAM_SYSTEM = 1
    STREAM_RING = 2
    STREAM_MUSIC = 3
    STREAM_ALARM = 4
    STREAM_NOTIFICATION = 5
    STREAM_DTMF = 8
    STREAM_ACCESSIBILITY = 10
    NUM_STREAMS = 5
    ADJUST_RAISE = 1
    ADJUST_LOWER = -1
    ADJUST_SAME = 0
    ADJUST_MUTE = -100
    ADJUST_UNMUTE = 100
    ADJUST_TOGGLE_MUTE = 101
    FLAG_SHOW_UI = 1
    FLAG_ALLOW_RINGER_MODES = 2
    FLAG_PLAY_SOUND = 4
    FLAG_REMOVE_SOUND_AND_VIBRATE = 8
    FLAG_VIBRATE = 16
    ENCODED_SURROUND_OUTPUT_UNKNOWN = -1
    ENCODED_SURROUND_OUTPUT_AUTO = 0
    ENCODED_SURROUND_OUTPUT_NEVER = 1
    ENCODED_SURROUND_OUTPUT_ALWAYS = 2
    ENCODED_SURROUND_OUTPUT_MANUAL = 3
    RINGER_MODE_SILENT = 0
    RINGER_MODE_VIBRATE = 1
    RINGER_MODE_NORMAL = 2
    VIBRATE_TYPE_RINGER = 0
    VIBRATE_TYPE_NOTIFICATION = 1
    VIBRATE_SETTING_OFF = 0
    VIBRATE_SETTING_ON = 1
    VIBRATE_SETTING_ONLY_SILENT = 2
    USE_DEFAULT_STREAM_TYPE = -2147483648
    DIRECT_PLAYBACK_NOT_SUPPORTED = 0
    DIRECT_PLAYBACK_OFFLOAD_SUPPORTED = 1
    DIRECT_PLAYBACK_OFFLOAD_GAPLESS_SUPPORTED = 3
    DIRECT_PLAYBACK_BITSTREAM_SUPPORTED = 4
    PLAYBACK_OFFLOAD_NOT_SUPPORTED = 0
    PLAYBACK_OFFLOAD_SUPPORTED = 1
    PLAYBACK_OFFLOAD_GAPLESS_SUPPORTED = 2
    ACTION_SCO_AUDIO_STATE_CHANGED = 'android.media.SCO_AUDIO_STATE_CHANGED'
    ACTION_SCO_AUDIO_STATE_UPDATED = 'android.media.ACTION_SCO_AUDIO_STATE_UPDATED'
    EXTRA_SCO_AUDIO_STATE = 'android.media.extra.SCO_AUDIO_STATE'
    EXTRA_SCO_AUDIO_PREVIOUS_STATE = 'android.media.extra.SCO_AUDIO_PREVIOUS_STATE'
    SCO_AUDIO_STATE_DISCONNECTED = 0
    SCO_AUDIO_STATE_CONNECTED = 1
    SCO_AUDIO_STATE_CONNECTING = 2
    SCO_AUDIO_STATE_ERROR = -1
    ACTION_MICROPHONE_MUTE_CHANGED = 'android.media.action.MICROPHONE_MUTE_CHANGED'
    ACTION_SPEAKERPHONE_STATE_CHANGED = 'android.media.action.SPEAKERPHONE_STATE_CHANGED'
    MODE_INVALID = -2
    MODE_CURRENT = -1
    MODE_NORMAL = 0
    MODE_RINGTONE = 1
    MODE_IN_CALL = 2
    MODE_IN_COMMUNICATION = 3
    MODE_CALL_SCREENING = 4
    MODE_CALL_REDIRECT = 5
    MODE_COMMUNICATION_REDIRECT = 6
    ROUTE_EARPIECE = 1
    ROUTE_SPEAKER = 2
    ROUTE_BLUETOOTH = 4
    ROUTE_BLUETOOTH_SCO = 4
    ROUTE_HEADSET = 8
    ROUTE_BLUETOOTH_A2DP = 16
    ROUTE_ALL = -1
    AUDIO_SESSION_ID_GENERATE = 0
    FX_KEY_CLICK = 0
    FX_FOCUS_NAVIGATION_UP = 1
    FX_FOCUS_NAVIGATION_DOWN = 2
    FX_FOCUS_NAVIGATION_LEFT = 3
    FX_FOCUS_NAVIGATION_RIGHT = 4
    FX_KEYPRESS_STANDARD = 5
    FX_KEYPRESS_SPACEBAR = 6
    FX_KEYPRESS_DELETE = 7
    FX_KEYPRESS_RETURN = 8
    FX_KEYPRESS_INVALID = 9
    FX_BACK = 10
    AUDIOFOCUS_NONE = 0
    AUDIOFOCUS_GAIN = 1
    AUDIOFOCUS_GAIN_TRANSIENT = 2
    AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK = 3
    AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE = 4
    AUDIOFOCUS_LOSS = -1
    AUDIOFOCUS_LOSS_TRANSIENT = -2
    AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK = -3
    AUDIOFOCUS_REQUEST_FAILED = 0
    AUDIOFOCUS_REQUEST_GRANTED = 1
    AUDIOFOCUS_REQUEST_DELAYED = 2
    PROPERTY_OUTPUT_SAMPLE_RATE = 'android.media.property.OUTPUT_SAMPLE_RATE'
    PROPERTY_OUTPUT_FRAMES_PER_BUFFER = 'android.media.property.OUTPUT_FRAMES_PER_BUFFER'
    PROPERTY_SUPPORT_MIC_NEAR_ULTRASOUND = 'android.media.property.SUPPORT_MIC_NEAR_ULTRASOUND'
    PROPERTY_SUPPORT_SPEAKER_NEAR_ULTRASOUND = 'android.media.property.SUPPORT_SPEAKER_NEAR_ULTRASOUND'
    PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED = 'android.media.property.SUPPORT_AUDIO_SOURCE_UNPROCESSED'
    ERROR = -1
    ERROR_DEAD_OBJECT = -6
    GET_DEVICES_INPUTS = 1
    GET_DEVICES_OUTPUTS = 2
    GET_DEVICES_ALL = 3
    OnAudioFocusChangeListener = OnAudioFocusChangeListener

    def __init__(self, context=None):
        self._context = context
        self._device_callbacks = []

    @staticmethod
    def _check_stream(stream_type):
        stream_type = int(stream_type)
        if stream_type < 0 or stream_type >= len(_STREAM_MAX):
            raise _exc('java.lang.IllegalArgumentException', 'Bad stream type ' + str(stream_type))
        return stream_type

    def getStreamMaxVolume(self, stream_type):
        return _STREAM_MAX[AudioManager._check_stream(stream_type)]

    def getStreamMinVolume(self, stream_type):
        return _STREAM_MIN[AudioManager._check_stream(stream_type)]

    def getStreamVolume(self, stream_type):
        stream_type = AudioManager._check_stream(stream_type)
        if stream_type in _audio_state['muted']:
            return 0
        if stream_type == AudioManager.STREAM_MUSIC:
            level = _backend().output_volume()
            if level is not None:
                return int(round(level * _STREAM_MAX[stream_type]))
        return _audio_state['volumes'].get(stream_type, _STREAM_DEFAULT[stream_type])

    def getStreamVolumeDb(self, stream_type, index, device_type):
        stream_type = AudioManager._check_stream(stream_type)
        maximum = _STREAM_MAX[stream_type]
        if index < 0 or index > maximum:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid stream volume index ' + str(index))
        if index == 0:
            return float('-inf')
        return 20.0 * math.log10(float(index) / maximum)

    def setStreamVolume(self, stream_type, index, flags):
        stream_type = AudioManager._check_stream(stream_type)
        index = max(_STREAM_MIN[stream_type], min(_STREAM_MAX[stream_type], int(index)))
        _audio_state['volumes'][stream_type] = index
        _audio_state['muted'].discard(stream_type)
        if stream_type == AudioManager.STREAM_MUSIC:
            _backend().set_output_volume(index / float(_STREAM_MAX[stream_type]))
        self._volume_changed(stream_type, flags)

    def _volume_changed(self, stream_type, flags):
        from onegram.emulation.android_content import Intent, send_broadcast
        intent = Intent('android.media.VOLUME_CHANGED_ACTION')
        intent.putExtra('android.media.EXTRA_VOLUME_STREAM_TYPE', stream_type)
        intent.putExtra('android.media.EXTRA_VOLUME_STREAM_VALUE', self.getStreamVolume(stream_type))
        send_broadcast(self._context, intent)

    def adjustStreamVolume(self, stream_type, direction, flags):
        stream_type = AudioManager._check_stream(stream_type)
        direction = int(direction)
        if direction == AudioManager.ADJUST_MUTE:
            _audio_state['muted'].add(stream_type)
        elif direction == AudioManager.ADJUST_UNMUTE:
            _audio_state['muted'].discard(stream_type)
        elif direction == AudioManager.ADJUST_TOGGLE_MUTE:
            _audio_state['muted'].symmetric_difference_update({stream_type})
        elif direction in (AudioManager.ADJUST_RAISE, AudioManager.ADJUST_LOWER):
            current = self.getStreamVolume(stream_type)
            self.setStreamVolume(stream_type, current + (1 if direction == AudioManager.ADJUST_RAISE else -1), flags)
            return
        elif direction != AudioManager.ADJUST_SAME:
            raise _exc('java.lang.IllegalArgumentException', 'Bad direction ' + str(direction))
        self._volume_changed(stream_type, flags)

    def adjustVolume(self, direction, flags):
        self.adjustStreamVolume(AudioManager.STREAM_MUSIC, direction, flags)

    def adjustSuggestedStreamVolume(self, direction, suggested_stream_type, flags):
        stream = int(suggested_stream_type)
        self.adjustStreamVolume(AudioManager.STREAM_MUSIC if stream == AudioManager.USE_DEFAULT_STREAM_TYPE else stream, direction, flags)

    def setStreamMute(self, stream_type, state):
        self.adjustStreamVolume(stream_type, AudioManager.ADJUST_MUTE if state else AudioManager.ADJUST_UNMUTE, 0)

    def setStreamSolo(self, stream_type, state):
        pass

    def isStreamMute(self, stream_type):
        return AudioManager._check_stream(stream_type) in _audio_state['muted']

    def isVolumeFixed(self):
        return False

    def getRingerMode(self):
        return _audio_state['ringer']

    def setRingerMode(self, ringer_mode):
        ringer_mode = int(ringer_mode)
        if ringer_mode not in (0, 1, 2):
            raise _exc('java.lang.IllegalArgumentException', 'Bad ringer mode ' + str(ringer_mode))
        _audio_state['ringer'] = ringer_mode
        from onegram.emulation.android_content import Intent, send_broadcast
        intent = Intent(AudioManager.RINGER_MODE_CHANGED_ACTION)
        intent.putExtra(AudioManager.EXTRA_RINGER_MODE, ringer_mode)
        send_broadcast(self._context, intent)

    @staticmethod
    def isValidRingerMode(ringer_mode):
        return int(ringer_mode) in (0, 1, 2)

    def getMode(self):
        return _audio_state['mode']

    def setMode(self, mode):
        mode = int(mode)
        if mode < -1 or mode > 6:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid mode ' + str(mode))
        if mode == -1:
            return
        _audio_state['mode'] = mode
        _backend().configure_session(mode)

    def isSpeakerphoneOn(self):
        return 'speaker' in _backend().route().outputs()

    def setSpeakerphoneOn(self, on):
        _audio_state['speaker'] = bool(on)
        _backend().set_speaker(bool(on))

    def isMicrophoneMute(self):
        return _audio_state['microphone_mute']

    def setMicrophoneMute(self, on):
        _audio_state['microphone_mute'] = bool(on)

    def isWiredHeadsetOn(self):
        return any(name in ('headphones', 'headset_microphone') for name in _backend().route().outputs() + _backend().route().inputs())

    def isBluetoothA2dpOn(self):
        return any(name.startswith('bluetooth_a2dp') for name in _backend().route().outputs())

    def isBluetoothScoOn(self):
        return any(name == 'bluetooth_sco' for name in _backend().route().outputs())

    def isBluetoothScoAvailableOffCall(self):
        return True

    def startBluetoothSco(self):
        _audio_state['sco'] = True

    def stopBluetoothSco(self):
        _audio_state['sco'] = False

    def setBluetoothScoOn(self, on):
        _audio_state['sco'] = bool(on)

    def isMusicActive(self):
        return _backend().other_audio_playing() or any(player._state == MediaPlayer._STARTED for player in list(_active_players))

    def playSoundEffect(self, effect_type, *volume):
        from onegram.native import native_views
        effect_type = int(effect_type)
        if effect_type < 0 or effect_type >= 16:
            return
        native_views.play_sound_effect(effect_type)

    def loadSoundEffects(self):
        pass

    def unloadSoundEffects(self):
        pass

    def requestAudioFocus(self, *arguments):
        if len(arguments) == 1:
            request = arguments[0]
            if request is None:
                raise _exc('java.lang.NullPointerException', 'Illegal null AudioFocusRequest')
        else:
            listener, stream_type, gain = arguments[0], int(arguments[1]), int(arguments[2])
            if gain not in (1, 2, 3, 4):
                raise _exc('java.lang.IllegalArgumentException', 'Invalid duration hint')
            builder = AudioFocusRequest.Builder(gain).setAudioAttributes(AudioAttributes.Builder().setLegacyStreamType(stream_type).build())
            if listener is not None:
                builder.setOnAudioFocusChangeListener(listener)
            request = builder.build()
        key = request.getOnAudioFocusChangeListener() if request.getOnAudioFocusChangeListener() is not None else request
        with _focus_lock:
            previous = [entry for entry in _focus_stack if entry.key is not key]
            top = previous[-1] if previous else None
            _focus_stack[:] = previous + [_FocusEntry(key, request, scope.capture())]
        if top is not None:
            loss = {1: AudioManager.AUDIOFOCUS_LOSS, 2: AudioManager.AUDIOFOCUS_LOSS_TRANSIENT, 4: AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
                    3: AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK}[request.getFocusGain()]
            _dispatch_focus(top.request, loss)
            if loss == AudioManager.AUDIOFOCUS_LOSS:
                with _focus_lock:
                    _focus_stack[:] = [entry for entry in _focus_stack if entry is not top]
        return AudioManager.AUDIOFOCUS_REQUEST_GRANTED

    def abandonAudioFocus(self, listener, *attributes):
        return self._abandon(listener)

    def abandonAudioFocusRequest(self, request):
        if request is None:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal null AudioFocusRequest')
        key = request.getOnAudioFocusChangeListener() if request.getOnAudioFocusChangeListener() is not None else request
        return self._abandon(key)

    def _abandon(self, key):
        with _focus_lock:
            was_top = bool(_focus_stack) and _focus_stack[-1].key is key
            _focus_stack[:] = [entry for entry in _focus_stack if entry.key is not key]
            top = _focus_stack[-1] if _focus_stack else None
        if was_top and top is not None:
            _dispatch_focus(top.request, AudioManager.AUDIOFOCUS_GAIN)
        return AudioManager.AUDIOFOCUS_REQUEST_GRANTED

    def dispatchMediaKeyEvent(self, key_event):
        if key_event is None:
            raise _exc('java.lang.IllegalArgumentException', 'keyEvent must not be null')
        if key_event.getAction() != 0:
            return
        code = key_event.getKeyCode()
        for player in list(_active_players):
            if player._handle_media_key(code):
                return
        _backend().media_key(code)

    def getProperty(self, key):
        if key == AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE:
            return str(_backend().output_sample_rate())
        if key == AudioManager.PROPERTY_OUTPUT_FRAMES_PER_BUFFER:
            return str(_backend().frames_per_buffer())
        if key == AudioManager.PROPERTY_SUPPORT_SPEAKER_NEAR_ULTRASOUND or key == AudioManager.PROPERTY_SUPPORT_MIC_NEAR_ULTRASOUND:
            return 'false'
        if key == AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED:
            return 'true'
        return None

    def getDevices(self, flags):
        flags = int(flags)
        if flags & ~AudioManager.GET_DEVICES_ALL:
            raise _exc('java.lang.IllegalArgumentException', 'Unknown device flags ' + str(flags))
        route = _backend().route()
        devices = []
        if flags & AudioManager.GET_DEVICES_OUTPUTS:
            names = list(route.outputs())
            for name in ('speaker', 'receiver'):
                if name not in names:
                    names.append(name)
            for index, name in enumerate(names):
                kind, label = _ROUTE_TYPES.get(name, (0, name))
                devices.append(AudioDeviceInfo(index + 1, kind, True, label))
        if flags & AudioManager.GET_DEVICES_INPUTS:
            names = list(route.inputs()) or ['microphone']
            for index, name in enumerate(names):
                kind, label = _ROUTE_TYPES.get(name, (0, name))
                devices.append(AudioDeviceInfo(100 + index, kind, False, label))
        return jvm.array_type(AudioDeviceInfo)(devices)

    def registerAudioDeviceCallback(self, callback, handler):
        self._device_callbacks.append((callback, handler))

    def unregisterAudioDeviceCallback(self, callback):
        self._device_callbacks = [entry for entry in self._device_callbacks if entry[0] is not callback]

    def getCommunicationDevice(self):
        devices = self.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        return devices[0] if len(devices) else None

    def getAvailableCommunicationDevices(self):
        from onegram.jcollections import ArrayList
        return ArrayList(list(self.getDevices(AudioManager.GET_DEVICES_OUTPUTS)))

    def setCommunicationDevice(self, device):
        self.setSpeakerphoneOn(device.getType() == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER)
        return True

    def clearCommunicationDevice(self):
        self.setSpeakerphoneOn(False)

    def generateAudioSessionId(self):
        with _focus_lock:
            _audio_state['session'] = _audio_state.get('session', 0) + 8
            return _audio_state['session'] + 1

    def getActivePlaybackConfigurations(self):
        from onegram.jcollections import ArrayList
        return ArrayList()

    def getActiveRecordingConfigurations(self):
        from onegram.jcollections import ArrayList
        return ArrayList()

    def registerAudioPlaybackCallback(self, callback, handler):
        pass

    def unregisterAudioPlaybackCallback(self, callback):
        pass

    def isStreamMuted(self, stream_type):
        return self.isStreamMute(stream_type)

    def shouldVibrate(self, vibrate_type):
        return _audio_state['ringer'] == AudioManager.RINGER_MODE_VIBRATE

    def getVibrateSetting(self, vibrate_type):
        return AudioManager.VIBRATE_SETTING_ONLY_SILENT

    def setVibrateSetting(self, vibrate_type, vibrate_setting):
        pass

    def isCallScreeningModeSupported(self):
        return False

    def isOffloadedPlaybackSupported(self, audio_format, attributes):
        return False

    def getPlaybackOffloadSupport(self, audio_format, attributes):
        return AudioManager.PLAYBACK_OFFLOAD_NOT_SUPPORTED

    def getDirectPlaybackSupport(self, audio_format, attributes):
        return AudioManager.DIRECT_PLAYBACK_NOT_SUPPORTED

    def isHapticPlaybackSupported(self):
        return False

    def getMicrophones(self):
        from onegram.jcollections import ArrayList
        return ArrayList()

    def setParameters(self, key_value_pairs):
        _audio_state.setdefault('parameters', {}).update(dict(item.split('=', 1) for item in str(key_value_pairs).split(';') if '=' in item))

    def getParameters(self, keys):
        values = _audio_state.get('parameters', {})
        return ';'.join('%s=%s' % (key, values[key]) for key in str(keys).split(';') if key in values)


_active_players = set()


class _PlayerEvents(object):
    def __init__(self, owner):
        self._owner = owner

    def completed(self):
        self._owner._on_backend_completed()

    def failed(self):
        self._owner._on_backend_error(MediaPlayer.MEDIA_ERROR_UNKNOWN, MediaPlayer.MEDIA_ERROR_IO)

    def seeked(self):
        self._owner._on_backend_seeked()


def _call_listener(listener, name, *arguments):
    if listener is None:
        return None
    function = getattr(listener, name, None)
    if function is None and callable(listener):
        function = listener
    return function(*arguments)


@java_class('android.media.MediaPlayer')
class MediaPlayer(JavaObject):
    VIDEO_SCALING_MODE_SCALE_TO_FIT = 1
    VIDEO_SCALING_MODE_SCALE_TO_FIT_WITH_CROPPING = 2
    SEEK_PREVIOUS_SYNC = 0
    SEEK_NEXT_SYNC = 1
    SEEK_CLOSEST_SYNC = 2
    SEEK_CLOSEST = 3
    MEDIA_ERROR_UNKNOWN = 1
    MEDIA_ERROR_SERVER_DIED = 100
    MEDIA_ERROR_NOT_VALID_FOR_PROGRESSIVE_PLAYBACK = 200
    MEDIA_ERROR_IO = -1004
    MEDIA_ERROR_MALFORMED = -1007
    MEDIA_ERROR_UNSUPPORTED = -1010
    MEDIA_ERROR_TIMED_OUT = -110
    MEDIA_INFO_UNKNOWN = 1
    MEDIA_INFO_STARTED_AS_NEXT = 2
    MEDIA_INFO_VIDEO_RENDERING_START = 3
    MEDIA_INFO_VIDEO_TRACK_LAGGING = 700
    MEDIA_INFO_BUFFERING_START = 701
    MEDIA_INFO_BUFFERING_END = 702
    MEDIA_INFO_BAD_INTERLEAVING = 800
    MEDIA_INFO_NOT_SEEKABLE = 801
    MEDIA_INFO_METADATA_UPDATE = 802
    MEDIA_INFO_AUDIO_NOT_PLAYING = 804
    MEDIA_INFO_VIDEO_NOT_PLAYING = 805
    MEDIA_INFO_UNSUPPORTED_SUBTITLE = 901
    MEDIA_INFO_SUBTITLE_TIMED_OUT = 902
    PREPARE_DRM_STATUS_SUCCESS = 0
    PREPARE_DRM_STATUS_PROVISIONING_NETWORK_ERROR = 1
    PREPARE_DRM_STATUS_PROVISIONING_SERVER_ERROR = 2
    PREPARE_DRM_STATUS_PREPARATION_ERROR = 3
    _IDLE = 0
    _INITIALIZED = 1
    _PREPARING = 2
    _PREPARED = 3
    _STARTED = 4
    _PAUSED = 5
    _STOPPED = 6
    _COMPLETED = 7
    _ERROR = 8
    _END = 9

    def __init__(self, *context):
        self._lock = threading.RLock()
        self._handler = _handler()
        self._state = MediaPlayer._IDLE
        self._source = None
        self._player = None
        self._looping = False
        self._volume = (1.0, 1.0)
        self._attributes = None
        self._stream_type = AudioManager.STREAM_MUSIC
        self._speed = 1.0
        self._pitch = 1.0
        self._session = 0
        self._screen_on = False
        self._listeners = {}
        self._temporary = []

    def _listener(self, name):
        return self._listeners.get(name)

    def _require(self, *states):
        if self._state not in states:
            raise _exc('java.lang.IllegalStateException')

    def _not_released(self):
        if self._state == MediaPlayer._END:
            raise _exc('java.lang.IllegalStateException')

    @staticmethod
    def create(context, source, *arguments):
        try:
            player = MediaPlayer()
            if isinstance(source, int):
                descriptor = context.getResources().openRawResourceFd(source)
                if descriptor is None:
                    return None
                player.setDataSource(descriptor.getFileDescriptor(), descriptor.getStartOffset(), descriptor.getLength())
                descriptor.close()
            else:
                player.setDataSource(context, source)
            if arguments and arguments[0] is not None:
                player.setDisplay(arguments[0])
            if len(arguments) > 1 and arguments[1] is not None:
                player.setAudioAttributes(arguments[1])
            if len(arguments) > 2:
                player.setAudioSessionId(arguments[2])
            player.prepare()
            return player
        except (java_io.IOException, OSError, Exception) as error:
            if type(error).__name__ in ('IllegalArgumentException', 'SecurityException', 'IOException', 'FileNotFoundException') or isinstance(error, OSError):
                sink.write(3, _TAG, 'create failed: ' + jcollections.jstr(error))
                return None
            raise

    def setDataSource(self, *arguments):
        with self._lock:
            self._not_released()
            self._require(MediaPlayer._IDLE)
            source = None
            first = arguments[0]
            from onegram.emulation.android_net import Uri
            from onegram.emulation.android_content_resolver import AssetFileDescriptor
            if isinstance(first, str) or (len(arguments) == 2 and isinstance(first, str)):
                path = str(first)
                if path.startswith('file://'):
                    path = Uri.parse(path).getPath()
                if '://' not in path and not os.path.exists(path):
                    raise java_io.FileNotFoundException(path)
                source = path
            elif isinstance(first, AssetFileDescriptor):
                source = _materialize(first.getFileDescriptor(), first.getStartOffset(), first.getDeclaredLength())
            elif isinstance(first, java_io.FileDescriptor):
                offset = int(arguments[1]) if len(arguments) > 1 else 0
                length = int(arguments[2]) if len(arguments) > 2 else 0x7ffffffffffffff
                source = _materialize(first, offset, length)
            elif hasattr(first, 'readAt') and hasattr(first, 'getSize'):
                source = _materialize_data_source(first)
                self._temporary.append(source)
            else:
                context, uri = first, arguments[1]
                if uri is None:
                    raise _exc('java.lang.NullPointerException', 'uri param can not be null.')
                source = _uri_source(context, uri)
            if source is None:
                raise _exc('java.lang.IllegalArgumentException')
            self._source = source
            self._state = MediaPlayer._INITIALIZED

    def _prepare(self):
        player = _backend().Player(self._source, _PlayerEvents(self))
        player.prepare()
        if hasattr(player, 'set_surface'):
            player.set_surface(getattr(self, '_surface', None))
        player.set_volume(*self._volume)
        player.set_looping(self._looping)
        if self._speed != 1.0:
            player.set_rate(self._speed)
        return player

    def prepare(self):
        with self._lock:
            self._not_released()
            self._require(MediaPlayer._INITIALIZED, MediaPlayer._STOPPED)
            try:
                self._player = self._prepare()
            except (IOError, OSError):
                self._state = MediaPlayer._ERROR
                raise java_io.IOException('Prepare failed.: status=0x1')
            self._state = MediaPlayer._PREPARED
        self._notify_video_size()

    def prepareAsync(self):
        with self._lock:
            self._not_released()
            self._require(MediaPlayer._INITIALIZED, MediaPlayer._STOPPED)
            self._state = MediaPlayer._PREPARING
        context = scope.capture()

        def run():
            try:
                player = self._prepare()
            except (IOError, OSError):
                with self._lock:
                    if self._state == MediaPlayer._PREPARING:
                        self._state = MediaPlayer._ERROR
                self._post_error(MediaPlayer.MEDIA_ERROR_UNKNOWN, MediaPlayer.MEDIA_ERROR_IO)
                return
            with self._lock:
                if self._state != MediaPlayer._PREPARING:
                    player.release()
                    return
                self._player = player
                self._state = MediaPlayer._PREPARED
            self._notify_video_size()
            _post(self._handler, self._fire_prepared)
        threading.Thread(target=context.run, args=(run,), name='MediaPlayer.prepareAsync', daemon=True).start()

    def _fire_prepared(self):
        _call_listener(self._listener('prepared'), 'onPrepared', self)

    def _notify_video_size(self):
        width, height = self._player.video_size() if self._player is not None else (0, 0)
        listener = self._listener('video_size')
        if listener is not None:
            _post(self._handler, _call_listener, listener, 'onVideoSizeChanged', self, width, height)

    def _post_error(self, what, extra):
        def deliver():
            handled = _call_listener(self._listener('error'), 'onError', self, what, extra)
            if not handled:
                with self._lock:
                    if self._state != MediaPlayer._END:
                        self._state = MediaPlayer._ERROR
                _call_listener(self._listener('completion'), 'onCompletion', self)
        _post(self._handler, deliver)

    def _on_backend_completed(self):
        with self._lock:
            if self._state != MediaPlayer._STARTED or self._looping:
                return
            self._state = MediaPlayer._COMPLETED
            _active_players.discard(self)
        self._keep_screen(False)
        _post(self._handler, _call_listener, self._listener('completion'), 'onCompletion', self)

    def _on_backend_error(self, what, extra):
        with self._lock:
            if self._state == MediaPlayer._END:
                return
            self._state = MediaPlayer._ERROR
            _active_players.discard(self)
        self._post_error(what, extra)

    def _on_backend_seeked(self):
        listener = self._listener('seek')
        if listener is not None:
            _post(self._handler, _call_listener, listener, 'onSeekComplete', self)

    def _keep_screen(self, active):
        if self._screen_on:
            from onegram.native import native_views
            native_views.keep_screen_on(active)

    def start(self):
        with self._lock:
            self._not_released()
            self._require(MediaPlayer._PREPARED, MediaPlayer._STARTED, MediaPlayer._PAUSED, MediaPlayer._COMPLETED)
            self._player.play()
            self._state = MediaPlayer._STARTED
            _active_players.add(self)
        self._keep_screen(True)

    def pause(self):
        with self._lock:
            self._not_released()
            self._require(MediaPlayer._STARTED, MediaPlayer._PAUSED, MediaPlayer._COMPLETED)
            if self._state == MediaPlayer._STARTED:
                self._player.pause()
                self._state = MediaPlayer._PAUSED
            _active_players.discard(self)
        self._keep_screen(False)

    def stop(self):
        with self._lock:
            self._not_released()
            self._require(MediaPlayer._PREPARED, MediaPlayer._STARTED, MediaPlayer._PAUSED, MediaPlayer._STOPPED, MediaPlayer._COMPLETED)
            if self._player is not None:
                self._player.stop()
            self._state = MediaPlayer._STOPPED
            _active_players.discard(self)
        self._keep_screen(False)

    def _handle_media_key(self, code):
        resumable = self._state in (MediaPlayer._PAUSED, MediaPlayer._PREPARED, MediaPlayer._COMPLETED)
        if code == 126 or (code == 85 and resumable):
            if resumable:
                self.start()
                return True
            return False
        if code in (127, 85) and self._state == MediaPlayer._STARTED:
            self.pause()
            return True
        return False

    def seekTo(self, milliseconds, *mode):
        if mode and int(mode[0]) not in (0, 1, 2, 3):
            raise _exc('java.lang.IllegalArgumentException', 'Illegal seek mode: ' + str(int(mode[0])))
        with self._lock:
            self._not_released()
            self._require(MediaPlayer._PREPARED, MediaPlayer._STARTED, MediaPlayer._PAUSED, MediaPlayer._COMPLETED)
            milliseconds = max(0, int(milliseconds))
            if self._state == MediaPlayer._COMPLETED:
                self._state = MediaPlayer._PAUSED
            player = self._player
        player.seek(milliseconds)

    def getCurrentPosition(self):
        with self._lock:
            self._not_released()
            if self._state == MediaPlayer._ERROR:
                raise _exc('java.lang.IllegalStateException')
            if self._player is None:
                return 0
            return int(self._player.position_ms())

    def getDuration(self):
        with self._lock:
            self._not_released()
            self._require(MediaPlayer._PREPARED, MediaPlayer._STARTED, MediaPlayer._PAUSED, MediaPlayer._STOPPED, MediaPlayer._COMPLETED)
            return int(self._player.duration_ms())

    def isPlaying(self):
        with self._lock:
            self._not_released()
            if self._state == MediaPlayer._ERROR:
                raise _exc('java.lang.IllegalStateException')
            return self._state == MediaPlayer._STARTED and self._player is not None and self._player.playing()

    def getVideoWidth(self):
        return self._player.video_size()[0] if self._player is not None else 0

    def getVideoHeight(self):
        return self._player.video_size()[1] if self._player is not None else 0

    def setLooping(self, looping):
        with self._lock:
            self._not_released()
            if self._state == MediaPlayer._ERROR:
                raise _exc('java.lang.IllegalStateException')
            self._looping = bool(looping)
            if self._player is not None:
                self._player.set_looping(self._looping)

    def isLooping(self):
        return self._looping

    def setVolume(self, left, *right):
        right = right[0] if right else left
        with self._lock:
            self._not_released()
            self._volume = (max(0.0, min(1.0, float(left))), max(0.0, min(1.0, float(right))))
            if self._player is not None:
                self._player.set_volume(*self._volume)

    def setAuxEffectSendLevel(self, level):
        pass

    def attachAuxEffect(self, effect_id):
        pass

    def setAudioStreamType(self, stream_type):
        self._stream_type = AudioManager._check_stream(stream_type)
        self._attributes = AudioAttributes.Builder().setLegacyStreamType(self._stream_type).build()

    def setAudioAttributes(self, attributes):
        if attributes is None:
            raise _exc('java.lang.IllegalArgumentException', 'Cannot set AudioAttributes to null')
        self._attributes = attributes
        self._stream_type = AudioAttributes.toLegacyStreamType(attributes)

    def setAudioSessionId(self, session):
        with self._lock:
            self._require(MediaPlayer._IDLE)
            self._session = int(session)

    def getAudioSessionId(self):
        if self._session == 0:
            self._session = AudioManager().generateAudioSessionId()
        return self._session

    def setPlaybackParams(self, params):
        if params is None:
            raise _exc('java.lang.IllegalArgumentException', 'params is null')
        with self._lock:
            self._not_released()
            speed = params.getSpeed() if params._has_speed else self._speed
            if speed < 0:
                raise _exc('java.lang.IllegalArgumentException', 'negative speed is not supported')
            self._speed = speed
            if params._has_pitch:
                self._pitch = params.getPitch()
            if self._player is not None:
                if speed == 0:
                    if self._state == MediaPlayer._STARTED:
                        self._player.pause()
                        self._state = MediaPlayer._PAUSED
                elif not self._player.set_rate(speed):
                    raise _exc('java.lang.IllegalArgumentException')
                elif self._state in (MediaPlayer._PREPARED, MediaPlayer._PAUSED, MediaPlayer._COMPLETED):
                    self._player.play()
                    self._state = MediaPlayer._STARTED

    def getPlaybackParams(self):
        params = PlaybackParams()
        params.setSpeed(self._speed)
        params.setPitch(self._pitch)
        return params

    def setWakeMode(self, context, mode):
        self._wake_mode = int(mode)

    def setScreenOnWhilePlaying(self, on):
        self._screen_on = bool(on)

    def setDisplay(self, holder):
        self._display = holder

    def setSurface(self, surface):
        self._surface = surface
        if self._player is not None and hasattr(self._player, 'set_surface'):
            self._player.set_surface(surface)

    def setVideoScalingMode(self, mode):
        mode = int(mode)
        if mode not in (1, 2):
            raise _exc('java.lang.IllegalArgumentException', 'Scaling mode ' + str(mode) + ' is not supported')
        self._scaling_mode = mode

    def setNextMediaPlayer(self, next_player):
        self._next = next_player

    def getTrackInfo(self):
        with self._lock:
            self._require(MediaPlayer._PREPARED, MediaPlayer._STARTED, MediaPlayer._PAUSED, MediaPlayer._STOPPED, MediaPlayer._COMPLETED)
        info = android_media_metadata.parse(self._source) if self._source and '://' not in self._source else None
        tracks = []
        for track in (info.tracks if info is not None else ()):
            kind = MediaPlayer.TrackInfo.MEDIA_TRACK_TYPE_VIDEO if track.mime.startswith('video/') else \
                MediaPlayer.TrackInfo.MEDIA_TRACK_TYPE_AUDIO if track.mime.startswith('audio/') else MediaPlayer.TrackInfo.MEDIA_TRACK_TYPE_UNKNOWN
            tracks.append(MediaPlayer.TrackInfo(kind, track.format.get('language', 'und'), track.format))
        return jvm.array_type(MediaPlayer.TrackInfo)(tracks)

    def selectTrack(self, index):
        pass

    def deselectTrack(self, index):
        pass

    def getSelectedTrack(self, track_type):
        return -1

    def getTimestamp(self):
        return None

    def getMetrics(self):
        from onegram.emulation.android_os import PersistableBundle
        bundle = PersistableBundle()
        bundle.putInt(MediaPlayer.MetricsConstants.DURATION, self._player.duration_ms() if self._player is not None else -1)
        bundle.putInt(MediaPlayer.MetricsConstants.PLAYING, 1 if self._state == MediaPlayer._STARTED else 0)
        return bundle

    def reset(self):
        with self._lock:
            self._not_released()
            if self._player is not None:
                self._player.release()
            self._player = None
            self._source = None
            self._state = MediaPlayer._IDLE
            _active_players.discard(self)
        self._keep_screen(False)

    def release(self):
        with self._lock:
            if self._player is not None:
                self._player.release()
            self._player = None
            self._state = MediaPlayer._END
            self._listeners.clear()
            _active_players.discard(self)
            for path in self._temporary:
                try:
                    os.remove(path)
                except OSError:
                    pass
            self._temporary = []
        self._keep_screen(False)

    def close(self):
        self.release()

    def setOnPreparedListener(self, listener):
        self._listeners['prepared'] = listener

    def setOnCompletionListener(self, listener):
        self._listeners['completion'] = listener

    def setOnErrorListener(self, listener):
        self._listeners['error'] = listener

    def setOnInfoListener(self, listener):
        self._listeners['info'] = listener

    def setOnSeekCompleteListener(self, listener):
        self._listeners['seek'] = listener

    def setOnBufferingUpdateListener(self, listener):
        self._listeners['buffering'] = listener

    def setOnVideoSizeChangedListener(self, listener):
        self._listeners['video_size'] = listener

    def setOnTimedTextListener(self, listener):
        self._listeners['timed_text'] = listener

    def setOnSubtitleDataListener(self, listener, *handler):
        self._listeners['subtitle'] = listener

    def clearOnSubtitleDataListener(self):
        self._listeners.pop('subtitle', None)

    def setOnMediaTimeDiscontinuityListener(self, listener, *handler):
        self._listeners['discontinuity'] = listener

    def clearOnMediaTimeDiscontinuityListener(self):
        self._listeners.pop('discontinuity', None)

    def setOnTimedMetaDataAvailableListener(self, listener):
        self._listeners['timed_metadata'] = listener

    @java_interface('android.media.MediaPlayer$OnPreparedListener')
    class OnPreparedListener(JavaObject):
        def onPrepared(self, player):
            raise jvm.python_class('java.lang.AbstractMethodError')('onPrepared')

    @java_interface('android.media.MediaPlayer$OnCompletionListener')
    class OnCompletionListener(JavaObject):
        def onCompletion(self, player):
            raise jvm.python_class('java.lang.AbstractMethodError')('onCompletion')

    @java_interface('android.media.MediaPlayer$OnErrorListener')
    class OnErrorListener(JavaObject):
        def onError(self, player, what, extra):
            raise jvm.python_class('java.lang.AbstractMethodError')('onError')

    @java_interface('android.media.MediaPlayer$OnInfoListener')
    class OnInfoListener(JavaObject):
        def onInfo(self, player, what, extra):
            raise jvm.python_class('java.lang.AbstractMethodError')('onInfo')

    @java_interface('android.media.MediaPlayer$OnSeekCompleteListener')
    class OnSeekCompleteListener(JavaObject):
        def onSeekComplete(self, player):
            raise jvm.python_class('java.lang.AbstractMethodError')('onSeekComplete')

    @java_interface('android.media.MediaPlayer$OnBufferingUpdateListener')
    class OnBufferingUpdateListener(JavaObject):
        def onBufferingUpdate(self, player, percent):
            raise jvm.python_class('java.lang.AbstractMethodError')('onBufferingUpdate')

    @java_interface('android.media.MediaPlayer$OnVideoSizeChangedListener')
    class OnVideoSizeChangedListener(JavaObject):
        def onVideoSizeChanged(self, player, width, height):
            raise jvm.python_class('java.lang.AbstractMethodError')('onVideoSizeChanged')

    @java_class('android.media.MediaPlayer$TrackInfo')
    class TrackInfo(Parcelable):
        MEDIA_TRACK_TYPE_UNKNOWN = 0
        MEDIA_TRACK_TYPE_VIDEO = 1
        MEDIA_TRACK_TYPE_AUDIO = 2
        MEDIA_TRACK_TYPE_TIMEDTEXT = 3
        MEDIA_TRACK_TYPE_SUBTITLE = 4
        MEDIA_TRACK_TYPE_METADATA = 5

        def __init__(self, kind, language, track_format):
            self._kind = kind
            self._language = language
            self._format = track_format

        def getTrackType(self):
            return self._kind

        def getLanguage(self):
            return self._language

        def isAuto(self):
            return False

        def isDefault(self):
            return False

        def isForced(self):
            return False

        def getFormat(self):
            if self._kind in (MediaPlayer.TrackInfo.MEDIA_TRACK_TYPE_TIMEDTEXT, MediaPlayer.TrackInfo.MEDIA_TRACK_TYPE_SUBTITLE):
                from onegram.emulation.android_media_codec import MediaFormat
                return MediaFormat._from_dict(self._format)
            return None

        def describeContents(self):
            return 0

        def toString(self):
            names = {0: 'UNKNOWN', 1: 'VIDEO', 2: 'AUDIO', 3: 'TIMEDTEXT', 4: 'SUBTITLE', 5: 'METADATA'}
            return 'MediaPlayer$TrackInfo{%s, %s}' % (names.get(self._kind, 'UNKNOWN'), self._language)

    @java_class('android.media.MediaPlayer$MetricsConstants')
    class MetricsConstants(JavaObject):
        MIME_TYPE_VIDEO = 'android.media.mediaplayer.video.mime'
        CODEC_VIDEO = 'android.media.mediaplayer.video.codec'
        WIDTH = 'android.media.mediaplayer.width'
        HEIGHT = 'android.media.mediaplayer.height'
        FRAMES = 'android.media.mediaplayer.frames'
        FRAMES_DROPPED = 'android.media.mediaplayer.dropped'
        MIME_TYPE_AUDIO = 'android.media.mediaplayer.audio.mime'
        CODEC_AUDIO = 'android.media.mediaplayer.audio.codec'
        DURATION = 'android.media.mediaplayer.durationMs'
        PLAYING = 'android.media.mediaplayer.playingMs'
        ERRORS = 'android.media.mediaplayer.err'
        ERROR_CODE = 'android.media.mediaplayer.errcode'


@java_class('android.media.PlaybackParams')
class PlaybackParams(Parcelable):
    AUDIO_FALLBACK_MODE_DEFAULT = 0
    AUDIO_FALLBACK_MODE_MUTE = 1
    AUDIO_FALLBACK_MODE_FAIL = 2

    def __init__(self):
        self._speed = 1.0
        self._pitch = 1.0
        self._fallback = 0
        self._has_speed = False
        self._has_pitch = False
        self._has_fallback = False

    def allowDefaults(self):
        self._has_speed = self._has_pitch = self._has_fallback = True
        return self

    def setSpeed(self, speed):
        self._speed = float(speed)
        self._has_speed = True
        return self

    def getSpeed(self):
        if not self._has_speed:
            raise _exc('java.lang.IllegalStateException', 'speed not set')
        return self._speed

    def setPitch(self, pitch):
        if pitch < 0:
            raise _exc('java.lang.IllegalArgumentException', 'pitch must not be negative')
        self._pitch = float(pitch)
        self._has_pitch = True
        return self

    def getPitch(self):
        if not self._has_pitch:
            raise _exc('java.lang.IllegalStateException', 'pitch not set')
        return self._pitch

    def setAudioFallbackMode(self, mode):
        self._fallback = int(mode)
        self._has_fallback = True
        return self

    def getAudioFallbackMode(self):
        if not self._has_fallback:
            raise _exc('java.lang.IllegalStateException', 'audio fallback mode not set')
        return self._fallback

    def describeContents(self):
        return 0


@java_class('android.media.MediaDataSource')
class MediaDataSource(java_io.Closeable):
    def readAt(self, position, buffer, offset, size):
        raise jvm.python_class('java.lang.AbstractMethodError')('readAt')

    def getSize(self):
        raise jvm.python_class('java.lang.AbstractMethodError')('getSize')


class _SoundStream(object):
    __slots__ = ('stream_id', 'sound', 'player', 'priority', 'loop', 'state', 'volume', 'rate', 'remaining')

    def __init__(self, stream_id, sound, player, priority, loop, volume, rate):
        self.stream_id = stream_id
        self.sound = sound
        self.player = player
        self.priority = priority
        self.loop = loop
        self.state = 'playing'
        self.volume = volume
        self.rate = rate
        self.remaining = loop


class _StreamEvents(object):
    def __init__(self, pool, stream):
        self._pool = pool
        self._stream = stream

    def completed(self):
        self._pool._stream_completed(self._stream)

    def failed(self):
        self._pool._stream_completed(self._stream)

    def seeked(self):
        pass


@java_class('android.media.SoundPool')
class SoundPool(JavaObject):
    def __init__(self, *arguments):
        if len(arguments) == 3:
            max_streams, stream_type = int(arguments[0]), int(arguments[1])
            attributes = AudioAttributes.Builder().setLegacyStreamType(stream_type).build()
        else:
            max_streams, attributes = int(arguments[0]), arguments[1]
        if max_streams < 1:
            raise _exc('java.lang.RuntimeException', 'Native setup failed')
        self._max_streams = max_streams
        self._attributes = attributes
        self._lock = threading.RLock()
        self._sounds = {}
        self._streams = {}
        self._next_sound = 1
        self._next_stream = 1
        self._listener = None
        self._handler = _handler()
        self._released = False

    def setOnLoadCompleteListener(self, listener):
        self._listener = listener

    def load(self, *arguments):
        priority = int(arguments[-1])
        first = arguments[0]
        from onegram.emulation.android_content_resolver import AssetFileDescriptor
        if isinstance(first, str):
            path = first
        elif isinstance(first, AssetFileDescriptor):
            path = _materialize(first.getFileDescriptor(), first.getStartOffset(), first.getLength())
        elif isinstance(first, java_io.FileDescriptor):
            path = _materialize(first, int(arguments[1]), int(arguments[2]))
        else:
            context, identifier = first, int(arguments[1])
            descriptor = context.getResources().openRawResourceFd(identifier)
            if descriptor is None:
                return 0
            path = _materialize(descriptor.getFileDescriptor(), descriptor.getStartOffset(), descriptor.getLength())
            descriptor.close()
        with self._lock:
            sound_id = self._next_sound
            self._next_sound += 1
            self._sounds[sound_id] = {'path': path, 'priority': priority, 'ready': False}
        context = scope.capture()

        def run():
            info = None
            try:
                info = android_media_metadata.parse(path)
            except (OSError, ValueError, struct.error, IndexError):
                info = None
            status = 0 if info is not None and info.tracks else 1
            with self._lock:
                entry = self._sounds.get(sound_id)
                if entry is None:
                    return
                entry['ready'] = status == 0
            if self._listener is not None:
                _post(self._handler, _call_listener, self._listener, 'onLoadComplete', self, sound_id, status)
        threading.Thread(target=context.run, args=(run,), name='SoundPool.load', daemon=True).start()
        return sound_id

    def unload(self, sound_id):
        with self._lock:
            return self._sounds.pop(int(sound_id), None) is not None

    def play(self, sound_id, left_volume, right_volume, priority, loop, rate):
        with self._lock:
            if self._released:
                return 0
            entry = self._sounds.get(int(sound_id))
            if entry is None or not entry['ready']:
                return 0
            active = [stream for stream in self._streams.values() if stream.state != 'stopped']
            if len(active) >= self._max_streams:
                victim = min(active, key=lambda item: (item.priority, item.stream_id))
                if victim.priority > int(priority):
                    return 0
                self._stop_stream(victim)
            stream_id = self._next_stream
            self._next_stream += 1
            stream = _SoundStream(stream_id, int(sound_id), None, int(priority), int(loop), (float(left_volume), float(right_volume)),
                                  max(0.5, min(2.0, float(rate))))
            player = _backend().Player(entry['path'], _StreamEvents(self, stream))
            try:
                player.prepare()
            except (IOError, OSError):
                return 0
            stream.player = player
            player.set_volume(*stream.volume)
            player.set_looping(stream.loop < 0)
            if stream.rate != 1.0:
                player.set_rate(stream.rate)
            player.play()
            self._streams[stream_id] = stream
            return stream_id

    def _stream_completed(self, stream):
        with self._lock:
            if stream.state == 'stopped':
                return
            if stream.remaining > 0:
                stream.remaining -= 1
                stream.player.seek(0)
                stream.player.play()
                return
            self._stop_stream(stream)

    def _stop_stream(self, stream):
        stream.state = 'stopped'
        if stream.player is not None:
            stream.player.release()
        self._streams.pop(stream.stream_id, None)

    def pause(self, stream_id):
        with self._lock:
            stream = self._streams.get(int(stream_id))
            if stream is not None and stream.state == 'playing':
                stream.player.pause()
                stream.state = 'paused'

    def resume(self, stream_id):
        with self._lock:
            stream = self._streams.get(int(stream_id))
            if stream is not None and stream.state == 'paused':
                stream.player.play()
                stream.state = 'playing'

    def autoPause(self):
        with self._lock:
            for stream in list(self._streams.values()):
                if stream.state == 'playing':
                    stream.player.pause()
                    stream.state = 'autopaused'

    def autoResume(self):
        with self._lock:
            for stream in list(self._streams.values()):
                if stream.state == 'autopaused':
                    stream.player.play()
                    stream.state = 'playing'

    def stop(self, stream_id):
        with self._lock:
            stream = self._streams.get(int(stream_id))
            if stream is not None:
                self._stop_stream(stream)

    def setVolume(self, stream_id, left, *right):
        right = right[0] if right else left
        with self._lock:
            stream = self._streams.get(int(stream_id))
            if stream is not None:
                stream.volume = (float(left), float(right))
                stream.player.set_volume(*stream.volume)

    def setPriority(self, stream_id, priority):
        with self._lock:
            stream = self._streams.get(int(stream_id))
            if stream is not None:
                stream.priority = int(priority)

    def setLoop(self, stream_id, loop):
        with self._lock:
            stream = self._streams.get(int(stream_id))
            if stream is not None:
                stream.loop = stream.remaining = int(loop)
                stream.player.set_looping(stream.loop < 0)

    def setRate(self, stream_id, rate):
        with self._lock:
            stream = self._streams.get(int(stream_id))
            if stream is not None:
                stream.rate = max(0.5, min(2.0, float(rate)))
                stream.player.set_rate(stream.rate)

    def release(self):
        with self._lock:
            self._released = True
            for stream in list(self._streams.values()):
                self._stop_stream(stream)
            self._sounds.clear()

    @java_interface('android.media.SoundPool$OnLoadCompleteListener')
    class OnLoadCompleteListener(JavaObject):
        def onLoadComplete(self, sound_pool, sample_id, status):
            raise jvm.python_class('java.lang.AbstractMethodError')('onLoadComplete')

    @java_class('android.media.SoundPool$Builder')
    class Builder(JavaObject):
        def __init__(self):
            self._max_streams = 1
            self._attributes = None

        def setMaxStreams(self, max_streams):
            if int(max_streams) <= 0:
                raise _exc('java.lang.IllegalArgumentException', 'Strictly positive value required for the maximum number of streams')
            self._max_streams = int(max_streams)
            return self

        def setAudioAttributes(self, attributes):
            if attributes is None:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid null AudioAttributes')
            self._attributes = attributes
            return self

        def setAudioSessionId(self, session):
            return self

        def setContext(self, context):
            return self

        def build(self):
            attributes = self._attributes or AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build()
            return SoundPool(self._max_streams, attributes)


_DTMF = {0: (941, 1336), 1: (697, 1209), 2: (697, 1336), 3: (697, 1477), 4: (770, 1209), 5: (770, 1336), 6: (770, 1477), 7: (852, 1209),
         8: (852, 1336), 9: (852, 1477), 10: (941, 1209), 11: (941, 1477), 12: (697, 1633), 13: (770, 1633), 14: (852, 1633), 15: (941, 1633)}
_TONE_INFINITE = -1
_TONES = {
    16: ([(_TONE_INFINITE, (425,))], 0, 0),
    17: ([(500, (425,)), (500, ())], _TONE_INFINITE, 0),
    18: ([(200, (425,)), (200, ())], _TONE_INFINITE, 0),
    19: ([(200, (425,))], 0, 0),
    20: ([(200, (425,)), (200, ())], 2, 0),
    21: ([(200, (950, 1400, 1800)), (200, ())], 2, 0),
    22: ([(200, (425,)), (600, ()), (200, (425,)), (3000, ())], _TONE_INFINITE, 0),
    23: ([(1000, (425,)), (4000, ())], _TONE_INFINITE, 0),
    24: ([(100, (400, 1200))], 0, 0),
    25: ([(100, (1200,)), (100, ())], 1, 0),
    26: ([(400, (300, 400))], 0, 0),
    27: ([(200, (400, 1200))], 0, 0),
    28: ([(40, (400, 1200)), (200, ()), (40, (400, 1200))], 0, 0),
    29: ([(250, (440,)), (250, (620,))], _TONE_INFINITE, 0),
    30: ([(250, (440,)), (250, (620,))], 7, 0),
    31: ([(250, (480, 620)), (250, ())], 7, 0),
    32: ([(375, (400, 1200)), (125, ())], 2, 0),
    33: ([(375, (400, 1200)), (125, ())], 0, 0),
    34: ([(200, (440,)), (100, ())], 0, 0),
    35: ([(4000, (440, 480))], 0, 0),
}
for _code, (_low, _high) in _DTMF.items():
    _TONES[_code] = ([(_TONE_INFINITE, (_low, _high))], 0, 0)
del _code, _low, _high


def _synthesize(tone_type, volume, duration_ms):
    segments, repeats, _repeat_segment = _TONES[tone_type]
    rate = 8000
    infinite = any(length == _TONE_INFINITE for length, _frequencies in segments) or repeats == _TONE_INFINITE
    if duration_ms is not None and duration_ms > 0:
        total = int(duration_ms)
    elif infinite:
        cycle = sum(length for length, _frequencies in segments if length > 0) or 1000
        total = max(cycle, 2000 if cycle < 2000 else cycle)
    else:
        total = sum(length for length, _frequencies in segments) * (repeats + 1)
    samples = []
    amplitude = 32767 * (10 ** ((volume - 100) / 20.0 * 0.5)) if volume > 0 else 0.0
    elapsed = 0
    while elapsed < total:
        for length, frequencies in segments:
            span = total - elapsed if length == _TONE_INFINITE else min(length, total - elapsed)
            count = span * rate // 1000
            for index in range(count):
                t = (len(samples)) / float(rate)
                value = sum(math.sin(2 * math.pi * frequency * t) for frequency in frequencies) / max(1, len(frequencies))
                samples.append(int(value * amplitude))
            elapsed += span
            if elapsed >= total:
                break
    data = struct.pack('<%dh' % len(samples), *samples)
    header = b'RIFF' + struct.pack('<I', 36 + len(data)) + b'WAVEfmt ' + struct.pack('<IHHIIHH', 16, 1, 1, rate, rate * 2, 2, 16) + b'data' + struct.pack('<I', len(data))
    handle, path = tempfile.mkstemp(prefix='tone_%d_' % tone_type, suffix='.wav', dir=_cache_directory())
    with os.fdopen(handle, 'wb') as output:
        output.write(header + data)
    return path, infinite and (duration_ms is None or duration_ms <= 0)


class _ToneEvents(object):
    def __init__(self, owner):
        self._owner = owner

    def completed(self):
        self._owner._tone_finished()

    def failed(self):
        self._owner._tone_finished()

    def seeked(self):
        pass


@java_class('android.media.ToneGenerator')
class ToneGenerator(JavaObject):
    TONE_DTMF_0 = 0
    TONE_DTMF_1 = 1
    TONE_DTMF_2 = 2
    TONE_DTMF_3 = 3
    TONE_DTMF_4 = 4
    TONE_DTMF_5 = 5
    TONE_DTMF_6 = 6
    TONE_DTMF_7 = 7
    TONE_DTMF_8 = 8
    TONE_DTMF_9 = 9
    TONE_DTMF_S = 10
    TONE_DTMF_P = 11
    TONE_DTMF_A = 12
    TONE_DTMF_B = 13
    TONE_DTMF_C = 14
    TONE_DTMF_D = 15
    TONE_SUP_DIAL = 16
    TONE_SUP_BUSY = 17
    TONE_SUP_CONGESTION = 18
    TONE_SUP_RADIO_ACK = 19
    TONE_SUP_RADIO_NOTAVAIL = 20
    TONE_SUP_ERROR = 21
    TONE_SUP_CALL_WAITING = 22
    TONE_SUP_RINGTONE = 23
    TONE_PROP_BEEP = 24
    TONE_PROP_ACK = 25
    TONE_PROP_NACK = 26
    TONE_PROP_PROMPT = 27
    TONE_PROP_BEEP2 = 28
    TONE_SUP_INTERCEPT = 29
    TONE_SUP_INTERCEPT_ABBREV = 30
    TONE_SUP_CONGESTION_ABBREV = 31
    TONE_SUP_CONFIRM = 32
    TONE_SUP_PIP = 33
    TONE_CDMA_DIAL_TONE_LITE = 34
    TONE_CDMA_NETWORK_USA_RINGBACK = 35
    TONE_CDMA_INTERCEPT = 36
    TONE_CDMA_ABBR_INTERCEPT = 37
    TONE_CDMA_REORDER = 38
    TONE_CDMA_ABBR_REORDER = 39
    TONE_CDMA_NETWORK_BUSY = 40
    TONE_CDMA_CONFIRM = 41
    TONE_CDMA_ANSWER = 42
    TONE_CDMA_NETWORK_CALLWAITING = 43
    TONE_CDMA_PIP = 44
    TONE_CDMA_CALL_SIGNAL_ISDN_NORMAL = 45
    TONE_CDMA_CALL_SIGNAL_ISDN_INTERGROUP = 46
    TONE_CDMA_CALL_SIGNAL_ISDN_SP_PRI = 47
    TONE_CDMA_CALL_SIGNAL_ISDN_PAT3 = 48
    TONE_CDMA_CALL_SIGNAL_ISDN_PING_RING = 49
    TONE_CDMA_CALL_SIGNAL_ISDN_PAT5 = 50
    TONE_CDMA_CALL_SIGNAL_ISDN_PAT6 = 51
    TONE_CDMA_CALL_SIGNAL_ISDN_PAT7 = 52
    TONE_CDMA_HIGH_L = 53
    TONE_CDMA_MED_L = 54
    TONE_CDMA_LOW_L = 55
    TONE_CDMA_HIGH_SS = 56
    TONE_CDMA_MED_SS = 57
    TONE_CDMA_LOW_SS = 58
    TONE_CDMA_HIGH_SSL = 59
    TONE_CDMA_MED_SSL = 60
    TONE_CDMA_LOW_SSL = 61
    TONE_CDMA_HIGH_SS_2 = 62
    TONE_CDMA_MED_SS_2 = 63
    TONE_CDMA_LOW_SS_2 = 64
    TONE_CDMA_HIGH_SLS = 65
    TONE_CDMA_MED_SLS = 66
    TONE_CDMA_LOW_SLS = 67
    TONE_CDMA_HIGH_S_X4 = 68
    TONE_CDMA_MED_S_X4 = 69
    TONE_CDMA_LOW_S_X4 = 70
    TONE_CDMA_HIGH_PBX_L = 71
    TONE_CDMA_MED_PBX_L = 72
    TONE_CDMA_LOW_PBX_L = 73
    TONE_CDMA_HIGH_PBX_SS = 74
    TONE_CDMA_MED_PBX_SS = 75
    TONE_CDMA_LOW_PBX_SS = 76
    TONE_CDMA_HIGH_PBX_SSL = 77
    TONE_CDMA_MED_PBX_SSL = 78
    TONE_CDMA_LOW_PBX_SSL = 79
    TONE_CDMA_HIGH_PBX_SLS = 80
    TONE_CDMA_MED_PBX_SLS = 81
    TONE_CDMA_LOW_PBX_SLS = 82
    TONE_CDMA_HIGH_PBX_S_X4 = 83
    TONE_CDMA_MED_PBX_S_X4 = 84
    TONE_CDMA_LOW_PBX_S_X4 = 85
    TONE_CDMA_ALERT_NETWORK_LITE = 86
    TONE_CDMA_ALERT_AUTOREDIAL_LITE = 87
    TONE_CDMA_ONE_MIN_BEEP = 88
    TONE_CDMA_KEYPAD_VOLUME_KEY_LITE = 89
    TONE_CDMA_PRESSHOLDKEY_LITE = 90
    TONE_CDMA_ALERT_INCALL_LITE = 91
    TONE_CDMA_EMERGENCY_RINGBACK = 92
    TONE_CDMA_ALERT_CALL_GUARD = 93
    TONE_CDMA_SOFT_ERROR_LITE = 94
    TONE_CDMA_CALLDROP_LITE = 95
    TONE_CDMA_NETWORK_BUSY_ONE_SHOT = 96
    TONE_CDMA_ABBR_ALERT = 97
    TONE_CDMA_SIGNAL_OFF = 98
    MAX_VOLUME = 100
    MIN_VOLUME = 0

    def __init__(self, stream_type, volume):
        self._stream_type = AudioManager._check_stream(stream_type)
        self._volume = max(0, min(100, int(volume)))
        self._player = None
        self._path = None
        self._lock = threading.RLock()
        self._timer = None
        self._session = 0

    def startTone(self, tone_type, duration_ms=-1):
        tone_type = int(tone_type)
        if tone_type not in _TONES:
            return False
        with self._lock:
            self._stop_locked()
            path, looping = _synthesize(tone_type, self._volume, int(duration_ms) if int(duration_ms) > 0 else None)
            player = _backend().Player(path, _ToneEvents(self))
            try:
                player.prepare()
            except (IOError, OSError):
                os.remove(path)
                return False
            player.set_looping(looping)
            player.play()
            self._player = player
            self._path = path
        return True

    def _tone_finished(self):
        with self._lock:
            self._stop_locked()

    def _stop_locked(self):
        if self._player is not None:
            self._player.release()
            self._player = None
        if self._path is not None:
            try:
                os.remove(self._path)
            except OSError:
                pass
            self._path = None

    def stopTone(self):
        with self._lock:
            self._stop_locked()

    def release(self):
        self.stopTone()

    def getAudioSessionId(self):
        if self._session == 0:
            self._session = AudioManager().generateAudioSessionId()
        return self._session


def _settings_name(uri):
    if uri is None or uri.getAuthority() != 'settings':
        return None
    segments = uri.getPathSegments()
    return segments.get(1) if segments.size() == 2 and segments.get(0) == 'system' else None


def _resolve_ringtone_uri(context, uri):
    name = _settings_name(uri)
    if name is None:
        return uri
    from onegram.emulation.android_net import Uri
    from onegram.emulation.android_provider import Settings
    actual = Settings.System.getString(context.getContentResolver(), name)
    return Uri.parse(actual) if actual else None


@java_class('android.media.Ringtone')
class Ringtone(JavaObject):
    def __init__(self, context, allow_remote=True):
        self._context = context
        self._uri = None
        self._attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE) \
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        self._player = None
        self._looping = False
        self._volume = 1.0
        self._title = None
        self._haptic = False

    def setUri(self, uri, *attributes):
        self.stop()
        self._uri = uri

    def getUri(self):
        return self._uri

    def setStreamType(self, stream_type):
        self.setAudioAttributes(AudioAttributes.Builder().setLegacyStreamType(stream_type).build())

    def getStreamType(self):
        return AudioAttributes.toLegacyStreamType(self._attributes)

    def setAudioAttributes(self, attributes):
        if attributes is None:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid null AudioAttributes for Ringtone')
        self._attributes = attributes

    def getAudioAttributes(self):
        return self._attributes

    def setLooping(self, looping):
        self._looping = bool(looping)
        if self._player is not None:
            self._player.setLooping(self._looping)

    def isLooping(self):
        return self._looping

    def setVolume(self, volume):
        self._volume = max(0.0, min(1.0, float(volume)))
        if self._player is not None:
            self._player.setVolume(self._volume, self._volume)

    def getVolume(self):
        return self._volume

    def setHapticGeneratorEnabled(self, enabled):
        self._haptic = bool(enabled)
        return False

    def isHapticGeneratorEnabled(self):
        return self._haptic

    def getTitle(self, context):
        if self._title is not None:
            return self._title
        return Ringtone._title_for(context, self._uri, True)

    @staticmethod
    def _title_for(context, uri, follow_settings):
        if uri is None:
            return 'Unknown ringtone'
        if uri.getAuthority() == 'settings':
            if follow_settings:
                actual = _resolve_ringtone_uri(context, uri)
                title = Ringtone._title_for(context, actual, False)
                return 'Default (%s)' % title
            return 'Unknown ringtone'
        if uri.getAuthority() == 'media':
            cursor = context.getContentResolver().query(uri, jvm.array_type('java.lang.String')(['title']), None, None, None)
            if cursor is not None:
                try:
                    if cursor.moveToFirst():
                        return cursor.getString(0)
                finally:
                    cursor.close()
        last = uri.getLastPathSegment()
        return last if last else 'Unknown ringtone'

    def play(self):
        self.stop()
        actual = _resolve_ringtone_uri(self._context, self._uri)
        if actual is None:
            sink.write(5, 'Ringtone', 'Neither local nor remote playback available')
            return
        player = MediaPlayer()
        try:
            player.setDataSource(self._context, actual)
            player.setAudioAttributes(self._attributes)
            player.setLooping(self._looping)
            player.setVolume(self._volume, self._volume)
            player.prepare()
        except Exception as error:
            player.release()
            sink.write(5, 'Ringtone', 'Remote playback failed: ' + jcollections.jstr(error))
            return
        self._player = player
        player.start()

    def stop(self):
        if self._player is not None:
            self._player.release()
            self._player = None

    def isPlaying(self):
        return self._player is not None and self._player._state == MediaPlayer._STARTED


@java_class('android.media.RingtoneManager')
class RingtoneManager(JavaObject):
    TYPE_RINGTONE = 1
    TYPE_NOTIFICATION = 2
    TYPE_ALARM = 4
    TYPE_ALL = 7
    ACTION_RINGTONE_PICKER = 'android.intent.action.RINGTONE_PICKER'
    EXTRA_RINGTONE_SHOW_DEFAULT = 'android.intent.extra.ringtone.SHOW_DEFAULT'
    EXTRA_RINGTONE_SHOW_SILENT = 'android.intent.extra.ringtone.SHOW_SILENT'
    EXTRA_RINGTONE_INCLUDE_DRM = 'android.intent.extra.ringtone.INCLUDE_DRM'
    EXTRA_RINGTONE_EXISTING_URI = 'android.intent.extra.ringtone.EXISTING_URI'
    EXTRA_RINGTONE_DEFAULT_URI = 'android.intent.extra.ringtone.DEFAULT_URI'
    EXTRA_RINGTONE_TYPE = 'android.intent.extra.ringtone.TYPE'
    EXTRA_RINGTONE_TITLE = 'android.intent.extra.ringtone.TITLE'
    EXTRA_RINGTONE_PICKED_URI = 'android.intent.extra.ringtone.PICKED_URI'
    ID_COLUMN_INDEX = 0
    TITLE_COLUMN_INDEX = 1
    URI_COLUMN_INDEX = 2

    def __init__(self, context, include_parent_ringtones=False):
        self._context = context
        self._type = RingtoneManager.TYPE_RINGTONE
        self._cursor = None
        self._stop_previous = True
        self._previous = None
        self._include_drm = False

    def setType(self, kind):
        if self._cursor is not None:
            raise _exc('java.lang.IllegalStateException', 'Setting filter columns should be done before querying for ringtones.')
        self._type = int(kind)

    def inferStreamType(self):
        if self._type & RingtoneManager.TYPE_ALARM:
            return AudioManager.STREAM_ALARM
        if self._type & RingtoneManager.TYPE_NOTIFICATION:
            return AudioManager.STREAM_NOTIFICATION
        return AudioManager.STREAM_RING

    def setStopPreviousRingtone(self, stop):
        self._stop_previous = bool(stop)

    def getStopPreviousRingtone(self):
        return self._stop_previous

    def stopPreviousRingtone(self):
        if self._previous is not None:
            self._previous.stop()

    def getIncludeDrm(self):
        return False

    def setIncludeDrm(self, include):
        if include:
            sink.write(5, 'RingtoneManager', 'setIncludeDrm no longer supported')

    def getCursor(self):
        if self._cursor is not None and not self._cursor.isClosed() and self._cursor.requery():
            return self._cursor
        from onegram.emulation.android_database import MatrixCursor
        from onegram.emulation.android_provider_media import MediaStore
        clauses = []
        if self._type & RingtoneManager.TYPE_RINGTONE:
            clauses.append('is_ringtone = 1')
        if self._type & RingtoneManager.TYPE_NOTIFICATION:
            clauses.append('is_notification = 1')
        if self._type & RingtoneManager.TYPE_ALARM:
            clauses.append('is_alarm = 1')
        selection = '(' + ' OR '.join(clauses) + ')' if clauses else None
        source = self._context.getContentResolver().query(MediaStore.Audio.Media.INTERNAL_CONTENT_URI,
                                                          jvm.array_type('java.lang.String')(['_id', 'title', 'title_key']), selection, None, 'title_key')
        cursor = MatrixCursor(jvm.array_type('java.lang.String')(['_id', 'title', 'uri', 'title_key']))
        if source is not None:
            try:
                while source.moveToNext():
                    cursor.addRow([source.getLong(0), source.getString(1), MediaStore.Audio.Media.INTERNAL_CONTENT_URI.toString(), source.getString(2)])
            finally:
                source.close()
        self._cursor = cursor
        return cursor

    def _ringtone_at(self, position):
        if self._stop_previous:
            self.stopPreviousRingtone()
        self._previous = _ringtone_for(self._context, self.getRingtoneUri(position), self.inferStreamType())
        return self._previous

    def getRingtoneUri(self, position):
        cursor = self._cursor if self._cursor is not None else self.getCursor()
        if cursor is None or not cursor.moveToPosition(int(position)):
            return None
        from onegram.emulation.android_content_resolver import ContentUris
        from onegram.emulation.android_net import Uri
        return ContentUris.withAppendedId(Uri.parse(cursor.getString(RingtoneManager.URI_COLUMN_INDEX)), cursor.getLong(RingtoneManager.ID_COLUMN_INDEX))

    def getRingtonePosition(self, ringtone_uri):
        if ringtone_uri is None:
            return -1
        cursor = self.getCursor()
        cursor.moveToPosition(-1)
        while cursor.moveToNext():
            from onegram.emulation.android_content_resolver import ContentUris
            from onegram.emulation.android_net import Uri
            if ContentUris.withAppendedId(Uri.parse(cursor.getString(2)), cursor.getLong(0)).equals(ringtone_uri):
                return cursor.getPosition()
        return -1

    def hasHapticChannels(self, position):
        return False

    @staticmethod
    def getValidRingtoneUri(context):
        manager = RingtoneManager(context)
        cursor = manager.getCursor()
        if cursor.getCount() == 0:
            return None
        return manager.getRingtoneUri(0)

    @staticmethod
    def _setting(kind):
        kind = int(kind)
        if kind & RingtoneManager.TYPE_RINGTONE:
            return 'ringtone'
        if kind & RingtoneManager.TYPE_NOTIFICATION:
            return 'notification_sound'
        if kind & RingtoneManager.TYPE_ALARM:
            return 'alarm_alert'
        return None

    @staticmethod
    def getActualDefaultRingtoneUri(context, kind):
        name = RingtoneManager._setting(kind)
        if name is None:
            return None
        from onegram.emulation.android_net import Uri
        from onegram.emulation.android_provider import Settings
        value = Settings.System.getString(context.getContentResolver(), name)
        return Uri.parse(value) if value is not None else None

    @staticmethod
    def setActualDefaultRingtoneUri(context, kind, ringtone_uri):
        name = RingtoneManager._setting(kind)
        if name is None:
            return
        from onegram.emulation.android_provider import Settings
        Settings.System.putString(context.getContentResolver(), name, ringtone_uri.toString() if ringtone_uri is not None else None)

    @staticmethod
    def isDefault(ringtone_uri):
        return RingtoneManager.getDefaultType(ringtone_uri) != -1

    @staticmethod
    def getDefaultType(default_ringtone_uri):
        if default_ringtone_uri is None:
            return -1
        from onegram.emulation.android_provider import Settings
        if default_ringtone_uri.equals(Settings.System.DEFAULT_RINGTONE_URI):
            return RingtoneManager.TYPE_RINGTONE
        if default_ringtone_uri.equals(Settings.System.DEFAULT_NOTIFICATION_URI):
            return RingtoneManager.TYPE_NOTIFICATION
        if default_ringtone_uri.equals(Settings.System.DEFAULT_ALARM_ALERT_URI):
            return RingtoneManager.TYPE_ALARM
        return -1

    @staticmethod
    def getDefaultUri(kind):
        from onegram.emulation.android_provider import Settings
        kind = int(kind)
        if kind & RingtoneManager.TYPE_RINGTONE:
            return Settings.System.DEFAULT_RINGTONE_URI
        if kind & RingtoneManager.TYPE_NOTIFICATION:
            return Settings.System.DEFAULT_NOTIFICATION_URI
        if kind & RingtoneManager.TYPE_ALARM:
            return Settings.System.DEFAULT_ALARM_ALERT_URI
        return None


def _ringtone_for(context, ringtone_uri, *stream_type):
    ringtone = Ringtone(context, True)
    if stream_type and int(stream_type[0]) >= 0:
        ringtone.setStreamType(int(stream_type[0]))
    ringtone.setUri(ringtone_uri)
    return ringtone


RingtoneManager.getRingtone = jvm.StaticOrInstance(_ringtone_for, RingtoneManager._ringtone_at, (1,))


@java_interface('android.media.MediaScannerConnection$OnScanCompletedListener')
class OnScanCompletedListener(JavaObject):
    def onScanCompleted(self, path, uri):
        raise jvm.python_class('java.lang.AbstractMethodError')('onScanCompleted')


@java_interface('android.media.MediaScannerConnection$MediaScannerConnectionClient')
class MediaScannerConnectionClient(OnScanCompletedListener):
    def onMediaScannerConnected(self):
        raise jvm.python_class('java.lang.AbstractMethodError')('onMediaScannerConnected')


def _scan(path):
    from onegram.emulation import android_content_resolver
    provider = android_content_resolver.provider_for('media')
    try:
        return provider.scan_file(path)
    except Exception:
        sink.report_exception('MediaScannerConnection.scanFile')
        return None


@java_class('android.media.MediaScannerConnection')
class MediaScannerConnection(JavaObject):
    OnScanCompletedListener = OnScanCompletedListener
    MediaScannerConnectionClient = MediaScannerConnectionClient

    def __init__(self, context, client):
        self._context = context
        self._client = client
        self._connected = False

    def connect(self):
        if self._connected:
            return
        self._connected = True
        if self._client is not None:
            context = scope.capture()
            threading.Thread(target=context.run, args=(self._client.onMediaScannerConnected,), name='MediaScannerConnection', daemon=True).start()

    def disconnect(self):
        self._connected = False

    def isConnected(self):
        return self._connected

    def _scan_file_instance(self, path, mime_type):
        if not self._connected:
            raise _exc('java.lang.IllegalStateException', 'not connected to MediaScannerService')
        context = scope.capture()

        def run():
            uri = _scan(path)
            if self._client is not None:
                self._client.onScanCompleted(path, uri)
        threading.Thread(target=context.run, args=(run,), name='MediaScannerConnection', daemon=True).start()



def _scan_file_static(context, paths, mime_types, callback):
    items = list(paths)
    captured = scope.capture()

    def run():
        for path in items:
            uri = _scan(path)
            if callback is not None:
                callback.onScanCompleted(path, uri)
    threading.Thread(target=captured.run, args=(run,), name='MediaScannerConnection', daemon=True).start()


MediaScannerConnection.scanFile = jvm.StaticOrInstance(_scan_file_static, MediaScannerConnection._scan_file_instance, (2,))


@java_class('android.media.ThumbnailUtils')
class ThumbnailUtils(JavaObject):
    TARGET_SIZE_MICRO_THUMBNAIL = 96
    OPTIONS_RECYCLE_INPUT = 2
    _OPTIONS_SCALE_UP = 1

    @staticmethod
    def _convert_kind(kind):
        from onegram.emulation.android_provider_media import MediaStore
        return MediaStore.Images.Thumbnails.getKindSize(kind)

    @staticmethod
    def _decode(data, size):
        factory = jvm.python_class('android.graphics.BitmapFactory')
        options = factory.Options()
        options.inJustDecodeBounds = True
        array = jvm.array_type('byte')(bytes(data))
        factory.decodeByteArray(array, 0, len(array), options)
        width, height = options.outWidth, options.outHeight
        if width <= 0 or height <= 0:
            return None
        sample = max(width // size.getWidth(), height // size.getHeight())
        options = factory.Options()
        if sample > 1:
            options.inSampleSize = sample
        return factory.decodeByteArray(array, 0, len(array), options)

    @staticmethod
    def createImageThumbnail(source, size, signal=None):
        from onegram.emulation import android_provider_media
        if not hasattr(size, 'getWidth'):
            try:
                return ThumbnailUtils.createImageThumbnail(java_io.File(source), ThumbnailUtils._convert_kind(size), None)
            except java_io.IOException:
                sink.write(5, 'ThumbnailUtils', 'createImageThumbnail failed')
                return None
        if signal is not None:
            signal.throwIfCanceled()
        path = source.getPath()
        mime = android_provider_media._mime_for_name(source.getName())
        orientation = 0
        bitmap = None
        exif = None
        if mime in ('image/jpeg', 'image/x-adobe-dng', 'image/x-canon-cr2', 'image/x-nikon-nef', 'image/x-sony-arw', 'image/webp', 'image/png',
                    'image/heif', 'image/heic', 'image/avif'):
            from onegram.emulation.android_media_exif import ExifInterface
            try:
                exif = ExifInterface(source)
                orientation = {6: 90, 3: 180, 8: 270}.get(exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, 0), 0)
            except java_io.IOException:
                exif = None
        if exif is not None:
            raw = exif.getThumbnailBytes()
            if raw is not None:
                bitmap = ThumbnailUtils._decode(raw, size)
        if signal is not None:
            signal.throwIfCanceled()
        if bitmap is None:
            try:
                with open(path, 'rb') as handle:
                    data = handle.read()
            except OSError as error:
                raise java_io.IOException(str(error))
            bitmap = ThumbnailUtils._decode(data, size)
            if bitmap is None:
                raise java_io.IOException('Failed to create thumbnail')
            return bitmap
        if orientation:
            matrix = jvm.python_class('android.graphics.Matrix')()
            matrix.setRotate(orientation, bitmap.getWidth() / 2.0, bitmap.getHeight() / 2.0)
            bitmap = jvm.python_class('android.graphics.Bitmap').createBitmap(bitmap, 0, 0, bitmap.getWidth(), bitmap.getHeight(), matrix, False)
        return bitmap

    @staticmethod
    def createVideoThumbnail(source, size, signal=None):
        if not hasattr(size, 'getWidth'):
            try:
                return ThumbnailUtils.createVideoThumbnail(java_io.File(source), ThumbnailUtils._convert_kind(size), None)
            except java_io.IOException:
                sink.write(5, 'ThumbnailUtils', 'createVideoThumbnail failed')
                return None
        if signal is not None:
            signal.throwIfCanceled()
        retriever = MediaMetadataRetriever()
        try:
            retriever.setDataSource(source.getAbsolutePath())
            raw = retriever.getEmbeddedPicture()
            if raw is not None:
                bitmap = ThumbnailUtils._decode(raw, size)
                if bitmap is not None:
                    return bitmap
            width = int(retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH))
            height = int(retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT))
            time_us = int(retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)) * 1000 // 2
            if size.getWidth() > width and size.getHeight() > height:
                bitmap = retriever.getFrameAtTime(time_us, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            else:
                bitmap = retriever.getScaledFrameAtTime(time_us, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, size.getWidth(), size.getHeight())
            if bitmap is None:
                raise _exc('java.lang.NullPointerException')
            return bitmap
        except (TypeError, ValueError) as error:
            raise java_io.IOException('Failed to create thumbnail', error)
        except Exception as error:
            if isinstance(error, java_io.IOException):
                raise
            raise java_io.IOException('Failed to create thumbnail', error)
        finally:
            retriever.release()

    @staticmethod
    def createAudioThumbnail(source, size, signal=None):
        if not hasattr(size, 'getWidth'):
            try:
                return ThumbnailUtils.createAudioThumbnail(java_io.File(source), ThumbnailUtils._convert_kind(size), None)
            except java_io.IOException:
                sink.write(5, 'ThumbnailUtils', 'createAudioThumbnail failed')
                return None
        if signal is not None:
            signal.throwIfCanceled()
        retriever = MediaMetadataRetriever()
        try:
            retriever.setDataSource(source.getAbsolutePath())
            raw = retriever.getEmbeddedPicture()
        except Exception as error:
            raise java_io.IOException('Failed to create thumbnail', error)
        finally:
            retriever.release()
        if raw is not None:
            bitmap = ThumbnailUtils._decode(raw, size)
            if bitmap is not None:
                return bitmap
        parent = source.getParentFile()
        name = parent.getName() if parent is not None else ''
        if name.lower().startswith('download'):
            raise java_io.IOException('No thumbnails in Downloads directories')
        if parent is None or parent.getParentFile() is None:
            raise java_io.IOException('No thumbnails in top-level directories')
        for candidate in sorted(os.listdir(parent.getPath())):
            lower = candidate.lower()
            if lower in ('albumart.jpg', 'cover.jpg', 'folder.jpg', 'albumart.png', 'cover.png', 'folder.png') or \
                    (lower.startswith('albumart') and lower.endswith(('.jpg', '.png'))):
                with open(os.path.join(parent.getPath(), candidate), 'rb') as handle:
                    bitmap = ThumbnailUtils._decode(handle.read(), size)
                if bitmap is not None:
                    return bitmap
        raise java_io.IOException('No album art found')

    @staticmethod
    def extractThumbnail(source, width, height, options=0):
        if source is None:
            return None
        width, height = int(width), int(height)
        options = int(options) | ThumbnailUtils._OPTIONS_SCALE_UP
        source_width, source_height = source.getWidth(), source.getHeight()
        bitmap_class = jvm.python_class('android.graphics.Bitmap')
        if not options & ThumbnailUtils._OPTIONS_SCALE_UP and (source_width < width or source_height < height):
            return source
        aspect = source_width / float(source_height)
        view_aspect = width / float(height)
        scale = height / float(source_height) if aspect > view_aspect else width / float(source_width)
        if scale < 0.9 or scale > 1.0:
            scaled = bitmap_class.createScaledBitmap(source, max(1, int(round(source_width * scale))), max(1, int(round(source_height * scale))), True)
        else:
            scaled = source
        x = max(0, scaled.getWidth() - width) // 2
        y = max(0, scaled.getHeight() - height) // 2
        result = bitmap_class.createBitmap(scaled, x, y, min(width, scaled.getWidth()), min(height, scaled.getHeight()))
        if scaled is not source and scaled is not result:
            scaled.recycle()
        if options & ThumbnailUtils.OPTIONS_RECYCLE_INPUT and result is not source:
            source.recycle()
        return result


@java_class('android.media.MediaMetadataRetriever')
class MediaMetadataRetriever(AutoCloseable):
    OPTION_PREVIOUS_SYNC = 0
    OPTION_NEXT_SYNC = 1
    OPTION_CLOSEST_SYNC = 2
    OPTION_CLOSEST = 3
    METADATA_KEY_CD_TRACK_NUMBER = 0
    METADATA_KEY_ALBUM = 1
    METADATA_KEY_ARTIST = 2
    METADATA_KEY_AUTHOR = 3
    METADATA_KEY_COMPOSER = 4
    METADATA_KEY_DATE = 5
    METADATA_KEY_GENRE = 6
    METADATA_KEY_TITLE = 7
    METADATA_KEY_YEAR = 8
    METADATA_KEY_DURATION = 9
    METADATA_KEY_NUM_TRACKS = 10
    METADATA_KEY_WRITER = 11
    METADATA_KEY_MIMETYPE = 12
    METADATA_KEY_ALBUMARTIST = 13
    METADATA_KEY_DISC_NUMBER = 14
    METADATA_KEY_COMPILATION = 15
    METADATA_KEY_HAS_AUDIO = 16
    METADATA_KEY_HAS_VIDEO = 17
    METADATA_KEY_VIDEO_WIDTH = 18
    METADATA_KEY_VIDEO_HEIGHT = 19
    METADATA_KEY_BITRATE = 20
    METADATA_KEY_LOCATION = 23
    METADATA_KEY_VIDEO_ROTATION = 24
    METADATA_KEY_CAPTURE_FRAMERATE = 25
    METADATA_KEY_HAS_IMAGE = 26
    METADATA_KEY_IMAGE_COUNT = 27
    METADATA_KEY_IMAGE_PRIMARY = 28
    METADATA_KEY_IMAGE_WIDTH = 29
    METADATA_KEY_IMAGE_HEIGHT = 30
    METADATA_KEY_IMAGE_ROTATION = 31
    METADATA_KEY_VIDEO_FRAME_COUNT = 32
    METADATA_KEY_EXIF_OFFSET = 33
    METADATA_KEY_EXIF_LENGTH = 34
    METADATA_KEY_COLOR_STANDARD = 35
    METADATA_KEY_COLOR_TRANSFER = 36
    METADATA_KEY_COLOR_RANGE = 37
    METADATA_KEY_SAMPLERATE = 38
    METADATA_KEY_BITS_PER_SAMPLE = 39
    METADATA_KEY_XMP_OFFSET = 41
    METADATA_KEY_XMP_LENGTH = 42

    def __init__(self):
        self._path = None
        self._info = None
        self._temporary = None
        self._lock = threading.RLock()

    def _load(self, path):
        try:
            info = android_media_metadata.parse(path)
        except (OSError, ValueError, struct.error, IndexError):
            info = None
        if info is None or (not info.tracks and info.image is None and info.duration_us is None):
            raise _exc('java.lang.RuntimeException', 'setDataSource failed: status = 0x80000000')
        self._path = path
        self._info = info

    def setDataSource(self, *arguments):
        first = arguments[0]
        from onegram.emulation.android_content_resolver import AssetFileDescriptor
        if isinstance(first, str) and len(arguments) == 1:
            if first is None:
                raise _exc('java.lang.IllegalArgumentException', 'null path')
            if not os.path.exists(first):
                raise _exc('java.lang.IllegalArgumentException', first + ' does not exist')
            if not os.access(first, os.R_OK):
                raise _exc('java.lang.IllegalArgumentException', "couldn't open " + first)
            self._load(first)
            return
        if first is None and len(arguments) == 1:
            raise _exc('java.lang.IllegalArgumentException', 'null path')
        if isinstance(first, str):
            if '://' not in first:
                self.setDataSource(first)
                return
            target = _download(first, arguments[1])
            self._temporary = target
            self._load(target)
            return
        if isinstance(first, java_io.FileDescriptor):
            offset = int(arguments[1]) if len(arguments) > 1 else 0
            length = int(arguments[2]) if len(arguments) > 2 else 0x7ffffffffffffff
            path = _materialize(first, offset, length)
            if path != _fd_path(first):
                self._temporary = path
            self._load(path)
            return
        if isinstance(first, AssetFileDescriptor):
            self.setDataSource(first.getFileDescriptor(), first.getStartOffset(), first.getDeclaredLength())
            return
        if hasattr(first, 'readAt'):
            path = _materialize_data_source(first)
            self._temporary = path
            self._load(path)
            return
        context, uri = first, arguments[1]
        if uri is None:
            raise _exc('java.lang.IllegalArgumentException', 'null uri')
        scheme = uri.getScheme()
        if scheme is None or scheme == 'file':
            self.setDataSource(uri.getPath())
            return
        if scheme in ('http', 'https'):
            self.setDataSource(uri.toString(), None)
            return
        from onegram.emulation import android_content_resolver
        local = android_content_resolver.local_file(uri)
        if local is not None:
            self.setDataSource(local)
            return
        try:
            descriptor = context.getContentResolver().openAssetFileDescriptor(uri, 'r')
        except java_io.FileNotFoundException:
            raise _exc('java.lang.IllegalArgumentException', 'could not access ' + uri.toString())
        if descriptor is None:
            raise _exc('java.lang.IllegalArgumentException', 'got null FileDescriptor for ' + uri.toString())
        try:
            if not descriptor.getFileDescriptor().valid():
                raise _exc('java.lang.IllegalArgumentException', 'got invalid FileDescriptor for ' + uri.toString())
            if descriptor.getDeclaredLength() < 0:
                self.setDataSource(descriptor.getFileDescriptor())
            else:
                self.setDataSource(descriptor.getFileDescriptor(), descriptor.getStartOffset(), descriptor.getDeclaredLength())
        finally:
            descriptor.close()

    def extractMetadata(self, key_code):
        info = self._info
        if info is None:
            return None
        key = int(key_code)
        video = info.video_track()
        audio = info.audio_track()
        tags = info.tags
        if key == MediaMetadataRetriever.METADATA_KEY_MIMETYPE:
            return info.mime
        if info.image is not None:
            return None
        if key == MediaMetadataRetriever.METADATA_KEY_DURATION:
            return str(info.duration_us // 1000) if info.duration_us is not None else None
        if key == MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO:
            return 'yes' if audio is not None else None
        if key == MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO:
            return 'yes' if video is not None else None
        if key in (MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH, MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT):
            if video is None:
                return None
            value = video.format.get('width' if key == MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH else 'height')
            return str(value) if value is not None else None
        if key == MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION:
            return str(video.format.get('rotation-degrees', 0)) if video is not None else None
        if key == MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT:
            return str(len(video.samples)) if video is not None else None
        if key == MediaMetadataRetriever.METADATA_KEY_NUM_TRACKS:
            return str(len(info.tracks))
        if key == MediaMetadataRetriever.METADATA_KEY_BITRATE:
            if info.bitrate:
                return str(info.bitrate)
            if info.duration_us:
                try:
                    return str(int(os.path.getsize(self._path) * 8 * 1000000 // info.duration_us))
                except OSError:
                    return None
            return None
        if key == MediaMetadataRetriever.METADATA_KEY_SAMPLERATE:
            return str(audio.format['sample-rate']) if audio is not None and 'sample-rate' in audio.format else None
        if key == MediaMetadataRetriever.METADATA_KEY_BITS_PER_SAMPLE:
            return str(audio.format['bits-per-sample']) if audio is not None and 'bits-per-sample' in audio.format else None
        if key == MediaMetadataRetriever.METADATA_KEY_LOCATION:
            return info.location
        if key == MediaMetadataRetriever.METADATA_KEY_DATE:
            return info.date
        if key == MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE:
            return ('%f' % info.capture_framerate) if info.capture_framerate else None
        if key in (MediaMetadataRetriever.METADATA_KEY_COLOR_STANDARD, MediaMetadataRetriever.METADATA_KEY_COLOR_TRANSFER,
                   MediaMetadataRetriever.METADATA_KEY_COLOR_RANGE):
            name = {MediaMetadataRetriever.METADATA_KEY_COLOR_STANDARD: 'color-standard', MediaMetadataRetriever.METADATA_KEY_COLOR_TRANSFER:
                    'color-transfer', MediaMetadataRetriever.METADATA_KEY_COLOR_RANGE: 'color-range'}[key]
            return str(video.format[name]) if video is not None and name in video.format else None
        names = {MediaMetadataRetriever.METADATA_KEY_TITLE: 'title', MediaMetadataRetriever.METADATA_KEY_ARTIST: 'artist',
                 MediaMetadataRetriever.METADATA_KEY_ALBUM: 'album', MediaMetadataRetriever.METADATA_KEY_ALBUMARTIST: 'albumartist',
                 MediaMetadataRetriever.METADATA_KEY_AUTHOR: 'author', MediaMetadataRetriever.METADATA_KEY_COMPOSER: 'composer',
                 MediaMetadataRetriever.METADATA_KEY_GENRE: 'genre', MediaMetadataRetriever.METADATA_KEY_YEAR: 'year',
                 MediaMetadataRetriever.METADATA_KEY_CD_TRACK_NUMBER: 'tracknumber', MediaMetadataRetriever.METADATA_KEY_DISC_NUMBER: 'discnumber',
                 MediaMetadataRetriever.METADATA_KEY_COMPILATION: 'compilation', MediaMetadataRetriever.METADATA_KEY_WRITER: 'writer'}
        if key in names:
            return tags.get(names[key])
        if key in (MediaMetadataRetriever.METADATA_KEY_HAS_IMAGE, MediaMetadataRetriever.METADATA_KEY_IMAGE_COUNT):
            return None
        return None

    def getEmbeddedPicture(self):
        return jvm.array_type('byte')(self._info.picture) if self._info is not None and self._info.picture else None

    def _frame(self, time_us, option, width, height):
        option = int(option)
        if option < MediaMetadataRetriever.OPTION_PREVIOUS_SYNC or option > MediaMetadataRetriever.OPTION_CLOSEST:
            raise _exc('java.lang.IllegalArgumentException', 'Unsupported option: ' + str(option))
        if self._info is None or self._info.video_track() is None:
            return None
        video = self._info.video_track()
        target = int(time_us)
        if target >= 0 and option != MediaMetadataRetriever.OPTION_CLOSEST and video.samples:
            syncs = [sample.time_us for sample in video.samples if sample.flags & android_media_metadata.SAMPLE_FLAG_SYNC]
            if syncs:
                if option == MediaMetadataRetriever.OPTION_PREVIOUS_SYNC:
                    candidates = [value for value in syncs if value <= target]
                    target = candidates[-1] if candidates else syncs[0]
                elif option == MediaMetadataRetriever.OPTION_NEXT_SYNC:
                    candidates = [value for value in syncs if value >= target]
                    target = candidates[0] if candidates else syncs[-1]
                else:
                    target = min(syncs, key=lambda value: abs(value - target))
        data = _backend().video_frame(self._path, target, option, width, height)
        bitmap = _bitmap_from_bytes(data)
        if bitmap is not None and width > 0 and height > 0 and (bitmap.getWidth() != width or bitmap.getHeight() != height):
            scale = min(width / float(bitmap.getWidth()), height / float(bitmap.getHeight()))
            bitmap = jvm.python_class('android.graphics.Bitmap').createScaledBitmap(bitmap, max(1, int(round(bitmap.getWidth() * scale))),
                                                                                    max(1, int(round(bitmap.getHeight() * scale))), True)
        return bitmap

    def getFrameAtTime(self, *arguments):
        if not arguments:
            return self._frame(-1, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, -1, -1)
        option = arguments[1] if len(arguments) > 1 else MediaMetadataRetriever.OPTION_CLOSEST_SYNC
        return self._frame(arguments[0], option, -1, -1)

    def getScaledFrameAtTime(self, time_us, option, width, height, *params):
        width, height = int(width), int(height)
        if int(option) < MediaMetadataRetriever.OPTION_PREVIOUS_SYNC or int(option) > MediaMetadataRetriever.OPTION_CLOSEST:
            raise _exc('java.lang.IllegalArgumentException', 'Unsupported option: ' + str(int(option)))
        if width <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid width: ' + str(width))
        if height <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid height: ' + str(height))
        return self._frame(time_us, option, width, height)

    def _frames(self, index, count):
        if self.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO) != 'yes':
            raise _exc('java.lang.IllegalStateException', 'Does not contain video or image sequences')
        total = int(self.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT))
        if index < 0 or count < 1 or index >= total or index > total - count:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid frameIndex or numFrames: %d, %d' % (index, count))
        samples = sorted(self._info.video_track().samples, key=lambda sample: sample.time_us)
        from onegram.jcollections import ArrayList
        return ArrayList([self._frame(samples[position].time_us, MediaMetadataRetriever.OPTION_CLOSEST, -1, -1) for position in range(index, index + count)])

    def getFrameAtIndex(self, index, *params):
        return self._frames(int(index), 1).get(0)

    def getFramesAtIndex(self, index, count, *params):
        return self._frames(int(index), int(count))

    def _image(self, index):
        if self.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_IMAGE) != 'yes':
            raise _exc('java.lang.IllegalStateException', 'Does not contain still images')
        return None

    def getImageAtIndex(self, index, *params):
        return self._image(int(index))

    def getPrimaryImage(self, *params):
        return self._image(-1)

    def release(self):
        self._info = None
        if self._temporary is not None:
            try:
                os.remove(self._temporary)
            except OSError:
                pass
            self._temporary = None

    def close(self):
        self.release()

    @java_class('android.media.MediaMetadataRetriever$BitmapParams')
    class BitmapParams(JavaObject):
        def __init__(self):
            self._in_config = jvm.python_class('android.graphics.Bitmap$Config').ARGB_8888
            self._out_config = None

        def setPreferredConfig(self, config):
            if config is None:
                raise _exc('java.lang.IllegalArgumentException', "preferred config can't be null")
            self._in_config = config

        def getPreferredConfig(self):
            return self._in_config

        def getActualConfig(self):
            return self._out_config

