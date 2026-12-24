import threading
import time
import weakref

from onegram import objc

_sources = weakref.WeakKeyDictionary()
_target_class = None


def _target_type():
    global _target_class
    if _target_class is None:
        from onegram.objc import ObjCPeer, define, method

        @define('OGAndroidLegacyFrameClock', 'NSObject')
        class FrameTarget(ObjCPeer):
            source_reference = None

            @method('v@:@')
            def tick_(self, link):
                source = self.source_reference()
                if source is not None:
                    source.tick()
        _target_class = FrameTarget
    return _target_class


def _invalidate_link(link):
    objc.run_on_main(lambda: link.send('invalidate'))


class DisplayVsyncSource:
    def __init__(self, choreographer):
        self._choreographer = weakref.ref(choreographer)
        self._target = _target_type().create()
        objc.peer(self._target).source_reference = weakref.ref(self)
        self._link = None
        self._link_finalizer = None
        self._lock = threading.Lock()
        self._requested = False

    def request_vsync(self):
        with self._lock:
            if self._requested:
                return
            self._requested = True
        objc.run_on_main(self._resume)

    def _resume(self):
        with self._lock:
            if not self._requested:
                return
        if self._link is None:
            self._link = objc.ObjCClass('CADisplayLink').send('displayLinkWithTarget:selector:', self._target, objc.selector('tick:'))
            self._link_finalizer = weakref.finalize(self, _invalidate_link, self._link)
            self._link_finalizer.atexit = False
            self._link.send('setPaused:', True)
            self._link.send('addToRunLoop:forMode:', objc.ObjCClass('NSRunLoop').send('mainRunLoop'), objc.ns_string('kCFRunLoopCommonModes'))
        self._link.send('setPaused:', False)

    def close(self):
        with self._lock:
            self._requested = False
        if self._link_finalizer is not None:
            self._link_finalizer()

    def tick(self):
        self._link.send('setPaused:', True)
        with self._lock:
            requested = self._requested
            self._requested = False
        choreographer = self._choreographer()
        if requested and choreographer is not None:
            choreographer.on_vsync(time.monotonic_ns())


def install(choreographer):
    if choreographer not in _sources:
        try:
            objc.ObjCClass('CADisplayLink')
        except objc.ObjCError:
            return
        source = DisplayVsyncSource(choreographer)
        _sources[choreographer] = source
        choreographer.add_vsync_source(source)
