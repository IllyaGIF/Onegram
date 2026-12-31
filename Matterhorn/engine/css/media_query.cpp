#include "css/media_query.h"

#include "css/property_parser.h"

namespace mh::css {

namespace {

enum class FeatureType : u8 {
    Length,
    Ratio,
    Number,
    Integer,
    Resolution,
    Keyword,
    Style,
};

enum FeatureDomain : u8 {
    kMediaFeature = 1,
    kContainerFeature = 2,
};

struct FeatureInfo {
    StringView name;
    FeatureType type;
    u8 domains;
    bool range;
};

enum FeatureId : u16 {
    kFeatureWidth,
    kFeatureHeight,
    kFeatureInlineSize,
    kFeatureBlockSize,
    kFeatureAspectRatio,
    kFeatureOrientation,
    kFeatureResolution,
    kFeatureDevicePixelRatio,
    kFeatureDeviceWidth,
    kFeatureDeviceHeight,
    kFeatureDeviceAspectRatio,
    kFeatureColor,
    kFeatureColorIndex,
    kFeatureMonochrome,
    kFeatureColorGamut,
    kFeatureDisplayMode,
    kFeatureDynamicRange,
    kFeatureVideoDynamicRange,
    kFeatureForcedColors,
    kFeatureGrid,
    kFeatureHover,
    kFeatureAnyHover,
    kFeaturePointer,
    kFeatureAnyPointer,
    kFeatureInvertedColors,
    kFeatureOverflowBlock,
    kFeatureOverflowInline,
    kFeaturePrefersColorScheme,
    kFeaturePrefersContrast,
    kFeaturePrefersReducedMotion,
    kFeaturePrefersReducedTransparency,
    kFeaturePrefersReducedData,
    kFeatureScan,
    kFeatureScripting,
    kFeatureUpdate,
    kFeatureTransform3d,
    kFeatureStyle,
    kFeatureCount,
};

constexpr FeatureInfo kFeatures[kFeatureCount] = {
    { "width", FeatureType::Length, kMediaFeature | kContainerFeature, true },
    { "height", FeatureType::Length, kMediaFeature | kContainerFeature, true },
    { "inline-size", FeatureType::Length, kContainerFeature, true },
    { "block-size", FeatureType::Length, kContainerFeature, true },
    { "aspect-ratio", FeatureType::Ratio, kMediaFeature | kContainerFeature, true },
    { "orientation", FeatureType::Keyword, kMediaFeature | kContainerFeature, false },
    { "resolution", FeatureType::Resolution, kMediaFeature, true },
    { "-webkit-device-pixel-ratio", FeatureType::Number, kMediaFeature, true },
    { "device-width", FeatureType::Length, kMediaFeature, true },
    { "device-height", FeatureType::Length, kMediaFeature, true },
    { "device-aspect-ratio", FeatureType::Ratio, kMediaFeature, true },
    { "color", FeatureType::Integer, kMediaFeature, true },
    { "color-index", FeatureType::Integer, kMediaFeature, true },
    { "monochrome", FeatureType::Integer, kMediaFeature, true },
    { "color-gamut", FeatureType::Keyword, kMediaFeature, false },
    { "display-mode", FeatureType::Keyword, kMediaFeature, false },
    { "dynamic-range", FeatureType::Keyword, kMediaFeature, false },
    { "video-dynamic-range", FeatureType::Keyword, kMediaFeature, false },
    { "forced-colors", FeatureType::Keyword, kMediaFeature, false },
    { "grid", FeatureType::Integer, kMediaFeature, false },
    { "hover", FeatureType::Keyword, kMediaFeature, false },
    { "any-hover", FeatureType::Keyword, kMediaFeature, false },
    { "pointer", FeatureType::Keyword, kMediaFeature, false },
    { "any-pointer", FeatureType::Keyword, kMediaFeature, false },
    { "inverted-colors", FeatureType::Keyword, kMediaFeature, false },
    { "overflow-block", FeatureType::Keyword, kMediaFeature, false },
    { "overflow-inline", FeatureType::Keyword, kMediaFeature, false },
    { "prefers-color-scheme", FeatureType::Keyword, kMediaFeature, false },
    { "prefers-contrast", FeatureType::Keyword, kMediaFeature, false },
    { "prefers-reduced-motion", FeatureType::Keyword, kMediaFeature, false },
    { "prefers-reduced-transparency", FeatureType::Keyword, kMediaFeature, false },
    { "prefers-reduced-data", FeatureType::Keyword, kMediaFeature, false },
    { "scan", FeatureType::Keyword, kMediaFeature, false },
    { "scripting", FeatureType::Keyword, kMediaFeature, false },
    { "update", FeatureType::Keyword, kMediaFeature, false },
    { "-webkit-transform-3d", FeatureType::Integer, kMediaFeature, false },
    { "style", FeatureType::Style, kContainerFeature, false },
};

bool lookupFeature(StringView name, u8 domain, u16& id, FeatureComparison& prefix)
{
    prefix = FeatureComparison::None;
    StringView base = name;
    if (name.length() > 4 && StringView(name.data(), 4).equalsIgnoringAsciiCase("min-")) {
        prefix = FeatureComparison::GreaterEqual;
        base = name.substring(4);
    } else if (name.length() > 4 && StringView(name.data(), 4).equalsIgnoringAsciiCase("max-")) {
        prefix = FeatureComparison::LessEqual;
        base = name.substring(4);
    } else if (name.length() > 12 && StringView(name.data(), 12).equalsIgnoringAsciiCase("-webkit-min-")) {
        prefix = FeatureComparison::GreaterEqual;
        base = StringView("-webkit-device-pixel-ratio");
        if (!name.substring(12).equalsIgnoringAsciiCase("device-pixel-ratio"))
            return false;
    } else if (name.length() > 12 && StringView(name.data(), 12).equalsIgnoringAsciiCase("-webkit-max-")) {
        prefix = FeatureComparison::LessEqual;
        base = StringView("-webkit-device-pixel-ratio");
        if (!name.substring(12).equalsIgnoringAsciiCase("device-pixel-ratio"))
            return false;
    }
    for (u16 index = 0; index < kFeatureCount; ++index) {
        const FeatureInfo& info = kFeatures[index];
        if (!(info.domains & domain) || !base.equalsIgnoringAsciiCase(info.name))
            continue;
        if (prefix != FeatureComparison::None && !info.range)
            return false;
        id = index;
        return true;
    }
    return false;
}

bool consumeRatio(ValueStream& stream, Value& value)
{
    Value numerator;
    if (!consumeNumber(stream, numerator, NumberRange::NonNegative))
        return false;
    Value denominator = Value::numberValue(1);
    if (stream.consumeDelim('/') && !consumeNumber(stream, denominator, NumberRange::NonNegative))
        return false;
    if (numerator.kind != ValueKind::Number || denominator.kind != ValueKind::Number)
        return false;
    value = Value::numberValue(denominator.number == 0 ? 3.0e38f : numerator.number / denominator.number);
    return true;
}

bool consumeFeatureValue(ValueStream& stream, FeatureType type, Value& value)
{
    switch (type) {
    case FeatureType::Length: {
        LengthOptions options;
        if (consumeLength(stream, value, options))
            return true;
        Value zero;
        if (!consumeNumber(stream, zero) || zero.kind != ValueKind::Number || zero.number != 0)
            return false;
        value = Value::dimension(0, Unit::Px);
        return true;
    }
    case FeatureType::Ratio:
        return consumeRatio(stream, value);
    case FeatureType::Number:
        return consumeNumber(stream, value);
    case FeatureType::Integer:
        return consumeInteger(stream, value, 0);
    case FeatureType::Resolution:
        if (stream.peek().isIdent("infinite")) {
            stream.next();
            value = Value::dimension(3.0e38f, Unit::Dppx);
            return true;
        }
        return consumeResolution(stream, value);
    case FeatureType::Keyword: {
        const Token& token = stream.peek();
        if (token.type != TokenType::Ident)
            return false;
        stream.next();
        value = makeText(stream.arena(), ValueKind::CustomIdent, token.value);
        return true;
    }
    case FeatureType::Style:
        return false;
    }
    return false;
}

bool consumeComparison(ValueStream& stream, FeatureComparison& comparison)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Delim)
        return false;
    u32 position = stream.mark();
    u32 delim = token.delim;
    if (delim != '<' && delim != '>' && delim != '=')
        return false;
    stream.next();
    if (delim == '=') {
        comparison = FeatureComparison::Equal;
        return true;
    }
    const TokenList& tokens = stream.tokens();
    u32 next = position + 1;
    bool equal = next < stream.end() && tokens[next].isDelim('=');
    if (equal)
        stream.next();
    comparison = delim == '<' ? (equal ? FeatureComparison::LessEqual : FeatureComparison::Less) : (equal ? FeatureComparison::GreaterEqual : FeatureComparison::Greater);
    return true;
}

bool isLess(FeatureComparison comparison)
{
    return comparison == FeatureComparison::Less || comparison == FeatureComparison::LessEqual;
}

Condition* makeCondition(Arena& arena, ConditionKind kind)
{
    Condition* condition = arena.make<Condition>();
    condition->children = nullptr;
    condition->test = nullptr;
    condition->payload = nullptr;
    condition->childCount = 0;
    condition->kind = kind;
    condition->result = false;
    return condition;
}

const Condition* parseFeature(ValueStream& stream, ConditionDomain domain)
{
    u8 mask = domain == ConditionDomain::Media ? kMediaFeature : kContainerFeature;
    FeatureTest* test = stream.arena().make<FeatureTest>();
    test->firstOp = FeatureComparison::None;
    test->secondOp = FeatureComparison::None;
    test->boolean = false;
    const Token& first = stream.peek();
    u16 id;
    FeatureComparison prefix;
    if (first.type == TokenType::Ident) {
        u32 saved = stream.mark();
        stream.next();
        if (!lookupFeature(first.value, mask, id, prefix)) {
            stream.reset(saved);
            return nullptr;
        }
        test->feature = id;
        const FeatureInfo& info = kFeatures[id];
        if (stream.atEnd()) {
            if (prefix != FeatureComparison::None)
                return nullptr;
            test->boolean = true;
        } else if (stream.peek().type == TokenType::Colon) {
            stream.next();
            if (!consumeFeatureValue(stream, info.type, test->second))
                return nullptr;
            test->secondOp = prefix == FeatureComparison::None ? FeatureComparison::Equal : prefix;
        } else {
            if (prefix != FeatureComparison::None || !info.range)
                return nullptr;
            FeatureComparison comparison;
            if (!consumeComparison(stream, comparison) || !consumeFeatureValue(stream, info.type, test->second))
                return nullptr;
            test->secondOp = comparison;
        }
    } else {
        const TokenList& tokens = stream.tokens();
        u32 nameIndex = stream.mark();
        while (nameIndex < stream.end()) {
            const Token& token = tokens[nameIndex];
            if (token.type == TokenType::Ident && !token.value.equalsIgnoringAsciiCase("infinite"))
                break;
            nameIndex = token.opensBlock() ? token.match + 1 : nameIndex + 1;
        }
        if (nameIndex >= stream.end() || !lookupFeature(tokens[nameIndex].value, mask, id, prefix) || prefix != FeatureComparison::None || !kFeatures[id].range)
            return nullptr;
        const FeatureInfo& info = kFeatures[id];
        FeatureComparison comparison;
        if (!consumeFeatureValue(stream, info.type, test->first) || !consumeComparison(stream, comparison))
            return nullptr;
        if (stream.mark() > nameIndex || stream.next().type != TokenType::Ident)
            return nullptr;
        test->feature = id;
        test->firstOp = comparison;
        if (!stream.atEnd()) {
            FeatureComparison second;
            if (!consumeComparison(stream, second) || !consumeFeatureValue(stream, info.type, test->second))
                return nullptr;
            if (comparison == FeatureComparison::Equal || second == FeatureComparison::Equal || isLess(comparison) != isLess(second))
                return nullptr;
            test->secondOp = second;
        }
    }
    if (!stream.atEnd())
        return nullptr;
    Condition* condition = makeCondition(stream.arena(), ConditionKind::Feature);
    condition->test = test;
    return condition;
}

const Condition* parseInParens(ValueStream& stream, ConditionDomain domain);

const Condition* parseConditionInternal(ValueStream& stream, ConditionDomain domain, bool allowOr)
{
    Arena& arena = stream.arena();
    if (stream.peek().isIdent("not")) {
        stream.next();
        const Condition* inner = parseInParens(stream, domain);
        if (!inner)
            return nullptr;
        Condition* condition = makeCondition(arena, ConditionKind::Not);
        const Condition** children = static_cast<const Condition**>(arena.allocate(sizeof(Condition*), alignof(Condition*)));
        children[0] = inner;
        condition->children = children;
        condition->childCount = 1;
        return condition;
    }
    const Condition* first = parseInParens(stream, domain);
    if (!first)
        return nullptr;
    const Condition* items[64];
    u16 count = 0;
    items[count++] = first;
    ConditionKind kind = ConditionKind::And;
    bool sawOperator = false;
    while (!stream.atEnd()) {
        const Token& token = stream.peek();
        bool isAnd = token.isIdent("and");
        bool isOr = token.isIdent("or");
        if (!isAnd && !isOr)
            break;
        if (isOr && !allowOr)
            return nullptr;
        ConditionKind current = isAnd ? ConditionKind::And : ConditionKind::Or;
        if (sawOperator && current != kind)
            return nullptr;
        kind = current;
        sawOperator = true;
        stream.next();
        const Condition* next = parseInParens(stream, domain);
        if (!next || count == 64)
            return nullptr;
        items[count++] = next;
    }
    if (count == 1)
        return first;
    Condition* condition = makeCondition(arena, kind);
    const Condition** children = static_cast<const Condition**>(arena.allocate(sizeof(Condition*) * count, alignof(Condition*)));
    for (u16 index = 0; index < count; ++index)
        children[index] = items[index];
    condition->children = children;
    condition->childCount = count;
    return condition;
}

const Condition* parseStyleQuery(ValueStream& inner)
{
    const Token& name = inner.peek();
    if (name.type != TokenType::Ident || !name.value.startsWith("--"))
        return nullptr;
    Condition* condition = makeCondition(inner.arena(), ConditionKind::Feature);
    FeatureTest* test = inner.arena().make<FeatureTest>();
    test->feature = kFeatureStyle;
    test->firstOp = FeatureComparison::None;
    test->secondOp = FeatureComparison::None;
    test->boolean = true;
    test->first = makeText(inner.arena(), ValueKind::CustomIdent, name.value);
    inner.next();
    if (inner.peek().type == TokenType::Colon) {
        inner.next();
        TokenRange rest = inner.remaining();
        test->second = makeText(inner.arena(), ValueKind::Unparsed, inner.text(rest.begin, rest.end));
        test->boolean = false;
        test->secondOp = FeatureComparison::Equal;
        while (!inner.atEnd())
            inner.next();
    }
    condition->test = test;
    return condition;
}

bool isAnyValue(const TokenList& tokens, TokenRange range)
{
    for (u32 index = range.begin; index < range.end;) {
        const Token& token = tokens[index];
        if (token.type == TokenType::BadString || token.type == TokenType::BadUrl || token.type == TokenType::RightParen
            || token.type == TokenType::RightBracket || token.type == TokenType::RightBrace)
            return false;
        if (token.opensBlock() && !isAnyValue(tokens, TokenRange { index + 1, token.match < range.end ? token.match : range.end }))
            return false;
        index = token.opensBlock() ? (token.match < range.end ? token.match + 1 : range.end) : index + 1;
    }
    return true;
}

const Condition* parseInParens(ValueStream& stream, ConditionDomain domain)
{
    const Token& token = stream.peek();
    Arena& arena = stream.arena();
    if (token.type == TokenType::LeftParen) {
        stream.next();
        ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), arena);
        u32 start = inner.mark();
        const Condition* nested = parseConditionInternal(inner, domain, true);
        if (nested && inner.atEnd())
            return nested;
        inner.reset(start);
        const Condition* feature = parseFeature(inner, domain);
        if (feature)
            return feature;
        return isAnyValue(stream.tokens(), stream.blockContents(token)) ? makeCondition(arena, ConditionKind::False) : nullptr;
    }
    if (token.type == TokenType::Function) {
        stream.next();
        if (domain == ConditionDomain::Container && token.isFunction("style")) {
            ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), arena);
            const Condition* style = parseStyleQuery(inner);
            if (style && inner.atEnd())
                return style;
            ValueStream nestedStream(stream.tokens(), stream.source(), stream.blockContents(token), arena);
            const Condition* nested = parseConditionInternal(nestedStream, domain, true);
            if (nested && nestedStream.atEnd())
                return nested;
        }
        return isAnyValue(stream.tokens(), stream.blockContents(token)) ? makeCondition(arena, ConditionKind::False) : nullptr;
    }
    return nullptr;
}

double lengthToPixels(const Value& value, const MediaEnvironment& environment, const ContainerDimensions* sizes);

struct LengthContext {
    const MediaEnvironment& environment;
    const ContainerDimensions* sizes;
};

double calcLeaf(const Value& leaf, const void* context)
{
    const auto& lengths = *static_cast<const LengthContext*>(context);
    return lengthToPixels(leaf, lengths.environment, lengths.sizes);
}

double calcToPixels(const Value& value, const MediaEnvironment& environment, const ContainerDimensions* sizes)
{
    const LengthContext context { environment, sizes };
    return evaluateCalc(static_cast<const CalcValue*>(value.pointer)->root, calcLeaf, &context);
}

bool calcUsesViewport(const CalcNode* node)
{
    if (node->op == CalcOp::Leaf)
        return node->leaf.kind == ValueKind::Dimension && node->leaf.unit >= Unit::Vw && node->leaf.unit <= Unit::Vb;
    for (u32 index = 0; index < node->childCount; ++index) {
        if (calcUsesViewport(node->children[index]))
            return true;
    }
    return false;
}

bool valueUsesViewport(const Value& value)
{
    if (value.kind == ValueKind::Calc)
        return calcUsesViewport(static_cast<const CalcValue*>(value.pointer)->root);
    return value.kind == ValueKind::Dimension && value.unit >= Unit::Vw && value.unit <= Unit::Vb;
}

double lengthToPixels(const Value& value, const MediaEnvironment& environment, const ContainerDimensions* sizes)
{
    if (value.kind == ValueKind::Calc)
        return calcToPixels(value, environment, sizes);
    if (value.kind != ValueKind::Dimension)
        return value.kind == ValueKind::Number ? value.number : 0;
    const float fontSize = sizes ? sizes->fontSize : environment.fontSize;
    const float rootFontSize = sizes ? sizes->rootFontSize : environment.fontSize;
    switch (value.unit) {
    case Unit::Px:
        return value.number;
    case Unit::Em:
        return value.number * fontSize;
    case Unit::Rem:
        return value.number * rootFontSize;
    case Unit::Ex:
        return value.number * fontSize * 0.5;
    case Unit::Rex:
        return value.number * rootFontSize * 0.5;
    case Unit::Ch:
        return value.number * fontSize * 0.5;
    case Unit::Rch:
        return value.number * rootFontSize * 0.5;
    case Unit::Cap:
        return value.number * fontSize * 0.7;
    case Unit::Rcap:
        return value.number * rootFontSize * 0.7;
    case Unit::Ic:
        return value.number * fontSize;
    case Unit::Ric:
        return value.number * rootFontSize;
    case Unit::Lh:
        return value.number * fontSize * 1.2;
    case Unit::Rlh:
        return value.number * rootFontSize * 1.2;
    case Unit::Vw:
    case Unit::Vi:
        return value.number * environment.viewportWidth / 100;
    case Unit::Vh:
    case Unit::Vb:
        return value.number * environment.largeViewportHeight / 100;
    case Unit::Svh:
        return value.number * environment.viewportHeight / 100;
    case Unit::Dvh:
        return value.number * environment.dynamicViewportHeight / 100;
    case Unit::Vmin:
        return value.number * (environment.viewportWidth < environment.largeViewportHeight ? environment.viewportWidth : environment.largeViewportHeight) / 100;
    case Unit::Vmax:
        return value.number * (environment.viewportWidth > environment.largeViewportHeight ? environment.viewportWidth : environment.largeViewportHeight) / 100;
    default:
        return value.number;
    }
}

double numericValue(const Value& value, FeatureType type, const MediaEnvironment& environment, const ContainerDimensions* sizes)
{
    switch (type) {
    case FeatureType::Length:
        return lengthToPixels(value, environment, sizes);
    case FeatureType::Integer:
        if (value.kind == ValueKind::Integer)
            return value.integer;
        break;
    default:
        break;
    }
    return value.kind == ValueKind::Calc ? calcToPixels(value, environment, sizes) : value.number;
}

bool compare(double actual, FeatureComparison comparison, double expected)
{
    constexpr double kEpsilon = 1e-6;
    switch (comparison) {
    case FeatureComparison::Equal:
        return actual > expected - kEpsilon && actual < expected + kEpsilon;
    case FeatureComparison::Less:
        return actual < expected - kEpsilon;
    case FeatureComparison::LessEqual:
        return actual < expected + kEpsilon;
    case FeatureComparison::Greater:
        return actual > expected + kEpsilon;
    case FeatureComparison::GreaterEqual:
        return actual > expected - kEpsilon;
    case FeatureComparison::None:
        return true;
    }
    return false;
}

bool keywordFeature(const FeatureTest& test, const MediaEnvironment& environment, const ContainerDimensions* sizes)
{
    StringView value = test.second.text();
    auto is = [&](StringView name) { return value.equalsIgnoringAsciiCase(name); };
    switch (test.feature) {
    case kFeatureOrientation:
        if (test.boolean)
            return true;
        return (sizes ? sizes->height >= sizes->width : environment.viewportHeight >= environment.viewportWidth) ? is("portrait") : is("landscape");
    case kFeatureColorGamut:
        return test.boolean || is("srgb");
    case kFeatureDisplayMode:
        if (test.boolean)
            return true;
        if (environment.fullscreen)
            return is("fullscreen");
        return environment.standalone ? is("standalone") : is("browser");
    case kFeatureDynamicRange:
    case kFeatureVideoDynamicRange:
        return test.boolean || is("standard");
    case kFeatureForcedColors:
        return test.boolean ? environment.forcedColors : (environment.forcedColors ? is("active") : is("none"));
    case kFeatureHover:
    case kFeatureAnyHover: {
        u8 hover = test.feature == kFeatureHover ? environment.hover : environment.anyHover;
        return test.boolean ? hover != 0 : (hover ? is("hover") : is("none"));
    }
    case kFeaturePointer:
    case kFeatureAnyPointer: {
        u8 pointer = test.feature == kFeaturePointer ? environment.pointer : environment.anyPointer;
        if (test.boolean)
            return pointer != 0;
        return pointer == 0 ? is("none") : pointer == 1 ? is("coarse") : is("fine");
    }
    case kFeatureInvertedColors:
        return test.boolean ? environment.invertedColors : (environment.invertedColors ? is("inverted") : is("none"));
    case kFeatureOverflowBlock:
        return test.boolean || (environment.print ? is("paged") : is("scroll"));
    case kFeatureOverflowInline:
        return test.boolean || (environment.print ? is("none") : is("scroll"));
    case kFeaturePrefersColorScheme:
        return test.boolean || (environment.colorScheme == ColorScheme::Dark ? is("dark") : is("light"));
    case kFeaturePrefersContrast:
        if (test.boolean)
            return environment.contrast != 0;
        return environment.contrast == 0 ? is("no-preference") : environment.contrast == 1 ? is("more") : environment.contrast == 2 ? is("less") : is("custom");
    case kFeaturePrefersReducedMotion:
        return test.boolean ? environment.reducedMotion : (environment.reducedMotion ? is("reduce") : is("no-preference"));
    case kFeaturePrefersReducedTransparency:
        return test.boolean ? environment.reducedTransparency : (environment.reducedTransparency ? is("reduce") : is("no-preference"));
    case kFeaturePrefersReducedData:
        return test.boolean ? environment.reducedData : (environment.reducedData ? is("reduce") : is("no-preference"));
    case kFeatureScan:
        return !test.boolean && is("progressive");
    case kFeatureScripting:
        return test.boolean ? environment.scripting : (environment.scripting ? is("enabled") : is("none"));
    case kFeatureUpdate:
        return test.boolean ? !environment.print : (environment.print ? is("none") : is("fast"));
    default:
        return false;
    }
}

double featureValue(u16 feature, const MediaEnvironment& environment)
{
    switch (feature) {
    case kFeatureWidth:
        return environment.viewportWidth;
    case kFeatureHeight:
        return environment.viewportHeight;
    case kFeatureAspectRatio:
        return environment.viewportHeight > 0 ? environment.viewportWidth / environment.viewportHeight : 0;
    case kFeatureResolution:
    case kFeatureDevicePixelRatio:
        return environment.devicePixelRatio;
    case kFeatureDeviceWidth:
        return environment.deviceWidth;
    case kFeatureDeviceHeight:
        return environment.deviceHeight;
    case kFeatureDeviceAspectRatio:
        return environment.deviceHeight > 0 ? environment.deviceWidth / environment.deviceHeight : 0;
    case kFeatureColor:
        return environment.colorBits;
    case kFeatureColorIndex:
    case kFeatureMonochrome:
        return 0;
    case kFeatureGrid:
        return 0;
    case kFeatureTransform3d:
        return 1;
    default:
        return 0;
    }
}

bool evaluateFeature(const FeatureTest& test, const MediaEnvironment& environment, const ContainerDimensions* sizes)
{
    const FeatureInfo& info = kFeatures[test.feature];
    if (info.type == FeatureType::Keyword)
        return keywordFeature(test, environment, sizes);
    if (info.type == FeatureType::Style)
        return false;
    double actual = featureValue(test.feature, environment);
    if (sizes) {
        switch (test.feature) {
        case kFeatureWidth:
            actual = sizes->width;
            break;
        case kFeatureHeight:
            actual = sizes->height;
            break;
        case kFeatureInlineSize:
            actual = sizes->vertical ? sizes->height : sizes->width;
            break;
        case kFeatureBlockSize:
            actual = sizes->vertical ? sizes->width : sizes->height;
            break;
        case kFeatureAspectRatio:
            actual = sizes->height > 0 ? sizes->width / sizes->height : sizes->width > 0 ? __builtin_huge_val() : 0;
            break;
        }
    }
    if (test.boolean)
        return actual != 0;
    if (test.firstOp != FeatureComparison::None && !compare(numericValue(test.first, info.type, environment, sizes), test.firstOp, actual))
        return false;
    if (test.secondOp != FeatureComparison::None && !compare(actual, test.secondOp, numericValue(test.second, info.type, environment, sizes)))
        return false;
    return true;
}

enum class Truth : u8 { False, True, Unknown };

Truth evaluate(const Condition* condition, const MediaEnvironment& environment, const ContainerDimensions* sizes = nullptr)
{
    switch (condition->kind) {
    case ConditionKind::And:
    case ConditionKind::Or: {
        const bool conjunction = condition->kind == ConditionKind::And;
        Truth result = conjunction ? Truth::True : Truth::False;
        for (u16 index = 0; index < condition->childCount; ++index) {
            const auto value = evaluate(condition->children[index], environment, sizes);
            if (value == (conjunction ? Truth::False : Truth::True))
                return value;
            if (value == Truth::Unknown)
                result = value;
        }
        return result;
    }
    case ConditionKind::Not: {
        const auto value = evaluate(condition->children[0], environment, sizes);
        return value == Truth::Unknown ? value : value == Truth::True ? Truth::False : Truth::True;
    }
    case ConditionKind::Feature:
        if (condition->test->feature == kFeatureStyle)
            return Truth::Unknown;
        return evaluateFeature(*condition->test, environment, sizes) ? Truth::True : Truth::False;
    case ConditionKind::Supports:
        return condition->result ? Truth::True : Truth::False;
    case ConditionKind::False:
        return Truth::Unknown;
    }
    return Truth::Unknown;
}

bool usesViewport(const Condition* condition)
{
    if (!condition)
        return false;
    if (condition->kind == ConditionKind::Feature) {
        u16 feature = condition->test->feature;
        if (feature == kFeatureWidth || feature == kFeatureHeight || feature == kFeatureAspectRatio || feature == kFeatureOrientation)
            return true;
        const FeatureTest& test = *condition->test;
        return valueUsesViewport(test.first) || valueUsesViewport(test.second);
    }
    for (u16 index = 0; index < condition->childCount; ++index) {
        if (usesViewport(condition->children[index]))
            return true;
    }
    return false;
}

bool parseMediaQuery(ValueStream& stream, MediaQuery& query)
{
    query.condition = nullptr;
    query.type = MediaType::All;
    query.negated = false;
    query.valid = true;
    const Token& first = stream.peek();
    if (first.type == TokenType::LeftParen || first.isIdent("not")) {
        u32 saved = stream.mark();
        const Condition* condition = parseConditionInternal(stream, ConditionDomain::Media, true);
        if (condition && stream.atEnd()) {
            query.condition = condition;
            return true;
        }
        stream.reset(saved);
    }
    if (stream.peek().isIdent("not")) {
        query.negated = true;
        stream.next();
    } else if (stream.peek().isIdent("only")) {
        stream.next();
    }
    const Token& type = stream.next();
    if (type.type != TokenType::Ident)
        return false;
    StringView name = type.value;
    if (name.equalsIgnoringAsciiCase("all"))
        query.type = MediaType::All;
    else if (name.equalsIgnoringAsciiCase("screen"))
        query.type = MediaType::Screen;
    else if (name.equalsIgnoringAsciiCase("print"))
        query.type = MediaType::Print;
    else if (name.equalsIgnoringAsciiCase("only") || name.equalsIgnoringAsciiCase("not") || name.equalsIgnoringAsciiCase("and") || name.equalsIgnoringAsciiCase("or") || name.equalsIgnoringAsciiCase("layer"))
        return false;
    else
        query.type = MediaType::Unknown;
    if (stream.atEnd())
        return true;
    if (!stream.next().isIdent("and"))
        return false;
    const Condition* condition = parseConditionInternal(stream, ConditionDomain::Media, false);
    if (!condition || !stream.atEnd())
        return false;
    query.condition = condition;
    return true;
}

}

const MediaQueryList* parseMediaQueryList(const TokenList& tokens, StringView source, TokenRange range, Arena& arena)
{
    MediaQuery queries[128];
    u32 count = 0;
    u32 index = range.begin;
    while (index < range.end && tokens[index].type == TokenType::Whitespace)
        ++index;
    bool empty = true;
    for (u32 probe = index; probe < range.end; ++probe) {
        if (tokens[probe].type != TokenType::Whitespace && tokens[probe].type != TokenType::EndOfFile)
            empty = false;
    }
    if (!empty) {
        u32 start = index;
        while (start <= range.end) {
            u32 stop = start;
            while (stop < range.end && tokens[stop].type != TokenType::Comma) {
                const Token& token = tokens[stop];
                stop = token.opensBlock() ? (token.match < range.end ? token.match + 1 : range.end) : stop + 1;
            }
            if (count < 128) {
                ValueStream stream(tokens, source, TokenRange { start, stop }, arena);
                MediaQuery& query = queries[count++];
                if (!parseMediaQuery(stream, query) || !stream.atEnd()) {
                    query.condition = nullptr;
                    query.type = MediaType::All;
                    query.negated = true;
                    query.valid = false;
                }
            }
            if (stop >= range.end)
                break;
            start = stop + 1;
        }
    }
    MediaQueryList* list = arena.make<MediaQueryList>();
    MediaQuery* storage = count ? arena.makeArray<MediaQuery>(count) : nullptr;
    for (u32 position = 0; position < count; ++position)
        storage[position] = queries[position];
    list->queries = storage;
    list->count = count;
    return list;
}

bool evaluateMediaQueryList(const MediaQueryList* list, const MediaEnvironment& environment)
{
    if (!list || list->count == 0)
        return true;
    for (u32 index = 0; index < list->count; ++index) {
        const MediaQuery& query = list->queries[index];
        if (!query.valid)
            continue;
        bool typeMatches = query.type == MediaType::All || (query.type == MediaType::Screen && !environment.print) || (query.type == MediaType::Print && environment.print);
        bool result = typeMatches && (!query.condition || evaluate(query.condition, environment) == Truth::True);
        if (query.negated)
            result = !result;
        if (result)
            return true;
    }
    return false;
}

const Condition* parseCondition(ValueStream& stream, ConditionDomain domain, bool allowOr)
{
    return parseConditionInternal(stream, domain, allowOr);
}

u8 requiredQueryAxes(const Condition* condition)
{
    if (!condition)
        return 0;
    if (condition->kind == ConditionKind::False)
        return kQueryUnknown;
    if (condition->kind == ConditionKind::Feature) {
        switch (condition->test->feature) {
        case kFeatureWidth:
            return kQueryWidth;
        case kFeatureHeight:
            return kQueryHeight;
        case kFeatureInlineSize:
            return kQueryInline;
        case kFeatureBlockSize:
            return kQueryBlock;
        case kFeatureOrientation:
        case kFeatureAspectRatio:
            return kQueryWidth | kQueryHeight;
        case kFeatureStyle:
            return kQueryStyle;
        }
    }
    u8 axes = 0;
    for (u16 index = 0; index < condition->childCount; ++index)
        axes |= requiredQueryAxes(condition->children[index]);
    return axes;
}

bool evaluateContainerSize(const Condition* condition, const MediaEnvironment& environment, const ContainerDimensions& sizes)
{
    return condition && evaluate(condition, environment, &sizes) == Truth::True;
}

bool evaluateCondition(const Condition* condition, const MediaEnvironment& environment)
{
    return condition && evaluate(condition, environment) == Truth::True;
}

bool mediaQueryUsesViewport(const MediaQueryList* list)
{
    if (!list)
        return false;
    for (u32 index = 0; index < list->count; ++index) {
        if (usesViewport(list->queries[index].condition))
            return true;
    }
    return false;
}

float resolveImageSizes(StringView sizes, const MediaEnvironment& environment, float automaticWidth)
{
    Arena arena(Pool::Style, 1024);
    TokenList tokens;
    tokenize(sizes, arena, tokens);
    u32 end = static_cast<u32>(tokens.size());
    while (end && tokens[end - 1].type == TokenType::EndOfFile)
        --end;
    for (u32 start = 0; start < end;) {
        u32 stop = start;
        u32 last = end;
        while (stop < end && tokens[stop].type != TokenType::Comma) {
            const Token& token = tokens[stop];
            if (token.type != TokenType::Whitespace)
                last = stop;
            stop = token.opensBlock() ? (token.match < end ? token.match + 1 : end) : stop + 1;
        }
        const u32 begin = start;
        start = stop + 1;
        if (last == end)
            continue;
        ValueStream size(tokens, sizes, TokenRange { last, stop }, arena);
        double width = automaticWidth;
        if (size.peek().isIdent("auto")) {
            ValueStream before(tokens, sizes, TokenRange { begin, last }, arena);
            if (automaticWidth < 0 || !before.atEnd())
                continue;
        } else {
            Value value;
            LengthOptions options;
            options.range = NumberRange::FiniteNonNegative;
            if (!consumeLength(size, value, options) || !size.atEnd())
                continue;
            width = lengthToPixels(value, environment, nullptr);
            if (!isFinite(width))
                continue;
        }
        ValueStream rest(tokens, sizes, TokenRange { begin, last }, arena);
        if (!rest.atEnd()) {
            const Condition* condition = parseConditionInternal(rest, ConditionDomain::Media, true);
            if (!condition || !rest.atEnd() || !evaluateCondition(condition, environment))
                continue;
        }
        return width > 0 ? static_cast<float>(width) : 0;
    }
    return environment.viewportWidth;
}

}
