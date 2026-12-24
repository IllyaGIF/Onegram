import _onegram_imaging as native

from PIL import Image


def _apply(operation, image1, image2, scale=1.0, offset=0):
    image1.load()
    image2.load()
    if image1.mode != image2.mode:
        raise ValueError('images do not match')
    if image1.size != image2.size:
        size = tuple(min(pair) for pair in zip(image1.size, image2.size))
        image1, image2 = image1.crop((0, 0) + size), image2.crop((0, 0) + size)
    return image1._derive(native.chop(operation, image1._data, image2._data, float(scale), int(offset)))


def constant(image, value):
    return Image.new('L', image.size, value)


def duplicate(image):
    return image.copy()


def invert(image):
    image.load()
    return image._derive(image._data.translate(bytes(range(255, -1, -1))))


def multiply(image1, image2):
    return _apply(native.MULTIPLY, image1, image2)


def screen(image1, image2):
    return _apply(native.SCREEN, image1, image2)


def difference(image1, image2):
    return _apply(native.DIFFERENCE, image1, image2)


def lighter(image1, image2):
    return _apply(native.LIGHTER, image1, image2)


def darker(image1, image2):
    return _apply(native.DARKER, image1, image2)


def overlay(image1, image2):
    return _apply(native.OVERLAY, image1, image2)


def soft_light(image1, image2):
    return _apply(native.SOFT_LIGHT, image1, image2)


def hard_light(image1, image2):
    return _apply(native.HARD_LIGHT, image1, image2)


def add(image1, image2, scale=1.0, offset=0):
    return _apply(native.ADD, image1, image2, scale, offset)


def subtract(image1, image2, scale=1.0, offset=0):
    return _apply(native.SUBTRACT, image1, image2, scale, offset)


def add_modulo(image1, image2):
    return _apply(native.ADD_MODULO, image1, image2)


def subtract_modulo(image1, image2):
    return _apply(native.SUBTRACT_MODULO, image1, image2)


def logical_and(image1, image2):
    return _apply(native.DARKER, image1, image2)


def logical_or(image1, image2):
    return _apply(native.LIGHTER, image1, image2)


def logical_xor(image1, image2):
    return _apply(native.DIFFERENCE, image1, image2)


def blend(image1, image2, alpha):
    return Image.blend(image1, image2, alpha)


def composite(image1, image2, mask):
    return Image.composite(image1, image2, mask)


def offset(image, xoffset, yoffset=None):
    yoffset = xoffset if yoffset is None else yoffset
    width, height = image.size
    result = image.copy()
    if width and height:
        left, top = xoffset % width, yoffset % height
        for x in (left - width, left):
            for y in (top - height, top):
                result.paste(image, (x, y))
    return result
