import ctypes
import struct
import zlib

import _onegram_imaging

from onegram import host, objc
from onegram.native.native_frameworks import constant as _constant, function as _function

try:
    import _onegram
except ImportError:
    _onegram = None

_KCG_IMAGE_ALPHA_PREMULTIPLIED_LAST = 1
_KCG_IMAGE_ALPHA_NONE_SKIP_LAST = 5
_KCG_BITMAP_BYTE_ORDER_32_BIG = 4 << 12
_KCG_INTERPOLATION_NONE = 1
_MIME_BY_UTI = {'public.png': 'image/png', 'public.jpeg': 'image/jpeg', 'com.compuserve.gif': 'image/gif', 'com.microsoft.bmp': 'image/bmp',
                'com.microsoft.ico': 'image/x-icon', 'org.webmproject.webp': 'image/webp', 'public.webp': 'image/webp', 'public.heic': 'image/heif',
                'public.heif': 'image/heif', 'public.tiff': 'image/tiff'}
_MAX_PNG_DIMENSION = 8192
_MAX_PNG_PIXELS = 16 * 1024 * 1024
_MAX_PNG_SCANLINE_BYTES = 64 * 1024 * 1024
_MAX_PNG_FILE_BYTES = 64 * 1024 * 1024
_MAX_PNG_CHUNKS = 8192


class CGRect(ctypes.Structure):
    _fields_ = [('x', ctypes.c_double if ctypes.sizeof(ctypes.c_void_p) == 8 else ctypes.c_float),
                ('y', ctypes.c_double if ctypes.sizeof(ctypes.c_void_p) == 8 else ctypes.c_float),
                ('width', ctypes.c_double if ctypes.sizeof(ctypes.c_void_p) == 8 else ctypes.c_float),
                ('height', ctypes.c_double if ctypes.sizeof(ctypes.c_void_p) == 8 else ctypes.c_float)]


def available():
    return host.DARWIN


def _release(pointer):
    if pointer:
        _function('CoreFoundation', 'CFRelease', None, ctypes.c_void_p)(pointer)


def _number(dictionary, key):
    value = _function('CoreFoundation', 'CFDictionaryGetValue', ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)(dictionary, key)
    if not value:
        return None
    result = ctypes.c_long()
    if not _function('CoreFoundation', 'CFNumberGetValue', ctypes.c_bool, ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p)(value, 10, ctypes.byref(result)):
        return None
    return result.value


def _source(data):
    payload = objc.to_foundation(bytes(data))
    source = _function('ImageIO', 'CGImageSourceCreateWithData', ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)(payload, None)
    return source, payload


def _mime(source):
    uti = _function('ImageIO', 'CGImageSourceGetType', ctypes.c_void_p, ctypes.c_void_p)(source)
    if not uti:
        return None
    return _MIME_BY_UTI.get(objc.to_python(objc.ObjCInstance(uti)))


def probe(data):
    if len(data) > _MAX_PNG_FILE_BYTES:
        return None
    if not available():
        return probe_png(data)
    if is_webp(data):
        info = _webp_info(data)
        return (info[0], info[1], 'image/webp') if info is not None else None
    source, _payload = _source(data)
    if not source:
        return None
    try:
        if _function('ImageIO', 'CGImageSourceGetCount', ctypes.c_size_t, ctypes.c_void_p)(source) < 1:
            return None
        properties = _function('ImageIO', 'CGImageSourceCopyPropertiesAtIndex', ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p)(
            source, 0, None)
        if not properties:
            return None
        try:
            width = _number(properties, _constant('ImageIO', 'kCGImagePropertyPixelWidth'))
            height = _number(properties, _constant('ImageIO', 'kCGImagePropertyPixelHeight'))
        finally:
            _release(properties)
        if not width or not height:
            return None
        return width, height, _mime(source)
    finally:
        _release(source)


def decode(data):
    if len(data) > _MAX_PNG_FILE_BYTES:
        return None
    if not available():
        return decode_png(data)
    if is_webp(data):
        decoded = decode_webp(data)
        if decoded is not None:
            width, height, pixels, has_alpha = decoded
            return width, height, _onegram_imaging.alpha_scale(pixels, False), has_alpha, 'image/webp'
    source, _payload = _source(data)
    if not source:
        return None
    try:
        if _function('ImageIO', 'CGImageSourceGetCount', ctypes.c_size_t, ctypes.c_void_p)(source) < 1:
            return None
        image = _function('ImageIO', 'CGImageSourceCreateImageAtIndex', ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p)(source, 0, None)
        if not image:
            return None
        try:
            width = _function('CoreGraphics', 'CGImageGetWidth', ctypes.c_size_t, ctypes.c_void_p)(image)
            height = _function('CoreGraphics', 'CGImageGetHeight', ctypes.c_size_t, ctypes.c_void_p)(image)
            if (width == 0 or height == 0 or width > _MAX_PNG_DIMENSION or height > _MAX_PNG_DIMENSION or
                    width * height > _MAX_PNG_PIXELS):
                return None
            alpha_info = _function('CoreGraphics', 'CGImageGetAlphaInfo', ctypes.c_uint32, ctypes.c_void_p)(image) & 0x1f
            pixels = bytearray(width * height * 4)
            _render(image, pixels, width, height)
        finally:
            _function('CoreGraphics', 'CGImageRelease', None, ctypes.c_void_p)(image)
        has_alpha = alpha_info not in (0, 5, 6)
        return width, height, pixels, has_alpha, _mime(source)
    finally:
        _release(source)


def _render(image, pixels, width, height):
    space = _function('CoreGraphics', 'CGColorSpaceCreateDeviceRGB', ctypes.c_void_p)()
    buffer = (ctypes.c_char * len(pixels)).from_buffer(pixels)
    context = _function('CoreGraphics', 'CGBitmapContextCreate', ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_size_t, ctypes.c_size_t,
                        ctypes.c_size_t, ctypes.c_void_p, ctypes.c_uint32)(
        buffer, width, height, 8, width * 4, space, _KCG_IMAGE_ALPHA_PREMULTIPLIED_LAST | _KCG_BITMAP_BYTE_ORDER_32_BIG)
    _function('CoreGraphics', 'CGColorSpaceRelease', None, ctypes.c_void_p)(space)
    if not context:
        raise MemoryError('CGBitmapContextCreate failed for %dx%d' % (width, height))
    try:
        _function('CoreGraphics', 'CGContextSetBlendMode', None, ctypes.c_void_p, ctypes.c_int)(context, 17)
        _function('CoreGraphics', 'CGContextDrawImage', None, ctypes.c_void_p, CGRect, ctypes.c_void_p)(context, CGRect(0, 0, width, height), image)
    finally:
        _function('CoreGraphics', 'CGContextRelease', None, ctypes.c_void_p)(context)


def cg_image(pixels, width, height, stride, opaque):
    data = bytes(pixels[:stride * height])
    payload = objc.to_foundation(data)
    provider = _function('CoreGraphics', 'CGDataProviderCreateWithCFData', ctypes.c_void_p, ctypes.c_void_p)(payload)
    space = _function('CoreGraphics', 'CGColorSpaceCreateDeviceRGB', ctypes.c_void_p)()
    info = (_KCG_IMAGE_ALPHA_NONE_SKIP_LAST if opaque else _KCG_IMAGE_ALPHA_PREMULTIPLIED_LAST) | _KCG_BITMAP_BYTE_ORDER_32_BIG
    image = _function('CoreGraphics', 'CGImageCreate', ctypes.c_void_p, ctypes.c_size_t, ctypes.c_size_t, ctypes.c_size_t, ctypes.c_size_t, ctypes.c_size_t,
                      ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_bool, ctypes.c_int)(
        width, height, 8, 32, stride, space, info, provider, None, False, 0)
    _function('CoreGraphics', 'CGColorSpaceRelease', None, ctypes.c_void_p)(space)
    _function('CoreGraphics', 'CGDataProviderRelease', None, ctypes.c_void_p)(provider)
    return image


def release_image(image):
    if image:
        _function('CoreGraphics', 'CGImageRelease', None, ctypes.c_void_p)(image)


def draw_into(context, pixels, width, height, stride, left, top, right, bottom):
    if host.DARWIN and _onegram is not None:
        return _onegram.draw_pixels(context, pixels, width, height, stride, left, top, right, bottom)
    image = cg_image(pixels, width, height, stride, False)
    if not image:
        return
    try:
        cg = _function
        cg('CoreGraphics', 'CGContextSaveGState', None, ctypes.c_void_p)(context)
        cg('CoreGraphics', 'CGContextSetInterpolationQuality', None, ctypes.c_void_p, ctypes.c_int)(context, _KCG_INTERPOLATION_NONE)
        cg('CoreGraphics', 'CGContextTranslateCTM', None, ctypes.c_void_p, CGRect._fields_[0][1], CGRect._fields_[0][1])(context, left, bottom)
        cg('CoreGraphics', 'CGContextScaleCTM', None, ctypes.c_void_p, CGRect._fields_[0][1], CGRect._fields_[0][1])(context, 1.0, -1.0)
        cg('CoreGraphics', 'CGContextDrawImage', None, ctypes.c_void_p, CGRect, ctypes.c_void_p)(context, CGRect(0, 0, right - left, bottom - top), image)
        cg('CoreGraphics', 'CGContextRestoreGState', None, ctypes.c_void_p)(context)
    finally:
        release_image(image)


def ui_image(pixels, width, height, stride, scale):
    image = cg_image(pixels, width, height, stride, False)
    if not image:
        return None
    try:
        return objc.ObjCClass('UIImage').send('imageWithCGImage:scale:orientation:', objc.ObjCInstance(image), float(scale), 0)
    finally:
        release_image(image)


def _encode(uti, image, quality):
    output = objc.ObjCClass('NSMutableData').send('data')
    destination = _function('ImageIO', 'CGImageDestinationCreateWithData', ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t,
                            ctypes.c_void_p)(output, objc.ns_string(uti), 1, None)
    if not destination:
        return None
    try:
        properties = None
        if quality is not None:
            key = objc.ObjCInstance(_constant('ImageIO', 'kCGImageDestinationLossyCompressionQuality'))
            properties = objc.ObjCClass('NSDictionary').send('dictionaryWithObject:forKey:', objc.to_foundation(quality / 100.0), key)
        _function('ImageIO', 'CGImageDestinationAddImage', None, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)(destination, image, properties)
        if not _function('ImageIO', 'CGImageDestinationFinalize', ctypes.c_bool, ctypes.c_void_p)(destination):
            return None
        return objc.to_python(output)
    finally:
        _release(destination)


def encode_jpeg(premultiplied, width, height, quality):
    return encode_container('public.jpeg', premultiplied, width, height, True, quality)


def encode_container(uti, premultiplied, width, height, opaque, quality=None):
    if not available():
        return None
    image = cg_image(premultiplied, width, height, width * 4, opaque)
    if not image:
        return None
    try:
        return _encode(uti, image, quality)
    finally:
        release_image(image)


def encode_webp(pixels, width, height, quality, lossless):
    if not available():
        return None
    limit = 0 if lossless else max(1024, int(width * height * (0.1 + quality / 100.0)))
    encoded = objc.ObjCClass('OGPluginImageCodec').send('webPDataFromPixels:width:height:maximumSize:', objc.to_foundation(bytes(pixels)), width, height, limit)
    return objc.to_python(encoded) if encoded is not None else None


def is_webp(data):
    return bytes(data[:4]) == b'RIFF' and bytes(data[8:12]) == b'WEBP'


def _webp_info(data):
    kind = bytes(data[12:16])
    if kind == b'VP8X' and len(data) >= 30:
        return (int.from_bytes(data[24:27], 'little') + 1, int.from_bytes(data[27:30], 'little') + 1, bool(data[20] & 0x10))
    if kind == b'VP8L' and len(data) >= 25:
        bits = int.from_bytes(data[21:25], 'little')
        return (bits & 0x3fff) + 1, ((bits >> 14) & 0x3fff) + 1, bool(bits >> 28 & 1)
    if kind == b'VP8 ' and len(data) >= 30:
        return int.from_bytes(data[26:28], 'little') & 0x3fff, int.from_bytes(data[28:30], 'little') & 0x3fff, False
    return None


def has_webp_alpha(data):
    info = _webp_info(data)
    return info is not None and info[2]


def decode_webp(data):
    info = _webp_info(data)
    if info is None or not available():
        return None
    width, height, has_alpha = info
    decoded = objc.ObjCClass('OGPluginImageCodec').send('pixelsFromWebPData:', objc.to_foundation(bytes(data)))
    pixels = objc.to_python(decoded) if decoded is not None else None
    if pixels is None or len(pixels) != width * height * 4:
        return None
    return width, height, pixels, has_alpha


def _paeth(left, above, upper_left):
    estimate = left + above - upper_left
    distance_left = abs(estimate - left)
    distance_above = abs(estimate - above)
    distance_upper_left = abs(estimate - upper_left)
    if distance_left <= distance_above and distance_left <= distance_upper_left:
        return left
    if distance_above <= distance_upper_left:
        return above
    return upper_left


def _unfilter(data, width, height, bits_per_pixel):
    stride = (width * bits_per_pixel + 7) // 8
    step = max(1, bits_per_pixel // 8)
    rows = []
    previous = bytearray(stride)
    offset = 0
    for _row in range(height):
        kind = data[offset]
        line = bytearray(data[offset + 1:offset + 1 + stride])
        offset += 1 + stride
        if kind == 1:
            for index in range(step, stride):
                line[index] = (line[index] + line[index - step]) & 0xff
        elif kind == 2:
            for index in range(stride):
                line[index] = (line[index] + previous[index]) & 0xff
        elif kind == 3:
            for index in range(stride):
                left = line[index - step] if index >= step else 0
                line[index] = (line[index] + ((left + previous[index]) >> 1)) & 0xff
        elif kind == 4:
            for index in range(stride):
                left = line[index - step] if index >= step else 0
                upper_left = previous[index - step] if index >= step else 0
                line[index] = (line[index] + _paeth(left, previous[index], upper_left)) & 0xff
        elif kind != 0:
            raise ValueError('bad PNG filter %d' % kind)
        rows.append(line)
        previous = line
    return rows, offset


def _samples(line, width, depth, channels):
    count = width * channels
    if depth == 8:
        return list(line[:count])
    if depth == 16:
        return [(line[index] << 8) | line[index + 1] for index in range(0, count * 2, 2)]
    mask = (1 << depth) - 1
    values = []
    for byte in line:
        for shift in range(8 - depth, -1, -depth):
            values.append((byte >> shift) & mask)
    return values[:count]


def _to_byte(value, depth):
    if depth == 16:
        return value >> 8
    if depth == 8:
        return value
    return value * 255 // ((1 << depth) - 1)


def _chunks(data):
    if len(data) > _MAX_PNG_FILE_BYTES:
        return None
    data = bytes(data)
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        return None
    offset = 8
    chunks = []
    while offset + 12 <= len(data):
        if len(chunks) >= _MAX_PNG_CHUNKS:
            return None
        length, kind = struct.unpack('>I4s', data[offset:offset + 8])
        if length > len(data) - offset - 12:
            return None
        payload = data[offset + 8:offset + 8 + length]
        expected_crc = struct.unpack('>I', data[offset + 8 + length:offset + 12 + length])[0]
        if zlib.crc32(kind + payload) & 0xffffffff != expected_crc:
            return None
        chunks.append((kind, payload))
        offset += 12 + length
        if kind == b'IEND':
            return chunks if length == 0 and offset == len(data) else None
    return None


def _png_header(chunks):
    if not chunks or chunks[0][0] != b'IHDR' or len(chunks[0][1]) != 13:
        return None
    width, height, depth, color_type, compression, filtering, interlace = struct.unpack('>IIBBBBB', chunks[0][1])
    allowed = {0: (1, 2, 4, 8, 16), 2: (8, 16), 3: (1, 2, 4, 8), 4: (8, 16), 6: (8, 16)}
    if (not 0 < width <= _MAX_PNG_DIMENSION or not 0 < height <= _MAX_PNG_DIMENSION or
            width * height > _MAX_PNG_PIXELS or depth not in allowed.get(color_type, ()) or
            compression != 0 or filtering != 0 or interlace not in (0, 1)):
        return None
    return width, height, depth, color_type, interlace


def probe_png(data):
    chunks = _chunks(data)
    header = _png_header(chunks)
    if header is None:
        return None
    width, height = header[:2]
    return width, height, 'image/png'


def png_chunk(data, name):
    chunks = _chunks(data)
    if not chunks:
        return None
    for kind, payload in chunks:
        if kind == name:
            return payload
    return None


def decode_png(data):
    chunks = _chunks(data)
    header = _png_header(chunks)
    if header is None:
        return None
    width, height, depth, color_type, interlace = header
    palette = None
    transparency = None
    compressed = b''.join(payload for kind, payload in chunks if kind == b'IDAT')
    for kind, payload in chunks:
        if kind == b'PLTE':
            palette = [tuple(payload[index:index + 3]) for index in range(0, len(payload), 3)]
        elif kind == b'tRNS':
            transparency = payload
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}.get(color_type)
    if channels is None or not compressed or (color_type == 3 and (not palette or len(palette) > 256)):
        return None
    passes = ((0, 0, 8, 8), (4, 0, 8, 8), (0, 4, 4, 8), (2, 0, 4, 4), (0, 2, 2, 4), (1, 0, 2, 2), (0, 1, 1, 2)) if interlace else ((0, 0, 1, 1),)
    expected = 0
    for start_x, start_y, step_x, step_y in passes:
        pass_width = (width - start_x + step_x - 1) // step_x if width > start_x else 0
        pass_height = (height - start_y + step_y - 1) // step_y if height > start_y else 0
        if pass_width and pass_height:
            expected += ((pass_width * depth * channels + 7) // 8 + 1) * pass_height
    if expected > _MAX_PNG_SCANLINE_BYTES:
        return None
    try:
        inflater = zlib.decompressobj()
        raw = inflater.decompress(compressed, expected + 1)
    except zlib.error:
        return None
    if len(raw) != expected or not inflater.eof or inflater.unconsumed_tail or inflater.unused_data:
        return None
    pixels = bytearray(width * height * 4)
    view = memoryview(raw)
    offset = 0
    for start_x, start_y, step_x, step_y in passes:
        pass_width = (width - start_x + step_x - 1) // step_x if width > start_x else 0
        pass_height = (height - start_y + step_y - 1) // step_y if height > start_y else 0
        if not pass_width or not pass_height:
            continue
        try:
            rows, consumed = _unfilter(view[offset:], pass_width, pass_height, depth * channels)
        except (IndexError, ValueError):
            return None
        offset += consumed
        for row_index, line in enumerate(rows):
            y = start_y + row_index * step_y
            samples = _samples(line, pass_width, depth, channels)
            for column in range(pass_width):
                x = start_x + column * step_x
                base = column * channels
                if color_type == 3:
                    index = samples[base]
                    red, green, blue = palette[index] if palette and index < len(palette) else (0, 0, 0)
                    alpha = transparency[index] if transparency is not None and index < len(transparency) else 255
                elif color_type in (0, 4):
                    red = green = blue = _to_byte(samples[base], depth)
                    alpha = _to_byte(samples[base + 1], depth) if color_type == 4 else 255
                    if color_type == 0 and transparency is not None and len(transparency) >= 2 and samples[base] == struct.unpack('>H', transparency[:2])[0]:
                        alpha = 0
                else:
                    red, green, blue = (_to_byte(value, depth) for value in samples[base:base + 3])
                    alpha = _to_byte(samples[base + 3], depth) if color_type == 6 else 255
                    if color_type == 2 and transparency is not None and len(transparency) >= 6 and \
                            tuple(samples[base:base + 3]) == struct.unpack('>HHH', transparency[:6]):
                        alpha = 0
                target = (y * width + x) * 4
                if alpha == 255:
                    pixels[target:target + 4] = bytes((red, green, blue, 255))
                else:
                    pixels[target:target + 4] = bytes((_mul_div_255(red, alpha), _mul_div_255(green, alpha), _mul_div_255(blue, alpha), alpha))
    has_alpha = color_type in (4, 6) or transparency is not None
    return width, height, pixels, has_alpha, 'image/png'


def _mul_div_255(value, alpha):
    product = value * alpha + 128
    return (product + (product >> 8)) >> 8
