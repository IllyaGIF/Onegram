import zlib

from PIL._codecs import PngImageFile

__all__ = ('PngImageFile', 'PngInfo')


class PngInfo:
    def __init__(self):
        self.chunks = []

    def add(self, cid, data, after_idat=False):
        self.chunks.append((cid, bytes(data)))

    def add_text(self, key, value, zip=False):
        name = key.encode('latin-1', 'strict') if isinstance(key, str) else key
        try:
            payload = value if isinstance(value, bytes) else value.encode('latin-1', 'strict')
        except UnicodeError:
            self.add_itxt(key, value, zip=zip)
            return
        if zip:
            self.add(b'zTXt', name + b'\x00\x00' + zlib.compress(payload))
        else:
            self.add(b'tEXt', name + b'\x00' + payload)

    def add_itxt(self, key, value, lang='', tkey='', zip=False):
        payload = value.encode('utf-8')
        self.add(b'iTXt', key.encode('latin-1') + b'\x00' + (b'\x01\x00' if zip else b'\x00\x00') + lang.encode('utf-8') + b'\x00' + tkey.encode('utf-8') + b'\x00' +
                 (zlib.compress(payload) if zip else payload))
