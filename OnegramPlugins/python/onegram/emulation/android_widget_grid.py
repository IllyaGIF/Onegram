import math
import types

from onegram import jcollections
from onegram.emulation.android_util import Log, LogPrinter, Printer, TypedValue
from onegram.emulation.android_view import (Gravity, LayoutParams as ViewGroupLayoutParams, MarginLayoutParams, MeasureSpec,
                                            View, ViewGroup)
from onegram.emulation.android_util_xml import AttributeSet
from onegram.jvm import JavaObject, float32, java_class, signature, variants

HORIZONTAL = 0
VERTICAL = 1
UNDEFINED = -2147483648
ALIGN_BOUNDS = 0
ALIGN_MARGINS = 1

MAX_SIZE = 100000
DEFAULT_CONTAINER_MARGIN = 0
UNINITIALIZED_HASH = 0

DEFAULT_ORIENTATION = HORIZONTAL
DEFAULT_COUNT = UNDEFINED
DEFAULT_USE_DEFAULT_MARGINS = False
DEFAULT_ORDER_PRESERVED = True
DEFAULT_ALIGNMENT_MODE = ALIGN_MARGINS

INFLEXIBLE = 0
CAN_STRETCH = 2

_NEW = 0
_PENDING = 1
_COMPLETE = 2

_ANDROID_NAMESPACE = 'http://schemas.android.com/apk/res/android'

_GRAVITY_FLAGS = {
    'top': 0x30, 'bottom': 0x50, 'left': 0x03, 'right': 0x05,
    'center_vertical': 0x10, 'fill_vertical': 0x70, 'center_horizontal': 0x01,
    'fill_horizontal': 0x07, 'center': 0x11, 'fill': 0x77,
    'clip_vertical': 0x80, 'clip_horizontal': 0x08,
    'start': 0x00800003, 'end': 0x00800005,
}


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _handle_invalid_params(message):
    raise _exc('java.lang.IllegalArgumentException', message + '. ')


def _f32(value):
    return float32(value)


def _int32(value):
    value = int(value) & 0xffffffff
    return value - 0x100000000 if value >= 0x80000000 else value


def _dp(value):
    from onegram.emulation.android_content import Resources
    metrics = Resources.getSystem().getDisplayMetrics()
    return int(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value, metrics))


def _promote(target, source):
    for name, value in source.__dict__.items():
        if name in ('__dict__', '__weakref__', '__doc__', '__module__', '__qualname__'):
            continue
        if name in target.__dict__:
            continue
        setattr(target, name, value)
    return target


def _specialize_type(type_name, java_name):
    if not isinstance(type_name, str):
        return type_name
    return type_name.replace('android.widget.GridLayout', java_name).replace('androidx.gridlayout.widget.GridLayout', java_name)


def _specialize_function(function, java_name, memo=None):
    if memo is None:
        memo = {}
    existing = memo.get(id(function))
    if existing is not None:
        return existing
    clone = types.FunctionType(function.__code__, function.__globals__, function.__name__,
                              function.__defaults__, function.__closure__)
    memo[id(function)] = clone
    clone.__kwdefaults__ = function.__kwdefaults__
    clone.__annotations__ = function.__annotations__
    java_name_value = function.__dict__.get('__java_name__')
    if java_name_value is not None:
        clone.__java_name__ = java_name_value
    java_signature = function.__dict__.get('__java_signature__')
    if java_signature is not None:
        parameters, returns = java_signature
        clone.__java_signature__ = (tuple(_specialize_type(parameter, java_name) for parameter in parameters),
                                    _specialize_type(returns, java_name))
    java_variants = function.__dict__.get('__java_variants__')
    if java_variants is not None:
        clone.__java_variants__ = [_specialize_function(variant, java_name, memo) for variant in java_variants]
    return clone


def _specialize_class(cls, java_name):
    settings = []
    memo = {}
    for name, value in list(cls.__dict__.items()):
        if isinstance(value, staticmethod):
            function = _specialize_function(value.__func__, java_name, memo)
            settings.append((name, staticmethod(function)))
        elif isinstance(value, classmethod):
            function = _specialize_function(value.__func__, java_name, memo)
            settings.append((name, classmethod(function)))
        elif isinstance(value, types.FunctionType) and ('__java_signature__' in value.__dict__ or
                                                        '__java_variants__' in value.__dict__):
            settings.append((name, _specialize_function(value, java_name, memo)))
    for name, value in settings:
        setattr(cls, name, value)
    return cls


def _can_stretch(flexibility):
    return (flexibility & CAN_STRETCH) != 0


def _max2(values, value_if_empty):
    result = value_if_empty
    for value in values:
        result = max(result, value)
    return result


class _Interval(object):
    __slots__ = ('min', 'max')

    def __init__(self, minimum, maximum):
        self.min = int(minimum)
        self.max = int(maximum)

    def size(self):
        return self.max - self.min

    def inverse(self):
        return _Interval(self.max, self.min)

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(self) is not type(other):
            return False
        return self.min == other.min and self.max == other.max

    def hashCode(self):
        return (self.min * 31 + self.max) & 0x7fffffff

    def toString(self):
        return '[' + str(self.min) + ', ' + str(self.max) + ']'

    __eq__ = equals
    __hash__ = hashCode
    __repr__ = toString
    __str__ = toString


class _MutableInt(object):
    __slots__ = ('value',)

    def __init__(self, value=UNDEFINED):
        self.value = int(value)

    def reset(self):
        self.value = UNDEFINED

    def toString(self):
        return str(self.value)

    __repr__ = toString
    __str__ = toString


class _Arc(object):
    __slots__ = ('span', 'value', 'valid')

    def __init__(self, span, value):
        self.span = span
        self.value = value
        self.valid = True

    def toString(self):
        return self.span.toString() + ' ' + ('+>' if not self.valid else '->') + ' ' + self.value.toString()

    __repr__ = toString
    __str__ = toString


class _Assoc(object):
    def __init__(self):
        self.entries = []

    def put(self, key, value):
        self.entries.append((key, value))

    def pack(self):
        return _PackedMap([key for key, _ in self.entries], [value for _, value in self.entries])


class _PackedMap(object):
    def __init__(self, keys, values):
        index = []
        key_to_index = {}
        for key in keys:
            position = key_to_index.get(key)
            if position is None:
                position = len(key_to_index)
                key_to_index[key] = position
            index.append(position)
        self.index = index
        self.keys = [None] * len(key_to_index)
        self.values = [None] * len(key_to_index)
        for position, key in enumerate(keys):
            self.keys[index[position]] = key
            self.values[index[position]] = values[position]

    def getValue(self, position):
        return self.values[self.index[position]]


class _Bounds(object):
    def __init__(self):
        self.before = UNDEFINED
        self.after = UNDEFINED
        self.flexibility = CAN_STRETCH
        self.reset()

    def reset(self):
        self.before = UNDEFINED
        self.after = UNDEFINED
        self.flexibility = CAN_STRETCH

    def include(self, before, after):
        self.before = max(self.before, before)
        self.after = max(self.after, after)

    def size(self, minimum):
        if not minimum and _can_stretch(self.flexibility):
            return MAX_SIZE
        return _int32(self.before + self.after)

    def getOffset(self, layout, child, alignment, size, horizontal):
        return _int32(self.before - alignment.getAlignmentValue(child, size, 0))

    def include_view(self, layout, child, spec, axis, size):
        self.flexibility &= spec.getFlexibility()
        alignment = spec.getAbsoluteAlignment(axis.horizontal)
        before = alignment.getAlignmentValue(child, size, 0)
        self.include(before, _int32(size - before))

    def toString(self):
        return 'Bounds{before=' + str(self.before) + ', after=' + str(self.after) + '}'

    __repr__ = toString
    __str__ = toString


class _BaselineBounds(_Bounds):
    def reset(self):
        _Bounds.reset(self)
        self.max_size = UNDEFINED

    def include(self, before, after):
        _Bounds.include(self, before, after)
        self.max_size = max(self.max_size, _int32(before + after))

    def size(self, minimum):
        return max(_Bounds.size(self, minimum), self.max_size)

    def getOffset(self, layout, child, alignment, size, horizontal):
        return max(0, _int32(_Bounds.getOffset(self, layout, child, alignment, size, horizontal)))


class _GridAlignment(JavaObject):
    def getGravityOffset(self, view, cell_delta):
        raise _exc('java.lang.AbstractMethodError', 'int android.widget.GridLayout$Alignment.getGravityOffset(android.view.View, int)')

    def getAlignmentValue(self, view, view_size, mode):
        raise _exc('java.lang.AbstractMethodError', 'int android.widget.GridLayout$Alignment.getAlignmentValue(android.view.View, int, int)')

    def getSizeInCell(self, view, view_size, cell_size):
        return view_size

    def getBounds(self):
        return _Bounds()

    def getDebugString(self):
        return 'UNDEFINED'


class _LeadingAlignment(_GridAlignment):
    def getGravityOffset(self, view, cell_delta):
        return 0

    def getAlignmentValue(self, view, view_size, mode):
        return 0

    def getDebugString(self):
        return 'LEADING'


class _TrailingAlignment(_GridAlignment):
    def getGravityOffset(self, view, cell_delta):
        return cell_delta

    def getAlignmentValue(self, view, view_size, mode):
        return view_size

    def getDebugString(self):
        return 'TRAILING'


class _UndefinedAlignment(_GridAlignment):
    def getGravityOffset(self, view, cell_delta):
        return UNDEFINED

    def getAlignmentValue(self, view, view_size, mode):
        return UNDEFINED

    def getDebugString(self):
        return 'UNDEFINED'


class _SwitchingAlignment(_GridAlignment):
    def __init__(self, ltr, rtl):
        self.ltr = ltr
        self.rtl = rtl

    def getGravityOffset(self, view, cell_delta):
        alignment = self.rtl if view.isLayoutRtl() else self.ltr
        return alignment.getGravityOffset(view, cell_delta)

    def getAlignmentValue(self, view, view_size, mode):
        alignment = self.rtl if view.isLayoutRtl() else self.ltr
        return alignment.getAlignmentValue(view, view_size, mode)

    def getSizeInCell(self, view, view_size, cell_size):
        alignment = self.rtl if view.isLayoutRtl() else self.ltr
        return alignment.getSizeInCell(view, view_size, cell_size)

    def getDebugString(self):
        return 'SWITCHING[L:' + self.ltr.getDebugString() + ', R:' + self.rtl.getDebugString() + ']'


class _CenterAlignment(_GridAlignment):
    def getGravityOffset(self, view, cell_delta):
        return cell_delta >> 1

    def getAlignmentValue(self, view, view_size, mode):
        return view_size >> 1

    def getDebugString(self):
        return 'CENTER'


class _BaselineAlignment(_GridAlignment):
    def getGravityOffset(self, view, cell_delta):
        return 0

    def getAlignmentValue(self, view, view_size, mode):
        if view.getVisibility() == View.GONE:
            return 0
        baseline = view.getBaseline()
        return UNDEFINED if baseline == -1 else baseline

    def getBounds(self):
        return _BaselineBounds()

    def getDebugString(self):
        return 'BASELINE'


class _FillAlignment(_GridAlignment):
    def getGravityOffset(self, view, cell_delta):
        return 0

    def getAlignmentValue(self, view, view_size, mode):
        return UNDEFINED

    def getSizeInCell(self, view, view_size, cell_size):
        return cell_size

    def getDebugString(self):
        return 'FILL'


def _alignment_implementation(alignment_class, name, implementation):
    attributes = {}
    for key, value in implementation.__dict__.items():
        if key in ('__dict__', '__weakref__', '__doc__', '__module__', '__qualname__'):
            continue
        attributes[key] = value
    return type(name, (alignment_class,), attributes)


def _make_alignment_set(alignment_class):
    undefined = _alignment_implementation(alignment_class, '_UndefinedAlignment', _UndefinedAlignment)()
    leading = _alignment_implementation(alignment_class, '_LeadingAlignment', _LeadingAlignment)()
    trailing = _alignment_implementation(alignment_class, '_TrailingAlignment', _TrailingAlignment)()
    center = _alignment_implementation(alignment_class, '_CenterAlignment', _CenterAlignment)()
    baseline = _alignment_implementation(alignment_class, '_BaselineAlignment', _BaselineAlignment)()
    fill = _alignment_implementation(alignment_class, '_FillAlignment', _FillAlignment)()
    switching = _alignment_implementation(alignment_class, '_SwitchingAlignment', _SwitchingAlignment)
    left = switching(leading, trailing)
    right = switching(trailing, leading)
    values = {
        'UNDEFINED_ALIGNMENT': undefined,
        'LEADING': leading,
        'TRAILING': trailing,
        'TOP': leading,
        'BOTTOM': trailing,
        'START': leading,
        'END': trailing,
        'LEFT': left,
        'RIGHT': right,
        'CENTER': center,
        'BASELINE': baseline,
        'FILL': fill,
    }
    for name, value in values.items():
        setattr(alignment_class, name, value)
    return values


def _alignment_from_gravity(owner, gravity, horizontal):
    mask = Gravity.HORIZONTAL_GRAVITY_MASK if horizontal else Gravity.VERTICAL_GRAVITY_MASK
    shift = Gravity.AXIS_X_SHIFT if horizontal else Gravity.AXIS_Y_SHIFT
    flags = (int(gravity) & mask) >> shift
    if flags == (Gravity.AXIS_SPECIFIED | Gravity.AXIS_PULL_BEFORE):
        return owner.LEFT if horizontal else owner.TOP
    if flags == (Gravity.AXIS_SPECIFIED | Gravity.AXIS_PULL_AFTER):
        return owner.RIGHT if horizontal else owner.BOTTOM
    if flags == (Gravity.AXIS_SPECIFIED | Gravity.AXIS_PULL_BEFORE | Gravity.AXIS_PULL_AFTER):
        return owner.FILL
    if flags == Gravity.AXIS_SPECIFIED:
        return owner.CENTER
    if flags == (Gravity.AXIS_SPECIFIED | Gravity.AXIS_PULL_BEFORE | Gravity.RELATIVE_LAYOUT_DIRECTION):
        return owner.START
    if flags == (Gravity.AXIS_SPECIFIED | Gravity.AXIS_PULL_AFTER | Gravity.RELATIVE_LAYOUT_DIRECTION):
        return owner.END
    return owner.UNDEFINED_ALIGNMENT


def _parse_gravity(value):
    if value is None:
        return 0
    text = value.strip()
    try:
        return int(text, 0)
    except ValueError:
        result = 0
        for name in text.split('|'):
            result |= _GRAVITY_FLAGS[name.strip()]
        return result


def _attribute(attrs, name):
    value = attrs.getAttributeValue(_ANDROID_NAMESPACE, name)
    return None if value is None else str(value)


def _dimension(context, value):
    if value in ('match_parent', 'fill_parent', '-1'):
        return ViewGroupLayoutParams.MATCH_PARENT
    if value in ('wrap_content', '-2'):
        return ViewGroupLayoutParams.WRAP_CONTENT
    metrics = context.getResources().getDisplayMetrics()
    for suffix, unit in (('dip', TypedValue.COMPLEX_UNIT_DIP), ('dp', TypedValue.COMPLEX_UNIT_DIP),
                         ('sp', TypedValue.COMPLEX_UNIT_SP), ('px', TypedValue.COMPLEX_UNIT_PX),
                         ('pt', TypedValue.COMPLEX_UNIT_PT), ('in', TypedValue.COMPLEX_UNIT_IN),
                         ('mm', TypedValue.COMPLEX_UNIT_MM)):
        if value.endswith(suffix):
            return int(TypedValue.applyDimension(unit, float(value[:-len(suffix)]), metrics))
    return int(value)


class _GridSpec(JavaObject):
    DEFAULT_WEIGHT = 0

    def __init__(self, start_defined, span, alignment, weight):
        self.startDefined = bool(start_defined)
        self.span = span
        self.alignment = alignment
        self.weight = _f32(weight)

    def getAbsoluteAlignment(self, horizontal):
        owner = type(self)._owner
        if self.alignment is not owner.UNDEFINED_ALIGNMENT:
            return self.alignment
        if self.weight == 0.0:
            return owner.START if horizontal else owner.BASELINE
        return owner.FILL

    def copyWriteSpan(self, span):
        return type(self)(self.startDefined, span, self.alignment, self.weight)

    def copyWriteAlignment(self, alignment):
        return type(self)(self.startDefined, self.span, alignment, self.weight)

    def getFlexibility(self):
        owner = type(self)._owner
        return INFLEXIBLE if self.alignment is owner.UNDEFINED_ALIGNMENT and self.weight == 0.0 else CAN_STRETCH

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(self) is not type(other):
            return False
        return self.alignment.equals(other.alignment) and self.span.equals(other.span)

    def hashCode(self):
        return (self.span.hashCode() * 31 + self.alignment.hashCode()) & 0x7fffffff

    __eq__ = equals
    __hash__ = hashCode


class _GridLayoutParams(MarginLayoutParams):
    DEFAULT_WIDTH = ViewGroupLayoutParams.WRAP_CONTENT
    DEFAULT_HEIGHT = ViewGroupLayoutParams.WRAP_CONTENT
    DEFAULT_MARGIN = UNDEFINED

    _spec_class = None
    _owner = None

    def __init__(self, *arguments):
        self.rowSpec = None
        self.columnSpec = None
        if len(arguments) == 0:
            self._assign(self.DEFAULT_WIDTH, self.DEFAULT_HEIGHT, self.DEFAULT_MARGIN, self.DEFAULT_MARGIN,
                         self.DEFAULT_MARGIN, self.DEFAULT_MARGIN, self._undefined(), self._undefined())
            return
        if len(arguments) == 1:
            source = arguments[0]
            if isinstance(source, _GridLayoutParams):
                MarginLayoutParams.__init__(self, source)
                self.rowSpec = source.rowSpec
                self.columnSpec = source.columnSpec
                return
            if isinstance(source, MarginLayoutParams):
                MarginLayoutParams.__init__(self, source)
                self.rowSpec = self._undefined()
                self.columnSpec = self._undefined()
                return
            if isinstance(source, ViewGroupLayoutParams):
                MarginLayoutParams.__init__(self, source.width, source.height)
                self.rowSpec = self._undefined()
                self.columnSpec = self._undefined()
                return
            raise _exc('java.lang.IllegalArgumentException', 'Unsupported layout parameters: ' + type(source).__name__)
        if len(arguments) == 2:
            first, second = arguments
            if isinstance(first, _GridSpec) and isinstance(second, _GridSpec):
                self._assign(self.DEFAULT_WIDTH, self.DEFAULT_HEIGHT, self.DEFAULT_MARGIN, self.DEFAULT_MARGIN,
                             self.DEFAULT_MARGIN, self.DEFAULT_MARGIN, first, second)
                return
            self._assign_from_attributes(first, second)
            return
        raise _exc('java.lang.IllegalArgumentException', 'Unsupported GridLayout.LayoutParams arguments')

    def _undefined(self):
        return type(self)._spec_class.UNDEFINED

    def _assign(self, width, height, left, top, right, bottom, row_spec, column_spec):
        MarginLayoutParams.__init__(self, width, height)
        self.setMargins(left, top, right, bottom)
        self.rowSpec = row_spec
        self.columnSpec = column_spec

    def _assign_from_attributes(self, context, attrs):
        MarginLayoutParams.__init__(self, self.DEFAULT_WIDTH, self.DEFAULT_HEIGHT)
        self.rowSpec = self._undefined()
        self.columnSpec = self._undefined()
        margin = self.DEFAULT_MARGIN
        if attrs is not None:
            raw_margin = _attribute(attrs, 'layout_margin')
            if raw_margin is not None:
                margin = _dimension(context, raw_margin)
            values = []
            for name in ('layout_marginLeft', 'layout_marginTop', 'layout_marginRight', 'layout_marginBottom'):
                raw = _attribute(attrs, name)
                values.append(margin if raw is None else _dimension(context, raw))
            self.setMargins(*values)
            width = _attribute(attrs, 'layout_width')
            height = _attribute(attrs, 'layout_height')
            if width is not None:
                self.width = _dimension(context, width)
            if height is not None:
                self.height = _dimension(context, height)
            self.setGravity(_parse_gravity(_attribute(attrs, 'layout_gravity')))
            self._apply_attributes(attrs)
        else:
            self.setMargins(margin, margin, margin, margin)

    def _apply_attributes(self, attrs):
        column = attrs.getAttributeIntValue(_ANDROID_NAMESPACE, 'layout_column', UNDEFINED)
        column_span = attrs.getAttributeIntValue(_ANDROID_NAMESPACE, 'layout_columnSpan', 1)
        column_weight = attrs.getAttributeFloatValue(_ANDROID_NAMESPACE, 'layout_columnWeight', 0.0)
        row = attrs.getAttributeIntValue(_ANDROID_NAMESPACE, 'layout_row', UNDEFINED)
        row_span = attrs.getAttributeIntValue(_ANDROID_NAMESPACE, 'layout_rowSpan', 1)
        row_weight = attrs.getAttributeFloatValue(_ANDROID_NAMESPACE, 'layout_rowWeight', 0.0)
        spec_class = type(self)._spec_class
        self.columnSpec = spec_class._create(column, column_span, self.columnSpec.alignment, column_weight)
        self.rowSpec = spec_class._create(row, row_span, self.rowSpec.alignment, row_weight)

    def setGravity(self, gravity):
        owner = type(self)._owner
        self.rowSpec = self.rowSpec.copyWriteAlignment(_alignment_from_gravity(owner, gravity, False))
        self.columnSpec = self.columnSpec.copyWriteAlignment(_alignment_from_gravity(owner, gravity, True))

    def setBaseAttributes(self, attributes, width_attribute, height_attribute):
        self.width = attributes.getLayoutDimension(width_attribute, self.DEFAULT_WIDTH)
        self.height = attributes.getLayoutDimension(height_attribute, self.DEFAULT_HEIGHT)

    def _set_row_spec_span(self, span):
        self.rowSpec = self.rowSpec.copyWriteSpan(span)

    def _set_column_spec_span(self, span):
        self.columnSpec = self.columnSpec.copyWriteSpan(span)

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(self) is not type(other):
            return False
        return self.columnSpec.equals(other.columnSpec) and self.rowSpec.equals(other.rowSpec)

    def hashCode(self):
        return (self.rowSpec.hashCode() * 31 + self.columnSpec.hashCode()) & 0x7fffffff

    __eq__ = equals
    __hash__ = hashCode

    def toString(self):
        return ('LayoutParams{width=' + ViewGroupLayoutParams.sizeToString(self.width) +
                ', height=' + ViewGroupLayoutParams.sizeToString(self.height) +
                ', rowSpec=' + str(self.rowSpec) + ', columnSpec=' + str(self.columnSpec) + '}')

    __repr__ = toString
    __str__ = toString


class _Axis(object):
    def __init__(self, layout, horizontal):
        self.parent = layout
        self.horizontal = bool(horizontal)
        self.definedCount = UNDEFINED
        self.maxIndex = UNDEFINED
        self.groupBounds = None
        self.groupBoundsValid = False
        self.forwardLinks = None
        self.forwardLinksValid = False
        self.backwardLinks = None
        self.backwardLinksValid = False
        self.leadingMargins = None
        self.leadingMarginsValid = False
        self.trailingMargins = None
        self.trailingMarginsValid = False
        self.arcs = None
        self.arcsValid = False
        self.locations = None
        self.locationsValid = False
        self.has_weights_value = False
        self.hasWeightsValid = False
        self.deltas = None
        self.orderPreserved = DEFAULT_ORDER_PRESERVED
        self.parentMin = _MutableInt(0)
        self.parentMax = _MutableInt(-MAX_SIZE)

    def _children(self):
        layout = self.parent
        return [layout.getChildAt(index) for index in range(layout.getChildCount())]

    def calculateMaxIndex(self):
        result = -1
        for child in self._children():
            spec = self.parent._layout_params(child).columnSpec if self.horizontal else self.parent._layout_params(child).rowSpec
            span = spec.span
            result = max(result, span.min)
            result = max(result, span.max)
            result = max(result, span.size())
        return UNDEFINED if result == -1 else result

    def getMaxIndex(self):
        if self.maxIndex == UNDEFINED:
            self.maxIndex = max(0, self.calculateMaxIndex())
        return self.maxIndex

    def getCount(self):
        return max(self.definedCount, self.getMaxIndex())

    def setCount(self, count):
        count = int(count)
        if count != UNDEFINED and count < self.getMaxIndex():
            _handle_invalid_params(('column' if self.horizontal else 'row') +
                                   'Count must be greater than or equal to the maximum of all grid indices ' +
                                   '(and spans) defined in the LayoutParams of each child')
        self.definedCount = count

    def isOrderPreserved(self):
        return self.orderPreserved

    def setOrderPreserved(self, order_preserved):
        self.orderPreserved = bool(order_preserved)
        self.invalidateStructure()

    def createGroupBounds(self):
        assoc = _Assoc()
        for child in self._children():
            spec = self.parent._layout_params(child).columnSpec if self.horizontal else self.parent._layout_params(child).rowSpec
            assoc.put(spec, spec.getAbsoluteAlignment(self.horizontal).getBounds())
        return assoc.pack()

    def computeGroupBounds(self):
        values = self.groupBounds.values
        for value in values:
            value.reset()
        for index, child in enumerate(self._children()):
            spec = self.parent._layout_params(child).columnSpec if self.horizontal else self.parent._layout_params(child).rowSpec
            size = self.parent._measurement_including_margin(child, self.horizontal) + (0 if spec.weight == 0 else self.getDeltas()[index])
            self.groupBounds.getValue(index).include_view(self.parent, child, spec, self, size)

    def getGroupBounds(self):
        if self.groupBounds is None:
            self.groupBounds = self.createGroupBounds()
        if not self.groupBoundsValid:
            self.computeGroupBounds()
            self.groupBoundsValid = True
        return self.groupBounds

    def createLinks(self, minimum):
        result = _Assoc()
        for key in self.getGroupBounds().keys:
            result.put(key.span if minimum else key.span.inverse(), _MutableInt())
        return result.pack()

    def computeLinks(self, links, minimum):
        for value in links.values:
            value.reset()
        bounds = self.getGroupBounds().values
        for index, bound in enumerate(bounds):
            size = bound.size(minimum)
            holder = links.getValue(index)
            holder.value = max(holder.value, size if minimum else -size)

    def getForwardLinks(self):
        if self.forwardLinks is None:
            self.forwardLinks = self.createLinks(True)
        if not self.forwardLinksValid:
            self.computeLinks(self.forwardLinks, True)
            self.forwardLinksValid = True
        return self.forwardLinks

    def getBackwardLinks(self):
        if self.backwardLinks is None:
            self.backwardLinks = self.createLinks(False)
        if not self.backwardLinksValid:
            self.computeLinks(self.backwardLinks, False)
            self.backwardLinksValid = True
        return self.backwardLinks

    def include(self, arcs, key, size, ignore_if_already_present):
        if key.size() == 0:
            return
        if ignore_if_already_present:
            for arc in arcs:
                if arc.span.equals(key):
                    return
        arcs.append(_Arc(key, size))

    def groupArcsByFirstVertex(self, arcs):
        count = self.getCount() + 1
        result = [[] for _ in range(count)]
        for arc in arcs:
            result[arc.span.min].append(arc)
        return result

    def topologicalSort(self, arcs):
        result = [None] * len(arcs)
        cursor = [len(result) - 1]
        arcs_by_vertex = self.groupArcsByFirstVertex(arcs)
        visited = [_NEW] * (self.getCount() + 1)

        def walk(location):
            state = visited[location]
            if state == _NEW:
                visited[location] = _PENDING
                for arc in arcs_by_vertex[location]:
                    walk(arc.span.max)
                    result[cursor[0]] = arc
                    cursor[0] -= 1
                visited[location] = _COMPLETE

        for location in range(len(arcs_by_vertex)):
            walk(location)
        return result

    def addComponentSizes(self, result, links):
        for index, key in enumerate(links.keys):
            self.include(result, key, links.values[index], False)

    def createArcs(self):
        minimums = []
        maximums = []
        self.addComponentSizes(minimums, self.getForwardLinks())
        self.addComponentSizes(maximums, self.getBackwardLinks())
        if self.orderPreserved:
            for index in range(self.getCount()):
                self.include(minimums, _Interval(index, index + 1), _MutableInt(0), True)
        count = self.getCount()
        self.include(minimums, _Interval(0, count), self.parentMin, False)
        self.include(maximums, _Interval(count, 0), self.parentMax, False)
        return self.topologicalSort(minimums) + self.topologicalSort(maximums)

    def computeArcs(self):
        self.getForwardLinks()
        self.getBackwardLinks()

    def getArcs(self):
        if self.arcs is None:
            self.arcs = self.createArcs()
        if not self.arcsValid:
            self.computeArcs()
            self.arcsValid = True
        return self.arcs

    def relax(self, locations, entry):
        if not entry.valid:
            return False
        span = entry.span
        candidate = locations[span.min] + entry.value.value
        if candidate > locations[span.max]:
            locations[span.max] = candidate
            return True
        return False

    def init(self, locations):
        for index in range(len(locations)):
            locations[index] = 0

    def arcsToString(self, arcs):
        variable = 'x' if self.horizontal else 'y'
        result = []
        for arc in arcs:
            source = arc.span.min
            destination = arc.span.max
            value = arc.value.value
            if source < destination:
                result.append(variable + str(destination) + '-' + variable + str(source) + '>=' + str(value))
            else:
                result.append(variable + str(source) + '-' + variable + str(destination) + '<=' + str(-value))
        return ', '.join(result)

    def logError(self, axis_name, arcs, culprits0):
        culprits = []
        removed = []
        for index, arc in enumerate(arcs):
            if culprits0[index]:
                culprits.append(arc)
            if not arc.valid:
                removed.append(arc)
        self.parent.getPrinter().println(axis_name + ' constraints: ' + self.arcsToString(culprits) +
                                         ' are inconsistent; permanently removing: ' + self.arcsToString(removed) + '. ')

    def solve(self, arcs, locations, modify_on_error=True):
        axis_name = 'horizontal' if self.horizontal else 'vertical'
        count = self.getCount() + 1
        original_culprits = None
        for pass_index in range(len(arcs)):
            self.init(locations)
            for _ in range(count):
                changed = False
                for arc in arcs:
                    changed = self.relax(locations, arc) or changed
                if not changed:
                    if original_culprits is not None:
                        self.logError(axis_name, arcs, original_culprits)
                    return True
            if not modify_on_error:
                return False
            culprits = [False] * len(arcs)
            for _ in range(count):
                for index, arc in enumerate(arcs):
                    culprits[index] = self.relax(locations, arc) or culprits[index]
            if pass_index == 0:
                original_culprits = culprits
            for index, arc in enumerate(arcs):
                if culprits[index]:
                    if arc.span.min < arc.span.max:
                        continue
                    arc.valid = False
                    break
        return True

    def computeMargins(self, leading):
        margins = self.leadingMargins if leading else self.trailingMargins
        for child in self._children():
            if child.getVisibility() == View.GONE:
                continue
            spec = self.parent._layout_params(child).columnSpec if self.horizontal else self.parent._layout_params(child).rowSpec
            span = spec.span
            index = span.min if leading else span.max
            margins[index] = max(margins[index], self.parent._get_margin1(child, self.horizontal, leading))

    def getLeadingMargins(self):
        if self.leadingMargins is None:
            self.leadingMargins = [0] * (self.getCount() + 1)
        if not self.leadingMarginsValid:
            self.computeMargins(True)
            self.leadingMarginsValid = True
        return self.leadingMargins

    def getTrailingMargins(self):
        if self.trailingMargins is None:
            self.trailingMargins = [0] * (self.getCount() + 1)
        if not self.trailingMarginsValid:
            self.computeMargins(False)
            self.trailingMarginsValid = True
        return self.trailingMargins

    def computeHasWeights(self):
        for child in self._children():
            if child.getVisibility() == View.GONE:
                continue
            spec = self.parent._layout_params(child).columnSpec if self.horizontal else self.parent._layout_params(child).rowSpec
            if spec.weight != 0:
                return True
        return False

    def hasWeights(self):
        if not self.hasWeightsValid:
            self.has_weights_value = self.computeHasWeights()
            self.hasWeightsValid = True
        return self.has_weights_value

    def getDeltas(self):
        if self.deltas is None:
            self.deltas = [0] * self.parent.getChildCount()
        return self.deltas

    def shareOutDelta(self, total_delta, total_weight):
        for index in range(len(self.deltas)):
            self.deltas[index] = 0
        for index, child in enumerate(self._children()):
            if child.getVisibility() == View.GONE:
                continue
            spec = self.parent._layout_params(child).columnSpec if self.horizontal else self.parent._layout_params(child).rowSpec
            weight = spec.weight
            if weight != 0:
                delta = int(math.floor(weight * total_delta / total_weight + 0.5))
                self.deltas[index] = delta
                total_delta -= delta
                total_weight -= weight

    def solveAndDistributeSpace(self, locations):
        for index in range(len(self.getDeltas())):
            self.deltas[index] = 0
        self.solve(self.getArcs(), locations)
        delta_max = self.parentMin.value * self.parent.getChildCount() + 1
        if delta_max < 2:
            return
        delta_min = 0
        total_weight = self.calculateTotalWeight()
        valid_delta = -1
        valid_solution = True
        while delta_min < delta_max:
            delta = (delta_min + delta_max) // 2
            self.invalidateValues()
            self.shareOutDelta(delta, total_weight)
            valid_solution = self.solve(self.getArcs(), locations, False)
            if valid_solution:
                valid_delta = delta
                delta_min = delta + 1
            else:
                delta_max = delta
        if valid_delta > 0 and not valid_solution:
            self.invalidateValues()
            self.shareOutDelta(valid_delta, total_weight)
            self.solve(self.getArcs(), locations)

    def calculateTotalWeight(self):
        total = 0.0
        for child in self._children():
            if child.getVisibility() == View.GONE:
                continue
            spec = self.parent._layout_params(child).columnSpec if self.horizontal else self.parent._layout_params(child).rowSpec
            total += spec.weight
        return _f32(total)

    def computeLocations(self, locations):
        if not self.hasWeights():
            self.solve(self.getArcs(), locations)
        else:
            self.solveAndDistributeSpace(locations)
        if not self.orderPreserved:
            first = locations[0]
            for index in range(len(locations)):
                locations[index] -= first

    def getLocations(self):
        if self.locations is None:
            self.locations = [0] * (self.getCount() + 1)
        if not self.locationsValid:
            self.computeLocations(self.locations)
            self.locationsValid = True
        return self.locations

    def size(self, locations):
        return locations[self.getCount()]

    def setParentConstraints(self, minimum, maximum):
        self.parentMin.value = int(minimum)
        self.parentMax.value = -int(maximum)
        self.locationsValid = False

    def getMeasureRange(self, minimum, maximum):
        self.setParentConstraints(minimum, maximum)
        return self.size(self.getLocations())

    def getMeasure(self, measure_spec):
        mode = MeasureSpec.getMode(measure_spec)
        size = MeasureSpec.getSize(measure_spec)
        if mode == MeasureSpec.UNSPECIFIED:
            return self.getMeasureRange(0, MAX_SIZE)
        if mode == MeasureSpec.EXACTLY:
            return self.getMeasureRange(size, size)
        if mode == MeasureSpec.AT_MOST:
            return self.getMeasureRange(0, size)
        return 0

    def layout(self, size):
        self.setParentConstraints(size, size)
        self.getLocations()

    def invalidateStructure(self):
        self.maxIndex = UNDEFINED
        self.groupBounds = None
        self.forwardLinks = None
        self.backwardLinks = None
        self.leadingMargins = None
        self.trailingMargins = None
        self.arcs = None
        self.locations = None
        self.deltas = None
        self.hasWeightsValid = False
        self.invalidateValues()

    def invalidateValues(self):
        self.groupBoundsValid = False
        self.forwardLinksValid = False
        self.backwardLinksValid = False
        self.leadingMarginsValid = False
        self.trailingMarginsValid = False
        self.arcsValid = False
        self.locationsValid = False


class _GridLayoutBase(ViewGroup):
    HORIZONTAL = HORIZONTAL
    VERTICAL = VERTICAL
    UNDEFINED = UNDEFINED
    ALIGN_BOUNDS = ALIGN_BOUNDS
    ALIGN_MARGINS = ALIGN_MARGINS

    def __init__(self, context=None, attrs=None, defStyleAttr=0, defStyleRes=0):
        ViewGroup.__init__(self, context, attrs, defStyleAttr, defStyleRes)
        self._horizontal_axis = _Axis(self, True)
        self._vertical_axis = _Axis(self, False)
        self._orientation = DEFAULT_ORIENTATION
        self._use_default_margins = DEFAULT_USE_DEFAULT_MARGINS
        self._alignment_mode = DEFAULT_ALIGNMENT_MODE
        self._default_gap = _dp(8)
        self._last_layout_params_hash = UNINITIALIZED_HASH
        self._printer = LogPrinter(Log.DEBUG, self.__javaclass__.getName())
        if attrs is not None:
            row_count = attrs.getAttributeIntValue(_ANDROID_NAMESPACE, 'rowCount', DEFAULT_COUNT)
            column_count = attrs.getAttributeIntValue(_ANDROID_NAMESPACE, 'columnCount', DEFAULT_COUNT)
            orientation = attrs.getAttributeIntValue(_ANDROID_NAMESPACE, 'orientation', DEFAULT_ORIENTATION)
            use_default_margins = attrs.getAttributeBooleanValue(_ANDROID_NAMESPACE, 'useDefaultMargins', DEFAULT_USE_DEFAULT_MARGINS)
            alignment_mode = attrs.getAttributeIntValue(_ANDROID_NAMESPACE, 'alignmentMode', DEFAULT_ALIGNMENT_MODE)
            row_order = attrs.getAttributeBooleanValue(_ANDROID_NAMESPACE, 'rowOrderPreserved', DEFAULT_ORDER_PRESERVED)
            column_order = attrs.getAttributeBooleanValue(_ANDROID_NAMESPACE, 'columnOrderPreserved', DEFAULT_ORDER_PRESERVED)
            self.setRowCount(row_count)
            self.setColumnCount(column_count)
            self.setOrientation(orientation)
            self.setUseDefaultMargins(use_default_margins)
            self.setAlignmentMode(alignment_mode)
            self.setRowOrderPreserved(row_order)
            self.setColumnOrderPreserved(column_order)

    def getOrientation(self):
        return self._orientation

    def setOrientation(self, orientation):
        orientation = int(orientation)
        if self._orientation != orientation:
            self._orientation = orientation
            self.invalidateStructure()
            self.requestLayout()

    def getRowCount(self):
        return self._vertical_axis.getCount()

    def setRowCount(self, row_count):
        self._vertical_axis.setCount(row_count)
        self.invalidateStructure()
        self.requestLayout()

    def getColumnCount(self):
        return self._horizontal_axis.getCount()

    def setColumnCount(self, column_count):
        self._horizontal_axis.setCount(column_count)
        self.invalidateStructure()
        self.requestLayout()

    def getUseDefaultMargins(self):
        return self._use_default_margins

    def setUseDefaultMargins(self, use_default_margins):
        self._use_default_margins = bool(use_default_margins)
        self.requestLayout()

    def getAlignmentMode(self):
        return self._alignment_mode

    def setAlignmentMode(self, alignment_mode):
        self._alignment_mode = int(alignment_mode)
        self.requestLayout()

    def isRowOrderPreserved(self):
        return self._vertical_axis.isOrderPreserved()

    def setRowOrderPreserved(self, row_order_preserved):
        self._vertical_axis.setOrderPreserved(row_order_preserved)
        self.invalidateStructure()
        self.requestLayout()

    def isColumnOrderPreserved(self):
        return self._horizontal_axis.isOrderPreserved()

    def setColumnOrderPreserved(self, column_order_preserved):
        self._horizontal_axis.setOrderPreserved(column_order_preserved)
        self.invalidateStructure()
        self.requestLayout()

    def getPrinter(self):
        return self._printer

    def setPrinter(self, printer):
        self._printer = _NoPrinter() if printer is None else printer

    def invalidateStructure(self):
        self._last_layout_params_hash = UNINITIALIZED_HASH
        if self._horizontal_axis is not None:
            self._horizontal_axis.invalidateStructure()
        if self._vertical_axis is not None:
            self._vertical_axis.invalidateStructure()
        self.invalidateValues()

    def invalidateValues(self):
        if self._horizontal_axis is not None and self._vertical_axis is not None:
            self._horizontal_axis.invalidateValues()
            self._vertical_axis.invalidateValues()

    def requestLayout(self):
        ViewGroup.requestLayout(self)
        self.invalidateValues()

    def onViewAdded(self, child):
        ViewGroup.onViewAdded(self, child)
        self.invalidateStructure()

    def onViewRemoved(self, child):
        ViewGroup.onViewRemoved(self, child)
        self.invalidateStructure()

    def _layout_params(self, child):
        return child.getLayoutParams()

    def _check_axis_layout_params(self, params, horizontal):
        group_name = 'column' if horizontal else 'row'
        spec = params.columnSpec if horizontal else params.rowSpec
        span = spec.span
        if span.min != UNDEFINED and span.min < 0:
            _handle_invalid_params(group_name + ' indices must be positive')
        axis = self._horizontal_axis if horizontal else self._vertical_axis
        count = axis.definedCount
        if count != UNDEFINED:
            if span.max > count:
                _handle_invalid_params(group_name + ' indices (start + span) mustn\'t exceed the ' + group_name + ' count')
            if span.size() > count:
                _handle_invalid_params(group_name + ' span mustn\'t exceed the ' + group_name + ' count')

    def checkLayoutParams(self, params):
        if not isinstance(params, self.LayoutParams):
            return False
        self._check_axis_layout_params(params, True)
        self._check_axis_layout_params(params, False)
        return True

    def generateDefaultLayoutParams(self):
        return self.LayoutParams()

    def generateLayoutParams(self, params):
        if isinstance(params, self.LayoutParams):
            return self.LayoutParams(params)
        if isinstance(params, MarginLayoutParams):
            return self.LayoutParams(params)
        if isinstance(params, ViewGroupLayoutParams):
            return self.LayoutParams(params)
        if isinstance(params, AttributeSet):
            return self.LayoutParams(self.getContext(), params)
        return self.LayoutParams(params)

    def onMeasure(self, width_spec, height_spec):
        self._consistency_check()
        self.invalidateValues()
        h_padding = self.getPaddingLeft() + self.getPaddingRight()
        v_padding = self.getPaddingTop() + self.getPaddingBottom()
        width_spec_sans_padding = _adjust(width_spec, -h_padding)
        height_spec_sans_padding = _adjust(height_spec, -v_padding)
        self._measure_children_with_margins(width_spec_sans_padding, height_spec_sans_padding, True)
        if self._orientation == HORIZONTAL:
            width_sans_padding = self._horizontal_axis.getMeasure(width_spec_sans_padding)
            self._measure_children_with_margins(width_spec_sans_padding, height_spec_sans_padding, False)
            height_sans_padding = self._vertical_axis.getMeasure(height_spec_sans_padding)
        else:
            height_sans_padding = self._vertical_axis.getMeasure(height_spec_sans_padding)
            self._measure_children_with_margins(width_spec_sans_padding, height_spec_sans_padding, False)
            width_sans_padding = self._horizontal_axis.getMeasure(width_spec_sans_padding)
        measured_width = max(width_sans_padding + h_padding, self.getSuggestedMinimumWidth())
        measured_height = max(height_sans_padding + v_padding, self.getSuggestedMinimumHeight())
        self.setMeasuredDimension(View.resolveSizeAndState(measured_width, width_spec, 0),
                                  View.resolveSizeAndState(measured_height, height_spec, 0))

    def onLayout(self, changed, left, top, right, bottom):
        self._consistency_check()
        target_width = right - left
        target_height = bottom - top
        padding_left = self.getPaddingLeft()
        padding_top = self.getPaddingTop()
        padding_right = self.getPaddingRight()
        padding_bottom = self.getPaddingBottom()
        self._horizontal_axis.layout(target_width - padding_left - padding_right)
        self._vertical_axis.layout(target_height - padding_top - padding_bottom)
        h_locations = self._horizontal_axis.getLocations()
        v_locations = self._vertical_axis.getLocations()
        layout_rtl = self.isLayoutRtl()
        for index in range(self.getChildCount()):
            child = self.getChildAt(index)
            if child.getVisibility() == View.GONE:
                continue
            params = self._layout_params(child)
            column_span = params.columnSpec.span
            row_span = params.rowSpec.span
            x1 = h_locations[column_span.min]
            y1 = v_locations[row_span.min]
            x2 = h_locations[column_span.max]
            y2 = v_locations[row_span.max]
            cell_width = x2 - x1
            cell_height = y2 - y1
            p_width = self._get_measurement(child, True)
            p_height = self._get_measurement(child, False)
            h_align = params.columnSpec.getAbsoluteAlignment(True)
            v_align = params.rowSpec.getAbsoluteAlignment(False)
            bounds_x = self._horizontal_axis.getGroupBounds().getValue(index)
            bounds_y = self._vertical_axis.getGroupBounds().getValue(index)
            gravity_offset_x = h_align.getGravityOffset(child, cell_width - bounds_x.size(True))
            gravity_offset_y = v_align.getGravityOffset(child, cell_height - bounds_y.size(True))
            left_margin = self._get_margin(child, True, True)
            top_margin = self._get_margin(child, False, True)
            right_margin = self._get_margin(child, True, False)
            bottom_margin = self._get_margin(child, False, False)
            sum_margins_x = left_margin + right_margin
            sum_margins_y = top_margin + bottom_margin
            alignment_offset_x = bounds_x.getOffset(self, child, h_align, p_width + sum_margins_x, True)
            alignment_offset_y = bounds_y.getOffset(self, child, v_align, p_height + sum_margins_y, False)
            width = h_align.getSizeInCell(child, p_width, cell_width - sum_margins_x)
            height = v_align.getSizeInCell(child, p_height, cell_height - sum_margins_y)
            dx = x1 + gravity_offset_x + alignment_offset_x
            if layout_rtl:
                cx = target_width - width - padding_right - right_margin - dx
            else:
                cx = padding_left + left_margin + dx
            cy = padding_top + y1 + gravity_offset_y + alignment_offset_y + top_margin
            if width != child.getMeasuredWidth() or height != child.getMeasuredHeight():
                child.measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY),
                              MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))
            child.layout(cx, cy, cx + width, cy + height)

    def getAccessibilityClassName(self):
        return self.__javaclass__.getName()

    def _get_default_margin_for_view(self, child, horizontal, leading):
        if type(child).__javaclass__.getName() == 'android.widget.Space':
            return 0
        return self._default_gap // 2

    def _get_default_margin_at_edge(self, child, is_at_edge, horizontal, leading):
        return self._get_default_margin_for_view(child, horizontal, leading)

    def _get_default_margin(self, child, params, horizontal, leading):
        if not self._use_default_margins:
            return 0
        spec = params.columnSpec if horizontal else params.rowSpec
        axis = self._horizontal_axis if horizontal else self._vertical_axis
        span = spec.span
        leading1 = (not leading) if horizontal and self.isLayoutRtl() else leading
        is_at_edge = span.min == 0 if leading1 else span.max == axis.getCount()
        return self._get_default_margin_at_edge(child, is_at_edge, horizontal, leading)

    def _get_margin1(self, child, horizontal, leading):
        params = self._layout_params(child)
        if horizontal:
            margin = params.leftMargin if leading else params.rightMargin
        else:
            margin = params.topMargin if leading else params.bottomMargin
        return self._get_default_margin(child, params, horizontal, leading) if margin == UNDEFINED else margin

    def _get_margin(self, child, horizontal, leading):
        if self._alignment_mode == ALIGN_MARGINS:
            return self._get_margin1(child, horizontal, leading)
        axis = self._horizontal_axis if horizontal else self._vertical_axis
        margins = axis.getLeadingMargins() if leading else axis.getTrailingMargins()
        params = self._layout_params(child)
        spec = params.columnSpec if horizontal else params.rowSpec
        index = spec.span.min if leading else spec.span.max
        return margins[index]

    def _get_total_margin(self, child, horizontal):
        return self._get_margin(child, horizontal, True) + self._get_margin(child, horizontal, False)

    def _validate_layout_params(self):
        horizontal = self._orientation == HORIZONTAL
        axis = self._horizontal_axis if horizontal else self._vertical_axis
        count = axis.definedCount if axis.definedCount != UNDEFINED else 0
        major = 0
        minor = 0
        max_sizes = [0] * count
        for index in range(self.getChildCount()):
            params = self._layout_params(self.getChildAt(index))
            major_spec = params.rowSpec if horizontal else params.columnSpec
            major_range = major_spec.span
            major_was_defined = major_spec.startDefined
            major_span = major_range.size()
            if major_was_defined:
                major = major_range.min
            minor_spec = params.columnSpec if horizontal else params.rowSpec
            minor_range = minor_spec.span
            minor_was_defined = minor_spec.startDefined
            minor_span = _clip(minor_range, minor_was_defined, count)
            if minor_was_defined:
                minor = minor_range.min
            if count != 0:
                if not major_was_defined or not minor_was_defined:
                    while not _fits(max_sizes, major, minor, minor + minor_span):
                        if minor_was_defined:
                            major += 1
                        else:
                            if minor + minor_span <= count:
                                minor += 1
                            else:
                                minor = 0
                                major += 1
                _procrustean_fill(max_sizes, minor, minor + minor_span, major + major_span)
            if horizontal:
                _set_cell_group(params, major, major_span, minor, minor_span)
            else:
                _set_cell_group(params, minor, minor_span, major, major_span)
            minor = minor + minor_span

    def _compute_layout_params_hash(self):
        result = 1
        for index in range(self.getChildCount()):
            child = self.getChildAt(index)
            if child.getVisibility() == View.GONE:
                continue
            result = 31 * result + self._layout_params(child).hashCode()
        return result & 0x7fffffff

    def _consistency_check(self):
        if self._last_layout_params_hash == UNINITIALIZED_HASH:
            self._validate_layout_params()
            self._last_layout_params_hash = self._compute_layout_params_hash()
        elif self._last_layout_params_hash != self._compute_layout_params_hash():
            self._printer.println('The fields of some layout parameters were modified in between '
                                  'layout operations. Check the javadoc for GridLayout.LayoutParams#rowSpec.')
            self.invalidateStructure()
            self._consistency_check()

    def _measure_child_with_margins2(self, child, parent_width_spec, parent_height_spec, child_width, child_height):
        child_width_spec = ViewGroup.getChildMeasureSpec(parent_width_spec, self._get_total_margin(child, True), child_width)
        child_height_spec = ViewGroup.getChildMeasureSpec(parent_height_spec, self._get_total_margin(child, False), child_height)
        child.measure(child_width_spec, child_height_spec)

    def _measure_children_with_margins(self, width_spec, height_spec, first_pass):
        for index in range(self.getChildCount()):
            child = self.getChildAt(index)
            if child.getVisibility() == View.GONE:
                continue
            params = self._layout_params(child)
            if first_pass:
                self._measure_child_with_margins2(child, width_spec, height_spec, params.width, params.height)
                continue
            horizontal = self._orientation == HORIZONTAL
            spec = params.columnSpec if horizontal else params.rowSpec
            if spec.getAbsoluteAlignment(horizontal) is self.FILL:
                span = spec.span
                axis = self._horizontal_axis if horizontal else self._vertical_axis
                locations = axis.getLocations()
                cell_size = locations[span.max] - locations[span.min]
                view_size = cell_size - self._get_total_margin(child, horizontal)
                if horizontal:
                    self._measure_child_with_margins2(child, width_spec, height_spec, view_size, params.height)
                else:
                    self._measure_child_with_margins2(child, width_spec, height_spec, params.width, view_size)

    def _get_measurement(self, child, horizontal):
        return child.getMeasuredWidth() if horizontal else child.getMeasuredHeight()

    def _measurement_including_margin(self, child, horizontal):
        if child.getVisibility() == View.GONE:
            return 0
        return self._get_measurement(child, horizontal) + self._get_total_margin(child, horizontal)


class _NoPrinter(Printer):
    def println(self, value):
        pass


def _adjust(measure_spec, delta):
    return MeasureSpec.makeMeasureSpec(MeasureSpec.getSize(measure_spec + delta), MeasureSpec.getMode(measure_spec))


def _clip(minor_range, minor_was_defined, count):
    size = minor_range.size()
    if count == 0:
        return size
    minimum = min(minor_range.min, count) if minor_was_defined else 0
    return min(size, count - minimum)


def _fits(array, value, start, end):
    if end > len(array):
        return False
    for index in range(start, end):
        if array[index] > value:
            return False
    return True


def _procrustean_fill(array, start, end, value):
    length = len(array)
    start = min(start, length)
    end = min(end, length)
    if start < end:
        array[start:end] = [value] * (end - start)


def _set_cell_group(params, row, row_span, column, column_span):
    params._set_row_spec_span(_Interval(row, row + row_span))
    params._set_column_spec_span(_Interval(column, column + column_span))


def _grid_constructor(self, context):
    _GridLayoutBase.__init__(self, context)


def _grid_constructor_attrs(self, context, attrs):
    _GridLayoutBase.__init__(self, context, attrs)


def _grid_constructor_style(self, context, attrs, def_style_attr):
    _GridLayoutBase.__init__(self, context, attrs, def_style_attr)


def _grid_constructor_style_res(self, context, attrs, def_style_attr, def_style_res):
    _GridLayoutBase.__init__(self, context, attrs, def_style_attr, def_style_res)


for _function, _types in (
        (_grid_constructor, ('android.content.Context',)),
        (_grid_constructor_attrs, ('android.content.Context', 'android.util.AttributeSet')),
        (_grid_constructor_style, ('android.content.Context', 'android.util.AttributeSet', 'int')),
        (_grid_constructor_style_res, ('android.content.Context', 'android.util.AttributeSet', 'int', 'int'))):
    signature(*_types)(_function)

_GridLayoutBase.__init__.__java_variants__ = [_grid_constructor, _grid_constructor_attrs,
                                              _grid_constructor_style, _grid_constructor_style_res]


def _layout_params_constructor_specs(self, row_spec, column_spec):
    _GridLayoutParams.__init__(self, row_spec, column_spec)


def _layout_params_constructor_default(self):
    _GridLayoutParams.__init__(self)


def _layout_params_constructor_params(self, params):
    _GridLayoutParams.__init__(self, params)


def _layout_params_constructor_margin_params(self, params):
    _GridLayoutParams.__init__(self, params)


def _layout_params_constructor_layout_params(self, params):
    _GridLayoutParams.__init__(self, params)


def _layout_params_constructor_attrs(self, context, attrs):
    _GridLayoutParams.__init__(self, context, attrs)


for _function, _types in (
        (_layout_params_constructor_specs, ('android.widget.GridLayout$Spec', 'android.widget.GridLayout$Spec')),
        (_layout_params_constructor_default, ()),
        (_layout_params_constructor_params, ('android.view.ViewGroup$LayoutParams',)),
        (_layout_params_constructor_margin_params, ('android.view.ViewGroup$MarginLayoutParams',)),
        (_layout_params_constructor_layout_params, ('android.widget.GridLayout$LayoutParams',)),
        (_layout_params_constructor_attrs, ('android.content.Context', 'android.util.AttributeSet'))):
    signature(*_types)(_function)

_GridLayoutParams.__init__.__java_variants__ = [
    _layout_params_constructor_specs,
    _layout_params_constructor_default,
    _layout_params_constructor_params,
    _layout_params_constructor_margin_params,
    _layout_params_constructor_layout_params,
    _layout_params_constructor_attrs,
]

for _name, _parameter_types, _return_type in (
        ('getOrientation', (), 'int'),
        ('setOrientation', ('int',), None),
        ('getRowCount', (), 'int'),
        ('setRowCount', ('int',), None),
        ('getColumnCount', (), 'int'),
        ('setColumnCount', ('int',), None),
        ('getUseDefaultMargins', (), 'boolean'),
        ('setUseDefaultMargins', ('boolean',), None),
        ('getAlignmentMode', (), 'int'),
        ('setAlignmentMode', ('int',), None),
        ('isRowOrderPreserved', (), 'boolean'),
        ('setRowOrderPreserved', ('boolean',), None),
        ('isColumnOrderPreserved', (), 'boolean'),
        ('setColumnOrderPreserved', ('boolean',), None),
        ('getPrinter', (), 'android.util.Printer'),
        ('setPrinter', ('android.util.Printer',), None),
        ('checkLayoutParams', ('android.view.ViewGroup$LayoutParams',), 'boolean'),
        ('onMeasure', ('int', 'int'), None),
        ('onLayout', ('boolean', 'int', 'int', 'int', 'int'), None),
        ('onViewAdded', ('android.view.View',), None),
        ('onViewRemoved', ('android.view.View',), None),
        ('requestLayout', (), None),
        ('getAccessibilityClassName', (), 'java.lang.CharSequence')):
    _GridLayoutBase.__dict__[_name].__java_signature__ = (_parameter_types, _return_type)


def _generate_layout_params_attributes(self, attrs):
    return _GridLayoutBase.generateLayoutParams(self, attrs)


def _generate_layout_params_params(self, params):
    return _GridLayoutBase.generateLayoutParams(self, params)


signature('android.util.AttributeSet', returns='android.widget.GridLayout$LayoutParams')(_generate_layout_params_attributes)
signature('android.view.ViewGroup$LayoutParams', returns='android.widget.GridLayout$LayoutParams')(_generate_layout_params_params)
_GridLayoutBase.generateLayoutParams.__java_variants__ = [_generate_layout_params_attributes,
                                                          _generate_layout_params_params]
_GridLayoutBase.generateDefaultLayoutParams.__java_signature__ = (
    (),
    'android.widget.GridLayout$LayoutParams',
)
_GridSpec.getAbsoluteAlignment.__java_signature__ = (
    ('boolean',),
    'android.widget.GridLayout$Alignment',
)


def _layout_params_methods():
    for name, parameters, return_type in (
            ('setGravity', ('int',), None),
            ('equals', ('java.lang.Object',), 'boolean'),
            ('hashCode', (), 'int'),
            ('toString', (), 'java.lang.String')):
        _GridLayoutParams.__dict__[name].__java_signature__ = (parameters, return_type)
    _GridSpec.__dict__['equals'].__java_signature__ = (('java.lang.Object',), 'boolean')
    _GridSpec.__dict__['hashCode'].__java_signature__ = ((), 'int')
    for name, parameters, return_type in (
            ('getGravityOffset', ('android.view.View', 'int'), 'int'),
            ('getAlignmentValue', ('android.view.View', 'int', 'int'), 'int'),
            ('getSizeInCell', ('android.view.View', 'int', 'int'), 'int'),
            ('getDebugString', (), 'java.lang.String')):
        _GridAlignment.__dict__[name].__java_signature__ = (parameters, return_type)


_layout_params_methods()



def _make_spec_function(spec_class, alignment_class, start_defined, start, size, alignment, weight):
    return spec_class(start_defined, _Interval(start, start + size), alignment, weight)


def _spec_methods(spec_class, alignment_class, alignment_name, return_name):
    undefined_alignment = alignment_class.UNDEFINED_ALIGNMENT

    def create(start, size, alignment, weight):
        return spec_class(start != UNDEFINED, _Interval(start, start + size), alignment, _f32(weight))

    def spec_start(start):
        return create(start, 1, undefined_alignment, 0.0)

    def spec_start_size(start, size):
        return create(start, size, undefined_alignment, 0.0)

    def spec_start_size_alignment(start, size, alignment):
        return create(start, size, alignment, 0.0)

    def spec_start_alignment(start, alignment):
        return create(start, 1, alignment, 0.0)

    def spec_start_size_alignment_weight(start, size, alignment, weight):
        return create(start, size, alignment, weight)

    def spec_start_alignment_weight(start, alignment, weight):
        return create(start, 1, alignment, weight)

    def spec_start_size_weight(start, size, weight):
        return create(start, size, undefined_alignment, weight)

    def spec_start_weight(start, weight):
        return create(start, 1, undefined_alignment, weight)

    for function, parameter_types in (
            (spec_start, ('int',)),
            (spec_start_size, ('int', 'int')),
            (spec_start_size_alignment, ('int', 'int', alignment_name)),
            (spec_start_alignment, ('int', alignment_name)),
            (spec_start_size_alignment_weight, ('int', 'int', alignment_name, 'float')),
            (spec_start_alignment_weight, ('int', alignment_name, 'float')),
            (spec_start_size_weight, ('int', 'int', 'float')),
            (spec_start_weight, ('int', 'float'))):
        signature(*parameter_types, returns=return_name)(function)

    return staticmethod(variants(spec_start, spec_start_size, spec_start_size_alignment, spec_start_alignment,
                                 spec_start_size_alignment_weight, spec_start_alignment_weight,
                                 spec_start_size_weight, spec_start_weight))


def _build_spec_class(python_name, java_name, alignment_class):
    cls = type(python_name, (_GridSpec,), {})
    _promote(cls, _GridSpec)
    _specialize_class(cls, java_name.rsplit('$', 1)[0])
    cls._owner = None
    cls._create = staticmethod(lambda start, size, alignment, weight: cls(start != UNDEFINED, _Interval(start, start + size), alignment, _f32(weight)))
    java_class(java_name)(cls)
    return cls


def _build_alignment_class(python_name, java_name):
    cls = type(python_name, (_GridAlignment,), {})
    _promote(cls, _GridAlignment)
    _specialize_class(cls, java_name.rsplit('$', 1)[0])
    java_class(java_name)(cls)
    return cls


def _build_layout_params_class(python_name, java_name):
    cls = type(python_name, (_GridLayoutParams,), {})
    _promote(cls, _GridLayoutParams)
    _specialize_class(cls, java_name.rsplit('$', 1)[0])
    java_class(java_name)(cls)
    return cls


def _build_grid_class(python_name, java_name, spec_class, alignment_class, layout_params_class, alignments,
                      request_layout):
    namespace = {
        'Spec': spec_class,
        'Alignment': alignment_class,
        'LayoutParams': layout_params_class,
        'UNDEFINED_ALIGNMENT': alignments['UNDEFINED_ALIGNMENT'],
        'LEADING': alignments['LEADING'],
        'TRAILING': alignments['TRAILING'],
        'TOP': alignments['TOP'],
        'BOTTOM': alignments['BOTTOM'],
        'START': alignments['START'],
        'END': alignments['END'],
        'LEFT': alignments['LEFT'],
        'RIGHT': alignments['RIGHT'],
        'CENTER': alignments['CENTER'],
        'BASELINE': alignments['BASELINE'],
        'FILL': alignments['FILL'],
        'spec': _spec_methods(spec_class, alignment_class, java_name + '$Alignment', java_name + '$Spec'),
    }
    if request_layout is not None:
        namespace['requestLayout'] = request_layout
    cls = type(python_name, (_GridLayoutBase,), namespace)
    _promote(cls, _GridLayoutBase)
    _specialize_class(cls, java_name)
    java_class(java_name)(cls)
    spec_class._owner = cls
    layout_params_class._owner = cls
    layout_params_class._spec_class = spec_class
    spec_class.UNDEFINED = cls.spec(UNDEFINED)
    return cls


android_alignment = _build_alignment_class('_AndroidGridAlignment', 'android.widget.GridLayout$Alignment')
android_alignments = _make_alignment_set(android_alignment)
android_spec = _build_spec_class('_AndroidGridSpec', 'android.widget.GridLayout$Spec', android_alignment)
android_layout_params = _build_layout_params_class('_AndroidGridLayoutParams', 'android.widget.GridLayout$LayoutParams')
GridLayout = _build_grid_class('GridLayout', 'android.widget.GridLayout', android_spec, android_alignment,
                               android_layout_params, android_alignments, None)

androidx_alignment = _build_alignment_class('_AndroidXGridAlignment', 'androidx.gridlayout.widget.GridLayout$Alignment')
androidx_alignments = _make_alignment_set(androidx_alignment)
androidx_spec = _build_spec_class('_AndroidXGridSpec', 'androidx.gridlayout.widget.GridLayout$Spec', androidx_alignment)
androidx_layout_params = _build_layout_params_class('_AndroidXGridLayoutParams', 'androidx.gridlayout.widget.GridLayout$LayoutParams')


def _androidx_request_layout(self):
    ViewGroup.requestLayout(self)
    self.invalidateStructure()


_androidx_request_layout.__java_signature__ = ((), None)


GridLayoutX = _build_grid_class('GridLayoutX', 'androidx.gridlayout.widget.GridLayout', androidx_spec, androidx_alignment,
                                androidx_layout_params, androidx_alignments, _androidx_request_layout)
