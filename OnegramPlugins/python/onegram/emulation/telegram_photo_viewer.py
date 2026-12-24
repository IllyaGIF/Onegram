from onegram.jvm import JavaObject, java_class, signature


def _unsupported(feature):
    from onegram.emulation.java_lang import UnsupportedOperationException
    raise UnsupportedOperationException(feature + ' is not exposed by the native TGPluginHost bridge')


@java_class('org.telegram.ui.PhotoViewer')
class PhotoViewer(JavaObject):
    _instance = None

    def __init__(self):
        self.parentActivity = None
        self.parentFragment = None
        self.resourcesProvider = None
        self.currentAccount = 0
        self.isVisible = False

    @classmethod
    def getInstance(cls):
        if cls._instance is None:
            cls._instance = cls()
        return cls._instance

    @signature('android.app.Activity', 'org.telegram.ui.ActionBar.BaseFragment', 'org.telegram.ui.ActionBar.Theme$ResourcesProvider')
    def setParentActivity(self, activity, fragment=None, resources_provider=None):
        self.parentActivity = activity
        self.parentFragment = fragment
        self.resourcesProvider = resources_provider

    def isVisibleOrAnimating(self):
        return self.isVisible

    def openPhoto(self, *args):
        _unsupported('Telegram photo viewer')

    def closePhoto(self, *args):
        if self.isVisible:
            _unsupported('Telegram photo viewer dismissal')

    def getCurrentVideoEditedInfo(self):
        return None
