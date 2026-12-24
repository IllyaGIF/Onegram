import threading

from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_rect import Rect
from onegram.emulation.android_view import MotionEvent, View, _call_listener
from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('org.telegram.ui.Components.VideoTimelinePlayView$VideoTimelineViewDelegate')
class VideoTimelineViewDelegate(JavaObject):
    def onLeftProgressChanged(self, value):
        pass

    def onRightProgressChanged(self, value):
        pass

    def onPlayProgressChanged(self, value):
        pass

    def didStartDragging(self, kind):
        pass

    def didStopDragging(self, kind):
        pass


@java_class('org.telegram.ui.Components.VideoTimelinePlayView')
class VideoTimelinePlayView(View):
    VideoTimelineViewDelegate = VideoTimelineViewDelegate

    def __init__(self, context=None, *arguments):
        View.__init__(self, context)
        self._path = None
        self._delegate = None
        self._left = 0.0
        self._right = 1.0
        self._progress = 0.0
        self._max_diff = 1.0
        self._frames = []
        self._generation = 0
        self._dragging = -1
        self._paint = Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG)
        self.setWillNotDraw(False)

    def setDelegate(self, delegate):
        self._delegate = delegate

    def setVideoPath(self, path, *arguments):
        self._path = str(path)
        self._left = min(1.0, max(0.0, float(arguments[1]))) if len(arguments) > 1 else 0.0
        self._right = min(1.0, max(self._left, float(arguments[2]))) if len(arguments) > 2 else 1.0
        self._frames = []
        self._generation += 1
        self._load_frames(self._generation)

    def _load_frames(self, generation):
        from onegram import scope
        from onegram.native import native_views
        path = self._path
        context = scope.capture()

        def decode():
            from onegram.emulation.android_media import MediaMetadataRetriever
            retriever = MediaMetadataRetriever()
            frames = []
            try:
                retriever.setDataSource(path)
                duration = int(retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION) or 0)
                for index in range(8):
                    frame = retriever.getScaledFrameAtTime(int(duration * index * 1000 / 7),
                                                           MediaMetadataRetriever.OPTION_CLOSEST_SYNC, 64, 64)
                    if frame is not None:
                        frames.append(frame)
            except (ValueError, OSError, RuntimeError):
                frames = []
            finally:
                retriever.release()

            def complete():
                if self._generation == generation:
                    self._frames = frames
                    self.invalidate()
            native_views.post(complete)

        threading.Thread(target=context.run, args=(decode,), daemon=True, name='VideoTimelineFrames').start()

    def setMaxProgressDiff(self, value):
        self._max_diff = min(1.0, max(0.0, float(value)))
        if self._right - self._left > self._max_diff:
            self._right = self._left + self._max_diff
        self.invalidate()

    def setProgress(self, value):
        self._progress = max(self._left, min(self._right, float(value)))
        self.invalidate()

    def getLeftProgress(self):
        return self._left

    def getRightProgress(self):
        return self._right

    def getProgress(self):
        return self._progress

    def onDraw(self, canvas):
        width, height = self.getWidth(), self.getHeight()
        if width <= 0 or height <= 0:
            return
        paint = self._paint
        paint.setColor(0xff333333)
        canvas.drawRect(0.0, 0.0, float(width), float(height), paint)
        frames = self._frames
        if frames:
            step = float(width) / len(frames)
            for index, bitmap in enumerate(frames):
                canvas.drawBitmap(bitmap, None, Rect(int(step * index), 0, int(step * (index + 1)), height), paint)
        paint.setColor(0x88000000)
        canvas.drawRect(0.0, 0.0, float(width * self._left), float(height), paint)
        canvas.drawRect(float(width * self._right), 0.0, float(width), float(height), paint)
        paint.setColor(0xffffffff)
        for position in (self._left, self._right):
            x = float(width * position)
            canvas.drawRect(x - 2, 0.0, x + 2, float(height), paint)
        paint.setColor(0xff55aaee)
        x = float(width * self._progress)
        canvas.drawRect(x - 1, 0.0, x + 1, float(height), paint)

    def onTouchEvent(self, event):
        width = max(1, self.getWidth())
        fraction = max(0.0, min(1.0, float(event.getX()) / width))
        action = event.getAction()
        if action == MotionEvent.ACTION_DOWN:
            positions = (self._left, self._right, self._progress)
            self._dragging = min(range(3), key=lambda index: abs(fraction - positions[index]))
            _call_listener(self._delegate, 'didStartDragging', self._dragging)
            return True
        if action == MotionEvent.ACTION_MOVE and self._dragging >= 0:
            if self._dragging == 0:
                self._left = min(fraction, self._right)
                self._right = min(self._right, self._left + self._max_diff)
                _call_listener(self._delegate, 'onLeftProgressChanged', self._left)
            elif self._dragging == 1:
                self._right = max(self._left, min(fraction, self._left + self._max_diff))
                _call_listener(self._delegate, 'onRightProgressChanged', self._right)
            else:
                self._progress = max(self._left, min(self._right, fraction))
                _call_listener(self._delegate, 'onPlayProgressChanged', self._progress)
            self.invalidate()
            return True
        if action in (MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL) and self._dragging >= 0:
            _call_listener(self._delegate, 'didStopDragging', self._dragging)
            self._dragging = -1
            return True
        return View.onTouchEvent(self, event)

    def destroy(self):
        self._generation += 1
        self._frames = []
        self._path = None
        self._delegate = None
