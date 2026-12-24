import functools
import math
import struct

import _onegram_imaging as native


class Filter:
    pass


class MultibandFilter(Filter):
    pass


class BuiltinFilter(MultibandFilter):
    def filter(self, image):
        return _convolve(image, *self.filterargs)


def _convolve(image, size, scale, offset, kernel):
    image._require_continuous()
    weights = struct.pack('=%df' % len(kernel), *(value / scale for value in kernel))
    return image._derive(native.convolve(image._data, image._channels, image.width, image.height, weights, size[0], float(offset)))


class Kernel(BuiltinFilter):
    name = 'Kernel'

    def __init__(self, size, kernel, scale=None, offset=0):
        if scale is None:
            scale = functools.reduce(lambda total, value: total + value, kernel)
        if tuple(size) not in ((3, 3), (5, 5)) or size[0] * size[1] != len(kernel):
            raise ValueError('not enough coefficients in kernel')
        self.filterargs = tuple(size), scale, offset, tuple(kernel)


class RankFilter(Filter):
    name = 'Rank'

    def __init__(self, size, rank):
        self.size = size
        self.rank = rank

    def filter(self, image):
        image._require_continuous()
        return image._derive(native.rank(image._data, image._channels, image.width, image.height, self.size, self.rank))


class MedianFilter(RankFilter):
    name = 'Median'

    def __init__(self, size=3):
        super().__init__(size, size * size // 2)


class MinFilter(RankFilter):
    name = 'Min'

    def __init__(self, size=3):
        super().__init__(size, 0)


class MaxFilter(RankFilter):
    name = 'Max'

    def __init__(self, size=3):
        super().__init__(size, size * size - 1)


def _pair(radius):
    values = tuple(radius) if isinstance(radius, (list, tuple)) else (radius, radius)
    if min(values) < 0:
        raise ValueError('radius must be >= 0')
    return tuple(float(value) for value in values)


def _box_radius(sigma, passes):
    if not sigma:
        return 0.0
    variance = sigma * sigma / passes
    whole = math.floor((math.sqrt(12.0 * variance + 1.0) - 1.0) / 2.0)
    fraction = (2 * whole + 1) * (whole * (whole + 1) - 3.0 * variance) / (6.0 * (variance - (whole + 1) ** 2))
    return whole + fraction


def _blur(image, radii, passes):
    image._require_continuous()
    if not any(radii):
        return image.copy()
    return image._derive(native.blur(image._data, image._channels, image.width, image.height, radii[0], radii[1], passes))


class GaussianBlur(MultibandFilter):
    name = 'GaussianBlur'

    def __init__(self, radius=2):
        self.radius = radius

    def filter(self, image):
        return _blur(image, tuple(_box_radius(value, 3) for value in _pair(self.radius)), 3)


class BoxBlur(MultibandFilter):
    name = 'BoxBlur'

    def __init__(self, radius):
        _pair(radius)
        self.radius = radius

    def filter(self, image):
        return _blur(image, _pair(self.radius), 1)


class UnsharpMask(MultibandFilter):
    name = 'UnsharpMask'

    def __init__(self, radius=2, percent=150, threshold=3):
        self.radius = radius
        self.percent = percent
        self.threshold = threshold

    def filter(self, image):
        blurred = GaussianBlur(self.radius).filter(image)
        return image._derive(native.unsharp(image._data, blurred._data, int(self.percent), int(self.threshold)))


class BLUR(BuiltinFilter):
    name = 'Blur'
    filterargs = (5, 5), 16, 0, (1, 1, 1, 1, 1, 1, 0, 0, 0, 1, 1, 0, 0, 0, 1, 1, 0, 0, 0, 1, 1, 1, 1, 1, 1)


class CONTOUR(BuiltinFilter):
    name = 'Contour'
    filterargs = (3, 3), 1, 255, (-1, -1, -1, -1, 8, -1, -1, -1, -1)


class DETAIL(BuiltinFilter):
    name = 'Detail'
    filterargs = (3, 3), 6, 0, (0, -1, 0, -1, 10, -1, 0, -1, 0)


class EDGE_ENHANCE(BuiltinFilter):
    name = 'Edge-enhance'
    filterargs = (3, 3), 2, 0, (-1, -1, -1, -1, 10, -1, -1, -1, -1)


class EDGE_ENHANCE_MORE(BuiltinFilter):
    name = 'Edge-enhance More'
    filterargs = (3, 3), 1, 0, (-1, -1, -1, -1, 9, -1, -1, -1, -1)


class EMBOSS(BuiltinFilter):
    name = 'Emboss'
    filterargs = (3, 3), 1, 128, (-1, 0, 0, 0, 1, 0, 0, 0, 0)


class FIND_EDGES(BuiltinFilter):
    name = 'Find Edges'
    filterargs = (3, 3), 1, 0, (-1, -1, -1, -1, 8, -1, -1, -1, -1)


class SHARPEN(BuiltinFilter):
    name = 'Sharpen'
    filterargs = (3, 3), 16, 0, (-2, -2, -2, -2, 32, -2, -2, -2, -2)


class SMOOTH(BuiltinFilter):
    name = 'Smooth'
    filterargs = (3, 3), 13, 0, (1, 1, 1, 1, 5, 1, 1, 1, 1)


class SMOOTH_MORE(BuiltinFilter):
    name = 'Smooth More'
    filterargs = (5, 5), 100, 0, (1, 1, 1, 1, 1, 1, 5, 5, 5, 1, 1, 5, 44, 5, 1, 1, 5, 5, 5, 1, 1, 1, 1, 1, 1)
