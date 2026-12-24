import math

from onegram import jvm
from onegram.emulation.java_lang_core import Character, float32, utf16
from onegram.jcollections import jstr
from onegram.jvm import JavaObject, java_class

_ALPHABET = 'AACAAAAHAAALMAAAQASTAVAAAZaacaaaahaaalmaaaqastava.az0123456789-,'
_POW10 = [math.pow(10, index) for index in range(128)]
_DIGITS = '0123456789'
_NONZERO = '123456789'


def _graphics(name):
    return jvm.python_class('android.graphics.' + name)


@java_class('org.telegram.messenger.SvgHelper$ParserHelper')
class ParserHelper(JavaObject):
    def __init__(self, text, pos):
        self._s = utf16(jstr(text))
        self.pos = int(pos)
        self._n = len(self._s)
        self._current = self._s[self.pos]

    def _read(self):
        if self.pos < self._n:
            self.pos += 1
        if self.pos == self._n:
            return '\0'
        return self._s[self.pos]

    def skipWhitespace(self):
        while self.pos < self._n and Character.isWhitespace(self._s[self.pos]):
            self.advance()

    def skipNumberSeparator(self):
        while self.pos < self._n and self._s[self.pos] in ' ,\n\t':
            self.advance()

    def advance(self):
        self._current = self._read()

    def _unexpected(self, char):
        raise jvm.python_class('java.lang.RuntimeException')("Unexpected char '" + char + "'.")

    def parseFloat(self):
        mant = 0
        mant_dig = 0
        mant_positive = True
        mant_read = False
        exp = 0
        exp_dig = 0
        exp_adj = 0
        exp_positive = True
        if self._current == '-':
            mant_positive = False
            self._current = self._read()
        elif self._current == '+':
            self._current = self._read()
        current = self._current
        if current == '.':
            pass
        elif current in _DIGITS:
            mant_read = True
            integral = True
            if current == '0':
                while True:
                    current = self._current = self._read()
                    if current in _NONZERO:
                        break
                    if current in '.eE':
                        integral = False
                        break
                    if current != '0':
                        return 0.0
            if integral:
                while True:
                    if mant_dig < 9:
                        mant_dig += 1
                        mant = mant * 10 + ord(self._current) - 48
                    else:
                        exp_adj += 1
                    self._current = self._read()
                    if self._current not in _DIGITS:
                        break
        else:
            return math.nan
        if self._current == '.':
            self._current = self._read()
            if self._current in _DIGITS:
                fraction = True
                if self._current == '0' and mant_dig == 0:
                    while True:
                        self._current = self._read()
                        exp_adj -= 1
                        if self._current in _NONZERO:
                            break
                        if self._current != '0':
                            if not mant_read:
                                return 0.0
                            fraction = False
                            break
                if fraction:
                    while True:
                        if mant_dig < 9:
                            mant_dig += 1
                            mant = mant * 10 + ord(self._current) - 48
                            exp_adj -= 1
                        self._current = self._read()
                        if self._current not in _DIGITS:
                            break
            elif not mant_read:
                self._unexpected(self._current)
        if self._current in 'eE':
            self._current = self._read()
            if self._current in '-+':
                exp_positive = self._current != '-'
                self._current = self._read()
                if self._current not in _DIGITS:
                    self._unexpected(self._current)
            elif self._current not in _DIGITS:
                self._unexpected(self._current)
            digits = True
            if self._current == '0':
                while True:
                    self._current = self._read()
                    if self._current in _NONZERO:
                        break
                    if self._current != '0':
                        digits = False
                        break
            if digits:
                while True:
                    if exp_dig < 3:
                        exp_dig += 1
                        exp = exp * 10 + ord(self._current) - 48
                    self._current = self._read()
                    if self._current not in _DIGITS:
                        break
        if not exp_positive:
            exp = -exp
        exp += exp_adj
        if not mant_positive:
            mant = -mant
        return self.buildFloat(mant, exp)

    def buildFloat(self, mant, exp):
        mant, exp = int(mant), int(exp)
        if exp < -125 or mant == 0:
            return float32(0.0)
        if exp >= 128:
            return math.inf if mant > 0 else -math.inf
        if exp == 0:
            return float32(mant)
        if mant >= 1 << 26:
            mant += 1
        return float32(mant * _POW10[exp] if exp > 0 else mant / _POW10[-exp])

    def nextFloat(self):
        self.skipWhitespace()
        value = self.parseFloat()
        self.skipNumberSeparator()
        return float32(value)


def _checked_arc_cos(value):
    if value < -1.0:
        return math.pi
    if value > 1.0:
        return 0.0
    return math.acos(value)


def _arc_to_beziers(angle_start, angle_extent):
    segments = int(math.ceil(abs(angle_extent) * 2.0 / math.pi))
    increment = angle_extent / segments
    control = 4.0 / 3.0 * math.sin(increment / 2.0) / (1.0 + math.cos(increment / 2.0))
    coords = jvm.array_type('float')(segments * 6)
    position = 0
    for index in range(segments):
        angle = angle_start + index * increment
        dx, dy = math.cos(angle), math.sin(angle)
        coords[position] = dx - control * dy
        coords[position + 1] = dy + control * dx
        angle += increment
        dx, dy = math.cos(angle), math.sin(angle)
        coords[position + 2] = dx + control * dy
        coords[position + 3] = dy - control * dx
        coords[position + 4] = dx
        coords[position + 5] = dy
        position += 6
    return coords


def _draw_arc(path, last_x, last_y, x, y, rx, ry, angle, large_arc, sweep):
    if last_x == x and last_y == y:
        return
    if rx == 0 or ry == 0:
        path.lineTo(x, y)
        return
    rx, ry = float32(abs(rx)), float32(abs(ry))
    angle_rad = math.radians(math.fmod(angle, 360.0))
    cos_angle, sin_angle = math.cos(angle_rad), math.sin(angle_rad)
    dx2 = (last_x - x) / 2.0
    dy2 = (last_y - y) / 2.0
    x1 = cos_angle * dx2 + sin_angle * dy2
    y1 = -sin_angle * dx2 + cos_angle * dy2
    rx_sq = float(float32(rx * rx))
    ry_sq = float(float32(ry * ry))
    x1_sq = x1 * x1
    y1_sq = y1 * y1
    radii_check = x1_sq / rx_sq + y1_sq / ry_sq
    if radii_check > 0.99999:
        radii_scale = math.sqrt(radii_check) * 1.00001
        rx = float32(radii_scale * rx)
        ry = float32(radii_scale * ry)
        rx_sq = float(float32(rx * rx))
        ry_sq = float(float32(ry * ry))
    sign = -1.0 if large_arc == sweep else 1.0
    sq = (rx_sq * ry_sq - rx_sq * y1_sq - ry_sq * x1_sq) / (rx_sq * y1_sq + ry_sq * x1_sq)
    sq = 0.0 if sq < 0 else sq
    coef = sign * math.sqrt(sq)
    cx1 = coef * (rx * y1 / ry)
    cy1 = coef * -(ry * x1 / rx)
    sx2 = (last_x + x) / 2.0
    sy2 = (last_y + y) / 2.0
    cx = sx2 + (cos_angle * cx1 - sin_angle * cy1)
    cy = sy2 + (sin_angle * cx1 + cos_angle * cy1)
    ux = (x1 - cx1) / rx
    uy = (y1 - cy1) / ry
    vx = (-x1 - cx1) / rx
    vy = (-y1 - cy1) / ry
    length = math.sqrt(ux * ux + uy * uy)
    sign = -1.0 if uy < 0 else 1.0
    angle_start = sign * math.acos(ux / length)
    length = math.sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy))
    product = ux * vx + uy * vy
    sign = -1.0 if ux * vy - uy * vx < 0 else 1.0
    angle_extent = sign * _checked_arc_cos(product / length)
    if angle_extent == 0.0:
        path.lineTo(x, y)
        return
    two_pi = math.pi * 2.0
    if not sweep and angle_extent > 0:
        angle_extent -= two_pi
    elif sweep and angle_extent < 0:
        angle_extent += two_pi
    angle_extent = math.fmod(angle_extent, two_pi)
    angle_start = math.fmod(angle_start, two_pi)
    points = _arc_to_beziers(angle_start, angle_extent)
    matrix = _graphics('Matrix')()
    matrix.postScale(rx, ry)
    matrix.postRotate(angle)
    matrix.postTranslate(float32(cx), float32(cy))
    matrix.mapPoints(points)
    points[len(points) - 2] = x
    points[len(points) - 1] = y
    for index in range(0, len(points), 6):
        path.cubicTo(points[index], points[index + 1], points[index + 2], points[index + 3], points[index + 4], points[index + 5])


_IMPLICIT_REPEAT = frozenset('cClLsShHvVqQaAtT')


@java_class('org.telegram.messenger.SvgHelper')
class SvgHelper(JavaObject):
    ParserHelper = ParserHelper

    @staticmethod
    def decompress(encoded):
        try:
            path = ['M']
            for value in encoded:
                number = int(value) & 0xff
                if number >= 192:
                    path.append(_ALPHABET[number - 192])
                else:
                    if number >= 128:
                        path.append(',')
                    elif number >= 64:
                        path.append('-')
                    path.append(str(number & 63))
            path.append('z')
            return ''.join(path)
        except Exception as error:
            from onegram.emulation.telegram_messenger import FileLog
            FileLog.e(error)
        return ''

    @staticmethod
    def doPath(text):
        from onegram.emulation.telegram_messenger import ApplicationLoader
        path_class = _graphics('Path')
        if ApplicationLoader.isAndroidTestEnvironment():
            return path_class()
        helper = ParserHelper(text, 0)
        n = helper._n
        source = helper._s
        helper.skipWhitespace()
        p = path_class()
        last_x = last_y = last_x1 = last_y1 = float32(0.0)
        sub_start_x = sub_start_y = float32(0.0)
        previous = '\0'
        while helper.pos < n:
            command = source[helper.pos]
            if command in '-+0123456789.' and previous in 'mM':
                command = chr(ord(previous) - 1)
            elif command in '-+0123456789.' and previous in _IMPLICIT_REPEAT:
                command = previous
            else:
                helper.advance()
                previous = command
            was_curve = False
            if command in 'Mm':
                x, y = helper.nextFloat(), helper.nextFloat()
                if command == 'm':
                    sub_start_x, sub_start_y = float32(sub_start_x + x), float32(sub_start_y + y)
                    p.rMoveTo(x, y)
                    last_x, last_y = float32(last_x + x), float32(last_y + y)
                else:
                    sub_start_x, sub_start_y = x, y
                    p.moveTo(x, y)
                    last_x, last_y = x, y
            elif command in 'Zz':
                p.close()
                p.moveTo(sub_start_x, sub_start_y)
                last_x = last_x1 = sub_start_x
                last_y = last_y1 = sub_start_y
                was_curve = True
            elif command in 'Ll':
                x, y = helper.nextFloat(), helper.nextFloat()
                if command == 'l':
                    p.rLineTo(x, y)
                    last_x, last_y = float32(last_x + x), float32(last_y + y)
                else:
                    p.lineTo(x, y)
                    last_x, last_y = x, y
            elif command in 'Hh':
                x = helper.nextFloat()
                if command == 'h':
                    p.rLineTo(x, 0.0)
                    last_x = float32(last_x + x)
                else:
                    p.lineTo(x, last_y)
                    last_x = x
            elif command in 'Vv':
                y = helper.nextFloat()
                if command == 'v':
                    p.rLineTo(0.0, y)
                    last_y = float32(last_y + y)
                else:
                    p.lineTo(last_x, y)
                    last_y = y
            elif command in 'Cc':
                was_curve = True
                x1, y1, x2, y2, x, y = (helper.nextFloat() for _ in range(6))
                if command == 'c':
                    x1, x2, x = float32(x1 + last_x), float32(x2 + last_x), float32(x + last_x)
                    y1, y2, y = float32(y1 + last_y), float32(y2 + last_y), float32(y + last_y)
                p.cubicTo(x1, y1, x2, y2, x, y)
                last_x1, last_y1, last_x, last_y = x2, y2, x, y
            elif command in 'Ss':
                was_curve = True
                x2, y2, x, y = (helper.nextFloat() for _ in range(4))
                if command == 's':
                    x2, x = float32(x2 + last_x), float32(x + last_x)
                    y2, y = float32(y2 + last_y), float32(y + last_y)
                x1 = float32(float32(2 * last_x) - last_x1)
                y1 = float32(float32(2 * last_y) - last_y1)
                p.cubicTo(x1, y1, x2, y2, x, y)
                last_x1, last_y1, last_x, last_y = x2, y2, x, y
            elif command in 'Aa':
                rx, ry, theta = helper.nextFloat(), helper.nextFloat(), helper.nextFloat()
                large_arc = int(helper.nextFloat()) == 1
                sweep_arc = int(helper.nextFloat()) == 1
                x, y = helper.nextFloat(), helper.nextFloat()
                if command == 'a':
                    x, y = float32(x + last_x), float32(y + last_y)
                _draw_arc(p, last_x, last_y, x, y, rx, ry, theta, large_arc, sweep_arc)
                last_x, last_y = x, y
            elif command in 'Qq':
                was_curve = True
                x1, y1, x, y = (helper.nextFloat() for _ in range(4))
                if command == 'q':
                    x1, y1 = float32(x1 + last_x), float32(y1 + last_y)
                    x, y = float32(x + last_x), float32(y + last_y)
                p.quadTo(x1, y1, x, y)
                last_x1, last_y1, last_x, last_y = x1, y1, x, y
            elif command in 'Tt':
                was_curve = True
                x, y = helper.nextFloat(), helper.nextFloat()
                if command == 't':
                    x, y = float32(x + last_x), float32(y + last_y)
                x1 = float32(float32(2 * last_x) - last_x1)
                y1 = float32(float32(2 * last_y) - last_y1)
                p.quadTo(x1, y1, x, y)
                last_x1, last_y1, last_x, last_y = x1, y1, x, y
            if not was_curve:
                last_x1, last_y1 = last_x, last_y
            helper.skipWhitespace()
        return p
