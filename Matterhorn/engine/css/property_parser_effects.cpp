#include "css/path_data.h"
#include "css/property_parser.h"

namespace mh::css {

namespace {

bool rewind(ValueStream& stream, u32 mark)
{
    stream.reset(mark);
    return false;
}

bool consumeIdentKeyword(ValueStream& stream, Keyword keyword)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Ident || lookupKeyword(token.value) != keyword)
        return false;
    stream.next();
    return true;
}

bool consumeNumberPercent(ValueStream& stream, Value& value, NumberRange range)
{
    if (consumeNumber(stream, value, range))
        return true;
    Value percentage;
    if (!consumePercentage(stream, percentage, range))
        return false;
    value = percentage.kind == ValueKind::Dimension ? Value::numberValue(percentage.number / 100) : percentage;
    return true;
}

bool consumeAnyLength(ValueStream& stream, Value& value, NumberRange range = NumberRange::Any)
{
    LengthOptions options;
    options.range = range;
    return consumeLength(stream, value, options);
}

bool consumeBorderRadiusSet(ValueStream& stream, Value& value)
{
    ValueBuilder<4> horizontal;
    Value item;
    while (horizontal.count() < 4 && consumeLengthPercentage(stream, item, NumberRange::NonNegative))
        horizontal.add(item);
    if (horizontal.count() == 0)
        return false;
    ValueBuilder<4> vertical;
    if (stream.consumeDelim('/')) {
        while (vertical.count() < 4 && consumeLengthPercentage(stream, item, NumberRange::NonNegative))
            vertical.add(item);
        if (vertical.count() == 0)
            return false;
    } else {
        for (u32 index = 0; index < horizontal.count(); ++index)
            vertical.add(horizontal[index]);
    }
    Value parts[2] = { horizontal.list(stream.arena(), ListSeparator::Space), vertical.list(stream.arena(), ListSeparator::Space) };
    value = makeList(stream.arena(), parts, 2, ListSeparator::Slash);
    return true;
}

bool consumeRound(ValueStream& stream, Value& radius)
{
    radius = Value();
    if (!stream.peek().isIdent("round"))
        return true;
    stream.next();
    return consumeBorderRadiusSet(stream, radius);
}

bool consumeShapeRadius(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Ident) {
        Keyword keyword = lookupKeyword(token.value);
        if (keyword == Keyword::ClosestSide || keyword == Keyword::FarthestSide || keyword == Keyword::ClosestCorner || keyword == Keyword::FarthestCorner) {
            stream.next();
            value = Value::keyword(keyword);
            return true;
        }
        return false;
    }
    return consumeLengthPercentage(stream, value, NumberRange::NonNegative);
}

bool consumeShapeCenter(ValueStream& stream, Value& x, Value& y)
{
    x = Value::dimension(50, Unit::Percent);
    y = Value::dimension(50, Unit::Percent);
    if (!stream.peek().isIdent("at"))
        return true;
    stream.next();
    return consumePosition(stream, x, y);
}

bool consumeInsetShape(ValueStream& stream, Arena& arena, Value& value)
{
    ValueBuilder<4> sides;
    Value item;
    while (sides.count() < 4 && consumeLengthPercentage(stream, item))
        sides.add(item);
    if (sides.count() == 0)
        return false;
    Value radius;
    if (!consumeRound(stream, radius) || !stream.atEnd())
        return false;
    Value top = sides[0];
    Value right = sides.count() > 1 ? sides[1] : top;
    Value bottom = sides.count() > 2 ? sides[2] : top;
    Value left = sides.count() > 3 ? sides[3] : right;
    Value arguments[5] = { top, right, bottom, left, radius };
    value = makeFunction(arena, Keyword::Inset, arguments, 5);
    return true;
}

bool consumeRectShape(ValueStream& stream, Arena& arena, bool xywh, Value& value)
{
    Value arguments[5];
    for (u32 index = 0; index < 4; ++index) {
        if (!xywh && consumeIdentKeyword(stream, Keyword::Auto)) {
            arguments[index] = Value::keyword(Keyword::Auto);
            continue;
        }
        if (!consumeLengthPercentage(stream, arguments[index], xywh && index >= 2 ? NumberRange::NonNegative : NumberRange::Any))
            return false;
    }
    if (!consumeRound(stream, arguments[4]) || !stream.atEnd())
        return false;
    value = makeFunction(arena, xywh ? Keyword::Xywh : Keyword::Rect, arguments, 5);
    return true;
}

bool consumeCircleShape(ValueStream& stream, Arena& arena, bool ellipse, Value& value)
{
    Value radii[2] = { Value::keyword(Keyword::ClosestSide), Value::keyword(Keyword::ClosestSide) };
    if (consumeShapeRadius(stream, radii[0])) {
        if (ellipse) {
            if (!consumeShapeRadius(stream, radii[1]))
                return false;
        }
    }
    Value x;
    Value y;
    if (!consumeShapeCenter(stream, x, y) || !stream.atEnd())
        return false;
    if (ellipse) {
        Value arguments[4] = { radii[0], radii[1], x, y };
        value = makeFunction(arena, Keyword::Ellipse, arguments, 4);
    } else {
        Value arguments[3] = { radii[0], x, y };
        value = makeFunction(arena, Keyword::Circle, arguments, 3);
    }
    return true;
}

bool consumePolygonShape(ValueStream& stream, Arena& arena, Value& value)
{
    ValueBuilder<512> arguments;
    Value rule = Value::keyword(Keyword::Nonzero);
    bool prefix = false;
    if (stream.peek().isIdent("nonzero") || stream.peek().isIdent("evenodd")) {
        rule = Value::keyword(lookupKeyword(stream.next().value));
        prefix = true;
    }
    Value round;
    if (stream.peek().isIdent("round")) {
        stream.next();
        if (!consumeAnyLength(stream, round, NumberRange::NonNegative))
            return false;
        prefix = true;
    }
    if (prefix && !stream.consumeComma())
        return false;
    arguments.add(rule);
    arguments.add(round);
    do {
        Value x;
        Value y;
        if (!consumeLengthPercentage(stream, x) || !consumeLengthPercentage(stream, y))
            return false;
        if (!arguments.add(x) || !arguments.add(y))
            return false;
    } while (stream.consumeComma());
    if (!stream.atEnd())
        return false;
    value = arguments.function(arena, Keyword::Polygon);
    return true;
}

bool consumePathShape(ValueStream& stream, Arena& arena, Value& value)
{
    Value rule = Value::keyword(Keyword::Nonzero);
    if (stream.peek().isIdent("nonzero") || stream.peek().isIdent("evenodd")) {
        rule = Value::keyword(lookupKeyword(stream.next().value));
        if (!stream.consumeComma())
            return false;
    }
    const Token& token = stream.peek();
    if (token.type != TokenType::String || !validatePathData(token.value))
        return false;
    Value data;
    consumeString(stream, data);
    if (!stream.atEnd())
        return false;
    Value arguments[2] = { rule, data };
    value = makeFunction(arena, Keyword::Path, arguments, 2);
    return true;
}

bool consumeShadowLengths(ValueStream& stream, bool box, Value lengths[4], u32& count)
{
    count = 0;
    Value item;
    if (!consumeAnyLength(stream, item))
        return false;
    lengths[count++] = item;
    if (!consumeAnyLength(stream, item))
        return false;
    lengths[count++] = item;
    if (consumeAnyLength(stream, item, NumberRange::NonNegative)) {
        lengths[count++] = item;
        if (box && consumeAnyLength(stream, item))
            lengths[count++] = item;
    }
    return true;
}

bool consumeCubicBezier(ValueStream& inner, Arena& arena, Value& value)
{
    Value arguments[4];
    for (u32 index = 0; index < 4; ++index) {
        if (index && !inner.consumeComma())
            return false;
        if (!consumeNumber(inner, arguments[index]))
            return false;
        if ((index == 0 || index == 2) && (arguments[index].kind != ValueKind::Number || arguments[index].number < 0 || arguments[index].number > 1))
            return false;
    }
    if (!inner.atEnd())
        return false;
    value = makeFunction(arena, Keyword::CubicBezier, arguments, 4);
    return true;
}

bool consumeSteps(ValueStream& inner, Arena& arena, Value& value)
{
    Value count;
    if (!consumeInteger(inner, count, 1))
        return false;
    Value position = Value::keyword(Keyword::JumpEnd);
    if (inner.consumeComma()) {
        const Token& token = inner.next();
        Keyword keyword = token.type == TokenType::Ident ? lookupKeyword(token.value) : Keyword::Invalid;
        switch (keyword) {
        case Keyword::JumpStart:
        case Keyword::Start:
            position = Value::keyword(Keyword::JumpStart);
            break;
        case Keyword::JumpEnd:
        case Keyword::End:
            position = Value::keyword(Keyword::JumpEnd);
            break;
        case Keyword::JumpNone:
        case Keyword::JumpBoth:
            position = Value::keyword(keyword);
            break;
        default:
            return false;
        }
    }
    if (!inner.atEnd())
        return false;
    if (position.isKeyword(Keyword::JumpNone) && count.integer < 2)
        return false;
    Value arguments[2] = { count, position };
    value = makeFunction(arena, Keyword::Steps, arguments, 2);
    return true;
}

bool consumeLinearEasing(ValueStream& inner, Arena& arena, Value& value)
{
    ValueBuilder<256> points;
    u32 numbers = 0;
    do {
        Value output;
        Value positions[2];
        u32 positionCount = 0;
        bool hasOutput = false;
        for (u32 round = 0; round < 3; ++round) {
            if (!hasOutput && consumeNumber(inner, output)) {
                hasOutput = true;
                continue;
            }
            if (positionCount < 2 && consumePercentage(inner, positions[positionCount])) {
                ++positionCount;
                continue;
            }
            break;
        }
        if (!hasOutput)
            return false;
        ++numbers;
        if (positionCount == 0) {
            if (!points.add(makePair(arena, output, Value())))
                return false;
        }
        for (u32 index = 0; index < positionCount; ++index) {
            if (!points.add(makePair(arena, output, positions[index])))
                return false;
        }
    } while (inner.consumeComma());
    if (!inner.atEnd() || numbers < 2)
        return false;
    value = points.function(arena, Keyword::Linear);
    return true;
}

bool consumeTransformArguments(ValueStream& inner, u32 minimum, u32 maximum, bool (*item)(ValueStream&, u32, Value&), ValueBuilder<16>& arguments)
{
    for (u32 index = 0; index < maximum; ++index) {
        if (index) {
            if (inner.atEnd())
                break;
            if (!inner.consumeComma())
                return false;
        }
        Value argument;
        if (!item(inner, index, argument))
            return false;
        arguments.add(argument);
    }
    return arguments.count() >= minimum && inner.atEnd();
}

bool transformNumber(ValueStream& stream, u32, Value& value)
{
    return consumeNumber(stream, value);
}

bool transformScale(ValueStream& stream, u32, Value& value)
{
    return consumeNumberPercent(stream, value, NumberRange::Any);
}

bool transformAngle(ValueStream& stream, u32, Value& value)
{
    return consumeAngle(stream, value, true);
}

bool transformLengthPercentage(ValueStream& stream, u32, Value& value)
{
    return consumeLengthPercentage(stream, value);
}

bool transformLength(ValueStream& stream, u32, Value& value)
{
    return consumeAnyLength(stream, value);
}

bool transformTranslate3d(ValueStream& stream, u32 index, Value& value)
{
    return index == 2 ? consumeAnyLength(stream, value) : consumeLengthPercentage(stream, value);
}

bool transformRotate3d(ValueStream& stream, u32 index, Value& value)
{
    return index == 3 ? consumeAngle(stream, value, true) : consumeNumber(stream, value);
}

bool transformPerspective(ValueStream& stream, u32, Value& value)
{
    if (consumeIdentKeyword(stream, Keyword::None)) {
        value = Value::keyword(Keyword::None);
        return true;
    }
    return consumeAnyLength(stream, value, NumberRange::NonNegative);
}

}

bool consumeShadow(ValueStream& stream, bool box, Value& value)
{
    Value color;
    bool hasColor = false;
    bool hasLengths = false;
    bool inset = false;
    Value lengths[4];
    u32 count = 0;
    for (u32 round = 0; round < 3; ++round) {
        if (!hasColor && consumeColor(stream, color)) {
            hasColor = true;
            continue;
        }
        if (!hasLengths && consumeShadowLengths(stream, box, lengths, count)) {
            hasLengths = true;
            continue;
        }
        if (box && !inset && consumeIdentKeyword(stream, Keyword::Inset)) {
            inset = true;
            continue;
        }
        break;
    }
    if (!hasLengths)
        return false;
    Value zero = Value::dimension(0, Unit::Px);
    if (box) {
        Value parts[6] = { lengths[0], lengths[1], count > 2 ? lengths[2] : zero, count > 3 ? lengths[3] : zero, hasColor ? color : Value(), inset ? Value::keyword(Keyword::Inset) : Value() };
        value = makeList(stream.arena(), parts, 6, ListSeparator::Space);
    } else {
        Value parts[4] = { lengths[0], lengths[1], count > 2 ? lengths[2] : zero, hasColor ? color : Value() };
        value = makeList(stream.arena(), parts, 4, ListSeparator::Space);
    }
    return true;
}

bool consumeEasing(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Ident) {
        Keyword keyword = lookupKeyword(token.value);
        switch (keyword) {
        case Keyword::Linear:
        case Keyword::Ease:
        case Keyword::EaseIn:
        case Keyword::EaseOut:
        case Keyword::EaseInOut:
        case Keyword::StepStart:
        case Keyword::StepEnd:
            stream.next();
            value = Value::keyword(keyword);
            return true;
        default:
            return false;
        }
    }
    if (token.type != TokenType::Function)
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    bool parsed = false;
    if (token.isFunction("cubic-bezier"))
        parsed = consumeCubicBezier(inner, stream.arena(), value);
    else if (token.isFunction("steps"))
        parsed = consumeSteps(inner, stream.arena(), value);
    else if (token.isFunction("linear"))
        parsed = consumeLinearEasing(inner, stream.arena(), value);
    return parsed || rewind(stream, saved);
}

bool consumeBasicShape(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Function)
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    bool parsed = false;
    if (token.isFunction("inset"))
        parsed = consumeInsetShape(inner, stream.arena(), value);
    else if (token.isFunction("circle"))
        parsed = consumeCircleShape(inner, stream.arena(), false, value);
    else if (token.isFunction("ellipse"))
        parsed = consumeCircleShape(inner, stream.arena(), true, value);
    else if (token.isFunction("polygon"))
        parsed = consumePolygonShape(inner, stream.arena(), value);
    else if (token.isFunction("path"))
        parsed = consumePathShape(inner, stream.arena(), value);
    else if (token.isFunction("rect"))
        parsed = consumeRectShape(inner, stream.arena(), false, value);
    else if (token.isFunction("xywh"))
        parsed = consumeRectShape(inner, stream.arena(), true, value);
    return parsed || rewind(stream, saved);
}

bool consumeTransformFunction(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Function)
        return false;
    Keyword name = lookupKeyword(token.value);
    u32 minimum = 1;
    u32 maximum = 1;
    bool (*item)(ValueStream&, u32, Value&) = nullptr;
    switch (name) {
    case Keyword::Matrix:
        minimum = maximum = 6;
        item = transformNumber;
        break;
    case Keyword::Matrix3d:
        minimum = maximum = 16;
        item = transformNumber;
        break;
    case Keyword::Translate:
        maximum = 2;
        item = transformLengthPercentage;
        break;
    case Keyword::Translatex:
    case Keyword::Translatey:
        item = transformLengthPercentage;
        break;
    case Keyword::Translatez:
        item = transformLength;
        break;
    case Keyword::Translate3d:
        minimum = maximum = 3;
        item = transformTranslate3d;
        break;
    case Keyword::Scale:
        maximum = 2;
        item = transformScale;
        break;
    case Keyword::Scalex:
    case Keyword::Scaley:
    case Keyword::Scalez:
        item = transformScale;
        break;
    case Keyword::Scale3d:
        minimum = maximum = 3;
        item = transformScale;
        break;
    case Keyword::Rotate:
    case Keyword::Rotatex:
    case Keyword::Rotatey:
    case Keyword::Rotatez:
    case Keyword::Skewx:
    case Keyword::Skewy:
        item = transformAngle;
        break;
    case Keyword::Skew:
        maximum = 2;
        item = transformAngle;
        break;
    case Keyword::Rotate3d:
        minimum = maximum = 4;
        item = transformRotate3d;
        break;
    case Keyword::Perspective:
        item = transformPerspective;
        break;
    default:
        return false;
    }
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    ValueBuilder<16> arguments;
    if (!consumeTransformArguments(inner, minimum, maximum, item, arguments))
        return rewind(stream, saved);
    value = arguments.function(stream.arena(), name);
    return true;
}

bool consumeFilterFunction(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Function)
        return false;
    Keyword name = lookupKeyword(token.value);
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    Value argument;
    switch (name) {
    case Keyword::Blur:
        if (inner.atEnd())
            argument = Value::dimension(0, Unit::Px);
        else if (!consumeAnyLength(inner, argument, NumberRange::NonNegative))
            return rewind(stream, saved);
        break;
    case Keyword::Brightness:
    case Keyword::Contrast:
    case Keyword::Grayscale:
    case Keyword::Invert:
    case Keyword::Opacity:
    case Keyword::Saturate:
    case Keyword::Sepia:
        if (inner.atEnd())
            argument = Value::numberValue(1);
        else if (!consumeNumberPercent(inner, argument, NumberRange::NonNegative))
            return rewind(stream, saved);
        break;
    case Keyword::HueRotate:
        if (inner.atEnd())
            argument = Value::dimension(0, Unit::Deg);
        else if (!consumeAngle(inner, argument, true))
            return rewind(stream, saved);
        break;
    case Keyword::DropShadow:
        if (!consumeShadow(inner, false, argument))
            return rewind(stream, saved);
        break;
    default:
        return rewind(stream, saved);
    }
    if (!inner.atEnd())
        return rewind(stream, saved);
    value = makeFunction(stream.arena(), name, &argument, 1);
    return true;
}

}
