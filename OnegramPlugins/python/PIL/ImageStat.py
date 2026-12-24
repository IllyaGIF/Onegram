import functools
import math


class Stat:
    def __init__(self, image_or_list, mask=None):
        self.h = image_or_list if isinstance(image_or_list, list) else image_or_list.histogram(mask)
        self.bands = list(range(len(self.h) // 256))

    def _bands(self):
        return [self.h[index * 256:index * 256 + 256] for index in self.bands]

    @functools.cached_property
    def extrema(self):
        result = []
        for band in self._bands():
            used = [value for value, count in enumerate(band) if count]
            result.append((used[0], used[-1]) if used else (255, 0))
        return result

    @functools.cached_property
    def count(self):
        return [sum(band) for band in self._bands()]

    @functools.cached_property
    def sum(self):
        return [float(sum(value * count for value, count in enumerate(band))) for band in self._bands()]

    @functools.cached_property
    def sum2(self):
        return [float(sum(value * value * count for value, count in enumerate(band))) for band in self._bands()]

    @functools.cached_property
    def mean(self):
        return [total / count if count else 0.0 for total, count in zip(self.sum, self.count)]

    @functools.cached_property
    def median(self):
        result = []
        for band, count in zip(self._bands(), self.count):
            passed = 0
            for value, amount in enumerate(band):
                passed += amount
                if passed > count // 2:
                    break
            result.append(value)
        return result

    @functools.cached_property
    def rms(self):
        return [math.sqrt(total / count) if count else 0.0 for total, count in zip(self.sum2, self.count)]

    @functools.cached_property
    def var(self):
        return [(square - total * total / count) / count if count else 0.0 for square, total, count in zip(self.sum2, self.sum, self.count)]

    @functools.cached_property
    def stddev(self):
        return [math.sqrt(value) for value in self.var]


Global = Stat
