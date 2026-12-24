#!/usr/bin/env python3
import math
import struct
import sys
import zlib
from pathlib import Path

SAMPLES = 4


def clamp(value, low=0.0, high=1.0):
    return max(low, min(high, value))


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a)))


def ramp(stops, t):
    t = clamp(t)
    for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
        if t <= p1:
            return mix(c0, c1, 0.0 if p1 == p0 else (t - p0) / (p1 - p0))
    return stops[-1][1]


def rounded_rect(x, y, left, top, right, bottom, radius):
    cx = min(max(x, left + radius), right - radius)
    cy = min(max(y, top + radius), bottom - radius)
    return math.hypot(x - cx, y - cy) - radius


def over(dst, color, alpha):
    if alpha <= 0.0:
        return dst
    r, g, b, a = dst
    out_a = alpha + a * (1.0 - alpha)
    if out_a <= 0.0:
        return (0.0, 0.0, 0.0, 0.0)
    blend = lambda s, d: (s * alpha + d * a * (1.0 - alpha)) / out_a
    return (blend(color[0], r), blend(color[1], g), blend(color[2], b), out_a)


def render(width, height, scale, shade, samples=SAMPLES):
    pixels = []
    step = 1.0 / samples
    for py in range(height):
        row = []
        for px in range(width):
            acc = [0.0, 0.0, 0.0, 0.0]
            for sy in range(samples):
                for sx in range(samples):
                    x = (px + (sx + 0.5) * step) / scale
                    y = (py + (sy + 0.5) * step) / scale
                    r, g, b, a = shade(x, y)
                    acc[0] += r * a
                    acc[1] += g * a
                    acc[2] += b * a
                    acc[3] += a
            n = samples * samples
            alpha = acc[3] / n
            if alpha > 0.0:
                color = tuple(acc[i] / acc[3] for i in range(3))
            else:
                color = (0.0, 0.0, 0.0)
            row.append(tuple(int(round(clamp(c) * 255.0)) for c in color + (alpha,)))
        pixels.append(row)
    return pixels


def write_png(path, pixels):
    height = len(pixels)
    width = len(pixels[0])
    raw = b''.join(b'\x00' + bytes(v for p in row for v in p) for row in pixels)

    def chunk(kind, data):
        body = kind + data
        return struct.pack('>I', len(data)) + body + struct.pack('>I', zlib.crc32(body) & 0xffffffff)

    data = b'\x89PNG\r\n\x1a\n'
    data += chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0))
    data += chunk(b'IDAT', zlib.compress(raw, 9))
    data += chunk(b'IEND', b'')
    path.write_bytes(data)


def bubble_shape(x, y, tail_right):
    if not tail_right:
        x = 43.0 - x
    body = rounded_rect(x, y, 1.5, 1.5, 32.5, 25.2, 11.5)
    tail = 1.0
    if 24.0 <= x <= 38.8 and 19.0 <= y <= 26.7:
        u = (x - 24.0) / 14.8
        upper = 19.0 + 7.6 * u * u
        lower = 25.0 + 1.6 * u
        if upper <= y <= lower:
            tail = -min(y - upper, lower - y)
    return min(body, tail)


def bubble_shader(tail_right, palette):
    top, middle, bottom, rim, border, gloss_top, gloss_bottom = palette

    def shade(x, y):
        color = (0.0, 0.0, 0.0, 0.0)
        shadow = bubble_shape(x, y - 0.5, tail_right)
        if shadow < 0.0:
            color = over(color, (0.0, 0.0, 0.0), 0.10)
        d = bubble_shape(x, y, tail_right)
        if d >= 0.0:
            return color
        t = (y - 1.5) / 25.0
        fill = ramp([(0.0, top), (0.55, middle), (0.85, bottom), (1.0, rim)], t)
        color = over(color, fill, 1.0)
        gx = 17.0 if tail_right else 43.0 - 17.0
        gloss = ((x - gx) / 11.5) ** 2 + ((y - 7.0) / 5.4) ** 2
        if gloss < 1.0 and y < 12.0:
            g = ramp([(0.0, gloss_top), (1.0, gloss_bottom)], (y - 1.6) / 10.4)
            edge = clamp((1.0 - gloss) * 6.0)
            color = over(color, g[:3], g[3] * edge)
        if d > -0.75:
            color = over(color, border, 0.7)
        return color

    return shade


def field_shader(x, y):
    d = rounded_rect(x, y, 0.5, 0.5, 29.5, 26.0, 12.75)
    if d >= 0.0:
        lower = rounded_rect(x, y - 0.5, 0.5, 0.5, 29.5, 26.0, 12.75)
        if lower < 0.0:
            return (1.0, 1.0, 1.0, 0.55)
        return (0.0, 0.0, 0.0, 0.0)
    t = clamp(y / 26.0)
    edge = ramp([(0.0, (0.34, 0.34, 0.35)), (0.5, (0.47, 0.47, 0.48)), (1.0, (0.66, 0.66, 0.67))], t)
    color = over((0.0, 0.0, 0.0, 0.0), (0.96, 0.96, 0.96), 1.0)
    inner = -d
    if inner < 3.0:
        depth = clamp(1.0 - inner / 3.0) * clamp(1.0 - t * 1.4)
        color = over(color, (0.55, 0.55, 0.56), depth * 0.55)
    if inner < 1.0:
        color = over(color, edge, 1.0)
    return color


def toolbar_shader(x, y):
    if y < 0.5:
        return (0.65, 0.65, 0.66, 1.0)
    if y < 1.0:
        return (0.96, 0.96, 0.97, 1.0)
    return ramp([(0.0, (0.93, 0.93, 0.94, 1.0)), (1.0, (0.77, 0.78, 0.80, 1.0))], (y - 1.0) / 39.0)


def saved_messages_shader(x, y):
    color = ramp([(0.0, (0.45, 0.70, 0.86)), (1.0, (0.05, 0.36, 0.58))], y / 412.0)
    left, right, top, bottom, notch, radius = 136.0, 276.0, 92.0, 322.0, 268.0, 14.0
    if left <= x <= right and top <= y <= bottom:
        inside = True
        if y < top + radius:
            corner_x = left + radius if x < left + radius else (right - radius if x > right - radius else x)
            inside = math.hypot(x - corner_x, y - (top + radius)) <= radius or left + radius <= x <= right - radius
        centre = (left + right) * 0.5
        cut = notch + (bottom - notch) * abs(x - centre) / (centre - left)
        if y > cut:
            inside = False
        if inside:
            return (1.0, 1.0, 1.0, 1.0)
    return color + (1.0,)


OUTGOING = (
    (0.86, 0.95, 0.70),
    (0.64, 0.84, 0.25),
    (0.58, 0.83, 0.17),
    (0.70, 0.87, 0.40),
    (0.36, 0.48, 0.22),
    (1.0, 1.0, 1.0, 0.85),
    (1.0, 1.0, 1.0, 0.12),
)

INCOMING = (
    (0.98, 0.98, 0.98),
    (0.86, 0.86, 0.86),
    (0.88, 0.88, 0.88),
    (0.97, 0.97, 0.97),
    (0.48, 0.48, 0.50),
    (1.0, 1.0, 1.0, 0.9),
    (1.0, 1.0, 1.0, 0.15),
)

RETINA = ((1, ''), (2, '@2x'))

ASSETS = (
    ('bubbleMine', (43, 32), bubble_shader(True, OUTGOING), RETINA, SAMPLES),
    ('bubbleSomeone', (43, 32), bubble_shader(False, INCOMING), RETINA, SAMPLES),
    ('textbg', (30, 27), field_shader, RETINA, SAMPLES),
    ('toolbarbg', (4, 40), toolbar_shader, RETINA, SAMPLES),
    ('SavedMessagesAvatar', (412, 412), saved_messages_shader, ((1, ''),), 2),
)


def main():
    root = Path(__file__).resolve().parents[1]
    output = Path(sys.argv[1]) if len(sys.argv) > 1 else root / 'Telegraph/Resources/ClassicIOS6'
    output.mkdir(parents=True, exist_ok=True)
    for name, (width, height), shader, scales, samples in ASSETS:
        for scale, suffix in scales:
            pixels = render(width * scale, height * scale, scale, shader, samples)
            write_png(output / (name + suffix + '.png'), pixels)


if __name__ == '__main__':
    main()
