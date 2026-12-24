from onegram.jvm import JavaObject, java_class


def _unsupported(feature):
    from onegram.emulation.java_lang import UnsupportedOperationException
    raise UnsupportedOperationException(feature + ' is not exposed by the native TGPluginHost bridge')


@java_class('org.telegram.ui.Components.ChatAttachAlertPhotoLayout')
class ChatAttachAlertPhotoLayout(JavaObject):
    selectedPhotos = None
    selectedPhotosOrder = None

    @classmethod
    def _ensure(cls):
        if cls.selectedPhotos is None:
            from onegram.jcollections import ArrayList, HashMap
            cls.selectedPhotos = HashMap()
            cls.selectedPhotosOrder = ArrayList()

    def __init__(self, *args):
        self._ensure()

    def getSelectedPhotos(self):
        self._ensure()
        return self.selectedPhotos

    def getSelectedPhotosOrder(self):
        self._ensure()
        return self.selectedPhotosOrder

    def openPhotoPicker(self):
        _unsupported('Telegram attachment gallery')



ChatAttachAlertPhotoLayout._ensure()
