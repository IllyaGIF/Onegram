#include "css/color.h"

namespace mh::css {

namespace {

struct StopBuffer {
    GradientStop stops[64];
    u32 count { 0 };
    bool overflow { false };

    void add(const Value& color, const Value& position)
    {
        if (count == 64) {
            overflow = true;
            return;
        }
        stops[count].color = color;
        stops[count].position = position;
        ++count;
    }
};

bool consumeLengthPercentage(ValueStream& stream, Value& value)
{
    LengthOptions options;
    options.allowPercent = true;
    return consumeLength(stream, value, options);
}

bool consumeAnglePercentage(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Percentage)
        return consumePercentage(stream, value);
    if (token.type == TokenType::Function) {
        u32 saved = stream.mark();
        stream.next();
        if (consumeCalc(stream, token, UnitCategory::Angle, true, NumberRange::Any, value))
            return true;
        stream.reset(saved);
        return false;
    }
    return consumeAngle(stream, value, true);
}

bool isLegacyColor(const Value& color)
{
    if (color.kind == ValueKind::Color)
        return color.colorForm() != ColorForm::Extended;
    if (color.kind == ValueKind::Function) {
        for (u32 index = 0; index < color.count; ++index) {
            if (!isLegacyColor(color.items()[index]))
                return false;
        }
    }
    return true;
}

bool consumeStops(ValueStream& stream, bool angular, StopBuffer& buffer)
{
    bool previousWasHint = true;
    bool first = true;
    while (true) {
        if (!first && !stream.consumeComma())
            break;
        first = false;
        Value color;
        Value position;
        if (consumeColor(stream, color)) {
            bool hasPosition = angular ? consumeAnglePercentage(stream, position) : consumeLengthPercentage(stream, position);
            buffer.add(color, hasPosition ? position : Value());
            if (hasPosition) {
                Value second;
                if (angular ? consumeAnglePercentage(stream, second) : consumeLengthPercentage(stream, second))
                    buffer.add(color, second);
            }
            previousWasHint = false;
            continue;
        }
        if (previousWasHint)
            return false;
        if (!(angular ? consumeAnglePercentage(stream, position) : consumeLengthPercentage(stream, position)))
            return false;
        buffer.add(Value(), position);
        previousWasHint = true;
    }
    if (previousWasHint || buffer.overflow || buffer.count == 0)
        return false;
    return stream.atEnd();
}

Gradient* newGradient(Arena& arena, GradientKind kind, bool repeating)
{
    Gradient* gradient = arena.make<Gradient>();
    gradient->stops = nullptr;
    gradient->stopCount = 0;
    gradient->kind = kind;
    gradient->shape = RadialShape::Ellipse;
    gradient->extent = RadialExtent::FarthestCorner;
    gradient->space = ColorSpace::Srgb;
    gradient->hueMethod = HueMethod::Shorter;
    gradient->side = 0;
    gradient->repeating = repeating;
    gradient->legacy = false;
    gradient->centerX = Value::dimension(50, Unit::Percent);
    gradient->centerY = Value::dimension(50, Unit::Percent);
    return gradient;
}

bool finishGradient(ValueStream& stream, Gradient* gradient, bool explicitSpace, bool angular, Value& value)
{
    StopBuffer buffer;
    if (!consumeStops(stream, angular, buffer))
        return false;
    GradientStop* stops = stream.arena().makeArray<GradientStop>(buffer.count);
    bool legacyColors = true;
    for (u32 index = 0; index < buffer.count; ++index) {
        stops[index] = buffer.stops[index];
        if (!stops[index].color.isEmpty() && !isLegacyColor(stops[index].color))
            legacyColors = false;
    }
    gradient->stops = stops;
    gradient->stopCount = buffer.count;
    if (!explicitSpace)
        gradient->space = legacyColors ? ColorSpace::Srgb : ColorSpace::Oklab;
    value = Value();
    value.kind = ValueKind::Gradient;
    value.pointer = gradient;
    return true;
}

u8 sideBit(Keyword keyword)
{
    switch (keyword) {
    case Keyword::Left:
        return kSideLeft;
    case Keyword::Right:
        return kSideRight;
    case Keyword::Top:
        return kSideTop;
    case Keyword::Bottom:
        return kSideBottom;
    default:
        return 0;
    }
}

bool consumeSides(ValueStream& stream, u8& sides)
{
    sides = 0;
    for (u32 index = 0; index < 2; ++index) {
        const Token& token = stream.peek();
        if (token.type != TokenType::Ident)
            break;
        u8 bit = sideBit(lookupKeyword(token.value));
        if (!bit)
            break;
        bool horizontal = bit & (kSideLeft | kSideRight);
        if (sides & (horizontal ? (kSideLeft | kSideRight) : (kSideTop | kSideBottom)))
            return false;
        sides |= bit;
        stream.next();
    }
    return sides != 0;
}

u8 oppositeSides(u8 sides)
{
    u8 result = 0;
    if (sides & kSideLeft)
        result |= kSideRight;
    if (sides & kSideRight)
        result |= kSideLeft;
    if (sides & kSideTop)
        result |= kSideBottom;
    if (sides & kSideBottom)
        result |= kSideTop;
    return result;
}

bool consumeLinear(ValueStream& stream, bool repeating, bool legacy, Value& value)
{
    Gradient* gradient = newGradient(stream.arena(), GradientKind::Linear, repeating);
    gradient->legacy = legacy;
    gradient->angle = Value::dimension(180, Unit::Deg);
    bool explicitSpace = false;
    bool hasDirection = false;
    for (u32 round = 0; round < 2; ++round) {
        if (!explicitSpace && !legacy && stream.peek().isIdent("in")) {
            if (!consumeInterpolationMethod(stream, gradient->space, gradient->hueMethod))
                return false;
            explicitSpace = true;
            continue;
        }
        if (hasDirection)
            break;
        Value angle;
        if (consumeAngle(stream, angle, true)) {
            if (legacy) {
                if (angle.kind == ValueKind::Dimension)
                    angle = Value::dimension(90 - angle.number, Unit::Deg);
                else
                    angle = makeCalcSum(stream.arena(), Value::dimension(90, Unit::Deg), angle, true, UnitCategory::Angle);
            }
            gradient->angle = angle;
            hasDirection = true;
            continue;
        }
        if (legacy) {
            u8 sides;
            if (consumeSides(stream, sides)) {
                gradient->side = oppositeSides(sides);
                gradient->angle = Value();
                hasDirection = true;
                continue;
            }
        } else if (stream.peek().isIdent("to")) {
            stream.next();
            if (!consumeSides(stream, gradient->side))
                return false;
            gradient->angle = Value();
            hasDirection = true;
            continue;
        }
        break;
    }
    if ((hasDirection || explicitSpace) && !stream.consumeComma())
        return false;
    return finishGradient(stream, gradient, explicitSpace, false, value);
}

bool consumeExtent(ValueStream& stream, RadialExtent& extent, bool legacy)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Ident)
        return false;
    StringView name = token.value;
    if (name.equalsIgnoringAsciiCase("closest-side") || (legacy && name.equalsIgnoringAsciiCase("contain")))
        extent = RadialExtent::ClosestSide;
    else if (name.equalsIgnoringAsciiCase("closest-corner"))
        extent = RadialExtent::ClosestCorner;
    else if (name.equalsIgnoringAsciiCase("farthest-side"))
        extent = RadialExtent::FarthestSide;
    else if (name.equalsIgnoringAsciiCase("farthest-corner") || (legacy && name.equalsIgnoringAsciiCase("cover")))
        extent = RadialExtent::FarthestCorner;
    else
        return false;
    stream.next();
    return true;
}

bool consumeShape(ValueStream& stream, RadialShape& shape)
{
    const Token& token = stream.peek();
    if (token.isIdent("circle"))
        shape = RadialShape::Circle;
    else if (token.isIdent("ellipse"))
        shape = RadialShape::Ellipse;
    else
        return false;
    stream.next();
    return true;
}

bool isPercentageLength(const Value& value)
{
    if (value.kind == ValueKind::Calc)
        return static_cast<const CalcValue*>(value.pointer)->hasPercent;
    return value.kind == ValueKind::Dimension && value.unit == Unit::Percent;
}

bool validateRadialSize(Gradient* gradient, bool hasShape, u32 sizeCount)
{
    if (sizeCount == 0)
        return true;
    gradient->extent = RadialExtent::Explicit;
    if (!hasShape)
        gradient->shape = sizeCount == 1 ? RadialShape::Circle : RadialShape::Ellipse;
    if (gradient->shape == RadialShape::Circle)
        return sizeCount == 1 && !isPercentageLength(gradient->size[0]);
    return sizeCount == 2;
}

bool consumeRadialSizes(ValueStream& stream, Gradient* gradient, u32& sizeCount)
{
    sizeCount = 0;
    LengthOptions options;
    options.allowPercent = true;
    options.range = NumberRange::NonNegative;
    while (sizeCount < 2 && consumeLength(stream, gradient->size[sizeCount], options))
        ++sizeCount;
    return sizeCount > 0;
}

bool consumeRadial(ValueStream& stream, bool repeating, Value& value)
{
    Gradient* gradient = newGradient(stream.arena(), GradientKind::Radial, repeating);
    bool explicitSpace = false;
    bool hasShape = false;
    bool hasExtent = false;
    bool hasPosition = false;
    u32 sizeCount = 0;
    bool any = false;
    while (true) {
        if (!explicitSpace && stream.peek().isIdent("in")) {
            if (!consumeInterpolationMethod(stream, gradient->space, gradient->hueMethod))
                return false;
            explicitSpace = true;
            any = true;
            continue;
        }
        if (hasPosition)
            break;
        if (!hasShape && consumeShape(stream, gradient->shape)) {
            hasShape = true;
            any = true;
            continue;
        }
        if (!hasExtent && !sizeCount && consumeExtent(stream, gradient->extent, false)) {
            hasExtent = true;
            any = true;
            continue;
        }
        if (!hasExtent && !sizeCount && consumeRadialSizes(stream, gradient, sizeCount)) {
            any = true;
            continue;
        }
        if (stream.peek().isIdent("at")) {
            stream.next();
            if (!consumePosition(stream, gradient->centerX, gradient->centerY))
                return false;
            hasPosition = true;
            any = true;
            continue;
        }
        break;
    }
    if (!validateRadialSize(gradient, hasShape, sizeCount))
        return false;
    if (any && !stream.consumeComma())
        return false;
    return finishGradient(stream, gradient, explicitSpace, false, value);
}

bool consumeLegacyRadial(ValueStream& stream, bool repeating, Value& value)
{
    Gradient* gradient = newGradient(stream.arena(), GradientKind::Radial, repeating);
    gradient->legacy = true;
    u32 saved = stream.mark();
    if (consumePosition(stream, gradient->centerX, gradient->centerY)) {
        if (!stream.consumeComma()) {
            stream.reset(saved);
            gradient->centerX = Value::dimension(50, Unit::Percent);
            gradient->centerY = Value::dimension(50, Unit::Percent);
        }
    }
    bool hasShape = false;
    bool hasExtent = false;
    u32 sizeCount = 0;
    saved = stream.mark();
    for (u32 round = 0; round < 2; ++round) {
        if (!hasShape && consumeShape(stream, gradient->shape)) {
            hasShape = true;
            continue;
        }
        if (!hasExtent && consumeExtent(stream, gradient->extent, true)) {
            hasExtent = true;
            continue;
        }
        break;
    }
    if (!hasShape && !hasExtent && consumeRadialSizes(stream, gradient, sizeCount)) {
        if (sizeCount != 2)
            return false;
        gradient->extent = RadialExtent::Explicit;
    }
    if (hasShape || hasExtent || sizeCount) {
        if (!stream.consumeComma())
            return false;
    } else {
        stream.reset(saved);
    }
    return finishGradient(stream, gradient, false, false, value);
}

bool consumeConic(ValueStream& stream, bool repeating, Value& value)
{
    Gradient* gradient = newGradient(stream.arena(), GradientKind::Conic, repeating);
    gradient->angle = Value::dimension(0, Unit::Deg);
    bool explicitSpace = false;
    bool hasFrom = false;
    bool hasPosition = false;
    bool any = false;
    while (true) {
        if (!explicitSpace && stream.peek().isIdent("in")) {
            if (!consumeInterpolationMethod(stream, gradient->space, gradient->hueMethod))
                return false;
            explicitSpace = true;
            any = true;
            continue;
        }
        if (!hasFrom && !hasPosition && stream.peek().isIdent("from")) {
            stream.next();
            if (!consumeAngle(stream, gradient->angle, true))
                return false;
            hasFrom = true;
            any = true;
            continue;
        }
        if (!hasPosition && stream.peek().isIdent("at")) {
            stream.next();
            if (!consumePosition(stream, gradient->centerX, gradient->centerY))
                return false;
            hasPosition = true;
            any = true;
            continue;
        }
        break;
    }
    if (any && !stream.consumeComma())
        return false;
    return finishGradient(stream, gradient, explicitSpace, true, value);
}

bool consumeGradient(ValueStream& stream, const Token& token, Value& value)
{
    StringView name = token.value;
    bool repeating = false;
    bool legacy = false;
    if (name.length() > 8 && StringView(name.data(), 8).equalsIgnoringAsciiCase("-webkit-")) {
        legacy = true;
        name = name.substring(8);
    }
    if (name.length() > 10 && StringView(name.data(), 10).equalsIgnoringAsciiCase("repeating-")) {
        repeating = true;
        name = name.substring(10);
    }
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    if (name.equalsIgnoringAsciiCase("linear-gradient"))
        return consumeLinear(inner, repeating, legacy, value);
    if (name.equalsIgnoringAsciiCase("radial-gradient"))
        return legacy ? consumeLegacyRadial(inner, repeating, value) : consumeRadial(inner, repeating, value);
    if (!legacy && name.equalsIgnoringAsciiCase("conic-gradient"))
        return consumeConic(inner, repeating, value);
    return false;
}

bool consumeImageSet(ValueStream& stream, const Token& token, Value& value)
{
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    ImageSetOption options[32];
    u32 count = 0;
    bool prefixed = token.isFunction("-webkit-image-set");
    do {
        if (count == 32)
            return false;
        ImageSetOption& option = options[count];
        const Token& image = inner.peek();
        if (image.type == TokenType::String) {
            inner.next();
            option.image = makeText(stream.arena(), ValueKind::Url, image.value);
        } else if (!consumeUrl(inner, option.image)) {
            if (prefixed || image.type != TokenType::Function || image.isFunction("image-set") || image.isFunction("-webkit-image-set"))
                return false;
            u32 saved = inner.mark();
            inner.next();
            if (!consumeGradient(inner, image, option.image)) {
                inner.reset(saved);
                return false;
            }
        }
        option.resolution = 1;
        option.type = StringView();
        bool hasResolution = false;
        bool hasType = false;
        for (u32 round = 0; round < 2; ++round) {
            Value resolution;
            if (!hasResolution && consumeResolution(inner, resolution)) {
                if (resolution.kind != ValueKind::Dimension)
                    return false;
                option.resolution = resolution.number;
                hasResolution = true;
                continue;
            }
            const Token& next = inner.peek();
            if (!hasType && next.isFunction("type")) {
                inner.next();
                ValueStream typeStream(stream.tokens(), stream.source(), inner.blockContents(next), stream.arena());
                const Token& text = typeStream.next();
                if (text.type != TokenType::String || !typeStream.atEnd())
                    return false;
                option.type = StringView(stream.arena().copyString(text.value.data(), text.value.length()), text.value.length());
                hasType = true;
                continue;
            }
            break;
        }
        ++count;
    } while (inner.consumeComma());
    if (!inner.atEnd())
        return false;
    ImageSet* set = stream.arena().make<ImageSet>();
    ImageSetOption* storage = stream.arena().makeArray<ImageSetOption>(count);
    for (u32 index = 0; index < count; ++index)
        storage[index] = options[index];
    set->options = storage;
    set->count = count;
    value = Value();
    value.kind = ValueKind::ImageSet;
    value.pointer = set;
    return true;
}

}

const Value* selectImage(const Value* value, float deviceScale, float& resolution)
{
    resolution = 1;
    if (!value || value->kind != ValueKind::ImageSet)
        return value;
    const css::ImageSet& set = *static_cast<const css::ImageSet*>(value->pointer);
    const css::ImageSetOption* best = nullptr;
    for (u32 index = 0; index < set.count; ++index) {
        const css::ImageSetOption& option = set.options[index];
        if (!(option.resolution > 0))
            continue;
        const bool closer = !best || (best->resolution < deviceScale ? option.resolution > best->resolution
            : option.resolution >= deviceScale && option.resolution < best->resolution);
        if (closer)
            best = &option;
    }
    if (!best)
        return nullptr;
    resolution = best->resolution;
    return &best->image;
}

bool consumeImage(ValueStream& stream, Value& value)
{
    if (consumeUrl(stream, value))
        return true;
    const Token& token = stream.peek();
    if (token.type != TokenType::Function)
        return false;
    u32 saved = stream.mark();
    stream.next();
    bool parsed = token.isFunction("image-set") || token.isFunction("-webkit-image-set") ? consumeImageSet(stream, token, value) : consumeGradient(stream, token, value);
    if (!parsed)
        stream.reset(saved);
    return parsed;
}

}
