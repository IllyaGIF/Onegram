import threading
import time

from onegram.emulation import android_media_metadata


class Player(object):
    def __init__(self, source, events):
        self._source = source
        self._events = events
        self._duration_ms = -1
        self._position_ms = 0
        self._started_at = None
        self._rate = 1.0
        self._looping = False
        self._timer = None
        self._lock = threading.RLock()
        self._volume = (1.0, 1.0)
        self._video_size = (0, 0)

    def prepare(self):
        info = android_media_metadata.parse(self._source) if isinstance(self._source, str) and '://' not in self._source else None
        if info is None or info.duration_us is None and not info.tracks:
            raise IOError('Prepare failed.: status=0x1')
        self._duration_ms = info.duration_us // 1000 if info.duration_us is not None else -1
        video = info.video_track()
        if video is not None:
            width, height = video.format.get('width', 0), video.format.get('height', 0)
            if video.format.get('rotation-degrees') in (90, 270):
                width, height = height, width
            self._video_size = (width, height)
        return self._duration_ms

    def video_size(self):
        return self._video_size

    def duration_ms(self):
        return self._duration_ms

    def _current(self):
        if self._started_at is None:
            return self._position_ms
        elapsed = (time.monotonic() - self._started_at) * 1000.0 * self._rate
        position = self._position_ms + int(elapsed)
        if self._duration_ms >= 0:
            if self._looping and self._duration_ms > 0:
                position %= self._duration_ms
            else:
                position = min(position, self._duration_ms)
        return position

    def position_ms(self):
        with self._lock:
            return self._current()

    def _schedule(self):
        if self._timer is not None:
            self._timer.cancel()
            self._timer = None
        if self._started_at is None or self._duration_ms < 0 or self._looping:
            return
        remaining = max(0.0, (self._duration_ms - self._position_ms) / 1000.0 / self._rate)
        self._timer = threading.Timer(remaining, self._finish)
        self._timer.daemon = True
        self._timer.start()

    def _finish(self):
        with self._lock:
            if self._started_at is None:
                return
            self._position_ms = self._duration_ms
            self._started_at = None
            self._timer = None
        self._events.completed()

    def play(self):
        with self._lock:
            if self._started_at is None:
                if self._duration_ms >= 0 and self._position_ms >= self._duration_ms:
                    self._position_ms = 0
                self._started_at = time.monotonic()
            self._schedule()

    def pause(self):
        with self._lock:
            self._position_ms = self._current()
            self._started_at = None
            self._schedule()

    def stop(self):
        with self._lock:
            self._started_at = None
            self._position_ms = 0
            self._schedule()

    def seek(self, milliseconds):
        with self._lock:
            running = self._started_at is not None
            self._position_ms = max(0, min(int(milliseconds), self._duration_ms if self._duration_ms >= 0 else int(milliseconds)))
            if running:
                self._started_at = time.monotonic()
            self._schedule()
        self._events.seeked()

    def playing(self):
        with self._lock:
            return self._started_at is not None

    def set_volume(self, left, right):
        self._volume = (float(left), float(right))

    def volume(self):
        return self._volume

    def set_looping(self, looping):
        with self._lock:
            self._position_ms = self._current()
            if self._started_at is not None:
                self._started_at = time.monotonic()
            self._looping = bool(looping)
            self._schedule()

    def set_rate(self, rate):
        with self._lock:
            self._position_ms = self._current()
            if self._started_at is not None:
                self._started_at = time.monotonic()
            self._rate = float(rate)
            self._schedule()
        return True

    def release(self):
        with self._lock:
            self._started_at = None
            if self._timer is not None:
                self._timer.cancel()
                self._timer = None


class Route(object):
    def __init__(self):
        self.speaker = False
        self.headphones = False
        self.bluetooth = False

    def outputs(self):
        return ['speaker' if self.speaker else 'receiver']

    def inputs(self):
        return ['microphone']


_route = Route()


def route():
    return _route


def set_speaker(enabled):
    _route.speaker = bool(enabled)
    return True


def output_volume():
    return None


def set_output_volume(value):
    return False


def other_audio_playing():
    return False


def output_sample_rate():
    return 48000


def frames_per_buffer():
    return 256


def media_key(code):
    return False


def video_frame(path, time_us, option, width, height):
    return None


def configure_session(mode):
    return True
