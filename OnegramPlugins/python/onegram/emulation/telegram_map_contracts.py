from onegram.jvm import JavaObject, java_interface


@java_interface('org.telegram.messenger.IMapsProvider$ICameraUpdate')
class ICameraUpdate(JavaObject):
    pass


@java_interface('org.telegram.messenger.IMapsProvider$IMapStyleOptions')
class IMapStyleOptions(JavaObject):
    pass


@java_interface('org.telegram.messenger.IMapsProvider$ILatLngBounds')
class ILatLngBounds(JavaObject):
    def getCenter(self):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$ILatLngBoundsBuilder')
class ILatLngBoundsBuilder(JavaObject):
    def include(self, coordinate):
        raise NotImplementedError

    def build(self):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$IMarkerOptions')
class IMarkerOptions(JavaObject):
    def position(self, coordinate):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$ICircleOptions')
class ICircleOptions(JavaObject):
    def center(self, coordinate):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$IMarker')
class IMarker(JavaObject):
    def remove(self):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$ICircle')
class ICircle(JavaObject):
    def remove(self):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$IProjection')
class IProjection(JavaObject):
    def toScreenLocation(self, coordinate):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$IUISettings')
class IUISettings(JavaObject):
    def setZoomControlsEnabled(self, enabled):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$IMap')
class IMap(JavaObject):
    def moveCamera(self, update):
        raise NotImplementedError

    def getCameraPosition(self):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$IMapView')
class IMapView(JavaObject):
    def getMapAsync(self, callback):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$ICallableMethod')
class ICallableMethod(JavaObject):
    def call(self, argument):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$ITouchInterceptor')
class ITouchInterceptor(JavaObject):
    def onTouch(self, event):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$ICancelableCallback')
class ICancelableCallback(JavaObject):
    def onFinish(self):
        raise NotImplementedError

    def onCancel(self):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$OnCameraMoveStartedListener')
class OnCameraMoveStartedListener(JavaObject):
    def onCameraMoveStarted(self, reason):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider$OnMarkerClickListener')
class OnMarkerClickListener(JavaObject):
    def onMarkerClick(self, marker):
        raise NotImplementedError


@java_interface('org.telegram.messenger.IMapsProvider')
class IMapsProvider(JavaObject):
    def onCreateMapView(self, context):
        raise NotImplementedError

    def initializeMaps(self, context):
        raise NotImplementedError
