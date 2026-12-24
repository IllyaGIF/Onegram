from onegram import jcollections
from onegram.emulation.android_graphics_rect import Insets, Rect
from onegram.emulation.android_view_input import abstract
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _i32(value):
    return jcollections._int32(int(value))


_ZERO_RECT = Rect()


@java_class('android.view.DisplayCutout')
class DisplayCutout(JavaObject):
    BOUNDS_POSITION_LEFT = 0
    BOUNDS_POSITION_TOP = 1
    BOUNDS_POSITION_RIGHT = 2
    BOUNDS_POSITION_BOTTOM = 3
    BOUNDS_POSITION_LENGTH = 4

    def __init__(self, *arguments):
        if len(arguments) == 2:
            safe, bounding = arguments
            bounds = [Rect(), Rect(), Rect(), Rect()]
            if safe is not None and bounding is not None:
                top_bottom = safe.top > 0 or safe.bottom > 0
                for rect in bounding:
                    if top_bottom:
                        position = DisplayCutout.BOUNDS_POSITION_TOP if rect.top == 0 else DisplayCutout.BOUNDS_POSITION_BOTTOM
                    else:
                        position = DisplayCutout.BOUNDS_POSITION_LEFT if rect.left == 0 else DisplayCutout.BOUNDS_POSITION_RIGHT
                    bounds[position] = Rect(rect)
            self._init(Rect(safe) if safe is not None else Rect(), Insets.NONE, bounds, None)
            return
        if len(arguments) not in (5, 6, 7):
            raise _exc('java.lang.IllegalArgumentException', 'Unsupported DisplayCutout constructor')
        safe = arguments[0]
        bounds = [Rect(rect) if rect is not None else Rect() for rect in arguments[1:5]]
        waterfall = arguments[5] if len(arguments) >= 6 and arguments[5] is not None else Insets.NONE
        path = arguments[6] if len(arguments) == 7 else None
        self._init(safe.toRect() if isinstance(safe, Insets) else Rect(safe), waterfall, bounds, path)

    def _init(self, safe_insets, waterfall, bounds, path):
        self.mSafeInsets = safe_insets
        self.mWaterfallInsets = waterfall
        self.mBounds = bounds
        self.mCutoutPath = path

    def isBoundsEmpty(self):
        return all(rect.isEmpty() for rect in self.mBounds)

    def isEmpty(self):
        return self.mSafeInsets.equals(_ZERO_RECT)

    def getSafeInsetTop(self):
        return self.mSafeInsets.top

    def getSafeInsetBottom(self):
        return self.mSafeInsets.bottom

    def getSafeInsetLeft(self):
        return self.mSafeInsets.left

    def getSafeInsetRight(self):
        return self.mSafeInsets.right

    def getSafeInsets(self):
        return Rect(self.mSafeInsets)

    def getWaterfallInsets(self):
        return self.mWaterfallInsets

    def getBoundingRects(self):
        return jcollections.ArrayList([Rect(rect) for rect in self.mBounds if not rect.isEmpty()])

    def getBoundingRectsAll(self):
        from onegram import jvm
        return jvm.array_type('android.graphics.Rect')([Rect(rect) for rect in self.mBounds])

    def getBoundingRectLeft(self):
        return Rect(self.mBounds[DisplayCutout.BOUNDS_POSITION_LEFT])

    def getBoundingRectTop(self):
        return Rect(self.mBounds[DisplayCutout.BOUNDS_POSITION_TOP])

    def getBoundingRectRight(self):
        return Rect(self.mBounds[DisplayCutout.BOUNDS_POSITION_RIGHT])

    def getBoundingRectBottom(self):
        return Rect(self.mBounds[DisplayCutout.BOUNDS_POSITION_BOTTOM])

    def getCutoutPath(self):
        return self.mCutoutPath

    @staticmethod
    def _inset_rect(left, top, right, bottom, rect):
        rect.left = max(0, rect.left - left)
        rect.top = max(0, rect.top - top)
        rect.right = max(0, rect.right - right)
        rect.bottom = max(0, rect.bottom - bottom)
        return rect

    def inset(self, left, top, right, bottom):
        if (left == 0 and top == 0 and right == 0 and bottom == 0) or (self.isBoundsEmpty() and self.mWaterfallInsets.equals(Insets.NONE)):
            return self
        safe = DisplayCutout._inset_rect(left, top, right, bottom, Rect(self.mSafeInsets))
        if left == 0 and top == 0 and self.mSafeInsets.equals(safe):
            return self
        waterfall = DisplayCutout._inset_rect(left, top, right, bottom, self.mWaterfallInsets.toRect())
        bounds = []
        for rect in self.mBounds:
            copy = Rect(rect)
            if not copy.equals(_ZERO_RECT):
                copy.offset(-left, -top)
            bounds.append(copy)
        result = DisplayCutout.__new__(DisplayCutout)
        result._init(safe, Insets.of(waterfall), bounds, self.mCutoutPath)
        return result

    def hashCode(self):
        result = 0
        result = _i32(48271 * result + self.mSafeInsets.hashCode())
        bounds_hash = 1
        for rect in self.mBounds:
            bounds_hash = _i32(31 * bounds_hash + rect.hashCode())
        result = _i32(48271 * result + bounds_hash)
        return _i32(48271 * result + self.mWaterfallInsets.hashCode())

    def equals(self, other):
        if other is self:
            return True
        if isinstance(other, DisplayCutout):
            return (self.mSafeInsets.equals(other.mSafeInsets) and all(a.equals(b) for a, b in zip(self.mBounds, other.mBounds))
                    and self.mWaterfallInsets.equals(other.mWaterfallInsets))
        return False

    def toString(self):
        return 'DisplayCutout{insets=%s waterfall=%s boundingRect={Bounds=[%s]}}' % (
            self.mSafeInsets.toString(), self.mWaterfallInsets.toString(), ', '.join(rect.toString() for rect in self.mBounds))


DisplayCutout.NO_CUTOUT = DisplayCutout(Insets.NONE, None, None, None, None)

_STATUS_BARS = 1 << 0
_NAVIGATION_BARS = 1 << 1
_CAPTION_BAR = 1 << 2
_IME = 1 << 3
_SYSTEM_GESTURES = 1 << 4
_MANDATORY_SYSTEM_GESTURES = 1 << 5
_TAPPABLE_ELEMENT = 1 << 6
_DISPLAY_CUTOUT = 1 << 7
_WINDOW_DECOR = 1 << 8
_SYSTEM_OVERLAYS = 1 << 9
_FIRST = _STATUS_BARS
_LAST = _SYSTEM_OVERLAYS
_SIZE = 10


def _index_of(insets_type):
    for index in range(_SIZE):
        if insets_type == 1 << index:
            return index
    raise _exc('java.lang.IllegalArgumentException', 'type needs to be >= FIRST and <= LAST, type=%d' % insets_type)


def _get_insets(type_map, mask):
    result = None
    bit = _FIRST
    while bit <= _LAST:
        if mask & bit:
            insets = type_map[_index_of(bit)]
            if insets is not None:
                result = insets if result is None else Insets.max(result, insets)
        bit <<= 1
    return Insets.NONE if result is None else result


def _set_insets(type_map, mask, insets):
    bit = _FIRST
    while bit <= _LAST:
        if mask & bit:
            type_map[_index_of(bit)] = insets
        bit <<= 1


def _assign_compat_insets(type_map, rect):
    type_map[_index_of(_STATUS_BARS)] = Insets.of(0, rect.top, 0, 0)
    type_map[_index_of(_NAVIGATION_BARS)] = Insets.of(rect.left, 0, rect.right, rect.bottom)


def _compat_type_map(rect):
    if rect is None:
        return None
    type_map = [None] * _SIZE
    _assign_compat_insets(type_map, rect)
    return type_map


def _compat_visibility_map(type_map):
    visibility = [False] * _SIZE
    if type_map is None:
        return visibility
    for index in range(_SIZE):
        if not Insets.NONE.equals(type_map[index]):
            visibility[index] = True
    return visibility


def _inset_insets(insets, left, top, right, bottom):
    new_left = max(0, insets.left - left)
    new_top = max(0, insets.top - top)
    new_right = max(0, insets.right - right)
    new_bottom = max(0, insets.bottom - bottom)
    if new_left == left and new_top == top and new_right == right and new_bottom == bottom:
        return insets
    return Insets.of(new_left, new_top, new_right, new_bottom)


def _inset_map(type_map, left, top, right, bottom):
    return [None if insets is None else _inset_insets(insets, left, top, right, bottom) for insets in type_map]


def _insets_equal(first, second):
    if first is None or second is None:
        return first is second
    return first.equals(second)


@java_class('android.view.WindowInsets$Type')
class Type(JavaObject):
    FIRST = _FIRST
    STATUS_BARS = _STATUS_BARS
    NAVIGATION_BARS = _NAVIGATION_BARS
    CAPTION_BAR = _CAPTION_BAR
    IME = _IME
    SYSTEM_GESTURES = _SYSTEM_GESTURES
    MANDATORY_SYSTEM_GESTURES = _MANDATORY_SYSTEM_GESTURES
    TAPPABLE_ELEMENT = _TAPPABLE_ELEMENT
    DISPLAY_CUTOUT = _DISPLAY_CUTOUT
    WINDOW_DECOR = _WINDOW_DECOR
    SYSTEM_OVERLAYS = _SYSTEM_OVERLAYS
    LAST = _LAST
    SIZE = _SIZE
    DEFAULT_VISIBLE = ~_IME

    @staticmethod
    def indexOf(insets_type):
        return _index_of(int(insets_type))

    @staticmethod
    def toString(types):
        types = int(types)
        names = []
        for bit, name in ((_STATUS_BARS, 'statusBars'), (_NAVIGATION_BARS, 'navigationBars'), (_CAPTION_BAR, 'captionBar'), (_IME, 'ime'),
                          (_SYSTEM_GESTURES, 'systemGestures'), (_MANDATORY_SYSTEM_GESTURES, 'mandatorySystemGestures'),
                          (_TAPPABLE_ELEMENT, 'tappableElement'), (_DISPLAY_CUTOUT, 'displayCutout'), (_WINDOW_DECOR, 'windowDecor'),
                          (_SYSTEM_OVERLAYS, 'systemOverlays')):
            if types & bit:
                names.append(name)
        return ' '.join(names)

    @staticmethod
    def statusBars():
        return _STATUS_BARS

    @staticmethod
    def navigationBars():
        return _NAVIGATION_BARS

    @staticmethod
    def captionBar():
        return _CAPTION_BAR

    @staticmethod
    def ime():
        return _IME

    @staticmethod
    def systemGestures():
        return _SYSTEM_GESTURES

    @staticmethod
    def mandatorySystemGestures():
        return _MANDATORY_SYSTEM_GESTURES

    @staticmethod
    def tappableElement():
        return _TAPPABLE_ELEMENT

    @staticmethod
    def displayCutout():
        return _DISPLAY_CUTOUT

    @staticmethod
    def systemOverlays():
        return _SYSTEM_OVERLAYS

    @staticmethod
    def systemBars():
        return _STATUS_BARS | _NAVIGATION_BARS | _CAPTION_BAR | _SYSTEM_OVERLAYS

    @staticmethod
    def defaultVisible():
        return ~_IME

    @staticmethod
    def all():
        return -1


@java_class('android.view.WindowInsets$Side')
class Side(JavaObject):
    LEFT = 1 << 0
    TOP = 1 << 1
    RIGHT = 1 << 2
    BOTTOM = 1 << 3

    @staticmethod
    def all():
        return Side.LEFT | Side.TOP | Side.RIGHT | Side.BOTTOM


@java_class('android.view.WindowInsets')
class WindowInsets(JavaObject):
    Type = Type
    Side = Side

    def __init__(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], WindowInsets):
            source = arguments[0]
            self._init(None if source.mSystemWindowInsetsConsumed else source.mTypeInsetsMap,
                       None if source.mStableInsetsConsumed else source.mTypeMaxInsetsMap, source.mTypeVisibilityMap, source.mIsRound,
                       source.mAlwaysConsumeSystemBars, source.mSuppressScrimTypes, _cutout_copy_argument(source),
                       source.mCompatInsetsTypes, source.mCompatIgnoreVisibility)
        elif len(arguments) == 1:
            self._init(_compat_type_map(arguments[0]), None, [False] * _SIZE, False, False, 0, None, Type.systemBars(), False)
        else:
            (type_map, max_map, visibility, is_round, always_consume, suppress_scrim, cutout, compat_types,
             compat_ignore) = arguments
            self._init(type_map, max_map, visibility, is_round, always_consume, suppress_scrim, cutout, compat_types, compat_ignore)

    def _init(self, type_map, max_map, visibility, is_round, always_consume, suppress_scrim, cutout, compat_types, compat_ignore):
        self.mSystemWindowInsetsConsumed = type_map is None
        self.mTypeInsetsMap = [None] * _SIZE if self.mSystemWindowInsetsConsumed else list(type_map)
        self.mStableInsetsConsumed = max_map is None
        self.mTypeMaxInsetsMap = [None] * _SIZE if self.mStableInsetsConsumed else list(max_map)
        self.mTypeVisibilityMap = list(visibility)
        self.mIsRound = bool(is_round)
        self.mAlwaysConsumeSystemBars = bool(always_consume)
        self.mSuppressScrimTypes = int(suppress_scrim)
        self.mCompatInsetsTypes = int(compat_types)
        self.mCompatIgnoreVisibility = bool(compat_ignore)
        self.mDisplayCutoutConsumed = cutout is None
        self.mDisplayCutout = None if self.mDisplayCutoutConsumed or cutout.isEmpty() else cutout
        self.mTempRect = None

    @staticmethod
    def _create(type_map, max_map, visibility, is_round, always_consume, suppress_scrim, cutout, compat_types, compat_ignore):
        result = WindowInsets.__new__(WindowInsets)
        result._init(type_map, max_map, visibility, is_round, always_consume, suppress_scrim, cutout, compat_types, compat_ignore)
        return result

    @staticmethod
    def createCompatTypeMap(rect):
        return _compat_type_map(rect)

    @staticmethod
    def assignCompatInsets(type_map, rect):
        _assign_compat_insets(type_map, rect)

    def getSystemWindowInsetsAsRect(self):
        if self.mTempRect is None:
            self.mTempRect = Rect()
        insets = self.getSystemWindowInsets()
        self.mTempRect.set(insets.left, insets.top, insets.right, insets.bottom)
        return self.mTempRect

    def getSystemWindowInsets(self):
        if self.mCompatIgnoreVisibility:
            result = self.getInsetsIgnoringVisibility(self.mCompatInsetsTypes & ~_IME)
        else:
            result = self.getInsets(self.mCompatInsetsTypes)
        if (self.mCompatInsetsTypes & _IME) != 0 and self.mCompatIgnoreVisibility:
            result = Insets.max(result, self.getInsets(_IME))
        return result

    def getInsets(self, mask):
        return _get_insets(self.mTypeInsetsMap, int(mask))

    def getInsetsIgnoringVisibility(self, mask):
        if int(mask) & _IME:
            raise _exc('java.lang.IllegalArgumentException', 'Unable to query the maximum insets for IME')
        return _get_insets(self.mTypeMaxInsetsMap, int(mask))

    def isVisible(self, mask):
        mask = int(mask)
        bit = _FIRST
        while bit <= _LAST:
            if mask & bit and not self.mTypeVisibilityMap[_index_of(bit)]:
                return False
            bit <<= 1
        return True

    def getSystemWindowInsetLeft(self):
        return self.getSystemWindowInsets().left

    def getSystemWindowInsetTop(self):
        return self.getSystemWindowInsets().top

    def getSystemWindowInsetRight(self):
        return self.getSystemWindowInsets().right

    def getSystemWindowInsetBottom(self):
        return self.getSystemWindowInsets().bottom

    def hasSystemWindowInsets(self):
        return not self.getSystemWindowInsets().equals(Insets.NONE)

    def hasInsets(self):
        return (not _get_insets(self.mTypeInsetsMap, -1).equals(Insets.NONE) or not _get_insets(self.mTypeMaxInsetsMap, -1).equals(Insets.NONE)
                or self.mDisplayCutout is not None)

    def getDisplayCutout(self):
        return self.mDisplayCutout

    def getRoundedCorner(self, position):
        return None

    def getPrivacyIndicatorBounds(self):
        return None

    def getDisplayShape(self):
        return None

    def consumeDisplayCutout(self):
        return WindowInsets._create(None if self.mSystemWindowInsetsConsumed else self.mTypeInsetsMap,
                                    None if self.mStableInsetsConsumed else self.mTypeMaxInsetsMap, self.mTypeVisibilityMap, self.mIsRound,
                                    self.mAlwaysConsumeSystemBars, self.mSuppressScrimTypes, None, self.mCompatInsetsTypes,
                                    self.mCompatIgnoreVisibility)

    def isConsumed(self):
        return self.mSystemWindowInsetsConsumed and self.mStableInsetsConsumed and self.mDisplayCutoutConsumed

    def isRound(self):
        return self.mIsRound

    def consumeSystemWindowInsets(self):
        cutout = None if (self.mCompatInsetsTypes & _DISPLAY_CUTOUT) != 0 else _cutout_copy_argument(self)
        return WindowInsets._create(None, None, self.mTypeVisibilityMap, self.mIsRound, self.mAlwaysConsumeSystemBars,
                                    self.mSuppressScrimTypes, cutout, self.mCompatInsetsTypes, self.mCompatIgnoreVisibility)

    def replaceSystemWindowInsets(self, *arguments):
        if len(arguments) == 1:
            rect = arguments[0]
            arguments = (rect.left, rect.top, rect.right, rect.bottom)
        if self.mSystemWindowInsetsConsumed:
            return self
        return WindowInsets.Builder(self).setSystemWindowInsets(Insets.of(*arguments)).build()

    def getStableInsets(self):
        return _get_insets(self.mTypeMaxInsetsMap, Type.systemBars())

    def getStableInsetTop(self):
        return self.getStableInsets().top

    def getStableInsetLeft(self):
        return self.getStableInsets().left

    def getStableInsetRight(self):
        return self.getStableInsets().right

    def getStableInsetBottom(self):
        return self.getStableInsets().bottom

    def hasStableInsets(self):
        return not self.getStableInsets().equals(Insets.NONE)

    def getSystemGestureInsets(self):
        return _get_insets(self.mTypeInsetsMap, _SYSTEM_GESTURES)

    def getMandatorySystemGestureInsets(self):
        return _get_insets(self.mTypeInsetsMap, _MANDATORY_SYSTEM_GESTURES)

    def getTappableElementInsets(self):
        return _get_insets(self.mTypeInsetsMap, _TAPPABLE_ELEMENT)

    def consumeStableInsets(self):
        return self

    def shouldAlwaysConsumeSystemBars(self):
        return self.mAlwaysConsumeSystemBars

    def getSuppressScrimTypes(self):
        return self.mSuppressScrimTypes

    def isSystemWindowInsetsConsumed(self):
        return self.mSystemWindowInsetsConsumed

    def toString(self):
        lines = ['WindowInsets{\n    ']
        for index in range(_SIZE):
            insets = self.mTypeInsetsMap[index]
            maximum = self.mTypeMaxInsetsMap[index]
            visible = self.mTypeVisibilityMap[index]
            if not Insets.NONE.equals(insets) or not Insets.NONE.equals(maximum) or visible:
                lines.append('%s=%s max=%s vis=%s\n    ' % (Type.toString(1 << index), _string(insets), _string(maximum),
                                                          'true' if visible else 'false'))
        lines.append('cutout=' + self.mDisplayCutout.toString() if self.mDisplayCutout is not None else '')
        lines.append('\n    \n    \n    \n    ')
        lines.append('suppressScrimTypes=' + Type.toString(self.mSuppressScrimTypes))
        lines.append('\n    ')
        lines.append('compatInsetsTypes=' + Type.toString(self.mCompatInsetsTypes))
        lines.append('\n    ')
        lines.append('compatIgnoreVisibility=' + ('true' if self.mCompatIgnoreVisibility else 'false'))
        lines.append('\n    ')
        lines.append('systemWindowInsetsConsumed=' + ('true' if self.mSystemWindowInsetsConsumed else 'false'))
        lines.append('\n    ')
        lines.append('stableInsetsConsumed=' + ('true' if self.mStableInsetsConsumed else 'false'))
        lines.append('\n    ')
        lines.append('displayCutoutConsumed=' + ('true' if self.mDisplayCutoutConsumed else 'false'))
        lines.append('\n    ')
        lines.append('round' if self.mIsRound else '')
        lines.append('}')
        return ''.join(lines)

    def inset(self, *arguments):
        if len(arguments) == 1:
            value = arguments[0]
            if value is None:
                raise _exc('java.lang.NullPointerException')
            arguments = (value.left, value.top, value.right, value.bottom)
        for value in arguments:
            if int(value) < 0:
                raise _exc('java.lang.IllegalArgumentException')
        return self.insetUnchecked(*arguments)

    def insetUnchecked(self, left, top, right, bottom):
        if self.mDisplayCutoutConsumed:
            cutout = None
        elif self.mDisplayCutout is None:
            cutout = DisplayCutout.NO_CUTOUT
        else:
            cutout = self.mDisplayCutout.inset(left, top, right, bottom)
        return WindowInsets._create(None if self.mSystemWindowInsetsConsumed else _inset_map(self.mTypeInsetsMap, left, top, right, bottom),
                                    None if self.mStableInsetsConsumed else _inset_map(self.mTypeMaxInsetsMap, left, top, right, bottom),
                                    self.mTypeVisibilityMap, self.mIsRound, self.mAlwaysConsumeSystemBars, self.mSuppressScrimTypes, cutout,
                                    self.mCompatInsetsTypes, self.mCompatIgnoreVisibility)

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, WindowInsets):
            return False
        return (self.mIsRound == other.mIsRound and self.mAlwaysConsumeSystemBars == other.mAlwaysConsumeSystemBars
                and self.mSuppressScrimTypes == other.mSuppressScrimTypes
                and self.mSystemWindowInsetsConsumed == other.mSystemWindowInsetsConsumed
                and self.mStableInsetsConsumed == other.mStableInsetsConsumed
                and self.mDisplayCutoutConsumed == other.mDisplayCutoutConsumed
                and all(_insets_equal(a, b) for a, b in zip(self.mTypeInsetsMap, other.mTypeInsetsMap))
                and all(_insets_equal(a, b) for a, b in zip(self.mTypeMaxInsetsMap, other.mTypeMaxInsetsMap))
                and self.mTypeVisibilityMap == other.mTypeVisibilityMap
                and _insets_equal(self.mDisplayCutout, other.mDisplayCutout))

    def hashCode(self):
        result = 1
        for value in (_array_hash(self.mTypeInsetsMap), _array_hash(self.mTypeMaxInsetsMap),
                      _array_hash([1231 if value else 1237 for value in self.mTypeVisibilityMap]), 1231 if self.mIsRound else 1237,
                      self.mDisplayCutout.hashCode() if self.mDisplayCutout is not None else 0, 0,
                      1231 if self.mAlwaysConsumeSystemBars else 1237, self.mSuppressScrimTypes,
                      1231 if self.mSystemWindowInsetsConsumed else 1237, 1231 if self.mStableInsetsConsumed else 1237,
                      1231 if self.mDisplayCutoutConsumed else 1237, 0, 0):
            result = _i32(31 * result + value)
        return result

    @java_class('android.view.WindowInsets$Builder')
    class Builder(JavaObject):
        def __init__(self, insets=None):
            if insets is None:
                self.mTypeInsetsMap = [None] * _SIZE
                self.mTypeMaxInsetsMap = [None] * _SIZE
                self.mTypeVisibilityMap = [False] * _SIZE
                self.mSystemInsetsConsumed = True
                self.mStableInsetsConsumed = True
                self.mDisplayCutout = None
                self.mIsRound = False
                self.mAlwaysConsumeSystemBars = False
                self.mSuppressScrimTypes = 0
            else:
                self.mTypeInsetsMap = list(insets.mTypeInsetsMap)
                self.mTypeMaxInsetsMap = list(insets.mTypeMaxInsetsMap)
                self.mTypeVisibilityMap = list(insets.mTypeVisibilityMap)
                self.mSystemInsetsConsumed = insets.mSystemWindowInsetsConsumed
                self.mStableInsetsConsumed = insets.mStableInsetsConsumed
                self.mDisplayCutout = _cutout_copy_argument(insets)
                self.mIsRound = insets.mIsRound
                self.mAlwaysConsumeSystemBars = insets.mAlwaysConsumeSystemBars
                self.mSuppressScrimTypes = insets.mSuppressScrimTypes

        def setSystemWindowInsets(self, insets):
            if insets is None:
                raise _exc('java.lang.NullPointerException')
            _assign_compat_insets(self.mTypeInsetsMap, insets.toRect())
            self.mSystemInsetsConsumed = False
            return self

        def setSystemGestureInsets(self, insets):
            _set_insets(self.mTypeInsetsMap, _SYSTEM_GESTURES, insets)
            return self

        def setMandatorySystemGestureInsets(self, insets):
            _set_insets(self.mTypeInsetsMap, _MANDATORY_SYSTEM_GESTURES, insets)
            return self

        def setTappableElementInsets(self, insets):
            _set_insets(self.mTypeInsetsMap, _TAPPABLE_ELEMENT, insets)
            return self

        def setInsets(self, mask, insets):
            if insets is None:
                raise _exc('java.lang.NullPointerException')
            _set_insets(self.mTypeInsetsMap, int(mask), insets)
            self.mSystemInsetsConsumed = False
            return self

        def setInsetsIgnoringVisibility(self, mask, insets):
            if int(mask) == _IME:
                raise _exc('java.lang.IllegalArgumentException', 'Maximum inset not available for IME')
            if insets is None:
                raise _exc('java.lang.NullPointerException')
            _set_insets(self.mTypeMaxInsetsMap, int(mask), insets)
            self.mStableInsetsConsumed = False
            return self

        def setVisible(self, mask, visible):
            mask = int(mask)
            bit = _FIRST
            while bit <= _LAST:
                if mask & bit:
                    self.mTypeVisibilityMap[_index_of(bit)] = bool(visible)
                bit <<= 1
            return self

        def setStableInsets(self, insets):
            if insets is None:
                raise _exc('java.lang.NullPointerException')
            _assign_compat_insets(self.mTypeMaxInsetsMap, insets.toRect())
            self.mStableInsetsConsumed = False
            return self

        def setDisplayCutout(self, cutout):
            self.mDisplayCutout = cutout if cutout is not None else DisplayCutout.NO_CUTOUT
            if not self.mDisplayCutout.isEmpty():
                safe = Insets.of(self.mDisplayCutout.getSafeInsets())
                index = _index_of(_DISPLAY_CUTOUT)
                self.mTypeInsetsMap[index] = safe
                self.mTypeMaxInsetsMap[index] = safe
                self.mTypeVisibilityMap[index] = True
            return self

        def setRound(self, is_round):
            self.mIsRound = bool(is_round)
            return self

        def setAlwaysConsumeSystemBars(self, value):
            self.mAlwaysConsumeSystemBars = bool(value)
            return self

        def setSuppressScrimTypes(self, types):
            self.mSuppressScrimTypes = int(types)
            return self

        def build(self):
            return WindowInsets._create(None if self.mSystemInsetsConsumed else self.mTypeInsetsMap,
                                        None if self.mStableInsetsConsumed else self.mTypeMaxInsetsMap, self.mTypeVisibilityMap,
                                        self.mIsRound, self.mAlwaysConsumeSystemBars, self.mSuppressScrimTypes, self.mDisplayCutout,
                                        Type.systemBars(), False)


def _string(insets):
    return 'null' if insets is None else insets.toString()


def _array_hash(values):
    result = 1
    for value in values:
        element = 0 if value is None else (value if isinstance(value, int) else value.hashCode())
        result = _i32(31 * result + element)
    return result


def _cutout_copy_argument(insets):
    if insets.mDisplayCutoutConsumed:
        return None
    if insets.mDisplayCutout is None:
        return DisplayCutout.NO_CUTOUT
    return insets.mDisplayCutout


WindowInsets.CONSUMED = WindowInsets._create(None, None, _compat_visibility_map(None), False, False, 0, None, Type.systemBars(), False)


@java_interface('android.view.View$OnApplyWindowInsetsListener')
class OnApplyWindowInsetsListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onApplyWindowInsets(self, view, insets):
        raise abstract('android.view.WindowInsets android.view.View$OnApplyWindowInsetsListener.onApplyWindowInsets(android.view.View, '
                       'android.view.WindowInsets)')


def from_host(data):
    builder = WindowInsets.Builder()
    for name, mask in (('status_bars', _STATUS_BARS), ('navigation_bars', _NAVIGATION_BARS), ('caption_bar', _CAPTION_BAR),
                       ('ime', _IME), ('system_gestures', _SYSTEM_GESTURES), ('mandatory_system_gestures', _MANDATORY_SYSTEM_GESTURES),
                       ('tappable_element', _TAPPABLE_ELEMENT)):
        value = data.get(name)
        if value is None:
            continue
        insets = Insets.of(*value)
        builder.setInsets(mask, insets)
        if mask != _IME:
            builder.setInsetsIgnoringVisibility(mask, insets)
        builder.setVisible(mask, bool(data.get(name + '_visible', not insets.equals(Insets.NONE) or mask != _IME)))
    cutout = data.get('display_cutout')
    if cutout is not None:
        safe = Insets.of(*cutout['safe_insets'])
        bounds = [Rect(*rect) if rect is not None else None for rect in cutout.get('bounds', (None, None, None, None))]
        builder.setDisplayCutout(DisplayCutout(safe, bounds[0], bounds[1], bounds[2], bounds[3]))
    builder.setRound(bool(data.get('round', False)))
    return builder.build()
