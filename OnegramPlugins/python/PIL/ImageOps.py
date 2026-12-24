import functools

from PIL import Image, ImageColor


def _color(color, mode):
    return ImageColor.getcolor(color, mode) if isinstance(color, str) else color


def _lut(image, lut):
    if image.mode == 'P':
        raise NotImplementedError('mode P support coming soon')
    if image.mode in ('L', 'RGB'):
        return image.point(lut * 3 if image.mode == 'RGB' and len(lut) == 256 else lut)
    raise OSError('not supported for mode %s' % image.mode)


def grayscale(image):
    return image.convert('L')


def invert(image):
    lut = list(range(255, -1, -1))
    return image.point(lut) if image.mode == '1' else _lut(image, lut)


def posterize(image, bits):
    mask = ~(2 ** (8 - bits) - 1)
    return _lut(image, [value & mask for value in range(256)])


def solarize(image, threshold=128):
    return _lut(image, [value if value < threshold else 255 - value for value in range(256)])


def colorize(image, black, white, mid=None, blackpoint=0, whitepoint=255, midpoint=127):
    if image.mode != 'L':
        raise ValueError('image must be in mode L')
    limit = whitepoint if mid is None else midpoint
    if not 0 <= blackpoint <= limit <= whitepoint <= 255:
        raise ValueError('bad colorize points')
    black, white = _color(black, 'RGB'), _color(white, 'RGB')
    middle = _color(mid, 'RGB') if mid is not None else None
    stops = [(blackpoint, black), (whitepoint, white)] if middle is None else [(blackpoint, black), (midpoint, middle), (whitepoint, white)]
    tables = [[], [], []]
    for value in range(256):
        for channel in range(3):
            if value <= stops[0][0]:
                result = stops[0][1][channel]
            elif value >= stops[-1][0]:
                result = stops[-1][1][channel]
            else:
                for (start, first), (end, second) in zip(stops, stops[1:]):
                    if value < end:
                        result = first[channel] + (value - start) * (second[channel] - first[channel]) // (end - start)
                        break
            tables[channel].append(result)
    return Image.merge('RGB', [image.point(table) for table in tables])


def autocontrast(image, cutoff=0, ignore=None, mask=None, preserve_tone=False):
    histogram = (image.convert('L') if preserve_tone else image).histogram(mask)
    lut = []
    for layer in range(0, len(histogram), 256):
        band = histogram[layer:layer + 256]
        if ignore is not None:
            for value in ignore if isinstance(ignore, (list, tuple)) else (ignore,):
                band[value] = 0
        if cutoff:
            low_cut, high_cut = cutoff if isinstance(cutoff, tuple) else (cutoff, cutoff)
            total = sum(band)
            for cut, order in ((total * low_cut // 100, range(256)), (total * high_cut // 100, range(255, -1, -1))):
                for value in order:
                    removed = min(cut, band[value])
                    band[value] -= removed
                    cut -= removed
                    if cut <= 0:
                        break
        used = [value for value, count in enumerate(band) if count]
        low, high = (used[0], used[-1]) if used else (0, 0)
        if high <= low:
            lut.extend(range(256))
        else:
            scale = 255.0 / (high - low)
            lut.extend(max(0, min(255, int(value * scale - low * scale))) for value in range(256))
    return _lut(image, lut)


def equalize(image, mask=None):
    if image.mode == 'P':
        image = image.convert('RGB')
    histogram = image.histogram(mask)
    lut = []
    for layer in range(0, len(histogram), 256):
        used = [count for count in histogram[layer:layer + 256] if count]
        step = (functools.reduce(int.__add__, used) - used[-1]) // 255 if len(used) > 1 else 0
        if not step:
            lut.extend(range(256))
            continue
        total = step // 2
        for value in range(256):
            lut.append(min(255, total // step))
            total += histogram[layer + value]
    return _lut(image, lut)


def _fitted(image, size, larger):
    image_ratio, target_ratio = image.width / image.height, size[0] / size[1]
    if image_ratio != target_ratio:
        if (image_ratio > target_ratio) != larger:
            size = size[0], round(image.height / image.width * size[0])
        else:
            size = round(image.width / image.height * size[1]), size[1]
    return size


def contain(image, size, method=Image.Resampling.BICUBIC):
    return image.resize(_fitted(image, size, False), resample=method)


def cover(image, size, method=Image.Resampling.BICUBIC):
    return image.resize(_fitted(image, size, True), resample=method)


def pad(image, size, method=Image.Resampling.BICUBIC, color=None, centering=(0.5, 0.5)):
    resized = contain(image, size, method)
    if resized.size == tuple(size):
        return resized
    result = Image.new(image.mode, size, 0 if color is None else color)
    if resized.palette:
        result.palette = resized.palette.copy()
    result.paste(resized, (round((size[0] - resized.width) * max(0, min(centering[0], 1))), round((size[1] - resized.height) * max(0, min(centering[1], 1)))))
    return result


def crop(image, border=0):
    left, top, right, bottom = _border(border)
    return image.crop((left, top, image.width - right, image.height - bottom))


def scale(image, factor, resample=Image.Resampling.BICUBIC):
    if factor == 1:
        return image.copy()
    if factor <= 0:
        raise ValueError('the factor must be greater than 0')
    return image.resize((round(factor * image.width), round(factor * image.height)), resample)


def _border(border):
    if isinstance(border, tuple):
        if len(border) == 2:
            return border * 2
        return border
    return border, border, border, border


def expand(image, border=0, fill=0):
    left, top, right, bottom = _border(border)
    result = Image.new(image.mode, (left + image.width + right, top + image.height + bottom), _color(fill, image.mode))
    if image.palette:
        result.palette = image.palette.copy()
    result.paste(image, (left, top))
    return result


def fit(image, size, method=Image.Resampling.BICUBIC, bleed=0.0, centering=(0.5, 0.5)):
    center_x, center_y = (value if 0.0 <= value <= 1.0 else 0.5 for value in centering)
    if not 0.0 <= bleed < 0.5:
        bleed = 0.0
    margin_x, margin_y = bleed * image.width, bleed * image.height
    live_width, live_height = image.width - margin_x * 2, image.height - margin_y * 2
    live_ratio, output_ratio = live_width / live_height, size[0] / size[1]
    crop_width, crop_height = live_width, live_height
    if live_ratio > output_ratio:
        crop_width = output_ratio * live_height
    elif live_ratio < output_ratio:
        crop_height = live_width / output_ratio
    left, top = margin_x + (live_width - crop_width) * center_x, margin_y + (live_height - crop_height) * center_y
    return image.resize(size, method, box=(left, top, left + crop_width, top + crop_height))


def flip(image):
    return image.transpose(Image.Transpose.FLIP_TOP_BOTTOM)


def mirror(image):
    return image.transpose(Image.Transpose.FLIP_LEFT_RIGHT)


_ORIENTATIONS = {
    2: Image.Transpose.FLIP_LEFT_RIGHT, 3: Image.Transpose.ROTATE_180, 4: Image.Transpose.FLIP_TOP_BOTTOM, 5: Image.Transpose.TRANSPOSE,
    6: Image.Transpose.ROTATE_270, 7: Image.Transpose.TRANSVERSE, 8: Image.Transpose.ROTATE_90}


def exif_transpose(image, *, in_place=False):
    image.load()
    exif = image.getexif()
    method = _ORIENTATIONS.get(exif.get(0x0112, 1))
    if method is None:
        return None if in_place else image.copy()
    result = image.transpose(method)
    target = image if in_place else result
    if in_place:
        image._adopt(result)
    remaining = Image.Exif(exif)
    del remaining[0x0112]
    target._exif = remaining
    target.info = dict(image.info)
    if 'exif' in target.info:
        target.info['exif'] = remaining.tobytes()
    return None if in_place else target
