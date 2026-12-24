import builtins
import collections
import collections.abc
import enum
import io
import math
import os

import _onegram_imaging as native

from PIL import ImageColor, ImagePalette, UnidentifiedImageError, __version__


class DecompressionBombWarning(RuntimeWarning):
    pass


class DecompressionBombError(Exception):
    pass


class Transpose(enum.IntEnum):
    FLIP_LEFT_RIGHT = 0
    FLIP_TOP_BOTTOM = 1
    ROTATE_90 = 2
    ROTATE_180 = 3
    ROTATE_270 = 4
    TRANSPOSE = 5
    TRANSVERSE = 6


class Transform(enum.IntEnum):
    AFFINE = 0
    EXTENT = 1
    PERSPECTIVE = 2
    QUAD = 3
    MESH = 4


class Resampling(enum.IntEnum):
    NEAREST = 0
    BOX = 4
    BILINEAR = 2
    HAMMING = 5
    BICUBIC = 3
    LANCZOS = 1


class Dither(enum.IntEnum):
    NONE = 0
    ORDERED = 1
    RASTERIZE = 2
    FLOYDSTEINBERG = 3


class Palette(enum.IntEnum):
    WEB = 0
    ADAPTIVE = 1


class Quantize(enum.IntEnum):
    MEDIANCUT = 0
    MAXCOVERAGE = 1
    FASTOCTREE = 2
    LIBIMAGEQUANT = 3


for _group in (Transpose, Transform, Resampling, Dither, Palette, Quantize):
    for _member in _group:
        globals()[_member.name] = _member
ANTIALIAS = Resampling.LANCZOS
LINEAR = Resampling.BILINEAR
CUBIC = Resampling.BICUBIC
MAX_IMAGE_PIXELS = 1024 * 1024 * 1024 // 4 // 3
_BANDS = {'1': ('1',), 'L': ('L',), 'P': ('P',), 'LA': ('L', 'A'), 'PA': ('P', 'A'), 'RGB': ('R', 'G', 'B'), 'RGBA': ('R', 'G', 'B', 'A'),
          'RGBX': ('R', 'G', 'B', 'X'), 'CMYK': ('C', 'M', 'Y', 'K'), 'YCbCr': ('Y', 'Cb', 'Cr'), 'HSV': ('H', 'S', 'V')}
MODES = sorted(_BANDS)
_FILTERS = {Resampling.NEAREST: native.NEAREST, Resampling.BOX: native.BOX, Resampling.BILINEAR: native.BILINEAR,
            Resampling.HAMMING: native.HAMMING, Resampling.BICUBIC: native.BICUBIC, Resampling.LANCZOS: native.LANCZOS}
_WEB_LEVELS = (0, 51, 102, 153, 204, 255)
_WEB_PALETTE = bytes(value for blue in _WEB_LEVELS for green in _WEB_LEVELS for red in _WEB_LEVELS for value in (red, green, blue))
_GRAY_PALETTE = bytes(value for value in range(256) for _ in range(3))
_THRESHOLD = bytes(255 if value >= 128 else 0 for value in range(256))
_BINARY = bytes(255 if value else 0 for value in range(256))
_INVERSE = bytes(range(255, -1, -1))


def isImageType(value):
    return isinstance(value, Image)


def getmodebands(mode):
    return len(_BANDS[mode])


def getmodebandnames(mode):
    return _BANDS[mode]


def getmodebase(mode):
    return 'L' if mode in ('1', 'L', 'LA') else 'RGB'


def _check_size(size):
    if not isinstance(size, (list, tuple)) or len(size) != 2:
        raise ValueError('Size must be a sequence of length 2')
    width, height = (int(value) for value in size)
    if width < 0 or height < 0:
        raise ValueError('Width and height must be >= 0')
    return width, height


def _interleave(bands):
    if len(bands) == 1:
        return bytearray(bands[0])
    result = bytearray(len(bands[0]) * len(bands))
    for index, band in enumerate(bands):
        result[index::len(bands)] = band
    return result


def _multiply(first, second):
    return native.chop(native.MULTIPLY, first, second, 1.0, 0)


class PixelAccess:
    def __init__(self, image):
        self._image = image
        self._data = image._data
        self._channels = image._channels
        self._size = image.size

    def _offset(self, xy):
        x, y = int(xy[0]), int(xy[1])
        width, height = self._size
        x += width if x < 0 else 0
        y += height if y < 0 else 0
        if not (0 <= x < width and 0 <= y < height):
            raise IndexError('image index out of range')
        return (y * width + x) * self._channels

    def __getitem__(self, xy):
        offset = self._offset(xy)
        return self._data[offset] if self._channels == 1 else tuple(self._data[offset:offset + self._channels])

    def __setitem__(self, xy, color):
        offset = self._offset(xy)
        self._data[offset:offset + self._channels] = self._image._ink(color)

    getpixel = __getitem__
    putpixel = __setitem__


class Exif(collections.abc.MutableMapping):
    endian = '<'

    def __init__(self, values=None):
        self._data = {}
        self._ifds = {}
        if values is not None:
            self._data.update(values)
            self._ifds.update({key: dict(items) for key, items in getattr(values, '_ifds', {}).items()})

    def load(self, data):
        from PIL import _codecs
        self._data, self._ifds = _codecs.parse_exif(data) if data else ({}, {})

    def tobytes(self, offset=8):
        from PIL import _codecs
        return _codecs.build_exif(self._data, self._ifds)

    def get_ifd(self, tag):
        return self._ifds.setdefault(int(tag), {})

    def __getitem__(self, tag):
        return self._data[tag]

    def __setitem__(self, tag, value):
        self._data[tag] = value

    def __delitem__(self, tag):
        del self._data[tag]

    def __iter__(self):
        return iter(self._data)

    def __len__(self):
        return len(self._data)

    def __str__(self):
        return str(self._data)


class Image:
    format = None
    format_description = None
    _close_exclusive_fp_after_loading = True

    def __init__(self):
        self._mode = ''
        self._size = (0, 0)
        self._data = bytearray()
        self.palette = None
        self.info = {}
        self.readonly = 0
        self._exif = None

    @classmethod
    def _create(cls, mode, size, data, palette=None, info=None):
        image = Image()
        image._mode = mode
        image._size = (int(size[0]), int(size[1]))
        image._data = data if isinstance(data, bytearray) else bytearray(data)
        image.palette = palette
        image.info = dict(info or {})
        if palette is None and mode in ('P', 'PA'):
            image.palette = ImagePalette.ImagePalette()
        return image

    def _derive(self, data, mode=None, size=None, palette=None):
        self.load()
        mode = mode or self._mode
        if palette is None and mode in ('P', 'PA') and self.palette is not None:
            palette = self.palette.copy()
        return Image._create(mode, size or self._size, data, palette, self.info)

    def _adopt(self, other):
        self._mode, self._size, self._data, self.palette = other._mode, other._size, other._data, other.palette

    @property
    def mode(self):
        return self._mode

    @property
    def size(self):
        return self._size

    @property
    def width(self):
        return self._size[0]

    @property
    def height(self):
        return self._size[1]

    @property
    def _channels(self):
        return len(_BANDS[self._mode])

    @property
    def im(self):
        self.load()
        return self

    @property
    def has_transparency_data(self):
        return self._mode in ('LA', 'PA', 'RGBA') or 'transparency' in self.info or (
            self._mode == 'P' and self.palette is not None and self.palette.mode.endswith('A'))

    def _require_continuous(self):
        self.load()
        if self._mode in ('P', 'PA', '1'):
            raise ValueError('cannot filter palette images' if self._mode != '1' else 'image has wrong mode')

    def _ink(self, color):
        channels = self._channels
        if isinstance(color, str):
            color = ImageColor.getcolor(color, 'RGB' if self._mode == 'P' else self._mode)
        if self._mode == 'P' and isinstance(color, (list, tuple)) and len(color) > 1:
            color = self.palette.getcolor(tuple(int(value) for value in color))
        if isinstance(color, (int, float)):
            value = int(color)
            if channels == 1:
                if self._mode == '1':
                    return b'\xff' if value else b'\x00'
                return bytes((max(0, min(255, value)),))
            return bytes((value >> (index * 8)) & 255 for index in range(channels))
        values = [max(0, min(255, int(value))) for value in color]
        if len(values) == channels:
            return bytes(values)
        if channels == 4 and len(values) == 3:
            return bytes(values + [255])
        if channels == 3 and len(values) == 4:
            return bytes(values[:3])
        if channels == 2 and len(values) == 1:
            return bytes(values + [255])
        if channels == 2 and len(values) in (3, 4):
            gray = (values[0] * 19595 + values[1] * 38470 + values[2] * 7471 + 0x8000) >> 16
            return bytes((gray, values[3] if len(values) == 4 else 255))
        raise TypeError('color must be int or tuple of %d values' % channels)

    def __enter__(self):
        return self

    def __exit__(self, *_error):
        self.close()

    def close(self):
        return None

    def __copy__(self):
        return self.copy()

    def __eq__(self, other):
        if not isinstance(other, Image):
            return NotImplemented
        self.load()
        other.load()
        return (self._mode, self._size, self._data, self.info) == (other._mode, other._size, other._data, other.info) and self.getpalette() == other.getpalette()

    __hash__ = None

    def __repr__(self):
        return '<%s.%s image mode=%s size=%dx%d at 0x%X>' % (type(self).__module__, type(self).__name__, self._mode, self.width, self.height, id(self))

    def _repr_png_(self):
        output = io.BytesIO()
        self.save(output, 'PNG')
        return output.getvalue()

    @property
    def __array_interface__(self):
        self.load()
        shape = (self.height, self.width) if self._channels == 1 else (self.height, self.width, self._channels)
        return {'shape': shape, 'typestr': '|b1' if self._mode == '1' else '|u1', 'version': 3, 'data': self.tobytes()}

    def __getstate__(self):
        self.load()
        return [self.info, self._mode, self._size, self.getpalette(), bytes(self._data)]

    def __setstate__(self, state):
        Image.__init__(self)
        self.info, self._mode, self._size, palette, data = state
        self._data = bytearray(data)
        if self._mode in ('P', 'PA'):
            self.palette = ImagePalette.ImagePalette('RGB', bytes(palette or ()))

    def load(self):
        return PixelAccess(self)

    def verify(self):
        return None

    def copy(self):
        self.load()
        result = self._derive(bytearray(self._data))
        result._exif = Exif(self._exif) if self._exif is not None else None
        return result

    def tell(self):
        return 0

    def seek(self, frame):
        if frame != 0:
            raise EOFError('no more images in file')

    def draft(self, mode, size):
        return None

    def getbands(self):
        return _BANDS[self._mode]

    def getexif(self):
        if self._exif is None:
            self._exif = Exif()
            self._exif.load(self.info.get('exif'))
        return self._exif

    def tobytes(self, encoder_name='raw', *arguments):
        self.load()
        if encoder_name != 'raw':
            raise OSError('encoder %s not available' % encoder_name)
        rawmode = arguments[0] if arguments else self._mode
        if isinstance(rawmode, tuple):
            rawmode = rawmode[0]
        if self._mode == '1' and rawmode == '1':
            stride = (self.width + 7) // 8
            output = bytearray()
            for row in range(self.height):
                bits = ''.join('1' if value else '0' for value in self._data[row * self.width:(row + 1) * self.width])
                output += int(bits.ljust(stride * 8, '0') or '0', 2).to_bytes(stride, 'big')
            return bytes(output)
        if rawmode == self._mode:
            return bytes(self._data)
        return bytes(_to_raw(self, rawmode))

    def frombytes(self, data, decoder_name='raw', *arguments):
        self.load()
        source = frombytes(self._mode, self._size, data, decoder_name, *arguments)
        self._data[:] = source._data

    def split(self):
        self.load()
        channels = self._channels
        if channels == 1:
            return (self.copy(),)
        return tuple(Image._create('L', self._size, self._data[index::channels], None, self.info) for index in range(channels))

    def getchannel(self, channel):
        self.load()
        if isinstance(channel, str):
            if channel not in self.getbands():
                raise ValueError('The image has no channel "%s"' % channel)
            channel = self.getbands().index(channel)
        if not 0 <= channel < self._channels:
            raise ValueError('band index out of range')
        return Image._create('L', self._size, self._data[channel::self._channels], None, self.info)

    def _alpha_band(self):
        if self._mode in ('RGBA', 'LA', 'PA'):
            return self._data[self._channels - 1::self._channels]
        return None

    def _transparent_rgba(self):
        count = self.width * self.height
        transparency = self.info.get('transparency')
        if self._mode == 'P':
            table = bytearray(self.palette.entries('RGBA').ljust(1024, b'\x00'))
            known = len(self.palette.palette) // len(self.palette.mode)
            for index in range(known, 256):
                table[index * 4 + 3] = 255
            if isinstance(transparency, (bytes, bytearray)):
                for index, alpha in enumerate(transparency[:256]):
                    table[index * 4 + 3] = alpha
            elif isinstance(transparency, int) and 0 <= transparency < 256:
                table[transparency * 4 + 3] = 0
            return native.apply_palette(self._data, bytes(table), 4)
        if self._mode == 'PA':
            rgb = native.apply_palette(self._data[0::2], self.palette.entries('RGB').ljust(768, b'\x00'), 3)
            return _interleave([rgb[0::3], rgb[1::3], rgb[2::3], self._data[1::2]])
        if self._mode in ('1', 'L', 'LA'):
            gray = self._data[0::self._channels]
            alpha = self._data[1::2] if self._mode == 'LA' else bytearray(b'\xff') * count
            if self._mode != 'LA' and isinstance(transparency, int):
                alpha = gray.translate(bytes(0 if value == transparency else 255 for value in range(256)))
            return _interleave([gray, gray, gray, alpha])
        rgb = self if self._mode == 'RGB' else self.convert('RGB')
        alpha = bytearray(b'\xff') * count
        if isinstance(transparency, (tuple, list)) and self._mode == 'RGB':
            bands = [rgb._data[index::3].translate(bytes(0 if value == transparency[index] else 255 for value in range(256))) for index in range(3)]
            alpha = native.chop(native.LIGHTER, native.chop(native.LIGHTER, bands[0], bands[1], 1.0, 0), bands[2], 1.0, 0)
        return _interleave([rgb._data[0::3], rgb._data[1::3], rgb._data[2::3], alpha])

    def _rgb(self):
        mode, data = self._mode, self._data
        if mode == 'RGB':
            return bytearray(data)
        if mode in ('1', 'L', 'LA'):
            gray = data[0::self._channels]
            return _interleave([gray, gray, gray])
        if mode in ('P', 'PA'):
            return native.apply_palette(data[0::self._channels], self.palette.entries('RGB').ljust(768, b'\x00'), 3)
        if mode in ('RGBA', 'RGBX'):
            return _interleave([data[0::4], data[1::4], data[2::4]])
        if mode == 'CMYK':
            light = data[3::4].translate(_INVERSE)
            return _interleave([_multiply(data[index::4].translate(_INVERSE), light) for index in range(3)])
        return native.color_space(data, mode + '>RGB')

    def _gray(self):
        if self._mode in ('1', 'L', 'LA'):
            return self._data[0::self._channels]
        if self._mode in ('RGB', 'RGBA', 'RGBX'):
            return native.luma(self._data, self._channels)
        if self._mode == 'YCbCr':
            return self._data[0::3]
        return native.luma(self._rgb(), 3)

    def convert(self, mode=None, matrix=None, dither=None, palette=Palette.WEB, colors=256):
        self.load()
        if mode is None:
            mode = 'RGB' if self._mode == 'P' else self._mode
        if matrix is not None:
            return self._matrix(mode, matrix)
        if mode == self._mode:
            return self.copy()
        if mode not in _BANDS:
            raise ValueError('conversion from %s to %s not supported' % (self._mode, mode))
        count = self.width * self.height
        info = dict(self.info)
        if mode in ('RGBA', 'LA', 'PA') or self._mode == 'P' or mode == 'P':
            info.pop('transparency', None)
        opaque = bytearray(b'\xff') * count
        result_palette = None
        if mode == 'RGBA':
            data = bytearray(self._data) if self._mode == 'RGBX' else self._transparent_rgba()
        elif mode == 'RGB':
            data = self._rgb()
        elif mode == 'RGBX':
            rgb = self._rgb()
            data = _interleave([rgb[0::3], rgb[1::3], rgb[2::3], opaque])
        elif mode == 'L':
            data = bytearray(self._gray())
        elif mode == 'LA':
            alpha = self._alpha_band()
            if alpha is None:
                alpha = self._transparent_rgba()[3::4]
            data = _interleave([self._gray(), alpha])
        elif mode == '1':
            gray = self._gray()
            if dither is None or dither == Dither.FLOYDSTEINBERG:
                rgb = _interleave([gray, gray, gray])
                data = native.map_palette(rgb, 3, self.width, self.height, b'\x00\x00\x00\xff\xff\xff', True).translate(_BINARY)
            else:
                data = gray.translate(_THRESHOLD)
        elif mode in ('P', 'PA'):
            if self._mode in ('1', 'L', 'LA'):
                data, result_palette = bytearray(self._gray()), ImagePalette.ImagePalette('RGB', _GRAY_PALETTE)
            elif self._mode in ('P', 'PA'):
                data, result_palette = self._data[0::self._channels], self.palette.copy()
            else:
                source = self if self._mode in ('RGB', 'RGBA') else self.convert('RGB')
                if palette == Palette.ADAPTIVE:
                    quantized = source.convert('RGB').quantize(colors)
                    data, result_palette = quantized._data, quantized.palette
                else:
                    use_dither = dither is None or dither == Dither.FLOYDSTEINBERG
                    data = native.map_palette(source._rgb(), 3, self.width, self.height, _WEB_PALETTE, use_dither)
                    result_palette = ImagePalette.ImagePalette('RGB', _WEB_PALETTE)
            if mode == 'PA':
                data = _interleave([data, self._alpha_band() or opaque])
        elif mode == 'CMYK':
            inverted = self._rgb().translate(_INVERSE)
            data = _interleave([inverted[0::3], inverted[1::3], inverted[2::3], bytearray(count)])
        else:
            data = native.color_space(self._rgb(), 'RGB>' + mode)
        result = Image._create(mode, self._size, data, result_palette, info)
        result._exif = self._exif
        return result

    def _matrix(self, mode, matrix):
        if mode not in ('L', 'RGB') or self._mode != 'RGB' or len(matrix) != (4 if mode == 'L' else 12):
            raise ValueError('illegal conversion')
        bands = []
        for start in range(0, len(matrix), 4):
            red, green, blue, offset = matrix[start:start + 4]
            tables = [[factor * value for value in range(256)] for factor in (red, green, blue)]
            bands.append(bytes(max(0, min(255, int(tables[0][r] + tables[1][g] + tables[2][b] + offset + 0.5)))
                               for r, g, b in zip(self._data[0::3], self._data[1::3], self._data[2::3])))
        return self._derive(_interleave(bands), mode)

    def quantize(self, colors=256, method=None, kmeans=0, palette=None, dither=Dither.FLOYDSTEINBERG):
        self.load()
        if not 1 <= colors <= 256:
            raise ValueError('bad number of colors')
        if palette is not None:
            palette.load()
            if palette.mode != 'P':
                raise ValueError('bad mode for palette image')
            if self._mode not in ('RGB', 'L', 'RGBA'):
                raise ValueError('only RGB or L mode images can be quantized to a palette')
            entries = palette.palette.entries('RGB')
            data = native.map_palette(self._rgb(), 3, self.width, self.height, entries, dither == Dither.FLOYDSTEINBERG)
            return Image._create('P', self._size, data, ImagePalette.ImagePalette('RGB', entries))
        if method is None:
            method = Quantize.FASTOCTREE if self._mode == 'RGBA' else Quantize.MEDIANCUT
        if self._mode == 'RGBA' and method not in (Quantize.FASTOCTREE, Quantize.LIBIMAGEQUANT):
            raise ValueError('Only Quantize.FASTOCTREE and Quantize.LIBIMAGEQUANT support RGBA images')
        source = self if self._mode in ('RGB', 'RGBA') else self.convert('RGB')
        if not source._data:
            return Image._create('P', self._size, bytearray(), ImagePalette.ImagePalette())
        entries = native.build_palette(source._data, source._channels, colors)
        data = native.map_palette(source._data, source._channels, self.width, self.height, entries, False)
        return Image._create('P', self._size, data, ImagePalette.ImagePalette(source._mode, entries))

    def getpalette(self, rawmode='RGB'):
        self.load()
        if self._mode not in ('P', 'PA') or self.palette is None:
            return None
        return list(self.palette.entries(rawmode or self.palette.mode))

    def putpalette(self, data, rawmode='RGB'):
        self.load()
        if self._mode not in ('L', 'LA', 'P', 'PA'):
            raise ValueError('illegal image mode')
        if isinstance(data, ImagePalette.ImagePalette):
            palette = data.copy()
        else:
            palette = ImagePalette.ImagePalette(rawmode, bytes(data))
        self._mode = 'PA' if 'A' in self._mode else 'P'
        self.palette = palette

    def remap_palette(self, dest_map, source_palette=None):
        self.load()
        if self._mode not in ('L', 'P'):
            raise ValueError('illegal image mode')
        entries = bytes(source_palette) if source_palette is not None else (self.palette.entries('RGB') if self._mode == 'P' else _GRAY_PALETTE)
        table = bytearray(256)
        for index, previous in enumerate(dest_map):
            table[previous] = index
        palette = b''.join(entries[index * 3:index * 3 + 3] for index in dest_map)
        return self._derive(self._data.translate(bytes(table)), 'P', palette=ImagePalette.ImagePalette('RGB', palette))

    def apply_transparency(self):
        if self._mode == 'P' and 'transparency' in self.info:
            table = Image._create('P', (256, 1), bytes(range(256)), self.palette, self.info)._transparent_rgba()
            self.palette = ImagePalette.ImagePalette('RGBA', table[:len(self.palette.palette) // len(self.palette.mode) * 4])
            del self.info['transparency']

    def putalpha(self, alpha):
        self.load()
        target = 'LA' if self._mode in ('1', 'L', 'LA') else ('PA' if self._mode in ('P', 'PA') else 'RGBA')
        converted = self if self._mode == target else self.convert(target)
        if isImageType(alpha):
            alpha.load()
            if alpha.mode not in ('1', 'L'):
                raise ValueError('illegal image mode')
            if alpha.size != self.size:
                raise ValueError('images do not match')
            band = alpha._data
        else:
            band = bytes((max(0, min(255, int(alpha))),)) * (self.width * self.height)
        converted._data[converted._channels - 1::converted._channels] = band
        if converted is not self:
            self._adopt(converted)
            self.info.pop('transparency', None)

    def _with_working_alpha(self, resample, operation):
        self.load()
        if self._mode in ('LA', 'RGBA', 'PA') and resample != Resampling.NEAREST:
            source = self if self._mode == 'RGBA' else self.convert('RGBA')
            premultiplied = Image._create('RGBA', self._size, native.alpha_scale(source._data, False))
            data, size = operation(premultiplied)
            result = Image._create('RGBA', size, native.alpha_scale(data, True), None, self.info)
            return result if self._mode in ('RGBA', 'PA') else result.convert('LA')
        data, size = operation(self)
        return self._derive(data, size=size)

    def resize(self, size, resample=None, box=None, reducing_gap=None):
        size = _check_size(size)
        self.load()
        resample = Resampling.BICUBIC if resample is None else Resampling(resample)
        if self._mode in ('1', 'P'):
            resample = Resampling.NEAREST
        box = (0, 0) + self._size if box is None else tuple(box)
        if size[0] <= 0 or size[1] <= 0:
            raise ValueError('height and width must be > 0')
        if box[0] < 0 or box[1] < 0 or box[2] > self.width or box[3] > self.height:
            raise ValueError('Box can\'t exceed original image size')
        if self._size == size and box == (0, 0) + size:
            return self.copy()

        def operation(image):
            return native.resample(image._data, image._channels, image.width, image.height, size[0], size[1], _FILTERS[resample],
                                   tuple(float(value) for value in box)), size
        return self._with_working_alpha(resample, operation)

    def reduce(self, factor, box=None):
        horizontal, vertical = factor if isinstance(factor, (list, tuple)) else (factor, factor)
        box = (0, 0) + self.size if box is None else tuple(box)
        size = -(-(box[2] - box[0]) // horizontal), -(-(box[3] - box[1]) // vertical)
        return self.resize(size, Resampling.BOX, box)

    def thumbnail(self, size, resample=Resampling.BICUBIC, reducing_gap=2.0):
        self.load()
        x, y = (max(1, math.floor(value)) for value in size)
        if x >= self.width and y >= self.height:
            return
        aspect = self.width / self.height

        def nearest(number, key):
            return max(min(math.floor(number), math.ceil(number), key=key), 1)
        if x / y >= aspect:
            x = nearest(y * aspect, lambda value: abs(aspect - value / y))
        else:
            y = nearest(x / aspect, lambda value: 0 if value == 0 else abs(aspect - x / value))
        if (x, y) != self.size:
            self._adopt(self.resize((x, y), resample))

    def crop(self, box=None):
        self.load()
        if box is None:
            return self.copy()
        if box[2] < box[0]:
            raise ValueError('Coordinate \'right\' is less than \'left\'')
        if box[3] < box[1]:
            raise ValueError('Coordinate \'lower\' is less than \'upper\'')
        left, top, right, bottom = (int(round(value)) for value in box)
        width, height = right - left, bottom - top
        data = bytearray(width * height * self._channels)
        if width and height and self._data:
            native.paste(data, self._channels, width, height, -left, -top, self._data, self.width, self.height, None)
        return self._derive(data, size=(width, height))

    def paste(self, im, box=None, mask=None):
        self.load()
        if isImageType(box):
            box, mask = None, box
        box = (0, 0) if box is None else tuple(int(value) for value in box)
        source = im if isImageType(im) else None
        if source is not None:
            source.load()
        if len(box) == 2:
            size = source.size if source is not None else (mask.size if mask is not None else None)
            if size is None:
                size = self.width - box[0], self.height - box[1]
            box = box + (box[0] + size[0], box[1] + size[1])
        size = box[2] - box[0], box[3] - box[1]
        if size[0] <= 0 or size[1] <= 0:
            return
        if source is not None:
            if source.size != size:
                raise ValueError('images do not match')
            if source.mode != self._mode:
                source = source.convert(self._mode)
            ink = source._data
        else:
            ink = self._ink(im)
        coverage = None
        if mask is not None:
            mask.load()
            if mask.size != size:
                raise ValueError('images do not match')
            coverage = mask._data if mask.mode in ('1', 'L') else mask._alpha_band()
            if coverage is None:
                raise ValueError('bad transparency mask')
        native.paste(self._data, self._channels, self.width, self.height, box[0], box[1], ink, size[0], size[1], coverage)

    def alpha_composite(self, im, dest=(0, 0), source=(0, 0)):
        self.load()
        if min(source) < 0:
            raise ValueError('Source must be non-negative')
        box = tuple(source) if len(source) == 4 else tuple(source) + im.size
        overlay = im if box == (0, 0) + im.size else im.crop(box)
        region = tuple(dest) + (dest[0] + overlay.width, dest[1] + overlay.height)
        background = self if region == (0, 0) + self.size else self.crop(region)
        result = alpha_composite(background, overlay)
        self.paste(result, region)

    def rotate(self, angle, resample=Resampling.NEAREST, expand=0, center=None, translate=None, fillcolor=None):
        angle %= 360.0
        if not center and not translate:
            if angle == 0:
                return self.copy()
            if angle == 180:
                return self.transpose(Transpose.ROTATE_180)
            if angle in (90, 270) and (expand or self.width == self.height):
                return self.transpose(Transpose.ROTATE_90 if angle == 90 else Transpose.ROTATE_270)
        width, height = self.size
        shift = translate or (0, 0)
        middle = center or (width / 2.0, height / 2.0)
        radians = -math.radians(angle)
        matrix = [round(math.cos(radians), 15), round(math.sin(radians), 15), 0.0, round(-math.sin(radians), 15), round(math.cos(radians), 15), 0.0]

        def apply(x, y):
            a, b, c, d, e, f = matrix
            return a * x + b * y + c, d * x + e * y + f
        matrix[2], matrix[5] = apply(-middle[0] - shift[0], -middle[1] - shift[1])
        matrix[2] += middle[0]
        matrix[5] += middle[1]
        if expand:
            corners = [apply(x, y) for x, y in ((0, 0), (width, 0), (width, height), (0, height))]
            new_width = math.ceil(max(x for x, _ in corners)) - math.floor(min(x for x, _ in corners))
            new_height = math.ceil(max(y for _, y in corners)) - math.floor(min(y for _, y in corners))
            matrix[2], matrix[5] = apply(-(new_width - width) / 2.0, -(new_height - height) / 2.0)
            width, height = new_width, new_height
        return self.transform((width, height), Transform.AFFINE, matrix, resample, fillcolor=fillcolor)

    def transform(self, size, method, data=None, resample=Resampling.NEAREST, fill=1, fillcolor=None):
        size = _check_size(size)
        if hasattr(method, 'getdata'):
            method, data = method.getdata()
        if data is None:
            raise ValueError('missing method data')
        resample = Resampling(resample)
        if self._mode in ('1', 'P'):
            resample = Resampling.NEAREST
        if resample not in (Resampling.NEAREST, Resampling.BILINEAR, Resampling.BICUBIC):
            raise ValueError('Unknown resampling filter')
        if method == Transform.AFFINE:
            coefficients = tuple(data[:6]) + (0.0, 0.0)
        elif method == Transform.EXTENT:
            left, top, right, bottom = data
            coefficients = ((right - left) / size[0], 0.0, left, 0.0, (bottom - top) / size[1], top, 0.0, 0.0)
        elif method == Transform.PERSPECTIVE:
            coefficients = tuple(data[:8])
        else:
            raise ValueError('unknown transformation method')
        coefficients = tuple(float(value) for value in coefficients)

        def operation(image):
            ink = bytes(image._channels) if fillcolor is None else image._ink(fillcolor)
            return native.transform(image._data, image._channels, image.width, image.height, size[0], size[1], _FILTERS[resample], coefficients, ink), size
        return self._with_working_alpha(resample, operation)

    def transpose(self, method):
        self.load()
        width, height = self.size
        flipped = {Transpose.FLIP_LEFT_RIGHT: ((-1, 0, width, 0, 1, 0), (width, height)), Transpose.FLIP_TOP_BOTTOM: ((1, 0, 0, 0, -1, height), (width, height)),
                   Transpose.ROTATE_90: ((0, -1, width, 1, 0, 0), (height, width)), Transpose.ROTATE_180: ((-1, 0, width, 0, -1, height), (width, height)),
                   Transpose.ROTATE_270: ((0, 1, 0, -1, 0, height), (height, width)), Transpose.TRANSPOSE: ((0, 1, 0, 1, 0, 0), (height, width)),
                   Transpose.TRANSVERSE: ((0, -1, width, -1, 0, height), (height, width))}[Transpose(method)]
        matrix, size = flipped
        data = native.transform(self._data, self._channels, width, height, size[0], size[1], native.NEAREST,
                                tuple(float(value) for value in matrix) + (0.0, 0.0), bytes(self._channels))
        return self._derive(data, size=size)

    def filter(self, filter):
        self.load()
        instance = filter() if isinstance(filter, type) else filter
        if not hasattr(instance, 'filter'):
            raise TypeError('filter argument should be ImageFilter.Filter instance or class')
        return instance.filter(self)

    def point(self, lut, mode=None):
        self.load()
        channels = self._channels
        if callable(lut):
            lut = [lut(value) for value in range(256)] * channels
        elif isinstance(lut, (bytes, bytearray)):
            lut = list(lut)
        if len(lut) != 256 * channels:
            raise ValueError('wrong number of lut entries')
        table = bytes(max(0, min(255, int(value))) for value in lut)
        if channels == 1:
            data = self._data.translate(table)
        else:
            data = _interleave([self._data[index::channels].translate(table[index * 256:index * 256 + 256]) for index in range(channels)])
        return self._derive(data, mode if channels == 1 else None)

    def getpixel(self, xy):
        self.load()
        x, y = xy
        if x < -self.width or y < -self.height:
            raise IndexError('image index out of range')
        return PixelAccess(self)[xy]

    def putpixel(self, xy, value):
        self.load()
        PixelAccess(self)[xy] = value

    def getdata(self, band=None):
        self.load()
        channels = self._channels
        if band is not None:
            return list(self._data[band::channels])
        if channels == 1:
            return list(self._data)
        return list(zip(*[iter(self._data)] * channels))

    get_flattened_data = getdata

    def putdata(self, data, scale=1.0, offset=0.0):
        self.load()
        channels = self._channels
        if channels == 1:
            values = bytes(max(0, min(255, int(value * scale + offset))) for value in data) if (scale, offset) != (1.0, 0.0) else bytes(
                max(0, min(255, int(value))) for value in data)
        else:
            values = b''.join(self._ink(value) for value in data)
        if len(values) > len(self._data):
            raise TypeError('too many data entries')
        self._data[:len(values)] = values

    def getbbox(self, *, alpha_only=True):
        self.load()
        data = self._alpha_band() if alpha_only and self._mode in ('RGBA', 'LA', 'PA') else self._data
        channels = len(data) // (self.width * self.height) if self.width and self.height else 1
        stride = self.width * channels
        left, right, top, bottom = stride, 0, None, 0
        for row in range(self.height):
            line = data[row * stride:(row + 1) * stride]
            trimmed = line.lstrip(b'\x00')
            if not trimmed:
                continue
            top = row if top is None else top
            bottom = row + 1
            left = min(left, stride - len(trimmed))
            right = max(right, len(line.rstrip(b'\x00')))
        return None if top is None else (left // channels, top, (right + channels - 1) // channels, bottom)

    def getcolors(self, maxcolors=256):
        self.load()
        counts = collections.Counter(self._data if self._channels == 1 else zip(*[iter(self._data)] * self._channels))
        if len(counts) > maxcolors:
            return None
        return [(count, color) for color, count in sorted(counts.items())]

    def getextrema(self):
        self.load()
        channels = self._channels
        pairs = tuple((min(band), max(band)) for band in (self._data[index::channels] for index in range(channels))) if self._data else ((0, 0),) * channels
        return pairs[0] if channels == 1 else pairs

    def histogram(self, mask=None, extrema=None):
        self.load()
        if mask is not None:
            mask.load()
        return native.histogram(self._data, self._channels, mask._data if mask is not None else None)

    def entropy(self, mask=None, extrema=None):
        counts = self.histogram(mask)
        total = sum(counts)
        return -sum(count / total * math.log2(count / total) for count in counts if count) if total else 0.0

    def getprojection(self):
        self.load()
        return ([1 if any(self._data[x * self._channels::self.width * self._channels]) else 0 for x in range(self.width)],
                [1 if any(self._data[y * self.width * self._channels:(y + 1) * self.width * self._channels]) else 0 for y in range(self.height)])

    def effect_spread(self, distance):
        import random
        self.load()
        source, channels, width, height = self._data, self._channels, self.width, self.height
        output = bytearray(source)
        for y in range(height):
            for x in range(width):
                other_x, other_y = x + random.randint(-distance, distance), y + random.randint(-distance, distance)
                if 0 <= other_x < width and 0 <= other_y < height:
                    start, end = (y * width + x) * channels, (other_y * width + other_x) * channels
                    output[start:start + channels] = source[end:end + channels]
        return self._derive(output)

    def show(self, title=None):
        import tempfile
        from onegram_sdk import media
        descriptor, path = tempfile.mkstemp('.png')
        os.close(descriptor)
        self.save(path, 'PNG')
        media.share(path)

    def save(self, fp, format=None, **params):
        from PIL import _codecs
        self.load()
        path = os.fspath(fp) if isinstance(fp, (str, bytes, os.PathLike)) else None
        if isinstance(path, bytes):
            path = os.fsdecode(path)
        extension = os.path.splitext(path if path is not None else str(getattr(fp, 'name', '')))[1].lower()
        if format is None:
            if extension not in _codecs.EXTENSIONS:
                raise ValueError('unknown file extension: %s' % extension)
            format = _codecs.EXTENSIONS[extension]
        data = _codecs.encode(self, format.upper(), params)
        if path is None:
            fp.write(data)
            if hasattr(fp, 'flush'):
                fp.flush()
        else:
            with builtins.open(path, 'wb') as handle:
                handle.write(data)


_RAW_ORDERS = {'BGR': ('RGB', 'BGR'), 'BGRA': ('RGBA', 'BGRA'), 'ARGB': ('RGBA', 'ARGB'), 'ABGR': ('RGBA', 'ABGR'), 'RGBA': ('RGBA', 'RGBA'),
               'RGB': ('RGB', 'RGB'), 'RGBX': ('RGB', 'RGBX'), 'BGRX': ('RGB', 'BGRX'), 'XRGB': ('RGB', 'XRGB'), 'XBGR': ('RGB', 'XBGR')}


def _to_raw(image, rawmode):
    if rawmode in ('L', '1') or rawmode in image.getbands() and len(rawmode) == 1:
        return image._gray() if rawmode in ('L', '1') else image.getchannel(rawmode)._data
    if rawmode not in _RAW_ORDERS:
        raise ValueError('No packer found from %s to %s' % (image.mode, rawmode))
    base, order = _RAW_ORDERS[rawmode]
    source = image if image.mode == base else image.convert(base)
    count = image.width * image.height
    return _interleave([source._data[base.index(name)::len(base)] if name in base else bytes(b'\xff') * count for name in order])


def new(mode, size, color=0):
    if mode not in _BANDS:
        raise ValueError('unrecognized image mode')
    width, height = _check_size(size)
    image = Image._create(mode, (width, height), bytearray())
    if color is None:
        color = 0
    image._data = bytearray(image._ink(color)) * (width * height)
    return image


def frombytes(mode, size, data, decoder_name='raw', *arguments):
    width, height = _check_size(size)
    if decoder_name != 'raw':
        raise OSError('decoder %s not available' % decoder_name)
    if len(arguments) == 1 and isinstance(arguments[0], tuple):
        arguments = arguments[0]
    rawmode = arguments[0] if arguments else mode
    stride = arguments[1] if len(arguments) > 1 else 0
    orientation = arguments[2] if len(arguments) > 2 else 1
    data = bytes(data)
    if mode == '1' and rawmode in ('1', '1;I', '1;R'):
        row_bytes = (width + 7) // 8
        order = -1 if rawmode == '1;R' else 1
        table = [bytes(255 if (value >> (7 - bit if order == 1 else bit) & 1) != (rawmode == '1;I') else 0 for bit in range(8)) for value in range(256)]
    else:
        table = None
        row_bytes = width * len(_BANDS[mode] if rawmode == mode else (_RAW_ORDERS[rawmode][1] if rawmode in _RAW_ORDERS else _BANDS[rawmode]))
    stride = stride or row_bytes
    if len(data) < (stride * (height - 1) + row_bytes if height and width else 0):
        raise ValueError('not enough image data')
    rows = [data[row * stride:row * stride + row_bytes] for row in range(height)]
    if orientation == -1:
        rows.reverse()
    if table is not None:
        packed = b''.join(b''.join(table[value] for value in row)[:width] for row in rows)
    else:
        packed = b''.join(rows)
    if rawmode in _RAW_ORDERS and rawmode != mode:
        base, order = _RAW_ORDERS[rawmode]
        bands = [packed[order.index(name)::len(order)] for name in base]
        image = Image._create(base, (width, height), _interleave(bands))
        return image if base == mode else image.convert(mode)
    return Image._create(mode, (width, height), bytearray(packed))


def frombuffer(mode, size, data, decoder_name='raw', *arguments):
    return frombytes(mode, size, data, decoder_name, *arguments)


def fromarray(obj, mode=None):
    interface = obj.__array_interface__
    shape = interface['shape']
    if interface['typestr'][1:] not in ('u1', 'b1') or len(shape) not in (2, 3):
        raise TypeError('Cannot handle this data type: %s, %s' % (shape, interface['typestr']))
    mode = mode or {1: 'L', 2: 'LA', 3: 'RGB', 4: 'RGBA'}[shape[2] if len(shape) == 3 else 1]
    data = obj.tobytes() if hasattr(obj, 'tobytes') else bytes(interface['data'])
    if interface['typestr'][1:] == 'b1':
        data = data.translate(_BINARY)
    return Image._create(mode, (shape[1], shape[0]), bytearray(data))


def open(fp, mode='r', formats=None):
    from PIL import _codecs
    if mode != 'r':
        raise ValueError('bad mode %r' % mode)
    if isinstance(fp, (str, bytes, os.PathLike)):
        path = os.fspath(fp)
        with builtins.open(path, 'rb') as handle:
            data = handle.read()
        filename = os.fsdecode(path)
    else:
        if isinstance(fp, io.StringIO):
            raise ValueError('StringIO cannot be used to open an image')
        if hasattr(fp, 'seek'):
            fp.seek(0)
        data, filename = fp.read(), ''
    image = _codecs.identify(data, filename)
    if image is None or (formats is not None and image.format not in {name.upper() for name in formats}):
        raise UnidentifiedImageError('cannot identify image file %r' % (filename or fp))
    return image


def alpha_composite(im1, im2):
    im1.load()
    im2.load()
    if im1.mode != 'RGBA' or im2.mode != 'RGBA':
        raise ValueError('image has wrong mode')
    if im1.size != im2.size:
        raise ValueError('images do not match')
    return im1._derive(native.alpha_composite(im1._data, im2._data))


def blend(im1, im2, alpha):
    im1.load()
    im2.load()
    if im1.mode != im2.mode or im1.size != im2.size:
        raise ValueError('images do not match')
    return im1._derive(native.blend(im1._data, im2._data, float(alpha)))


def composite(image1, image2, mask):
    image = image2.copy()
    image.paste(image1, None, mask)
    return image


def eval(image, *arguments):
    return image.point(arguments[0])


def merge(mode, bands):
    if len(bands) != len(_BANDS[mode]):
        raise ValueError('wrong number of bands')
    for band in bands:
        band.load()
        if band.mode not in ('1', 'L', 'P'):
            raise ValueError('mode mismatch')
        if band.size != bands[0].size:
            raise ValueError('size mismatch')
    return Image._create(mode, bands[0].size, _interleave([band._data for band in bands]))


def linear_gradient(mode):
    data = b''.join(bytes((row,)) * 256 for row in range(256))
    return Image._create('L', (256, 256), data).convert(mode)


def radial_gradient(mode):
    data = bytes(min(255, int(math.sqrt((x - 128) ** 2 + (y - 128) ** 2) * 2.0)) for y in range(256) for x in range(256))
    return Image._create('L', (256, 256), data).convert(mode)


def effect_noise(size, sigma):
    import random
    width, height = _check_size(size)
    return Image._create('L', (width, height), bytes(max(0, min(255, int(random.gauss(128, sigma)))) for _ in range(width * height)))


def registered_extensions():
    from PIL import _codecs
    return dict(_codecs.EXTENSIONS)


def init():
    return True


preinit = init
