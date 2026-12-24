import struct
import xml.etree.ElementTree as ElementTree

from onegram import jvm
from onegram.emulation.android_animation_values import _exc, _f, _i
from onegram.jvm import JavaObject, java_class

ANDROID_NAMESPACE = 'http://schemas.android.com/apk/res/android'

_TYPE_NULL = 0
_TYPE_REFERENCE = 1
_TYPE_ATTRIBUTE = 2
_TYPE_STRING = 3
_TYPE_FLOAT = 4
_TYPE_DIMENSION = 5
_TYPE_FRACTION = 6
_TYPE_INT_DEC = 16
_TYPE_INT_HEX = 17
_TYPE_INT_BOOLEAN = 18
_TYPE_INT_COLOR_ARGB8 = 28
_TYPE_INT_COLOR_RGB8 = 29
_TYPE_INT_COLOR_ARGB4 = 30
_TYPE_INT_COLOR_RGB4 = 31

_UNIT_FRACTION_PARENT = 1
_RADIX_MULTIPLIERS = (_f(1.0 / 256), _f(_f(1.0 / 128) * _f(1.0 / 256)), _f(_f(1.0 / 32768) * _f(1.0 / 256)), _f(_f(1.0 / 8388608) * _f(1.0 / 256)))
_UNITS = (
    ('px', _TYPE_DIMENSION, 0, 1.0), ('dip', _TYPE_DIMENSION, 1, 1.0), ('dp', _TYPE_DIMENSION, 1, 1.0),
    ('sp', _TYPE_DIMENSION, 2, 1.0), ('pt', _TYPE_DIMENSION, 3, 1.0), ('in', _TYPE_DIMENSION, 4, 1.0),
    ('mm', _TYPE_DIMENSION, 5, 1.0), ('%p', _TYPE_FRACTION, 1, _f(1.0 / 100)), ('%', _TYPE_FRACTION, 0, _f(1.0 / 100)),
)

_BOOLEAN = ('boolean',)
_INTEGER = ('integer',)
_FLOAT = ('float',)
_REFERENCE = ('reference',)
_STRING = ('string',)
_COLOR = ('color',)
_SIZE = ('float', 'fraction', 'dimension')
_PIVOT = ('float', 'fraction')
_VALUE = ('float', 'integer', 'color', 'dimension', 'string')
_ENUMS = {
    'repeatCount': {'infinite': -1},
    'repeatMode': {'restart': 1, 'reverse': 2},
    'zAdjustment': {'normal': 0, 'top': 1, 'bottom': -1},
    'animationOrder': {'normal': 0, 'reverse': 1, 'random': 2},
    'directionPriority': {'none': 0, 'column': 1, 'row': 2},
    'valueType': {'floatType': 0, 'intType': 1, 'pathType': 2, 'colorType': 3},
    'ordering': {'together': 0, 'sequentially': 1},
}
_FLAGS = {
    'direction': {'left_to_right': 0, 'right_to_left': 1, 'top_to_bottom': 0, 'bottom_to_top': 2},
}
_FORMATS = {
    'interpolator': _REFERENCE, 'animation': _REFERENCE, 'fillEnabled': _BOOLEAN, 'fillBefore': _BOOLEAN,
    'fillAfter': _BOOLEAN, 'duration': _INTEGER, 'startOffset': _INTEGER, 'repeatCount': ('integer', 'enum'),
    'repeatMode': ('enum',), 'zAdjustment': ('enum',), 'backdropColor': _COLOR, 'detachWallpaper': _BOOLEAN,
    'showWallpaper': _BOOLEAN, 'hasRoundedCorners': _BOOLEAN, 'showBackdrop': _BOOLEAN, 'shareInterpolator': _BOOLEAN,
    'fromAlpha': _FLOAT, 'toAlpha': _FLOAT, 'fromDegrees': _FLOAT, 'toDegrees': _FLOAT, 'pivotX': _PIVOT, 'pivotY': _PIVOT,
    'fromXDelta': _SIZE, 'toXDelta': _SIZE, 'fromYDelta': _SIZE, 'toYDelta': _SIZE,
    'fromXScale': _SIZE, 'toXScale': _SIZE, 'fromYScale': _SIZE, 'toYScale': _SIZE,
    'fromLeft': ('fraction',), 'fromTop': ('fraction',), 'fromRight': ('fraction',), 'fromBottom': ('fraction',),
    'toLeft': ('fraction',), 'toTop': ('fraction',), 'toRight': ('fraction',), 'toBottom': ('fraction',),
    'fromExtendLeft': _SIZE, 'fromExtendTop': _SIZE, 'fromExtendRight': _SIZE, 'fromExtendBottom': _SIZE,
    'toExtendLeft': _SIZE, 'toExtendTop': _SIZE, 'toExtendRight': _SIZE, 'toExtendBottom': _SIZE,
    'delay': _PIVOT, 'columnDelay': _PIVOT, 'rowDelay': _PIVOT, 'animationOrder': ('enum',), 'direction': ('flags',),
    'directionPriority': ('enum',), 'factor': _FLOAT, 'tension': _FLOAT, 'extraTension': _FLOAT, 'cycles': _FLOAT,
    'pathData': _STRING, 'controlX1': _FLOAT, 'controlY1': _FLOAT, 'controlX2': _FLOAT, 'controlY2': _FLOAT,
    'valueFrom': _VALUE, 'valueTo': _VALUE, 'value': _VALUE, 'valueType': ('enum',), 'propertyName': _STRING,
    'propertyXName': _STRING, 'propertyYName': _STRING, 'ordering': ('enum',), 'fraction': _FLOAT,
}

_FRAMEWORK_INTEGERS = {'config_shortAnimTime': 200, 'config_mediumAnimTime': 400, 'config_longAnimTime': 500}
_FRAMEWORK_INTEGER_IDS = {0x010e0000: 200, 0x010e0001: 400, 0x010e0002: 500}

_ANDROID_XMLNS = 'xmlns:android="http://schemas.android.com/apk/res/android"'


def _translate_set(from_x, to_x, from_alpha, to_alpha, interpolator=None):
    head = '<set %s%s>' % (_ANDROID_XMLNS, ' android:interpolator="%s"' % interpolator if interpolator else '')
    return (head + '<translate android:fromXDelta="%s" android:toXDelta="%s" android:duration="@android:integer/config_mediumAnimTime"/>'
            '<alpha android:fromAlpha="%s" android:toAlpha="%s" android:duration="@android:integer/config_mediumAnimTime" /></set>') % (
        from_x, to_x, from_alpha, to_alpha)


_FRAMEWORK_SOURCES = {
    ('anim', 'fade_in'): '<alpha %s android:interpolator="@interpolator/decelerate_quad" android:fromAlpha="0.0" android:toAlpha="1.0" android:duration="@android:integer/config_longAnimTime" />' % _ANDROID_XMLNS,
    ('anim', 'fade_out'): '<alpha %s android:interpolator="@interpolator/accelerate_quad" android:fromAlpha="1.0" android:toAlpha="0.0" android:duration="@android:integer/config_mediumAnimTime" />' % _ANDROID_XMLNS,
    ('anim', 'slide_in_left'): _translate_set('-50%p', '0', '0.0', '1.0'),
    ('anim', 'slide_out_right'): _translate_set('0', '50%p', '1.0', '0.0'),
    ('anim', 'slide_in_right'): _translate_set('50%p', '0', '0.0', '1.0'),
    ('anim', 'slide_out_left'): _translate_set('0', '-50%p', '1.0', '0.0'),
    ('anim', 'slide_in_child_bottom'): ('<set %s android:interpolator="@interpolator/decelerate_quad">'
                                        '<translate android:fromYDelta="100%%" android:toYDelta="0" android:duration="@android:integer/config_mediumAnimTime"/>'
                                        '<alpha android:fromAlpha="0.0" android:toAlpha="1.0" android:duration="@android:integer/config_mediumAnimTime" /></set>') % _ANDROID_XMLNS,
    ('anim', 'accelerate_decelerate_interpolator'): '<accelerateDecelerateInterpolator />',
    ('anim', 'accelerate_interpolator'): '<accelerateInterpolator />',
    ('anim', 'decelerate_interpolator'): '<decelerateInterpolator />',
    ('anim', 'anticipate_interpolator'): '<anticipateInterpolator />',
    ('anim', 'overshoot_interpolator'): '<overshootInterpolator />',
    ('anim', 'anticipate_overshoot_interpolator'): '<anticipateOvershootInterpolator />',
    ('anim', 'bounce_interpolator'): '<bounceInterpolator />',
    ('anim', 'linear_interpolator'): '<linearInterpolator />',
    ('anim', 'cycle_interpolator'): '<cycleInterpolator />',
    ('animator', 'fade_in'): '<objectAnimator %s android:interpolator="@interpolator/accelerate_quad" android:valueFrom="0" android:valueTo="1" android:propertyName="alpha" android:duration="@android:integer/config_mediumAnimTime" />' % _ANDROID_XMLNS,
    ('animator', 'fade_out'): '<objectAnimator %s android:interpolator="@interpolator/accelerate_quad" android:valueFrom="1.0" android:valueTo="0.0" android:propertyName="alpha" android:duration="@android:integer/config_mediumAnimTime" />' % _ANDROID_XMLNS,
    ('interpolator', 'accelerate_quad'): '<accelerateInterpolator />',
    ('interpolator', 'decelerate_quad'): '<decelerateInterpolator />',
    ('interpolator', 'accelerate_cubic'): '<accelerateInterpolator %s android:factor="1.5" />' % _ANDROID_XMLNS,
    ('interpolator', 'decelerate_cubic'): '<decelerateInterpolator %s android:factor="1.5" />' % _ANDROID_XMLNS,
    ('interpolator', 'accelerate_quart'): '<accelerateInterpolator %s android:factor="2.0" />' % _ANDROID_XMLNS,
    ('interpolator', 'decelerate_quart'): '<decelerateInterpolator %s android:factor="2.0" />' % _ANDROID_XMLNS,
    ('interpolator', 'accelerate_quint'): '<accelerateInterpolator %s android:factor="2.5" />' % _ANDROID_XMLNS,
    ('interpolator', 'decelerate_quint'): '<decelerateInterpolator %s android:factor="2.5" />' % _ANDROID_XMLNS,
    ('interpolator', 'accelerate_decelerate'): '<accelerateDecelerateInterpolator />',
    ('interpolator', 'anticipate'): '<anticipateInterpolator />',
    ('interpolator', 'overshoot'): '<overshootInterpolator />',
    ('interpolator', 'anticipate_overshoot'): '<anticipateOvershootInterpolator />',
    ('interpolator', 'bounce'): '<bounceInterpolator />',
    ('interpolator', 'linear'): '<linearInterpolator />',
    ('interpolator', 'cycle'): '<cycleInterpolator />',
    ('interpolator', 'fast_out_slow_in'): '<pathInterpolator %s android:controlX1="0.4" android:controlY1="0" android:controlX2="0.2" android:controlY2="1"/>' % _ANDROID_XMLNS,
    ('interpolator', 'linear_out_slow_in'): '<pathInterpolator %s android:controlX1="0" android:controlY1="0" android:controlX2="0.2" android:controlY2="1"/>' % _ANDROID_XMLNS,
    ('interpolator', 'fast_out_linear_in'): '<pathInterpolator %s android:controlX1="0.4" android:controlY1="0" android:controlX2="1" android:controlY2="1"/>' % _ANDROID_XMLNS,
    ('interpolator', 'fast_out_extra_slow_in'): '<pathInterpolator %s android:pathData="M 0,0 C 0.05, 0, 0.133333, 0.06, 0.166666, 0.4 C 0.208333, 0.82, 0.25, 1, 1, 1"/>' % _ANDROID_XMLNS,
}

FRAMEWORK_IDS = {
    0x010a0000: ('anim', 'fade_in'), 0x010a0001: ('anim', 'fade_out'), 0x010a0002: ('anim', 'slide_in_left'),
    0x010a0003: ('anim', 'slide_out_right'), 0x010a0004: ('anim', 'accelerate_decelerate_interpolator'),
    0x010a0005: ('anim', 'accelerate_interpolator'), 0x010a0006: ('anim', 'decelerate_interpolator'),
    0x010a0007: ('anim', 'anticipate_interpolator'), 0x010a0008: ('anim', 'overshoot_interpolator'),
    0x010a0009: ('anim', 'anticipate_overshoot_interpolator'), 0x010a000a: ('anim', 'bounce_interpolator'),
    0x010a000b: ('anim', 'linear_interpolator'), 0x010a000c: ('anim', 'cycle_interpolator'),
    0x010b0000: ('animator', 'fade_in'), 0x010b0001: ('animator', 'fade_out'),
    0x010c0000: ('interpolator', 'accelerate_quad'), 0x010c0001: ('interpolator', 'decelerate_quad'),
    0x010c0002: ('interpolator', 'accelerate_cubic'), 0x010c0003: ('interpolator', 'decelerate_cubic'),
    0x010c0004: ('interpolator', 'accelerate_quint'), 0x010c0005: ('interpolator', 'decelerate_quint'),
    0x010c0006: ('interpolator', 'accelerate_decelerate'), 0x010c0007: ('interpolator', 'anticipate'),
    0x010c0008: ('interpolator', 'overshoot'), 0x010c0009: ('interpolator', 'anticipate_overshoot'),
    0x010c000a: ('interpolator', 'bounce'), 0x010c000b: ('interpolator', 'linear'), 0x010c000c: ('interpolator', 'cycle'),
    0x010c000d: ('interpolator', 'fast_out_slow_in'), 0x010c000e: ('interpolator', 'linear_out_slow_in'),
    0x010c000f: ('interpolator', 'fast_out_linear_in'), 0x010c001a: ('interpolator', 'fast_out_extra_slow_in'),
}
_FRAMEWORK_NAMES = {value: key for key, value in FRAMEWORK_IDS.items()}


class _Element(object):
    def __init__(self, name, attributes, children, framework):
        self.name = name
        self.attributes = attributes
        self.children = children
        self.framework = framework

    def getAttributeCount(self):
        return len(self.attributes)

    def getAttributeNamespace(self, index):
        return self.attributes[index][0]

    def getAttributeName(self, index):
        return self.attributes[index][1]

    def getAttributeValue(self, *arguments):
        if len(arguments) == 1:
            return self.attributes[arguments[0]][2]
        namespace, name = arguments
        for attribute_namespace, attribute_name, value in self.attributes:
            if attribute_name == name and (attribute_namespace or None) == (namespace or None):
                return value
        return None

    def getPositionDescription(self):
        return 'Binary XML file <%s>' % self.name


def _from_etree(node, framework):
    attributes = []
    for key, value in node.attrib.items():
        if key.startswith('{'):
            namespace, _, name = key[1:].partition('}')
        else:
            namespace, name = '', key
        attributes.append((namespace, name, value))
    tag = node.tag.rpartition('}')[2]
    return _Element(tag, attributes, [_from_etree(child, framework) for child in node], framework)


_framework_cache = {}


def _framework_element(kind, name):
    key = (kind, name)
    element = _framework_cache.get(key)
    if element is None:
        source = _FRAMEWORK_SOURCES.get(key)
        if source is None:
            return None
        element = _from_etree(ElementTree.fromstring(source), True)
        _framework_cache[key] = element
    return element


_START_DOCUMENT = 0
_END_DOCUMENT = 1
_START_TAG = 2
_END_TAG = 3


def _from_parser(parser):
    roots = []
    stack = []
    while True:
        event = parser.next()
        if event == _END_DOCUMENT:
            break
        if event == _START_TAG:
            attributes = []
            for index in range(parser.getAttributeCount()):
                attributes.append((parser.getAttributeNamespace(index) or '', parser.getAttributeName(index), parser.getAttributeValue(index)))
            element = _Element(parser.getName(), attributes, [], False)
            if stack:
                stack[-1].children.append(element)
            else:
                roots.append(element)
            stack.append(element)
        elif event == _END_TAG and stack:
            stack.pop()
    return roots[0] if roots else None


def _not_found(message):
    return _exc('android.content.res.Resources$NotFoundException', message)


def _document(resources, identifier, framework_kinds, message):
    entry = FRAMEWORK_IDS.get(identifier)
    if entry is not None and entry[0] in framework_kinds:
        return _framework_element(*entry)
    if resources is None:
        raise _not_found(message % identifier)
    parser = resources.getAnimation(identifier)
    try:
        element = _from_parser(parser)
    finally:
        parser.close()
    if element is None:
        raise _not_found(message % identifier)
    return element


def _float_bits(value):
    return struct.unpack('<i', struct.pack('<f', value))[0]


def _bits_float(data):
    return struct.unpack('<f', struct.pack('<i', _i(data)))[0]


def _float_to_complex(value, unit_type, unit, scale):
    value = _f(value * scale)
    negative = value < 0
    if negative:
        value = -value
    bits = int(_f(_f(value * 8388608.0) + 0.5)) & 0xffffffffffffffff
    if (bits & 0x7fffff) == 0:
        radix, shift = 0, 23
    elif (bits & 0xffffffffff800000) == 0:
        radix, shift = 3, 0
    elif (bits & 0xffffffff80000000) == 0:
        radix, shift = 2, 8
    elif (bits & 0xffffff8000000000) == 0:
        radix, shift = 1, 16
    else:
        radix, shift = 0, 23
    mantissa = (bits >> shift) & 0xffffff
    if negative:
        mantissa = (-mantissa) & 0xffffff
    return _i(unit | (radix << 4) | (mantissa << 8))


def _complex_to_float(data):
    data = _i(data)
    mantissa = _i(data & 0xffffff00)
    return _f(_f(mantissa) * _RADIX_MULTIPLIERS[(data >> 4) & 0x3])


def _complex_to_fraction(data, base, parent_base):
    data = _i(data)
    unit = data & 0xf
    if unit == 0:
        return _f(_complex_to_float(data) * _f(base))
    if unit == _UNIT_FRACTION_PARENT:
        return _f(_complex_to_float(data) * _f(parent_base))
    return 0.0


def _complex_to_dimension(data, metrics):
    data = _i(data)
    typed_value = jvm.python_class('android.util.TypedValue')
    return _f(typed_value.applyDimension(data & 0xf, _complex_to_float(data), metrics))


class _Value(object):
    __slots__ = ('type', 'data', 'string')

    def __init__(self, kind, data, string):
        self.type = kind
        self.data = data
        self.string = string

    def getFloat(self):
        return _bits_float(self.data)


def _parse_color(text):
    digits = text[1:]
    if not digits or any(character not in '0123456789abcdefABCDEF' for character in digits):
        return None
    if len(digits) == 3:
        value = 0xff000000 | int(''.join(character * 2 for character in digits), 16)
        return _Value(_TYPE_INT_COLOR_RGB4, _i(value), text)
    if len(digits) == 4:
        value = int(''.join(character * 2 for character in digits), 16)
        return _Value(_TYPE_INT_COLOR_ARGB4, _i(value), text)
    if len(digits) == 6:
        return _Value(_TYPE_INT_COLOR_RGB8, _i(0xff000000 | int(digits, 16)), text)
    if len(digits) == 8:
        return _Value(_TYPE_INT_COLOR_ARGB8, _i(int(digits, 16)), text)
    return None


def _parse_integer(text):
    stripped = text.strip()
    try:
        if stripped.lower().startswith(('0x', '-0x')):
            return _Value(_TYPE_INT_HEX, _i(int(stripped, 16)), text)
        if stripped and (stripped.isdigit() or (stripped[0] in '+-' and stripped[1:].isdigit())):
            return _Value(_TYPE_INT_DEC, _i(int(stripped, 10)), text)
    except ValueError:
        return None
    return None


def _parse_number(text):
    try:
        return float(text)
    except ValueError:
        return None


def _parse_float(text):
    stripped = text.strip()
    number = _parse_number(stripped)
    if number is None:
        return None
    return _Value(_TYPE_FLOAT, _float_bits(_f(number)), text)


def _parse_unit_value(text, allowed):
    stripped = text.strip()
    for suffix, kind, unit, scale in _UNITS:
        if stripped.endswith(suffix):
            if (kind == _TYPE_DIMENSION and 'dimension' not in allowed) or (kind == _TYPE_FRACTION and 'fraction' not in allowed):
                return None
            number = _parse_number(stripped[:-len(suffix)].strip())
            if number is None:
                return None
            return _Value(kind, _float_to_complex(_f(number), kind, unit, scale), text)
    return None


def _resolve_reference(text, framework):
    body = text[1:]
    if body.startswith('+'):
        body = body[1:]
    if body.startswith('android:'):
        package, body = 'android', body[len('android:'):]
    else:
        package = 'android' if framework else None
    number = _parse_integer(body)
    if number is not None:
        return number.data, None
    kind, _, name = body.partition('/')
    if package == 'android':
        identifier = _FRAMEWORK_NAMES.get((kind, name))
        if identifier is not None:
            return identifier, (kind, name)
        if kind == 'integer' and name in _FRAMEWORK_INTEGERS:
            return 0, (kind, name)
        android_resources = __import__('onegram.emulation.android_resources', fromlist=['identifier'])
        return android_resources.identifier('android:' + body, kind), (kind, name)
    android_resources = __import__('onegram.emulation.android_resources', fromlist=['identifier'])
    return android_resources.identifier(body, kind), None


def _typed(text, name, framework, resources):
    if text is None:
        return None
    allowed = _FORMATS.get(name, ('string',))
    if text.startswith('@'):
        if text == '@null':
            return None
        identifier, framework_name = _resolve_reference(text, framework)
        if framework_name is not None and framework_name[0] == 'integer':
            value = _FRAMEWORK_INTEGERS.get(framework_name[1])
            if value is not None:
                return _Value(_TYPE_INT_DEC, value, text)
        if 'reference' in allowed:
            return _Value(_TYPE_REFERENCE, _i(identifier), text)
        if identifier in _FRAMEWORK_INTEGER_IDS:
            return _Value(_TYPE_INT_DEC, _FRAMEWORK_INTEGER_IDS[identifier], text)
        if resources is not None and 'integer' in allowed:
            return _Value(_TYPE_INT_DEC, _i(resources.getInteger(identifier)), text)
        return _Value(_TYPE_REFERENCE, _i(identifier), text)
    if text.startswith('?'):
        return None
    enums = _ENUMS.get(name)
    if enums is not None and text in enums:
        return _Value(_TYPE_INT_DEC, enums[text], text)
    flags = _FLAGS.get(name)
    if flags is not None and all(part.strip() in flags for part in text.split('|')):
        value = 0
        for part in text.split('|'):
            value |= flags[part.strip()]
        return _Value(_TYPE_INT_HEX, value, text)
    if 'color' in allowed and text.startswith('#'):
        color = _parse_color(text)
        if color is not None:
            return color
    if 'boolean' in allowed and text in ('true', 'false'):
        return _Value(_TYPE_INT_BOOLEAN, -1 if text == 'true' else 0, text)
    if 'integer' in allowed or 'enum' in allowed or 'flags' in allowed:
        number = _parse_integer(text)
        if number is not None:
            return number
    if 'float' in allowed:
        number = _parse_float(text)
        if number is not None:
            return number
    if 'dimension' in allowed or 'fraction' in allowed:
        unit = _parse_unit_value(text, allowed)
        if unit is not None:
            return unit
    return _Value(_TYPE_STRING, 0, text)


def _is_color_type(kind):
    return _TYPE_INT_COLOR_ARGB8 <= kind <= _TYPE_INT_COLOR_RGB4


class _StyledAttributes(object):
    def __init__(self, resources, theme, attrs, styleable):
        self._resources = resources
        self._attrs = attrs
        self._styleable = styleable
        self._framework = isinstance(attrs, _Element) and attrs.framework
        self._cache = {}

    def _value(self, name):
        if name not in self._cache:
            self._cache[name] = _typed(self._attrs.getAttributeValue(ANDROID_NAMESPACE, name), name, self._framework, self._resources)
        return self._cache[name]

    def has_value(self, name):
        return self._value(name) is not None

    def peek_value(self, name):
        return self._value(name)

    def get_string(self, name):
        value = self._value(name)
        return None if value is None else value.string

    def get_float(self, name, default):
        value = self._value(name)
        if value is None:
            return _f(default)
        if value.type == _TYPE_FLOAT:
            return value.getFloat()
        if _TYPE_INT_DEC <= value.type <= _TYPE_INT_COLOR_RGB4:
            return _f(value.data)
        if value.type == _TYPE_DIMENSION:
            return _complex_to_dimension(value.data, self._resources.getDisplayMetrics())
        if value.type == _TYPE_FRACTION:
            return _complex_to_fraction(value.data, 1.0, 1.0)
        number = _parse_number(value.string)
        return _f(number) if number is not None else _f(default)

    def get_int(self, name, default):
        value = self._value(name)
        if value is None:
            return _i(default)
        if _TYPE_INT_DEC <= value.type <= _TYPE_INT_COLOR_RGB4:
            return _i(value.data)
        if value.type == _TYPE_FLOAT:
            return int(value.getFloat())
        number = _parse_integer(value.string)
        return number.data if number is not None else _i(default)

    def get_color(self, name, default):
        return self.get_int(name, default)

    def get_dimension(self, name, default):
        value = self._value(name)
        if value is None:
            return _f(default)
        if value.type == _TYPE_DIMENSION:
            return _complex_to_dimension(value.data, self._resources.getDisplayMetrics())
        return self.get_float(name, default)

    def get_boolean(self, name, default):
        value = self._value(name)
        if value is None:
            return bool(default)
        if _TYPE_INT_DEC <= value.type <= _TYPE_INT_COLOR_RGB4:
            return value.data != 0
        return value.string == 'true'

    def get_resource_id(self, name, default):
        value = self._value(name)
        if value is None or value.type != _TYPE_REFERENCE:
            return _i(default)
        return value.data

    def getChangingConfigurations(self):
        return 0

    def getPositionDescription(self):
        return self._attrs.getPositionDescription()

    def recycle(self):
        self._cache = {}


def description_of(value, context):
    from onegram.emulation.android_view_animation import Animation
    if value is None:
        return Animation.ABSOLUTE, 0.0
    if value.type == _TYPE_FRACTION:
        kind = Animation.RELATIVE_TO_PARENT if (value.data & 0xf) == _UNIT_FRACTION_PARENT else Animation.RELATIVE_TO_SELF
        return kind, _complex_to_float(value.data)
    if value.type == _TYPE_FLOAT:
        return Animation.ABSOLUTE, value.getFloat()
    if 16 <= value.type <= 31:
        return Animation.ABSOLUTE, _f(value.data)
    if value.type == _TYPE_DIMENSION:
        return Animation.ABSOLUTE, _complex_to_dimension(value.data, context.getResources().getDisplayMetrics())
    return Animation.ABSOLUTE, 0.0


def _create_animation(context, element, parent):
    from onegram.emulation import android_view_animation as animation_module
    constructors = {
        'set': animation_module.AnimationSet, 'alpha': animation_module.AlphaAnimation, 'scale': animation_module.ScaleAnimation,
        'rotate': animation_module.RotateAnimation, 'translate': animation_module.TranslateAnimation,
        'cliprect': animation_module.ClipRectAnimation, 'extend': animation_module.ExtendAnimation,
    }
    constructor = constructors.get(element.name)
    if constructor is None:
        raise _exc('android.view.InflateException', 'Unknown animation name: ' + element.name)
    animation = constructor(context, element)
    if element.name == 'set':
        for child in element.children:
            _create_animation(context, child, animation)
    if parent is not None:
        parent.addAnimation(animation)
    return animation


def load_animation(context, identifier):
    element = _document(context.getResources(), identifier, ('anim',), 'Can\'t load animation resource ID #0x%x')
    return _create_animation(context, element, None)


def load_internal_animation(context, name):
    return _create_animation(context, _framework_element('anim', name), None)


def load_layout_animation(context, identifier):
    from onegram.emulation import android_view_animation as animation_module
    element = _document(context.getResources(), identifier, ('anim',), 'Can\'t load animation resource ID #0x%x')
    if element.name == 'layoutAnimation':
        return animation_module.LayoutAnimationController(context, element)
    if element.name == 'gridLayoutAnimation':
        return animation_module.GridLayoutAnimationController(context, element)
    raise _not_found('Can\'t load animation resource ID #0x%x' % identifier)


def load_interpolator(resources, theme, identifier):
    from onegram.emulation import android_view_animation as animation_module
    element = _document(resources, identifier, ('anim', 'interpolator'), 'Can\'t load animation resource ID #0x%x')
    name = element.name
    simple = {
        'linearInterpolator': animation_module.LinearInterpolator,
        'accelerateDecelerateInterpolator': animation_module.AccelerateDecelerateInterpolator,
        'bounceInterpolator': animation_module.BounceInterpolator,
    }
    styled = {
        'accelerateInterpolator': animation_module.AccelerateInterpolator,
        'decelerateInterpolator': animation_module.DecelerateInterpolator,
        'cycleInterpolator': animation_module.CycleInterpolator,
        'anticipateInterpolator': animation_module.AnticipateInterpolator,
        'overshootInterpolator': animation_module.OvershootInterpolator,
        'anticipateOvershootInterpolator': animation_module.AnticipateOvershootInterpolator,
        'pathInterpolator': animation_module.PathInterpolator,
    }
    if name in simple:
        return simple[name]()
    if name in styled:
        return styled[name](resources, theme, element)
    raise _not_found('Can\'t load animation resource ID #0x%x' % identifier)


_VALUE_TYPE_FLOAT = 0
_VALUE_TYPE_INT = 1
_VALUE_TYPE_PATH = 2
_VALUE_TYPE_COLOR = 3
_VALUE_TYPE_UNDEFINED = 4


def _animation():
    from onegram.emulation import android_animation
    return android_animation


def _values():
    from onegram.emulation import android_animation_values
    return android_animation_values


def _number_value(styled, name, value_type, value):
    if value_type == _VALUE_TYPE_FLOAT:
        if value.type == _TYPE_DIMENSION:
            return styled.get_dimension(name, 0.0)
        return styled.get_float(name, 0.0)
    if value.type == _TYPE_DIMENSION:
        return int(styled.get_dimension(name, 0.0))
    if _is_color_type(value.type):
        return styled.get_color(name, 0)
    return styled.get_int(name, 0)


def _framework_path_parser():
    return jvm.python_class('android.util.PathParser')


@java_class('android.animation.AnimatorInflater$PathDataEvaluator')
class _PathDataEvaluator(JavaObject):
    def __init__(self):
        self._path_data = _framework_path_parser().PathData()

    def evaluate(self, fraction, startPathData, endPathData):
        if not _framework_path_parser().interpolatePathData(self._path_data, startPathData, endPathData, fraction):
            raise _exc('java.lang.IllegalArgumentException', "Can't interpolate between two incompatible pathData")
        return self._path_data


def _path_pvh(styled, property_name):
    values = _values()
    parser = _framework_path_parser()
    from_string = styled.get_string('valueFrom')
    to_string = styled.get_string('valueTo')
    nodes_from = None if from_string is None else parser.PathData(from_string)
    nodes_to = None if to_string is None else parser.PathData(to_string)
    if nodes_from is not None:
        evaluator = _PathDataEvaluator()
        if nodes_to is not None:
            if not parser.canMorph(nodes_from, nodes_to):
                raise _exc('android.view.InflateException', " Can't morph from %s to %s" % (from_string, to_string))
            return values.PropertyValuesHolder.ofObject(property_name, evaluator, nodes_from, nodes_to)
        return values.PropertyValuesHolder.ofObject(property_name, evaluator, [nodes_from])
    if nodes_to is not None:
        return values.PropertyValuesHolder.ofObject(property_name, _PathDataEvaluator(), [nodes_to])
    return None


def _pvh(styled, value_type, property_name):
    values = _values()
    source = styled.peek_value('valueFrom')
    target = styled.peek_value('valueTo')
    if value_type == _VALUE_TYPE_UNDEFINED:
        if (source is not None and _is_color_type(source.type)) or (target is not None and _is_color_type(target.type)):
            value_type = _VALUE_TYPE_COLOR
        else:
            value_type = _VALUE_TYPE_FLOAT
    if value_type == _VALUE_TYPE_PATH:
        return _path_pvh(styled, property_name)
    numbers = []
    if source is not None:
        numbers.append(_number_value(styled, 'valueFrom', value_type, source))
    if target is not None:
        numbers.append(_number_value(styled, 'valueTo', value_type, target))
    if value_type == _VALUE_TYPE_FLOAT:
        if not numbers:
            numbers.append(_number_value(styled, 'valueTo', value_type, _Value(_TYPE_NULL, 0, None)))
        holder = values.PropertyValuesHolder.ofFloat(property_name, numbers)
    else:
        if not numbers:
            return None
        holder = values.PropertyValuesHolder.ofInt(property_name, numbers)
    if value_type == _VALUE_TYPE_COLOR:
        holder.setEvaluator(values.ArgbEvaluator.getInstance())
    return holder


def _infer_value_type(styled):
    source = styled.peek_value('valueFrom')
    target = styled.peek_value('valueTo')
    if (source is not None and _is_color_type(source.type)) or (target is not None and _is_color_type(target.type)):
        return _VALUE_TYPE_COLOR
    return _VALUE_TYPE_FLOAT


def _parse_animator(animator, styled, object_styled, pixel_size):
    duration = styled.get_int('duration', 300)
    start_delay = styled.get_int('startOffset', 0)
    value_type = styled.get_int('valueType', _VALUE_TYPE_UNDEFINED)
    if value_type == _VALUE_TYPE_UNDEFINED:
        value_type = _infer_value_type(styled)
    holder = _pvh(styled, value_type, '')
    if holder is not None:
        animator.setValues(holder)
    animator.setDuration(duration)
    animator.setStartDelay(start_delay)
    if styled.has_value('repeatCount'):
        animator.setRepeatCount(styled.get_int('repeatCount', 0))
    if styled.has_value('repeatMode'):
        animator.setRepeatMode(styled.get_int('repeatMode', 1))
    if object_styled is not None:
        _setup_object_animator(animator, object_styled, value_type, pixel_size)


def _setup_object_animator(animator, styled, value_type, pixel_size):
    values = _values()
    path_data = styled.get_string('pathData')
    if path_data is None:
        animator.setPropertyName(styled.get_string('propertyName'))
        return
    x_name = styled.get_string('propertyXName')
    y_name = styled.get_string('propertyYName')
    if value_type in (_VALUE_TYPE_PATH, _VALUE_TYPE_UNDEFINED):
        value_type = _VALUE_TYPE_FLOAT
    if x_name is None and y_name is None:
        raise _exc('android.view.InflateException', styled.getPositionDescription() + ' propertyXName or propertyYName is needed for PathData')
    path = _framework_path_parser().createPathFromPathData(path_data)
    keyframes = values.KeyframeSet.ofPath(path, _f(0.5 * pixel_size))
    if value_type == _VALUE_TYPE_FLOAT:
        x_keyframes, y_keyframes = keyframes.createXFloatKeyframes(), keyframes.createYFloatKeyframes()
    else:
        x_keyframes, y_keyframes = keyframes.createXIntKeyframes(), keyframes.createYIntKeyframes()
    holders = []
    if x_name is not None:
        holders.append(values.PropertyValuesHolder._of_keyframes(x_name, x_keyframes))
    if y_name is not None:
        holders.append(values.PropertyValuesHolder._of_keyframes(y_name, y_keyframes))
    animator.setValues(holders)


def _load_value_animator(resources, theme, element, animator, pixel_size):
    module = _animation()
    styled = _StyledAttributes(resources, theme, element, 'Animator')
    object_styled = None
    if animator is not None:
        object_styled = _StyledAttributes(resources, theme, element, 'PropertyAnimator')
        animator.appendChangingConfigurations(object_styled.getChangingConfigurations())
    if animator is None:
        animator = module.ValueAnimator()
    animator.appendChangingConfigurations(styled.getChangingConfigurations())
    _parse_animator(animator, styled, object_styled, pixel_size)
    resource = styled.get_resource_id('interpolator', 0)
    if resource > 0:
        interpolator = load_interpolator(resources, theme, resource)
        animator.appendChangingConfigurations(interpolator.getChangingConfiguration())
        animator.setInterpolator(interpolator)
    styled.recycle()
    if object_styled is not None:
        object_styled.recycle()
    return animator


def _infer_keyframe_type(resources, theme, element):
    value = _StyledAttributes(resources, theme, element, 'Keyframe').peek_value('value')
    return _VALUE_TYPE_COLOR if value is not None and _is_color_type(value.type) else _VALUE_TYPE_FLOAT


def _load_keyframe(resources, theme, element, value_type):
    values = _values()
    styled = _StyledAttributes(resources, theme, element, 'Keyframe')
    fraction = styled.get_float('fraction', -1.0)
    value = styled.peek_value('value')
    if value_type == _VALUE_TYPE_UNDEFINED:
        value_type = _VALUE_TYPE_COLOR if value is not None and _is_color_type(value.type) else _VALUE_TYPE_FLOAT
    keyframe = None
    if value is not None:
        if value_type == _VALUE_TYPE_FLOAT:
            keyframe = values.Keyframe.ofFloat(fraction, styled.get_float('value', 0.0))
        elif value_type in (_VALUE_TYPE_COLOR, _VALUE_TYPE_INT):
            keyframe = values.Keyframe.ofInt(fraction, styled.get_int('value', 0))
    else:
        keyframe = values.Keyframe.ofFloat(fraction) if value_type == _VALUE_TYPE_FLOAT else values.Keyframe.ofInt(fraction)
    resource = styled.get_resource_id('interpolator', 0)
    if resource > 0:
        keyframe.setInterpolator(load_interpolator(resources, theme, resource))
    styled.recycle()
    return keyframe


def _new_keyframe(sample, fraction):
    values = _values()
    name = sample.getType().getName()
    if name == 'float':
        return values.Keyframe.ofFloat(fraction)
    if name == 'int':
        return values.Keyframe.ofInt(fraction)
    return values.Keyframe.ofObject(fraction)


def _distribute_keyframes(keyframes, gap, start_index, end_index):
    count = end_index - start_index + 2
    increment = _f(gap / count)
    for index in range(start_index, end_index + 1):
        keyframes[index].setFraction(_f(_f(keyframes[index - 1].getFraction()) + increment))


def _load_pvh_keyframes(resources, theme, element, property_name, value_type):
    values = _values()
    keyframes = []
    for child in element.children:
        if child.name == 'keyframe':
            if value_type == _VALUE_TYPE_UNDEFINED:
                value_type = _infer_keyframe_type(resources, theme, child)
            keyframe = _load_keyframe(resources, theme, child, value_type)
            if keyframe is not None:
                keyframes.append(keyframe)
    if not keyframes:
        return None
    first = keyframes[0]
    last = keyframes[-1]
    end_fraction = _f(last.getFraction())
    if end_fraction < 1:
        if end_fraction < 0:
            last.setFraction(1.0)
        else:
            keyframes.append(_new_keyframe(last, 1.0))
    start_fraction = _f(first.getFraction())
    if start_fraction != 0:
        if start_fraction < 0:
            first.setFraction(0.0)
        else:
            keyframes.insert(0, _new_keyframe(first, 0.0))
    count = len(keyframes)
    for index in range(count):
        keyframe = keyframes[index]
        if keyframe.getFraction() < 0:
            if index == 0:
                keyframe.setFraction(0.0)
            elif index == count - 1:
                keyframe.setFraction(1.0)
            else:
                start_index = end_index = index
                for other in range(start_index + 1, count - 1):
                    if keyframes[other].getFraction() >= 0:
                        break
                    end_index = other
                gap = _f(_f(keyframes[end_index + 1].getFraction()) - _f(keyframes[start_index - 1].getFraction()))
                _distribute_keyframes(keyframes, gap, start_index, end_index)
    holder = values.PropertyValuesHolder.ofKeyframe(property_name, keyframes)
    if value_type == _VALUE_TYPE_COLOR:
        holder.setEvaluator(values.ArgbEvaluator.getInstance())
    return holder


def _load_values(resources, theme, elements):
    holders = []
    for element in elements:
        styled = _StyledAttributes(resources, theme, element, 'PropertyValuesHolder')
        property_name = styled.get_string('propertyName')
        value_type = styled.get_int('valueType', _VALUE_TYPE_UNDEFINED)
        holder = _load_pvh_keyframes(resources, theme, element, property_name, value_type)
        if holder is None:
            holder = _pvh(styled, value_type, property_name)
        if holder is not None:
            holders.append(holder)
        styled.recycle()
    return holders


def _create_animator(resources, theme, elements, parent, ordering, pixel_size):
    module = _animation()
    animator = None
    children = []
    for element in elements:
        name = element.name
        if name == 'propertyValuesHolder':
            holders = _load_values(resources, theme, [element])
            if holders and isinstance(animator, module.ValueAnimator):
                animator.setValues(holders)
            continue
        if name == 'objectAnimator':
            animator = _load_value_animator(resources, theme, element, module.ObjectAnimator(), pixel_size)
        elif name == 'animator':
            animator = _load_value_animator(resources, theme, element, None, pixel_size)
        elif name == 'set':
            animator = module.AnimatorSet()
            styled = _StyledAttributes(resources, theme, element, 'AnimatorSet')
            animator.appendChangingConfigurations(styled.getChangingConfigurations())
            _create_animator(resources, theme, element.children, animator, styled.get_int('ordering', 0), pixel_size)
            styled.recycle()
        else:
            raise _exc('java.lang.RuntimeException', 'Unknown animator name: ' + name)
        if name != 'set':
            holders = _load_values(resources, theme, [child for child in element.children if child.name == 'propertyValuesHolder'])
            if holders:
                animator.setValues(holders)
        if parent is not None:
            children.append(animator)
    if parent is not None and children:
        if ordering == 0:
            parent.playTogether(children)
        else:
            parent.playSequentially(children)
    return animator


def load_animator(resources, theme, identifier, pixel_size):
    element = _document(resources, identifier, ('animator',), 'Can\'t load animation resource ID #0x%x')
    animator = _create_animator(resources, theme, [element], None, 0, pixel_size)
    if animator is not None:
        constant_state = animator.createConstantState()
        if constant_state is not None:
            animator = constant_state.newInstance(resources, theme)
    return animator


def _state_attribute(name):
    from onegram.emulation import android_resources
    return android_resources.identifier('android:attr/' + name, 'attr')


def load_state_list_animator(context, identifier):
    resources = context.getResources()
    theme = context.getTheme()
    element = _document(resources, identifier, ('animator',), 'Can\'t load state list animator resource ID #0x%x')
    state_list = jvm.python_class('android.animation.StateListAnimator')()
    for item in element.children:
        if item.name != 'item':
            continue
        animator = None
        states = []
        for namespace, name, value in item.attributes:
            if name == 'animation' and namespace == ANDROID_NAMESPACE:
                reference = _typed(value, 'animation', item.framework, resources)
                animator = load_animator(resources, theme, reference.data, 1.0)
            else:
                state = _state_attribute(name)
                states.append(state if value == 'true' else -state)
        if animator is None and item.children:
            animator = _create_animator(resources, theme, item.children, None, 0, 1.0)
        if animator is None:
            raise _not_found('animation state item must have a valid animation')
        state_list.addState(jvm.array_type('int')(states), animator)
    constant_state = state_list.createConstantState()
    if constant_state is not None:
        state_list = constant_state.newInstance(resources, theme)
    return state_list


@java_class('android.animation.AnimatorInflater')
class AnimatorInflater(JavaObject):
    @staticmethod
    def loadAnimator(*arguments):
        if len(arguments) == 2:
            context, identifier = arguments
            return load_animator(context.getResources(), context.getTheme(), _i(identifier), 1.0)
        if len(arguments) == 3:
            resources, theme, identifier = arguments
            return load_animator(resources, theme, _i(identifier), 1.0)
        resources, theme, identifier, scale = arguments
        return load_animator(resources, theme, _i(identifier), _f(scale))

    @staticmethod
    def loadStateListAnimator(context, id):
        return load_state_list_animator(context, _i(id))
