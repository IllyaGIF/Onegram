import collections
import threading

from onegram import jcollections, jvm
from onegram.jvm import JavaObject, java_class

STATE_FOCUSED = 16842908
STATE_WINDOW_FOCUSED = 16842909
STATE_ENABLED = 16842910
STATE_CHECKABLE = 16842911
STATE_CHECKED = 16842912
STATE_SELECTED = 16842913
STATE_PRESSED = 16842919
STATE_ACTIVATED = 16843518
STATE_ACCELERATED = 16843547
STATE_HOVERED = 16843623
STATE_DRAG_CAN_ACCEPT = 16843624
STATE_DRAG_HOVERED = 16843625
_RED = -65536


def _exc(name, message=None):
    return jcollections._exc(name, message)


def int_array(values):
    return jvm.array_type('int')(list(values))


def _length(array):
    if array is None:
        raise _exc('java.lang.NullPointerException', 'Attempt to get length of null array')
    return len(array)


@java_class('android.util.StateSet')
class StateSet(JavaObject):
    VIEW_STATE_WINDOW_FOCUSED = 1
    VIEW_STATE_SELECTED = 1 << 1
    VIEW_STATE_FOCUSED = 1 << 2
    VIEW_STATE_ENABLED = 1 << 3
    VIEW_STATE_PRESSED = 1 << 4
    VIEW_STATE_ACTIVATED = 1 << 5
    VIEW_STATE_ACCELERATED = 1 << 6
    VIEW_STATE_HOVERED = 1 << 7
    VIEW_STATE_DRAG_CAN_ACCEPT = 1 << 8
    VIEW_STATE_DRAG_HOVERED = 1 << 9
    VIEW_STATE_IDS = (STATE_WINDOW_FOCUSED, 1, STATE_SELECTED, 1 << 1, STATE_FOCUSED, 1 << 2, STATE_ENABLED, 1 << 3, STATE_PRESSED, 1 << 4,
                      STATE_ACTIVATED, 1 << 5, STATE_ACCELERATED, 1 << 6, STATE_HOVERED, 1 << 7, STATE_DRAG_CAN_ACCEPT, 1 << 8,
                      STATE_DRAG_HOVERED, 1 << 9)

    def __init__(self):
        pass

    @staticmethod
    def get(mask):
        if mask >= len(_VIEW_STATE_SETS):
            raise _exc('java.lang.IllegalArgumentException', 'Invalid state set mask')
        return _VIEW_STATE_SETS[mask]

    @staticmethod
    def isWildCard(state_set_or_spec):
        return _length(state_set_or_spec) == 0 or state_set_or_spec[0] == 0

    @staticmethod
    def stateSetMatches(state_spec, state_set):
        if state_set is None:
            return state_spec is None or StateSet.isWildCard(state_spec)
        if isinstance(state_set, int):
            return _matches_single(state_spec, state_set)
        set_size = _length(state_set)
        for spec_state in state_spec:
            if spec_state == 0:
                return True
            must_match = spec_state > 0
            if not must_match:
                spec_state = -spec_state
            found = False
            for index in range(set_size):
                state = state_set[index]
                if state == 0:
                    if must_match:
                        return False
                    break
                if state == spec_state:
                    if must_match:
                        found = True
                        break
                    return False
            if must_match and not found:
                return False
        return True

    @staticmethod
    def containsAttribute(state_specs, attribute):
        if state_specs is not None:
            for spec in state_specs:
                if spec is None:
                    break
                for spec_attribute in spec:
                    if spec_attribute == attribute or -spec_attribute == attribute:
                        return True
        return False

    @staticmethod
    def trimStateSet(states, new_size):
        if _length(states) == new_size:
            return states
        if new_size < 0:
            raise _exc('java.lang.NegativeArraySizeException', str(new_size))
        if new_size > len(states):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'src.length=%d srcPos=0 dst.length=%d dstPos=0 length=%d'
                       % (len(states), new_size, new_size))
        return int_array(states[:new_size])

    @staticmethod
    def dump(states):
        return ''.join(_DUMP_NAMES.get(state, '') for state in states)


_DUMP_NAMES = {STATE_WINDOW_FOCUSED: 'W ', STATE_PRESSED: 'P ', STATE_SELECTED: 'S ', STATE_FOCUSED: 'F ', STATE_ENABLED: 'E ',
               STATE_CHECKED: 'C ', STATE_ACTIVATED: 'A ', STATE_HOVERED: 'H '}
_VIEW_DRAWABLE_STATES = (STATE_FOCUSED, STATE_WINDOW_FOCUSED, STATE_ENABLED, STATE_SELECTED, STATE_PRESSED, STATE_ACTIVATED, STATE_ACCELERATED,
                         STATE_HOVERED, STATE_DRAG_CAN_ACCEPT, STATE_DRAG_HOVERED)


def _matches_single(state_spec, state):
    for spec_state in state_spec:
        if spec_state == 0:
            return True
        if spec_state > 0:
            if state != spec_state:
                return False
        elif state == -spec_state:
            return False
    return True


def _view_state_sets():
    ids = StateSet.VIEW_STATE_IDS
    ordered = []
    for view_state in _VIEW_DRAWABLE_STATES:
        for index in range(0, len(ids), 2):
            if ids[index] == view_state:
                ordered.append((view_state, ids[index + 1]))
    sets = []
    for mask in range(1 << (len(ids) // 2)):
        sets.append(int_array(state for state, bit in ordered if mask & bit))
    return tuple(sets)


_VIEW_STATE_SETS = _view_state_sets()
StateSet.WILD_CARD = int_array(())
StateSet.NOTHING = int_array((0,))


@java_class('android.content.res.ConstantState')
class ConstantState(JavaObject):
    def getChangingConfigurations(self):
        raise _exc('java.lang.AbstractMethodError', 'abstract method "int android.content.res.ConstantState.getChangingConfigurations()"')

    def newInstance(self, *arguments):
        if len(arguments) == 2:
            return self.newInstance(arguments[0])
        if len(arguments) == 1:
            return self.newInstance()
        raise _exc('java.lang.AbstractMethodError', 'abstract method "java.lang.Object android.content.res.ConstantState.newInstance()"')


@java_class('android.content.res.ComplexColor')
class ComplexColor(JavaObject):
    def __init__(self):
        self._base_changing_configurations = 0

    def isStateful(self):
        return False

    def setBaseChangingConfigurations(self, configurations):
        self._base_changing_configurations = configurations

    def getChangingConfigurations(self):
        return self._base_changing_configurations


def _deep_string(arrays):
    if arrays is None:
        return 'null'
    return '[' + ', '.join(_int_array_string(array) for array in arrays) + ']'


def _int_array_string(array):
    if array is None:
        return 'null'
    return '[' + ', '.join(str(int(value)) for value in array) + ']'


class _ColorStateListFactory(ConstantState):
    def __init__(self, source):
        self.mSrc = source

    def getChangingConfigurations(self):
        return self.mSrc.mChangingConfigurations

    def newInstance(self, *arguments):
        if len(arguments) == 2:
            return self.mSrc.obtainForTheme(arguments[1])
        if len(arguments) == 1:
            return self.mSrc.obtainForTheme(None)
        return self.mSrc


_cache_lock = threading.Lock()
_cache = collections.OrderedDict()


@java_class('android.content.res.ColorStateList')
class ColorStateList(ComplexColor):
    DEFAULT_COLOR = _RED

    def __init__(self, states, colors):
        ComplexColor.__init__(self)
        self.mFactory = None
        self.mThemeAttrs = None
        self.mChangingConfigurations = 0
        self.mStateSpecs = states
        self.mColors = colors
        self.mDefaultColor = _RED
        self.mIsOpaque = False
        self._on_colors_changed()

    @staticmethod
    def valueOf(color):
        color = jcollections._int32(int(color))
        with _cache_lock:
            cached = _cache.get(color)
            if cached is not None:
                _cache.move_to_end(color)
                return cached
            state_list = ColorStateList(jvm.array_type('[I')([int_array(())]), int_array((color,)))
            _cache[color] = state_list
            if len(_cache) > 256:
                _cache.popitem(last=False)
            return state_list

    def withAlpha(self, alpha):
        colors = int_array(jcollections._int32((color & 0xFFFFFF) | (int(alpha) << 24)) for color in self.mColors)
        return ColorStateList(self.mStateSpecs, colors)

    def canApplyTheme(self):
        return self.mThemeAttrs is not None

    def obtainForTheme(self, theme):
        return self

    def getChangingConfigurations(self):
        return ComplexColor.getChangingConfigurations(self) | self.mChangingConfigurations

    def isStateful(self):
        return _length(self.mStateSpecs) >= 1 and _length(self.mStateSpecs[0]) > 0

    def hasFocusStateSpecified(self):
        return StateSet.containsAttribute(self.mStateSpecs, STATE_FOCUSED)

    def isOpaque(self):
        return self.mIsOpaque

    def getColorForState(self, state_set, default_color):
        for index in range(_length(self.mStateSpecs)):
            if StateSet.stateSetMatches(self.mStateSpecs[index], state_set):
                return self.mColors[index]
        return default_color

    def getDefaultColor(self):
        return self.mDefaultColor

    def getStates(self):
        return self.mStateSpecs

    def getColors(self):
        return self.mColors

    def hasState(self, state):
        inverted = ~int(state)
        for states in self.mStateSpecs:
            for value in states:
                if value == state or value == inverted:
                    return True
        return False

    def toString(self):
        return 'ColorStateList{mThemeAttrs=%smChangingConfigurations=%dmStateSpecs=%smColors=%smDefaultColor=%d}' % (
            _deep_string(self.mThemeAttrs), self.mChangingConfigurations, _deep_string(self.mStateSpecs), _int_array_string(self.mColors),
            self.mDefaultColor)

    def _on_colors_changed(self):
        default_color = _RED
        opaque = True
        states, colors = self.mStateSpecs, self.mColors
        count = _length(states)
        if count > 0:
            default_color = colors[0]
            for index in range(count - 1, 0, -1):
                if _length(states[index]) == 0:
                    default_color = colors[index]
                    break
            for index in range(count):
                if (colors[index] >> 24) & 0xff != 0xFF:
                    opaque = False
                    break
        self.mDefaultColor = default_color
        self.mIsOpaque = opaque

    def getConstantState(self):
        if self.mFactory is None:
            self.mFactory = _ColorStateListFactory(self)
        return self.mFactory

    def describeContents(self):
        return 0
