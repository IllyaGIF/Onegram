import math
import struct

from onegram import jcollections, jvm
from onegram.emulation import java_util_collections
from onegram.emulation.java_lang_core import Enum, Float32, define_enum, double_string, float32, float_string
from onegram.jvm import JavaObject, java_class

_f = float32
_FLOAT_ARRAY = jvm.array_type('float')
_ABSENT = object()
_MIN_ID = -1
_MAX_ID = 63
_TYPE_PQ = -2.0
_TYPE_HLG = -3.0
_ONE_PLUS_ULP = 1.0 + 2.0 ** -23
_FLOAT_EPSILON = _f(1e-3)
_MATRIX_ACCESS_ORDER = (0, 3, 6, 1, 4, 7, 2, 5, 8)

_DATASPACE_UNKNOWN = 0
_DATASPACE_SRGB = 142671872
_DATASPACE_SRGB_LINEAR = 138477568
_DATASPACE_SCRGB = 411107328
_DATASPACE_SCRGB_LINEAR = 406913024
_DATASPACE_BT709 = 281083904
_DATASPACE_BT2020 = 147193856
_DATASPACE_DCI_P3 = 155844608
_DATASPACE_DISPLAY_P3 = 143261696
_DATASPACE_ADOBE_RGB = 151715840
_DATASPACE_BT2020_HLG = 168165376
_DATASPACE_BT2020_PQ = 163971072


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _no_overload(name, count):
    return TypeError('No overload of %s matches %d argument(s)' % (name, count))


def _require(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


def _div(numerator, denominator):
    try:
        return numerator / denominator
    except ZeroDivisionError:
        if numerator != numerator or numerator == 0.0:
            return math.nan
        return math.copysign(math.inf, numerator) * math.copysign(1.0, denominator)


def _fdiv(numerator, denominator):
    return _f(_div(numerator, denominator))


def _odd_integer(value):
    return not math.isinf(value) and value == math.floor(value) and math.fmod(value, 2.0) != 0.0


def _pow(base, exponent):
    if exponent != exponent or (math.isinf(exponent) and abs(base) == 1.0):
        return math.nan
    try:
        return math.pow(base, exponent)
    except ValueError:
        if base == 0.0:
            return -math.inf if math.copysign(1.0, base) < 0.0 and _odd_integer(exponent) else math.inf
        return math.nan
    except OverflowError:
        return -math.inf if base < 0.0 and _odd_integer(exponent) else math.inf


def _log(value):
    if value != value or value < 0.0:
        return math.nan
    if value == 0.0:
        return -math.inf
    return math.log(value)


def _exp(value):
    try:
        return math.exp(value)
    except OverflowError:
        return math.inf


def _max(left, right):
    if left != left:
        return left
    if right != right:
        return right
    if left == 0.0 and right == 0.0:
        return right if math.copysign(1.0, left) < 0.0 else left
    return left if left >= right else right


def _float_bits(value):
    if value != value:
        return 0x7fc00000
    return struct.unpack('<i', struct.pack('<f', value))[0]


def _double_bits(value):
    if value != value:
        return 0x7ff8000000000000
    return struct.unpack('<q', struct.pack('<d', value))[0]


def _same_float(left, right):
    return _float_bits(left) == _float_bits(right)


def _floats_equal(left, right):
    return len(left) == len(right) and all(_same_float(a, b) for a, b in zip(left, right))


def _floats_hash(values):
    result = 1
    for value in values:
        result = 31 * result + _float_bits(value)
    return jcollections._int32(result)


def _read(values):
    if values is None:
        raise _exc('java.lang.NullPointerException', 'Attempt to get length of null array')
    return [_f(value) for value in values]


def _out_of_bounds(length, index):
    return _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; index=%d' % (length, index))


def _require_length(values, length):
    if values is None:
        raise _exc('java.lang.NullPointerException', 'Attempt to read from null array')
    if len(values) < length:
        raise _out_of_bounds(len(values), len(values))
    return values


def _matrix(values):
    if values is None:
        raise _exc('java.lang.NullPointerException', 'Attempt to read from null array')
    if len(values) < 9:
        raise _out_of_bounds(len(values), next(index for index in _MATRIX_ACCESS_ORDER if index >= len(values)))
    return [_f(value) for value in values[:9]]


def _copy_into(source, destination):
    if destination is None:
        raise _exc('java.lang.NullPointerException', 'dst == null')
    if len(destination) < len(source):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'src.length=%d srcPos=0 dst.length=%d dstPos=0 length=%d' % (
            len(source), len(destination), len(source)))
    for index, value in enumerate(source):
        destination[index] = Float32(value)
    return destination


def _copy_or_fill(source, destination):
    if destination is _ABSENT:
        return _FLOAT_ARRAY(source)
    return _copy_into(source, destination)


def _compare_floats(left, right):
    if left is right:
        return True
    if left is None or right is None:
        raise _exc('java.lang.NullPointerException', 'Attempt to get length of null array')
    for index in range(len(left)):
        if index >= len(right):
            raise _out_of_bounds(len(right), index)
        a, b = _f(left[index]), _f(right[index])
        if not _same_float(a, b) and abs(_f(a - b)) > _FLOAT_EPSILON:
            return False
    return True


def _compare_parameters(left, right):
    if left is None and right is None:
        return True
    return (left is not None and right is not None and abs(left.a - right.a) < 1e-3 and abs(left.b - right.b) < 1e-3 and
            abs(left.c - right.c) < 1e-3 and abs(left.d - right.d) < 2e-3 and abs(left.e - right.e) < 1e-3 and
            abs(left.f - right.f) < 1e-3 and abs(left.g - right.g) < 1e-3)


def _inverse3x3(m):
    a, b, c, d, e, f, g, h, i = m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8]
    cofactor_a = _f(_f(e * i) - _f(f * h))
    cofactor_b = _f(_f(f * g) - _f(d * i))
    cofactor_c = _f(_f(d * h) - _f(e * g))
    determinant = _f(_f(_f(a * cofactor_a) + _f(b * cofactor_b)) + _f(c * cofactor_c))
    return [_fdiv(cofactor_a, determinant), _fdiv(cofactor_b, determinant), _fdiv(cofactor_c, determinant),
            _fdiv(_f(_f(c * h) - _f(b * i)), determinant), _fdiv(_f(_f(a * i) - _f(c * g)), determinant),
            _fdiv(_f(_f(b * g) - _f(a * h)), determinant), _fdiv(_f(_f(b * f) - _f(c * e)), determinant),
            _fdiv(_f(_f(c * d) - _f(a * f)), determinant), _fdiv(_f(_f(a * e) - _f(b * d)), determinant)]


def _mul3x3(lhs, rhs):
    return [_f(_f(_f(lhs[row] * rhs[column]) + _f(lhs[row + 3] * rhs[column + 1])) + _f(lhs[row + 6] * rhs[column + 2]))
            for column in (0, 3, 6) for row in (0, 1, 2)]


def _mul3x3_float3(lhs, rhs):
    r0, r1, r2 = _f(rhs[0]), _f(rhs[1]), _f(rhs[2])
    rhs[0] = Float32(_f(_f(_f(lhs[0] * r0) + _f(lhs[3] * r1)) + _f(lhs[6] * r2)))
    rhs[1] = Float32(_f(_f(_f(lhs[1] * r0) + _f(lhs[4] * r1)) + _f(lhs[7] * r2)))
    rhs[2] = Float32(_f(_f(_f(lhs[2] * r0) + _f(lhs[5] * r1)) + _f(lhs[8] * r2)))
    return rhs


def _mul3x3_diag(lhs, rhs):
    return [_f(lhs[0] * rhs[0]), _f(lhs[1] * rhs[1]), _f(lhs[2] * rhs[2]),
            _f(lhs[0] * rhs[3]), _f(lhs[1] * rhs[4]), _f(lhs[2] * rhs[5]),
            _f(lhs[0] * rhs[6]), _f(lhs[1] * rhs[7]), _f(lhs[2] * rhs[8])]


def _xyy_to_xyz(xyy):
    x, y = _f(xyy[0]), _f(xyy[1])
    return [_fdiv(x, y), 1.0, _fdiv(_f(_f(1.0 - x) - y), y)]


def _chromatic_adaptation(matrix, source_white_point, destination_white_point):
    source_lms = _mul3x3_float3(matrix, source_white_point)
    destination_lms = _mul3x3_float3(matrix, destination_white_point)
    lms = [_fdiv(destination_lms[0], source_lms[0]), _fdiv(destination_lms[1], source_lms[1]), _fdiv(destination_lms[2], source_lms[2])]
    return _mul3x3(_inverse3x3(matrix), _mul3x3_diag(lms, matrix))


def _white_point_xyz(white_point):
    return _read(white_point)[:3] if len(white_point) == 3 else _xyy_to_xyz(white_point)


def _clamp(value, minimum, maximum):
    return minimum if value < minimum else maximum if value > maximum else value


def _rcp_response(x, a, b, c, d, g):
    return _div(_pow(x, _div(1.0, g)) - b, a) if x >= d * c else _div(x, c)


def _response(x, a, b, c, d, g):
    return _pow(a * x + b, g) if x >= d else c * x


def _rcp_response_offset(x, a, b, c, d, e, f, g):
    return _div(_pow(x - e, _div(1.0, g)) - b, a) if x >= d * c else _div(x - f, c)


def _response_offset(x, a, b, c, d, e, f, g):
    return _pow(a * x + b, g) + e if x >= d else c * x + f


def _abs_rcp_response(x, a, b, c, d, g):
    return math.copysign(_rcp_response(-x if x < 0.0 else x, a, b, c, d, g), x)


def _abs_response(x, a, b, c, d, g):
    return math.copysign(_response(-x if x < 0.0 else x, a, b, c, d, g), x)


def _hlg_oetf(parameters, x):
    sign = -1.0 if x < 0 else 1.0
    x *= sign
    r = _div(1.0, parameters.a)
    g = _div(1.0, parameters.b)
    a = _div(1.0, parameters.c)
    b = parameters.d
    c = parameters.e
    k = parameters.f + 1.0
    x = _div(x, k)
    return sign * (r * _pow(x, g) if x <= 1 else a * _log(x - b) + c)


def _hlg_eotf(parameters, x):
    sign = -1.0 if x < 0 else 1.0
    x *= sign
    r = parameters.a
    g = parameters.b
    a = parameters.c
    b = parameters.d
    c = parameters.e
    k = parameters.f + 1.0
    return k * sign * (_pow(x * r, g) if x * r <= 1 else _exp((x - c) * a) + b)


def _st2048_oetf(parameters, x):
    sign = -1.0 if x < 0 else 1.0
    x *= sign
    a = -parameters.a
    b = parameters.d
    c = _div(1.0, parameters.f)
    d = parameters.b
    e = -parameters.e
    f = _div(1.0, parameters.c)
    numerator = _max(a + b * _pow(x, c), 0.0)
    return sign * _pow(_div(numerator, d + e * _pow(x, c)), f)


def _st2048_eotf(parameters, x):
    sign = -1.0 if x < 0 else 1.0
    x *= sign
    numerator = _max(parameters.a + parameters.b * _pow(x, parameters.c), 0.0)
    return sign * _pow(_div(numerator, parameters.d + parameters.e * _pow(x, parameters.c)), parameters.f)


@java_class('android.graphics.ColorSpace$$ExternalSyntheticLambda0')
class _DoubleOperator(java_util_collections.DoubleUnaryOperator):
    def __init__(self, function):
        self._function = function

    def applyAsDouble(self, operand):
        return float(self._function(float(operand)))

    def andThen(self, after):
        first, second = self._function, _operator_function(_require(after))
        return _DoubleOperator(lambda value: second(first(value)))

    def compose(self, before):
        first, second = _operator_function(_require(before)), self._function
        return _DoubleOperator(lambda value: second(first(value)))

    def __call__(self, operand):
        return self.applyAsDouble(operand)


def _operator_function(operator):
    if isinstance(operator, _DoubleOperator):
        return operator._function
    return lambda value: float(jcollections._call(operator, value, method='applyAsDouble'))


_IDENTITY = _DoubleOperator(lambda value: value)


@java_class('android.graphics.ColorSpace$Named')
class Named(Enum):
    pass


define_enum(Named, ('SRGB', 'LINEAR_SRGB', 'EXTENDED_SRGB', 'LINEAR_EXTENDED_SRGB', 'BT709', 'BT2020', 'DCI_P3', 'DISPLAY_P3', 'NTSC_1953',
                    'SMPTE_C', 'ADOBE_RGB', 'PRO_PHOTO_RGB', 'ACES', 'ACESCG', 'CIE_XYZ', 'CIE_LAB', 'BT2020_HLG', 'BT2020_PQ', 'OK_LAB'))


@java_class('android.graphics.ColorSpace$RenderIntent')
class RenderIntent(Enum):
    pass


define_enum(RenderIntent, ('PERCEPTUAL', 'RELATIVE', 'SATURATION', 'ABSOLUTE'))


@java_class('android.graphics.ColorSpace$Adaptation')
class Adaptation(Enum):
    pass


define_enum(Adaptation, ('BRADFORD', 'VON_KRIES', 'CIECAT02'))
for _adaptation, _transform in zip(Adaptation.values(), (
        (0.8951, -0.7502, 0.0389, 0.2664, 1.7135, -0.0685, -0.1614, 0.0367, 1.0296),
        (0.40024, -0.22630, 0.00000, 0.70760, 1.16532, 0.00000, -0.08081, 0.04570, 0.91822),
        (0.7328, -0.7036, 0.0030, 0.4296, 1.6975, 0.0136, -0.1624, 0.0061, 0.9834))):
    _adaptation._transform = [_f(value) for value in _transform]


@java_class('android.graphics.ColorSpace$Model')
class Model(Enum):
    def getComponentCount(self):
        return self._component_count


define_enum(Model, ('RGB', 'XYZ', 'LAB', 'CMYK'))
for _model, _count in zip(Model.values(), (3, 3, 3, 4)):
    _model._component_count = _count

ILLUMINANT_A = _FLOAT_ARRAY([0.44757, 0.40745])
ILLUMINANT_B = _FLOAT_ARRAY([0.34842, 0.35161])
ILLUMINANT_C = _FLOAT_ARRAY([0.31006, 0.31616])
ILLUMINANT_D50 = _FLOAT_ARRAY([0.34567, 0.35850])
ILLUMINANT_D55 = _FLOAT_ARRAY([0.33242, 0.34743])
ILLUMINANT_D60 = _FLOAT_ARRAY([0.32168, 0.33767])
ILLUMINANT_D65 = _FLOAT_ARRAY([0.31271, 0.32902])
ILLUMINANT_D75 = _FLOAT_ARRAY([0.29902, 0.31485])
ILLUMINANT_E = _FLOAT_ARRAY([0.33333, 0.33333])
_SRGB_PRIMARIES = [_f(value) for value in (0.640, 0.330, 0.300, 0.600, 0.150, 0.060)]
_NTSC_1953_PRIMARIES = [_f(value) for value in (0.67, 0.33, 0.21, 0.71, 0.14, 0.08)]
_DCI_P3_PRIMARIES = [_f(value) for value in (0.680, 0.320, 0.265, 0.690, 0.150, 0.060)]
_BT2020_PRIMARIES = [_f(value) for value in (0.708, 0.292, 0.170, 0.797, 0.131, 0.046)]
_GRAY_PRIMARIES = [1.0] * 6
_D50_XYZ = [_f(value) for value in (0.964212, 1.0, 0.825188)]
_NAMED_SPACES = {}
_DATA_SPACES = {}


def color_space_for_id(index):
    space = _NAMED_SPACES.get(int(index))
    if space is None:
        raise _exc('java.lang.IllegalArgumentException', 'Invalid ID: %d' % int(index))
    return space


@java_class('android.graphics.ColorSpace$Rgb$TransferParameters')
class TransferParameters(JavaObject):
    def __init__(self, a, b, c, d, *arguments):
        if len(arguments) == 1:
            e, f, g = 0.0, 0.0, arguments[0]
        elif len(arguments) == 3:
            e, f, g = arguments
        else:
            raise _no_overload('TransferParameters', 4 + len(arguments))
        a, b, c, d, e, f, g = (float(value) for value in (a, b, c, d, e, f, g))
        if any(value != value for value in (a, b, c, d, e, f, g)):
            raise _exc('java.lang.IllegalArgumentException', 'Parameters cannot be NaN')
        if g != _TYPE_PQ and g != _TYPE_HLG:
            if not (0.0 <= d <= _ONE_PLUS_ULP):
                raise _exc('java.lang.IllegalArgumentException', 'Parameter d must be in the range [0..1], was ' + double_string(d))
            if d == 0.0 and (a == 0.0 or g == 0.0):
                raise _exc('java.lang.IllegalArgumentException', 'Parameter a or g is zero, the transfer function is constant')
            if d >= 1.0 and c == 0.0:
                raise _exc('java.lang.IllegalArgumentException', 'Parameter c is zero, the transfer function is constant')
            if (a == 0.0 or g == 0.0) and c == 0.0:
                raise _exc('java.lang.IllegalArgumentException', 'Parameter a or g is zero, and c is zero, the transfer function is constant')
            if c < 0.0:
                raise _exc('java.lang.IllegalArgumentException', 'The transfer function must be increasing')
            if a < 0.0 or g < 0.0:
                raise _exc('java.lang.IllegalArgumentException', 'The transfer function must be positive or increasing')
        self.a, self.b, self.c, self.d, self.e, self.f, self.g = a, b, c, d, e, f, g

    def _values(self):
        return self.a, self.b, self.c, self.d, self.e, self.f, self.g

    def _is_hlg(self):
        return self.g == _TYPE_HLG

    def _is_pq(self):
        return self.g == _TYPE_PQ

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return all(_double_bits(left) == _double_bits(right) for left, right in zip(self._values(), other._values()))

    def hashCode(self):
        result = 0
        for value in self._values():
            bits = _double_bits(value) & 0xffffffffffffffff
            result = 31 * result + ((bits ^ (bits >> 32)) & 0xffffffff)
        return jcollections._int32(result)


def _generate_oetf(function):
    if function._is_hlg():
        return _DoubleOperator(lambda x: _hlg_oetf(function, x))
    if function._is_pq():
        return _DoubleOperator(lambda x: _st2048_oetf(function, x))
    if function.e == 0.0 and function.f == 0.0:
        return _DoubleOperator(lambda x: _rcp_response(x, function.a, function.b, function.c, function.d, function.g))
    return _DoubleOperator(lambda x: _rcp_response_offset(x, function.a, function.b, function.c, function.d, function.e, function.f, function.g))


def _generate_eotf(function):
    if function._is_hlg():
        return _DoubleOperator(lambda x: _hlg_eotf(function, x))
    if function._is_pq():
        return _DoubleOperator(lambda x: _st2048_oetf(function, x))
    if function.e == 0.0 and function.f == 0.0:
        return _DoubleOperator(lambda x: _response(x, function.a, function.b, function.c, function.d, function.g))
    return _DoubleOperator(lambda x: _response_offset(x, function.a, function.b, function.c, function.d, function.e, function.f, function.g))


_SRGB_TRANSFER_PARAMETERS = TransferParameters(1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045, 2.4)
_SMPTE_170M_TRANSFER_PARAMETERS = TransferParameters(1 / 1.099, 0.099 / 1.099, 1 / 4.5, 0.081, 1 / 0.45)
_BT2020_HLG_TRANSFER_PARAMETERS = TransferParameters(2.0, 2.0, 1 / 0.17883277, 0.28466892, 0.55991073, -0.685490157, _TYPE_HLG)
_BT2020_PQ_TRANSFER_PARAMETERS = TransferParameters(-1.555223, 1.860454, 32 / 2523.0, 2413 / 128.0, -2392 / 128.0, 8192 / 1305.0, _TYPE_PQ)


def _adapt(color_space, white_point, adaptation):
    if color_space.getModel() is Model.RGB:
        if _compare_floats(color_space._white_point, white_point):
            return color_space
        xyz = _white_point_xyz(white_point)
        adaptation_transform = _chromatic_adaptation(_require(adaptation)._transform, _xyy_to_xyz(color_space._white_point), xyz)
        transform = _mul3x3(adaptation_transform, color_space._transform)
        return _rgb(color_space.getName(), color_space._primaries, white_point, transform, color_space._oetf, color_space._eotf,
                    color_space._min, color_space._max, color_space._transfer_parameters, _MIN_ID)
    return color_space


def _connect(source, destination, intent):
    if _require(source).equals(destination):
        return _IdentityConnector(source, source, RenderIntent.RELATIVE)
    if source.getModel() is Model.RGB and _require(destination).getModel() is Model.RGB:
        return _RgbConnector(source, destination, intent)
    return Connector(source, destination, intent)


def _connect_to_srgb(source, intent):
    if _require(source).isSrgb():
        return _IdentityConnector(source, source, RenderIntent.RELATIVE)
    if source.getModel() is Model.RGB:
        return _RgbConnector(source, ColorSpace.get(Named.SRGB), intent)
    return Connector(source, ColorSpace.get(Named.SRGB), intent)


def _public_chromatic_adaptation(adaptation, source_white_point, destination_white_point):
    _require(source_white_point)
    _require(destination_white_point)
    if len(source_white_point) not in (2, 3) or len(destination_white_point) not in (2, 3):
        raise _exc('java.lang.IllegalArgumentException', 'A white point array must have 2 or 3 floats')
    source_xyz = _white_point_xyz(source_white_point)
    destination_xyz = _white_point_xyz(destination_white_point)
    if _compare_floats(source_xyz, destination_xyz):
        return [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]
    return _chromatic_adaptation(_require(adaptation)._transform, source_xyz, destination_xyz)


@java_class('android.graphics.ColorSpace')
class ColorSpace(JavaObject):
    ILLUMINANT_A = ILLUMINANT_A
    ILLUMINANT_B = ILLUMINANT_B
    ILLUMINANT_C = ILLUMINANT_C
    ILLUMINANT_D50 = ILLUMINANT_D50
    ILLUMINANT_D55 = ILLUMINANT_D55
    ILLUMINANT_D60 = ILLUMINANT_D60
    ILLUMINANT_D65 = ILLUMINANT_D65
    ILLUMINANT_D75 = ILLUMINANT_D75
    ILLUMINANT_E = ILLUMINANT_E
    MIN_ID = _MIN_ID
    MAX_ID = _MAX_ID
    Named = Named
    RenderIntent = RenderIntent
    Adaptation = Adaptation
    Model = Model

    def __init__(self, name, model, identifier):
        if name is None or len(name) < 1:
            raise _exc('java.lang.IllegalArgumentException', 'The name of a color space cannot be null and must contain at least 1 character')
        if model is None:
            raise _exc('java.lang.IllegalArgumentException', 'A color space must have a model')
        identifier = int(identifier)
        if identifier < _MIN_ID or identifier > _MAX_ID:
            raise _exc('java.lang.IllegalArgumentException', 'The id must be between %d and %d' % (_MIN_ID, _MAX_ID))
        self._name = name
        self._model = model
        self._id = identifier

    def getName(self):
        return self._name

    def getId(self):
        return self._id

    def getModel(self):
        return self._model

    def getComponentCount(self):
        return self._model.getComponentCount()

    def isSrgb(self):
        return False

    def toXyz(self, v, *rest):
        if rest:
            if len(rest) != 2:
                raise _no_overload('toXyz', 1 + len(rest))
            return self._to_xyz(_FLOAT_ARRAY([v, rest[0], rest[1]]))
        return self._to_xyz(_require_length(v, 3))

    def fromXyz(self, v, *rest):
        if rest:
            if len(rest) != 2:
                raise _no_overload('fromXyz', 1 + len(rest))
            xyz = _FLOAT_ARRAY(self._model.getComponentCount())
            xyz[0], xyz[1], xyz[2] = v, rest[0], rest[1]
            return self._from_xyz(xyz)
        return self._from_xyz(_require_length(v, 3))

    def toString(self):
        return '%s (id=%d, model=%s)' % (self._name, self._id, self._model.toString())

    def _space_equals(self, other):
        return self._id == other._id and self._name == other._name and self._model is other._model

    def _space_hash(self):
        return jcollections._int32(31 * (31 * jcollections.jhash(self._name) + self._model.hashCode()) + self._id)

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return self._space_equals(other)

    def hashCode(self):
        return self._space_hash()

    def getDataSpace(self):
        for data_space in sorted(_DATA_SPACES):
            if _DATA_SPACES[data_space] == self._id:
                return data_space
        return _DATASPACE_UNKNOWN

    @staticmethod
    def connect(source, *arguments):
        if not arguments:
            return _connect_to_srgb(source, RenderIntent.PERCEPTUAL)
        if len(arguments) == 1:
            if isinstance(arguments[0], RenderIntent):
                return _connect_to_srgb(source, arguments[0])
            return _connect(source, arguments[0], RenderIntent.PERCEPTUAL)
        if len(arguments) == 2:
            return _connect(source, arguments[0], arguments[1])
        raise _no_overload('connect', 1 + len(arguments))

    @staticmethod
    def adapt(colorSpace, whitePoint, adaptation=_ABSENT):
        return _adapt(_require(colorSpace), whitePoint, Adaptation.BRADFORD if adaptation is _ABSENT else adaptation)

    @staticmethod
    def getFromDataSpace(dataSpace):
        index = _DATA_SPACES.get(int(dataSpace), -1)
        if index != -1:
            return color_space_for_id(index)
        return None

    @staticmethod
    def get(name):
        space = _NAMED_SPACES.get(_require(name).ordinal())
        if space is None:
            return _NAMED_SPACES[Named.SRGB.ordinal()]
        return space

    @staticmethod
    def match(toXYZD50, function):
        for space in list(_NAMED_SPACES.values()):
            if space.getModel() is Model.RGB:
                rgb = _adapt(space, _D50_XYZ, Adaptation.BRADFORD)
                if _compare_floats(toXYZD50, rgb._transform) and _compare_parameters(function, rgb._transfer_parameters):
                    return space
        return None

    @staticmethod
    def cctToXyz(cct):
        cct = int(cct)
        if cct < 1:
            raise _exc('java.lang.IllegalArgumentException', 'Temperature must be greater than 0')
        temperature = _f(cct)
        icct = _fdiv(1e3, temperature)
        icct2 = _f(icct * icct)
        if temperature <= 4000.0:
            x = _f(_f(_f(_f(0.179910) + _f(_f(0.8776956) * icct)) - _f(_f(0.2343589) * icct2)) - _f(_f(_f(0.2661239) * icct2) * icct))
        else:
            x = _f(_f(_f(_f(0.240390) + _f(_f(0.2226347) * icct)) + _f(_f(2.1070379) * icct2)) - _f(_f(_f(3.0258469) * icct2) * icct))
        x2 = _f(x * x)
        if temperature <= 2222.0:
            y = _f(_f(_f(_f(-0.20219683) + _f(_f(2.18555832) * x)) - _f(_f(1.34811020) * x2)) - _f(_f(_f(1.1063814) * x2) * x))
        elif temperature <= 4000.0:
            y = _f(_f(_f(_f(-0.16748867) + _f(_f(2.09137015) * x)) - _f(_f(1.37418593) * x2)) - _f(_f(_f(0.9549476) * x2) * x))
        else:
            y = _f(_f(_f(_f(-0.37001483) + _f(_f(3.75112997) * x)) - _f(_f(5.8733867) * x2)) + _f(_f(_f(3.0817580) * x2) * x))
        return _FLOAT_ARRAY(_xyy_to_xyz([x, y]))

    @staticmethod
    def chromaticAdaptation(adaptation, srcWhitePoint, dstWhitePoint):
        return _FLOAT_ARRAY(_public_chromatic_adaptation(adaptation, srcWhitePoint, dstWhitePoint))


@java_class('android.graphics.ColorSpace$Xyz')
class _Xyz(ColorSpace):
    def __init__(self, name, identifier):
        ColorSpace.__init__(self, name, Model.XYZ, identifier)

    def isWideGamut(self):
        return True

    def getMinValue(self, component):
        return Float32(-2.0)

    def getMaxValue(self, component):
        return Float32(2.0)

    def _to_xyz(self, v):
        for index in range(3):
            v[index] = Float32(_clamp(_f(v[index]), -2.0, 2.0))
        return v

    def _from_xyz(self, v):
        for index in range(3):
            v[index] = Float32(_clamp(_f(v[index]), -2.0, 2.0))
        return v


_LAB_A = _f(216.0 / 24389.0)
_LAB_B = _f(841.0 / 108.0)
_LAB_C = _f(4.0 / 29.0)
_LAB_D = _f(6.0 / 29.0)
_LAB_INVERSE_B = _fdiv(1.0, _LAB_B)


def _lab_inverse(value):
    return _f(_f(value * value) * value) if value > _LAB_D else _f(_LAB_INVERSE_B * _f(value - _LAB_C))


def _lab_forward(value):
    return _f(_pow(value, 1.0 / 3.0)) if value > _LAB_A else _f(_f(_LAB_B * value) + _LAB_C)


@java_class('android.graphics.ColorSpace$Lab')
class _Lab(ColorSpace):
    def __init__(self, name, identifier):
        ColorSpace.__init__(self, name, Model.LAB, identifier)

    def isWideGamut(self):
        return True

    def getMinValue(self, component):
        return Float32(0.0 if int(component) == 0 else -128.0)

    def getMaxValue(self, component):
        return Float32(100.0 if int(component) == 0 else 128.0)

    def _to_xyz(self, v):
        lightness = _clamp(_f(v[0]), 0.0, 100.0)
        a = _clamp(_f(v[1]), -128.0, 128.0)
        b = _clamp(_f(v[2]), -128.0, 128.0)
        fy = _f(_f(lightness + 16.0) / 116.0)
        fx = _f(fy + _f(a * _f(0.002)))
        fz = _f(fy - _f(b * _f(0.005)))
        v[0] = Float32(_f(_lab_inverse(fx) * _D50_XYZ[0]))
        v[1] = Float32(_f(_lab_inverse(fy) * _D50_XYZ[1]))
        v[2] = Float32(_f(_lab_inverse(fz) * _D50_XYZ[2]))
        return v

    def _from_xyz(self, v):
        fx = _lab_forward(_fdiv(_f(v[0]), _D50_XYZ[0]))
        fy = _lab_forward(_fdiv(_f(v[1]), _D50_XYZ[1]))
        fz = _lab_forward(_fdiv(_f(v[2]), _D50_XYZ[2]))
        v[0] = Float32(_clamp(_f(_f(116.0 * fy) - 16.0), 0.0, 100.0))
        v[1] = Float32(_clamp(_f(500.0 * _f(fx - fy)), -128.0, 128.0))
        v[2] = Float32(_clamp(_f(200.0 * _f(fy - fz)), -128.0, 128.0))
        return v


_OKLAB_M1 = _mul3x3([_f(value) for value in (0.8189330101, 0.0329845436, 0.0482003018, 0.3618667424, 0.9293118715, 0.2643662691,
                                             -0.1288597137, 0.0361456387, 0.6338517070)],
                    _public_chromatic_adaptation(Adaptation.BRADFORD, ILLUMINANT_D50, ILLUMINANT_D65))
_OKLAB_M2 = [_f(value) for value in (0.2104542553, 1.9779984951, 0.0259040371, 0.7936177850, -2.4285922050, 0.7827717662,
                                     -0.0040720468, 0.4505937099, -0.8086757660)]
_OKLAB_INVERSE_M1 = _inverse3x3(_OKLAB_M1)
_OKLAB_INVERSE_M2 = _inverse3x3(_OKLAB_M2)


@java_class('android.graphics.ColorSpace$OkLab')
class _OkLab(ColorSpace):
    def __init__(self, name, identifier):
        ColorSpace.__init__(self, name, Model.LAB, identifier)

    def isWideGamut(self):
        return True

    def getMinValue(self, component):
        return Float32(0.0 if int(component) == 0 else -0.5)

    def getMaxValue(self, component):
        return Float32(1.0 if int(component) == 0 else 0.5)

    def _to_xyz(self, v):
        v[0] = Float32(_clamp(_f(v[0]), 0.0, 1.0))
        v[1] = Float32(_clamp(_f(v[1]), -0.5, 0.5))
        v[2] = Float32(_clamp(_f(v[2]), -0.5, 0.5))
        _mul3x3_float3(_OKLAB_INVERSE_M2, v)
        for index in range(3):
            value = _f(v[index])
            v[index] = Float32(_f(_f(value * value) * value))
        return _mul3x3_float3(_OKLAB_INVERSE_M1, v)

    def _from_xyz(self, v):
        _mul3x3_float3(_OKLAB_M1, v)
        for index in range(3):
            v[index] = Float32(_f(math.cbrt(_f(v[index]))))
        return _mul3x3_float3(_OKLAB_M2, v)


def _is_gray(to_xyz):
    return len(to_xyz) == 9 and to_xyz[1] == 0 and to_xyz[2] == 0 and to_xyz[3] == 0 and to_xyz[5] == 0 and to_xyz[6] == 0 and to_xyz[7] == 0


def _compute_primaries(to_xyz):
    r = _mul3x3_float3(to_xyz, [1.0, 0.0, 0.0])
    g = _mul3x3_float3(to_xyz, [0.0, 1.0, 0.0])
    b = _mul3x3_float3(to_xyz, [0.0, 0.0, 1.0])
    r_sum = _f(_f(r[0] + r[1]) + r[2])
    g_sum = _f(_f(g[0] + g[1]) + g[2])
    b_sum = _f(_f(b[0] + b[1]) + b[2])
    return [_fdiv(r[0], r_sum), _fdiv(r[1], r_sum), _fdiv(g[0], g_sum), _fdiv(g[1], g_sum), _fdiv(b[0], b_sum), _fdiv(b[1], b_sum)]


def _compute_white_point(to_xyz):
    w = _mul3x3_float3(to_xyz, [1.0, 1.0, 1.0])
    total = _f(_f(w[0] + w[1]) + w[2])
    return [_fdiv(w[0], total), _fdiv(w[1], total)]


def _xy_primaries(primaries):
    if len(primaries) == 9:
        result = []
        for start in (0, 3, 6):
            total = _f(_f(primaries[start] + primaries[start + 1]) + primaries[start + 2])
            result.extend((_fdiv(primaries[start], total), _fdiv(primaries[start + 1], total)))
        return result
    return primaries[:6]


def _xy_white_point(white_point):
    if len(white_point) == 3:
        total = _f(_f(white_point[0] + white_point[1]) + white_point[2])
        return [_fdiv(white_point[0], total), _fdiv(white_point[1], total)]
    return white_point[:2]


def _compute_xyz_matrix(primaries, white_point):
    rx, ry, gx, gy, bx, by = primaries
    wx, wy = white_point
    one_rx_ry = _fdiv(_f(1.0 - rx), ry)
    one_gx_gy = _fdiv(_f(1.0 - gx), gy)
    one_bx_by = _fdiv(_f(1.0 - bx), by)
    one_wx_wy = _fdiv(_f(1.0 - wx), wy)
    rx_ry = _fdiv(rx, ry)
    gx_gy = _fdiv(gx, gy)
    bx_by = _fdiv(bx, by)
    wx_wy = _fdiv(wx, wy)
    blue_y = _fdiv(_f(_f(_f(one_wx_wy - one_rx_ry) * _f(gx_gy - rx_ry)) - _f(_f(wx_wy - rx_ry) * _f(one_gx_gy - one_rx_ry))),
                   _f(_f(_f(one_bx_by - one_rx_ry) * _f(gx_gy - rx_ry)) - _f(_f(bx_by - rx_ry) * _f(one_gx_gy - one_rx_ry))))
    green_y = _fdiv(_f(_f(wx_wy - rx_ry) - _f(blue_y * _f(bx_by - rx_ry))), _f(gx_gy - rx_ry))
    red_y = _f(_f(1.0 - green_y) - blue_y)
    red_scale = _fdiv(red_y, ry)
    green_scale = _fdiv(green_y, gy)
    blue_scale = _fdiv(blue_y, by)
    return [_f(red_scale * rx), red_y, _f(red_scale * _f(_f(1.0 - rx) - ry)),
            _f(green_scale * gx), green_y, _f(green_scale * _f(_f(1.0 - gx) - gy)),
            _f(blue_scale * bx), blue_y, _f(blue_scale * _f(_f(1.0 - bx) - by))]


def _area(primaries):
    rx, ry, gx, gy, bx, by = primaries[:6]
    determinant = _f(_f(_f(_f(_f(_f(rx * gy) + _f(ry * bx)) + _f(gx * by)) - _f(gy * bx)) - _f(ry * gx)) - _f(rx * by))
    result = _f(0.5 * determinant)
    return -result if result < 0.0 else result


def _cross(ax, ay, bx, by):
    return _f(_f(ax * by) - _f(ay * bx))


def _contains(first, second):
    p0 = [_f(first[index] - second[index]) for index in range(6)]
    if (_cross(p0[0], p0[1], _f(second[0] - second[4]), _f(second[1] - second[5])) < 0 or
            _cross(_f(second[0] - second[2]), _f(second[1] - second[3]), p0[0], p0[1]) < 0):
        return False
    if (_cross(p0[2], p0[3], _f(second[2] - second[0]), _f(second[3] - second[1])) < 0 or
            _cross(_f(second[2] - second[4]), _f(second[3] - second[5]), p0[2], p0[3]) < 0):
        return False
    if (_cross(p0[4], p0[5], _f(second[4] - second[2]), _f(second[5] - second[3])) < 0 or
            _cross(_f(second[4] - second[0]), _f(second[5] - second[1]), p0[4], p0[5]) < 0):
        return False
    return True


def _is_wide_gamut(primaries, minimum, maximum):
    return ((_fdiv(_area(primaries), _area(_NTSC_1953_PRIMARIES)) > _f(0.9) and _contains(primaries, _SRGB_PRIMARIES)) or
            (minimum < 0.0 and maximum > 1.0))


def _is_srgb(primaries, white_point, oetf, eotf, minimum, maximum, identifier):
    if identifier == 0:
        return True
    if not _compare_floats(primaries, _SRGB_PRIMARIES):
        return False
    if not _compare_floats(white_point, ILLUMINANT_D65):
        return False
    if minimum != 0.0 or maximum != 1.0:
        return False
    srgb = ColorSpace.get(Named.SRGB)
    srgb_oetf, srgb_eotf = srgb._oetf_function, srgb._eotf_function
    x = 0.0
    step = 1 / 255.0
    while x <= 1.0:
        if not abs(oetf(x) - srgb_oetf(x)) <= 1e-3:
            return False
        if not abs(eotf(x) - srgb_eotf(x)) <= 1e-3:
            return False
        x += step
    return True


@java_class('android.graphics.ColorSpace$Rgb')
class Rgb(ColorSpace):
    TransferParameters = TransferParameters

    def __init__(self, name, *arguments):
        count = len(arguments)
        if count == 2:
            to_xyz, function = arguments
            if isinstance(function, TransferParameters) or function is None:
                gray = _is_gray(_require(to_xyz))
                primaries = _GRAY_PRIMARIES if gray else _compute_primaries(_matrix(to_xyz))
                self._initialize_parameters(name, primaries, _compute_white_point(_matrix(to_xyz)), to_xyz if gray else None, function, _MIN_ID)
            else:
                self._initialize_gamma(name, _compute_primaries(_matrix(to_xyz)), _compute_white_point(_matrix(to_xyz)), float(function),
                                       0.0, 1.0, _MIN_ID)
        elif count == 3:
            first, second, third = arguments
            if second is not None and not isinstance(second, (list, tuple)):
                self._initialize(name, _compute_primaries(_matrix(first)), _compute_white_point(_matrix(first)), None, second, third,
                                 0.0, 1.0, None, _MIN_ID)
            elif isinstance(third, TransferParameters) or third is None:
                self._initialize_parameters(name, first, second, None, third, _MIN_ID)
            else:
                self._initialize_gamma(name, first, second, float(third), 0.0, 1.0, _MIN_ID)
        elif count == 6:
            primaries, white_point, oetf, eotf, minimum, maximum = arguments
            self._initialize(name, primaries, white_point, None, oetf, eotf, minimum, maximum, None, _MIN_ID)
        else:
            raise _no_overload('Rgb', 1 + count)

    def _initialize_parameters(self, name, primaries, white_point, transform, function, identifier):
        self._initialize(name, primaries, white_point, transform, _generate_oetf(_require(function)), _generate_eotf(function), 0.0, 1.0,
                         function, identifier)

    def _initialize_gamma(self, name, primaries, white_point, gamma, minimum, maximum, identifier):
        if gamma == 1.0:
            oetf = eotf = _IDENTITY
        else:
            oetf = _DoubleOperator(lambda x: _pow(0.0 if x < 0.0 else x, _div(1.0, gamma)))
            eotf = _DoubleOperator(lambda x: _pow(0.0 if x < 0.0 else x, gamma))
        parameters = TransferParameters(1.0, 0.0, 0.0, 0.0, gamma)
        self._initialize(name, primaries, white_point, None, oetf, eotf, minimum, maximum, parameters, identifier)

    def _initialize(self, name, primaries, white_point, transform, oetf, eotf, minimum, maximum, parameters, identifier):
        ColorSpace.__init__(self, name, Model.RGB, identifier)
        if primaries is None or len(primaries) not in (6, 9):
            raise _exc('java.lang.IllegalArgumentException',
                       "The color space's primaries must be defined as an array of 6 floats in xyY or 9 floats in XYZ")
        if white_point is None or len(white_point) not in (2, 3):
            raise _exc('java.lang.IllegalArgumentException',
                       "The color space's white point must be defined as an array of 2 floats in xyY or 3 float in XYZ")
        if oetf is None or eotf is None:
            raise _exc('java.lang.IllegalArgumentException', 'The transfer functions of a color space cannot be null')
        minimum, maximum = _f(minimum), _f(maximum)
        if minimum >= maximum:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid range: min=%s, max=%s; min must be strictly < max' % (
                float_string(minimum), float_string(maximum)))
        self._white_point = _xy_white_point(_read(white_point))
        self._primaries = _xy_primaries(_read(primaries))
        if transform is None:
            self._transform = _compute_xyz_matrix(self._primaries, self._white_point)
        else:
            if len(transform) != 9:
                raise _exc('java.lang.IllegalArgumentException', 'Transform must have 9 entries! Has %d' % len(transform))
            self._transform = _read(transform)
        self._inverse_transform = _inverse3x3(self._transform)
        self._oetf = oetf
        self._eotf = eotf
        oetf_function = _operator_function(oetf)
        eotf_function = _operator_function(eotf)
        self._oetf_function = oetf_function
        self._eotf_function = eotf_function
        self._min = minimum
        self._max = maximum

        def clamp(value):
            return minimum if value < minimum else maximum if value > maximum else value
        self._clamped_oetf_function = lambda value: clamp(oetf_function(value))
        self._clamped_eotf_function = lambda value: eotf_function(clamp(value))
        self._clamped_oetf = _DoubleOperator(self._clamped_oetf_function)
        self._clamped_eotf = _DoubleOperator(self._clamped_eotf_function)
        self._transfer_parameters = parameters
        self._wide_gamut = _is_wide_gamut(self._primaries, minimum, maximum)
        self._srgb = _is_srgb(self._primaries, self._white_point, oetf_function, eotf_function, minimum, maximum, identifier)

    def getWhitePoint(self, whitePoint=_ABSENT):
        if whitePoint is _ABSENT:
            return _FLOAT_ARRAY(self._white_point)
        if whitePoint is None:
            raise _exc('java.lang.NullPointerException', 'Attempt to write to null array')
        if len(whitePoint) < 2:
            raise _out_of_bounds(len(whitePoint), len(whitePoint))
        whitePoint[0] = Float32(self._white_point[0])
        whitePoint[1] = Float32(self._white_point[1])
        return whitePoint

    def getPrimaries(self, primaries=_ABSENT):
        return _copy_or_fill(self._primaries, primaries)

    def getTransform(self, transform=_ABSENT):
        return _copy_or_fill(self._transform, transform)

    def getInverseTransform(self, inverseTransform=_ABSENT):
        return _copy_or_fill(self._inverse_transform, inverseTransform)

    def getOetf(self):
        return self._clamped_oetf

    def getEotf(self):
        return self._clamped_eotf

    def getTransferParameters(self):
        parameters = self._transfer_parameters
        if parameters is not None and not parameters.equals(_BT2020_PQ_TRANSFER_PARAMETERS) and not parameters.equals(_BT2020_HLG_TRANSFER_PARAMETERS):
            return parameters
        return None

    def isSrgb(self):
        return self._srgb

    def isWideGamut(self):
        return self._wide_gamut

    def getMinValue(self, component):
        return Float32(self._min)

    def getMaxValue(self, component):
        return Float32(self._max)

    def toLinear(self, v, *rest):
        if rest:
            if len(rest) != 2:
                raise _no_overload('toLinear', 1 + len(rest))
            return self._apply(self._clamped_eotf_function, _FLOAT_ARRAY([v, rest[0], rest[1]]))
        return self._apply(self._clamped_eotf_function, _require_length(v, 3))

    def fromLinear(self, v, *rest):
        if rest:
            if len(rest) != 2:
                raise _no_overload('fromLinear', 1 + len(rest))
            return self._apply(self._clamped_oetf_function, _FLOAT_ARRAY([v, rest[0], rest[1]]))
        return self._apply(self._clamped_oetf_function, _require_length(v, 3))

    @staticmethod
    def _apply(function, v):
        v[0] = Float32(_f(function(_f(v[0]))))
        v[1] = Float32(_f(function(_f(v[1]))))
        v[2] = Float32(_f(function(_f(v[2]))))
        return v

    def _to_xyz(self, v):
        return _mul3x3_float3(self._transform, self._apply(self._clamped_eotf_function, v))

    def _from_xyz(self, v):
        return self._apply(self._clamped_oetf_function, _mul3x3_float3(self._inverse_transform, v))

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        if not self._space_equals(other):
            return False
        if not _same_float(other._min, self._min) or not _same_float(other._max, self._max):
            return False
        if not _floats_equal(self._white_point, other._white_point) or not _floats_equal(self._primaries, other._primaries):
            return False
        if self._transfer_parameters is not None:
            return self._transfer_parameters.equals(other._transfer_parameters)
        if other._transfer_parameters is None:
            return True
        if not jcollections.jequals(self._oetf, other._oetf):
            return False
        return jcollections.jequals(self._eotf, other._eotf)

    def hashCode(self):
        result = self._space_hash()
        result = 31 * result + _floats_hash(self._white_point)
        result = 31 * result + _floats_hash(self._primaries)
        result = 31 * result + (_float_bits(self._min) if self._min != 0.0 else 0)
        result = 31 * result + (_float_bits(self._max) if self._max != 0.0 else 0)
        result = 31 * result + (self._transfer_parameters.hashCode() if self._transfer_parameters is not None else 0)
        if self._transfer_parameters is None:
            result = 31 * result + jcollections.jhash(self._oetf)
            result = 31 * result + jcollections.jhash(self._eotf)
        return jcollections._int32(result)


def _rgb(name, primaries, white_point, transform, oetf, eotf, minimum, maximum, parameters, identifier):
    space = Rgb.__new__(Rgb)
    space._initialize(name, primaries, white_point, transform, oetf, eotf, minimum, maximum, parameters, identifier)
    return space


def _rgb_with_parameters(name, primaries, white_point, function, identifier):
    space = Rgb.__new__(Rgb)
    space._initialize_parameters(name, primaries, white_point, None, function, identifier)
    return space


def _rgb_with_gamma(name, primaries, white_point, gamma, minimum, maximum, identifier):
    space = Rgb.__new__(Rgb)
    space._initialize_gamma(name, primaries, white_point, gamma, minimum, maximum, identifier)
    return space


def _connector_transform(source, destination, intent):
    if intent is not RenderIntent.ABSOLUTE:
        return None
    source_rgb = source.getModel() is Model.RGB
    destination_rgb = destination.getModel() is Model.RGB
    if source_rgb and destination_rgb:
        return None
    if source_rgb or destination_rgb:
        rgb = source if source_rgb else destination
        source_xyz = _xyy_to_xyz(rgb._white_point) if source_rgb else _D50_XYZ
        destination_xyz = _xyy_to_xyz(rgb._white_point) if destination_rgb else _D50_XYZ
        return [_fdiv(source_xyz[0], destination_xyz[0]), _fdiv(source_xyz[1], destination_xyz[1]), _fdiv(source_xyz[2], destination_xyz[2])]
    return None


def _rgb_connector_transform(source, destination, intent):
    if _compare_floats(source._white_point, destination._white_point):
        return _mul3x3(destination._inverse_transform, source._transform)
    transform = source._transform
    inverse_transform = destination._inverse_transform
    source_xyz = _xyy_to_xyz(source._white_point)
    destination_xyz = _xyy_to_xyz(destination._white_point)
    if not _compare_floats(source._white_point, ILLUMINANT_D50):
        source_adaptation = _chromatic_adaptation(Adaptation.BRADFORD._transform, source_xyz, list(_D50_XYZ))
        transform = _mul3x3(source_adaptation, source._transform)
    if not _compare_floats(destination._white_point, ILLUMINANT_D50):
        destination_adaptation = _chromatic_adaptation(Adaptation.BRADFORD._transform, destination_xyz, list(_D50_XYZ))
        inverse_transform = _inverse3x3(_mul3x3(destination_adaptation, destination._transform))
    if intent is RenderIntent.ABSOLUTE:
        transform = _mul3x3_diag([_fdiv(source_xyz[0], destination_xyz[0]), _fdiv(source_xyz[1], destination_xyz[1]),
                                  _fdiv(source_xyz[2], destination_xyz[2])], transform)
    return _mul3x3(inverse_transform, transform)


@java_class('android.graphics.ColorSpace$Connector')
class Connector(JavaObject):
    def __init__(self, source, destination, intent):
        transform_source = _adapt(source, _D50_XYZ, Adaptation.BRADFORD) if _require(source).getModel() is Model.RGB else source
        transform_destination = _adapt(destination, _D50_XYZ, Adaptation.BRADFORD) if _require(destination).getModel() is Model.RGB else destination
        self._setup(source, destination, transform_source, transform_destination, intent, _connector_transform(source, destination, intent))

    def _setup(self, source, destination, transform_source, transform_destination, intent, transform):
        self._source = source
        self._destination = destination
        self._transform_source = transform_source
        self._transform_destination = transform_destination
        self._intent = intent
        self._transform = transform

    def getSource(self):
        return self._source

    def getDestination(self):
        return self._destination

    def getRenderIntent(self):
        return self._intent

    def transform(self, v, *rest):
        if rest:
            if len(rest) != 2:
                raise _no_overload('transform', 1 + len(rest))
            return self._transform_values(_FLOAT_ARRAY([v, rest[0], rest[1]]))
        return self._transform_values(v)

    def _transform_values(self, v):
        xyz = self._transform_source._to_xyz(_require_length(v, 3))
        if self._transform is not None:
            for index in range(3):
                xyz[index] = Float32(_f(_f(xyz[index]) * self._transform[index]))
        return self._transform_destination._from_xyz(xyz)


@java_class('android.graphics.ColorSpace$Connector$Rgb')
class _RgbConnector(Connector):
    def __init__(self, source, destination, intent):
        self._setup(source, destination, source, destination, intent, None)
        self._rgb_source = source
        self._rgb_destination = destination
        self._rgb_transform = _rgb_connector_transform(source, destination, intent)

    def _transform_values(self, rgb):
        _require_length(rgb, 3)
        Rgb._apply(self._rgb_source._clamped_eotf_function, rgb)
        _mul3x3_float3(self._rgb_transform, rgb)
        return Rgb._apply(self._rgb_destination._clamped_oetf_function, rgb)


@java_class('android.graphics.ColorSpace$Connector$1')
class _IdentityConnector(Connector):
    def _transform_values(self, v):
        return v


ColorSpace.Rgb = Rgb
ColorSpace.Connector = Connector


def _register(named, space, data_space=None):
    _NAMED_SPACES[named.ordinal()] = space
    if data_space is not None:
        _DATA_SPACES[data_space] = named.ordinal()


_register(Named.SRGB, _rgb_with_parameters('sRGB IEC61966-2.1', _SRGB_PRIMARIES, ILLUMINANT_D65, _SRGB_TRANSFER_PARAMETERS,
                                           Named.SRGB.ordinal()), _DATASPACE_SRGB)
_register(Named.LINEAR_SRGB, _rgb_with_gamma('sRGB IEC61966-2.1 (Linear)', _SRGB_PRIMARIES, ILLUMINANT_D65, 1.0, 0.0, 1.0,
                                             Named.LINEAR_SRGB.ordinal()), _DATASPACE_SRGB_LINEAR)
_register(Named.EXTENDED_SRGB, _rgb('scRGB-nl IEC 61966-2-2:2003', _SRGB_PRIMARIES, ILLUMINANT_D65, None,
                                    _DoubleOperator(lambda x: _abs_rcp_response(x, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045, 2.4)),
                                    _DoubleOperator(lambda x: _abs_response(x, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045, 2.4)),
                                    -0.799, 2.399, _SRGB_TRANSFER_PARAMETERS, Named.EXTENDED_SRGB.ordinal()), _DATASPACE_SCRGB)
_register(Named.LINEAR_EXTENDED_SRGB, _rgb_with_gamma('scRGB IEC 61966-2-2:2003', _SRGB_PRIMARIES, ILLUMINANT_D65, 1.0, -0.5, 7.499,
                                                      Named.LINEAR_EXTENDED_SRGB.ordinal()), _DATASPACE_SCRGB_LINEAR)
_register(Named.BT709, _rgb_with_parameters('Rec. ITU-R BT.709-5', _SRGB_PRIMARIES, ILLUMINANT_D65, _SMPTE_170M_TRANSFER_PARAMETERS,
                                            Named.BT709.ordinal()), _DATASPACE_BT709)
_register(Named.BT2020, _rgb_with_parameters('Rec. ITU-R BT.2020-1', _BT2020_PRIMARIES, ILLUMINANT_D65,
                                             TransferParameters(1 / 1.0993, 0.0993 / 1.0993, 1 / 4.5, 0.08145, 1 / 0.45),
                                             Named.BT2020.ordinal()), _DATASPACE_BT2020)
_register(Named.DCI_P3, _rgb_with_gamma('SMPTE RP 431-2-2007 DCI (P3)', _DCI_P3_PRIMARIES, _FLOAT_ARRAY([0.314, 0.351]), 2.6, 0.0, 1.0,
                                        Named.DCI_P3.ordinal()), _DATASPACE_DCI_P3)
_register(Named.DISPLAY_P3, _rgb_with_parameters('Display P3', _DCI_P3_PRIMARIES, ILLUMINANT_D65, _SRGB_TRANSFER_PARAMETERS,
                                                 Named.DISPLAY_P3.ordinal()), _DATASPACE_DISPLAY_P3)
_register(Named.NTSC_1953, _rgb_with_parameters('NTSC (1953)', _NTSC_1953_PRIMARIES, ILLUMINANT_C, _SMPTE_170M_TRANSFER_PARAMETERS,
                                                Named.NTSC_1953.ordinal()))
_register(Named.SMPTE_C, _rgb_with_parameters('SMPTE-C RGB', _FLOAT_ARRAY([0.630, 0.340, 0.310, 0.595, 0.155, 0.070]), ILLUMINANT_D65,
                                              _SMPTE_170M_TRANSFER_PARAMETERS, Named.SMPTE_C.ordinal()))
_register(Named.ADOBE_RGB, _rgb_with_gamma('Adobe RGB (1998)', _FLOAT_ARRAY([0.64, 0.33, 0.21, 0.71, 0.15, 0.06]), ILLUMINANT_D65, 2.2,
                                           0.0, 1.0, Named.ADOBE_RGB.ordinal()), _DATASPACE_ADOBE_RGB)
_register(Named.PRO_PHOTO_RGB, _rgb_with_parameters('ROMM RGB ISO 22028-2:2013', _FLOAT_ARRAY([0.7347, 0.2653, 0.1596, 0.8404, 0.0366, 0.0001]),
                                                    ILLUMINANT_D50, TransferParameters(1.0, 0.0, 1 / 16.0, 0.031248, 1.8),
                                                    Named.PRO_PHOTO_RGB.ordinal()))
_register(Named.ACES, _rgb_with_gamma('SMPTE ST 2065-1:2012 ACES', _FLOAT_ARRAY([0.73470, 0.26530, 0.0, 1.0, 0.00010, -0.0770]),
                                      ILLUMINANT_D60, 1.0, -65504.0, 65504.0, Named.ACES.ordinal()))
_register(Named.ACESCG, _rgb_with_gamma('Academy S-2014-004 ACEScg', _FLOAT_ARRAY([0.713, 0.293, 0.165, 0.830, 0.128, 0.044]),
                                        ILLUMINANT_D60, 1.0, -65504.0, 65504.0, Named.ACESCG.ordinal()))
_register(Named.CIE_XYZ, _Xyz('Generic XYZ', Named.CIE_XYZ.ordinal()))
_register(Named.CIE_LAB, _Lab('Generic L*a*b*', Named.CIE_LAB.ordinal()))
_register(Named.BT2020_HLG, _rgb('Hybrid Log Gamma encoding', _BT2020_PRIMARIES, ILLUMINANT_D65, None,
                                 _DoubleOperator(lambda x: _hlg_oetf(_BT2020_HLG_TRANSFER_PARAMETERS, x)),
                                 _DoubleOperator(lambda x: _hlg_eotf(_BT2020_HLG_TRANSFER_PARAMETERS, x)),
                                 0.0, 1.0, _BT2020_HLG_TRANSFER_PARAMETERS, Named.BT2020_HLG.ordinal()), _DATASPACE_BT2020_HLG)
_register(Named.BT2020_PQ, _rgb('Perceptual Quantizer encoding', _BT2020_PRIMARIES, ILLUMINANT_D65, None,
                                _DoubleOperator(lambda x: _st2048_oetf(_BT2020_PQ_TRANSFER_PARAMETERS, x)),
                                _DoubleOperator(lambda x: _st2048_eotf(_BT2020_PQ_TRANSFER_PARAMETERS, x)),
                                0.0, 1.0, _BT2020_PQ_TRANSFER_PARAMETERS, Named.BT2020_PQ.ordinal()), _DATASPACE_BT2020_PQ)
_register(Named.OK_LAB, _OkLab('Oklab', Named.OK_LAB.ordinal()))


def bitmap_color_space(config):
    name = _require(config).name()
    if name == 'ALPHA_8':
        return None
    if name == 'RGBA_F16':
        return ColorSpace.get(Named.LINEAR_EXTENDED_SRGB)
    return ColorSpace.get(Named.SRGB)


def to_srgb_argb(color):
    from onegram.emulation.android_graphics_color import Color
    if Color.colorSpace(color).getModel() is not Model.RGB:
        raise _exc('java.lang.IllegalArgumentException', 'colorSpace must be an RGB color space')
    return Color.toArgb(color)
