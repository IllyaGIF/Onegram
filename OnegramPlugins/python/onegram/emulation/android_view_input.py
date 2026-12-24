import itertools
import math
import random
import sys
import threading

from onegram import jcollections, jvm
from onegram.emulation.java_lang_core import float32, float_string
from onegram.jvm import JavaObject, java_class, java_interface

_INT_MAX = 2147483647
_INT_MIN = -2147483648
_FLOAT_MAX = 3.4028234663852886e38


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _i32(value):
    return jcollections._int32(int(value))


def java_int(value):
    value = float(value)
    if value != value:
        return 0
    if value >= _INT_MAX:
        return _INT_MAX
    if value <= _INT_MIN:
        return _INT_MIN
    return int(value)


def java_long(value):
    value = float(value)
    if value != value:
        return 0
    if value >= 9.223372036854776e18:
        return 9223372036854775807
    if value <= -9.223372036854776e18:
        return -9223372036854775808
    return int(value)


def abstract(signature):
    return _exc('java.lang.AbstractMethodError', 'abstract method "%s"' % signature)


class static_or_instance(object):
    def __init__(self, static, instance):
        self._static = static
        self._instance = instance

    def __get__(self, instance, owner):
        if instance is None:
            return self._static
        return self._instance.__get__(instance, owner)


def class_name(value):
    if isinstance(value, JavaObject):
        return value.getClass().getName()
    return type(value).__module__ + '.' + type(value).__qualname__


def call(listener, name, *arguments):
    handler = getattr(listener, name, None)
    if handler is None or isinstance(listener, type):
        if not callable(listener):
            raise _exc('java.lang.ClassCastException', '%s cannot be used as a listener with method %s' % (type(listener).__name__, name))
        handler = listener
    return handler(*arguments)


def _hex(value):
    return '%x' % (int(value) & 0xffffffff)


_ids_lock = threading.Lock()
_id_random = random.SystemRandom()


def next_event_id():
    with _ids_lock:
        value = _id_random.getrandbits(30)
    return _i32(value | 0xC0000000)


_sequence = itertools.count()


@java_class('android.view.InputDevice')
class InputDevice(JavaObject):
    SOURCE_CLASS_MASK = 0x000000ff
    SOURCE_CLASS_NONE = 0x00000000
    SOURCE_CLASS_BUTTON = 0x00000001
    SOURCE_CLASS_POINTER = 0x00000002
    SOURCE_CLASS_TRACKBALL = 0x00000004
    SOURCE_CLASS_POSITION = 0x00000008
    SOURCE_CLASS_JOYSTICK = 0x00000010
    SOURCE_UNKNOWN = 0x00000000
    SOURCE_KEYBOARD = 0x00000100 | SOURCE_CLASS_BUTTON
    SOURCE_DPAD = 0x00000200 | SOURCE_CLASS_BUTTON
    SOURCE_GAMEPAD = 0x00000400 | SOURCE_CLASS_BUTTON
    SOURCE_TOUCHSCREEN = 0x00001000 | SOURCE_CLASS_POINTER
    SOURCE_MOUSE = 0x00002000 | SOURCE_CLASS_POINTER
    SOURCE_STYLUS = 0x00004000 | SOURCE_CLASS_POINTER
    SOURCE_BLUETOOTH_STYLUS = 0x00008000 | SOURCE_STYLUS
    SOURCE_TRACKBALL = 0x00010000 | SOURCE_CLASS_TRACKBALL
    SOURCE_MOUSE_RELATIVE = 0x00020000 | SOURCE_CLASS_TRACKBALL
    SOURCE_TOUCHPAD = 0x00100000 | SOURCE_CLASS_POSITION
    SOURCE_TOUCH_NAVIGATION = 0x00200000 | SOURCE_CLASS_NONE
    SOURCE_ROTARY_ENCODER = 0x00400000 | SOURCE_CLASS_NONE
    SOURCE_JOYSTICK = 0x01000000 | SOURCE_CLASS_JOYSTICK
    SOURCE_HDMI = 0x02000000 | SOURCE_CLASS_BUTTON
    SOURCE_SENSOR = 0x04000000 | SOURCE_CLASS_NONE
    SOURCE_ANY = -256
    MOTION_RANGE_X = 0
    MOTION_RANGE_Y = 1
    MOTION_RANGE_PRESSURE = 2
    MOTION_RANGE_SIZE = 3
    MOTION_RANGE_TOUCH_MAJOR = 4
    MOTION_RANGE_TOUCH_MINOR = 5
    MOTION_RANGE_TOOL_MAJOR = 6
    MOTION_RANGE_TOOL_MINOR = 7
    MOTION_RANGE_ORIENTATION = 8
    KEYBOARD_TYPE_NONE = 0
    KEYBOARD_TYPE_NON_ALPHABETIC = 1
    KEYBOARD_TYPE_ALPHABETIC = 2

    _devices = {}
    _devices_lock = threading.Lock()

    @java_class('android.view.InputDevice$MotionRange')
    class MotionRange(JavaObject):
        def __init__(self, axis, source, minimum, maximum, flat, fuzz, resolution):
            self.mAxis = int(axis)
            self.mSource = int(source)
            self.mMin = float32(minimum)
            self.mMax = float32(maximum)
            self.mFlat = float32(flat)
            self.mFuzz = float32(fuzz)
            self.mResolution = float32(resolution)

        def getAxis(self):
            return self.mAxis

        def getSource(self):
            return self.mSource

        def isFromSource(self, source):
            return (self.mSource & int(source)) == int(source)

        def getMin(self):
            return self.mMin

        def getMax(self):
            return self.mMax

        def getRange(self):
            return float32(self.mMax - self.mMin)

        def getFlat(self):
            return self.mFlat

        def getFuzz(self):
            return self.mFuzz

        def getResolution(self):
            return self.mResolution

    def __init__(self, identifier, name, sources, keyboard_type, is_virtual, ranges=()):
        self.mId = int(identifier)
        self.mName = name
        self.mSources = int(sources)
        self.mKeyboardType = int(keyboard_type)
        self.mIsVirtual = bool(is_virtual)
        self.mMotionRanges = list(ranges)

    @staticmethod
    def register(device):
        with InputDevice._devices_lock:
            InputDevice._devices[device.mId] = device
        return device

    @staticmethod
    def getDevice(identifier):
        with InputDevice._devices_lock:
            return InputDevice._devices.get(int(identifier))

    @staticmethod
    def getDeviceIds():
        with InputDevice._devices_lock:
            return jvm.array_type('int')(sorted(InputDevice._devices))

    def getId(self):
        return self.mId

    def getName(self):
        return self.mName

    def getDescriptor(self):
        return '%x' % (hash(self.mName) & 0xffffffff)

    def getSources(self):
        return self.mSources

    def supportsSource(self, source):
        return (self.mSources & int(source)) == int(source)

    def getKeyboardType(self):
        return self.mKeyboardType

    def isVirtual(self):
        return self.mIsVirtual

    def isExternal(self):
        return False

    def isFullKeyboard(self):
        return (self.mSources & InputDevice.SOURCE_KEYBOARD) == InputDevice.SOURCE_KEYBOARD and self.mKeyboardType == InputDevice.KEYBOARD_TYPE_ALPHABETIC

    def isEnabled(self):
        return True

    def getKeyCharacterMap(self):
        return KeyCharacterMap.load(self.mId)

    def getMotionRange(self, axis, source=None):
        for motion_range in self.mMotionRanges:
            if motion_range.mAxis == int(axis) and (source is None or motion_range.mSource == int(source)):
                return motion_range
        return None

    def getMotionRanges(self):
        return jcollections.ArrayList(self.mMotionRanges)

    def hasVibrator(self):
        return False

    def toString(self):
        return 'Input Device %d: %s' % (self.mId, self.mName)


VIRTUAL_KEYBOARD_ID = -1
TOUCHSCREEN_ID = 1


def register_touchscreen(width_px, height_px):
    ranges = [InputDevice.MotionRange(axis, InputDevice.SOURCE_TOUCHSCREEN, 0.0, maximum, 0.0, 0.0, 0.0)
              for axis, maximum in ((0, max(0, width_px - 1)), (1, max(0, height_px - 1)), (2, 1.0), (3, 1.0))]
    return InputDevice.register(InputDevice(TOUCHSCREEN_ID, 'onegram-touchscreen', InputDevice.SOURCE_TOUCHSCREEN, InputDevice.KEYBOARD_TYPE_NONE, False, ranges))


InputDevice.register(InputDevice(VIRTUAL_KEYBOARD_ID, 'Virtual', InputDevice.SOURCE_KEYBOARD | InputDevice.SOURCE_DPAD, InputDevice.KEYBOARD_TYPE_ALPHABETIC, True))
register_touchscreen(1, 1)


@java_class('android.view.InputEvent')
class InputEvent(JavaObject):
    PARCEL_TOKEN_MOTION_EVENT = 1
    PARCEL_TOKEN_KEY_EVENT = 2

    def __init__(self):
        self.mSeq = next(_sequence)
        self.mRecycled = False

    def getDevice(self):
        return InputDevice.getDevice(self.getDeviceId())

    def isFromSource(self, source):
        return (self.getSource() & int(source)) == int(source)

    def recycle(self):
        if self.mRecycled:
            raise _exc('java.lang.RuntimeException', self.toString() + ' recycled twice!')
        self.mRecycled = True

    def recycleIfNeededAfterDispatch(self):
        self.recycle()

    def prepareForReuse(self):
        self.mRecycled = False
        self.mSeq = next(_sequence)

    def getSequenceNumber(self):
        return self.mSeq

    def describeContents(self):
        return 0


_IDENTITY = (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)


def _multiply(left, right):
    return tuple(sum(left[row * 3 + k] * right[k * 3 + column] for k in range(3)) for row in range(3) for column in range(3))


def _apply(matrix, x, y):
    return matrix[0] * x + matrix[1] * y + matrix[2], matrix[3] * x + matrix[4] * y + matrix[5]


def _apply_vector(matrix, x, y):
    return matrix[0] * x + matrix[1] * y, matrix[3] * x + matrix[4] * y


def _with_translation(matrix, tx, ty):
    return matrix[:2] + (float(tx),) + matrix[3:5] + (float(ty),) + matrix[6:]


def _inverse(matrix):
    a, b, c, d, e, f = matrix[:6]
    determinant = a * e - b * d
    if determinant == 0:
        return _IDENTITY
    ia, ib, id_, ie = e / determinant, -b / determinant, -d / determinant, a / determinant
    return (ia, ib, -(ia * c + ib * f), id_, ie, -(id_ * c + ie * f), 0.0, 0.0, 1.0)


def _transform_angle(matrix, angle):
    x, y = _apply_vector(matrix, math.sin(angle), -math.cos(angle))
    return math.atan2(x, -y)


def _matrix_values(matrix):
    values = jvm.array_type('float')([0.0] * 9)
    matrix.getValues(values)
    return tuple(float(value) for value in values)


_AXIS_LABELS = {0: 'X', 1: 'Y', 2: 'PRESSURE', 3: 'SIZE', 4: 'TOUCH_MAJOR', 5: 'TOUCH_MINOR', 6: 'TOOL_MAJOR', 7: 'TOOL_MINOR',
                8: 'ORIENTATION', 9: 'VSCROLL', 10: 'HSCROLL', 11: 'Z', 12: 'RX', 13: 'RY', 14: 'RZ', 15: 'HAT_X', 16: 'HAT_Y',
                17: 'LTRIGGER', 18: 'RTRIGGER', 19: 'THROTTLE', 20: 'RUDDER', 21: 'WHEEL', 22: 'GAS', 23: 'BRAKE', 24: 'DISTANCE',
                25: 'TILT', 26: 'SCROLL', 27: 'RELATIVE_X', 28: 'RELATIVE_Y', 48: 'GESTURE_X_OFFSET', 49: 'GESTURE_Y_OFFSET',
                50: 'GESTURE_SCROLL_X_DISTANCE', 51: 'GESTURE_SCROLL_Y_DISTANCE', 52: 'GESTURE_PINCH_SCALE_FACTOR'}
_AXIS_LABELS.update({32 + index: 'GENERIC_%d' % (index + 1) for index in range(16)})
_AXIS_BY_LABEL = {label: axis for axis, label in _AXIS_LABELS.items()}
_NAMED_AXES = (0, 1, 2, 3, 4, 5, 6, 7, 8, 27, 28)
_NAMED_FIELDS = ('x', 'y', 'pressure', 'size', 'touchMajor', 'touchMinor', 'toolMajor', 'toolMinor', 'orientation', 'relativeX', 'relativeY')
_FIELD_BY_AXIS = dict(zip(_NAMED_AXES, _NAMED_FIELDS))


@java_class('android.view.MotionEvent$PointerCoords')
class PointerCoords(JavaObject):
    def __init__(self, other=None):
        self.clear()
        if other is not None:
            self.copyFrom(other)

    @staticmethod
    def createArray(size):
        return jvm.array_type('android.view.MotionEvent$PointerCoords')([PointerCoords() for _index in range(int(size))])

    def clear(self):
        self.mPackedAxes = {}
        self.x = 0.0
        self.y = 0.0
        self.pressure = 0.0
        self.size = 0.0
        self.touchMajor = 0.0
        self.touchMinor = 0.0
        self.toolMajor = 0.0
        self.toolMinor = 0.0
        self.orientation = 0.0
        self.relativeX = 0.0
        self.relativeY = 0.0
        self.isResampled = False

    def copyFrom(self, other):
        self.mPackedAxes = dict(other.mPackedAxes)
        for name in _NAMED_FIELDS:
            setattr(self, name, getattr(other, name))
        self.isResampled = other.isResampled

    def getAxisValue(self, axis):
        axis = int(axis)
        name = _FIELD_BY_AXIS.get(axis)
        if name is not None:
            return float32(getattr(self, name))
        if axis < 0 or axis > 63:
            raise _exc('java.lang.IllegalArgumentException', 'Axis out of range.')
        return self.mPackedAxes.get(axis, 0.0)

    def setAxisValue(self, axis, value):
        axis = int(axis)
        name = _FIELD_BY_AXIS.get(axis)
        if name is not None:
            setattr(self, name, float32(value))
            return
        if axis < 0 or axis > 63:
            raise _exc('java.lang.IllegalArgumentException', 'Axis out of range.')
        self.mPackedAxes[axis] = float32(value)


@java_class('android.view.MotionEvent$PointerProperties')
class PointerProperties(JavaObject):
    def __init__(self, other=None):
        self.clear()
        if other is not None:
            self.copyFrom(other)

    @staticmethod
    def createArray(size):
        return jvm.array_type('android.view.MotionEvent$PointerProperties')([PointerProperties() for _index in range(int(size))])

    def clear(self):
        self.id = MotionEvent.INVALID_POINTER_ID
        self.toolType = MotionEvent.TOOL_TYPE_UNKNOWN

    def copyFrom(self, other):
        self.id = other.id
        self.toolType = other.toolType

    def equals(self, other):
        return isinstance(other, PointerProperties) and other.id == self.id and other.toolType == self.toolType

    def hashCode(self):
        return _i32(int(self.id) | (int(self.toolType) << 8))


def _raw_coords(coords, x_offset, y_offset):
    values = {}
    for axis, name in zip(_NAMED_AXES, _NAMED_FIELDS):
        value = float(getattr(coords, name))
        if axis == 0:
            value -= x_offset
        elif axis == 1:
            value -= y_offset
        value = float32(value)
        if value != 0.0:
            values[axis] = value
    for axis, value in coords.mPackedAxes.items():
        if value != 0.0:
            values[axis] = float32(value)
    return values


class _MotionEventFeatures(InputEvent):
    NS_PER_MS = 1000000
    INVALID_POINTER_ID = -1
    ACTION_MASK = 0xff
    ACTION_DOWN = 0
    ACTION_UP = 1
    ACTION_MOVE = 2
    ACTION_CANCEL = 3
    ACTION_OUTSIDE = 4
    ACTION_POINTER_DOWN = 5
    ACTION_POINTER_UP = 6
    ACTION_HOVER_MOVE = 7
    ACTION_SCROLL = 8
    ACTION_HOVER_ENTER = 9
    ACTION_HOVER_EXIT = 10
    ACTION_BUTTON_PRESS = 11
    ACTION_BUTTON_RELEASE = 12
    ACTION_POINTER_INDEX_MASK = 0xff00
    ACTION_POINTER_INDEX_SHIFT = 8
    ACTION_POINTER_1_DOWN = ACTION_POINTER_DOWN | 0x0000
    ACTION_POINTER_2_DOWN = ACTION_POINTER_DOWN | 0x0100
    ACTION_POINTER_3_DOWN = ACTION_POINTER_DOWN | 0x0200
    ACTION_POINTER_1_UP = ACTION_POINTER_UP | 0x0000
    ACTION_POINTER_2_UP = ACTION_POINTER_UP | 0x0100
    ACTION_POINTER_3_UP = ACTION_POINTER_UP | 0x0200
    ACTION_POINTER_ID_MASK = 0xff00
    ACTION_POINTER_ID_SHIFT = 8
    FLAG_WINDOW_IS_OBSCURED = 0x1
    FLAG_WINDOW_IS_PARTIALLY_OBSCURED = 0x2
    FLAG_HOVER_EXIT_PENDING = 0x4
    FLAG_IS_GENERATED_GESTURE = 0x8
    FLAG_CANCELED = 0x20
    FLAG_NO_FOCUS_CHANGE = 0x40
    FLAG_IS_ACCESSIBILITY_EVENT = 0x800
    FLAG_TAINTED = -2147483648
    FLAG_TARGET_ACCESSIBILITY_FOCUS = 0x40000000
    EDGE_TOP = 0x00000001
    EDGE_BOTTOM = 0x00000002
    EDGE_LEFT = 0x00000004
    EDGE_RIGHT = 0x00000008
    AXIS_X = 0
    AXIS_Y = 1
    AXIS_PRESSURE = 2
    AXIS_SIZE = 3
    AXIS_TOUCH_MAJOR = 4
    AXIS_TOUCH_MINOR = 5
    AXIS_TOOL_MAJOR = 6
    AXIS_TOOL_MINOR = 7
    AXIS_ORIENTATION = 8
    AXIS_VSCROLL = 9
    AXIS_HSCROLL = 10
    AXIS_Z = 11
    AXIS_RX = 12
    AXIS_RY = 13
    AXIS_RZ = 14
    AXIS_HAT_X = 15
    AXIS_HAT_Y = 16
    AXIS_LTRIGGER = 17
    AXIS_RTRIGGER = 18
    AXIS_THROTTLE = 19
    AXIS_RUDDER = 20
    AXIS_WHEEL = 21
    AXIS_GAS = 22
    AXIS_BRAKE = 23
    AXIS_DISTANCE = 24
    AXIS_TILT = 25
    AXIS_SCROLL = 26
    AXIS_RELATIVE_X = 27
    AXIS_RELATIVE_Y = 28
    AXIS_GENERIC_1 = 32
    AXIS_GENERIC_2 = 33
    AXIS_GENERIC_3 = 34
    AXIS_GENERIC_4 = 35
    AXIS_GENERIC_5 = 36
    AXIS_GENERIC_6 = 37
    AXIS_GENERIC_7 = 38
    AXIS_GENERIC_8 = 39
    AXIS_GENERIC_9 = 40
    AXIS_GENERIC_10 = 41
    AXIS_GENERIC_11 = 42
    AXIS_GENERIC_12 = 43
    AXIS_GENERIC_13 = 44
    AXIS_GENERIC_14 = 45
    AXIS_GENERIC_15 = 46
    AXIS_GENERIC_16 = 47
    AXIS_GESTURE_X_OFFSET = 48
    AXIS_GESTURE_Y_OFFSET = 49
    AXIS_GESTURE_SCROLL_X_DISTANCE = 50
    AXIS_GESTURE_SCROLL_Y_DISTANCE = 51
    AXIS_GESTURE_PINCH_SCALE_FACTOR = 52
    BUTTON_PRIMARY = 1 << 0
    BUTTON_SECONDARY = 1 << 1
    BUTTON_TERTIARY = 1 << 2
    BUTTON_BACK = 1 << 3
    BUTTON_FORWARD = 1 << 4
    BUTTON_STYLUS_PRIMARY = 1 << 5
    BUTTON_STYLUS_SECONDARY = 1 << 6
    CLASSIFICATION_NONE = 0
    CLASSIFICATION_AMBIGUOUS_GESTURE = 1
    CLASSIFICATION_DEEP_PRESS = 2
    CLASSIFICATION_TWO_FINGER_SWIPE = 3
    CLASSIFICATION_MULTI_FINGER_SWIPE = 4
    CLASSIFICATION_PINCH = 5
    TOOL_TYPE_UNKNOWN = 0
    TOOL_TYPE_FINGER = 1
    TOOL_TYPE_STYLUS = 2
    TOOL_TYPE_MOUSE = 3
    TOOL_TYPE_ERASER = 4
    TOOL_TYPE_PALM = 5
    HISTORY_CURRENT = -0x80000000
    INVALID_CURSOR_POSITION = float('nan')
    MAX_RECYCLED = 10
    MAX_POINTERS = 16
    MAX_POINTER_ID = 31
    PointerCoords = PointerCoords
    PointerProperties = PointerProperties

    _BUTTON_SYMBOLIC_NAMES = ('BUTTON_PRIMARY', 'BUTTON_SECONDARY', 'BUTTON_TERTIARY', 'BUTTON_BACK', 'BUTTON_FORWARD',
                              'BUTTON_STYLUS_PRIMARY', 'BUTTON_STYLUS_SECONDARY') + tuple('0x%08x' % (1 << index) for index in range(7, 32))
    _TOOL_TYPE_SYMBOLIC_NAMES = {0: 'TOOL_TYPE_UNKNOWN', 1: 'TOOL_TYPE_FINGER', 2: 'TOOL_TYPE_STYLUS', 3: 'TOOL_TYPE_MOUSE',
                                 4: 'TOOL_TYPE_ERASER', 5: 'TOOL_TYPE_PALM'}
    _recycler_lock = threading.Lock()
    _recycler = []

    def __init__(self):
        InputEvent.__init__(self)
        self._reset()

    def _reset(self):
        self.mId = 0
        self.mDeviceId = 0
        self.mSource = 0
        self.mDisplayId = 0
        self.mAction = 0
        self.mActionButton = 0
        self.mFlags = 0
        self.mEdgeFlags = 0
        self.mMetaState = 0
        self.mButtonState = 0
        self.mClassification = 0
        self.mTransform = _IDENTITY
        self.mRawTransform = _IDENTITY
        self.mXPrecision = 0.0
        self.mYPrecision = 0.0
        self.mRawXCursorPosition = float('nan')
        self.mRawYCursorPosition = float('nan')
        self.mDownTime = 0
        self.mSampleEventTimes = []
        self.mPointerProperties = []
        self.mSamplePointerCoords = []

    @staticmethod
    def _obtain():
        with MotionEvent._recycler_lock:
            if MotionEvent._recycler:
                event = MotionEvent._recycler.pop()
                event.prepareForReuse()
                event._reset()
                return event
        return MotionEvent()

    def recycle(self):
        InputEvent.recycle(self)
        with MotionEvent._recycler_lock:
            if len(MotionEvent._recycler) < MotionEvent.MAX_RECYCLED:
                MotionEvent._recycler.append(self)

    def _initialize(self, device_id, source, display_id, action, flags, edge_flags, meta_state, button_state, classification,
                    x_offset, y_offset, x_precision, y_precision, down_time_nanos, event_time_nanos, pointer_count, properties, coords,
                    event_id=None):
        pointer_count = int(pointer_count)
        if pointer_count < 1:
            raise _exc('java.lang.IllegalArgumentException', 'pointerCount must be at least 1')
        if pointer_count > MotionEvent.MAX_POINTERS:
            raise _exc('java.lang.IllegalArgumentException', 'pointerCount must not exceed %d' % MotionEvent.MAX_POINTERS)
        if properties is None:
            raise _exc('java.lang.IllegalArgumentException', 'pointerProperties array must not be null')
        if len(properties) < pointer_count:
            raise _exc('java.lang.IllegalArgumentException', 'pointerProperties array must be large enough to hold all pointers')
        if coords is None:
            raise _exc('java.lang.IllegalArgumentException', 'pointerCoords array must not be null')
        if len(coords) < pointer_count:
            raise _exc('java.lang.IllegalArgumentException', 'pointerCoords array must be large enough to hold all pointers')
        self.mId = next_event_id() if event_id is None else event_id
        self.mDeviceId = int(device_id)
        self.mSource = int(source)
        self.mDisplayId = int(display_id)
        self.mAction = int(action)
        self.mActionButton = 0
        self.mFlags = int(flags)
        self.mEdgeFlags = int(edge_flags)
        self.mMetaState = int(meta_state)
        self.mButtonState = int(button_state)
        self.mClassification = int(classification)
        self.mTransform = _with_translation(_IDENTITY, float32(x_offset), float32(y_offset))
        self.mRawTransform = _IDENTITY
        self.mXPrecision = float32(x_precision)
        self.mYPrecision = float32(y_precision)
        self.mRawXCursorPosition = float('nan')
        self.mRawYCursorPosition = float('nan')
        self.mDownTime = int(down_time_nanos)
        self.mSampleEventTimes = [int(event_time_nanos)]
        self.mPointerProperties = []
        for index in range(pointer_count):
            item = properties[index]
            if item is None:
                raise _exc('java.lang.NullPointerException', 'pointerProperties')
            self.mPointerProperties.append((int(item.id), int(item.toolType)))
        sample = []
        for index in range(pointer_count):
            item = coords[index]
            if item is None:
                raise _exc('java.lang.NullPointerException', 'pointerCoords')
            sample.append(_raw_coords(item, float32(x_offset), float32(y_offset)))
        self.mSamplePointerCoords = [sample]
        self._update_cursor_position()
        return True

    def _update_cursor_position(self):
        if self.mSource != InputDevice.SOURCE_MOUSE:
            self.mRawXCursorPosition = float('nan')
            self.mRawYCursorPosition = float('nan')
            return
        count = self.getPointerCount()
        x = sum(float(self.getX(index)) for index in range(count)) / count
        y = sum(float(self.getY(index)) for index in range(count)) / count
        self._set_cursor_position(x, y)

    def _set_cursor_position(self, x, y):
        raw_x, raw_y = _apply(_inverse(self.mTransform), x, y)
        self.mRawXCursorPosition = float32(raw_x)
        self.mRawYCursorPosition = float32(raw_y)

    @staticmethod
    def obtain(*arguments):
        count = len(arguments)
        if count == 1:
            other = arguments[0]
            if other is None:
                raise _exc('java.lang.IllegalArgumentException', 'other motion event must not be null')
            event = MotionEvent._obtain()
            event._copy_from(other, True)
            return event
        if count == 6:
            down, when, action, x, y, meta = arguments
            return MotionEvent.obtain(down, when, action, x, y, 1.0, 1.0, meta, 1.0, 1.0, 0, 0)
        if count == 12:
            down, when, action, x, y, pressure, size, meta, x_precision, y_precision, device, edge = arguments
            return MotionEvent.obtain(down, when, action, x, y, pressure, size, meta, x_precision, y_precision, device, edge,
                                      InputDevice.SOURCE_CLASS_POINTER, 0)
        if count == 13 and not isinstance(arguments[4], (list, tuple)):
            down, when, action, _pointers, x, y, pressure, size, meta, x_precision, y_precision, device, edge = arguments
            return MotionEvent.obtain(down, when, action, x, y, pressure, size, meta, x_precision, y_precision, device, edge)
        if count == 13:
            down, when, action, pointers, ids, coords, meta, x_precision, y_precision, device, edge, source, flags = arguments
            properties = []
            for index in range(int(pointers)):
                item = PointerProperties()
                item.id = int(ids[index])
                properties.append(item)
            return MotionEvent.obtain(down, when, action, pointers, properties, coords, meta, 0, x_precision, y_precision, device,
                                      edge, source, flags)
        if count == 14 and not isinstance(arguments[4], (list, tuple)):
            down, when, action, x, y, pressure, size, meta, x_precision, y_precision, device, edge, source, display = arguments
            item = PointerProperties()
            item.id = 0
            coords = PointerCoords()
            coords.x = float32(x)
            coords.y = float32(y)
            coords.pressure = float32(pressure)
            coords.size = float32(size)
            event = MotionEvent._obtain()
            event._initialize(device, source, display, action, 0, edge, meta, 0, MotionEvent.CLASSIFICATION_NONE, 0.0, 0.0,
                              x_precision, y_precision, int(down) * MotionEvent.NS_PER_MS, int(when) * MotionEvent.NS_PER_MS, 1, [item],
                              [coords])
            return event
        if count == 14:
            down, when, action, pointers, properties, coords, meta, buttons, x_precision, y_precision, device, edge, source, flags = arguments
            return MotionEvent.obtain(down, when, action, pointers, properties, coords, meta, buttons, x_precision, y_precision, device,
                                      edge, source, 0, flags)
        if count == 15:
            return MotionEvent.obtain(*(arguments + (MotionEvent.CLASSIFICATION_NONE,)))
        if count == 16:
            (down, when, action, pointers, properties, coords, meta, buttons, x_precision, y_precision, device, edge, source, display,
             flags, classification) = arguments
            event = MotionEvent._obtain()
            event._initialize(device, source, display, action, flags, edge, meta, buttons, classification, 0.0, 0.0, x_precision,
                              y_precision, int(down) * MotionEvent.NS_PER_MS, int(when) * MotionEvent.NS_PER_MS, pointers, properties,
                              coords)
            return event
        raise _exc('java.lang.IllegalArgumentException', 'No MotionEvent.obtain overload takes %d arguments' % count)

    @staticmethod
    def obtainNoHistory(other):
        if other is None:
            raise _exc('java.lang.IllegalArgumentException', 'other motion event must not be null')
        event = MotionEvent._obtain()
        event._copy_from(other, False)
        return event

    def _copy_from(self, other, keep_history):
        self.mId = other.mId
        self.mDeviceId = other.mDeviceId
        self.mSource = other.mSource
        self.mDisplayId = other.mDisplayId
        self.mAction = other.mAction
        self.mActionButton = other.mActionButton
        self.mFlags = other.mFlags
        self.mEdgeFlags = other.mEdgeFlags
        self.mMetaState = other.mMetaState
        self.mButtonState = other.mButtonState
        self.mClassification = other.mClassification
        self.mTransform = other.mTransform
        self.mRawTransform = other.mRawTransform
        self.mXPrecision = other.mXPrecision
        self.mYPrecision = other.mYPrecision
        self.mRawXCursorPosition = other.mRawXCursorPosition
        self.mRawYCursorPosition = other.mRawYCursorPosition
        self.mDownTime = other.mDownTime
        self.mPointerProperties = list(other.mPointerProperties)
        if keep_history:
            self.mSampleEventTimes = list(other.mSampleEventTimes)
            self.mSamplePointerCoords = [[dict(coords) for coords in sample] for sample in other.mSamplePointerCoords]
        else:
            self.mSampleEventTimes = [other.mSampleEventTimes[-1]]
            self.mSamplePointerCoords = [[dict(coords) for coords in other.mSamplePointerCoords[-1]]]

    def copy(self):
        return MotionEvent.obtain(self)

    @staticmethod
    def from_host(down_time_nanos, event_time_nanos, action, pointers, source=InputDevice.SOURCE_TOUCHSCREEN, device_id=TOUCHSCREEN_ID,
                  raw_offset=(0.0, 0.0), flags=0, meta_state=0, button_state=0):
        properties = []
        coords = []
        for pointer_id, tool_type, x, y, pressure, size in pointers:
            item = PointerProperties()
            item.id = int(pointer_id)
            item.toolType = int(tool_type)
            properties.append(item)
            coordinate = PointerCoords()
            coordinate.x = float32(x)
            coordinate.y = float32(y)
            coordinate.pressure = float32(pressure)
            coordinate.size = float32(size)
            coords.append(coordinate)
        event = MotionEvent._obtain()
        event._initialize(device_id, source, 0, action, flags, 0, meta_state, button_state, MotionEvent.CLASSIFICATION_NONE, 0.0, 0.0,
                          1.0, 1.0, down_time_nanos, event_time_nanos, len(properties), properties, coords)
        event.mRawTransform = _with_translation(_IDENTITY, float(raw_offset[0]), float(raw_offset[1]))
        return event

    def scale(self, factor):
        factor = float32(factor)
        if factor == 1.0:
            return
        self.mTransform = _with_translation(self.mTransform, float32(self.mTransform[2] * factor), float32(self.mTransform[5] * factor))
        self.mRawTransform = _with_translation(self.mRawTransform, float32(self.mRawTransform[2] * factor),
                                               float32(self.mRawTransform[5] * factor))
        self.mXPrecision = float32(self.mXPrecision * factor)
        self.mYPrecision = float32(self.mYPrecision * factor)
        for sample in self.mSamplePointerCoords:
            for coords in sample:
                for axis in (0, 1, 4, 5, 6, 7, 27, 28):
                    if axis in coords:
                        coords[axis] = float32(coords[axis] * factor)

    def getId(self):
        return self.mId

    def getDeviceId(self):
        return self.mDeviceId

    def getSource(self):
        return self.mSource

    def setSource(self, source):
        if int(source) == self.mSource:
            return
        self.mSource = int(source)
        self._update_cursor_position()

    def getDisplayId(self):
        return self.mDisplayId

    def setDisplayId(self, display_id):
        self.mDisplayId = int(display_id)

    def getAction(self):
        return self.mAction

    def getActionMasked(self):
        return self.mAction & MotionEvent.ACTION_MASK

    def getActionIndex(self):
        return (self.mAction & MotionEvent.ACTION_POINTER_INDEX_MASK) >> MotionEvent.ACTION_POINTER_INDEX_SHIFT

    def isTouchEvent(self):
        if self.mSource & InputDevice.SOURCE_CLASS_POINTER:
            return (self.mAction & MotionEvent.ACTION_MASK) in (0, 1, 2, 3, 4, 5, 6)
        return False

    def isStylusPointer(self):
        index = self.getActionIndex()
        return self.isFromSource(InputDevice.SOURCE_STYLUS) and self.getToolType(index) in (MotionEvent.TOOL_TYPE_STYLUS,
                                                                                          MotionEvent.TOOL_TYPE_ERASER)

    def isHoverEvent(self):
        return self.getActionMasked() in (MotionEvent.ACTION_HOVER_ENTER, MotionEvent.ACTION_HOVER_EXIT, MotionEvent.ACTION_HOVER_MOVE)

    def getFlags(self):
        return self.mFlags

    def isTainted(self):
        return (self.mFlags & MotionEvent.FLAG_TAINTED) != 0

    def setTainted(self, tainted):
        self.mFlags = _i32(self.mFlags | MotionEvent.FLAG_TAINTED) if tainted else self.mFlags & ~MotionEvent.FLAG_TAINTED

    def isTargetAccessibilityFocus(self):
        return (self.mFlags & MotionEvent.FLAG_TARGET_ACCESSIBILITY_FOCUS) != 0

    def setTargetAccessibilityFocus(self, targets_focus):
        if targets_focus:
            self.mFlags |= MotionEvent.FLAG_TARGET_ACCESSIBILITY_FOCUS
        else:
            self.mFlags &= ~MotionEvent.FLAG_TARGET_ACCESSIBILITY_FOCUS

    def isHoverExitPending(self):
        return (self.mFlags & MotionEvent.FLAG_HOVER_EXIT_PENDING) != 0

    def setHoverExitPending(self, pending):
        if pending:
            self.mFlags |= MotionEvent.FLAG_HOVER_EXIT_PENDING
        else:
            self.mFlags &= ~MotionEvent.FLAG_HOVER_EXIT_PENDING

    def getDownTime(self):
        return self.mDownTime // MotionEvent.NS_PER_MS

    def setDownTime(self, down_time):
        self.mDownTime = int(down_time) * MotionEvent.NS_PER_MS

    def getEventTime(self):
        return self.mSampleEventTimes[-1] // MotionEvent.NS_PER_MS

    def getEventTimeNano(self):
        return self.mSampleEventTimes[-1]

    def getEventTimeNanos(self):
        return self.mSampleEventTimes[-1]

    def _check_pointer(self, index):
        index = int(index)
        if index < 0 or index >= len(self.mPointerProperties):
            raise _exc('java.lang.IllegalArgumentException', 'pointerIndex out of range')
        return index

    def _check_history(self, position):
        position = int(position)
        if position == MotionEvent.HISTORY_CURRENT:
            return len(self.mSamplePointerCoords) - 1
        if position < 0 or position >= len(self.mSamplePointerCoords) - 1:
            raise _exc('java.lang.IllegalArgumentException', 'historyPos out of range')
        return position

    def _disregards_transform(self):
        source = self.mSource
        return ((source & InputDevice.SOURCE_CLASS_JOYSTICK) == InputDevice.SOURCE_CLASS_JOYSTICK
                or (source & InputDevice.SOURCE_CLASS_POSITION) == InputDevice.SOURCE_CLASS_POSITION
                or (source & InputDevice.SOURCE_MOUSE_RELATIVE) == InputDevice.SOURCE_MOUSE_RELATIVE)

    def _transformed(self, transform, axis, coords):
        if self._disregards_transform():
            return coords.get(axis, 0.0)
        if axis in (0, 1):
            x, y = coords.get(0, 0.0), coords.get(1, 0.0)
            if (self.mSource & InputDevice.SOURCE_CLASS_POINTER) == InputDevice.SOURCE_CLASS_POINTER:
                result = _apply(transform, x, y)
            else:
                result = _apply_vector(transform, x, y)
            return float32(result[axis])
        if axis in (27, 28):
            result = _apply_vector(transform, coords.get(27, 0.0), coords.get(28, 0.0))
            return float32(result[axis - 27])
        if axis == 8:
            return float32(_transform_angle(transform, coords.get(8, 0.0)))
        return coords.get(axis, 0.0)

    def _axis(self, axis, index, sample, raw=False):
        coords = self.mSamplePointerCoords[sample][index]
        return self._transformed(self.mRawTransform if raw else self.mTransform, int(axis), coords)

    def getX(self, index=0):
        return self._axis(0, self._check_pointer(index), -1)

    def getY(self, index=0):
        return self._axis(1, self._check_pointer(index), -1)

    def getPressure(self, index=0):
        return self._axis(2, self._check_pointer(index), -1)

    def getSize(self, index=0):
        return self._axis(3, self._check_pointer(index), -1)

    def getTouchMajor(self, index=0):
        return self._axis(4, self._check_pointer(index), -1)

    def getTouchMinor(self, index=0):
        return self._axis(5, self._check_pointer(index), -1)

    def getToolMajor(self, index=0):
        return self._axis(6, self._check_pointer(index), -1)

    def getToolMinor(self, index=0):
        return self._axis(7, self._check_pointer(index), -1)

    def getOrientation(self, index=0):
        return self._axis(8, self._check_pointer(index), -1)

    def getAxisValue(self, axis, index=0):
        return self._axis(axis, self._check_pointer(index), -1)

    def getPointerCount(self):
        return len(self.mPointerProperties)

    def getPointerId(self, index):
        return self.mPointerProperties[self._check_pointer(index)][0]

    def getToolType(self, index):
        return self.mPointerProperties[self._check_pointer(index)][1]

    def findPointerIndex(self, pointer_id):
        for index, (identifier, _tool) in enumerate(self.mPointerProperties):
            if identifier == int(pointer_id):
                return index
        return -1

    def _fill_coords(self, index, sample, out):
        coords = self.mSamplePointerCoords[sample][index]
        for axis, name in zip(_NAMED_AXES, _NAMED_FIELDS):
            setattr(out, name, self._transformed(self.mTransform, axis, coords))
        out.mPackedAxes = {axis: value for axis, value in coords.items() if axis not in _FIELD_BY_AXIS}
        out.isResampled = False

    def getPointerCoords(self, index, out):
        self._fill_coords(self._check_pointer(index), -1, out)

    def getHistoricalPointerCoords(self, index, position, out):
        self._fill_coords(self._check_pointer(index), self._check_history(position), out)

    def getPointerProperties(self, index, out):
        identifier, tool = self.mPointerProperties[self._check_pointer(index)]
        out.id = identifier
        out.toolType = tool

    def getMetaState(self):
        return self.mMetaState

    def getButtonState(self):
        return self.mButtonState

    def setButtonState(self, state):
        self.mButtonState = int(state)

    def getClassification(self):
        return self.mClassification

    def getActionButton(self):
        return self.mActionButton

    def setActionButton(self, button):
        self.mActionButton = int(button)

    def getRawX(self, index=0):
        return self._axis(0, self._check_pointer(index), -1, True)

    def getRawY(self, index=0):
        return self._axis(1, self._check_pointer(index), -1, True)

    def getXPrecision(self):
        return self.mXPrecision

    def getYPrecision(self):
        return self.mYPrecision

    def getXCursorPosition(self):
        return float32(_apply(self.mTransform, self.mRawXCursorPosition, self.mRawYCursorPosition)[0])

    def getYCursorPosition(self):
        return float32(_apply(self.mTransform, self.mRawXCursorPosition, self.mRawYCursorPosition)[1])

    def setCursorPosition(self, x, y):
        if math.isinf(x) or math.isinf(y):
            raise _exc('java.lang.IllegalArgumentException', 'x and y must be finite')
        self._set_cursor_position(float(x), float(y))

    def getXOffset(self):
        return float32(self.mTransform[2])

    def getYOffset(self):
        return float32(self.mTransform[5])

    def getHistorySize(self):
        return len(self.mSampleEventTimes) - 1

    def getHistoricalEventTime(self, position):
        return self.mSampleEventTimes[self._check_history(position)] // MotionEvent.NS_PER_MS

    def getHistoricalEventTimeNano(self, position):
        return self.mSampleEventTimes[self._check_history(position)]

    def getHistoricalEventTimeNanos(self, position):
        return self.mSampleEventTimes[self._check_history(position)]

    def _historical(self, axis, arguments):
        if len(arguments) == 1:
            index, position = 0, arguments[0]
        else:
            index, position = arguments
        return self._axis(axis, self._check_pointer(index), self._check_history(position))

    def getHistoricalX(self, *arguments):
        return self._historical(0, arguments)

    def getHistoricalY(self, *arguments):
        return self._historical(1, arguments)

    def getHistoricalPressure(self, *arguments):
        return self._historical(2, arguments)

    def getHistoricalSize(self, *arguments):
        return self._historical(3, arguments)

    def getHistoricalTouchMajor(self, *arguments):
        return self._historical(4, arguments)

    def getHistoricalTouchMinor(self, *arguments):
        return self._historical(5, arguments)

    def getHistoricalToolMajor(self, *arguments):
        return self._historical(6, arguments)

    def getHistoricalToolMinor(self, *arguments):
        return self._historical(7, arguments)

    def getHistoricalOrientation(self, *arguments):
        return self._historical(8, arguments)

    def getHistoricalAxisValue(self, axis, *arguments):
        return self._historical(axis, arguments)

    def getEdgeFlags(self):
        return self.mEdgeFlags

    def setEdgeFlags(self, flags):
        self.mEdgeFlags = int(flags)

    def setAction(self, action):
        self.mAction = int(action)

    def offsetLocation(self, delta_x, delta_y):
        delta_x, delta_y = float32(delta_x), float32(delta_y)
        if delta_x != 0.0 or delta_y != 0.0:
            self.mTransform = _with_translation(self.mTransform, float32(self.mTransform[2] + delta_x),
                                                float32(self.mTransform[5] + delta_y))

    def setLocation(self, x, y):
        old_x = self.getX()
        old_y = self.getY()
        self.offsetLocation(float32(x) - old_x, float32(y) - old_y)

    def transform(self, matrix):
        if matrix is None:
            raise _exc('java.lang.IllegalArgumentException', 'matrix must not be null')
        self.mTransform = _multiply(_matrix_values(matrix), self.mTransform)

    def applyTransform(self, matrix):
        if matrix is None:
            raise _exc('java.lang.IllegalArgumentException', 'matrix must not be null')
        values = _matrix_values(matrix)
        for sample in self.mSamplePointerCoords:
            for coords in sample:
                x, y = _apply(values, coords.get(0, 0.0), coords.get(1, 0.0))
                _store(coords, 0, x)
                _store(coords, 1, y)
                if 27 in coords or 28 in coords:
                    rx, ry = _apply_vector(values, coords.get(27, 0.0), coords.get(28, 0.0))
                    _store(coords, 27, rx)
                    _store(coords, 28, ry)
                if 8 in coords:
                    _store(coords, 8, _transform_angle(values, coords[8]))
        if self.mRawXCursorPosition == self.mRawXCursorPosition and self.mRawYCursorPosition == self.mRawYCursorPosition:
            x, y = _apply(values, self.mRawXCursorPosition, self.mRawYCursorPosition)
            self.mRawXCursorPosition = float32(x)
            self.mRawYCursorPosition = float32(y)

    def _add_sample(self, event_time_nanos, coords, meta_state):
        x_offset, y_offset = self.mTransform[2], self.mTransform[5]
        count = self.getPointerCount()
        if coords is None:
            raise _exc('java.lang.IllegalArgumentException', 'pointerCoords array must not be null')
        if len(coords) < count:
            raise _exc('java.lang.IllegalArgumentException', 'pointerCoords array must be large enough to hold all pointers')
        self.mSampleEventTimes.append(int(event_time_nanos))
        self.mSamplePointerCoords.append([_raw_coords(coords[index], x_offset, y_offset) for index in range(count)])
        self.mMetaState |= int(meta_state)

    def addBatch(self, *arguments):
        if len(arguments) == 1:
            return self._add_batch_event(arguments[0])
        if len(arguments) == 3:
            event_time, coords, meta_state = arguments
            self._add_sample(int(event_time) * MotionEvent.NS_PER_MS, coords, meta_state)
            return None
        event_time, x, y, pressure, size, meta_state = arguments
        coordinate = PointerCoords()
        coordinate.x = float32(x)
        coordinate.y = float32(y)
        coordinate.pressure = float32(pressure)
        coordinate.size = float32(size)
        self._add_sample(int(event_time) * MotionEvent.NS_PER_MS, [coordinate], meta_state)
        return None

    def _add_batch_event(self, event):
        action = self.mAction
        if action != MotionEvent.ACTION_MOVE and action != MotionEvent.ACTION_HOVER_MOVE:
            return False
        if action != event.mAction:
            return False
        if (self.mDeviceId != event.mDeviceId or self.mSource != event.mSource or self.mDisplayId != event.mDisplayId
                or self.mFlags != event.mFlags or self.mClassification != event.mClassification):
            return False
        count = self.getPointerCount()
        if count != event.getPointerCount():
            return False
        if self.mPointerProperties != event.mPointerProperties:
            return False
        for sample in range(len(event.mSamplePointerCoords)):
            coords = []
            for index in range(count):
                out = PointerCoords()
                event._fill_coords(index, sample, out)
                coords.append(out)
            self._add_sample(event.mSampleEventTimes[sample], coords, event.mMetaState)
        return True

    def isWithinBoundsNoHistory(self, left, top, right, bottom):
        for index in range(self.getPointerCount()):
            x = self._axis(0, index, -1)
            y = self._axis(1, index, -1)
            if x < left or x > right or y < top or y > bottom:
                return False
        return True

    def clampNoHistory(self, left, top, right, bottom):
        event = MotionEvent._obtain()
        count = self.getPointerCount()
        properties = []
        coords = []
        for index in range(count):
            item = PointerProperties()
            self.getPointerProperties(index, item)
            properties.append(item)
            coordinate = PointerCoords()
            self._fill_coords(index, -1, coordinate)
            coordinate.x = float32(min(max(coordinate.x, left), right))
            coordinate.y = float32(min(max(coordinate.y, top), bottom))
            coords.append(coordinate)
        event._initialize(self.mDeviceId, self.mSource, self.mDisplayId, self.mAction, self.mFlags, self.mEdgeFlags, self.mMetaState,
                          self.mButtonState, self.mClassification, self.getXOffset(), self.getYOffset(), self.mXPrecision,
                          self.mYPrecision, self.mDownTime, self.mSampleEventTimes[-1], count, properties, coords)
        return event

    def getPointerIdBits(self):
        bits = 0
        for identifier, _tool in self.mPointerProperties:
            bits |= 1 << identifier
        return _i32(bits)

    def split(self, id_bits):
        event = MotionEvent._obtain()
        old_count = self.getPointerCount()
        old_action = self.mAction
        old_masked = old_action & MotionEvent.ACTION_MASK
        old_index = (old_action & MotionEvent.ACTION_POINTER_INDEX_MASK) >> MotionEvent.ACTION_POINTER_INDEX_SHIFT
        new_index = -1
        mapping = []
        properties = []
        for index in range(old_count):
            identifier, tool = self.mPointerProperties[index]
            if (1 << identifier) & int(id_bits) & 0xffffffff:
                if index == old_index:
                    new_index = len(mapping)
                mapping.append(index)
                item = PointerProperties()
                item.id = identifier
                item.toolType = tool
                properties.append(item)
        if not mapping:
            raise _exc('java.lang.IllegalArgumentException', 'idBits did not match any ids in the event')
        if old_masked in (MotionEvent.ACTION_POINTER_DOWN, MotionEvent.ACTION_POINTER_UP):
            if new_index < 0:
                new_action = MotionEvent.ACTION_MOVE
            elif len(mapping) == 1:
                if old_masked == MotionEvent.ACTION_POINTER_DOWN:
                    new_action = MotionEvent.ACTION_DOWN
                else:
                    new_action = MotionEvent.ACTION_UP if (self.mFlags & MotionEvent.FLAG_CANCELED) == 0 else MotionEvent.ACTION_CANCEL
            else:
                new_action = old_masked | (new_index << MotionEvent.ACTION_POINTER_INDEX_SHIFT)
        else:
            new_action = old_action
        for sample in range(len(self.mSamplePointerCoords)):
            coords = []
            for index in mapping:
                coordinate = PointerCoords()
                self._fill_coords(index, sample, coordinate)
                coords.append(coordinate)
            if sample == 0:
                event._initialize(self.mDeviceId, self.mSource, self.mDisplayId, new_action, self.mFlags, self.mEdgeFlags,
                                  self.mMetaState, self.mButtonState, self.mClassification, self.getXOffset(), self.getYOffset(),
                                  self.mXPrecision, self.mYPrecision, self.mDownTime, self.mSampleEventTimes[sample], len(mapping),
                                  properties, coords)
            else:
                event._add_sample(self.mSampleEventTimes[sample], coords, 0)
        return event

    def isButtonPressed(self, button):
        button = int(button)
        if button == 0:
            return False
        return (self.getButtonState() & button) == button

    def getSurfaceRotation(self):
        return 0

    def cancel(self):
        self.setAction(MotionEvent.ACTION_CANCEL)

    def getXDispatchLocation(self, index):
        if self.isFromSource(InputDevice.SOURCE_MOUSE):
            position = self.getXCursorPosition()
            if position == position:
                return position
        return self.getX(index)

    def getYDispatchLocation(self, index):
        if self.isFromSource(InputDevice.SOURCE_MOUSE):
            position = self.getYCursorPosition()
            if position == position:
                return position
        return self.getY(index)

    @staticmethod
    def _append_unless(default, builder, key, value):
        if str(default) != str(value):
            builder.append(key)
            builder.append(str(value))

    def toString(self):
        builder = ['MotionEvent { action=', MotionEvent.actionToString(self.getAction())]
        MotionEvent._append_unless('0', builder, ', actionButton=', MotionEvent.buttonStateToString(self.getActionButton()))
        count = self.getPointerCount()
        for index in range(count):
            MotionEvent._append_unless(index, builder, ', id[%d]=' % index, self.getPointerId(index))
            builder.append(', x[%d]=%s' % (index, float_string(self.getX(index))))
            builder.append(', y[%d]=%s' % (index, float_string(self.getY(index))))
            MotionEvent._append_unless('TOOL_TYPE_FINGER', builder, ', toolType[%d]=' % index,
                                       MotionEvent.toolTypeToString(self.getToolType(index)))
        MotionEvent._append_unless('0', builder, ', buttonState=', MotionEvent.buttonStateToString(self.getButtonState()))
        MotionEvent._append_unless('NONE', builder, ', classification=', MotionEvent.classificationToString(self.getClassification()))
        MotionEvent._append_unless('0', builder, ', metaState=', KeyEvent.metaStateToString(self.getMetaState()))
        MotionEvent._append_unless('0', builder, ', flags=0x', _hex(self.getFlags()))
        MotionEvent._append_unless('0', builder, ', edgeFlags=0x', _hex(self.getEdgeFlags()))
        MotionEvent._append_unless(1, builder, ', pointerCount=', count)
        MotionEvent._append_unless(0, builder, ', historySize=', self.getHistorySize())
        builder.append(', eventTime=%d' % self.getEventTime())
        builder.append(', downTime=%d' % self.getDownTime())
        builder.append(', deviceId=%d' % self.getDeviceId())
        builder.append(', source=0x%s' % _hex(self.getSource()))
        builder.append(', displayId=%d' % self.getDisplayId())
        builder.append(', eventId=%d' % self.getId())
        builder.append(' }')
        return ''.join(builder)

    @staticmethod
    def actionToString(action):
        action = int(action)
        names = {0: 'ACTION_DOWN', 1: 'ACTION_UP', 3: 'ACTION_CANCEL', 4: 'ACTION_OUTSIDE', 2: 'ACTION_MOVE', 7: 'ACTION_HOVER_MOVE',
                 8: 'ACTION_SCROLL', 9: 'ACTION_HOVER_ENTER', 10: 'ACTION_HOVER_EXIT', 11: 'ACTION_BUTTON_PRESS',
                 12: 'ACTION_BUTTON_RELEASE'}
        if action in names:
            return names[action]
        index = (action & MotionEvent.ACTION_POINTER_INDEX_MASK) >> MotionEvent.ACTION_POINTER_INDEX_SHIFT
        masked = action & MotionEvent.ACTION_MASK
        if masked == MotionEvent.ACTION_POINTER_DOWN:
            return 'ACTION_POINTER_DOWN(%d)' % index
        if masked == MotionEvent.ACTION_POINTER_UP:
            return 'ACTION_POINTER_UP(%d)' % index
        return str(action)

    @staticmethod
    def axisToString(axis):
        label = _AXIS_LABELS.get(int(axis))
        return 'AXIS_' + label if label is not None else str(int(axis))

    @staticmethod
    def axisFromString(name):
        if name.startswith('AXIS_'):
            name = name[5:]
            axis = _AXIS_BY_LABEL.get(name)
            if axis is not None:
                return axis
        try:
            return int(name)
        except ValueError:
            return -1

    @staticmethod
    def buttonStateToString(state):
        state = int(state) & 0xffffffff
        if state == 0:
            return '0'
        names = []
        index = 0
        while state:
            if state & 1:
                names.append(MotionEvent._BUTTON_SYMBOLIC_NAMES[index])
            state >>= 1
            index += 1
        return '|'.join(names)

    @staticmethod
    def classificationToString(classification):
        return {0: 'NONE', 1: 'AMBIGUOUS_GESTURE', 2: 'DEEP_PRESS', 3: 'TWO_FINGER_SWIPE', 4: 'MULTI_FINGER_SWIPE'}.get(int(classification),
                                                                                                                  'UNKNOWN')

    @staticmethod
    def toolTypeToString(tool_type):
        name = MotionEvent._TOOL_TYPE_SYMBOLIC_NAMES.get(int(tool_type))
        return name if name is not None else str(int(tool_type))

    @staticmethod
    def createRotateMatrix(rotation, display_width, display_height):
        from onegram.emulation.android_graphics_geometry import Matrix
        rotation = int(rotation)
        if rotation == 0:
            return Matrix()
        values = {1: (0.0, 1.0, 0.0, -1.0, 0.0, float(display_height), 0.0, 0.0, 1.0),
                  2: (-1.0, 0.0, float(display_width), 0.0, -1.0, float(display_height), 0.0, 0.0, 1.0),
                  3: (0.0, -1.0, float(display_width), 1.0, 0.0, 0.0, 0.0, 0.0, 1.0)}[rotation]
        matrix = Matrix()
        matrix.setValues(jvm.array_type('float')(list(values)))
        return matrix


MotionEvent = _MotionEventFeatures


def _store(coords, axis, value):
    value = float32(value)
    if value == 0.0:
        coords.pop(axis, None)
    else:
        coords[axis] = value


_KEYCODE_NAMES = ('UNKNOWN SOFT_LEFT SOFT_RIGHT HOME BACK CALL ENDCALL 0 1 2 3 4 5 6 7 8 9 STAR POUND DPAD_UP DPAD_DOWN DPAD_LEFT '
                  'DPAD_RIGHT DPAD_CENTER VOLUME_UP VOLUME_DOWN POWER CAMERA CLEAR A B C D E F G H I J K L M N O P Q R S T U V W X Y Z '
                  'COMMA PERIOD ALT_LEFT ALT_RIGHT SHIFT_LEFT SHIFT_RIGHT TAB SPACE SYM EXPLORER ENVELOPE ENTER DEL GRAVE MINUS EQUALS '
                  'LEFT_BRACKET RIGHT_BRACKET BACKSLASH SEMICOLON APOSTROPHE SLASH AT NUM HEADSETHOOK FOCUS PLUS MENU NOTIFICATION '
                  'SEARCH MEDIA_PLAY_PAUSE MEDIA_STOP MEDIA_NEXT MEDIA_PREVIOUS MEDIA_REWIND MEDIA_FAST_FORWARD MUTE PAGE_UP PAGE_DOWN '
                  'PICTSYMBOLS SWITCH_CHARSET BUTTON_A BUTTON_B BUTTON_C BUTTON_X BUTTON_Y BUTTON_Z BUTTON_L1 BUTTON_R1 BUTTON_L2 '
                  'BUTTON_R2 BUTTON_THUMBL BUTTON_THUMBR BUTTON_START BUTTON_SELECT BUTTON_MODE ESCAPE FORWARD_DEL CTRL_LEFT CTRL_RIGHT '
                  'CAPS_LOCK SCROLL_LOCK META_LEFT META_RIGHT FUNCTION SYSRQ BREAK MOVE_HOME MOVE_END INSERT FORWARD MEDIA_PLAY '
                  'MEDIA_PAUSE MEDIA_CLOSE MEDIA_EJECT MEDIA_RECORD F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12 NUM_LOCK NUMPAD_0 NUMPAD_1 '
                  'NUMPAD_2 NUMPAD_3 NUMPAD_4 NUMPAD_5 NUMPAD_6 NUMPAD_7 NUMPAD_8 NUMPAD_9 NUMPAD_DIVIDE NUMPAD_MULTIPLY NUMPAD_SUBTRACT '
                  'NUMPAD_ADD NUMPAD_DOT NUMPAD_COMMA NUMPAD_ENTER NUMPAD_EQUALS NUMPAD_LEFT_PAREN NUMPAD_RIGHT_PAREN VOLUME_MUTE INFO '
                  'CHANNEL_UP CHANNEL_DOWN ZOOM_IN ZOOM_OUT TV WINDOW GUIDE DVR BOOKMARK CAPTIONS SETTINGS TV_POWER TV_INPUT STB_POWER '
                  'STB_INPUT AVR_POWER AVR_INPUT PROG_RED PROG_GREEN PROG_YELLOW PROG_BLUE APP_SWITCH BUTTON_1 BUTTON_2 BUTTON_3 BUTTON_4 '
                  'BUTTON_5 BUTTON_6 BUTTON_7 BUTTON_8 BUTTON_9 BUTTON_10 BUTTON_11 BUTTON_12 BUTTON_13 BUTTON_14 BUTTON_15 BUTTON_16 '
                  'LANGUAGE_SWITCH MANNER_MODE 3D_MODE CONTACTS CALENDAR MUSIC CALCULATOR ZENKAKU_HANKAKU EISU MUHENKAN HENKAN '
                  'KATAKANA_HIRAGANA YEN RO KANA ASSIST BRIGHTNESS_DOWN BRIGHTNESS_UP MEDIA_AUDIO_TRACK SLEEP WAKEUP PAIRING '
                  'MEDIA_TOP_MENU 11 12 LAST_CHANNEL TV_DATA_SERVICE VOICE_ASSIST TV_RADIO_SERVICE TV_TELETEXT TV_NUMBER_ENTRY '
                  'TV_TERRESTRIAL_ANALOG TV_TERRESTRIAL_DIGITAL TV_SATELLITE TV_SATELLITE_BS TV_SATELLITE_CS TV_SATELLITE_SERVICE '
                  'TV_NETWORK TV_ANTENNA_CABLE TV_INPUT_HDMI_1 TV_INPUT_HDMI_2 TV_INPUT_HDMI_3 TV_INPUT_HDMI_4 TV_INPUT_COMPOSITE_1 '
                  'TV_INPUT_COMPOSITE_2 TV_INPUT_COMPONENT_1 TV_INPUT_COMPONENT_2 TV_INPUT_VGA_1 TV_AUDIO_DESCRIPTION '
                  'TV_AUDIO_DESCRIPTION_MIX_UP TV_AUDIO_DESCRIPTION_MIX_DOWN TV_ZOOM_MODE TV_CONTENTS_MENU TV_MEDIA_CONTEXT_MENU '
                  'TV_TIMER_PROGRAMMING HELP NAVIGATE_PREVIOUS NAVIGATE_NEXT NAVIGATE_IN NAVIGATE_OUT STEM_PRIMARY STEM_1 STEM_2 STEM_3 '
                  'DPAD_UP_LEFT DPAD_DOWN_LEFT DPAD_UP_RIGHT DPAD_DOWN_RIGHT MEDIA_SKIP_FORWARD MEDIA_SKIP_BACKWARD MEDIA_STEP_FORWARD '
                  'MEDIA_STEP_BACKWARD SOFT_SLEEP CUT COPY PASTE SYSTEM_NAVIGATION_UP SYSTEM_NAVIGATION_DOWN SYSTEM_NAVIGATION_LEFT '
                  'SYSTEM_NAVIGATION_RIGHT ALL_APPS REFRESH THUMBS_UP THUMBS_DOWN PROFILE_SWITCH VIDEO_APP_1 VIDEO_APP_2 VIDEO_APP_3 '
                  'VIDEO_APP_4 VIDEO_APP_5 VIDEO_APP_6 VIDEO_APP_7 VIDEO_APP_8 FEATURED_APP_1 FEATURED_APP_2 FEATURED_APP_3 '
                  'FEATURED_APP_4 DEMO_APP_1 DEMO_APP_2 DEMO_APP_3 DEMO_APP_4 KEYBOARD_BACKLIGHT_DOWN KEYBOARD_BACKLIGHT_UP '
                  'KEYBOARD_BACKLIGHT_TOGGLE STYLUS_BUTTON_PRIMARY STYLUS_BUTTON_SECONDARY STYLUS_BUTTON_TERTIARY STYLUS_BUTTON_TAIL '
                  'RECENT_APPS MACRO_1 MACRO_2 MACRO_3 MACRO_4').split()
_KEYCODE_BY_NAME = {name: code for code, name in enumerate(_KEYCODE_NAMES)}
_META_SYMBOLIC_NAMES = ('META_SHIFT_ON', 'META_ALT_ON', 'META_SYM_ON', 'META_FUNCTION_ON', 'META_ALT_LEFT_ON', 'META_ALT_RIGHT_ON',
                        'META_SHIFT_LEFT_ON', 'META_SHIFT_RIGHT_ON', 'META_CAP_LOCKED', 'META_ALT_LOCKED', 'META_SYM_LOCKED', '0x00000800',
                        'META_CTRL_ON', 'META_CTRL_LEFT_ON', 'META_CTRL_RIGHT_ON', '0x00008000', 'META_META_ON', 'META_META_LEFT_ON',
                        'META_META_RIGHT_ON', '0x00080000', 'META_CAPS_LOCK_ON', 'META_NUM_LOCK_ON', 'META_SCROLL_LOCK_ON', '0x00800000',
                        '0x01000000', '0x02000000', '0x04000000', '0x08000000', '0x10000000', '0x20000000', '0x40000000', '0x80000000')


@java_interface('android.view.KeyEvent$Callback')
class KeyEventCallback(JavaObject):
    def onKeyDown(self, key_code, event):
        raise abstract('boolean android.view.KeyEvent$Callback.onKeyDown(int, android.view.KeyEvent)')

    def onKeyLongPress(self, key_code, event):
        raise abstract('boolean android.view.KeyEvent$Callback.onKeyLongPress(int, android.view.KeyEvent)')

    def onKeyUp(self, key_code, event):
        raise abstract('boolean android.view.KeyEvent$Callback.onKeyUp(int, android.view.KeyEvent)')

    def onKeyMultiple(self, key_code, count, event):
        raise abstract('boolean android.view.KeyEvent$Callback.onKeyMultiple(int, int, android.view.KeyEvent)')


@java_class('android.view.KeyEvent$DispatcherState')
class DispatcherState(JavaObject):
    def __init__(self):
        self.mDownKeyCode = 0
        self.mDownTarget = None
        self.mActiveLongPresses = {}

    def reset(self, *target):
        if not target:
            self.mDownKeyCode = 0
            self.mDownTarget = None
            self.mActiveLongPresses.clear()
        elif self.mDownTarget is target[0]:
            self.mDownKeyCode = 0
            self.mDownTarget = None

    def startTracking(self, event, target):
        if event.getAction() != KeyEvent.ACTION_DOWN:
            raise _exc('java.lang.IllegalArgumentException', 'Can only start tracking on a down event')
        self.mDownKeyCode = event.getKeyCode()
        self.mDownTarget = target

    def isTracking(self, event):
        return self.mDownKeyCode == event.getKeyCode()

    def performedLongPress(self, event):
        self.mActiveLongPresses[event.getKeyCode()] = 1

    def handleUpEvent(self, event):
        key_code = event.getKeyCode()
        if key_code in self.mActiveLongPresses:
            event.mFlags |= KeyEvent.FLAG_CANCELED | KeyEvent.FLAG_CANCELED_LONG_PRESS
            del self.mActiveLongPresses[key_code]
        if self.mDownKeyCode == key_code:
            event.mFlags |= KeyEvent.FLAG_TRACKING
            self.mDownKeyCode = 0
            self.mDownTarget = None


class _KeyEventFeatures(InputEvent):
    ACTION_DOWN = 0
    ACTION_UP = 1
    ACTION_MULTIPLE = 2
    META_CAP_LOCKED = 0x100
    META_ALT_LOCKED = 0x200
    META_SYM_LOCKED = 0x400
    META_SELECTING = 0x800
    META_ALT_ON = 0x02
    META_ALT_LEFT_ON = 0x10
    META_ALT_RIGHT_ON = 0x20
    META_SHIFT_ON = 0x1
    META_SHIFT_LEFT_ON = 0x40
    META_SHIFT_RIGHT_ON = 0x80
    META_SYM_ON = 0x4
    META_FUNCTION_ON = 0x8
    META_CTRL_ON = 0x1000
    META_CTRL_LEFT_ON = 0x2000
    META_CTRL_RIGHT_ON = 0x4000
    META_META_ON = 0x10000
    META_META_LEFT_ON = 0x20000
    META_META_RIGHT_ON = 0x40000
    META_CAPS_LOCK_ON = 0x100000
    META_NUM_LOCK_ON = 0x200000
    META_SCROLL_LOCK_ON = 0x400000
    META_SHIFT_MASK = META_SHIFT_ON | META_SHIFT_LEFT_ON | META_SHIFT_RIGHT_ON
    META_ALT_MASK = META_ALT_ON | META_ALT_LEFT_ON | META_ALT_RIGHT_ON
    META_CTRL_MASK = META_CTRL_ON | META_CTRL_LEFT_ON | META_CTRL_RIGHT_ON
    META_META_MASK = META_META_ON | META_META_LEFT_ON | META_META_RIGHT_ON
    META_MODIFIER_MASK = (META_SHIFT_ON | META_SHIFT_LEFT_ON | META_SHIFT_RIGHT_ON | META_ALT_ON | META_ALT_LEFT_ON | META_ALT_RIGHT_ON
                          | META_CTRL_ON | META_CTRL_LEFT_ON | META_CTRL_RIGHT_ON | META_META_ON | META_META_LEFT_ON
                          | META_META_RIGHT_ON | META_SYM_ON | META_FUNCTION_ON)
    META_LOCK_MASK = META_CAPS_LOCK_ON | META_NUM_LOCK_ON | META_SCROLL_LOCK_ON
    META_ALL_MASK = META_MODIFIER_MASK | META_LOCK_MASK
    META_SYNTHETIC_MASK = META_CAP_LOCKED | META_ALT_LOCKED | META_SYM_LOCKED | META_SELECTING
    META_INVALID_MODIFIER_MASK = META_LOCK_MASK | META_SYNTHETIC_MASK
    FLAG_WOKE_HERE = 0x1
    FLAG_SOFT_KEYBOARD = 0x2
    FLAG_KEEP_TOUCH_MODE = 0x4
    FLAG_FROM_SYSTEM = 0x8
    FLAG_EDITOR_ACTION = 0x10
    FLAG_CANCELED = 0x20
    FLAG_VIRTUAL_HARD_KEY = 0x40
    FLAG_LONG_PRESS = 0x80
    FLAG_CANCELED_LONG_PRESS = 0x100
    FLAG_TRACKING = 0x200
    FLAG_FALLBACK = 0x400
    FLAG_IS_ACCESSIBILITY_EVENT = 0x800
    FLAG_PREDISPATCH = 0x20000000
    FLAG_START_TRACKING = 0x40000000
    FLAG_TAINTED = -2147483648
    MAX_RECYCLED = 10
    MAX_KEYCODE = 84
    LAST_KEYCODE = len(_KEYCODE_NAMES) - 1
    Callback = KeyEventCallback
    DispatcherState = DispatcherState

    _recycler_lock = threading.Lock()
    _recycler = []

    def __init__(self, *arguments):
        InputEvent.__init__(self)
        self.mNext = None
        count = len(arguments)
        self.mDisplayId = 0
        if count == 0:
            self._assign(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, None)
        elif count == 1:
            other = arguments[0]
            self._copy(other, other.mId, other.mEventTime, other.mAction, other.mRepeatCount, other.mCharacters)
        elif count == 2 and isinstance(arguments[0], KeyEvent):
            other, action = arguments
            self._copy(other, next_event_id(), other.mEventTime, int(action), other.mRepeatCount, None)
        elif count == 2:
            action, code = arguments
            self._assign(0, 0, action, code, 0, 0, KeyCharacterMap.VIRTUAL_KEYBOARD, 0, 0, 0, None)
        elif count == 3:
            other, event_time, repeat = arguments
            self._copy(other, next_event_id(), int(event_time) * 1000000, other.mAction, int(repeat), other.mCharacters)
        elif count == 4 and isinstance(arguments[1], str):
            when, characters, device, flags = arguments
            self._assign(when, when, KeyEvent.ACTION_MULTIPLE, 0, 0, 0, device, 0, flags, InputDevice.SOURCE_KEYBOARD, characters)
        elif count in (5, 6, 7, 8, 9, 10):
            values = list(arguments) + [0] * (10 - count)
            down, when, action, code, repeat, meta, device, scan, flags, source = values
            if count < 7:
                device = KeyCharacterMap.VIRTUAL_KEYBOARD
            self._assign(down, when, action, code, repeat, meta, device, scan, flags, source, None)
        else:
            raise _exc('java.lang.IllegalArgumentException', 'No KeyEvent constructor takes %d arguments' % count)

    def _assign(self, down, when, action, code, repeat, meta, device, scan, flags, source, characters):
        self.mId = next_event_id()
        self.mDownTime = int(down) * 1000000
        self.mEventTime = int(when) * 1000000
        self.mAction = int(action)
        self.mKeyCode = int(code)
        self.mRepeatCount = int(repeat)
        self.mMetaState = int(meta)
        self.mDeviceId = int(device)
        self.mScanCode = int(scan)
        self.mFlags = int(flags)
        self.mSource = int(source)
        self.mCharacters = characters

    def _copy(self, other, identifier, event_time, action, repeat, characters):
        self.mId = identifier
        self.mDownTime = other.mDownTime
        self.mEventTime = int(event_time)
        self.mAction = action
        self.mKeyCode = other.mKeyCode
        self.mRepeatCount = repeat
        self.mMetaState = other.mMetaState
        self.mDeviceId = other.mDeviceId
        self.mSource = other.mSource
        self.mDisplayId = other.mDisplayId
        self.mScanCode = other.mScanCode
        self.mFlags = other.mFlags
        self.mCharacters = characters

    @staticmethod
    def getMaxKeyCode():
        return KeyEvent.LAST_KEYCODE

    @staticmethod
    def getDeadChar(accent, character):
        return KeyCharacterMap.getDeadChar(accent, character)

    @staticmethod
    def _obtain():
        with KeyEvent._recycler_lock:
            if KeyEvent._recycler:
                event = KeyEvent._recycler.pop()
                event.prepareForReuse()
                return event
        return KeyEvent()

    @staticmethod
    def obtain(*arguments):
        if len(arguments) == 1:
            other = arguments[0]
            event = KeyEvent._obtain()
            event.mId = other.mId
            event.mDownTime = other.mDownTime
            event.mEventTime = other.mEventTime
            event.mAction = other.mAction
            event.mKeyCode = other.mKeyCode
            event.mRepeatCount = other.mRepeatCount
            event.mMetaState = other.mMetaState
            event.mDeviceId = other.mDeviceId
            event.mScanCode = other.mScanCode
            event.mFlags = other.mFlags
            event.mSource = other.mSource
            event.mDisplayId = other.mDisplayId
            event.mCharacters = other.mCharacters
            return event
        if len(arguments) == 11:
            arguments = arguments[:10] + (-1, arguments[10])
        down, when, action, code, repeat, meta, device, scan, flags, source, display, characters = arguments
        event = KeyEvent._obtain()
        event._assign(down, when, action, code, repeat, meta, device, scan, flags, source, characters)
        event.mDisplayId = int(display)
        return event

    def copy(self):
        return KeyEvent.obtain(self)

    def recycle(self):
        InputEvent.recycle(self)
        self.mCharacters = None
        with KeyEvent._recycler_lock:
            if len(KeyEvent._recycler) < KeyEvent.MAX_RECYCLED:
                KeyEvent._recycler.append(self)

    def recycleIfNeededAfterDispatch(self):
        pass

    def getId(self):
        return self.mId

    @staticmethod
    def changeTimeRepeat(event, event_time, repeat, *flags):
        if not flags:
            return KeyEvent(event, event_time, repeat)
        result = KeyEvent(event)
        result.mId = next_event_id()
        result.mEventTime = int(event_time) * 1000000
        result.mRepeatCount = int(repeat)
        result.mFlags = int(flags[0])
        return result

    @staticmethod
    def changeAction(event, action):
        return KeyEvent(event, action)

    @staticmethod
    def changeFlags(event, flags):
        result = KeyEvent(event)
        result.mId = next_event_id()
        result.mFlags = int(flags)
        return result

    def isTainted(self):
        return (self.mFlags & KeyEvent.FLAG_TAINTED) != 0

    def setTainted(self, tainted):
        self.mFlags = _i32(self.mFlags | KeyEvent.FLAG_TAINTED) if tainted else self.mFlags & ~KeyEvent.FLAG_TAINTED

    def isSystem(self):
        return KeyEvent.isSystemKey(self.mKeyCode)

    def _is_wake_key_instance(self):
        return KeyEvent._is_wake_key_code(self.mKeyCode)

    @staticmethod
    def _is_wake_key_code(key_code):
        return int(key_code) in (27, 82, 225, 266, 267, 268, 224)

    isWakeKey = static_or_instance(_is_wake_key_code.__func__, _is_wake_key_instance)

    @staticmethod
    def isGamepadButton(key_code):
        return int(key_code) in set(range(96, 111)) | set(range(188, 204))

    @staticmethod
    def isConfirmKey(key_code):
        return int(key_code) in (23, 66, 62, 160)

    @staticmethod
    def isMediaSessionKey(key_code):
        return int(key_code) in (126, 127, 85, 79, 86, 87, 88, 89, 130, 90)

    @staticmethod
    def isSystemKey(key_code):
        return int(key_code) in (82, 2, 3, 312, 4, 5, 6, 24, 25, 164, 91, 26, 79, 126, 127, 85, 86, 87, 88, 89, 130, 90, 27, 80, 84, 220,
                                 221, 305, 306, 307, 222, 280, 281, 282, 283)

    @staticmethod
    def isMetaKey(key_code):
        return int(key_code) in (117, 118)

    @staticmethod
    def isAltKey(key_code):
        return int(key_code) in (57, 58)

    def getDeviceId(self):
        return self.mDeviceId

    def getSource(self):
        return self.mSource

    def setSource(self, source):
        self.mSource = int(source)

    def getDisplayId(self):
        return self.mDisplayId

    def setDisplayId(self, display_id):
        self.mDisplayId = int(display_id)

    def getMetaState(self):
        return self.mMetaState

    def getModifiers(self):
        return KeyEvent.normalizeMetaState(self.mMetaState) & KeyEvent.META_MODIFIER_MASK

    def setFlags(self, flags):
        self.mFlags = int(flags)

    def getFlags(self):
        return self.mFlags

    @staticmethod
    def getModifierMetaStateMask():
        return KeyEvent.META_MODIFIER_MASK

    @staticmethod
    def isModifierKey(key_code):
        return int(key_code) in (59, 60, 57, 58, 113, 114, 117, 118, 63, 78, 119)

    @staticmethod
    def normalizeMetaState(meta_state):
        meta_state = int(meta_state)
        if meta_state & (KeyEvent.META_SHIFT_LEFT_ON | KeyEvent.META_SHIFT_RIGHT_ON):
            meta_state |= KeyEvent.META_SHIFT_ON
        if meta_state & (KeyEvent.META_ALT_LEFT_ON | KeyEvent.META_ALT_RIGHT_ON):
            meta_state |= KeyEvent.META_ALT_ON
        if meta_state & (KeyEvent.META_CTRL_LEFT_ON | KeyEvent.META_CTRL_RIGHT_ON):
            meta_state |= KeyEvent.META_CTRL_ON
        if meta_state & (KeyEvent.META_META_LEFT_ON | KeyEvent.META_META_RIGHT_ON):
            meta_state |= KeyEvent.META_META_ON
        if meta_state & KeyEvent.META_CAP_LOCKED:
            meta_state |= KeyEvent.META_CAPS_LOCK_ON
        if meta_state & KeyEvent.META_ALT_LOCKED:
            meta_state |= KeyEvent.META_ALT_ON
        if meta_state & KeyEvent.META_SYM_LOCKED:
            meta_state |= KeyEvent.META_SYM_ON
        return meta_state & KeyEvent.META_ALL_MASK

    @staticmethod
    def metaStateHasNoModifiers(meta_state):
        return (KeyEvent.normalizeMetaState(meta_state) & KeyEvent.META_MODIFIER_MASK) == 0

    @staticmethod
    def metaStateHasModifiers(meta_state, modifiers):
        modifiers = int(modifiers)
        if modifiers & KeyEvent.META_INVALID_MODIFIER_MASK:
            raise _exc('java.lang.IllegalArgumentException', 'modifiers must not contain META_CAPS_LOCK_ON, META_NUM_LOCK_ON, '
                       'META_SCROLL_LOCK_ON, META_CAP_LOCKED, META_ALT_LOCKED, META_SYM_LOCKED, or META_SELECTING')
        meta_state = KeyEvent.normalizeMetaState(meta_state) & KeyEvent.META_MODIFIER_MASK
        for basic, left, right in ((KeyEvent.META_SHIFT_ON, KeyEvent.META_SHIFT_LEFT_ON, KeyEvent.META_SHIFT_RIGHT_ON),
                                   (KeyEvent.META_ALT_ON, KeyEvent.META_ALT_LEFT_ON, KeyEvent.META_ALT_RIGHT_ON),
                                   (KeyEvent.META_CTRL_ON, KeyEvent.META_CTRL_LEFT_ON, KeyEvent.META_CTRL_RIGHT_ON),
                                   (KeyEvent.META_META_ON, KeyEvent.META_META_LEFT_ON, KeyEvent.META_META_RIGHT_ON)):
            meta_state = KeyEvent._filter_directional(meta_state, modifiers, basic, left, right)
        return meta_state == modifiers

    @staticmethod
    def _filter_directional(meta_state, modifiers, basic, left, right):
        want_basic = (modifiers & basic) != 0
        directional = left | right
        want_left_or_right = (modifiers & directional) != 0
        if want_basic:
            if want_left_or_right:
                raise _exc('java.lang.IllegalArgumentException', 'modifiers must not contain %s combined with %s or %s'
                           % (KeyEvent.metaStateToString(basic), KeyEvent.metaStateToString(left), KeyEvent.metaStateToString(right)))
            return meta_state & ~directional
        if want_left_or_right:
            return meta_state & ~basic
        return meta_state

    def hasNoModifiers(self):
        return KeyEvent.metaStateHasNoModifiers(self.mMetaState)

    def hasModifiers(self, modifiers):
        return KeyEvent.metaStateHasModifiers(self.mMetaState, modifiers)

    def isAltPressed(self):
        return (self.mMetaState & KeyEvent.META_ALT_ON) != 0

    def isShiftPressed(self):
        return (self.mMetaState & KeyEvent.META_SHIFT_ON) != 0

    def isSymPressed(self):
        return (self.mMetaState & KeyEvent.META_SYM_ON) != 0

    def isCtrlPressed(self):
        return (self.mMetaState & KeyEvent.META_CTRL_ON) != 0

    def isMetaPressed(self):
        return (self.mMetaState & KeyEvent.META_META_ON) != 0

    def isFunctionPressed(self):
        return (self.mMetaState & KeyEvent.META_FUNCTION_ON) != 0

    def isCapsLockOn(self):
        return (self.mMetaState & KeyEvent.META_CAPS_LOCK_ON) != 0

    def isNumLockOn(self):
        return (self.mMetaState & KeyEvent.META_NUM_LOCK_ON) != 0

    def isScrollLockOn(self):
        return (self.mMetaState & KeyEvent.META_SCROLL_LOCK_ON) != 0

    def getAction(self):
        return self.mAction

    def isCanceled(self):
        return (self.mFlags & KeyEvent.FLAG_CANCELED) != 0

    def cancel(self):
        self.mFlags |= KeyEvent.FLAG_CANCELED

    def startTracking(self):
        self.mFlags |= KeyEvent.FLAG_START_TRACKING

    def isTracking(self):
        return (self.mFlags & KeyEvent.FLAG_TRACKING) != 0

    def isLongPress(self):
        return (self.mFlags & KeyEvent.FLAG_LONG_PRESS) != 0

    def getKeyCode(self):
        return self.mKeyCode

    def getCharacters(self):
        return self.mCharacters

    def getScanCode(self):
        return self.mScanCode

    def getRepeatCount(self):
        return self.mRepeatCount

    def setTime(self, down_time, event_time):
        self.mDownTime = int(down_time) * 1000000
        self.mEventTime = int(event_time) * 1000000

    def getDownTime(self):
        return self.mDownTime // 1000000

    def getEventTime(self):
        return self.mEventTime // 1000000

    def getEventTimeNanos(self):
        return self.mEventTime

    def getKeyboardDevice(self):
        return self.mDeviceId

    def getKeyCharacterMap(self):
        return KeyCharacterMap.load(self.mDeviceId)

    def getDisplayLabel(self):
        return self.getKeyCharacterMap().getDisplayLabel(self.mKeyCode)

    def getUnicodeChar(self, *meta_state):
        return self.getKeyCharacterMap().get(self.mKeyCode, meta_state[0] if meta_state else self.mMetaState)

    def getMatch(self, chars, meta_state=0):
        return self.getKeyCharacterMap().getMatch(self.mKeyCode, chars, meta_state)

    def getNumber(self):
        return self.getKeyCharacterMap().getNumber(self.mKeyCode)

    def isPrintingKey(self):
        return self.getKeyCharacterMap().isPrintingKey(self.mKeyCode)

    def dispatch(self, receiver, state=None, target=None):
        action = self.mAction
        if action == KeyEvent.ACTION_DOWN:
            self.mFlags &= ~KeyEvent.FLAG_START_TRACKING
            result = bool(receiver.onKeyDown(self.mKeyCode, self))
            if state is not None:
                if result and self.mRepeatCount == 0 and (self.mFlags & KeyEvent.FLAG_START_TRACKING) != 0:
                    state.startTracking(self, target)
                elif self.isLongPress() and state.isTracking(self):
                    if receiver.onKeyLongPress(self.mKeyCode, self):
                        state.performedLongPress(self)
                        result = True
            return result
        if action == KeyEvent.ACTION_UP:
            if state is not None:
                state.handleUpEvent(self)
            return bool(receiver.onKeyUp(self.mKeyCode, self))
        if action == KeyEvent.ACTION_MULTIPLE:
            count = self.mRepeatCount
            code = self.mKeyCode
            if receiver.onKeyMultiple(code, count, self):
                return True
            if code != 0:
                self.mAction = KeyEvent.ACTION_DOWN
                self.mRepeatCount = 0
                handled = bool(receiver.onKeyDown(code, self))
                if handled:
                    self.mAction = KeyEvent.ACTION_UP
                    receiver.onKeyUp(code, self)
                self.mAction = KeyEvent.ACTION_MULTIPLE
                self.mRepeatCount = count
                return handled
            return False
        return False

    def toString(self):
        parts = ['KeyEvent { action=', KeyEvent.actionToString(self.mAction), ', keyCode=', KeyEvent.keyCodeToString(self.mKeyCode),
                 ', scanCode=%d' % self.mScanCode]
        if self.mCharacters is not None:
            parts.append(', characters="%s"' % self.mCharacters)
        parts.append(', metaState=' + KeyEvent.metaStateToString(self.mMetaState))
        parts.append(', flags=0x' + _hex(self.mFlags))
        parts.append(', repeatCount=%d' % self.mRepeatCount)
        parts.append(', eventTime=%d' % self.mEventTime)
        parts.append(', downTime=%d' % self.mDownTime)
        parts.append(', deviceId=%d' % self.mDeviceId)
        parts.append(', source=0x' + _hex(self.mSource))
        parts.append(', displayId=%d' % self.mDisplayId)
        parts.append(' }')
        return ''.join(parts)

    @staticmethod
    def actionToString(action):
        return {0: 'ACTION_DOWN', 1: 'ACTION_UP', 2: 'ACTION_MULTIPLE'}.get(int(action), str(int(action)))

    @staticmethod
    def keyCodeToString(key_code):
        key_code = int(key_code)
        if 0 <= key_code <= KeyEvent.LAST_KEYCODE:
            return 'KEYCODE_' + _KEYCODE_NAMES[key_code]
        return str(key_code)

    @staticmethod
    def keyCodeFromString(name):
        if name is None:
            raise _exc('java.lang.NullPointerException')
        try:
            code = int(name)
            if 0 <= code <= KeyEvent.LAST_KEYCODE:
                return code
        except ValueError:
            pass
        if name.startswith('KEYCODE_'):
            name = name[8:]
        return _KEYCODE_BY_NAME.get(name, 0)

    @staticmethod
    def metaStateToString(meta_state):
        meta_state = int(meta_state) & 0xffffffff
        if meta_state == 0:
            return '0'
        names = []
        index = 0
        while meta_state:
            if meta_state & 1:
                names.append(_META_SYMBOLIC_NAMES[index])
            meta_state >>= 1
            index += 1
        return '|'.join(names)


KeyEvent = _KeyEventFeatures


for _code, _name in enumerate(_KEYCODE_NAMES):
    setattr(KeyEvent, 'KEYCODE_' + _name, _code)


def _kcm_keys():
    keys = {}
    for letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ':
        keys[_KEYCODE_BY_NAME[letter]] = (letter, ((0, letter.lower()), (KeyEvent.META_SHIFT_ON, letter),
                                                   (KeyEvent.META_CAPS_LOCK_ON, letter),
                                                   (KeyEvent.META_SHIFT_ON | KeyEvent.META_CAPS_LOCK_ON, letter.lower())))
    for digit, shifted in zip('1234567890', '!@#$%^&*()'):
        keys[_KEYCODE_BY_NAME[digit]] = (digit, ((0, digit), (KeyEvent.META_SHIFT_ON, shifted)))
    for name, base, shifted in (('SPACE', ' ', None), ('ENTER', '\n', None), ('TAB', '\t', None), ('COMMA', ',', '<'), ('PERIOD', '.', '>'),
                                ('SLASH', '/', '?'), ('GRAVE', '`', '~'), ('MINUS', '-', '_'), ('EQUALS', '=', '+'),
                                ('LEFT_BRACKET', '[', '{'), ('RIGHT_BRACKET', ']', '}'), ('BACKSLASH', '\\', '|'),
                                ('SEMICOLON', ';', ':'), ('APOSTROPHE', "'", '"'), ('STAR', '*', None), ('POUND', '#', None),
                                ('AT', '@', None), ('PLUS', '+', None), ('NUMPAD_DIVIDE', '/', None), ('NUMPAD_MULTIPLY', '*', None),
                                ('NUMPAD_SUBTRACT', '-', None), ('NUMPAD_ADD', '+', None), ('NUMPAD_COMMA', ',', None),
                                ('NUMPAD_EQUALS', '=', None), ('NUMPAD_LEFT_PAREN', '(', None), ('NUMPAD_RIGHT_PAREN', ')', None),
                                ('NUMPAD_ENTER', '\n', None)):
        behaviors = ((0, base),) if shifted is None else ((0, base), (KeyEvent.META_SHIFT_ON, shifted))
        keys[_KEYCODE_BY_NAME[name]] = (base, behaviors)
    for digit in '0123456789':
        keys[_KEYCODE_BY_NAME['NUMPAD_' + digit]] = (digit, ((KeyEvent.META_NUM_LOCK_ON, digit),))
    keys[_KEYCODE_BY_NAME['NUMPAD_DOT']] = ('.', ((KeyEvent.META_NUM_LOCK_ON, '.'),))
    result = {}
    for code, (label, behaviors) in keys.items():
        digit = 0
        symbol = 0
        for _meta, character in behaviors:
            if '0' <= character <= '9':
                digit = character
            elif character in "()#*-+,.':;/":
                symbol = character
        result[code] = (label, tuple(reversed(behaviors)), digit or symbol or '\0')
    return result


_EXACT_META_STATES = (KeyEvent.META_CTRL_ON | KeyEvent.META_CTRL_LEFT_ON | KeyEvent.META_CTRL_RIGHT_ON | KeyEvent.META_ALT_ON
                      | KeyEvent.META_ALT_LEFT_ON | KeyEvent.META_ALT_RIGHT_ON | KeyEvent.META_META_ON | KeyEvent.META_META_LEFT_ON
                      | KeyEvent.META_META_RIGHT_ON)


def _matches_meta_state(event_meta, behavior_meta):
    if (event_meta & behavior_meta) != behavior_meta:
        return False
    unmatched = event_meta & ~behavior_meta & _EXACT_META_STATES
    for basic, left, right in ((KeyEvent.META_CTRL_ON, KeyEvent.META_CTRL_LEFT_ON, KeyEvent.META_CTRL_RIGHT_ON),
                               (KeyEvent.META_ALT_ON, KeyEvent.META_ALT_LEFT_ON, KeyEvent.META_ALT_RIGHT_ON),
                               (KeyEvent.META_META_ON, KeyEvent.META_META_LEFT_ON, KeyEvent.META_META_RIGHT_ON)):
        if behavior_meta & basic:
            unmatched &= ~(left | right)
        elif behavior_meta & (left | right):
            unmatched &= ~basic
    return not unmatched


_ACCENTS = {0x0300: 0x60, 0x0301: 0xB4, 0x0302: 0x5E, 0x0303: 0x7E, 0x0308: 0xA8, 0x030A: 0x2DA, 0x0327: 0xB8, 0x030C: 0x2C7}


@java_class('android.view.KeyCharacterMap')
class KeyCharacterMap(JavaObject):
    BUILT_IN_KEYBOARD = 0
    VIRTUAL_KEYBOARD = -1
    NUMERIC = 1
    PREDICTIVE = 2
    ALPHA = 3
    FULL = 4
    SPECIAL_FUNCTION = 5
    HEX_INPUT = chr(0xef00)
    PICKER_DIALOG_INPUT = chr(0xef01)
    MODIFIER_BEHAVIOR_CHORDED = 0
    MODIFIER_BEHAVIOR_CHORDED_OR_TOGGLED = 1
    COMBINING_ACCENT = -2147483648
    COMBINING_ACCENT_MASK = 0x7FFFFFFF
    _keys = _kcm_keys()

    def __init__(self, device_id):
        self.mDeviceId = int(device_id)

    @staticmethod
    def load(device_id):
        device = InputDevice.getDevice(device_id)
        if device is None:
            device = InputDevice.getDevice(KeyCharacterMap.VIRTUAL_KEYBOARD)
        return KeyCharacterMap(device.getId())

    @staticmethod
    def deviceHasKey(key_code):
        return int(key_code) in KeyCharacterMap._keys

    @staticmethod
    def deviceHasKeys(key_codes):
        return jvm.array_type('boolean')([int(code) in KeyCharacterMap._keys for code in key_codes])

    @staticmethod
    def getDeadChar(accent, character):
        if int(character) == int(accent) or int(character) == 0x20:
            return int(accent)
        combined = chr(int(character)) + chr(int(accent))
        import unicodedata
        composed = unicodedata.normalize('NFC', combined)
        return ord(composed) if len(composed) == 1 else 0

    def get(self, key_code, meta_state):
        meta_state = KeyEvent.normalizeMetaState(meta_state)
        entry = KeyCharacterMap._keys.get(int(key_code))
        if entry is None:
            return 0
        for behavior_meta, character in entry[1]:
            if _matches_meta_state(meta_state, behavior_meta):
                value = ord(character)
                accent = _ACCENTS.get(value)
                return _i32(value | KeyCharacterMap.COMBINING_ACCENT) if accent is not None else value
        return 0

    def getDisplayLabel(self, key_code):
        entry = KeyCharacterMap._keys.get(int(key_code))
        return entry[0] if entry is not None else '\0'

    def getNumber(self, key_code):
        entry = KeyCharacterMap._keys.get(int(key_code))
        return entry[2] if entry is not None else '\0'

    def getMatch(self, key_code, chars, meta_state=0):
        if chars is None:
            raise _exc('java.lang.IllegalArgumentException', 'chars must not be null.')
        entry = KeyCharacterMap._keys.get(int(key_code))
        if entry is None:
            return '\0'
        wanted = set(str(character) for character in chars)
        meta_state = KeyEvent.normalizeMetaState(meta_state)
        if meta_state:
            for behavior_meta, character in entry[1]:
                if _matches_meta_state(meta_state, behavior_meta) and character in wanted:
                    return character
        for _behavior_meta, character in entry[1]:
            if character in wanted:
                return character
        return '\0'

    def isPrintingKey(self, key_code):
        import unicodedata
        label = self.getDisplayLabel(key_code)
        if label == '\0':
            return False
        return unicodedata.category(label) not in ('Cc', 'Cf', 'Zl', 'Zp', 'Zs')

    def getKeyboardType(self):
        return KeyCharacterMap.FULL if self.mDeviceId == KeyCharacterMap.VIRTUAL_KEYBOARD else KeyCharacterMap.ALPHA

    def getModifierBehavior(self):
        return KeyCharacterMap.MODIFIER_BEHAVIOR_CHORDED

    def isPrintingKeyCode(self, key_code):
        return self.isPrintingKey(key_code)

    def getEvents(self, chars):
        if chars is None:
            raise _exc('java.lang.IllegalArgumentException', 'chars must not be null.')
        events = []
        now = int(__import__('time').monotonic() * 1000)
        for character in str(chars):
            found = None
            for code, (_label, behaviors, _number) in KeyCharacterMap._keys.items():
                for behavior_meta, value in behaviors:
                    if value == character and not behavior_meta & ~KeyEvent.META_SHIFT_ON:
                        found = (code, behavior_meta)
                        break
                if found is not None:
                    break
            if found is None:
                return None
            code, meta = found
            if meta & KeyEvent.META_SHIFT_ON:
                events.append(KeyEvent(now, now, KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_SHIFT_LEFT, 0, KeyEvent.META_SHIFT_ON | KeyEvent.META_SHIFT_LEFT_ON, self.mDeviceId, 0))
            full_meta = meta | (KeyEvent.META_SHIFT_LEFT_ON if meta & KeyEvent.META_SHIFT_ON else 0)
            events.append(KeyEvent(now, now, KeyEvent.ACTION_DOWN, code, 0, full_meta, self.mDeviceId, 0))
            events.append(KeyEvent(now, now, KeyEvent.ACTION_UP, code, 0, full_meta, self.mDeviceId, 0))
            if meta & KeyEvent.META_SHIFT_ON:
                events.append(KeyEvent(now, now, KeyEvent.ACTION_UP, KeyEvent.KEYCODE_SHIFT_LEFT, 0, 0, self.mDeviceId, 0))
        return jvm.array_type('android.view.KeyEvent')(events)


_HISTORY_SIZE = 20
_HORIZON = 100 * 1000000
_ASSUME_POINTER_STOPPED = 40 * 1000000
_PLANAR_AXES = (0, 1)


class _AccumulatingStrategy(object):
    def __init__(self, horizon, maintain_horizon):
        self._horizon = horizon
        self._maintain = maintain_horizon
        self._movements = {}

    def clear_pointer(self, pointer_id):
        self._movements.pop(pointer_id, None)

    def add_movement(self, event_time, pointer_id, position):
        movements = self._movements.setdefault(pointer_id, [])
        if movements and movements[-1][0] == event_time:
            movements.pop()
        movements.append((event_time, position))
        if len(movements) > _HISTORY_SIZE:
            del movements[0]
        if self._maintain:
            while event_time - movements[0][0] > self._horizon:
                del movements[0]


class _LeastSquaresStrategy(_AccumulatingStrategy):
    NONE = 0
    DELTA = 1
    CENTRAL = 2
    RECENT = 3

    def __init__(self, degree, weighting=0):
        _AccumulatingStrategy.__init__(self, _HORIZON, True)
        self._degree = degree
        self._weighting = weighting

    def _weight(self, movements, index):
        size = len(movements)
        if self._weighting == self.DELTA:
            if index == size - 1:
                return 1.0
            delta = (movements[index + 1][0] - movements[index][0]) * 0.000001
            if delta < 0:
                return 0.5
            if delta < 10:
                return 0.5 + delta * 0.05
            return 1.0
        age = (movements[-1][0] - movements[index][0]) * 0.000001
        if self._weighting == self.CENTRAL:
            if age < 0:
                return 0.5
            if age < 10:
                return 0.5 + age * 0.05
            if age < 50:
                return 1.0
            if age < 60:
                return 0.5 + (60 - age) * 0.05
            return 0.5
        if self._weighting == self.RECENT:
            if age < 50:
                return 1.0
            if age < 100:
                return 0.5 + (100 - age) * 0.01
            return 0.5
        return 1.0

    def velocity(self, pointer_id):
        movements = self._movements.get(pointer_id)
        if not movements:
            return None
        degree = min(self._degree, len(movements) - 1)
        if degree <= 0:
            return None
        if degree == 2 and self._weighting == self.NONE:
            return _solve_deg2(movements)
        newest = movements[-1][0]
        positions = []
        weights = []
        times = []
        for index in range(len(movements) - 1, -1, -1):
            event_time, position = movements[index]
            positions.append(position)
            weights.append(self._weight(movements, index))
            times.append(float32(-(newest - event_time) * 1e-9))
        coefficients = _solve_least_squares(times, positions, weights, degree + 1)
        return None if coefficients is None else coefficients[1]


def _solve_deg2(movements):
    sxi = sxiyi = syi = sxi2 = sxi3 = sxi2yi = sxi4 = 0.0
    count = len(movements)
    newest = movements[-1][0]
    for event_time, position in movements:
        xi = float32(-(newest - event_time) * 1e-9)
        yi = position
        xi2 = xi * xi
        xi3 = xi2 * xi
        xi4 = xi3 * xi
        sxi += xi
        sxi2 += xi2
        sxiyi += xi * yi
        sxi2yi += xi2 * yi
        syi += yi
        sxi3 += xi3
        sxi4 += xi4
    sxx = sxi2 - sxi * sxi / count
    sxy = sxiyi - sxi * syi / count
    sxx2 = sxi3 - sxi * sxi2 / count
    sx2y = sxi2yi - sxi2 * syi / count
    sx2x2 = sxi4 - sxi2 * sxi2 / count
    denominator = sxx * sx2x2 - sxx2 * sxx2
    if denominator == 0:
        return None
    return (sxy * sx2x2 - sx2y * sxx2) / denominator


def _solve_least_squares(xs, ys, weights, n):
    m = len(xs)
    a = [[0.0] * m for _index in range(n)]
    for h in range(m):
        a[0][h] = weights[h]
        for i in range(1, n):
            a[i][h] = a[i - 1][h] * xs[h]
    q = [[0.0] * m for _index in range(n)]
    r = [[0.0] * n for _index in range(n)]
    for j in range(n):
        q[j] = list(a[j])
        for i in range(j):
            dot = sum(q[j][h] * q[i][h] for h in range(m))
            q[j] = [q[j][h] - dot * q[i][h] for h in range(m)]
        norm = math.sqrt(sum(value * value for value in q[j]))
        if norm < 0.000001:
            return None
        q[j] = [value / norm for value in q[j]]
        for i in range(n):
            r[j][i] = 0.0 if i < j else sum(q[j][h] * a[i][h] for h in range(m))
    wy = [ys[h] * weights[h] for h in range(m)]
    b = [0.0] * n
    for i in range(n - 1, -1, -1):
        b[i] = sum(q[i][h] * wy[h] for h in range(m))
        for j in range(n - 1, i, -1):
            b[i] -= r[i][j] * b[j]
        b[i] /= r[i][i]
    return b


def _kinetic_energy_to_velocity(work):
    return (-1.0 if work < 0 else 1.0) * math.sqrt(abs(work)) * 1.41421356237


class _ImpulseStrategy(_AccumulatingStrategy):
    def __init__(self, delta_values):
        _AccumulatingStrategy.__init__(self, _HORIZON, True)
        self._delta_values = delta_values

    def velocity(self, pointer_id):
        movements = self._movements.get(pointer_id)
        if not movements:
            return None
        times = [event_time for event_time, _position in reversed(movements)]
        positions = [position for _event_time, position in reversed(movements)]
        count = len(times)
        if count < 2:
            return 0.0
        if count == 2:
            if times[1] == times[0]:
                return 0.0
            delta = -positions[0] if self._delta_values else positions[1] - positions[0]
            return delta / (1e-9 * (times[1] - times[0]))
        work = 0.0
        for i in range(count - 1, 0, -1):
            if times[i] == times[i - 1]:
                continue
            previous = _kinetic_energy_to_velocity(work)
            delta = -positions[i - 1] if self._delta_values else positions[i] - positions[i - 1]
            current = delta / (1e-9 * (times[i] - times[i - 1]))
            work += (current - previous) * abs(current)
            if i == count - 1:
                work *= 0.5
        return _kinetic_energy_to_velocity(work)


@java_class('android.view.VelocityTracker')
class VelocityTracker(JavaObject):
    VELOCITY_TRACKER_STRATEGY_DEFAULT = -1
    VELOCITY_TRACKER_STRATEGY_IMPULSE = 0
    VELOCITY_TRACKER_STRATEGY_LSQ1 = 1
    VELOCITY_TRACKER_STRATEGY_LSQ2 = 2
    VELOCITY_TRACKER_STRATEGY_LSQ3 = 3
    VELOCITY_TRACKER_STRATEGY_WLSQ2_DELTA = 4
    VELOCITY_TRACKER_STRATEGY_WLSQ2_CENTRAL = 5
    VELOCITY_TRACKER_STRATEGY_WLSQ2_RECENT = 6
    VELOCITY_TRACKER_STRATEGY_INT1 = 7
    VELOCITY_TRACKER_STRATEGY_INT2 = 8
    VELOCITY_TRACKER_STRATEGY_LEGACY = 9
    ACTIVE_POINTER_ID = -1
    _STRATEGY_NAMES = {'impulse': 0, 'lsq1': 1, 'lsq2': 2, 'lsq3': 3, 'wlsq2-delta': 4, 'wlsq2-central': 5, 'wlsq2-recent': 6}
    _pool = []
    _pool_lock = threading.Lock()

    def __init__(self, strategy=-1):
        strategy = int(strategy)
        if strategy not in (-1, 0, 1, 2, 3, 4, 5, 6):
            raise _exc('java.lang.IllegalArgumentException', 'Unsupported velocity tracker strategy %d' % strategy)
        self.mStrategy = strategy
        self._last_event_time = 0
        self._pointer_ids = set()
        self._active_pointer = None
        self._strategies = {}
        self._computed = {}

    @staticmethod
    def obtain(*strategy):
        if strategy:
            value = strategy[0]
            if isinstance(value, str):
                value = VelocityTracker._STRATEGY_NAMES.get(value, -1)
            return VelocityTracker(value)
        with VelocityTracker._pool_lock:
            if VelocityTracker._pool:
                return VelocityTracker._pool.pop()
        return VelocityTracker()

    def recycle(self):
        if self.mStrategy == VelocityTracker.VELOCITY_TRACKER_STRATEGY_DEFAULT:
            self.clear()
            with VelocityTracker._pool_lock:
                if len(VelocityTracker._pool) < 2 and self not in VelocityTracker._pool:
                    VelocityTracker._pool.append(self)

    def getStrategy(self):
        return self.mStrategy

    @staticmethod
    def isAxisSupported(axis):
        return int(axis) in (MotionEvent.AXIS_X, MotionEvent.AXIS_Y, MotionEvent.AXIS_SCROLL)

    def clear(self):
        self._pointer_ids.clear()
        self._active_pointer = None
        self._strategies.clear()

    def _clear_pointer(self, pointer_id):
        self._pointer_ids.discard(pointer_id)
        if self._active_pointer == pointer_id:
            self._active_pointer = min(self._pointer_ids) if self._pointer_ids else None
        for strategy in self._strategies.values():
            strategy.clear_pointer(pointer_id)

    def _create_strategy(self, axis):
        differential = axis == MotionEvent.AXIS_SCROLL
        strategy = self.mStrategy
        if strategy == VelocityTracker.VELOCITY_TRACKER_STRATEGY_DEFAULT:
            strategy = VelocityTracker.VELOCITY_TRACKER_STRATEGY_IMPULSE if differential else VelocityTracker.VELOCITY_TRACKER_STRATEGY_LSQ2
        if strategy == VelocityTracker.VELOCITY_TRACKER_STRATEGY_IMPULSE:
            return _ImpulseStrategy(differential)
        if strategy in (1, 2, 3):
            return _LeastSquaresStrategy(strategy)
        return _LeastSquaresStrategy(2, {4: _LeastSquaresStrategy.DELTA, 5: _LeastSquaresStrategy.CENTRAL,
                                         6: _LeastSquaresStrategy.RECENT}[strategy])

    def _add(self, event_time, pointer_id, axis, position):
        if pointer_id < 0 or pointer_id > MotionEvent.MAX_POINTER_ID:
            raise _exc('java.lang.IllegalStateException', 'Invalid pointer ID %d for axis %s' % (pointer_id, MotionEvent.axisToString(axis)))
        if pointer_id in self._pointer_ids and event_time - self._last_event_time > _ASSUME_POINTER_STOPPED:
            self._strategies.clear()
        self._last_event_time = event_time
        self._pointer_ids.add(pointer_id)
        if self._active_pointer is None:
            self._active_pointer = pointer_id
        strategy = self._strategies.get(axis)
        if strategy is None:
            strategy = self._strategies[axis] = self._create_strategy(axis)
        strategy.add_movement(event_time, pointer_id, position)

    def addMovement(self, event):
        if event is None:
            raise _exc('java.lang.IllegalArgumentException', 'event must not be null')
        masked = event.getActionMasked()
        if masked in (MotionEvent.ACTION_DOWN, MotionEvent.ACTION_HOVER_ENTER):
            self.clear()
            axes = _PLANAR_AXES
        elif masked == MotionEvent.ACTION_POINTER_DOWN:
            self._clear_pointer(event.getPointerId(event.getActionIndex()))
            axes = _PLANAR_AXES
        elif masked in (MotionEvent.ACTION_MOVE, MotionEvent.ACTION_HOVER_MOVE):
            axes = _PLANAR_AXES
        elif masked in (MotionEvent.ACTION_POINTER_UP, MotionEvent.ACTION_UP):
            if masked == MotionEvent.ACTION_POINTER_UP and event.getFlags() & MotionEvent.FLAG_CANCELED:
                self._clear_pointer(event.getPointerId(event.getActionIndex()))
                return
            if event.getEventTimeNanos() - self._last_event_time > _ASSUME_POINTER_STOPPED:
                for axis in _PLANAR_AXES:
                    self._strategies.pop(axis, None)
            return
        elif masked == MotionEvent.ACTION_CANCEL:
            self.clear()
            return
        elif masked == MotionEvent.ACTION_SCROLL:
            axes = (MotionEvent.AXIS_SCROLL,)
        else:
            return
        history = event.getHistorySize()
        for h in range(history + 1):
            position = h if h < history else MotionEvent.HISTORY_CURRENT
            event_time = event.getHistoricalEventTimeNanos(position) if h < history else event.getEventTimeNanos()
            for index in range(event.getPointerCount()):
                pointer_id = event.getPointerId(index)
                for axis in axes:
                    if h < history:
                        value = event.getHistoricalAxisValue(axis, index, h)
                    else:
                        value = event.getAxisValue(axis, index)
                    self._add(event_time, pointer_id, axis, float(value))

    def computeCurrentVelocity(self, units, max_velocity=_FLOAT_MAX):
        units = int(units)
        max_velocity = float32(max_velocity)
        computed = {}
        for axis, strategy in self._strategies.items():
            for pointer_id in sorted(self._pointer_ids):
                velocity = strategy.velocity(pointer_id)
                if velocity is not None:
                    adjusted = min(max(float32(velocity) * units / 1000.0, -max_velocity), max_velocity)
                    computed[(axis, pointer_id)] = float32(adjusted)
        self._computed = computed

    def getXVelocity(self, *pointer_id):
        return self.getAxisVelocity(MotionEvent.AXIS_X, *pointer_id)

    def getYVelocity(self, *pointer_id):
        return self.getAxisVelocity(MotionEvent.AXIS_Y, *pointer_id)

    def getAxisVelocity(self, axis, pointer_id=-1):
        pointer_id = int(pointer_id)
        if pointer_id == VelocityTracker.ACTIVE_POINTER_ID:
            pointer_id = self._active_pointer if self._active_pointer is not None else -1
        return self._computed.get((int(axis), pointer_id), 0.0)


_view = sys.modules.get('onegram.emulation.android_view')
if _view is None:
    from onegram.emulation.android_view import MotionEvent, KeyEvent
elif hasattr(_view, 'MotionEvent') and hasattr(_view, 'KeyEvent'):
    MotionEvent, KeyEvent = _view.MotionEvent, _view.KeyEvent
