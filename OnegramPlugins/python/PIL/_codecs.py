import datetime
import struct
import zlib

import _onegram_imaging as native

from PIL import Image, ImagePalette
from onegram.native import native_image

EXTENSIONS = {'.png': 'PNG', '.apng': 'PNG', '.jpg': 'JPEG', '.jpeg': 'JPEG', '.jpe': 'JPEG', '.jfif': 'JPEG', '.gif': 'GIF', '.webp': 'WEBP',
              '.bmp': 'BMP', '.dib': 'BMP', '.tif': 'TIFF', '.tiff': 'TIFF', '.ico': 'ICO', '.pdf': 'PDF', '.ppm': 'PPM', '.pgm': 'PPM'}
MIME = {'PNG': 'image/png', 'JPEG': 'image/jpeg', 'GIF': 'image/gif', 'WEBP': 'image/webp', 'BMP': 'image/bmp', 'TIFF': 'image/tiff',
        'ICO': 'image/x-icon', 'PDF': 'application/pdf', 'PPM': 'image/x-portable-anymap'}
_FORMAT_BY_MIME = {'image/jpeg': 'JPEG', 'image/gif': 'GIF', 'image/bmp': 'BMP', 'image/x-icon': 'ICO', 'image/webp': 'WEBP', 'image/heif': 'HEIF',
                   'image/tiff': 'TIFF', 'image/png': 'PNG'}
_PNG_SIGNATURE = b'\x89PNG\r\n\x1a\n'
_IFD_POINTERS = (0x8769, 0x8825, 0xA005)
_TYPE_FORMATS = {1: 'B', 3: 'H', 4: 'I', 6: 'b', 8: 'h', 9: 'i', 11: 'f', 12: 'd'}
_TYPE_SIZES = {1: 1, 2: 1, 3: 2, 4: 4, 5: 8, 6: 1, 7: 1, 8: 2, 9: 4, 10: 8, 11: 4, 12: 8}


def parse_exif(data):
    data = bytes(data)
    if data[:6] == b'Exif\x00\x00':
        data = data[6:]
    if data[:4] not in (b'II*\x00', b'MM\x00*'):
        return {}, {}
    order = '<' if data[:2] == b'II' else '>'

    def directory(offset):
        values = {}
        if offset + 2 > len(data):
            return values
        for index in range(struct.unpack_from(order + 'H', data, offset)[0]):
            start = offset + 2 + index * 12
            if start + 12 > len(data):
                break
            tag, kind, count = struct.unpack_from(order + 'HHI', data, start)
            size = _TYPE_SIZES.get(kind, 0) * count
            if not size:
                continue
            position = start + 8 if size <= 4 else struct.unpack_from(order + 'I', data, start + 8)[0]
            if position + size > len(data):
                continue
            payload = data[position:position + size]
            if kind == 2:
                values[tag] = payload.split(b'\x00', 1)[0].decode('latin-1')
                continue
            if kind == 7:
                values[tag] = payload
                continue
            if kind in (5, 10):
                numbers = struct.unpack(order + ('I' if kind == 5 else 'i') * (count * 2), payload)
                items = tuple(numbers[position] / numbers[position + 1] if numbers[position + 1] else 0.0 for position in range(0, count * 2, 2))
            else:
                items = struct.unpack(order + _TYPE_FORMATS[kind] * count, payload)
            values[tag] = items[0] if len(items) == 1 else items
        return values

    main = directory(struct.unpack_from(order + 'I', data, 4)[0])
    nested = {tag: directory(main[tag]) for tag in _IFD_POINTERS if isinstance(main.get(tag), int)}
    if isinstance(nested.get(0x8769, {}).get(0xA005), int):
        nested[0xA005] = directory(nested[0x8769][0xA005])
    return main, nested


def _exif_entry(value):
    if isinstance(value, str):
        payload = value.encode('latin-1', 'replace') + b'\x00'
        return 2, len(payload), payload
    if isinstance(value, (bytes, bytearray)):
        return 7, len(value), bytes(value)
    items = tuple(value) if isinstance(value, (tuple, list)) else (value,)
    if all(isinstance(item, int) for item in items):
        if min(items) < 0:
            return 9, len(items), struct.pack('<%di' % len(items), *items)
        if max(items) < 65536:
            return 3, len(items), struct.pack('<%dH' % len(items), *items)
        return 4, len(items), struct.pack('<%dI' % len(items), *items)
    signed = min(items) < 0
    payload = b''.join(struct.pack('<ii' if signed else '<II', *float(item).as_integer_ratio()) if float(item).is_integer() else
                       struct.pack('<ii' if signed else '<II', round(float(item) * 10000), 10000) for item in items)
    return 10 if signed else 5, len(items), payload


def build_exif(values, nested):
    body = bytearray(b'II*\x00\x08\x00\x00\x00')

    def directory(items):
        start = len(body)
        entries = sorted(items.items())
        body.extend(bytes(2 + len(entries) * 12 + 4))
        struct.pack_into('<H', body, start, len(entries))
        for index, (tag, value) in enumerate(entries):
            position = start + 2 + index * 12
            if isinstance(value, dict):
                kind, count, payload = 4, 1, struct.pack('<I', directory(value))
            else:
                kind, count, payload = _exif_entry(value)
            struct.pack_into('<HHI', body, position, tag, kind, count)
            if len(payload) > 4:
                struct.pack_into('<I', body, position + 8, len(body))
                body.extend(payload + b'\x00' * (len(payload) & 1))
            else:
                body[position + 8:position + 8 + len(payload)] = payload
        return start

    items = {tag: value for tag, value in values.items() if tag not in _IFD_POINTERS}
    children = {tag: dict(content) for tag, content in nested.items() if content}
    interoperability = children.pop(0xA005, None)
    for tag in (0x8769, 0x8825):
        if tag in children:
            items[tag] = children[tag]
    if 0x8769 in children:
        children[0x8769].pop(0xA005, None)
        if interoperability:
            children[0x8769][0xA005] = interoperability
    if not items:
        return b''
    directory(items)
    return b'Exif\x00\x00' + bytes(body)


class ImageFile(Image.Image):
    def __init__(self, data, filename, format, mode, size, info=None):
        super().__init__()
        self.format = format
        self.format_description = format
        self.filename = filename
        self.info = dict(info or {})
        self._source = data
        self._pending = True
        self._mode = mode
        self._size = size
        if mode == 'P':
            self.palette = ImagePalette.ImagePalette()

    def get_format_mimetype(self):
        return MIME.get(self.format)

    def _decode(self):
        decoded = native_image.decode(self._source)
        if decoded is None:
            raise OSError('cannot decode %s image' % self.format)
        width, height, pixels, has_alpha, _mime = decoded
        rgba = native.alpha_scale(pixels, True) if has_alpha else pixels
        image = Image.Image._create('RGBA', (width, height), rgba)
        return image if self._mode == 'RGBA' else image.convert(self._mode)

    def load(self):
        if self._pending:
            result = self._decode()
            self._pending = False
            self._mode, self._size, self._data, self.palette = result._mode, result._size, result._data, result.palette
            if not getattr(self, 'is_animated', False):
                self._source = None
        return super().load()

    def verify(self):
        if self._pending and self._source is not None:
            self._check()

    def _check(self):
        return None


class PngImageFile(ImageFile):
    def __init__(self, data, filename):
        chunks = self._chunks(data)
        header = chunks[0][1]
        width, height, self._depth, self._color, _compression, _filter, self._interlace = struct.unpack('>IIBBBBB', header[:13])
        if not width or not height:
            raise ValueError('empty image')
        info = {}
        self._payload = b''.join(payload for kind, payload in chunks if kind == b'IDAT')
        self._entries = b''
        for kind, payload in chunks:
            if kind == b'PLTE':
                self._entries = payload
            elif kind == b'tRNS':
                if self._color == 3:
                    info['transparency'] = payload
                elif self._color == 0 and len(payload) >= 2:
                    info['transparency'] = struct.unpack('>H', payload[:2])[0]
                elif self._color == 2 and len(payload) >= 6:
                    info['transparency'] = struct.unpack('>HHH', payload[:6])
            elif kind == b'pHYs' and len(payload) >= 9 and payload[8] == 1:
                info['dpi'] = tuple(value * 0.0254 for value in struct.unpack('>II', payload[:8]))
            elif kind == b'gAMA' and len(payload) >= 4:
                info['gamma'] = struct.unpack('>I', payload[:4])[0] / 100000.0
            elif kind == b'tEXt' and b'\x00' in payload:
                key, value = payload.split(b'\x00', 1)
                info[key.decode('latin-1')] = value.decode('latin-1')
            elif kind == b'zTXt' and b'\x00' in payload:
                key, value = payload.split(b'\x00', 1)
                info[key.decode('latin-1')] = zlib.decompressobj().decompress(value[1:], 1 << 20).decode('latin-1')
            elif kind == b'iTXt' and payload.count(b'\x00') >= 4:
                key, rest = payload.split(b'\x00', 1)
                compressed = rest[:1] == b'\x01'
                _language, _translated, value = rest[2:].split(b'\x00', 2)
                info[key.decode('latin-1')] = (zlib.decompressobj().decompress(value, 1 << 20) if compressed else value).decode('utf-8', 'replace')
            elif kind == b'eXIf':
                info['exif'] = b'Exif\x00\x00' + payload
        self.text = {key: value for key, value in info.items() if isinstance(value, str)}
        mode = {0: '1' if self._depth == 1 else 'L', 2: 'RGB', 3: 'P', 4: 'LA', 6: 'RGBA'}[self._color]
        super().__init__(data, filename, 'PNG', mode, (width, height), info)

    @staticmethod
    def _chunks(data):
        chunks, offset = [], 8
        while offset + 12 <= len(data):
            length, kind = struct.unpack_from('>I4s', data, offset)
            payload = data[offset + 8:offset + 8 + length]
            if len(payload) != length:
                break
            chunks.append((kind, payload))
            offset += 12 + length
            if kind == b'IEND':
                break
        if not chunks or chunks[0][0] != b'IHDR' or len(chunks[0][1]) < 13:
            raise ValueError('broken PNG file')
        return chunks

    def _check(self):
        offset = 8
        while offset + 12 <= len(self._source):
            length, kind = struct.unpack_from('>I4s', self._source, offset)
            end = offset + 8 + length
            if end + 4 > len(self._source) or zlib.crc32(self._source[offset + 4:end]) & 0xffffffff != struct.unpack_from('>I', self._source, end)[0]:
                raise SyntaxError('broken PNG file (chunk %r)' % kind)
            offset = end + 4

    def _decode(self):
        if self._interlace or self._mode == 'P' and not self._entries:
            return super()._decode()
        width, height = self._size
        channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[self._color]
        stride = (width * channels * self._depth + 7) // 8
        expected = (stride + 1) * height
        if width * height > 64 * 1024 * 1024:
            raise Image.DecompressionBombError('Image size (%d pixels) exceeds limit' % (width * height))
        raw = zlib.decompressobj().decompress(self._payload, expected)
        if len(raw) < expected:
            raise OSError('image file is truncated')
        data = native.png_unfilter(raw, stride, height, max(1, channels * self._depth // 8))
        if self._depth == 16:
            data = data[0::2]
        elif self._depth < 8:
            per_byte, mask = 8 // self._depth, (1 << self._depth) - 1
            factor = 1 if self._color == 3 else 255 // mask
            table = [bytes(((value >> (8 - self._depth * (index + 1))) & mask) * factor for index in range(per_byte)) for value in range(256)]
            data = bytearray(b''.join(b''.join([table[value] for value in data[row * stride:(row + 1) * stride]])[:width] for row in range(height)))
        if isinstance(self.info.get('transparency'), int) and self._depth < 8:
            self.info['transparency'] *= 255 // ((1 << self._depth) - 1)
        elif self._depth == 16 and self._color in (0, 2) and 'transparency' in self.info:
            value = self.info['transparency']
            self.info['transparency'] = value >> 8 if isinstance(value, int) else tuple(item >> 8 for item in value)
        palette = ImagePalette.ImagePalette('RGB', self._entries) if self._mode == 'P' else None
        self._payload = None
        return Image.Image._create(self._mode, self._size, data, palette)


class GifImageFile(ImageFile):
    def __init__(self, data, filename):
        width, height, flags, background, _aspect = struct.unpack_from('<HHBBB', data, 6)
        offset = 13
        self._global = b''
        if flags & 0x80:
            size = 3 << ((flags & 7) + 1)
            self._global = data[offset:offset + size]
            offset += size
        info = {'version': data[:6], 'background': background}
        self._frames = []
        control = (0, 0, None)
        while offset < len(data):
            marker = data[offset]
            if marker == 0x3B:
                break
            if marker == 0x21 and offset + 2 < len(data):
                label = data[offset + 1]
                blocks, offset = self._blocks(data, offset + 2)
                if label == 0xF9 and blocks and len(blocks[0]) >= 4:
                    packed, delay, transparent = struct.unpack_from('<BHB', blocks[0])
                    control = (packed >> 2 & 7, delay * 10, transparent if packed & 1 else None)
                elif label == 0xFF and len(blocks) > 1 and blocks[0][:11] == b'NETSCAPE2.0' and len(blocks[1]) >= 3:
                    info['loop'] = struct.unpack_from('<H', blocks[1], 1)[0]
                elif label == 0xFE and blocks:
                    info['comment'] = b''.join(blocks)
                continue
            if marker != 0x2C or offset + 11 > len(data):
                break
            left, top, frame_width, frame_height, packed = struct.unpack_from('<HHHHB', data, offset + 1)
            offset += 10
            palette = self._global
            if packed & 0x80:
                size = 3 << ((packed & 7) + 1)
                palette = data[offset:offset + size]
                offset += size
            if offset >= len(data):
                break
            minimum = data[offset]
            start = offset + 1
            offset = self._skip(data, start)
            self._frames.append((left, top, frame_width, frame_height, bool(packed & 0x40), palette, minimum, start) + control)
            control = (0, 0, None)
        if not self._frames or not width or not height:
            raise ValueError('no frames in GIF')
        super().__init__(data, filename, 'GIF', 'P', (width, height), info)
        self.n_frames = len(self._frames)
        self.is_animated = self.n_frames > 1
        self._base_info = info
        self._frame = 0
        self._canvas = None
        self._restore = None
        self._rendered = -1
        self._describe()

    @staticmethod
    def _skip(data, offset):
        while offset < len(data) and data[offset]:
            offset += data[offset] + 1
        return offset + 1

    @staticmethod
    def _blocks(data, offset):
        blocks = []
        while offset < len(data) and data[offset]:
            blocks.append(data[offset + 1:offset + 1 + data[offset]])
            offset += data[offset] + 1
        return blocks, offset + 1

    def _describe(self):
        disposal, delay, transparent = self._frames[self._frame][8:]
        self.info = dict(self._base_info, duration=delay)
        self.disposal_method = disposal
        if transparent is not None and self._frame == 0:
            self.info['transparency'] = transparent

    def _indices(self, frame):
        left, top, width, height, interlaced, _palette, minimum, start = frame[:8]
        blocks, _end = self._blocks(self._source, start)
        data = native.lzw_decode(b''.join(blocks), minimum, width * height)
        if interlaced:
            order = [row for first, step in ((0, 8), (4, 8), (2, 4), (1, 2)) for row in range(first, height, step)]
            rows = bytearray(len(data))
            for source, target in enumerate(order):
                rows[target * width:(target + 1) * width] = data[source * width:(source + 1) * width]
            data = rows
        return data

    def _layer(self, frame, indices):
        info = {} if frame[10] is None else {'transparency': frame[10]}
        return Image.Image._create('P', (frame[2], frame[3]), indices, ImagePalette.ImagePalette('RGB', frame[5]), info).convert('RGBA')

    def _decode(self):
        if self._rendered >= self._frame:
            self._canvas, self._restore, self._rendered = None, None, -1
        if self._canvas is None:
            self._canvas = Image.new('RGBA', struct.unpack_from('<HH', self._source, 6))
        for number in range(self._rendered + 1, self._frame + 1):
            if number:
                previous = self._frames[number - 1]
                if previous[8] == 2:
                    self._canvas.paste((0, 0, 0, 0), (previous[0], previous[1], previous[0] + previous[2], previous[1] + previous[3]))
                elif previous[8] == 3 and self._restore is not None:
                    self._canvas = self._restore
            frame = self._frames[number]
            self._restore = self._canvas.copy() if frame[8] == 3 else None
            indices = self._indices(frame)
            layer = self._layer(frame, indices)
            self._canvas.paste(layer, (frame[0], frame[1]), layer)
            self._rendered = number
            if number == 0 and self._frame == 0 and (frame[0], frame[1], frame[2], frame[3]) == (0, 0) + self._canvas.size:
                return Image.Image._create('P', self._canvas.size, indices, ImagePalette.ImagePalette('RGB', frame[5]))
        opaque = self._canvas.getchannel('A').getextrema()[0] == 255
        return self._canvas.convert('RGB') if opaque else self._canvas.copy()

    def tell(self):
        return self._frame

    def seek(self, frame):
        if frame == self._frame:
            return
        if not 0 <= frame < self.n_frames:
            raise EOFError('no more images in GIF file')
        self._frame = frame
        self._mode = 'P' if frame == 0 else 'RGB'
        self._pending = True
        self._describe()

    @property
    def mode(self):
        if self._pending and self._frame:
            self.load()
        return self._mode


class JpegImageFile(ImageFile):
    def __init__(self, data, filename):
        info, size, components, offset = {}, None, 3, 2
        while offset + 4 <= len(data):
            if data[offset] != 0xFF:
                break
            marker = data[offset + 1]
            if marker == 0xFF or 0xD0 <= marker <= 0xD8 or marker == 0x01:
                offset += 1 if marker == 0xFF else 2
                continue
            if marker == 0xDA or marker == 0xD9:
                break
            length = struct.unpack_from('>H', data, offset + 2)[0]
            payload = data[offset + 4:offset + 2 + length]
            if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC) and len(payload) >= 6:
                height, width, components = struct.unpack_from('>HHB', payload, 1)
                size = width, height
                if marker in (0xC2, 0xC6, 0xCA, 0xCE):
                    info['progressive'] = 1
            elif marker == 0xE0 and payload[:5] == b'JFIF\x00' and len(payload) >= 12:
                info['jfif'] = struct.unpack_from('>H', payload, 5)[0]
                info['jfif_unit'], horizontal, vertical = struct.unpack_from('>BHH', payload, 7)
                info['jfif_density'] = horizontal, vertical
                if info['jfif_unit'] == 1:
                    info['dpi'] = horizontal, vertical
            elif marker == 0xE1 and payload[:6] == b'Exif\x00\x00':
                info.setdefault('exif', payload)
            elif marker == 0xE2 and payload[:12] == b'ICC_PROFILE\x00':
                info['icc_profile'] = info.get('icc_profile', b'') + payload[14:]
            elif marker == 0xFE:
                info['comment'] = payload
            offset += 2 + length
        if size is None or not all(size):
            raise ValueError('no frame header in JPEG')
        super().__init__(data, filename, 'JPEG', {1: 'L', 3: 'RGB', 4: 'CMYK'}.get(components, 'RGB'), size, info)

    def _getexif(self):
        exif = self.getexif()
        if not exif:
            return None
        return {**dict(exif), **exif.get_ifd(0x8769)}


def identify(data, filename):
    data = bytes(data)
    try:
        if data[:8] == _PNG_SIGNATURE:
            return PngImageFile(data, filename)
        if data[:6] in (b'GIF87a', b'GIF89a'):
            return GifImageFile(data, filename)
        if data[:3] == b'\xff\xd8\xff':
            return JpegImageFile(data, filename)
    except (ValueError, KeyError, struct.error, zlib.error):
        return None
    probed = native_image.probe(data)
    if probed is None:
        return None
    width, height, mime = probed
    format = _FORMAT_BY_MIME.get(mime)
    if format is None:
        return None
    mode = 'RGBA' if format in ('WEBP', 'ICO', 'TIFF', 'HEIF') else 'RGB'
    if format == 'WEBP' and not native_image.has_webp_alpha(data):
        mode = 'RGB'
    return ImageFile(data, filename, format, mode, (width, height))


def _exif_bytes(value):
    return value.tobytes() if isinstance(value, Image.Exif) else bytes(value or b'')


def _chunk(kind, payload):
    return struct.pack('>I', len(payload)) + kind + payload + struct.pack('>I', zlib.crc32(kind + payload) & 0xffffffff)


def _png(image, params):
    mode = image.mode
    if mode not in ('1', 'L', 'LA', 'P', 'RGB', 'RGBA'):
        raise OSError('cannot write mode %s as PNG' % mode)
    color = {'1': 0, 'L': 0, 'RGB': 2, 'P': 3, 'LA': 4, 'RGBA': 6}[mode]
    channels = len(image.getbands())
    parts = [_PNG_SIGNATURE, _chunk(b'IHDR', struct.pack('>IIBBBBB', image.width, image.height, 8, color, 0, 0, 0))]
    transparency = params.get('transparency', image.info.get('transparency'))
    if mode == 'P':
        parts.append(_chunk(b'PLTE', image.palette.entries('RGB')[:768] or b'\x00\x00\x00'))
        if isinstance(transparency, int):
            transparency = b'\xff' * transparency + b'\x00'
        if transparency is None and image.palette.mode == 'RGBA':
            transparency = image.palette.entries('RGBA')[3::4]
        if transparency:
            count = max(1, len(image.palette.entries('RGB')) // 3)
            parts.append(_chunk(b'tRNS', bytes(transparency)[:count]))
    elif isinstance(transparency, int) and mode in ('1', 'L'):
        parts.append(_chunk(b'tRNS', struct.pack('>H', transparency)))
    elif isinstance(transparency, tuple) and mode == 'RGB':
        parts.append(_chunk(b'tRNS', struct.pack('>HHH', *transparency[:3])))
    if params.get('dpi'):
        parts.append(_chunk(b'pHYs', struct.pack('>IIB', *(int(value / 0.0254 + 0.5) for value in params['dpi'][:2]), 1)))
    exif = _exif_bytes(params.get('exif'))
    if exif:
        parts.append(_chunk(b'eXIf', exif[6:] if exif[:6] == b'Exif\x00\x00' else exif))
    for kind, payload in getattr(params.get('pnginfo'), 'chunks', ()):
        parts.append(_chunk(kind, payload))
    if mode == 'P':
        stride = image.width
        rows = b''.join(b'\x00' + bytes(image._data[row * stride:(row + 1) * stride]) for row in range(image.height))
    else:
        rows = native.png_filter(image._data, channels, image.width, image.height)
    level = 9 if params.get('optimize') else params.get('compress_level', 6)
    parts.append(_chunk(b'IDAT', zlib.compress(bytes(rows), level)))
    parts.append(_chunk(b'IEND', b''))
    return b''.join(parts)


def _quality(params, default):
    value = params.get('quality', default)
    if isinstance(value, str):
        value = {'web_low': 75, 'web_medium': 75, 'web_high': 75, 'web_very_high': 75, 'web_maximum': 95, 'low': 50, 'medium': 75, 'high': 90, 'maximum': 95}.get(value, default)
    return default if value in (-1, 0, None) else max(1, min(100, int(value)))


def _jpeg(image, params):
    if image.mode not in ('1', 'L', 'RGB', 'RGBX', 'CMYK', 'YCbCr'):
        raise OSError('cannot write mode %s as JPEG' % image.mode)
    data = native_image.encode_jpeg(image.convert('RGBA')._data, image.width, image.height, _quality(params, 75))
    if data is None:
        raise OSError('encoder jpeg not available')
    exif = _exif_bytes(params.get('exif'))
    if exif:
        if exif[:6] != b'Exif\x00\x00':
            exif = b'Exif\x00\x00' + exif
        if len(exif) > 65533:
            raise ValueError('EXIF data is too long')
        data = data[:2] + b'\xff\xe1' + struct.pack('>H', len(exif) + 2) + exif + data[2:]
    return data


def _webp(image, params):
    rgba = image.convert('RGBA')
    data = native_image.encode_webp(rgba._data, image.width, image.height, _quality(params, 80), bool(params.get('lossless')))
    if data is None:
        raise OSError('cannot write WebP image')
    return data


def _bmp(image, params):
    if image.mode not in ('1', 'L', 'P', 'RGB', 'RGBA'):
        raise OSError('cannot write mode %s as BMP' % image.mode)
    channels = 4 if image.mode == 'RGBA' else 3
    source = image if image.mode in ('RGB', 'RGBA') else image.convert('RGB')
    packed = source.tobytes('raw', 'BGRA' if channels == 4 else 'BGR')
    stride = image.width * channels
    padding = b'\x00' * (-stride % 4)
    rows = b''.join(packed[row * stride:(row + 1) * stride] + padding for row in range(image.height - 1, -1, -1))
    resolution = int((params.get('dpi') or (96, 96))[0] * 39.3701 + 0.5)
    header = struct.pack('<IiiHHIIiiII', 40, image.width, image.height, 1, channels * 8, 0, len(rows), resolution, resolution, 0, 0)
    return b'BM' + struct.pack('<IHHI', 54 + len(rows), 0, 0, 54) + header + rows


def _ico(image, params):
    limit = min(256, max(image.size))
    sizes = params.get('sizes') or [(side, side) for side in (16, 24, 32, 48, 64, 128, 256) if side <= limit] or [(16, 16)]
    entries, payloads = [], []
    offset = 6 + 16 * len(sizes)
    for width, height in sizes:
        frame = image.convert('RGBA')
        frame.thumbnail((width, height), Image.Resampling.LANCZOS)
        payload = _png(frame, {})
        entries.append(struct.pack('<BBBBHHII', frame.width & 255, frame.height & 255, 0, 0, 1, 32, len(payload), offset))
        payloads.append(payload)
        offset += len(payload)
    return struct.pack('<HHH', 0, 1, len(sizes)) + b''.join(entries) + b''.join(payloads)


def _tiff(image, params):
    if image.mode not in ('1', 'L', 'LA', 'P', 'RGB', 'RGBA'):
        raise OSError('cannot write mode %s as TIFF' % image.mode)
    source = image.convert('RGBA' if image.has_transparency_data else 'RGB') if image.mode in ('P', 'LA', '1') else image
    channels = len(source.getbands())
    data = bytes(source._data)
    resolution = params.get('dpi') or (72, 72)
    entries = [(256, 4, 1, image.width), (257, 4, 1, image.height), (258, 3, channels, None), (259, 3, 1, 1), (262, 3, 1, 1 if channels == 1 else 2),
               (273, 4, 1, 8), (277, 3, 1, channels), (278, 4, 1, image.height), (279, 4, 1, len(data)), (282, 5, 1, None), (283, 5, 1, None), (296, 3, 1, 2)]
    if channels == 4:
        entries.append((338, 3, 1, 2))
    padding = b'\x00' * (len(data) & 1)
    start = 8 + len(data) + len(padding)
    extra_start = start + 2 + 12 * len(entries) + 4
    extra = bytearray()
    directory = bytearray(struct.pack('<H', len(entries)))
    for tag, kind, count, value in entries:
        if tag == 258:
            payload = struct.pack('<%dH' % count, *([8] * count))
        elif kind == 5:
            payload = struct.pack('<II', int(resolution[tag - 282] * 100), 100)
        else:
            payload = struct.pack('<H' if kind == 3 else '<I', value)
        directory += struct.pack('<HHI', tag, kind, count)
        if len(payload) > 4:
            directory += struct.pack('<I', extra_start + len(extra))
            extra += payload
        else:
            directory += payload.ljust(4, b'\x00')
    return b'II*\x00' + struct.pack('<I', start) + data + padding + bytes(directory) + struct.pack('<I', 0) + bytes(extra)


def _ppm(image, params):
    source = image if image.mode in ('L', 'RGB') else image.convert('L' if image.mode == '1' else 'RGB')
    return b'%s\n%d %d\n255\n' % (b'P5' if source.mode == 'L' else b'P6', image.width, image.height) + bytes(source._data)


def _gif_frame(image, transparency):
    if image.mode == 'P':
        entries = image.palette.entries('RGB')
        if transparency is None:
            transparency = image.info.get('transparency')
        if transparency is None and image.palette.mode == 'RGBA':
            alpha = image.palette.entries('RGBA')[3::4]
            transparency = next((index for index, value in enumerate(alpha) if value < 128), None)
        if isinstance(transparency, (bytes, bytearray)):
            transparency = next((index for index, value in enumerate(transparency) if value < 128), None)
        return image._data, entries, transparency
    if image.mode in ('1', 'L'):
        return image._data, bytes(value for value in range(256) for _ in range(3)), transparency
    if image.has_transparency_data:
        rgba = image.convert('RGBA')
        coverage = rgba.getchannel('A')
        if coverage.getextrema()[0] < 128:
            quantized = rgba.convert('RGB').quantize(255)
            entries = quantized.palette.entries('RGB')
            index = len(entries) // 3
            hidden = coverage.point([255 if value < 128 else 0 for value in range(256)])
            quantized.paste(index, None, hidden)
            return quantized._data, entries + b'\x00\x00\x00', index
    quantized = image.convert('RGB').quantize(256)
    return quantized._data, quantized.palette.entries('RGB'), transparency


def _option(value, index):
    return value[index] if isinstance(value, (list, tuple)) else value


def _gif(image, params):
    frames = [image]
    if params.get('save_all'):
        from PIL import ImageSequence
        frames = []
        for source in [image] + list(params.get('append_images') or ()):
            position = source.tell()
            for frame in ImageSequence.Iterator(source):
                copied = frame.copy()
                copied.info.setdefault('duration', source.info.get('duration', 0))
                frames.append(copied)
            source.seek(position)
    output = [b'GIF89a', struct.pack('<HHBBB', image.width, image.height, 0x70, 0, 0)]
    loop = params.get('loop', image.info.get('loop'))
    if loop is not None and len(frames) > 1 or 'loop' in params and params['loop'] is not None:
        output.append(b'\x21\xff\x0bNETSCAPE2.0\x03\x01' + struct.pack('<H', int(loop)) + b'\x00')
    comment = params.get('comment', image.info.get('comment'))
    if comment:
        comment = comment.encode() if isinstance(comment, str) else comment
        output.append(b'\x21\xfe' + b''.join(bytes((len(comment[index:index + 255]),)) + comment[index:index + 255] for index in range(0, len(comment), 255)) + b'\x00')
    for index, frame in enumerate(frames):
        frame.load()
        data, entries, transparency = _gif_frame(frame, params.get('transparency'))
        duration = _option(params['duration'], index) if params.get('duration') is not None else frame.info.get('duration', 0)
        disposal = _option(params.get('disposal'), index)
        if disposal is None:
            disposal = 2 if transparency is not None and len(frames) > 1 else 0
        bits = max(1, (max(2, len(entries) // 3) - 1).bit_length())
        packed = (int(disposal) & 7) << 2 | (1 if transparency is not None else 0)
        output.append(b'\x21\xf9\x04' + struct.pack('<BHB', packed, max(0, min(65535, int(duration) // 10)), transparency or 0) + b'\x00')
        output.append(b'\x2c' + struct.pack('<HHHHB', 0, 0, frame.width, frame.height, 0x80 | bits - 1) + entries.ljust(3 << bits, b'\x00'))
        minimum = max(2, bits)
        compressed = native.lzw_encode(data, minimum)
        output.append(bytes((minimum,)))
        output.extend(bytes((len(compressed[start:start + 255]),)) + compressed[start:start + 255] for start in range(0, len(compressed), 255))
        output.append(b'\x00')
    output.append(b'\x3b')
    return b''.join(output)


def _pdf(image, params):
    pages = [image] + list(params.get('append_images') or ()) if params.get('save_all') else [image]
    resolution = float(params.get('resolution', 72.0))
    objects = [b'<< /Type /Catalog /Pages 2 0 R >>', b'']
    kids = []
    for page in pages:
        page.load()
        if page.mode in ('RGBA', 'LA', 'PA'):
            raise ValueError('cannot save mode %s' % page.mode)
        source = page if page.mode in ('L', 'RGB') else page.convert('L' if page.mode == '1' else 'RGB')
        width, height = page.width * 72.0 / resolution, page.height * 72.0 / resolution
        pixels = zlib.compress(bytes(source._data))
        first = len(objects) + 1
        space = b'/DeviceGray' if source.mode == 'L' else b'/DeviceRGB'
        content = b'q %.4f 0 0 %.4f 0 0 cm /image Do Q' % (width, height)
        objects.append(b'<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace %s /BitsPerComponent 8 /Filter /FlateDecode /Length %d >>\nstream\n'
                       % (page.width, page.height, space, len(pixels)) + pixels + b'\nendstream')
        objects.append(b'<< /Length %d >>\nstream\n' % len(content) + content + b'\nendstream')
        objects.append(b'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.4f %.4f] /Resources << /XObject << /image %d 0 R >> >> /Contents %d 0 R >>'
                       % (width, height, first, first + 1))
        kids.append(first + 2)
    objects[1] = b'<< /Type /Pages /Count %d /Kids [%s] >>' % (len(kids), b' '.join(b'%d 0 R' % number for number in kids))
    title = str(params.get('title') or '')
    objects.append(b'<< /Title <%s> /CreationDate (D:%s) >>' % ((b'\xfe\xff' + title.encode('utf-16-be')).hex().encode(), datetime.datetime.now().strftime('%Y%m%d%H%M%S').encode()))
    output = bytearray(b'%PDF-1.4\n%\xe2\xe3\xcf\xd3\n')
    offsets = []
    for number, body in enumerate(objects, 1):
        offsets.append(len(output))
        output += b'%d 0 obj\n' % number + body + b'\nendobj\n'
    table = len(output)
    output += b'xref\n0 %d\n0000000000 65535 f \n' % (len(objects) + 1) + b''.join(b'%010d 00000 n \n' % offset for offset in offsets)
    output += b'trailer\n<< /Size %d /Root 1 0 R /Info %d 0 R >>\nstartxref\n%d\n%%%%EOF\n' % (len(objects) + 1, len(objects), table)
    return bytes(output)


_ENCODERS = {'PNG': _png, 'JPEG': _jpeg, 'JPG': _jpeg, 'GIF': _gif, 'WEBP': _webp, 'BMP': _bmp, 'DIB': _bmp, 'ICO': _ico, 'TIFF': _tiff, 'PPM': _ppm, 'PDF': _pdf}


def encode(image, format, params):
    encoder = _ENCODERS.get(format)
    if encoder is None:
        raise KeyError(format)
    if not image.width or not image.height:
        raise ValueError('cannot write empty image as %s' % format)
    return encoder(image, params)
