#include "style/value_converter.h"

#include "css/value_parser.h"
#include "net/url.h"
#include "style/computed_style.h"

#include <math.h>

namespace mh::style {

namespace {

using css::CalcNode;
using css::CalcOp;
using css::Unit;
using css::ValueKind;

float clampFloat(double value)
{
    if (value != value)
        return 0;
    if (value > 3.0e38)
        return 3.0e38f;
    if (value < -3.0e38)
        return -3.0e38f;
    return static_cast<float>(value);
}

const CalcNode* resolveCalcNode(const CalcNode* node, ConversionContext& context)
{
    CalcNode* copy = context.scratch.make<CalcNode>();
    copy->op = node->op;
    copy->childCount = node->childCount;
    copy->rounding = node->rounding;
    copy->children = nullptr;
    if (node->op == CalcOp::Leaf) {
        const Value& leaf = node->leaf;
        copy->leaf = leaf;
        if (leaf.kind == ValueKind::Dimension && css::unitCategory(leaf.unit) == css::UnitCategory::Length) {
            double pixels;
            if (resolveLength(leaf, context, pixels))
                copy->leaf = Value::dimension(clampFloat(pixels), Unit::Px);
        }
        return copy;
    }
    const CalcNode** children = static_cast<const CalcNode**>(context.scratch.allocate(sizeof(CalcNode*) * node->childCount, alignof(CalcNode*)));
    for (u16 index = 0; index < node->childCount; ++index)
        children[index] = resolveCalcNode(node->children[index], context);
    copy->children = children;
    return copy;
}

struct Linear {
    double pixels;
    double percent;
    bool constant;
};

bool linearize(const CalcNode* node, Linear& result)
{
    switch (node->op) {
    case CalcOp::Leaf: {
        const Value& leaf = node->leaf;
        if (leaf.kind == ValueKind::Number) {
            result = Linear { leaf.number, 0, true };
            return true;
        }
        if (leaf.kind != ValueKind::Dimension)
            return false;
        if (leaf.unit == Unit::Percent)
            result = Linear { 0, leaf.number, false };
        else
            result = Linear { leaf.number, 0, false };
        return true;
    }
    case CalcOp::Sum: {
        Linear total { 0, 0, true };
        for (u16 index = 0; index < node->childCount; ++index) {
            Linear part;
            if (!linearize(node->children[index], part))
                return false;
            total.pixels += part.pixels;
            total.percent += part.percent;
            total.constant = total.constant && part.constant;
        }
        result = total;
        return true;
    }
    case CalcOp::Negate: {
        if (!linearize(node->children[0], result))
            return false;
        result.pixels = -result.pixels;
        result.percent = -result.percent;
        return true;
    }
    case CalcOp::Invert: {
        Linear inner;
        if (!linearize(node->children[0], inner) || !inner.constant || inner.pixels == 0)
            return false;
        result = Linear { 1 / inner.pixels, 0, true };
        return true;
    }
    case CalcOp::Product: {
        double scale = 1;
        Linear variable { 0, 0, true };
        bool hasVariable = false;
        for (u16 index = 0; index < node->childCount; ++index) {
            Linear part;
            if (!linearize(node->children[index], part))
                return false;
            if (part.constant) {
                scale *= part.pixels;
            } else {
                if (hasVariable)
                    return false;
                variable = part;
                hasVariable = true;
            }
        }
        if (!hasVariable) {
            result = Linear { scale, 0, true };
            return true;
        }
        result = Linear { variable.pixels * scale, variable.percent * scale, false };
        return true;
    }
    default: {
        bool constant = true;
        for (u16 index = 0; index < node->childCount; ++index) {
            Linear part;
            if (!linearize(node->children[index], part) || part.percent != 0)
                return false;
            constant = constant && part.constant;
        }
        result = Linear { evaluateCalcNode(node, 0), 0, constant || css::calcYieldsNumber(node->op) };
        return true;
    }
    }
}

const css::CalcValue* calcOf(const Value& value)
{
    return static_cast<const css::CalcValue*>(value.pointer);
}

Length convertCalc(const Value& value, ConversionContext& context)
{
    const CalcNode* resolved = resolveCalcNode(calcOf(value)->root, context);
    Linear linear;
    css::NumberRange range = static_cast<css::NumberRange>(value.detail);
    if (linearize(resolved, linear)) {
        if (linear.percent == 0) {
            double pixels = linear.pixels;
            if (range != css::NumberRange::Any && pixels < 0)
                pixels = 0;
            return Length::fixed(clampFloat(pixels));
        }
        if (linear.pixels == 0)
            return Length::percent(clampFloat(linear.percent));
        return Length::calc(clampFloat(linear.pixels), clampFloat(linear.percent));
    }
    return Length::expression(makeCalcExpression(resolved));
}

Value resolvedCalcValue(const Value& value, ConversionContext& context)
{
    const css::CalcValue* calc = calcOf(value);
    const CalcNode* resolved = resolveCalcNode(calc->root, context);
    Linear linear;
    if (linearize(resolved, linear) && linear.percent == 0) {
        switch (calc->category) {
        case css::UnitCategory::Number:
            return Value::numberValue(clampFloat(linear.pixels));
        case css::UnitCategory::Length:
            return Value::dimension(clampFloat(linear.pixels), Unit::Px);
        case css::UnitCategory::Angle:
            return Value::dimension(clampFloat(linear.pixels), Unit::Deg);
        case css::UnitCategory::Time:
            return Value::dimension(clampFloat(linear.pixels), Unit::Ms);
        default:
            break;
        }
    }
    css::CalcValue* copy = context.scratch.make<css::CalcValue>();
    *copy = *calc;
    copy->root = resolved;
    Value result = value;
    result.pointer = copy;
    return result;
}

u32 resolveColorValue(const Value& value, ConversionContext& context)
{
    css::ColorContext colorContext { context.currentColor, context.dark };
    return css::resolveColor(value, colorContext, context.scratch);
}

FontUnits fontUnits(ConversionContext& context, bool root)
{
    context.usedFontUnits = true;
    const StyleFontData* font = root ? context.rootFont : context.font;
    FontUnits units;
    if (context.fonts && font && context.fonts->fontUnits(*font, units))
        return units;
    const float size = root ? context.rootFontSize : context.fontSize;
    return { size * 0.5f, size * 0.5f, size * 0.7f, size, size * 1.2f };
}

}

bool resolveLength(const Value& value, ConversionContext& context, double& pixels)
{
    if (value.kind == ValueKind::Number && value.number == 0) {
        pixels = 0;
        return true;
    }
    if (value.kind != ValueKind::Dimension)
        return false;
    double number = value.number;
    double zoom = context.zoom;
    switch (value.unit) {
    case Unit::Px:
        pixels = number * zoom;
        return true;
    case Unit::Em:
        pixels = number * context.fontSize;
        return true;
    case Unit::Rem:
        context.flags |= kStyleRootUnits;
        pixels = number * context.rootFontSize;
        return true;
    case Unit::Ex:
        pixels = number * fontUnits(context, false).ex;
        return true;
    case Unit::Ch:
        pixels = number * fontUnits(context, false).ch;
        return true;
    case Unit::Rex:
        context.flags |= kStyleRootUnits;
        pixels = number * fontUnits(context, true).ex;
        return true;
    case Unit::Rch:
        context.flags |= kStyleRootUnits;
        pixels = number * fontUnits(context, true).ch;
        return true;
    case Unit::Cap:
        pixels = number * fontUnits(context, false).cap;
        return true;
    case Unit::Rcap:
        context.flags |= kStyleRootUnits;
        pixels = number * fontUnits(context, true).cap;
        return true;
    case Unit::Ic:
        pixels = number * fontUnits(context, false).ic;
        return true;
    case Unit::Ric:
        context.flags |= kStyleRootUnits;
        pixels = number * fontUnits(context, true).ic;
        return true;
    case Unit::Lh:
        pixels = number * (context.normalLineHeight ? fontUnits(context, false).normalLineHeight : context.lineHeight);
        return true;
    case Unit::Rlh:
        context.flags |= kStyleRootUnits;
        pixels = number * (context.rootNormalLineHeight ? fontUnits(context, true).normalLineHeight : context.rootLineHeight);
        return true;
    case Unit::Vw:
    case Unit::Vi:
        context.flags |= kStyleViewportUnits;
        pixels = number * context.viewportWidth * zoom / 100;
        return true;
    case Unit::Vh:
    case Unit::Vb:
        context.flags |= kStyleViewportUnits;
        pixels = number * context.largeViewportHeight * zoom / 100;
        return true;
    case Unit::Svh:
        context.flags |= kStyleViewportUnits;
        pixels = number * context.viewportHeight * zoom / 100;
        return true;
    case Unit::Dvh:
        context.flags |= kStyleViewportUnits;
        context.usedDynamicHeight = true;
        pixels = number * context.dynamicViewportHeight * zoom / 100;
        return true;
    case Unit::Vmin:
        context.flags |= kStyleViewportUnits;
        pixels = number * (context.viewportWidth < context.largeViewportHeight ? context.viewportWidth : context.largeViewportHeight) * zoom / 100;
        return true;
    case Unit::Vmax:
        context.flags |= kStyleViewportUnits;
        pixels = number * (context.viewportWidth > context.largeViewportHeight ? context.viewportWidth : context.largeViewportHeight) * zoom / 100;
        return true;
    case Unit::Cqw:
    case Unit::Cqh:
    case Unit::Cqi:
    case Unit::Cqb:
    case Unit::Cqmin:
    case Unit::Cqmax: {
        context.flags |= kStyleContainerUnits;
        const float width = context.containerWidth < 0 ? context.viewportWidth : context.containerWidth;
        const float height = context.containerHeight < 0 ? context.viewportHeight : context.containerHeight;
        const float inlineSize = context.containerInline < 0 ? (context.vertical ? context.viewportHeight : context.viewportWidth) : context.containerInline;
        const float blockSize = context.containerBlock < 0 ? (context.vertical ? context.viewportWidth : context.viewportHeight) : context.containerBlock;
        float basis = width;
        if (value.unit == Unit::Cqh)
            basis = height;
        else if (value.unit == Unit::Cqi)
            basis = inlineSize;
        else if (value.unit == Unit::Cqb)
            basis = blockSize;
        else if (value.unit == Unit::Cqmin)
            basis = (inlineSize < blockSize ? inlineSize : blockSize);
        else if (value.unit == Unit::Cqmax)
            basis = (inlineSize > blockSize ? inlineSize : blockSize);
        pixels = number * basis * zoom / 100;
        return true;
    }
    default:
        if (css::isAbsoluteLengthUnit(value.unit)) {
            pixels = css::absoluteLengthToPixels(number, value.unit) * zoom;
            return true;
        }
        return false;
    }
}

Length convertLength(const Value& value, ConversionContext& context)
{
    switch (value.kind) {
    case ValueKind::Keyword:
        return Length::keyword(value.keywordValue());
    case ValueKind::Number:
        return Length::number(value.number);
    case ValueKind::Integer:
        return Length::number(static_cast<float>(value.integer));
    case ValueKind::Dimension: {
        if (value.unit == Unit::Percent)
            return Length::percent(value.number);
        double pixels;
        if (resolveLength(value, context, pixels))
            return Length::fixed(clampFloat(pixels));
        return Length::fixed(0);
    }
    case ValueKind::Calc:
        if (calcOf(value)->category == css::UnitCategory::Number) {
            Value resolved = resolvedCalcValue(value, context);
            return resolved.kind == ValueKind::Number ? Length::number(resolved.number) : Length::number(0);
        }
        return convertCalc(value, context);
    case ValueKind::Function:
        if (value.functionName() == Keyword::FitContent && value.count == 1) {
            Length limit = convertLength(value.items()[0], context);
            if (limit.isFixed())
                return Length::keyword(Keyword::FitContent, limit.value());
            return Length::keyword(Keyword::FitContent);
        }
        return Length::keyword(Keyword::Auto);
    default:
        return Length::fixed(0);
    }
}

Length convertBorderWidth(const Value& value, ConversionContext& context)
{
    double pixels;
    if (value.kind == ValueKind::Keyword) {
        switch (value.keywordValue()) {
        case Keyword::Thin:
            pixels = 1;
            break;
        case Keyword::Thick:
            pixels = 5;
            break;
        default:
            pixels = 3;
            break;
        }
        pixels *= context.zoom;
    } else {
        Length length = convertLength(value, context);
        pixels = length.isFixed() ? length.value() : 0;
    }
    if (pixels > 0 && pixels < 1)
        pixels = 1;
    else
        pixels = floor(pixels);
    return Length::fixed(static_cast<float>(pixels));
}

Length convertLineHeight(const Value& value, ConversionContext& context)
{
    if (value.kind == ValueKind::Keyword)
        return Length::keyword(value.keywordValue());
    if (value.kind == ValueKind::Number)
        return Length::number(value.number);
    if (value.kind == ValueKind::Calc && calcOf(value)->category == css::UnitCategory::Number) {
        Value resolved = resolvedCalcValue(value, context);
        return Length::number(resolved.kind == ValueKind::Number ? resolved.number : 0);
    }
    Length length = convertLength(value, context);
    if (length.isFixed())
        return length;
    return Length::fixed(length.resolve(context.fontSize));
}

StyleColor convertColor(const Value& value, ConversionContext& context)
{
    if (value.kind == ValueKind::Keyword) {
        Keyword keyword = value.keywordValue();
        if (keyword == Keyword::Currentcolor)
            return StyleColor::currentColor();
        if (keyword == Keyword::Auto)
            return StyleColor::automatic();
        return StyleColor::absolute(css::systemColor(keyword, context.dark));
    }
    return StyleColor::absolute(resolveColorValue(value, context));
}

float convertNumber(const Value& value, ConversionContext& context)
{
    switch (value.kind) {
    case ValueKind::Number:
        return value.number;
    case ValueKind::Integer:
        return static_cast<float>(value.integer);
    case ValueKind::Dimension:
        return value.unit == Unit::Percent ? value.number / 100 : value.number;
    case ValueKind::Calc: {
        Value resolved = resolvedCalcValue(value, context);
        if (resolved.kind == ValueKind::Number)
            return resolved.number;
        if (resolved.kind == ValueKind::Dimension)
            return resolved.unit == Unit::Percent ? resolved.number / 100 : resolved.number;
        if (resolved.kind == ValueKind::Calc && calcOf(resolved)->hasPercent)
            return evaluateCalcNode(calcOf(resolved)->root, 100) / 100;
        return 0;
    }
    case ValueKind::Keyword:
        return value.isKeyword(Keyword::Reset) ? -1 : 0;
    default:
        return 0;
    }
}

i32 convertInteger(const Value& value, ConversionContext& context)
{
    switch (value.kind) {
    case ValueKind::Integer:
        return value.integer;
    case ValueKind::Number:
        return static_cast<i32>(floor(value.number + 0.5));
    case ValueKind::Keyword:
        return kIntegerAuto;
    case ValueKind::Calc: {
        float number = convertNumber(value, context);
        return static_cast<i32>(floor(number + 0.5f));
    }
    default:
        return 0;
    }
}

float convertFontSize(const Value& value, ConversionContext& context, bool monospace)
{
    float parent = context.parentFontSize;
    float medium = (monospace ? 13.0f : 16.0f) * context.zoom;
    if (value.kind == ValueKind::Keyword) {
        static constexpr float kScale[] = { 9.0f / 16, 10.0f / 16, 13.0f / 16, 1, 18.0f / 16, 24.0f / 16, 32.0f / 16, 48.0f / 16 };
        switch (value.keywordValue()) {
        case Keyword::XxSmall:
            return medium * kScale[0];
        case Keyword::XSmall:
            return medium * kScale[1];
        case Keyword::Small:
            return medium * kScale[2];
        case Keyword::Medium:
            return medium;
        case Keyword::Large:
            return medium * kScale[4];
        case Keyword::XLarge:
            return medium * kScale[5];
        case Keyword::XxLarge:
            return medium * kScale[6];
        case Keyword::XxxLarge:
            return medium * kScale[7];
        case Keyword::Larger:
            return parent * 1.2f;
        case Keyword::Smaller:
            return parent / 1.2f;
        default:
            return parent;
        }
    }
    float saved = context.fontSize;
    context.fontSize = parent;
    Length length = convertLength(value, context);
    context.fontSize = saved;
    float size = length.resolve(parent);
    if (length.isNumber())
        size = parent;
    return size < 0 ? 0 : size;
}

float convertFontWeight(const Value& value, float parentWeight)
{
    if (value.kind == ValueKind::Number)
        return value.number < 1 ? 1 : value.number > 1000 ? 1000 : value.number;
    if (value.kind != ValueKind::Keyword)
        return 400;
    switch (value.keywordValue()) {
    case Keyword::Bold:
        return 700;
    case Keyword::Bolder:
        if (parentWeight < 350)
            return 400;
        if (parentWeight < 550)
            return 700;
        return parentWeight < 900 ? 900 : parentWeight;
    case Keyword::Lighter:
        if (parentWeight < 100)
            return parentWeight;
        if (parentWeight < 550)
            return 100;
        if (parentWeight < 750)
            return 400;
        return 700;
    default:
        return 400;
    }
}

float convertFontStretch(const Value& value)
{
    if (value.kind == ValueKind::Dimension)
        return value.number;
    if (value.kind != ValueKind::Keyword)
        return 100;
    switch (value.keywordValue()) {
    case Keyword::UltraCondensed:
        return 50;
    case Keyword::ExtraCondensed:
        return 62.5f;
    case Keyword::Condensed:
        return 75;
    case Keyword::SemiCondensed:
        return 87.5f;
    case Keyword::SemiExpanded:
        return 112.5f;
    case Keyword::Expanded:
        return 125;
    case Keyword::ExtraExpanded:
        return 150;
    case Keyword::UltraExpanded:
        return 200;
    default:
        return 100;
    }
}

Value computeTree(const Value& value, ConversionContext& context)
{
    switch (value.kind) {
    case ValueKind::Dimension: {
        if (value.unit == Unit::Percent || css::unitCategory(value.unit) != css::UnitCategory::Length)
            return value;
        double pixels;
        if (resolveLength(value, context, pixels))
            return Value::dimension(clampFloat(pixels), Unit::Px);
        return value;
    }
    case ValueKind::Calc:
        return resolvedCalcValue(value, context);
    case ValueKind::Color:
        if (value.colorForm() == css::ColorForm::Inline)
            return value;
        return Value::colorValue(resolveColorValue(value, context));
    case ValueKind::Keyword:
        if (value.isColorKeyword() && !value.isKeyword(Keyword::Currentcolor))
            return Value::colorValue(css::systemColor(value.keywordValue(), context.dark));
        return value;
    case ValueKind::List:
    case ValueKind::Function: {
        if (value.kind == ValueKind::Function && value.functionName() == Keyword::LightDark && value.count == 2) {
            return computeTree(value.items()[context.dark ? 1 : 0], context);
        }
        Value* items = value.count ? context.scratch.makeArray<Value>(value.count) : nullptr;
        for (u32 index = 0; index < value.count; ++index)
            items[index] = computeTree(value.items()[index], context);
        Value result = value;
        result.pointer = items;
        return result;
    }
    case ValueKind::Gradient: {
        const css::Gradient* source = static_cast<const css::Gradient*>(value.pointer);
        css::Gradient* gradient = context.scratch.make<css::Gradient>();
        *gradient = *source;
        css::GradientStop* stops = context.scratch.makeArray<css::GradientStop>(source->stopCount);
        for (u32 index = 0; index < source->stopCount; ++index) {
            stops[index].color = source->stops[index].color.isEmpty() ? Value() : computeTree(source->stops[index].color, context);
            stops[index].position = computeTree(source->stops[index].position, context);
        }
        gradient->stops = stops;
        gradient->angle = computeTree(source->angle, context);
        gradient->centerX = computeTree(source->centerX, context);
        gradient->centerY = computeTree(source->centerY, context);
        gradient->size[0] = computeTree(source->size[0], context);
        gradient->size[1] = computeTree(source->size[1], context);
        Value result = value;
        result.pointer = gradient;
        return result;
    }
    case ValueKind::Url: {
        const StringView text = value.text();
        net::Url base, url;
        if (!context.baseUrl || text.isEmpty() || text[0] == '#' || text.startsWith("data:")
            || !net::Url::parse(*context.baseUrl, nullptr, base) || !net::Url::parse(text, &base, url))
            return value;
        return css::makeText(context.scratch, ValueKind::Url, url.href());
    }
    case ValueKind::ImageSet: {
        const css::ImageSet* source = static_cast<const css::ImageSet*>(value.pointer);
        css::ImageSet* set = context.scratch.make<css::ImageSet>();
        css::ImageSetOption* options = context.scratch.makeArray<css::ImageSetOption>(source->count);
        for (u32 index = 0; index < source->count; ++index) {
            options[index] = source->options[index];
            options[index].image = computeTree(source->options[index].image, context);
        }
        set->options = options;
        set->count = source->count;
        Value result = value;
        result.pointer = set;
        return result;
    }
    default:
        return value;
    }
}

TreeRef convertTree(const Value& value, ConversionContext& context)
{
    Arena::Marker marker = context.scratch.mark();
    Value computed = computeTree(value, context);
    TreeRef tree = makeTree(computed);
    context.scratch.rewind(marker);
    return tree;
}

}
