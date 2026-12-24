import math
import re
import struct

from onegram import jcollections, jvm
from onegram.emulation.android_os import Parcelable
from onegram.emulation.java_lang_core import String, _parse_integer, float32, float_string
from onegram.jvm import JavaObject, java_class

_FLAT_RECT = re.compile('(-?[0-9]+) (-?[0-9]+) (-?[0-9]+) (-?[0-9]+)')
_FLOAT_BITS = struct.Struct('<f')
_INT_BITS = struct.Struct('<i')
_CHUNK = struct.Struct('<bBBBIIiiiiI')
_INT_MIN = -2147483648
_INT_MAX = 2147483647
_LONG_MIN = -9223372036854775808
_LONG_MAX = 9223372036854775807
_SK_PI = float32(3.14159265)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _i32(value):
    return jcollections._int32(int(value))


def _f2i(value):
    if value != value:
        return 0
    if value >= _INT_MAX:
        return _INT_MAX
    if value <= _INT_MIN:
        return _INT_MIN
    return int(value)


def _f2l(value):
    if value != value:
        return 0
    if value >= _LONG_MAX:
        return _LONG_MAX
    if value <= _LONG_MIN:
        return _LONG_MIN
    return int(value)


def float_bits(value):
    if value != value:
        return 0x7fc00000
    return _INT_BITS.unpack(_FLOAT_BITS.pack(float32(value)))[0]


def _float_hash(value):
    return float_bits(value) if value != 0.0 else 0


def _float_compare(first, second):
    if first < second:
        return -1
    if first > second:
        return 1
    first_bits, second_bits = float_bits(first), float_bits(second)
    return 0 if first_bits == second_bits else (-1 if first_bits < second_bits else 1)


def fast_round(value):
    scaled = _f2l(float32(float32(value) * 16777216.0))
    return _i32((scaled + 0x800000) >> 24)


def _is_empty_text(text):
    return text is None or len(text) == 0


@java_class('android.graphics.Rect')
class Rect(Parcelable):
    CREATOR = None

    def __init__(self, *arguments):
        if len(arguments) == 4:
            self.left, self.top, self.right, self.bottom = (_i32(value) for value in arguments)
        elif len(arguments) == 1 and arguments[0] is not None:
            source = arguments[0]
            self.left, self.top, self.right, self.bottom = source.left, source.top, source.right, source.bottom
        else:
            self.left = self.top = self.right = self.bottom = 0

    @staticmethod
    def copyOrNull(rect):
        return None if rect is None else Rect(rect)

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return self.left == other.left and self.top == other.top and self.right == other.right and self.bottom == other.bottom

    def hashCode(self):
        result = self.left
        result = _i32(31 * result + self.top)
        result = _i32(31 * result + self.right)
        return _i32(31 * result + self.bottom)

    def toString(self):
        return 'Rect(%d, %d - %d, %d)' % (self.left, self.top, self.right, self.bottom)

    def toShortString(self, *builder):
        if builder:
            target = builder[0]
            target.setLength(0)
            target.append('[%d,%d][%d,%d]' % (self.left, self.top, self.right, self.bottom))
            return target.toString()
        return '[%d,%d][%d,%d]' % (self.left, self.top, self.right, self.bottom)

    def flattenToString(self):
        return '%d %d %d %d' % (self.left, self.top, self.right, self.bottom)

    @staticmethod
    def unflattenFromString(text):
        if _is_empty_text(text):
            return None
        match = _FLAT_RECT.fullmatch(text)
        if match is None:
            return None
        return Rect(*(_parse_integer(match.group(index), 10, 32) for index in range(1, 5)))

    def printShortString(self, writer):
        writer.print('[%d,%d][%d,%d]' % (self.left, self.top, self.right, self.bottom))

    def isEmpty(self):
        return self.left >= self.right or self.top >= self.bottom

    def isValid(self):
        return self.left <= self.right and self.top <= self.bottom

    def width(self):
        return _i32(self.right - self.left)

    def height(self):
        return _i32(self.bottom - self.top)

    def centerX(self):
        return _i32(self.left + self.right) >> 1

    def centerY(self):
        return _i32(self.top + self.bottom) >> 1

    def exactCenterX(self):
        return float32(float32(_i32(self.left + self.right)) * 0.5)

    def exactCenterY(self):
        return float32(float32(_i32(self.top + self.bottom)) * 0.5)

    def setEmpty(self):
        self.left = self.right = self.top = self.bottom = 0

    def set(self, *arguments):
        if len(arguments) == 4:
            self.left, self.top, self.right, self.bottom = (_i32(value) for value in arguments)
            return
        source = arguments[0]
        self.left, self.top, self.right, self.bottom = source.left, source.top, source.right, source.bottom

    def offset(self, dx, dy):
        dx, dy = int(dx), int(dy)
        self.left = _i32(self.left + dx)
        self.top = _i32(self.top + dy)
        self.right = _i32(self.right + dx)
        self.bottom = _i32(self.bottom + dy)

    def offsetTo(self, new_left, new_top):
        new_left, new_top = _i32(new_left), _i32(new_top)
        self.right = _i32(self.right + new_left - self.left)
        self.bottom = _i32(self.bottom + new_top - self.top)
        self.left = new_left
        self.top = new_top

    def inset(self, *arguments):
        if len(arguments) == 1:
            insets = arguments[0]
            left, top, right, bottom = insets.left, insets.top, insets.right, insets.bottom
        elif len(arguments) == 2:
            left = right = int(arguments[0])
            top = bottom = int(arguments[1])
        else:
            left, top, right, bottom = (int(value) for value in arguments)
        self.left = _i32(self.left + left)
        self.top = _i32(self.top + top)
        self.right = _i32(self.right - right)
        self.bottom = _i32(self.bottom - bottom)

    def contains(self, *arguments):
        if len(arguments) == 2:
            x, y = arguments
            return self.left < self.right and self.top < self.bottom and self.left <= x < self.right and self.top <= y < self.bottom
        if len(arguments) == 1:
            other = arguments[0]
            left, top, right, bottom = other.left, other.top, other.right, other.bottom
        else:
            left, top, right, bottom = arguments
        return (self.left < self.right and self.top < self.bottom and self.left <= left and self.top <= top and self.right >= right
                and self.bottom >= bottom)

    def intersect(self, *arguments):
        if len(arguments) == 1:
            other = arguments[0]
            left, top, right, bottom = other.left, other.top, other.right, other.bottom
        else:
            left, top, right, bottom = (int(value) for value in arguments)
        if self.left < right and left < self.right and self.top < bottom and top < self.bottom:
            if self.left < left:
                self.left = left
            if self.top < top:
                self.top = top
            if self.right > right:
                self.right = right
            if self.bottom > bottom:
                self.bottom = bottom
            return True
        return False

    def intersectUnchecked(self, other):
        self.left = max(self.left, other.left)
        self.top = max(self.top, other.top)
        self.right = min(self.right, other.right)
        self.bottom = min(self.bottom, other.bottom)

    def setIntersect(self, a, b):
        if a.left < b.right and b.left < a.right and a.top < b.bottom and b.top < a.bottom:
            self.left = max(a.left, b.left)
            self.top = max(a.top, b.top)
            self.right = min(a.right, b.right)
            self.bottom = min(a.bottom, b.bottom)
            return True
        return False

    def intersects(self, *arguments):
        if len(arguments) == 1:
            other = arguments[0]
            return self.left < other.right and other.left < self.right and self.top < other.bottom and other.top < self.bottom
        left, top, right, bottom = arguments
        return self.left < right and left < self.right and self.top < bottom and top < self.bottom

    def union(self, *arguments):
        if len(arguments) == 2:
            x, y = int(arguments[0]), int(arguments[1])
            if x < self.left:
                self.left = x
            elif x > self.right:
                self.right = x
            if y < self.top:
                self.top = y
            elif y > self.bottom:
                self.bottom = y
            return
        if len(arguments) == 1:
            other = arguments[0]
            left, top, right, bottom = other.left, other.top, other.right, other.bottom
        else:
            left, top, right, bottom = (int(value) for value in arguments)
        if left < right and top < bottom:
            if self.left < self.right and self.top < self.bottom:
                if self.left > left:
                    self.left = left
                if self.top > top:
                    self.top = top
                if self.right < right:
                    self.right = right
                if self.bottom < bottom:
                    self.bottom = bottom
            else:
                self.left, self.top, self.right, self.bottom = left, top, right, bottom

    def sort(self):
        if self.left > self.right:
            self.left, self.right = self.right, self.left
        if self.top > self.bottom:
            self.top, self.bottom = self.bottom, self.top

    def splitVertically(self, *splits):
        if len(splits) == 1 and isinstance(splits[0], (list, tuple)):
            splits = splits[0]
        count = len(splits)
        split_width = _idiv(self.width(), count)
        for index, split in enumerate(splits):
            split.left = _i32(self.left + split_width * index)
            split.top = self.top
            split.right = _i32(split.left + split_width)
            split.bottom = self.bottom

    def splitHorizontally(self, *splits):
        if len(splits) == 1 and isinstance(splits[0], (list, tuple)):
            splits = splits[0]
        count = len(splits)
        split_height = _idiv(self.height(), count)
        for index, split in enumerate(splits):
            split.left = self.left
            split.top = _i32(self.top + split_height * index)
            split.right = self.right
            split.bottom = _i32(split.top + split_height)

    def describeContents(self):
        return 0

    def writeToParcel(self, out, flags):
        out.writeInt(self.left)
        out.writeInt(self.top)
        out.writeInt(self.right)
        out.writeInt(self.bottom)

    def readFromParcel(self, source):
        self.left = source.readInt()
        self.top = source.readInt()
        self.right = source.readInt()
        self.bottom = source.readInt()

    def scale(self, scale):
        scale = float32(scale)
        if scale != 1.0:
            self.left = _f2i(float32(float32(float32(self.left) * scale) + 0.5))
            self.top = _f2i(float32(float32(float32(self.top) * scale) + 0.5))
            self.right = _f2i(float32(float32(float32(self.right) * scale) + 0.5))
            self.bottom = _f2i(float32(float32(float32(self.bottom) * scale) + 0.5))


@java_class('android.graphics.RectF')
class RectF(Parcelable):
    CREATOR = None

    def __init__(self, *arguments):
        if len(arguments) == 4:
            self.left, self.top, self.right, self.bottom = (float32(value) for value in arguments)
        elif len(arguments) == 1 and arguments[0] is not None:
            source = arguments[0]
            self.left, self.top = float32(source.left), float32(source.top)
            self.right, self.bottom = float32(source.right), float32(source.bottom)
        else:
            self.left = self.top = self.right = self.bottom = 0.0

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return self.left == other.left and self.top == other.top and self.right == other.right and self.bottom == other.bottom

    def hashCode(self):
        result = _float_hash(self.left)
        result = _i32(31 * result + _float_hash(self.top))
        result = _i32(31 * result + _float_hash(self.right))
        return _i32(31 * result + _float_hash(self.bottom))

    def toString(self):
        return 'RectF(%s, %s, %s, %s)' % (float_string(self.left), float_string(self.top), float_string(self.right), float_string(self.bottom))

    def _short(self):
        return '[%s,%s][%s,%s]' % (float_string(self.left), float_string(self.top), float_string(self.right), float_string(self.bottom))

    def toShortString(self, *builder):
        if builder:
            target = builder[0]
            target.setLength(0)
            target.append(self._short())
            return target.toString()
        return self._short()

    def printShortString(self, writer):
        writer.print(self._short())

    def isEmpty(self):
        return self.left >= self.right or self.top >= self.bottom

    def width(self):
        return float32(self.right - self.left)

    def height(self):
        return float32(self.bottom - self.top)

    def centerX(self):
        return float32(float32(self.left + self.right) * 0.5)

    def centerY(self):
        return float32(float32(self.top + self.bottom) * 0.5)

    def setEmpty(self):
        self.left = self.right = self.top = self.bottom = 0.0

    def set(self, *arguments):
        if len(arguments) == 4:
            self.left, self.top, self.right, self.bottom = (float32(value) for value in arguments)
            return
        source = arguments[0]
        self.left, self.top = float32(source.left), float32(source.top)
        self.right, self.bottom = float32(source.right), float32(source.bottom)

    def offset(self, dx, dy):
        self.left = float32(self.left + dx)
        self.top = float32(self.top + dy)
        self.right = float32(self.right + dx)
        self.bottom = float32(self.bottom + dy)

    def offsetTo(self, new_left, new_top):
        new_left, new_top = float32(new_left), float32(new_top)
        self.right = float32(self.right + float32(new_left - self.left))
        self.bottom = float32(self.bottom + float32(new_top - self.top))
        self.left = new_left
        self.top = new_top

    def inset(self, dx, dy):
        self.left = float32(self.left + dx)
        self.top = float32(self.top + dy)
        self.right = float32(self.right - dx)
        self.bottom = float32(self.bottom - dy)

    def contains(self, *arguments):
        if len(arguments) == 2:
            x, y = arguments
            return self.left < self.right and self.top < self.bottom and self.left <= x < self.right and self.top <= y < self.bottom
        if len(arguments) == 1:
            other = arguments[0]
            left, top, right, bottom = other.left, other.top, other.right, other.bottom
        else:
            left, top, right, bottom = arguments
        return (self.left < self.right and self.top < self.bottom and self.left <= left and self.top <= top and self.right >= right
                and self.bottom >= bottom)

    def intersect(self, *arguments):
        if len(arguments) == 1:
            other = arguments[0]
            left, top, right, bottom = other.left, other.top, other.right, other.bottom
        else:
            left, top, right, bottom = (float32(value) for value in arguments)
        if self.left < right and left < self.right and self.top < bottom and top < self.bottom:
            if self.left < left:
                self.left = left
            if self.top < top:
                self.top = top
            if self.right > right:
                self.right = right
            if self.bottom > bottom:
                self.bottom = bottom
            return True
        return False

    def setIntersect(self, a, b):
        if a.left < b.right and b.left < a.right and a.top < b.bottom and b.top < a.bottom:
            self.left = max(a.left, b.left)
            self.top = max(a.top, b.top)
            self.right = min(a.right, b.right)
            self.bottom = min(a.bottom, b.bottom)
            return True
        return False

    def intersects(self, *arguments):
        if len(arguments) == 1:
            other = arguments[0]
            return self.left < other.right and other.left < self.right and self.top < other.bottom and other.top < self.bottom
        left, top, right, bottom = arguments
        return self.left < right and left < self.right and self.top < bottom and top < self.bottom

    def round(self, destination):
        destination.set(fast_round(self.left), fast_round(self.top), fast_round(self.right), fast_round(self.bottom))

    def roundOut(self, destination):
        destination.set(_f2i(math.floor(self.left)), _f2i(math.floor(self.top)), _f2i(math.ceil(self.right)), _f2i(math.ceil(self.bottom)))

    def union(self, *arguments):
        if len(arguments) == 2:
            x, y = float32(arguments[0]), float32(arguments[1])
            if x < self.left:
                self.left = x
            elif x > self.right:
                self.right = x
            if y < self.top:
                self.top = y
            elif y > self.bottom:
                self.bottom = y
            return
        if len(arguments) == 1:
            other = arguments[0]
            left, top, right, bottom = other.left, other.top, other.right, other.bottom
        else:
            left, top, right, bottom = (float32(value) for value in arguments)
        if left < right and top < bottom:
            if self.left < self.right and self.top < self.bottom:
                if self.left > left:
                    self.left = left
                if self.top > top:
                    self.top = top
                if self.right < right:
                    self.right = right
                if self.bottom < bottom:
                    self.bottom = bottom
            else:
                self.left, self.top, self.right, self.bottom = left, top, right, bottom

    def sort(self):
        if self.left > self.right:
            self.left, self.right = self.right, self.left
        if self.top > self.bottom:
            self.top, self.bottom = self.bottom, self.top

    def describeContents(self):
        return 0

    def writeToParcel(self, out, flags):
        out.writeFloat(self.left)
        out.writeFloat(self.top)
        out.writeFloat(self.right)
        out.writeFloat(self.bottom)

    def readFromParcel(self, source):
        self.left = source.readFloat()
        self.top = source.readFloat()
        self.right = source.readFloat()
        self.bottom = source.readFloat()

    def scale(self, scale):
        scale = float32(scale)
        if scale != 1.0:
            self.left = float32(self.left * scale)
            self.top = float32(self.top * scale)
            self.right = float32(self.right * scale)
            self.bottom = float32(self.bottom * scale)


@java_class('android.graphics.Point')
class Point(Parcelable):
    CREATOR = None

    def __init__(self, *arguments):
        if len(arguments) == 2:
            self.x, self.y = _i32(arguments[0]), _i32(arguments[1])
        elif len(arguments) == 1:
            self.x, self.y = arguments[0].x, arguments[0].y
        else:
            self.x = self.y = 0

    def set(self, *arguments):
        if len(arguments) == 2:
            self.x, self.y = _i32(arguments[0]), _i32(arguments[1])
        else:
            self.x, self.y = arguments[0].x, arguments[0].y

    def negate(self):
        self.x = _i32(-self.x)
        self.y = _i32(-self.y)

    def offset(self, dx, dy):
        self.x = _i32(self.x + int(dx))
        self.y = _i32(self.y + int(dy))

    def equals(self, *arguments):
        if len(arguments) == 2:
            return self.x == arguments[0] and self.y == arguments[1]
        other = arguments[0]
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return self.x == other.x and self.y == other.y

    def hashCode(self):
        return _i32(31 * self.x + self.y)

    def toString(self):
        return 'Point(%d, %d)' % (self.x, self.y)

    def flattenToString(self):
        return '%dx%d' % (self.x, self.y)

    @staticmethod
    def unflattenFromString(text):
        separator = String.indexOf(text, 'x')
        return Point(_parse_integer(String.substring(text, 0, separator), 10, 32), _parse_integer(String.substring(text, separator + 1), 10, 32))

    def describeContents(self):
        return 0

    def writeToParcel(self, out, flags):
        out.writeInt(self.x)
        out.writeInt(self.y)

    def readFromParcel(self, source):
        self.x = source.readInt()
        self.y = source.readInt()


@java_class('android.graphics.PointF')
class PointF(Parcelable):
    CREATOR = None

    def __init__(self, *arguments):
        if len(arguments) == 2:
            self.x, self.y = float32(arguments[0]), float32(arguments[1])
        elif len(arguments) == 1:
            self.x, self.y = float32(arguments[0].x), float32(arguments[0].y)
        else:
            self.x = self.y = 0.0

    def set(self, *arguments):
        if len(arguments) == 2:
            self.x, self.y = float32(arguments[0]), float32(arguments[1])
        else:
            self.x, self.y = float32(arguments[0].x), float32(arguments[0].y)

    def negate(self):
        self.x = -self.x
        self.y = -self.y

    def offset(self, dx, dy):
        self.x = float32(self.x + dx)
        self.y = float32(self.y + dy)

    def equals(self, *arguments):
        if len(arguments) == 2:
            return self.x == arguments[0] and self.y == arguments[1]
        other = arguments[0]
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return _float_compare(other.x, self.x) == 0 and _float_compare(other.y, self.y) == 0

    def hashCode(self):
        return _i32(31 * _float_hash(self.x) + _float_hash(self.y))

    def toString(self):
        return 'PointF(%s, %s)' % (float_string(self.x), float_string(self.y))

    def length(self, *arguments):
        if not isinstance(self, PointF):
            return float32(math.hypot(float32(self), float32(arguments[0])))
        if arguments:
            return float32(math.hypot(float32(arguments[0]), float32(arguments[1])))
        return float32(math.hypot(self.x, self.y))

    def describeContents(self):
        return 0

    def writeToParcel(self, out, flags):
        out.writeFloat(self.x)
        out.writeFloat(self.y)

    def readFromParcel(self, source):
        self.x = source.readFloat()
        self.y = source.readFloat()


class _RectCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        value = Rect()
        value.readFromParcel(source)
        return value

    def newArray(self, size):
        return jvm.array_type(Rect)(int(size))


Rect.CREATOR = jvm.register(_RectCreator, 'android.graphics.Rect$1')()


class _RectFCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        value = RectF()
        value.readFromParcel(source)
        return value

    def newArray(self, size):
        return jvm.array_type(RectF)(int(size))


RectF.CREATOR = jvm.register(_RectFCreator, 'android.graphics.RectF$1')()


class _PointCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        value = Point()
        value.readFromParcel(source)
        return value

    def newArray(self, size):
        return jvm.array_type(Point)(int(size))


Point.CREATOR = jvm.register(_PointCreator, 'android.graphics.Point$1')()


class _PointFCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        value = PointF()
        value.readFromParcel(source)
        return value

    def newArray(self, size):
        return jvm.array_type(PointF)(int(size))


PointF.CREATOR = jvm.register(_PointFCreator, 'android.graphics.PointF$1')()


@java_class('android.graphics.Insets')
class Insets(JavaObject):
    def __init__(self, left, top, right, bottom):
        self.left = left
        self.top = top
        self.right = right
        self.bottom = bottom

    @staticmethod
    def of(*arguments):
        if len(arguments) == 1:
            rect = arguments[0]
            return Insets.NONE if rect is None else Insets.of(rect.left, rect.top, rect.right, rect.bottom)
        left, top, right, bottom = (_i32(value) for value in arguments)
        if left == 0 and top == 0 and right == 0 and bottom == 0:
            return Insets.NONE
        return Insets(left, top, right, bottom)

    def toRect(self):
        return Rect(self.left, self.top, self.right, self.bottom)

    @staticmethod
    def add(a, b):
        return Insets.of(a.left + b.left, a.top + b.top, a.right + b.right, a.bottom + b.bottom)

    @staticmethod
    def subtract(a, b):
        return Insets.of(a.left - b.left, a.top - b.top, a.right - b.right, a.bottom - b.bottom)

    @staticmethod
    def max(a, b):
        return Insets.of(max(a.left, b.left), max(a.top, b.top), max(a.right, b.right), max(a.bottom, b.bottom))

    @staticmethod
    def min(a, b):
        return Insets.of(min(a.left, b.left), min(a.top, b.top), min(a.right, b.right), min(a.bottom, b.bottom))

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return self.bottom == other.bottom and self.left == other.left and self.right == other.right and self.top == other.top

    def hashCode(self):
        result = self.left
        result = _i32(31 * result + self.top)
        result = _i32(31 * result + self.right)
        return _i32(31 * result + self.bottom)

    def toString(self):
        return 'Insets{left=%d, top=%d, right=%d, bottom=%d}' % (self.left, self.top, self.right, self.bottom)

    def describeContents(self):
        return 0


Insets.NONE = Insets(0, 0, 0, 0)


def _path_class():
    from onegram.emulation.android_graphics_geometry import Path
    return Path


@java_class('android.graphics.Outline')
class Outline(JavaObject):
    RADIUS_UNDEFINED = -math.inf
    MODE_EMPTY = 0
    MODE_ROUND_RECT = 1
    MODE_PATH = 2

    def __init__(self, source=None):
        self.mMode = Outline.MODE_EMPTY
        self.mPath = None
        self.mRect = Rect()
        self.mRadius = Outline.RADIUS_UNDEFINED
        self.mAlpha = 0.0
        if source is not None:
            self.set(source)

    def setEmpty(self):
        if self.mPath is not None:
            self.mPath.rewind()
        self.mMode = Outline.MODE_EMPTY
        self.mRect.setEmpty()
        self.mRadius = Outline.RADIUS_UNDEFINED

    def isEmpty(self):
        return self.mMode == Outline.MODE_EMPTY

    def canClip(self):
        return True

    def setAlpha(self, alpha):
        self.mAlpha = float32(alpha)

    def getAlpha(self):
        return self.mAlpha

    def set(self, source):
        self.mMode = source.mMode
        if source.mMode == Outline.MODE_PATH:
            if self.mPath is None:
                self.mPath = _path_class()()
            self.mPath.set(source.mPath)
        self.mRect.set(source.mRect)
        self.mRadius = source.mRadius
        self.mAlpha = source.mAlpha

    def setRect(self, *arguments):
        if len(arguments) == 1:
            rect = arguments[0]
            self.setRect(rect.left, rect.top, rect.right, rect.bottom)
            return
        left, top, right, bottom = arguments
        self.setRoundRect(left, top, right, bottom, 0.0)

    def setRoundRect(self, *arguments):
        if len(arguments) == 2:
            rect, radius = arguments
            self.setRoundRect(rect.left, rect.top, rect.right, rect.bottom, radius)
            return
        left, top, right, bottom, radius = arguments
        if left >= right or top >= bottom:
            self.setEmpty()
            return
        if self.mMode == Outline.MODE_PATH:
            self.mPath.rewind()
        self.mMode = Outline.MODE_ROUND_RECT
        self.mRect.set(left, top, right, bottom)
        self.mRadius = float32(radius)

    def getRect(self, rect):
        if self.mMode != Outline.MODE_ROUND_RECT:
            return False
        rect.set(self.mRect)
        return True

    def getRadius(self):
        return self.mRadius

    def setOval(self, *arguments):
        if len(arguments) == 1:
            rect = arguments[0]
            self.setOval(rect.left, rect.top, rect.right, rect.bottom)
            return
        left, top, right, bottom = (_i32(value) for value in arguments)
        if left >= right or top >= bottom:
            self.setEmpty()
            return
        if bottom - top == right - left:
            self.setRoundRect(left, top, right, bottom, float32((bottom - top) / 2.0))
            return
        path_class = _path_class()
        if self.mPath is None:
            self.mPath = path_class()
        else:
            self.mPath.rewind()
        self.mMode = Outline.MODE_PATH
        self.mPath.addOval(float(left), float(top), float(right), float(bottom), path_class.Direction.CW)
        self.mRect.setEmpty()
        self.mRadius = Outline.RADIUS_UNDEFINED

    def setConvexPath(self, convex_path):
        self.setPath(convex_path)

    def setPath(self, path):
        if path.isEmpty():
            self.setEmpty()
            return
        if self.mPath is None:
            self.mPath = _path_class()()
        self.mMode = Outline.MODE_PATH
        self.mPath.set(path)
        self.mRect.setEmpty()
        self.mRadius = Outline.RADIUS_UNDEFINED

    def offset(self, dx, dy):
        if self.mMode == Outline.MODE_ROUND_RECT:
            self.mRect.offset(dx, dy)
        elif self.mMode == Outline.MODE_PATH:
            self.mPath.offset(float(dx), float(dy))


@java_class('android.graphics.PixelFormat')
class PixelFormat(JavaObject):
    UNKNOWN = 0
    TRANSLUCENT = -3
    TRANSPARENT = -2
    OPAQUE = -1
    RGBA_8888 = 1
    RGBX_8888 = 2
    RGB_888 = 3
    RGB_565 = 4
    RGBA_5551 = 6
    RGBA_4444 = 7
    A_8 = 8
    L_8 = 9
    LA_88 = 0xA
    RGB_332 = 0xB
    YCbCr_422_SP = 0x10
    YCbCr_420_SP = 0x11
    YCbCr_422_I = 0x14
    RGBA_F16 = 0x16
    RGBA_1010102 = 0x2B
    HSV_888 = 0x37
    R_8 = 0x38
    JPEG = 0x100

    def __init__(self):
        self.bytesPerPixel = 0
        self.bitsPerPixel = 0

    @staticmethod
    def getPixelFormatInfo(pixel_format, info):
        sizes = _PIXEL_FORMAT_SIZES.get(int(pixel_format))
        if sizes is None:
            raise _exc('java.lang.IllegalArgumentException', 'unknown pixel format %d' % pixel_format)
        info.bitsPerPixel, info.bytesPerPixel = sizes

    @staticmethod
    def formatHasAlpha(pixel_format):
        return pixel_format in (PixelFormat.A_8, PixelFormat.LA_88, PixelFormat.RGBA_4444, PixelFormat.RGBA_5551, PixelFormat.RGBA_8888,
                                PixelFormat.RGBA_F16, PixelFormat.RGBA_1010102, PixelFormat.TRANSLUCENT, PixelFormat.TRANSPARENT)

    @staticmethod
    def isPublicFormat(pixel_format):
        return pixel_format in (PixelFormat.RGBA_8888, PixelFormat.RGBX_8888, PixelFormat.RGB_888, PixelFormat.RGB_565, PixelFormat.RGBA_F16,
                                PixelFormat.RGBA_1010102)

    @staticmethod
    def formatToString(pixel_format):
        return _PIXEL_FORMAT_NAMES.get(int(pixel_format), str(int(pixel_format)))


_PIXEL_FORMAT_SIZES = {PixelFormat.RGBA_8888: (32, 4), PixelFormat.RGBX_8888: (32, 4), PixelFormat.RGBA_1010102: (32, 4), PixelFormat.RGB_888: (24, 3),
                       PixelFormat.HSV_888: (24, 3), PixelFormat.RGB_565: (16, 2), PixelFormat.RGBA_5551: (16, 2), PixelFormat.RGBA_4444: (16, 2),
                       PixelFormat.LA_88: (16, 2), PixelFormat.A_8: (8, 1), PixelFormat.L_8: (8, 1), PixelFormat.RGB_332: (8, 1),
                       PixelFormat.YCbCr_422_SP: (16, 1), PixelFormat.YCbCr_422_I: (16, 1), PixelFormat.YCbCr_420_SP: (12, 1),
                       PixelFormat.RGBA_F16: (64, 8), PixelFormat.R_8: (8, 1)}
_PIXEL_FORMAT_NAMES = {0: 'UNKNOWN', -3: 'TRANSLUCENT', -2: 'TRANSPARENT', 1: 'RGBA_8888', 2: 'RGBX_8888', 3: 'RGB_888', 4: 'RGB_565',
                       6: 'RGBA_5551', 7: 'RGBA_4444', 8: 'A_8', 9: 'L_8', 0xA: 'LA_88', 0xB: 'RGB_332', 0x10: 'YCbCr_422_SP',
                       0x11: 'YCbCr_420_SP', 0x14: 'YCbCr_422_I', 0x16: 'RGBA_F16', 0x2B: 'RGBA_1010102', 0x37: 'HSV_888', 0x100: 'JPEG',
                       0x38: 'R_8'}


def _v_add(a, b):
    return float32(a[0] + b[0]), float32(a[1] + b[1]), float32(a[2] + b[2])


def _v_sub(a, b):
    return float32(a[0] - b[0]), float32(a[1] - b[1]), float32(a[2] - b[2])


def _v_mul(a, b):
    return float32(a[0] * b[0]), float32(a[1] * b[1]), float32(a[2] * b[2])


def _v_scale(a, scale):
    return float32(a[0] * scale), float32(a[1] * scale), float32(a[2] * scale)


def _v_dot(a, b):
    return float32(float32(float32(a[0] * b[0]) + float32(a[1] * b[1])) + float32(a[2] * b[2]))


def _v_cross(a, b):
    return (float32(float32(a[1] * b[2]) - float32(a[2] * b[1])), float32(float32(a[2] * b[0]) - float32(a[0] * b[2])),
            float32(float32(a[0] * b[1]) - float32(a[1] * b[0])))


def _v_normalize(a):
    return _v_scale(a, float32(1.0 / float32(math.sqrt(_v_dot(a, a)))))


def _dot_div(a, b, denominator):
    product = 0.0
    for index in range(3):
        product = float32(product + float32(a[index] * b[index]))
    if denominator != 0.0:
        return float32(product / denominator)
    if product != product or product == 0.0:
        return math.nan
    return math.copysign(math.inf, product) * math.copysign(1.0, denominator)


def _idiv(numerator, denominator):
    if denominator == 0:
        raise _exc('java.lang.ArithmeticException', 'divide by zero')
    quotient = abs(numerator) // abs(denominator)
    return _i32(quotient if (numerator < 0) == (denominator < 0) else -quotient)


_IDENTITY_44 = (1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0)


def _m44_combine(columns, weights):
    c0, c1, c2, c3 = columns
    w0, w1, w2, w3 = weights
    return tuple(float32(float32(c0[row] * w0) + float32(float32(c1[row] * w1) + float32(float32(c2[row] * w2) + float32(c3[row] * w3))))
                 for row in range(4))


def _m44_columns(matrix):
    return matrix[0:4], matrix[4:8], matrix[8:12], matrix[12:16]


def _m44_concat(a, b):
    columns = _m44_columns(a)
    result = []
    for column in range(4):
        result.extend(_m44_combine(columns, b[column * 4:column * 4 + 4]))
    return tuple(result)


def _m44_map(matrix, x, y, z, w):
    return _m44_combine(_m44_columns(matrix), (x, y, z, w))


def _m44_pre_translate(matrix, x, y, z):
    c0, c1, c2, c3 = _m44_columns(matrix)
    last = tuple(float32(float32(c0[row] * x) + float32(float32(c1[row] * y) + float32(float32(c2[row] * z) + c3[row]))) for row in range(4))
    return matrix[:12] + last


def _m44_rotate(axis, radians):
    length = float32(math.sqrt(_v_dot(axis, axis)))
    if not (length > 0 and math.isfinite(length)):
        return _IDENTITY_44
    x, y, z = _v_scale(axis, float32(1.0 / length))
    s = float32(math.sin(radians))
    c = float32(math.cos(radians))
    t = float32(1.0 - c)
    rows = ((float32(float32(float32(t * x) * x) + c), float32(float32(float32(t * x) * y) - float32(s * z)),
             float32(float32(float32(t * x) * z) + float32(s * y)), 0.0),
            (float32(float32(float32(t * x) * y) + float32(s * z)), float32(float32(float32(t * y) * y) + c),
             float32(float32(float32(t * y) * z) - float32(s * x)), 0.0),
            (float32(float32(float32(t * x) * z) - float32(s * y)), float32(float32(float32(t * y) * z) + float32(s * x)),
             float32(float32(float32(t * z) * z) + c), 0.0),
            (0.0, 0.0, 0.0, 1.0))
    return tuple(rows[row][column] for column in range(4) for row in range(4))


@java_class('android.graphics.Camera')
class Camera(JavaObject):
    def __init__(self):
        self._matrices = [_IDENTITY_44]
        self._location = (0.0, 0.0, -576.0)
        self._axis = (0.0, 0.0, 1.0)
        self._zenith = (0.0, -1.0, 0.0)
        self._observer = (0.0, 0.0, -576.0)
        self._orientation = None

    def save(self):
        self._matrices.append(self._matrices[-1])

    def restore(self):
        if len(self._matrices) == 1:
            raise _exc('java.lang.IllegalStateException', 'Underflow in restore')
        self._matrices.pop()

    def translate(self, x, y, z):
        self._matrices[-1] = _m44_pre_translate(self._matrices[-1], float32(x), float32(y), float32(z))

    def _rotate(self, axis, degrees):
        radians = float32(float32(float32(degrees) * _SK_PI) / 180.0)
        self._matrices[-1] = _m44_concat(self._matrices[-1], _m44_rotate(axis, radians))

    def rotateX(self, degrees):
        self._rotate((1.0, 0.0, 0.0), degrees)

    def rotateY(self, degrees):
        self._rotate((0.0, -1.0, 0.0), degrees)

    def rotateZ(self, degrees):
        self._rotate((0.0, 0.0, 1.0), degrees)

    def rotate(self, x, y, z):
        self.rotateX(x)
        self.rotateY(y)
        self.rotateZ(z)

    def getLocationX(self):
        return float32(self._location[0] / 72.0)

    def getLocationY(self):
        return float32(self._location[1] / 72.0)

    def getLocationZ(self):
        return float32(self._location[2] / 72.0)

    def setLocation(self, x, y, z):
        depth = float32(float32(z) * 72.0)
        self._location = (float32(float32(x) * 72.0), float32(float32(y) * 72.0), depth)
        self._observer = (0.0, 0.0, depth)
        self._orientation = None

    def _patch(self):
        matrix = self._matrices[-1]
        u = _m44_map(matrix, 1.0, 0.0, 0.0, 0.0)[:3]
        v = _m44_map(matrix, 0.0, -1.0, 0.0, 0.0)[:3]
        origin = _m44_map(matrix, 0.0, 0.0, 0.0, 1.0)[:3]
        return u, v, origin

    def _orientation_values(self):
        if self._orientation is None:
            axis = _v_normalize(self._axis)
            zenith = _v_normalize(_v_sub(self._zenith, _v_mul(_v_mul(axis, self._zenith), axis)))
            cross = _v_cross(axis, zenith)
            x, y, z = self._observer
            self._orientation = (float32(float32(x * axis[0]) - float32(z * cross[0])), float32(float32(x * axis[1]) - float32(z * cross[1])),
                                 float32(float32(x * axis[2]) - float32(z * cross[2])), float32(float32(y * axis[0]) - float32(z * zenith[0])),
                                 float32(float32(y * axis[1]) - float32(z * zenith[1])), float32(float32(y * axis[2]) - float32(z * zenith[2])),
                                 axis[0], axis[1], axis[2])
        return self._orientation

    def matrix_values(self):
        u, v, origin = self._patch()
        orientation = self._orientation_values()
        row0, row1, row2 = orientation[0:3], orientation[3:6], orientation[6:9]
        difference = _v_sub(origin, self._location)
        dot = _v_dot(difference, row2)
        return [_dot_div(u, row0, dot), _dot_div(v, row0, dot), _dot_div(difference, row0, dot), _dot_div(u, row1, dot), _dot_div(v, row1, dot),
                _dot_div(difference, row1, dot), _dot_div(u, row2, dot), _dot_div(v, row2, dot), 1.0]

    def getMatrix(self, matrix):
        matrix.setValues(self.matrix_values())

    def applyToCanvas(self, canvas):
        from onegram.emulation.android_graphics_geometry import Matrix
        matrix = Matrix()
        matrix.setValues(self.matrix_values())
        canvas.concat(matrix)

    def dotWithNormal(self, dx, dy, dz):
        u, v, _origin = self._patch()
        cx = float32(float32(u[1] * v[2]) - float32(u[2] * v[1]))
        cy = float32(float32(u[2] * v[0]) - float32(u[0] * v[1]))
        cz = float32(float32(u[0] * v[1]) - float32(u[1] * v[0]))
        return float32(float32(float32(cx * float32(dx)) + float32(cy * float32(dy))) + float32(cz * float32(dz)))


def chunk_bytes(chunk):
    if isinstance(chunk, (bytes, bytearray)):
        return bytes(chunk)
    return bytes(value & 0xff for value in chunk)


class NinePatchChunk(object):
    NO_COLOR = 0x00000001
    TRANSPARENT_COLOR = 0x00000000
    HEADER_SIZE = 32

    def __init__(self, data):
        if len(data) < NinePatchChunk.HEADER_SIZE:
            raise _exc('java.lang.RuntimeException', 'Array too small for chunk.')
        (_deserialized, self.num_x_divs, self.num_y_divs, self.num_colors, _x_offset, _y_offset, self.padding_left, self.padding_right,
         self.padding_top, self.padding_bottom, _colors_offset) = _CHUNK.unpack_from(data, 0)
        end = NinePatchChunk.HEADER_SIZE + 4 * (self.num_x_divs + self.num_y_divs + self.num_colors)
        if len(data) < end:
            raise _exc('java.lang.RuntimeException', 'Array too small for chunk.')
        offset = NinePatchChunk.HEADER_SIZE
        self.x_divs = list(struct.unpack_from('<%di' % self.num_x_divs, data, offset))
        offset += 4 * self.num_x_divs
        self.y_divs = list(struct.unpack_from('<%di' % self.num_y_divs, data, offset))
        offset += 4 * self.num_y_divs
        self.colors = list(struct.unpack_from('<%dI' % self.num_colors, data, offset))


class _Lattice(object):
    def __init__(self, chunk, width, height):
        self.x_divs = list(chunk.x_divs)
        self.y_divs = list(chunk.y_divs)
        if self.x_divs and width == self.x_divs[-1]:
            self.x_divs.pop()
        if self.y_divs and height == self.y_divs[-1]:
            self.y_divs.pop()
        self.bounds = (0, 0, width, height)
        self.rect_types = None
        self.colors = None

    def distinct_rects(self):
        x_rects = (len(self.x_divs) if self.x_divs[0] == 0 else len(self.x_divs) + 1) if self.x_divs else 1
        y_rects = (len(self.y_divs) if self.y_divs[0] == 0 else len(self.y_divs) + 1) if self.y_divs else 1
        return x_rects * y_rects

    def set_flags(self, chunk):
        x_count, y_count = len(self.x_divs), len(self.y_divs)
        total = (x_count + 1) * (y_count + 1)
        types = [_LATTICE_DEFAULT] * total
        colors = [0] * total
        position = 0
        need_pad_row = y_count > 0 and self.y_divs[0] == 0
        need_pad_col = x_count > 0 and self.x_divs[0] == 0
        rows = y_count
        if need_pad_row:
            position += x_count + 1
            rows -= 1
        index = 0
        flagged = False
        for _row in range(rows + 1):
            for column in range(x_count + 1):
                if column == 0 and need_pad_col:
                    position += 1
                    continue
                color = chunk.colors[index]
                index += 1
                if color == NinePatchChunk.TRANSPARENT_COLOR:
                    types[position] = _LATTICE_TRANSPARENT
                    flagged = True
                elif color != NinePatchChunk.NO_COLOR:
                    types[position] = _LATTICE_FIXED_COLOR
                    colors[position] = color
                    flagged = True
                position += 1
        if flagged:
            self.rect_types = types
            self.colors = colors

    def valid(self):
        left, top, right, bottom = self.bounds
        zero_x = not self.x_divs or (len(self.x_divs) == 1 and left == self.x_divs[0])
        zero_y = not self.y_divs or (len(self.y_divs) == 1 and top == self.y_divs[0])
        if zero_x and zero_y:
            return False
        return _valid_divs(self.x_divs, left, right) and _valid_divs(self.y_divs, top, bottom)


_LATTICE_DEFAULT, _LATTICE_TRANSPARENT, _LATTICE_FIXED_COLOR = range(3)


def _valid_divs(divs, start, end):
    previous = start - 1
    for div in divs:
        if previous >= div or div > end:
            return False
        previous = div
    return True


def _count_scalable(divs, first_is_scalable, start, end):
    if not divs:
        return end - start if first_is_scalable else 0
    if first_is_scalable:
        count = divs[0] - start
        index = 1
    else:
        count = 0
        index = 0
    while index < len(divs):
        left = divs[index]
        right = divs[index + 1] if index + 1 < len(divs) else end
        count += right - left
        index += 2
    return count


def _set_points(divs, fixed, scalable, source_start, source_end, destination_start, destination_end, is_scalable):
    length = float32(destination_end - destination_start)
    if fixed <= length:
        scale = float32(float32(length - float32(fixed)) / float32(scalable)) if scalable else (math.nan if length == fixed else math.inf)
    else:
        scale = float32(length / float32(fixed))
    sources = [source_start]
    destinations = [destination_start]
    for div in divs:
        delta = div - sources[-1]
        sources.append(div)
        if fixed <= length:
            step = float32(scale * delta) if is_scalable else float32(delta)
        else:
            step = 0.0 if is_scalable else float32(scale * delta)
        destinations.append(float32(destinations[-1] + step))
        is_scalable = not is_scalable
    sources.append(source_end)
    destinations.append(destination_end)
    return sources, destinations


class _LatticeIter(object):
    def __init__(self, lattice, destination):
        left, top, right, bottom = lattice.bounds
        x_divs, y_divs = list(lattice.x_divs), list(lattice.y_divs)
        original_x, original_y = len(x_divs), len(y_divs)
        x_scalable = bool(x_divs) and left == x_divs[0]
        if x_scalable:
            x_divs = x_divs[1:]
        y_scalable = bool(y_divs) and top == y_divs[0]
        if y_scalable:
            y_divs = y_divs[1:]
        x_count_scalable = _count_scalable(x_divs, x_scalable, left, right)
        y_count_scalable = _count_scalable(y_divs, y_scalable, top, bottom)
        self.source_x, self.destination_x = _set_points(x_divs, right - left - x_count_scalable, x_count_scalable, left, right, destination[0],
                                                        destination[2], x_scalable)
        self.source_y, self.destination_y = _set_points(y_divs, bottom - top - y_count_scalable, y_count_scalable, top, bottom, destination[1],
                                                        destination[3], y_scalable)
        x_count, y_count = len(x_divs), len(y_divs)
        self.rects_in_lattice = (x_count + 1) * (y_count + 1)
        self.rects_to_draw = self.rects_in_lattice
        self.rect_types = None
        self.colors = None
        if lattice.rect_types is not None:
            types = []
            colors = []
            position = original_x + 1 if y_count != original_y else 0
            pad_col = x_count != original_x
            for _row in range(y_count + 1):
                for column in range(original_x + 1):
                    if column == 0 and pad_col:
                        position += 1
                        continue
                    kind = lattice.rect_types[position]
                    types.append(kind)
                    colors.append(lattice.colors[position] if kind == _LATTICE_FIXED_COLOR else 0)
                    position += 1
            self.rect_types = types
            self.colors = colors
            self.rects_to_draw -= types.count(_LATTICE_TRANSPARENT)

    def cells(self):
        columns = len(self.source_x) - 1
        for index in range(self.rects_in_lattice):
            x, y = index % columns, index // columns
            if self.rect_types is not None and self.rect_types[index] == _LATTICE_TRANSPARENT:
                continue
            source = (self.source_x[x], self.source_y[y], self.source_x[x + 1], self.source_y[y + 1])
            destination = (self.destination_x[x], self.destination_y[y], self.destination_x[x + 1], self.destination_y[y + 1])
            fixed = self.rect_types is not None and self.rect_types[index] == _LATTICE_FIXED_COLOR
            yield source, destination, fixed, self.colors[index] if fixed else 0


def _sk_round(value):
    return int(math.floor(value + 0.5))


@java_class('android.graphics.NinePatch')
class NinePatch(JavaObject):
    @java_class('android.graphics.NinePatch$InsetStruct')
    class InsetStruct(JavaObject):
        def __init__(self, optical_left, optical_top, optical_right, optical_bottom, outline_left, outline_top, outline_right, outline_bottom,
                     outline_radius, outline_alpha, decode_scale):
            self.opticalRect = Rect(optical_left, optical_top, optical_right, optical_bottom)
            self.opticalRect.scale(decode_scale)
            self.outlineRect = NinePatch.InsetStruct.scaleInsets(outline_left, outline_top, outline_right, outline_bottom, decode_scale)
            self.outlineRadius = float32(float32(outline_radius) * float32(decode_scale))
            self.outlineAlpha = float32(int(outline_alpha) / 255.0)

        @staticmethod
        def scaleInsets(left, top, right, bottom, scale):
            scale = float32(scale)
            if scale == 1.0:
                return Rect(left, top, right, bottom)
            result = Rect()
            result.left = _f2i(math.ceil(float32(left * scale)))
            result.top = _f2i(math.ceil(float32(top * scale)))
            result.right = _f2i(math.ceil(float32(right * scale)))
            result.bottom = _f2i(math.ceil(float32(bottom * scale)))
            return result

    def __init__(self, bitmap, chunk, source_name=None):
        self.mBitmap = bitmap
        self.mSrcName = source_name
        if chunk is None:
            raise _exc('java.lang.RuntimeException', 'Array too small for chunk.')
        self._chunk = NinePatchChunk(chunk_bytes(chunk))
        self.mPaint = None

    def chunk(self):
        return self._chunk

    def getName(self):
        return self.mSrcName

    def getPaint(self):
        return self.mPaint

    def setPaint(self, paint):
        self.mPaint = paint

    def getBitmap(self):
        return self.mBitmap

    def draw(self, canvas, location, *paint):
        canvas.drawPatch(self, location, paint[0] if paint else self.mPaint)

    def render(self, canvas, location, paint):
        from onegram.emulation.android_graphics_paint import Paint
        from onegram.emulation.android_graphics_color import BlendMode
        bitmap = self.mBitmap
        width, height = bitmap.getWidth(), bitmap.getHeight()
        destination = (float32(location.left), float32(location.top), float32(location.right), float32(location.bottom))
        if not (destination[0] < destination[2] and destination[1] < destination[3]):
            return
        lattice = _Lattice(self._chunk, width, height)
        if self._chunk.num_colors > 0 and self._chunk.num_colors == lattice.distinct_rects():
            lattice.set_flags(self._chunk)
        cleaned = Paint(paint) if paint is not None else Paint()
        if paint is None:
            cleaned.setFilterBitmap(False)
        cleaned.setMaskFilter(None)
        cleaned.setAntiAlias(False)
        if not lattice.valid():
            canvas.drawBitmap(bitmap, Rect(0, 0, width, height), RectF(*destination), cleaned)
            return
        source_over = cleaned.getBlendMode() in (None, BlendMode.SRC_OVER)
        for source, target, fixed, color in _LatticeIter(lattice, destination).cells():
            single = source[2] - source[0] <= 1 and source[3] - source[1] <= 1
            if fixed or single:
                if not fixed:
                    color = bitmap.getPixel(source[0], source[1]) & 0xffffffff
                if color != 0 or not source_over:
                    solid = Paint(cleaned)
                    alpha = ((color >> 24) & 0xff) * (cleaned.getAlpha() + 1) >> 8
                    solid.setColor(jcollections._int32((color & 0xffffff) | (alpha << 24)))
                    canvas.drawRect(RectF(*target), solid)
            else:
                canvas.drawBitmap(bitmap, Rect(*source), RectF(*target), cleaned)

    def getDensity(self):
        return self.mBitmap.getDensity()

    def getWidth(self):
        return self.mBitmap.getWidth()

    def getHeight(self):
        return self.mBitmap.getHeight()

    def hasAlpha(self):
        return self.mBitmap.hasAlpha()

    def getTransparentRegion(self, bounds):
        from onegram.emulation.android_graphics_geometry import Region
        width, height = self.mBitmap.getWidth(), self.mBitmap.getHeight()
        lattice = _Lattice(self._chunk, width, height)
        if not lattice.valid():
            return None
        destination = (float32(bounds.left), float32(bounds.top), float32(bounds.right), float32(bounds.bottom))
        iterator = _LatticeIter(lattice, destination)
        if iterator.rects_to_draw != self._chunk.num_colors:
            return None
        region = None
        for index, (_source, target, _fixed, _color) in enumerate(iterator.cells()):
            if self._chunk.colors[index] == 0 and target[0] < target[2] and target[1] < target[3]:
                if region is None:
                    region = Region()
                region.op(Rect(_sk_round(target[0]), _sk_round(target[1]), _sk_round(target[2]), _sk_round(target[3])), Region.Op.UNION)
        return region

    @staticmethod
    def isNinePatchChunk(chunk):
        if chunk is None:
            return False
        data = chunk_bytes(chunk)
        if len(data) < NinePatchChunk.HEADER_SIZE:
            return False
        return struct.unpack_from('<b', data, 0)[0] != -1
