from collections import OrderedDict
import threading
import weakref


class SurfaceCache(object):
    def __init__(self, limit):
        self.limit = int(limit)
        self._entries = OrderedDict()
        self._bytes = 0
        self._lock = threading.RLock()

    def _remove(self, key):
        entry = self._entries.pop(key, None)
        if entry is not None:
            self._bytes -= entry[2]

    def _expired(self, key, reference):
        with self._lock:
            entry = self._entries.get(key)
            if entry is not None and entry[0] is reference:
                self._remove(key)

    def invalidate(self, view):
        current = view
        seen = set()
        with self._lock:
            while current is not None and id(current) not in seen:
                seen.add(id(current))
                current.__dict__['_onegram_render_epoch'] = current.__dict__.get('_onegram_render_epoch', 0) + 1
                self._remove((id(current), 'draw'))
                self._remove((id(current), 'dispatch'))
                current = getattr(current, 'mParent', None)

    def get(self, view, mode, width, height):
        key = (id(view), mode)
        with self._lock:
            entry = self._entries.get(key)
            if entry is None:
                return None
            reference, bitmap, _size = entry
            if reference() is not view or bitmap.isRecycled() or bitmap.getWidth() != width or bitmap.getHeight() != height:
                self._remove(key)
                return None
            self._entries.move_to_end(key)
            return bitmap

    def put(self, view, mode, bitmap, epoch):
        size = bitmap.getAllocationByteCount()
        if size <= 0 or size > self.limit or bitmap.isRecycled():
            return False
        key = (id(view), mode)
        with self._lock:
            if view.__dict__.get('_onegram_render_epoch', 0) != epoch:
                return False
            self._remove(key)
            reference = weakref.ref(view, lambda ref: self._expired(key, ref))
            self._entries[key] = reference, bitmap, size
            self._bytes += size
            while self._bytes > self.limit:
                self._remove(next(iter(self._entries)))
            return True

    def clear(self):
        with self._lock:
            self._entries.clear()
            self._bytes = 0


surfaces = SurfaceCache(2 * 1024 * 1024)
