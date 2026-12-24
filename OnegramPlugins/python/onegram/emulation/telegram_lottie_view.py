import os

from onegram import objc, sink
from onegram.emulation.android_app import _call
from onegram.emulation.android_graphics_drawable import Drawable
from onegram.emulation.android_widget import ImageView
from onegram.emulation.telegram_lottie import RLottieDrawable
from onegram.jvm import java_class


@java_class('org.telegram.ui.Components.RLottieImageView')
class RLottieImageView(ImageView):
    def __init__(self, context=None, *arguments):
        ImageView.__init__(self, context)
        self._animation = None
        self._playing = False
        self._auto_repeat = False
        self._frame = 0
        self._generation = 0
        self._request = 0
        self._end_listener = None

    def _attach_animation(self, animation):
        self._halt()
        self._animation = animation
        self._frame = 0
        self.setImageDrawable(animation)
        if self._playing:
            self._schedule()

    def setAnimation(self, source, width=None, height=None, *arguments):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        if hasattr(source, 'getTransformation'):
            ImageView.setAnimation(self, source)
            return
        self._request += 1
        if source is None:
            self.clearAnimationDrawable()
            return
        if isinstance(source, Drawable):
            self._attach_animation(source)
            return
        side = (AndroidUtilities.dp(width or 48), AndroidUtilities.dp(height or width or 48))
        if isinstance(source, int):
            from onegram.emulation import android_resources
            path = android_resources.raw(source)
            if path is None:
                sink.write(5, 'pysdk', 'Raw animation resource %d is not bundled with Onegram' % source)
                self.clearAnimationDrawable()
                return
            self._load(path, side)
        elif hasattr(source, 'mime_type'):
            self._load_document(source, side, self._request)
        else:
            self._load(source, side)

    def _load(self, path, side):
        self._attach_animation(RLottieDrawable(path, min(1024, max(1, side[0])), min(1024, max(1, side[1]))))

    def _load_document(self, document, side, request):
        from onegram.emulation import telegram_core
        from onegram.emulation.telegram_media import FileLoader
        from onegram.native import native_views
        path = str(FileLoader.getInstance(telegram_core.selected_account()).getPathToAttach(document, True))
        if os.path.exists(path):
            self._load(path, side)
            return

        def apply(loaded_path, error):
            if request != self._request:
                return
            if loaded_path:
                self._load(loaded_path, side)
            else:
                sink.write(6, 'pysdk', 'Unable to load an animation: %s' % error)
        telegram_core.download(document, path, lambda loaded, total: None,
                               lambda loaded_path, error: native_views.post(lambda: apply(loaded_path, error)))

    def getAnimatedDrawable(self):
        return self._animation

    def clearAnimationDrawable(self):
        self._halt()
        self._animation = None
        self.setImageDrawable(None)

    def _frames(self):
        return self._animation.getFramesCount() if isinstance(self._animation, RLottieDrawable) else 0

    def _halt(self):
        self._generation += 1

    def _schedule(self):
        self._halt()
        count = self._frames()
        if count < 1 or not self.isAttachedToWindow() or not objc.available():
            return
        from onegram.native import native_views
        delay = max(1.0 / 30.0, self._animation.getDuration() / (1000.0 * count))
        step = max(1, int(round(delay * 1000.0 * count / max(1, self._animation.getDuration()))))
        generation = self._generation
        native_views.post(lambda: self._advance(generation, delay, step), delay)

    def _advance(self, generation, delay, step):
        if generation != self._generation or not self._playing:
            return
        count = self._frames()
        following = self._frame + step
        if following >= count:
            if not self._auto_repeat:
                self._show(count - 1)
                self._playing = False
                if self._end_listener is not None:
                    _call(self._end_listener, 'run')
                return
            following %= count
        self._show(following)
        from onegram.native import native_views
        native_views.post(lambda: self._advance(generation, delay, step), delay)

    def _show(self, frame):
        self._frame = frame
        self._animation.setCurrentFrame(frame)
        self.invalidate()

    def playAnimation(self):
        self._playing = True
        if not self._auto_repeat and self._frame >= self._frames() - 1:
            self._frame = 0
        self._schedule()

    def stopAnimation(self):
        self._playing = False
        self._halt()

    def isPlaying(self):
        return self._playing and self._frames() > 0

    def setAutoRepeat(self, repeat):
        self._auto_repeat = bool(repeat)

    def setProgress(self, progress):
        count = self._frames()
        if count:
            self._show(int(max(0.0, min(1.0, float(progress))) * (count - 1)))

    def setOnAnimationEndListener(self, listener):
        self._end_listener = listener

    def onAttachedToWindow(self):
        ImageView.onAttachedToWindow(self)
        if self._playing:
            self._schedule()

    def onDetachedFromWindow(self):
        self._halt()
        ImageView.onDetachedFromWindow(self)
