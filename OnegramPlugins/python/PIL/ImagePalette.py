class ImagePalette:
    def __init__(self, mode='RGB', palette=None):
        self.mode = mode
        self.palette = bytearray(palette or b'')
        self.rawmode = None
        self.dirty = None

    @property
    def colors(self):
        step = len(self.mode)
        result = {}
        for index in range(len(self.palette) // step):
            result.setdefault(tuple(self.palette[index * step:index * step + step]), index)
        return result

    def copy(self):
        return ImagePalette(self.mode, self.palette)

    def tobytes(self):
        return bytes(self.palette)

    tostring = tobytes

    def getdata(self):
        return self.mode, bytes(self.palette)

    def entries(self, mode):
        if mode == self.mode:
            return bytes(self.palette)
        step, count = len(self.mode), len(self.palette) // len(self.mode)
        result = bytearray(b'\xff') * (count * len(mode))
        for channel, name in enumerate(mode):
            if name in self.mode:
                result[channel::len(mode)] = self.palette[self.mode.index(name)::step]
        return bytes(result)

    def getcolor(self, color, image=None):
        color = tuple(color)
        if len(color) != len(self.mode):
            color = color[:3] if self.mode == 'RGB' else (color + (255,))[:4]
        known = self.colors
        if color in known:
            return known[color]
        if len(self.palette) // len(self.mode) >= 256:
            raise ValueError('cannot allocate more than 256 colors')
        self.palette.extend(color)
        return len(self.palette) // len(self.mode) - 1


def raw(rawmode, data):
    return ImagePalette(rawmode, data)


def wedge(mode='RGB'):
    return ImagePalette(mode, bytes(value for value in range(256) for _ in mode))


def random(mode='RGB'):
    import os
    return ImagePalette(mode, os.urandom(256 * len(mode)))
