#include "style/transform_animation.h"

#include "css/value_parser.h"
#include "style/style_types.h"

namespace mh::style {

namespace {

using css::Keyword;
using css::Unit;
using css::Value;
using css::ValueKind;

constexpr double pi = 3.14159265358979323846;
double blend(double a, double b, double p) { return (1 - p) * a + p * b; }

struct Vec3 {
    double x, y, z;
    Vec3 operator+(Vec3 v) const { return { x + v.x, y + v.y, z + v.z }; }
    Vec3 operator-(Vec3 v) const { return { x - v.x, y - v.y, z - v.z }; }
    Vec3 operator*(double v) const { return { x * v, y * v, z * v }; }
    double dot(Vec3 v) const { return x * v.x + y * v.y + z * v.z; }
    Vec3 cross(Vec3 v) const { return { y * v.z - z * v.y, z * v.x - x * v.z, x * v.y - y * v.x }; }
    double magnitude() const { return sqrt(dot(*this)); }
};

struct Quaternion {
    Vec3 axis;
    double w;
};

struct Decomposition {
    Vec3 translation;
    Vec3 scale;
    Vec3 skew;
    Quaternion rotation;
    double perspective[4];
};

Quaternion quaternion(const Vec3& a, const Vec3& b, const Vec3& c)
{
    const auto trace = a.x + b.y + c.z;
    if (trace > 0) {
        const auto s = 2 * sqrt(trace + 1);
        return { { (b.z - c.y) / s, (c.x - a.z) / s, (a.y - b.x) / s }, s / 4 };
    }
    if (a.x >= b.y && a.x >= c.z) {
        const auto s = 2 * sqrt(1 + a.x - b.y - c.z);
        return { { s / 4, (b.x + a.y) / s, (c.x + a.z) / s }, (b.z - c.y) / s };
    }
    if (b.y >= c.z) {
        const auto s = 2 * sqrt(1 + b.y - a.x - c.z);
        return { { (b.x + a.y) / s, s / 4, (c.y + b.z) / s }, (c.x - a.z) / s };
    }
    const auto s = 2 * sqrt(1 + c.z - a.x - b.y);
    return { { (c.x + a.z) / s, (c.y + b.z) / s, s / 4 }, (a.y - b.x) / s };
}

bool decompose(const SpatialTransform& matrix, Decomposition& d)
{
    const auto* m = matrix.values;
    if (!m[15] || !isfinite(m[15]))
        return false;
    const double inverse = 1.0 / m[15];
    Vec3 a { m[0] * inverse, m[1] * inverse, m[2] * inverse };
    Vec3 b { m[4] * inverse, m[5] * inverse, m[6] * inverse };
    Vec3 c { m[8] * inverse, m[9] * inverse, m[10] * inverse };
    d.translation = { m[12] * inverse, m[13] * inverse, m[14] * inverse };
    const auto determinant = a.dot(b.cross(c));
    if (!determinant || !isfinite(determinant))
        return false;
    const auto perspective = (b.cross(c) * m[3] + c.cross(a) * m[7] + a.cross(b) * m[11]) * (inverse / determinant);
    d.perspective[0] = perspective.x;
    d.perspective[1] = perspective.y;
    d.perspective[2] = perspective.z;
    d.perspective[3] = 1 - perspective.dot(d.translation);

    d.scale.x = a.magnitude();
    a = a * (1 / d.scale.x);
    d.skew.x = a.dot(b);
    b = b - a * d.skew.x;
    d.scale.y = b.magnitude();
    b = b * (1 / d.scale.y);
    d.skew.x /= d.scale.y;
    d.skew.y = a.dot(c);
    c = c - a * d.skew.y;
    d.skew.z = b.dot(c);
    c = c - b * d.skew.z;
    d.scale.z = c.magnitude();
    c = c * (1 / d.scale.z);
    d.skew.y /= d.scale.z;
    d.skew.z /= d.scale.z;
    if (determinant < 0) {
        d.scale = d.scale * -1;
        a = a * -1;
        b = b * -1;
        c = c * -1;
    }
    d.rotation = quaternion(a, b, c);
    return true;
}

Quaternion slerp(Quaternion a, Quaternion b, double progress)
{
    auto dot = a.axis.dot(b.axis) + a.w * b.w;
    if (dot < 0) {
        b.axis = b.axis * -1;
        b.w = -b.w;
        dot = -dot;
    }
    double first = 1 - progress;
    double last = progress;
    if (dot < 0.999999) {
        const auto angle = acos(fmax(-1, fmin(1, dot)));
        first = sin((1 - progress) * angle) / sin(angle);
        last = sin(progress * angle) / sin(angle);
    }
    Quaternion result { a.axis * first + b.axis * last, a.w * first + b.w * last };
    const auto norm = sqrt(result.axis.dot(result.axis) + result.w * result.w);
    return norm ? Quaternion { result.axis * (1 / norm), result.w / norm } : Quaternion { { 0, 0, 0 }, 1 };
}

SpatialTransform compose(const Decomposition& d)
{
    SpatialTransform projection;
    for (u32 i = 0; i < 4; ++i)
        projection.values[4 * i + 3] = d.perspective[i];
    SpatialTransform skew;
    skew.values[4] = d.skew.x;
    skew.values[8] = d.skew.y;
    skew.values[9] = d.skew.z;
    const auto& r = d.rotation.axis;
    const auto& w = d.rotation.w;
    return projection * SpatialTransform::translation(d.translation.x, d.translation.y, d.translation.z)
        * SpatialTransform::rotation(r.x, r.y, r.z, 2 * atan2(r.magnitude(), w))
        * skew * SpatialTransform::scale(d.scale.x, d.scale.y, d.scale.z);
}

bool flat(const SpatialTransform& m)
{
    const auto* a = m.values;
    return !a[2] && !a[3] && !a[6] && !a[7] && !a[8] && !a[9] && a[10] == 1
        && !a[11] && !a[14] && a[15] == 1;
}

struct Decomposition2D {
    double angle, xScale, yScale, skew, x, y;
};

bool decompose2D(const SpatialTransform& m, Decomposition2D& value)
{
    const auto a = m.values[0], b = m.values[1], c = m.values[4], d = m.values[5];
    const double det = double(a) * d - double(b) * c;
    if (!det || !isfinite(det))
        return false;
    double x = hypot(a, b);
    const double y = det / x;
    value = { atan2(b, a), x, y, (double(a) * c + double(b) * d) / (x * x), m.values[12], m.values[13] };
    return true;
}

struct TransformList {
    const Value* items;
    u32 count;

    explicit TransformList(const Value* value)
        : items(value && value->kind == ValueKind::List ? value->items() : value)
        , count(!value || value->isKeyword(Keyword::None) ? 0 : value->kind == ValueKind::List ? value->count : 1)
    {
    }
};

enum class Primitive { Translate, Scale, Rotate, Skew, Perspective, Matrix };

Primitive primitive(Keyword name)
{
    switch (name) {
    case Keyword::Translate: case Keyword::Translatex: case Keyword::Translatey: case Keyword::Translatez: case Keyword::Translate3d:
        return Primitive::Translate;
    case Keyword::Scale: case Keyword::Scalex: case Keyword::Scaley: case Keyword::Scalez: case Keyword::Scale3d:
        return Primitive::Scale;
    case Keyword::Rotate: case Keyword::Rotatex: case Keyword::Rotatey: case Keyword::Rotatez: case Keyword::Rotate3d:
        return Primitive::Rotate;
    case Keyword::Skew: case Keyword::Skewx: case Keyword::Skewy:
        return Primitive::Skew;
    case Keyword::Perspective:
        return Primitive::Perspective;
    default:
        return Primitive::Matrix;
    }
}

bool threeDimensional(Keyword name)
{
    switch (name) {
    case Keyword::Translatez: case Keyword::Translate3d: case Keyword::Scalez: case Keyword::Scale3d:
    case Keyword::Rotatex: case Keyword::Rotatey: case Keyword::Rotatez: case Keyword::Rotate3d:
    case Keyword::Perspective: case Keyword::Matrix3d:
        return true;
    default:
        return false;
    }
}

void components(const Value* value, Primitive family, Value* output)
{
    const auto zero = Value::dimension(0, Unit::Px);
    const auto angle = Value::dimension(0, Unit::Deg);
    for (u32 i = 0; i < 3; ++i)
        output[i] = family == Primitive::Translate ? zero : Value::numberValue(family == Primitive::Scale || (family == Primitive::Rotate && i == 2) ? 1 : 0);
    output[3] = angle;
    if (family == Primitive::Skew)
        output[0] = output[1] = angle;
    if (!value)
        return;
    const auto* args = value->items();
    switch (value->functionName()) {
    case Keyword::Translatex: case Keyword::Scalex: case Keyword::Skewx: output[0] = args[0]; break;
    case Keyword::Translatey: case Keyword::Scaley: case Keyword::Skewy: output[1] = args[0]; break;
    case Keyword::Translatez: case Keyword::Scalez: output[2] = args[0]; break;
    case Keyword::Rotatex: output[0] = Value::numberValue(1); output[2] = Value::numberValue(0); output[3] = args[0]; break;
    case Keyword::Rotatey: output[1] = Value::numberValue(1); output[2] = Value::numberValue(0); output[3] = args[0]; break;
    case Keyword::Rotate: case Keyword::Rotatez: output[3] = args[0]; break;
    default:
        for (u32 i = 0; i < value->count && i < 4; ++i)
            output[i] = args[i];
        if (family == Primitive::Scale && value->count == 1)
            output[1] = args[0];
        break;
    }
}

Value mixedLengthPercentage(Arena& arena, const Value& a, const Value& b, double p, double firstWeight = 1)
{
    if (p == 0 && firstWeight == 1) return a;
    if (p == 1 && firstWeight == 1) return b;
    if (a.kind != ValueKind::Calc && b.kind != ValueKind::Calc && a.unit == b.unit)
        return Value::dimension((firstWeight - p) * a.number + p * b.number, a.unit);
    using css::CalcNode;
    using css::CalcOp;
    auto product = [&](const Value& v, double weight) {
        const auto* source = v.kind == ValueKind::Calc ? static_cast<const css::CalcValue*>(v.pointer)->root
            : arena.make<CalcNode>(CalcNode { nullptr, v, 0, CalcOp::Leaf, 0 });
        auto** children = arena.makeArray<const CalcNode*>(2);
        children[0] = source;
        children[1] = arena.make<CalcNode>(CalcNode { nullptr, Value::numberValue(weight), 0, CalcOp::Leaf, 0 });
        return arena.make<CalcNode>(CalcNode { children, {}, 2, CalcOp::Product, 0 });
    };
    auto** parts = arena.makeArray<const CalcNode*>(2);
    parts[0] = product(a, firstWeight - p);
    parts[1] = product(b, p);
    auto* root = arena.make<CalcNode>(CalcNode { parts, {}, 2, CalcOp::Sum, 0 });
    auto percent = [](const Value& v) {
        return v.unit == Unit::Percent || (v.kind == ValueKind::Calc && static_cast<const css::CalcValue*>(v.pointer)->hasPercent);
    };
    auto result = Value {};
    result.kind = ValueKind::Calc;
    result.pointer = arena.make<css::CalcValue>(css::CalcValue { root, css::UnitCategory::Length, percent(a) || percent(b), false });
    return result;
}

bool interpolatePrimitive(Arena& arena, const Value* a, const Value* b, double p, Value& result)
{
    const auto name = a ? a->functionName() : b->functionName();
    const auto family = primitive(name);
    if (family == Primitive::Matrix || (b && primitive(b->functionName()) != family))
        return false;
    const bool spatial = (a && threeDimensional(a->functionName())) || (b && threeDimensional(b->functionName()));
    if (family == Primitive::Perspective) {
        auto reciprocal = [](const Value* value) {
            return !value || value->items()[0].isKeyword(Keyword::None) ? 0.0 : 1.0 / fmax(1, value->items()[0].number);
        };
        const auto inverse = blend(reciprocal(a), reciprocal(b), p);
        Value value = inverse > 0 ? Value::dimension(1 / inverse, Unit::Px) : Value::keyword(Keyword::None);
        result = css::makeFunction(arena, Keyword::Perspective, &value, 1);
        return true;
    }
    Value first[4], last[4], output[4];
    components(a, family, first);
    components(b, family, last);
    Keyword function;
    u32 count = spatial ? 3 : 2;
    switch (family) {
    case Primitive::Translate:
        for (u32 i = 0; i < count; ++i)
            output[i] = mixedLengthPercentage(arena, first[i], last[i], p);
        function = spatial ? Keyword::Translate3d : Keyword::Translate;
        break;
    case Primitive::Scale:
        for (u32 i = 0; i < count; ++i)
            output[i] = Value::numberValue(blend(first[i].number, last[i].number, p));
        function = spatial ? Keyword::Scale3d : Keyword::Scale;
        break;
    case Primitive::Skew:
        for (u32 i = 0; i < 2; ++i)
            output[i] = Value::dimension(blend(first[i].number, last[i].number, p), Unit::Deg);
        function = Keyword::Skew;
        break;
    case Primitive::Rotate: {
        if (!a) for (u32 i = 0; i < 3; ++i) first[i] = last[i];
        if (!b) for (u32 i = 0; i < 3; ++i) last[i] = first[i];
        Vec3 ax { first[0].number, first[1].number, first[2].number };
        Vec3 bx { last[0].number, last[1].number, last[2].number };
        ax = ax.magnitude() ? ax * (1 / ax.magnitude()) : Vec3 { 0, 0, 1 };
        bx = bx.magnitude() ? bx * (1 / bx.magnitude()) : Vec3 { 0, 0, 1 };
        const double angles[] { first[3].number, last[3].number };
        if (ax.dot(bx) > .999999) {
            output[0] = Value::numberValue(ax.x);
            output[1] = Value::numberValue(ax.y);
            output[2] = Value::numberValue(ax.z);
            output[3] = Value::dimension(blend(angles[0], angles[1], p), Unit::Deg);
        } else {
            const auto at = angles[0] * pi / 360, bt = angles[1] * pi / 360;
            const auto q = slerp({ ax * sin(at), cos(at) }, { bx * sin(bt), cos(bt) }, p);
            output[0] = Value::numberValue(q.axis.x);
            output[1] = Value::numberValue(q.axis.y);
            output[2] = Value::numberValue(q.axis.z);
            output[3] = Value::dimension(atan2(q.axis.magnitude(), q.w) * 360 / pi, Unit::Deg);
        }
        if (!spatial)
            output[0] = output[3];
        function = spatial ? Keyword::Rotate3d : Keyword::Rotate;
        count = spatial ? 4 : 1;
        break;
    }
    default:
        return false;
    }
    result = css::makeFunction(arena, function, output, count);
    return true;
}

bool accumulatePrimitive(Arena& arena, const Value* a, const Value* b, Value& result)
{
    if (!a || !b) {
        result = a ? *a : *b;
        return true;
    }
    const auto family = primitive(a->functionName());
    if (family != primitive(b->functionName()) || family == Primitive::Matrix || family == Primitive::Perspective)
        return false;
    Value left[4], right[4], output[4];
    components(a, family, left);
    components(b, family, right);
    const bool spatial = threeDimensional(a->functionName()) || threeDimensional(b->functionName());
    u32 count = spatial ? 3 : 2;
    Keyword function;
    if (family == Primitive::Translate) {
        for (u32 i = 0; i < count; ++i)
            output[i] = mixedLengthPercentage(arena, left[i], right[i], 1, 2);
        function = spatial ? Keyword::Translate3d : Keyword::Translate;
    } else if (family == Primitive::Scale) {
        for (u32 i = 0; i < count; ++i)
            output[i] = Value::numberValue(left[i].number + right[i].number - 1);
        function = spatial ? Keyword::Scale3d : Keyword::Scale;
    } else if (family == Primitive::Skew) {
        for (u32 i = 0; i < count; ++i)
            output[i] = Value::dimension(left[i].number + right[i].number, Unit::Deg);
        function = Keyword::Skew;
    } else {
        if (!spatial) {
            output[0] = Value::dimension(left[3].number + right[3].number, Unit::Deg);
            result = css::makeFunction(arena, Keyword::Rotate, output, 1);
            return true;
        }
        Vec3 ax { left[0].number, left[1].number, left[2].number };
        Vec3 bx { right[0].number, right[1].number, right[2].number };
        const auto aNorm = ax.magnitude(), bNorm = bx.magnitude();
        if (!aNorm || !bNorm) {
            result = aNorm ? *a : *b;
            return true;
        }
        ax = ax * (1 / aNorm);
        bx = bx * (1 / bNorm);
        double angle;
        if (fabs(ax.dot(bx)) > .999999) {
            angle = (left[3].number + (ax.dot(bx) < 0 ? -right[3].number : right[3].number));
        } else {
            const auto alpha = left[3].number * pi / 360, beta = right[3].number * pi / 360;
            const auto av = ax * sin(alpha), bv = bx * sin(beta);
            ax = av * cos(beta) + bv * cos(alpha) + av.cross(bv);
            angle = atan2(ax.magnitude(), cos(alpha) * cos(beta) - av.dot(bv)) * 360 / pi;
        }
        output[0] = Value::numberValue(ax.x);
        output[1] = Value::numberValue(ax.y);
        output[2] = Value::numberValue(ax.z);
        output[3] = Value::dimension(angle, Unit::Deg);
        function = Keyword::Rotate3d;
        count = 4;
    }
    result = css::makeFunction(arena, function, output, count);
    return true;
}

}

SpatialTransform resolveInterpolatedTransform(const SpatialTransform& a, const SpatialTransform& b, double progress)
{
    if (progress == 0) return a;
    if (progress == 1) return b;
    if (flat(a) && flat(b)) {
        Decomposition2D first, last;
        if (!decompose2D(a, first) || !decompose2D(b, last))
            return progress < .5 ? a : b;
        if (first.angle - last.angle > pi) last.angle += 2 * pi;
        if (last.angle - first.angle > pi) first.angle += 2 * pi;
        SpatialTransform skew;
        skew.values[4] = blend(first.skew, last.skew, progress);
        return SpatialTransform::translation(blend(first.x, last.x, progress), blend(first.y, last.y, progress))
            * SpatialTransform::rotation(0, 0, 1, blend(first.angle, last.angle, progress))
            * SpatialTransform::scale(blend(first.xScale, last.xScale, progress), blend(first.yScale, last.yScale, progress)) * skew;
    }
    Decomposition first, last, result;
    if (!decompose(a, first) || !decompose(b, last))
        return progress < .5 ? a : b;
    result.translation = first.translation * (1 - progress) + last.translation * progress;
    result.scale = first.scale * (1 - progress) + last.scale * progress;
    result.skew = first.skew * (1 - progress) + last.skew * progress;
    for (u32 i = 0; i < 4; ++i)
        result.perspective[i] = blend(first.perspective[i], last.perspective[i], progress);
    result.rotation = slerp(first.rotation, last.rotation, progress);
    return compose(result);
}

bool interpolateTransform(Arena& arena, const Value* first, const Value* last, const Value* underlying,
    double progress, Keyword composition, Value& result)
{
    const TransformList a(first), b(last), base(underlying);
    if (!a.count && !b.count)
        return false;
    Vector<Value, Pool::Style> output;
    if (composition == Keyword::Add) {
        for (u32 i = 0; i < base.count; ++i)
            output.push(base.items[i]);
    }
    const auto count = a.count > b.count ? a.count : b.count;
    for (u32 i = 0; i < count; ++i) {
        const auto* left = i < a.count ? &a.items[i] : nullptr;
        const auto* right = i < b.count ? &b.items[i] : nullptr;
        Value value;
        if (!interpolatePrimitive(arena, left, right, progress, value)) {
            const Value args[] {
                left ? css::makeList(arena, left, a.count - i, css::ListSeparator::Space) : Value::keyword(Keyword::None),
                right ? css::makeList(arena, right, b.count - i, css::ListSeparator::Space) : Value::keyword(Keyword::None),
                Value::numberValue(progress)
            };
            output.push(css::makeFunction(arena, Keyword::Invalid, args, 3));
            break;
        }
        output.push(value);
    }
    if (composition == Keyword::Accumulate && base.count) {
        Vector<Value, Pool::Style> accumulated;
        const auto length = output.size() > base.count ? output.size() : base.count;
        for (u32 i = 0; i < length; ++i) {
            const auto* left = i < base.count ? &base.items[i] : nullptr;
            const auto* right = i < output.size() ? &output[i] : nullptr;
            Value value;
            if (accumulatePrimitive(arena, left, right, value)) {
                accumulated.push(value);
                continue;
            }
            for (u32 index = i; index < base.count; ++index)
                accumulated.push(base.items[index]);
            for (u32 index = i; index < output.size(); ++index)
                accumulated.push(output[index]);
            break;
        }
        output = move(accumulated);
    }
    result = css::makeList(arena, output.data(), static_cast<u32>(output.size()), css::ListSeparator::Space);
    return true;
}

}
