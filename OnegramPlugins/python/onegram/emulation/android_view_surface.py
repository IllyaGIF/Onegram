from onegram.jvm import JavaObject, java_class


@java_class('android.view.Surface')
class Surface(JavaObject):
    ROTATION_0 = 0
    ROTATION_90 = 1
    ROTATION_180 = 2
    ROTATION_270 = 3

    def __init__(self, texture=None):
        self._target = texture
        self._released = False

    def isValid(self):
        if self._released or self._target is None:
            return False
        target = self._target
        if hasattr(target, '_view'):
            target = target._view
        if hasattr(target, 'send'):
            return True
        from onegram.native import native_views
        return native_views.native(target) is not None

    def getNativeLayer(self):
        if not self.isValid():
            raise RuntimeError('Surface has no active native view')
        target = self._target
        if hasattr(target, '_view'):
            target = target._view
        if hasattr(target, 'send') and target.responds('layer'):
            return target.send('layer')
        from onegram.native import native_views
        native = native_views.native(target)
        if native is not None:
            return native.send('layer')
        raise RuntimeError('Surface target does not expose a CoreAnimation layer')

    def release(self):
        self._released = True
        self._target = None

    def describeContents(self):
        return 0
