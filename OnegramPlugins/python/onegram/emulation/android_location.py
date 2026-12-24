import ctypes
import math

from onegram import host, jcollections, lifecycle, objc, scope, sink
from onegram.emulation.android_app import _call
from onegram.jcollections import ArrayList
from onegram.jvm import JavaObject, java_class, java_interface

_EARTH_RADIUS = 6371009.0
_listeners = {}


class _Coordinate(ctypes.Structure):
    _fields_ = [('latitude', ctypes.c_double), ('longitude', ctypes.c_double)]


@java_class('android.location.Location')
class Location(JavaObject):
    def __init__(self, provider):
        self._provider = provider
        self._latitude = self._longitude = self._altitude = 0.0
        self._accuracy = self._speed = self._bearing = 0.0
        self._time = 0
        if isinstance(provider, Location):
            self.__dict__.update(provider.__dict__)

    def getProvider(self):
        return self._provider

    def getLatitude(self):
        return self._latitude

    def setLatitude(self, value):
        self._latitude = float(value)

    def getLongitude(self):
        return self._longitude

    def setLongitude(self, value):
        self._longitude = float(value)

    def getAltitude(self):
        return self._altitude

    def setAltitude(self, value):
        self._altitude = float(value)

    def getAccuracy(self):
        return self._accuracy

    def setAccuracy(self, value):
        self._accuracy = float(value)

    def getSpeed(self):
        return self._speed

    def setSpeed(self, value):
        self._speed = float(value)

    def getBearing(self):
        return self._bearing

    def setBearing(self, value):
        self._bearing = float(value)

    def getTime(self):
        return self._time

    def setTime(self, value):
        self._time = int(value)

    def distanceTo(self, other):
        first, second = math.radians(self._latitude), math.radians(other._latitude)
        half = math.sin((second - first) / 2) ** 2 + math.cos(first) * math.cos(second) * math.sin(math.radians(other._longitude - self._longitude) / 2) ** 2
        return 2 * _EARTH_RADIUS * math.asin(math.sqrt(min(1.0, half)))


@java_interface('android.location.LocationListener')
class LocationListener(JavaObject):
    def onLocationChanged(self, location):
        raise NotImplementedError

    def onProviderEnabled(self, provider):
        return None

    def onProviderDisabled(self, provider):
        return None


def _require_permission():
    from onegram.emulation.android_permissions import _location_status
    if not host.DARWIN or not _location_status(False)[0]:
        raise jcollections._exc('java.lang.SecurityException', 'location permission has not been granted')


def _convert(native, provider):
    if native is None:
        return None
    coordinate = native.send('coordinate')
    values = coordinate if isinstance(coordinate, _Coordinate) else _Coordinate.from_buffer_copy(coordinate)
    result = Location(provider)
    result.setLatitude(values.latitude)
    result.setLongitude(values.longitude)
    result.setAltitude(native.send('altitude'))
    result.setAccuracy(max(0.0, native.send('horizontalAccuracy')))
    result.setSpeed(max(0.0, native.send('speed')))
    result.setBearing(max(0.0, native.send('course')))
    result.setTime(int(native.send('timestamp').send('timeIntervalSince1970') * 1000))
    return result


def _delegate_class():
    value = _delegate_class.__dict__.get('value')
    if value is None:
        from onegram.objc import ObjCPeer, define, method

        @define('OGAndroidLocationUpdates', 'NSObject', ('CLLocationManagerDelegate',))
        class LocationUpdates(ObjCPeer):
            subscription = None

            @method()
            def locationManager_didUpdateToLocation_fromLocation_(self, manager, current, previous):
                if self.subscription is not None:
                    self.subscription.deliver(current)

        value = _delegate_class.__dict__['value'] = LocationUpdates
    return value


class _Subscription:
    def __init__(self, provider, listener, distance):
        self._provider = provider
        self._listener = listener
        self.token = lifecycle.capture()
        self._delegate = _delegate_class().create()
        objc.peer(self._delegate).subscription = self
        self._manager = objc.ObjCClass('CLLocationManager').send('alloc').send('init')
        self._manager.send('setDistanceFilter:', float(distance) if distance > 0 else -1.0)
        self._manager.send('setDesiredAccuracy:', -1.0 if provider == LocationManager.GPS_PROVIDER else 100.0)
        self._manager.send('setDelegate:', self._delegate)
        self._manager.send('startUpdatingLocation')

    def deliver(self, native):
        if not lifecycle.active(self.token):
            self.stop()
            return
        try:
            with scope.plugin(lifecycle.owner(self.token)):
                _call(self._listener, 'onLocationChanged', _convert(native, self._provider))
        except Exception:
            sink.report_exception('location listener')

    def stop(self):
        self._manager.send('stopUpdatingLocation')
        self._manager.send('setDelegate:', None)
        objc.peer(self._delegate).subscription = None


def _on_main(function):
    from onegram.native import native_views
    native_views._main(function)


@java_class('android.location.LocationManager')
class LocationManager(JavaObject):
    GPS_PROVIDER = 'gps'
    NETWORK_PROVIDER = 'network'
    PASSIVE_PROVIDER = 'passive'
    FUSED_PROVIDER = 'fused'

    def getProviders(self, enabled_only):
        return ArrayList([name for name in (self.PASSIVE_PROVIDER, self.NETWORK_PROVIDER, self.GPS_PROVIDER) if not enabled_only or self.isProviderEnabled(name)])

    def getAllProviders(self):
        return self.getProviders(False)

    def isLocationEnabled(self):
        return host.DARWIN and bool(objc.ObjCClass('CLLocationManager').send('locationServicesEnabled'))

    def isProviderEnabled(self, provider):
        return self.isLocationEnabled()

    def getLastKnownLocation(self, provider):
        _require_permission()
        manager = objc.ObjCClass('CLLocationManager').send('alloc').send('init')
        return _convert(manager.send('location'), str(provider))

    def requestLocationUpdates(self, provider, minimum_time, minimum_distance, listener, *arguments):
        _require_permission()

        def start():
            previous = _listeners.pop(id(listener), None)
            if previous is not None:
                previous.stop()
            _listeners[id(listener)] = _Subscription(str(provider), listener, float(minimum_distance))
        _on_main(start)

    def removeUpdates(self, listener):
        def stop():
            subscription = _listeners.pop(id(listener), None)
            if subscription is not None:
                subscription.stop()
        _on_main(stop)


@lifecycle.on_release
def _release_plugin(record):
    owned = [key for key, subscription in _listeners.items() if lifecycle.belongs(subscription.token, record)]

    def stop():
        for key in owned:
            subscription = _listeners.pop(key, None)
            if subscription is not None:
                subscription.stop()
    if owned:
        _on_main(stop)
