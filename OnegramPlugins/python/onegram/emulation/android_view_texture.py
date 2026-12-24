from onegram.emulation.android_view import View, _call_listener
from onegram.jvm import JavaObject, java_class, java_interface


@java_class('android.graphics.SurfaceTexture')
class SurfaceTexture(JavaObject):
    def __init__(self, view):
        self._view = view
        self._released = False

    def isReleased(self):
        return self._released

    def release(self):
        self._released = True


@java_interface('android.view.TextureView$SurfaceTextureListener')
class SurfaceTextureListener(JavaObject):
    def onSurfaceTextureAvailable(self, texture, width, height):
        pass

    def onSurfaceTextureSizeChanged(self, texture, width, height):
        pass

    def onSurfaceTextureDestroyed(self, texture):
        return True

    def onSurfaceTextureUpdated(self, texture):
        pass


@java_class('android.view.TextureView')
class TextureView(View):
    SurfaceTextureListener = SurfaceTextureListener

    def __init__(self, context=None, attributes=None, style=0):
        View.__init__(self, context, attributes, style)
        self._texture = SurfaceTexture(self)
        self._texture_listener = None
        self._available = False

    def setSurfaceTextureListener(self, listener):
        self._texture_listener = listener
        if listener is not None and self._available:
            _call_listener(listener, 'onSurfaceTextureAvailable', self._texture, self.getWidth(), self.getHeight())

    def getSurfaceTextureListener(self):
        return self._texture_listener

    def getSurfaceTexture(self):
        return self._texture if self._available else None

    def isAvailable(self):
        return self._available

    def setSurfaceTexture(self, texture):
        if self._available:
            raise RuntimeError('SurfaceTexture cannot be replaced while attached')
        self._texture = texture

    def onAttachedToWindow(self):
        View.onAttachedToWindow(self)
        self._available = True
        if self._texture_listener is not None:
            _call_listener(self._texture_listener, 'onSurfaceTextureAvailable', self._texture, self.getWidth(), self.getHeight())

    def onSizeChanged(self, width, height, old_width, old_height):
        View.onSizeChanged(self, width, height, old_width, old_height)
        from onegram.native import native_views, uikit
        native = native_views.native(self)
        if native is not None and uikit.has_class('AVPlayerLayer'):
            parent = native.send('layer')
            layers = parent.send('sublayers')
            if layers is not None:
                for index in range(int(layers.send('count'))):
                    layer = layers.send('objectAtIndex:', index)
                    if layer.send('isKindOfClass:', uikit.cls('AVPlayerLayer')):
                        layer.send('setFrame:', parent.send('bounds'))
        if self._available and self._texture_listener is not None:
            _call_listener(self._texture_listener, 'onSurfaceTextureSizeChanged', self._texture, width, height)

    def onDetachedFromWindow(self):
        if self._available and self._texture_listener is not None:
            if _call_listener(self._texture_listener, 'onSurfaceTextureDestroyed', self._texture):
                self._texture.release()
                self._texture = SurfaceTexture(self)
        self._available = False
        View.onDetachedFromWindow(self)
