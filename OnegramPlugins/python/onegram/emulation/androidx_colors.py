import colorsys
import math

from onegram.jvm import JavaObject, java_class


def _channel(value, shift):
    return (int(value) >> shift) & 255


def _argb(alpha, red, green, blue):
    return ((int(alpha) & 255) << 24) | ((int(red) & 255) << 16) | ((int(green) & 255) << 8) | (int(blue) & 255)


def _clamp(value, minimum, maximum):
    return max(minimum, min(maximum, value))


@java_class('androidx.core.graphics.ColorUtils')
class ColorUtils(JavaObject):
    @staticmethod
    def setAlphaComponent(color, alpha):
        if not 0 <= int(alpha) <= 255:
            from onegram.emulation.java_lang import IllegalArgumentException
            raise IllegalArgumentException('alpha must be between 0 and 255')
        return (int(color) & 0xFFFFFF) | (int(alpha) << 24)

    @staticmethod
    def blendARGB(first, second, ratio):
        ratio = float(ratio)
        return _argb(*(round(_channel(first, shift) * (1 - ratio) + _channel(second, shift) * ratio) for shift in (24, 16, 8, 0)))

    @staticmethod
    def compositeColors(foreground, background):
        fg_alpha = _channel(foreground, 24)
        bg_alpha = _channel(background, 24)
        out = 255 - ((255 - bg_alpha) * (255 - fg_alpha) // 255)
        if not out:
            return 0
        components = [out]
        for shift in (16, 8, 0):
            numerator = _channel(foreground, shift) * 255 * fg_alpha + _channel(background, shift) * bg_alpha * (255 - fg_alpha)
            components.append(numerator // (out * 255))
        return _argb(*components)

    @staticmethod
    def calculateLuminance(color):
        red = _channel(color, 16) / 255.0
        green = _channel(color, 8) / 255.0
        blue = _channel(color, 0) / 255.0
        linear = lambda value: value / 12.92 if value < 0.04045 else ((value + 0.055) / 1.055) ** 2.4
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)

    @staticmethod
    def calculateContrast(foreground, background):
        if _channel(background, 24) != 255:
            from onegram.emulation.java_lang import IllegalArgumentException
            raise IllegalArgumentException('background must be opaque')
        if _channel(foreground, 24) < 255:
            foreground = ColorUtils.compositeColors(foreground, background)
        l1 = ColorUtils.calculateLuminance(foreground) + 0.05
        l2 = ColorUtils.calculateLuminance(background) + 0.05
        return max(l1, l2) / min(l1, l2)

    @staticmethod
    def RGBToHSL(red, green, blue, result):
        hue, lightness, saturation = colorsys.rgb_to_hls(int(red) / 255.0, int(green) / 255.0, int(blue) / 255.0)
        result[0], result[1], result[2] = hue * 360.0, saturation, lightness

    @staticmethod
    def colorToHSL(color, result):
        ColorUtils.RGBToHSL(_channel(color, 16), _channel(color, 8), _channel(color, 0), result)

    @staticmethod
    def HSLToColor(hsl):
        red, green, blue = colorsys.hls_to_rgb((float(hsl[0]) % 360) / 360.0, _clamp(float(hsl[2]), 0, 1), _clamp(float(hsl[1]), 0, 1))
        return _argb(255, round(red * 255), round(green * 255), round(blue * 255))

    @staticmethod
    def blendHSL(first, second, ratio, result):
        ratio = float(ratio)
        hue_a, hue_b = float(first[0]), float(second[0])
        delta = (hue_b - hue_a + 540.0) % 360.0 - 180.0
        result[0] = (hue_a + delta * ratio) % 360.0
        result[1] = first[1] + (second[1] - first[1]) * ratio
        result[2] = first[2] + (second[2] - first[2]) * ratio

    @staticmethod
    def RGBToXYZ(red, green, blue, result):
        components = []
        for color in (red, green, blue):
            channel = int(color) / 255.0
            components.append((channel / 12.92 if channel < 0.04045 else ((channel + 0.055) / 1.055) ** 2.4) * 100)
        r, g, b = components
        result[0] = r * 0.4124 + g * 0.3576 + b * 0.1805
        result[1] = r * 0.2126 + g * 0.7152 + b * 0.0722
        result[2] = r * 0.0193 + g * 0.1192 + b * 0.9505

    @staticmethod
    def colorToXYZ(color, result):
        ColorUtils.RGBToXYZ(_channel(color, 16), _channel(color, 8), _channel(color, 0), result)

    @staticmethod
    def XYZToColor(x, y, z):
        x, y, z = float(x) / 100, float(y) / 100, float(z) / 100
        components = (x * 3.2406 - y * 1.5372 - z * 0.4986,
                      -x * 0.9689 + y * 1.8758 + z * 0.0415,
                      x * 0.0557 - y * 0.2040 + z * 1.0570)
        encoded = [(1.055 * max(0, c) ** (1 / 2.4) - 0.055) if c > 0.0031308 else 12.92 * max(0, c) for c in components]
        return _argb(255, *(round(_clamp(c, 0, 1) * 255) for c in encoded))
