import os
import tempfile

from onegram.jvm import JavaObject, java_class


_GENERAL = {'ImageDescription': 270, 'Make': 271, 'Model': 272, 'Software': 305,
            'DateTime': 306, 'Artist': 315, 'Copyright': 33432}
_EXIF = {'DateTimeOriginal': 36867, 'DateTimeDigitized': 36868, 'UserComment': 37510}
_GPS = {'GPSLatitudeRef': 1, 'GPSLatitude': 2, 'GPSLongitudeRef': 3,
        'GPSLongitude': 4, 'GPSAltitude': 6, 'GPSTimeStamp': 7, 'GPSDateStamp': 29}


def _jpeg_exif_range(data):
    if data[:2] != b'\xff\xd8':
        raise ValueError('ExifInterface supports JPEG file metadata')
    offset = 2
    while offset + 4 <= len(data) and data[offset] == 255:
        marker = data[offset + 1]
        if marker in (0xda, 0xd9):
            break
        size = int.from_bytes(data[offset + 2:offset + 4], 'big')
        if size < 2 or offset + 2 + size > len(data):
            raise ValueError('Invalid JPEG segment length')
        end = offset + 2 + size
        if marker == 0xe1 and data[offset + 4:offset + 10] == b'Exif\x00\x00':
            return offset, end
        offset = end
    return 2, 2


@java_class('android.media.ExifInterface')
class ExifInterface(JavaObject):
    TAG_GPS_LATITUDE = 'GPSLatitude'
    TAG_GPS_LONGITUDE = 'GPSLongitude'
    TAG_GPS_ALTITUDE = 'GPSAltitude'
    TAG_GPS_LATITUDE_REF = 'GPSLatitudeRef'
    TAG_GPS_LONGITUDE_REF = 'GPSLongitudeRef'
    TAG_GPS_DATESTAMP = 'GPSDateStamp'
    TAG_GPS_TIMESTAMP = 'GPSTimeStamp'
    TAG_DATETIME = 'DateTime'
    TAG_DATETIME_ORIGINAL = 'DateTimeOriginal'
    TAG_DATETIME_DIGITIZED = 'DateTimeDigitized'
    TAG_MAKE = 'Make'
    TAG_MODEL = 'Model'
    TAG_SOFTWARE = 'Software'
    TAG_ARTIST = 'Artist'
    TAG_COPYRIGHT = 'Copyright'
    TAG_IMAGE_DESCRIPTION = 'ImageDescription'
    TAG_USER_COMMENT = 'UserComment'
    TAG_ORIENTATION = 'Orientation'

    def __init__(self, file):
        from PIL import Image
        self._path = os.fspath(file)
        with Image.open(self._path) as image:
            self._exif = image.getexif()
        self._dirty = False

    def _field(self, name):
        name = str(name)
        if name in _GENERAL:
            return self._exif, _GENERAL[name]
        if name in _EXIF:
            return self._exif.get_ifd(34665), _EXIF[name]
        if name in _GPS:
            return self._exif.get_ifd(34853), _GPS[name]
        if name == 'Orientation':
            return self._exif, 274
        raise ValueError('Unknown EXIF tag: ' + name)

    def getAttribute(self, name):
        mapping, key = self._field(name)
        value = mapping.get(key)
        return None if value is None else str(value)

    def setAttribute(self, name, value):
        mapping, key = self._field(name)
        if value is None:
            if key in mapping:
                del mapping[key]
                self._dirty = True
        elif mapping.get(key) != value:
            mapping[key] = value
            self._dirty = True

    def saveAttributes(self):
        if not self._dirty:
            return
        data = None
        with open(self._path, 'rb') as source:
            data = source.read()
        start, end = _jpeg_exif_range(data)
        encoded = self._exif.tobytes()
        segment = b'\xff\xe1' + (len(encoded) + 2).to_bytes(2, 'big') + encoded if encoded else b''
        if len(segment) > 65537:
            raise ValueError('EXIF segment is too large for JPEG')
        result = data[:start] + segment + data[end:]
        folder = os.path.dirname(os.path.abspath(self._path))
        descriptor, temporary = tempfile.mkstemp(prefix='.onegram-exif-', dir=folder)
        try:
            with os.fdopen(descriptor, 'wb') as destination:
                destination.write(result)
            os.chmod(temporary, os.stat(self._path).st_mode & 0o777)
            os.replace(temporary, self._path)
        except BaseException:
            if os.path.exists(temporary):
                os.unlink(temporary)
            raise
        self._dirty = False
