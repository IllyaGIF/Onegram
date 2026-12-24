from onegram.jvm import JavaObject, java_class


@java_class('org.telegram.messenger.IMapsProvider$LatLng')
class LatLng(JavaObject):
    def __init__(self, latitude, longitude):
        self.latitude = float(latitude)
        self.longitude = float(longitude)

    def __eq__(self, other):
        return isinstance(other, LatLng) and self.latitude == other.latitude and self.longitude == other.longitude

    def hashCode(self):
        return hash((self.latitude, self.longitude))

    def toString(self):
        return 'lat/lng: (%s,%s)' % (self.latitude, self.longitude)



@java_class('org.telegram.messenger.IMapsProvider$CameraPosition')
class CameraPosition(JavaObject):
    def __init__(self, target, zoom, tilt=0.0, bearing=0.0):
        self.target = target
        self.zoom = float(zoom)
        self.tilt = float(tilt)
        self.bearing = float(bearing)

    def __eq__(self, other):
        return (isinstance(other, CameraPosition) and self.target == other.target and
                self.zoom == other.zoom and self.tilt == other.tilt and self.bearing == other.bearing)

    def hashCode(self):
        return hash((self.target.latitude, self.target.longitude, self.zoom, self.tilt, self.bearing))
