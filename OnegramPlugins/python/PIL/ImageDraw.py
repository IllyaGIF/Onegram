import math
import struct

import _onegram_imaging as native

from PIL import Image, ImageFont


class ImageDraw:
    font = None

    def __init__(self, im, mode=None):
        im.load()
        self._image = im
        self.im = im
        self.palette = im.palette
        self._blended = False
        if mode is not None and mode != im.mode:
            if mode == 'RGBA' and im.mode == 'RGB':
                self._blended = True
            else:
                raise ValueError('mode mismatch')
        self.mode = mode or im.mode
        self.fontmode = '1' if im.mode in ('1', 'P') else 'L'
        self.fill = False
        self._default = b'\xff' * im._channels

    def _paint(self, color):
        if color is None:
            return self._default, 255
        alpha = 255
        if self._blended:
            if isinstance(color, str):
                from PIL import ImageColor
                color = ImageColor.getcolor(color, 'RGBA')
            if isinstance(color, (tuple, list)) and len(color) == 4:
                alpha = max(0, min(255, int(color[3])))
        return self._image._ink(color), alpha

    def _surface(self, ink):
        image = self._image
        return image._data, image._channels, image.width, image.height, ink[0], ink[1]

    @staticmethod
    def _points(xy):
        values = list(xy)
        if values and isinstance(values[0], (tuple, list)):
            return [(float(point[0]), float(point[1])) for point in values]
        if len(values) % 2:
            raise ValueError('wrong number of coordinates')
        return [(float(values[index]), float(values[index + 1])) for index in range(0, len(values), 2)]

    def _box(self, xy):
        points = self._points(xy)
        if len(points) != 2:
            raise TypeError('coordinate list must contain exactly 2 coordinates')
        (left, top), (right, bottom) = points
        if right < left:
            raise ValueError('x1 must be greater than or equal to x0')
        if bottom < top:
            raise ValueError('y1 must be greater than or equal to y0')
        return left, top, right, bottom

    def _inks(self, outline, fill):
        outer = self._paint(outline) if outline is not None else None
        inner = self._paint(fill) if fill is not None else None
        if outer is None and inner is None:
            outer = self._paint(None)
        return outer, inner

    def getfont(self):
        if ImageDraw.font is None:
            ImageDraw.font = ImageFont.load_default()
        return ImageDraw.font

    def _polygon(self, points, ink):
        native.polygon(*self._surface(ink), struct.pack('=%df' % (len(points) * 2), *(value for point in points for value in point)))

    def _rectangle(self, left, top, right, bottom, ink):
        if right >= left and bottom >= top:
            left, top, right, bottom = (int(math.floor(value + 0.5)) for value in (left, top, right, bottom))
            region = max(0, left), max(0, top), min(self._image.width, right + 1), min(self._image.height, bottom + 1)
            width, height = region[2] - region[0], region[3] - region[1]
            if width > 0 and height > 0:
                coverage = None if ink[1] == 255 else bytes((ink[1],)) * (width * height)
                native.paste(self._image._data, self._image._channels, self._image.width, self._image.height, region[0], region[1], ink[0], width, height, coverage)

    def _ellipse(self, box, ink, width=0.0, start=0.0, end=0.0, kind=native.ELLIPSE_FULL):
        native.ellipse(*self._surface(ink), box, float(width), float(start), float(end), kind)

    def rectangle(self, xy, fill=None, outline=None, width=1):
        left, top, right, bottom = self._box(xy)
        outer, inner = self._inks(outline, fill)
        if inner is not None:
            self._rectangle(left, top, right, bottom, inner)
        if outer is not None and width:
            if width * 2 >= right - left + 1 or width * 2 >= bottom - top + 1:
                self._rectangle(left, top, right, bottom, outer)
                return
            self._rectangle(left, top, right, top + width - 1, outer)
            self._rectangle(left, bottom - width + 1, right, bottom, outer)
            self._rectangle(left, top + width, left + width - 1, bottom - width, outer)
            self._rectangle(right - width + 1, top + width, right, bottom - width, outer)

    def rounded_rectangle(self, xy, radius=0, fill=None, outline=None, width=1, *, corners=None):
        left, top, right, bottom = self._box(xy)
        corners = corners or (True, True, True, True)
        limit = min(right - left + 1, bottom - top + 1) / 2.0
        radius = min(float(radius), limit)
        if radius <= 0 or not any(corners):
            self.rectangle((left, top, right, bottom), fill, outline, width)
            return
        outer, inner = self._inks(outline, fill)
        if inner is not None:
            self._mask(self._rounded_mask((left, top, right, bottom), radius, corners), (left, top), inner)
        if outer is not None and width:
            shape = self._rounded_mask((left, top, right, bottom), radius, corners)
            hole = left + width, top + width, right - width, bottom - width
            if hole[2] >= hole[0] and hole[3] >= hole[1]:
                cut = self._rounded_mask(hole, max(0.0, radius - width), corners)
                shape.paste(0, (int(width), int(width)), cut)
            self._mask(shape, (left, top), outer)

    @staticmethod
    def _rounded_mask(box, radius, corners):
        width, height = int(math.floor(box[2] - box[0] + 1.5)), int(math.floor(box[3] - box[1] + 1.5))
        mask = Image.new('L', (max(1, width), max(1, height)), 255)
        if radius <= 0:
            return mask
        side = int(math.ceil(radius))
        diameter = radius * 2.0
        spots = ((0, 0, 0.0, 0.0), (width - side, 0, width - diameter, 0.0), (width - side, height - side, width - diameter, height - diameter),
                 (0, height - side, 0.0, height - diameter))
        draw = ImageDraw(mask)
        for enabled, (x, y, _center_x, _center_y) in zip(corners, spots):
            if enabled:
                draw.rectangle((x, y, x + side - 1, y + side - 1), fill=0)
        for enabled, (_x, _y, ellipse_x, ellipse_y) in zip(corners, spots):
            if enabled:
                draw._ellipse((ellipse_x, ellipse_y, ellipse_x + diameter - 1, ellipse_y + diameter - 1), (b'\xff', 255))
        return mask

    def _mask(self, mask, position, ink):
        if ink[1] != 255:
            mask = mask.point([value * ink[1] // 255 for value in range(256)])
        x, y = (int(math.floor(value + 0.5)) for value in position)
        if mask.width and mask.height:
            native.paste(self._image._data, self._image._channels, self._image.width, self._image.height, x, y, ink[0], mask.width, mask.height, mask._data)

    def ellipse(self, xy, fill=None, outline=None, width=1):
        box = self._box(xy)
        outer, inner = self._inks(outline, fill)
        if inner is not None:
            self._ellipse(box, inner)
        if outer is not None and outer != inner and width:
            self._ellipse(box, outer, width)

    def circle(self, xy, radius, fill=None, outline=None, width=1):
        self.ellipse((xy[0] - radius, xy[1] - radius, xy[0] + radius, xy[1] + radius), fill, outline, width)

    def arc(self, xy, start, end, fill=None, width=1):
        if width:
            self._ellipse(self._box(xy), self._paint(fill), max(1, width), start, end, native.ELLIPSE_ARC)

    def _edge_points(self, box, start, end):
        center = (box[0] + box[2]) / 2.0, (box[1] + box[3]) / 2.0
        radii = (box[2] - box[0]) / 2.0, (box[3] - box[1]) / 2.0
        return center, [(center[0] + math.cos(math.radians(angle)) * radii[0], center[1] + math.sin(math.radians(angle)) * radii[1]) for angle in (start, end)]

    def chord(self, xy, start, end, fill=None, outline=None, width=1):
        box = self._box(xy)
        outer, inner = self._inks(outline, fill)
        if inner is not None:
            self._ellipse(box, inner, 0, start, end, native.ELLIPSE_CHORD)
        if outer is not None and outer != inner and width:
            self._ellipse(box, outer, width, start, end, native.ELLIPSE_ARC)
            self._segments(self._edge_points(box, start, end)[1], outer, width)

    def pieslice(self, xy, start, end, fill=None, outline=None, width=1):
        box = self._box(xy)
        outer, inner = self._inks(outline, fill)
        if inner is not None:
            self._ellipse(box, inner, 0, start, end, native.ELLIPSE_PIESLICE)
        if outer is not None and outer != inner and width:
            self._ellipse(box, outer, width, start, end, native.ELLIPSE_ARC)
            center, edges = self._edge_points(box, start, end)
            if abs(end - start) < 360:
                self._segments([edges[0], center, edges[1]], outer, width)

    def _segments(self, points, ink, width):
        width = max(1, int(width))
        for (x0, y0), (x1, y1) in zip(points, points[1:]):
            if width == 1:
                native.line(*self._surface(ink), int(x0), int(y0), int(x1), int(y1))
                continue
            length = math.hypot(x1 - x0, y1 - y0)
            if not length:
                continue
            half = (width - 1) / 2.0
            dx, dy = (y1 - y0) / length * half, (x1 - x0) / length * half
            self._polygon([(x0 - dx, y0 + dy), (x1 - dx, y1 + dy), (x1 + dx, y1 - dy), (x0 + dx, y0 - dy)], ink)

    def line(self, xy, fill=None, width=0, joint=None):
        points = self._points(xy)
        ink = self._paint(fill)
        self._segments(points, ink, width)
        if joint == 'curve' and width > 4:
            for (x0, y0), (x, y), (x1, y1) in zip(points, points[1:], points[2:]):
                if math.atan2(y - y0, x - x0) != math.atan2(y1 - y, x1 - x):
                    half = (width - 1) / 2.0
                    self._ellipse((x - half, y - half, x + half, y + half), ink)

    def point(self, xy, fill=None):
        ink = self._paint(fill)
        for x, y in self._points(xy):
            self._rectangle(math.floor(x), math.floor(y), math.floor(x), math.floor(y), ink)

    def polygon(self, xy, fill=None, outline=None, width=1):
        points = self._points(xy)
        if len(points) < 2:
            raise TypeError('coordinate list must contain at least 2 coordinates')
        outer, inner = self._inks(outline, fill)
        if inner is not None:
            self._polygon(points, inner)
        if outer is not None and outer != inner and width:
            self._segments(points + points[:1], outer, width)

    def regular_polygon(self, bounding_circle, n_sides, rotation=0, fill=None, outline=None, width=1):
        if len(bounding_circle) == 3:
            x, y, radius = bounding_circle
        else:
            (x, y), radius = bounding_circle
        if n_sides < 3:
            raise ValueError('n_sides should be an int > 2')
        offset = 90.0 + 180.0 / n_sides + rotation if n_sides % 2 == 0 else 90.0 + rotation
        points = [(x + radius * math.cos(math.radians(offset + 360.0 / n_sides * index)), y - radius * math.sin(math.radians(offset + 360.0 / n_sides * index)))
                  for index in range(n_sides)]
        self.polygon(points, fill, outline, width)

    def bitmap(self, xy, bitmap, fill=None):
        bitmap.load()
        mask = bitmap if bitmap.mode in ('1', 'L') else bitmap.getchannel('A') if bitmap.mode in ('RGBA', 'LA') else bitmap.convert('L')
        self._mask(mask, xy, self._paint(fill))

    def _font(self, font, size):
        if font is not None:
            return font
        return ImageFont.load_default(size) if size is not None else self.getfont()

    def _draw_line(self, xy, text, font, ink, stroke_width, features, anchor, embedded_color):
        if isinstance(font, ImageFont.TransposedFont):
            self._mask(font.getmask(text, 'L', features=features, stroke_width=stroke_width), xy, ink)
            return
        whole = math.floor(xy[0]), math.floor(xy[1])
        start = xy[0] - whole[0], xy[1] - whole[1]
        colored = embedded_color and not stroke_width and self._image._channels >= 3
        mask, offset = font.getmask2(text, 'RGBA' if colored else self.fontmode, features=features, stroke_width=stroke_width, anchor=anchor,
                                      ink=tuple(ink[0][:3]) if colored else 0, start=start)
        position = whole[0] + offset[0], whole[1] + offset[1]
        if not colored:
            self._mask(mask, position, ink)
            return
        if mask.width and mask.height:
            coverage = mask.getchannel('A').point([value * ink[1] // 255 for value in range(256)])
            self._image.paste(Image.Image._create('RGBA', mask.size, native.alpha_scale(mask._data, True)).convert('RGB'), position, coverage)

    def text(self, xy, text, fill=None, font=None, anchor=None, spacing=4, align='left', direction=None, features=None, language=None,
             stroke_width=0, stroke_fill=None, embedded_color=False, *arguments, **options):
        font = self._font(font, options.get('font_size'))
        if '\n' in text if isinstance(text, str) else b'\n' in text:
            self.multiline_text(xy, text, fill, font, anchor, spacing, align, direction, features, language, stroke_width, stroke_fill, embedded_color)
            return
        ink = self._paint(fill)
        if stroke_width:
            border = self._paint(stroke_fill) if stroke_fill is not None else ink
            self._draw_line(xy, text, font, border, stroke_width, features, anchor, False)
            if stroke_fill is None:
                return
        self._draw_line(xy, text, font, ink, 0, features, anchor, embedded_color)

    def _lines(self, xy, text, font, anchor, spacing, align, features, stroke_width):
        anchor = anchor or 'la'
        if len(anchor) != 2:
            raise ValueError('anchor must be a 2 character string')
        if anchor[1] in 'tb':
            raise ValueError('anchor not supported for multiline text')
        lines = text.split('\n' if isinstance(text, str) else b'\n')
        spacing_line = self.textbbox((0, 0), 'A', font, stroke_width=stroke_width)[3] + stroke_width + spacing
        widths = [self.textlength(line, font, features=features) for line in lines]
        maximum = max(widths)
        top = xy[1]
        if anchor[1] == 'm':
            top -= (len(lines) - 1) * spacing_line / 2.0
        elif anchor[1] in 'ds':
            top -= (len(lines) - 1) * spacing_line if anchor[1] == 'd' else 0
        if align not in ('left', 'center', 'right', 'justify'):
            raise ValueError('align must be "left", "center", "right" or "justify"')
        result = []
        for line, width in zip(lines, widths):
            left = xy[0] - {'l': 0, 'm': maximum / 2.0, 'r': maximum}[anchor[0]]
            left += {'center': (maximum - width) / 2.0, 'right': maximum - width}.get(align, 0)
            result.append(((left, top), 'l' + anchor[1], line))
            top += spacing_line
        return result

    def multiline_text(self, xy, text, fill=None, font=None, anchor=None, spacing=4, align='left', direction=None, features=None, language=None,
                       stroke_width=0, stroke_fill=None, embedded_color=False, *, font_size=None):
        font = self._font(font, font_size)
        for position, line_anchor, line in self._lines(xy, text, font, anchor, spacing, align, features, stroke_width):
            self.text(position, line, fill, font, line_anchor, direction=direction, features=features, language=language,
                      stroke_width=stroke_width, stroke_fill=stroke_fill, embedded_color=embedded_color)

    def textlength(self, text, font=None, direction=None, features=None, language=None, embedded_color=False, *, font_size=None):
        if '\n' in text if isinstance(text, str) else b'\n' in text:
            raise ValueError('can\'t measure length of multiline text')
        return self._font(font, font_size).getlength(text, features=features)

    def textbbox(self, xy, text, font=None, anchor=None, spacing=4, align='left', direction=None, features=None, language=None, stroke_width=0,
                 embedded_color=False, *, font_size=None):
        font = self._font(font, font_size)
        if '\n' in text if isinstance(text, str) else b'\n' in text:
            return self.multiline_textbbox(xy, text, font, anchor, spacing, align, direction, features, language, stroke_width, embedded_color)
        left, top, right, bottom = font.getbbox(text, features=features, stroke_width=stroke_width, anchor=anchor)
        return left + xy[0], top + xy[1], right + xy[0], bottom + xy[1]

    def multiline_textbbox(self, xy, text, font=None, anchor=None, spacing=4, align='left', direction=None, features=None, language=None, stroke_width=0,
                           embedded_color=False, *, font_size=None):
        font = self._font(font, font_size)
        boxes = [self.textbbox(position, line, font, line_anchor, features=features, stroke_width=stroke_width)
                 for position, line_anchor, line in self._lines(xy, text, font, anchor, spacing, align, features, stroke_width)]
        return min(box[0] for box in boxes), min(box[1] for box in boxes), max(box[2] for box in boxes), max(box[3] for box in boxes)

    def textsize(self, text, font=None, spacing=4, direction=None, features=None, language=None, stroke_width=0):
        if '\n' in text:
            return self.multiline_textsize(text, font, spacing, direction, features, language, stroke_width)
        return self._font(font, None).getsize(text, direction, features, language, stroke_width)

    def multiline_textsize(self, text, font=None, spacing=4, direction=None, features=None, language=None, stroke_width=0):
        return self._font(font, None).getsize_multiline(text, direction, spacing, features, language, stroke_width)


def Draw(im, mode=None):
    return ImageDraw(im, mode)


def floodfill(image, xy, value, border=None, thresh=0):
    image.load()
    native.flood_fill(image._data, image._channels, image.width, image.height, int(xy[0]), int(xy[1]), image._ink(value),
                      image._ink(border) if border is not None else None, int(thresh))
