#pragma once

#include "base/arena.h"
#include "css/property_data.h"
#include "css/syntax.h"

namespace mh::css {

enum class Unit : u8 {
    Number,
    Percent,
    Px,
    Em,
    Rem,
    Ex,
    Rex,
    Ch,
    Rch,
    Cap,
    Rcap,
    Ic,
    Ric,
    Lh,
    Rlh,
    Vw,
    Vh,
    Svh,
    Dvh,
    Vmin,
    Vmax,
    Vi,
    Vb,
    Cqw,
    Cqh,
    Cqi,
    Cqb,
    Cqmin,
    Cqmax,
    Cm,
    Mm,
    Q,
    In,
    Pt,
    Pc,
    Deg,
    Grad,
    Rad,
    Turn,
    S,
    Ms,
    Hz,
    Khz,
    Dpi,
    Dpcm,
    Dppx,
    Fr,
};

enum class UnitCategory : u8 {
    Number,
    Percent,
    Length,
    Angle,
    Time,
    Frequency,
    Resolution,
    Flex,
};

UnitCategory unitCategory(Unit unit);
bool lookupUnit(StringView name, Unit& unit);
StringView unitName(Unit unit);
bool isAbsoluteLengthUnit(Unit unit);
double absoluteLengthToPixels(double value, Unit unit);
double canonicalAngle(double value, Unit unit);
double canonicalTime(double value, Unit unit);

enum class ValueKind : u8 {
    Empty,
    Keyword,
    Number,
    Integer,
    Dimension,
    Color,
    String,
    Url,
    CustomIdent,
    Calc,
    List,
    Function,
    Gradient,
    ImageSet,
    Unparsed,
};

enum class ColorSpace : u8 {
    Srgb,
    SrgbLinear,
    DisplayP3,
    A98Rgb,
    ProphotoRgb,
    Rec2020,
    XyzD50,
    XyzD65,
    Lab,
    Lch,
    Oklab,
    Oklch,
    Hsl,
    Hwb,
};

enum class HueMethod : u8 {
    Shorter,
    Longer,
    Increasing,
    Decreasing,
};

enum class ColorForm : u16 {
    Inline,
    Extended,
    Deferred,
};

struct ColorData {
    float channels[3];
    float alpha;
    ColorSpace space;
    u8 missing;
};

enum class ListSeparator : u8 {
    Space,
    Comma,
    Slash,
    Bracket,
};

struct Value {
    ValueKind kind { ValueKind::Empty };
    Unit unit { Unit::Number };
    u16 detail { 0 };
    u32 count { 0 };
    union {
        float number;
        u32 color;
        i32 integer;
        const void* pointer;
    };

    Value()
        : number(0)
    {
    }

    static Value keyword(Keyword keyword)
    {
        Value value;
        value.kind = ValueKind::Keyword;
        value.detail = static_cast<u16>(keyword);
        return value;
    }
    static Value colorKeyword(Keyword keyword)
    {
        Value value;
        value.kind = ValueKind::Keyword;
        value.detail = static_cast<u16>(keyword);
        value.count = 1;
        return value;
    }
    static Value numberValue(float number)
    {
        Value value;
        value.kind = ValueKind::Number;
        value.number = number;
        return value;
    }
    static Value integerValue(i32 integer)
    {
        Value value;
        value.kind = ValueKind::Integer;
        value.integer = integer;
        return value;
    }
    static Value dimension(float number, Unit unit)
    {
        Value value;
        value.kind = ValueKind::Dimension;
        value.unit = unit;
        value.number = number;
        return value;
    }
    static Value colorValue(u32 rgba)
    {
        Value value;
        value.kind = ValueKind::Color;
        value.color = rgba;
        return value;
    }

    bool isKeyword() const { return kind == ValueKind::Keyword; }
    bool isOmitted() const { return isKeyword(Keyword::Initial) && count == 2; }
    bool isColorKeyword() const { return kind == ValueKind::Keyword && count == 1; }
    bool isKeyword(Keyword keyword) const { return kind == ValueKind::Keyword && detail == static_cast<u16>(keyword); }
    Keyword keywordValue() const { return static_cast<Keyword>(detail); }
    bool isEmpty() const { return kind == ValueKind::Empty; }
    StringView text() const { return StringView(static_cast<const char*>(pointer), count); }
    const Value* items() const { return static_cast<const Value*>(pointer); }
    Keyword functionName() const { return static_cast<Keyword>(detail); }
    ColorForm colorForm() const { return static_cast<ColorForm>(detail); }
    u32 rgba() const { return detail == static_cast<u16>(ColorForm::Inline) ? color : count; }
    const ColorData* colorData() const { return static_cast<const ColorData*>(pointer); }
    ListSeparator separator() const { return static_cast<ListSeparator>(detail); }
};

enum class CalcOp : u8 {
    Leaf,
    Sum,
    Product,
    Negate,
    Invert,
    Min,
    Max,
    Clamp,
    Round,
    Mod,
    Rem,
    Abs,
    Sign,
    Sin,
    Cos,
    Tan,
    Asin,
    Acos,
    Atan,
    Atan2,
    Pow,
    Sqrt,
    Hypot,
    Log,
    Exp,
    Radians,
};

struct CalcFunction {
    const char* name;
    CalcOp op;
    u8 minimumArguments;
    u8 maximumArguments;
};

struct CalcNode {
    const CalcNode* const* children;
    Value leaf;
    u16 childCount;
    CalcOp op;
    u8 rounding;
};

const CalcFunction* findCalcFunction(StringView name);
const CalcFunction& calcFunction(CalcOp op);
bool calcYieldsNumber(CalcOp op);
double applyCalcFunction(CalcOp op, const double* values, u32 count);
using CalcLeaf = double (*)(const Value& leaf, const void* context);
double evaluateCalc(const CalcNode* node, CalcLeaf leaf, const void* context);

struct CalcValue {
    const CalcNode* root;
    UnitCategory category;
    bool hasPercent;
    bool hasRelative;
};

enum class GradientKind : u8 {
    Linear,
    Radial,
    Conic,
};

enum class RadialShape : u8 {
    Ellipse,
    Circle,
};

enum class RadialExtent : u8 {
    FarthestCorner,
    FarthestSide,
    ClosestCorner,
    ClosestSide,
    Explicit,
};

enum GradientSide : u8 {
    kSideLeft = 1,
    kSideRight = 2,
    kSideTop = 4,
    kSideBottom = 8,
};

struct GradientStop {
    Value color;
    Value position;
};

struct Gradient {
    const GradientStop* stops;
    u32 stopCount;
    Value angle;
    Value centerX;
    Value centerY;
    Value size[2];
    GradientKind kind;
    RadialShape shape;
    RadialExtent extent;
    ColorSpace space;
    HueMethod hueMethod;
    u8 side;
    bool repeating;
    bool legacy;
};

struct ImageSetOption {
    Value image;
    float resolution;
    StringView type;
};

struct ImageSet {
    const ImageSetOption* options;
    u32 count;
};

const Value* selectImage(const Value* value, float deviceScale, float& resolution);

constexpr u32 rgba(u32 r, u32 g, u32 b, u32 a = 255)
{
    return (r << 24) | (g << 16) | (b << 8) | a;
}

constexpr u32 kTransparent = 0;

}
