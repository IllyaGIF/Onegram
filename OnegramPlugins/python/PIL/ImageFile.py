from PIL._codecs import ImageFile, identify

LOAD_TRUNCATED_IMAGES = False
MAXBLOCK = 65536
SAFEBLOCK = 1024 * 1024


class Parser:
    def __init__(self):
        self._data = bytearray()
        self.image = None

    def reset(self):
        self.__init__()

    def feed(self, data):
        self._data += data
        if self.image is None:
            self.image = identify(bytes(self._data), '')

    def close(self):
        image = identify(bytes(self._data), '')
        if image is None:
            raise OSError('cannot parse this image')
        image.load()
        self.image = image
        return image
