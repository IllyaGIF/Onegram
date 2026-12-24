#include "css/property_parser.h"

#include "css/color.h"
#include "css/path_data.h"

namespace mh::css {

namespace {

bool rewind(ValueStream& stream, u32 mark)
{
    stream.reset(mark);
    return false;
}

bool peekIdent(ValueStream& stream, Keyword keyword)
{
    const Token& token = stream.peek();
    return token.type == TokenType::Ident && lookupKeyword(token.value) == keyword;
}

bool consumeIdent(ValueStream& stream, Keyword keyword, Value& value)
{
    if (!peekIdent(stream, keyword))
        return false;
    stream.next();
    value = Value::keyword(keyword);
    return true;
}

template <usize N> bool consumeOneOf(ValueStream& stream, const Keyword (&keywords)[N], Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Ident)
        return false;
    Keyword found = lookupKeyword(token.value);
    for (Keyword keyword : keywords) {
        if (keyword == found) {
            stream.next();
            value = Value::keyword(found);
            return true;
        }
    }
    return false;
}

bool consumeNonNegativeLength(ValueStream& stream, Value& value, bool quirk = false)
{
    LengthOptions options;
    options.range = NumberRange::NonNegative;
    options.allowQuirkUnitless = quirk;
    return consumeLength(stream, value, options);
}

bool consumeAnyLength(ValueStream& stream, Value& value, bool quirk = false)
{
    LengthOptions options;
    options.allowQuirkUnitless = quirk;
    return consumeLength(stream, value, options);
}

bool consumeNumberOrPercentage(ValueStream& stream, Value& value, NumberRange range)
{
    if (consumeNumber(stream, value, range))
        return true;
    Value percentage;
    if (!consumePercentage(stream, percentage, range))
        return false;
    value = percentage;
    return true;
}

bool consumeDashedIdent(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Ident || !token.value.startsWith("--"))
        return false;
    stream.next();
    value = makeText(stream.arena(), ValueKind::CustomIdent, token.value);
    return true;
}

template <usize N> bool consumeCustomIdentExcluding(ValueStream& stream, Value& value, const Keyword (&excluded)[N])
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Ident)
        return false;
    Keyword keyword = lookupKeyword(token.value);
    for (Keyword item : excluded) {
        if (item == keyword)
            return false;
    }
    return consumeCustomIdent(stream, value);
}

bool consumeDisplay(ValueStream& stream, Value& value)
{
    Keyword words[3];
    u32 count = 0;
    u32 start = stream.mark();
    while (count < 3) {
        const Token& token = stream.peek();
        if (token.type != TokenType::Ident)
            break;
        Keyword keyword = lookupKeyword(token.value);
        if (keyword == Keyword::Invalid)
            break;
        words[count++] = keyword;
        stream.next();
    }
    if (count == 0)
        return false;
    if (count == 1) {
        switch (words[0]) {
        case Keyword::None:
        case Keyword::Contents:
        case Keyword::Block:
        case Keyword::Inline:
        case Keyword::FlowRoot:
        case Keyword::InlineBlock:
        case Keyword::ListItem:
        case Keyword::Flex:
        case Keyword::InlineFlex:
        case Keyword::Grid:
        case Keyword::InlineGrid:
        case Keyword::Table:
        case Keyword::InlineTable:
        case Keyword::TableRowGroup:
        case Keyword::TableHeaderGroup:
        case Keyword::TableFooterGroup:
        case Keyword::TableRow:
        case Keyword::TableCell:
        case Keyword::TableColumnGroup:
        case Keyword::TableColumn:
        case Keyword::TableCaption:
        case Keyword::Ruby:
        case Keyword::RubyText:
        case Keyword::Math:
        case Keyword::WebkitBox:
        case Keyword::WebkitInlineBox:
            value = Value::keyword(words[0]);
            return true;
        case Keyword::Flow:
            value = Value::keyword(Keyword::Block);
            return true;
        default:
            stream.reset(start);
            return false;
        }
    }
    Keyword outer = Keyword::Invalid;
    Keyword inner = Keyword::Invalid;
    bool listItem = false;
    for (u32 index = 0; index < count; ++index) {
        Keyword word = words[index];
        if (word == Keyword::Block || word == Keyword::Inline) {
            if (outer != Keyword::Invalid)
                return rewind(stream, start);
            outer = word;
        } else if (word == Keyword::Flow || word == Keyword::FlowRoot || word == Keyword::Table || word == Keyword::Flex || word == Keyword::Grid || word == Keyword::Ruby || word == Keyword::Math) {
            if (inner != Keyword::Invalid)
                return rewind(stream, start);
            inner = word;
        } else if (word == Keyword::ListItem) {
            if (listItem)
                return rewind(stream, start);
            listItem = true;
        } else {
            stream.reset(start);
            return false;
        }
    }
    if (outer == Keyword::Invalid)
        outer = inner == Keyword::Ruby || inner == Keyword::Math ? Keyword::Inline : Keyword::Block;
    if (inner == Keyword::Invalid)
        inner = Keyword::Flow;
    if (listItem) {
        if (inner != Keyword::Flow && inner != Keyword::FlowRoot) {
            stream.reset(start);
            return false;
        }
        value = Value::keyword(outer == Keyword::Inline ? Keyword::InlineListItem : Keyword::ListItem);
        if (inner == Keyword::FlowRoot)
            value = makePair(stream.arena(), Value::keyword(outer == Keyword::Inline ? Keyword::InlineListItem : Keyword::ListItem), Value::keyword(Keyword::FlowRoot));
        return true;
    }
    bool block = outer == Keyword::Block;
    switch (inner) {
    case Keyword::Flow:
        value = Value::keyword(block ? Keyword::Block : Keyword::Inline);
        return true;
    case Keyword::FlowRoot:
        value = Value::keyword(block ? Keyword::FlowRoot : Keyword::InlineBlock);
        return true;
    case Keyword::Table:
        value = Value::keyword(block ? Keyword::Table : Keyword::InlineTable);
        return true;
    case Keyword::Flex:
        value = Value::keyword(block ? Keyword::Flex : Keyword::InlineFlex);
        return true;
    case Keyword::Grid:
        value = Value::keyword(block ? Keyword::Grid : Keyword::InlineGrid);
        return true;
    case Keyword::Ruby:
        value = block ? makePair(stream.arena(), Value::keyword(Keyword::Block), Value::keyword(Keyword::Ruby)) : Value::keyword(Keyword::Ruby);
        return true;
    case Keyword::Math:
        value = block ? makePair(stream.arena(), Value::keyword(Keyword::Block), Value::keyword(Keyword::Math)) : Value::keyword(Keyword::Math);
        return true;
    default:
        stream.reset(start);
        return false;
    }
}

bool consumeAnchorFunction(ValueStream& stream, bool size, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Function || !(size ? token.isFunction("anchor-size") : token.isFunction("anchor")))
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    ValueBuilder<3> arguments;
    Value name;
    if (consumeDashedIdent(inner, name))
        arguments.add(name);
    else
        arguments.add(Value());
    Value side;
    bool hasSide = false;
    if (size) {
        hasSide = consumeOneOf(inner, { Keyword::Width, Keyword::Height, Keyword::Block, Keyword::Inline, Keyword::SelfBlock, Keyword::SelfInline, Keyword::BlockSize, Keyword::InlineSize, Keyword::SelfBlockSize, Keyword::SelfInlineSize }, side);
    } else {
        hasSide = consumeOneOf(inner, { Keyword::Inside, Keyword::Outside, Keyword::Top, Keyword::Left, Keyword::Right, Keyword::Bottom, Keyword::Start, Keyword::End, Keyword::SelfStart, Keyword::SelfEnd, Keyword::Center }, side);
        if (!hasSide && consumePercentage(inner, side))
            hasSide = true;
        if (!hasSide) {
            stream.reset(saved);
            return false;
        }
    }
    if (!hasSide && arguments[0].isEmpty() && !inner.atEnd() && !inner.peekComma()) {
        stream.reset(saved);
        return false;
    }
    arguments.add(hasSide ? side : Value());
    if (inner.consumeComma()) {
        Value fallback;
        if (!consumeLengthPercentage(inner, fallback) && !consumeAnchorFunction(inner, size, fallback)) {
            stream.reset(saved);
            return false;
        }
        arguments.add(fallback);
    }
    if (!inner.atEnd()) {
        stream.reset(saved);
        return false;
    }
    value = arguments.function(stream.arena(), size ? Keyword::AnchorSize : Keyword::Anchor);
    return true;
}

bool consumeInset(ValueStream& stream, Value& value, bool quirk)
{
    return consumeIdent(stream, Keyword::Auto, value) || consumeLengthPercentage(stream, value, NumberRange::Any, quirk) || consumeAnchorFunction(stream, false, value);
}

bool consumeMargin(ValueStream& stream, Value& value, bool quirk)
{
    return consumeIdent(stream, Keyword::Auto, value) || consumeLengthPercentage(stream, value, NumberRange::Any, quirk) || consumeAnchorFunction(stream, true, value);
}

bool consumeBorderImageSlice(ValueStream& stream, Value& value)
{
    ValueBuilder<5> parts;
    bool fill = false;
    if (peekIdent(stream, Keyword::Fill)) {
        stream.next();
        fill = true;
    }
    Value item;
    while (parts.count() < 4 && consumeNumberOrPercentage(stream, item, NumberRange::NonNegative))
        parts.add(item);
    if (parts.count() == 0)
        return false;
    if (!fill && peekIdent(stream, Keyword::Fill)) {
        stream.next();
        fill = true;
    }
    if (fill)
        parts.add(Value::keyword(Keyword::Fill));
    value = parts.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeBorderImageQuad(ValueStream& stream, bool allowAuto, bool allowPercent, Value& value)
{
    ValueBuilder<4> parts;
    while (parts.count() < 4) {
        Value item;
        if (consumeNumber(stream, item, NumberRange::NonNegative) || (allowAuto && consumeIdent(stream, Keyword::Auto, item)) || (allowPercent ? consumeLengthPercentage(stream, item, NumberRange::NonNegative) : consumeNonNegativeLength(stream, item)))
            parts.add(item);
        else
            break;
    }
    if (parts.count() == 0)
        return false;
    value = parts.count() == 1 ? parts[0] : parts.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeBorderImageRepeat(ValueStream& stream, Value& value)
{
    Value first;
    Value second;
    static constexpr Keyword allowed[] = { Keyword::Stretch, Keyword::Repeat, Keyword::Round, Keyword::Space };
    if (!consumeOneOf(stream, allowed, first))
        return false;
    if (consumeOneOf(stream, allowed, second))
        value = makePair(stream.arena(), first, second);
    else
        value = first;
    return true;
}

bool consumeVisualBox(ValueStream& stream, Value& value)
{
    return consumeOneOf(stream, { Keyword::ContentBox, Keyword::PaddingBox, Keyword::BorderBox }, value);
}

bool consumeOverflowClipMargin(ValueStream& stream, Value& value)
{
    Value box;
    Value length;
    bool hasBox = consumeVisualBox(stream, box);
    bool hasLength = consumeNonNegativeLength(stream, length);
    if (!hasBox && hasLength)
        hasBox = consumeVisualBox(stream, box);
    if (!hasBox && !hasLength)
        return false;
    value = makePair(stream.arena(), hasBox ? box : Value::keyword(Keyword::PaddingBox), hasLength ? length : Value::dimension(0, Unit::Px));
    return true;
}

bool consumeScrollbarGutter(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::Auto, value))
        return true;
    Value stable;
    Value both;
    bool hasBoth = consumeIdent(stream, Keyword::BothEdges, both);
    if (!consumeIdent(stream, Keyword::Stable, stable))
        return false;
    if (!hasBoth)
        hasBoth = consumeIdent(stream, Keyword::BothEdges, both);
    value = hasBoth ? makePair(stream.arena(), stable, both) : stable;
    return true;
}

bool consumeScrollbarColor(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::Auto, value))
        return true;
    Value thumb;
    Value track;
    if (!consumeColor(stream, thumb) || !consumeColor(stream, track))
        return false;
    value = makePair(stream.arena(), thumb, track);
    return true;
}

bool consumeAlpha(ValueStream& stream, Value& value)
{
    Value number;
    if (consumeNumber(stream, value))
        return true;
    if (!consumePercentage(stream, number))
        return false;
    if (number.kind == ValueKind::Dimension)
        value = Value::numberValue(number.number / 100);
    else
        value = number;
    return true;
}

bool consumeImageOrNone(ValueStream& stream, PropertyId, Value& value)
{
    return consumeIdent(stream, Keyword::None, value) || consumeImage(stream, value);
}

bool consumeAxisPositionItem(ValueStream& stream, PropertyId property, Value& value)
{
    bool horizontal = property == PropertyId::BackgroundPositionX || property == PropertyId::MaskPositionX;
    return consumeAxisPosition(stream, horizontal, value);
}

bool consumeBackgroundSizeListItem(ValueStream& stream, PropertyId, Value& value)
{
    return consumeBackgroundSizeItem(stream, value);
}

bool consumeRepeatListItem(ValueStream& stream, PropertyId, Value& value)
{
    return consumeRepeatStyle(stream, value);
}

bool consumeKeywordListItem(ValueStream& stream, PropertyId property, Value& value)
{
    return consumeKeywordFrom(stream, property, value);
}

bool consumeKeywordSet(ValueStream& stream, PropertyId property, Value& value)
{
    Keyword keywords[16];
    u32 count = 0;
    while (count < 16) {
        Value item;
        if (!consumeKeywordFrom(stream, property, item))
            break;
        keywords[count++] = item.keywordValue();
    }
    if (count == 0 || !keywordSetValid(property, keywords, count))
        return false;
    value = keywordSetValue(stream.arena(), keywords, count);
    return true;
}

bool consumeIntegerAuto(ValueStream& stream, Value& value, Keyword keyword, i32 minimum)
{
    return consumeIdent(stream, keyword, value) || consumeInteger(stream, value, minimum);
}

bool consumeVerticalAlign(ValueStream& stream, PropertyId property, Value& value, bool quirk)
{
    return consumeKeywordFrom(stream, property, value) || consumeLengthPercentage(stream, value, NumberRange::Any, quirk);
}

bool consumeSpacing(ValueStream& stream, Value& value, bool quirk)
{
    return consumeIdent(stream, Keyword::Normal, value) || consumeLengthPercentage(stream, value, NumberRange::Any, quirk);
}

bool consumeTextIndent(ValueStream& stream, Value& value, bool quirk)
{
    Value length;
    bool hasLength = false;
    bool hanging = false;
    bool eachLine = false;
    for (u32 round = 0; round < 3; ++round) {
        Value item;
        if (!hasLength && consumeLengthPercentage(stream, length, NumberRange::Any, quirk)) {
            hasLength = true;
            continue;
        }
        if (!hanging && consumeIdent(stream, Keyword::Hanging, item)) {
            hanging = true;
            continue;
        }
        if (!eachLine && consumeIdent(stream, Keyword::EachLine, item)) {
            eachLine = true;
            continue;
        }
        break;
    }
    if (!hasLength)
        return false;
    if (!hanging && !eachLine) {
        value = length;
        return true;
    }
    ValueBuilder<3> parts;
    parts.add(length);
    if (hanging)
        parts.add(Value::keyword(Keyword::Hanging));
    if (eachLine)
        parts.add(Value::keyword(Keyword::EachLine));
    value = parts.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeHyphenateLimitChars(ValueStream& stream, Value& value)
{
    ValueBuilder<3> parts;
    while (parts.count() < 3) {
        Value item;
        if (consumeIdent(stream, Keyword::Auto, item) || consumeInteger(stream, item, 1))
            parts.add(item);
        else
            break;
    }
    if (parts.count() == 0)
        return false;
    value = parts.count() == 1 ? parts[0] : parts.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeTabSize(ValueStream& stream, Value& value)
{
    return consumeNumber(stream, value, NumberRange::NonNegative) || consumeNonNegativeLength(stream, value);
}

bool consumeTextDecorationLine(ValueStream& stream, Value& value)
{
    if (consumeOneOf(stream, { Keyword::None, Keyword::SpellingError, Keyword::GrammarError }, value))
        return true;
    ValueBuilder<4> lines;
    while (true) {
        Value item;
        if (!consumeOneOf(stream, { Keyword::Underline, Keyword::Overline, Keyword::LineThrough, Keyword::Blink }, item))
            break;
        for (u32 index = 0; index < lines.count(); ++index) {
            if (lines[index].keywordValue() == item.keywordValue())
                return false;
        }
        lines.add(item);
    }
    if (lines.count() == 0)
        return false;
    value = lines.count() == 1 ? lines[0] : lines.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeTextEmphasisStyle(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value) || consumeString(stream, value))
        return true;
    Value fill;
    Value shape;
    bool hasFill = false;
    bool hasShape = false;
    for (u32 round = 0; round < 2; ++round) {
        if (!hasFill && consumeOneOf(stream, { Keyword::Filled, Keyword::Open }, fill)) {
            hasFill = true;
            continue;
        }
        if (!hasShape && consumeOneOf(stream, { Keyword::Dot, Keyword::Circle, Keyword::DoubleCircle, Keyword::Triangle, Keyword::Sesame }, shape)) {
            hasShape = true;
            continue;
        }
        break;
    }
    if (!hasFill && !hasShape)
        return false;
    value = makePair(stream.arena(), hasFill ? fill : Value::keyword(Keyword::Filled), hasShape ? shape : Value());
    return true;
}

bool consumeTextBoxEdge(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::Auto, value))
        return true;
    Value over;
    if (!consumeOneOf(stream, { Keyword::Text, Keyword::Cap, Keyword::Ex, Keyword::Ideographic, Keyword::IdeographicInk }, over))
        return false;
    Value under;
    if (consumeOneOf(stream, { Keyword::Text, Keyword::Alphabetic, Keyword::Ideographic, Keyword::IdeographicInk }, under))
        value = makePair(stream.arena(), over, under);
    else
        value = over;
    return true;
}

bool consumeSymbols(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (!token.isFunction("symbols"))
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    ValueBuilder<64> parts;
    Value type;
    if (consumeOneOf(inner, { Keyword::Cyclic, Keyword::Numeric, Keyword::Alphabetic, Keyword::Symbolic, Keyword::Fixed }, type))
        parts.add(type);
    else
        parts.add(Value::keyword(Keyword::Symbolic));
    while (true) {
        Value symbol;
        if (consumeString(inner, symbol)) {
            if (!parts.add(symbol)) {
                stream.reset(saved);
                return false;
            }
            continue;
        }
        break;
    }
    if (parts.count() < 2 || !inner.atEnd()) {
        stream.reset(saved);
        return false;
    }
    Keyword kind = parts[0].keywordValue();
    if ((kind == Keyword::Alphabetic || kind == Keyword::Numeric) && parts.count() < 3) {
        stream.reset(saved);
        return false;
    }
    value = parts.function(stream.arena(), Keyword::Symbols);
    return true;
}

bool consumeListStyleType(ValueStream& stream, PropertyId property, Value& value)
{
    if (consumeKeywordFrom(stream, property, value) || consumeString(stream, value) || consumeSymbols(stream, value))
        return true;
    return consumeCustomIdentExcluding(stream, value, { Keyword::None });
}

bool consumeQuotes(ValueStream& stream, Value& value)
{
    if (consumeOneOf(stream, { Keyword::Auto, Keyword::None }, value))
        return true;
    ValueBuilder<64> strings;
    Value item;
    while (consumeString(stream, item)) {
        if (!strings.add(item))
            return false;
    }
    if (strings.count() == 0 || strings.count() % 2)
        return false;
    value = strings.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeCounterStyleName(ValueStream& stream, Value& value)
{
    return consumeCustomIdentExcluding(stream, value, { Keyword::None }) || consumeSymbols(stream, value);
}

bool consumeCounterFunction(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    bool plural = token.isFunction("counters");
    if (!plural && !token.isFunction("counter"))
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    ValueBuilder<3> arguments;
    Value name;
    if (!consumeCustomIdentExcluding(inner, name, { Keyword::None })) {
        stream.reset(saved);
        return false;
    }
    arguments.add(name);
    if (plural) {
        Value separator;
        if (!inner.consumeComma() || !consumeString(inner, separator)) {
            stream.reset(saved);
            return false;
        }
        arguments.add(separator);
    }
    if (inner.consumeComma()) {
        Value style;
        if (!consumeCounterStyleName(inner, style)) {
            stream.reset(saved);
            return false;
        }
        arguments.add(style);
    }
    if (!inner.atEnd()) {
        stream.reset(saved);
        return false;
    }
    value = arguments.function(stream.arena(), plural ? Keyword::Counters : Keyword::Counter);
    return true;
}

bool consumeAttrFunction(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (!token.isFunction("attr"))
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    const Token& name = inner.next();
    if (name.type != TokenType::Ident) {
        stream.reset(saved);
        return false;
    }
    ValueBuilder<3> arguments;
    arguments.add(makeText(stream.arena(), ValueKind::CustomIdent, name.value));
    const Token& type = inner.peek();
    if (type.type == TokenType::Ident || type.type == TokenType::Function) {
        inner.next();
        arguments.add(makeText(stream.arena(), ValueKind::CustomIdent, type.value));
    }
    if (inner.consumeComma()) {
        TokenRange fallback = inner.remaining();
        arguments.add(makeText(stream.arena(), ValueKind::Unparsed, stream.text(fallback.begin, fallback.end)));
        while (!inner.atEnd())
            inner.next();
    }
    if (!inner.atEnd()) {
        stream.reset(saved);
        return false;
    }
    value = arguments.function(stream.arena(), Keyword::Attr);
    return true;
}

bool consumeContentItem(ValueStream& stream, Value& value)
{
    return consumeString(stream, value) || consumeImage(stream, value) || consumeCounterFunction(stream, value) || consumeAttrFunction(stream, value) || consumeOneOf(stream, { Keyword::OpenQuote, Keyword::CloseQuote, Keyword::NoOpenQuote, Keyword::NoCloseQuote }, value);
}

bool consumeContent(ValueStream& stream, Value& value)
{
    if (consumeOneOf(stream, { Keyword::Normal, Keyword::None }, value))
        return true;
    ValueBuilder<64> items;
    Value item;
    while (consumeContentItem(stream, item)) {
        if (!items.add(item))
            return false;
    }
    if (items.count() == 0)
        return false;
    Value list = items.list(stream.arena(), ListSeparator::Space);
    if (!stream.consumeDelim('/')) {
        value = list;
        return true;
    }
    ValueBuilder<16> alternative;
    while (consumeString(stream, item) || consumeCounterFunction(stream, item) || consumeAttrFunction(stream, item)) {
        if (!alternative.add(item))
            return false;
    }
    if (alternative.count() == 0)
        return false;
    Value pair[2] = { list, alternative.list(stream.arena(), ListSeparator::Space) };
    value = makeList(stream.arena(), pair, 2, ListSeparator::Slash);
    return true;
}

bool consumeCounterList(ValueStream& stream, PropertyId property, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    ValueBuilder<64> items;
    i32 defaultValue = property == PropertyId::CounterIncrement ? 1 : 0;
    while (true) {
        Value name;
        const Token& token = stream.peek();
        if (property == PropertyId::CounterReset && token.isFunction("reversed")) {
            u32 saved = stream.mark();
            stream.next();
            ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
            Value inside;
            if (!consumeCustomIdentExcluding(inner, inside, { Keyword::None }) || !inner.atEnd()) {
                stream.reset(saved);
                return false;
            }
            name = makeFunction(stream.arena(), Keyword::Reversed, &inside, 1);
        } else if (!consumeCustomIdentExcluding(stream, name, { Keyword::None })) {
            break;
        }
        Value amount;
        if (!consumeInteger(stream, amount))
            amount = name.kind == ValueKind::Function ? Value() : Value::integerValue(defaultValue);
        if (!items.add(makePair(stream.arena(), name, amount)))
            return false;
    }
    if (items.count() == 0)
        return false;
    value = items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeCursor(ValueStream& stream, PropertyId property, Value& value)
{
    ValueBuilder<16> items;
    while (true) {
        Value image;
        u32 saved = stream.mark();
        if (!consumeImage(stream, image) || image.kind == ValueKind::Gradient)
            break;
        Value x;
        Value y;
        ValueBuilder<3> entry;
        entry.add(image);
        if (consumeNumber(stream, x)) {
            if (!consumeNumber(stream, y)) {
                stream.reset(saved);
                return false;
            }
            entry.add(x);
            entry.add(y);
        }
        if (!stream.consumeComma() || !items.add(entry.list(stream.arena(), ListSeparator::Space)))
            return false;
    }
    Value keyword;
    if (!consumeKeywordFrom(stream, property, keyword))
        return false;
    if (items.count() == 0) {
        value = keyword;
        return true;
    }
    items.add(keyword);
    value = items.list(stream.arena(), ListSeparator::Comma);
    return true;
}

bool consumeColorScheme(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::Normal, value))
        return true;
    ValueBuilder<16> items;
    bool only = false;
    while (true) {
        const Token& token = stream.peek();
        if (token.type != TokenType::Ident)
            break;
        Keyword keyword = lookupKeyword(token.value);
        if (keyword == Keyword::Only) {
            if (only)
                return false;
            only = true;
            stream.next();
            if (items.count())
                break;
            continue;
        }
        if (keyword == Keyword::Normal || keyword == Keyword::Initial || keyword == Keyword::Inherit || keyword == Keyword::Unset || keyword == Keyword::Revert || keyword == Keyword::RevertLayer || keyword == Keyword::Default)
            return false;
        Value item;
        if (keyword == Keyword::Light || keyword == Keyword::Dark)
            item = Value::keyword(keyword);
        else
            item = makeText(stream.arena(), ValueKind::CustomIdent, token.value);
        stream.next();
        if (!items.add(item))
            return false;
    }
    if (items.count() == 0)
        return false;
    if (only)
        items.add(Value::keyword(Keyword::Only));
    value = items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeTextSizeAdjust(ValueStream& stream, Value& value)
{
    return consumeOneOf(stream, { Keyword::Auto, Keyword::None }, value) || consumePercentage(stream, value, NumberRange::NonNegative);
}

bool consumeZoom(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::Normal, value)) {
        value = Value::numberValue(1);
        return true;
    }
    if (consumeIdent(stream, Keyword::Reset, value))
        return true;
    Value number;
    if (consumeNumber(stream, number, NumberRange::NonNegative)) {
        value = number.kind == ValueKind::Number && number.number == 0 ? Value::numberValue(1) : number;
        return true;
    }
    if (!consumePercentage(stream, number, NumberRange::NonNegative))
        return false;
    if (number.kind == ValueKind::Dimension)
        value = Value::numberValue(number.number == 0 ? 1 : number.number / 100);
    else
        value = number;
    return true;
}

bool consumeBorderSpacing(ValueStream& stream, Value& value, bool quirk)
{
    Value horizontal;
    if (!consumeNonNegativeLength(stream, horizontal, quirk))
        return false;
    Value vertical;
    value = consumeNonNegativeLength(stream, vertical, quirk) ? makePair(stream.arena(), horizontal, vertical) : horizontal;
    return true;
}

bool consumeFlexBasis(ValueStream& stream, Value& value)
{
    if (stream.peek().isFunction("anchor-size"))
        return false;
    return consumeIdent(stream, Keyword::Content, value) || consumeSize(stream, value, true, false);
}

bool consumeGap(ValueStream& stream, Value& value)
{
    return consumeIdent(stream, Keyword::Normal, value) || consumeLengthPercentage(stream, value, NumberRange::NonNegative);
}

bool consumeGridAutoFlow(ValueStream& stream, Value& value)
{
    Value direction;
    Value dense;
    bool hasDirection = false;
    bool hasDense = false;
    for (u32 round = 0; round < 2; ++round) {
        if (!hasDirection && consumeOneOf(stream, { Keyword::Row, Keyword::Column }, direction)) {
            hasDirection = true;
            continue;
        }
        if (!hasDense && consumeIdent(stream, Keyword::Dense, dense)) {
            hasDense = true;
            continue;
        }
        break;
    }
    if (!hasDirection && !hasDense)
        return false;
    if (!hasDense) {
        value = direction;
        return true;
    }
    value = makePair(stream.arena(), hasDirection ? direction : Value::keyword(Keyword::Row), dense);
    return true;
}

bool consumePage(ValueStream& stream, Value& value)
{
    return consumeIdent(stream, Keyword::Auto, value) || consumeCustomIdent(stream, value);
}

bool consumeAspectRatio(ValueStream& stream, Value& value)
{
    Value automatic;
    bool hasAuto = consumeIdent(stream, Keyword::Auto, automatic);
    Value width;
    bool hasRatio = false;
    Value ratio;
    if (consumeNumber(stream, width, NumberRange::NonNegative)) {
        Value height = Value::numberValue(1);
        if (stream.consumeDelim('/') && !consumeNumber(stream, height, NumberRange::NonNegative))
            return false;
        Value pair[2] = { width, height };
        ratio = makeList(stream.arena(), pair, 2, ListSeparator::Slash);
        hasRatio = true;
    }
    if (!hasAuto && hasRatio)
        hasAuto = consumeIdent(stream, Keyword::Auto, automatic);
    if (!hasAuto && !hasRatio)
        return false;
    if (!hasRatio)
        value = automatic;
    else if (!hasAuto)
        value = ratio;
    else
        value = makePair(stream.arena(), automatic, ratio);
    return true;
}

bool consumeClip(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::Auto, value))
        return true;
    const Token& token = stream.peek();
    if (!token.isFunction("rect"))
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    ValueBuilder<4> sides;
    bool commas = false;
    for (u32 index = 0; index < 4; ++index) {
        if (index == 1)
            commas = inner.consumeComma();
        else if (index > 1 && commas && !inner.consumeComma())
            return rewind(stream, saved);
        Value side;
        if (!consumeIdent(inner, Keyword::Auto, side) && !consumeAnyLength(inner, side))
            return rewind(stream, saved);
        sides.add(side);
    }
    if (!inner.atEnd())
        return rewind(stream, saved);
    value = sides.function(stream.arena(), Keyword::Rect);
    return true;
}

bool consumeContain(ValueStream& stream, Value& value)
{
    if (consumeOneOf(stream, { Keyword::None, Keyword::Strict, Keyword::Content }, value))
        return true;
    ValueBuilder<4> items;
    bool size = false;
    bool layout = false;
    bool style = false;
    bool paint = false;
    while (true) {
        Value item;
        if (!size && consumeOneOf(stream, { Keyword::Size, Keyword::InlineSize }, item))
            size = true;
        else if (!layout && consumeIdent(stream, Keyword::Layout, item))
            layout = true;
        else if (!style && consumeIdent(stream, Keyword::Style, item))
            style = true;
        else if (!paint && consumeIdent(stream, Keyword::Paint, item))
            paint = true;
        else
            break;
        items.add(item);
    }
    if (items.count() == 0)
        return false;
    value = items.count() == 1 ? items[0] : items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeContainIntrinsicSize(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value) || consumeNonNegativeLength(stream, value))
        return true;
    Value automatic;
    if (!consumeIdent(stream, Keyword::Auto, automatic))
        return false;
    Value fallback;
    if (!consumeIdent(stream, Keyword::None, fallback) && !consumeNonNegativeLength(stream, fallback))
        return false;
    value = makePair(stream.arena(), automatic, fallback);
    return true;
}

bool consumeIdentSequence(ValueStream& stream, Value& value, Keyword noneKeyword)
{
    if (consumeIdent(stream, noneKeyword, value))
        return true;
    ValueBuilder<16> items;
    Value item;
    while (consumeCustomIdentExcluding(stream, item, { Keyword::None, Keyword::And, Keyword::Or, Keyword::Not })) {
        if (!items.add(item))
            return false;
    }
    if (items.count() == 0)
        return false;
    value = items.count() == 1 ? items[0] : items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeWillChange(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::Auto, value))
        return true;
    ValueBuilder<32> items;
    do {
        const Token& token = stream.peek();
        if (token.type != TokenType::Ident)
            return false;
        Keyword keyword = lookupKeyword(token.value);
        if (keyword == Keyword::Auto || keyword == Keyword::None || keyword == Keyword::All || keyword == Keyword::Initial || keyword == Keyword::Inherit || keyword == Keyword::Unset || keyword == Keyword::Default || token.value.equalsIgnoringAsciiCase("will-change"))
            return false;
        Value item;
        if (keyword == Keyword::ScrollPosition || keyword == Keyword::Contents) {
            item = Value::keyword(keyword);
            stream.next();
        } else {
            PropertyId target = lookupProperty(token.value);
            if (target != PropertyId::Invalid) {
                item = Value::integerValue(static_cast<i32>(target));
                stream.next();
            } else if (!consumeCustomIdent(stream, item)) {
                return false;
            }
        }
        if (!items.add(item))
            return false;
    } while (stream.consumeComma());
    value = items.list(stream.arena(), ListSeparator::Comma);
    return true;
}

bool consumeScrollSnapType(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    Value axis;
    if (!consumeOneOf(stream, { Keyword::X, Keyword::Y, Keyword::Block, Keyword::Inline, Keyword::Both }, axis))
        return false;
    Value strictness;
    if (consumeOneOf(stream, { Keyword::Mandatory, Keyword::Proximity }, strictness))
        value = makePair(stream.arena(), axis, strictness);
    else
        value = axis;
    return true;
}

bool consumeScrollSnapAlign(ValueStream& stream, Value& value)
{
    static constexpr Keyword allowed[] = { Keyword::None, Keyword::Start, Keyword::End, Keyword::Center };
    Value first;
    if (!consumeOneOf(stream, allowed, first))
        return false;
    Value second;
    value = consumeOneOf(stream, allowed, second) ? makePair(stream.arena(), first, second) : first;
    return true;
}

bool consumeTouchAction(ValueStream& stream, Value& value)
{
    if (consumeOneOf(stream, { Keyword::Auto, Keyword::None, Keyword::Manipulation }, value))
        return true;
    ValueBuilder<3> items;
    bool horizontal = false;
    bool vertical = false;
    bool pinch = false;
    while (true) {
        Value item;
        if (!horizontal && consumeOneOf(stream, { Keyword::PanX, Keyword::PanLeft, Keyword::PanRight }, item))
            horizontal = true;
        else if (!vertical && consumeOneOf(stream, { Keyword::PanY, Keyword::PanUp, Keyword::PanDown }, item))
            vertical = true;
        else if (!pinch && consumeIdent(stream, Keyword::PinchZoom, item))
            pinch = true;
        else
            break;
        items.add(item);
    }
    if (items.count() == 0)
        return false;
    value = items.count() == 1 ? items[0] : items.list(stream.arena(), ListSeparator::Space);
    return true;
}

template <usize N> bool consumeDashedList(ValueStream& stream, Value& value, const Keyword (&single)[N])
{
    if (consumeOneOf(stream, single, value))
        return true;
    ValueBuilder<32> items;
    do {
        Value item;
        if (!consumeDashedIdent(stream, item) || !items.add(item))
            return false;
    } while (stream.consumeComma());
    value = items.list(stream.arena(), ListSeparator::Comma);
    return true;
}

bool consumeTimelineNameItem(ValueStream& stream, PropertyId, Value& value)
{
    return consumeIdent(stream, Keyword::None, value) || consumeDashedIdent(stream, value);
}

bool consumePositionArea(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    ValueBuilder<2> parts;
    while (parts.count() < 2) {
        const Token& token = stream.peek();
        if (token.type != TokenType::Ident)
            break;
        StringView name = token.value;
        static constexpr StringView kAreas[] = {
            "left", "center", "right", "span-left", "span-right", "x-start", "x-end", "span-x-start", "span-x-end", "x-self-start", "x-self-end", "span-x-self-start", "span-x-self-end", "span-all",
            "top", "bottom", "span-top", "span-bottom", "y-start", "y-end", "span-y-start", "span-y-end", "y-self-start", "y-self-end", "span-y-self-start", "span-y-self-end",
            "block-start", "block-end", "span-block-start", "span-block-end", "inline-start", "inline-end", "span-inline-start", "span-inline-end",
            "self-block-start", "self-block-end", "span-self-block-start", "span-self-block-end", "self-inline-start", "self-inline-end", "span-self-inline-start", "span-self-inline-end",
            "start", "end", "span-start", "span-end", "self-start", "self-end", "span-self-start", "span-self-end",
        };
        bool known = false;
        for (StringView area : kAreas) {
            if (name.equalsIgnoringAsciiCase(area)) {
                known = true;
                break;
            }
        }
        if (!known)
            break;
        stream.next();
        parts.add(makeText(stream.arena(), ValueKind::CustomIdent, name));
    }
    if (parts.count() == 0)
        return false;
    value = parts.count() == 1 ? parts[0] : parts.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumePositionTryFallbacks(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    ValueBuilder<32> items;
    do {
        ValueBuilder<7> entry;
        Value name;
        bool hasName = consumeDashedIdent(stream, name);
        if (hasName)
            entry.add(name);
        Value tactic;
        while (entry.count() < 6 && consumeOneOf(stream, { Keyword::FlipBlock, Keyword::FlipInline, Keyword::FlipStart, Keyword::FlipX, Keyword::FlipY }, tactic)) {
            for (u32 index = 0; index < entry.count(); ++index) {
                if (entry[index].isKeyword(tactic.keywordValue()))
                    return false;
            }
            entry.add(tactic);
        }
        if (!hasName && consumeDashedIdent(stream, name))
            entry.add(name);
        if (entry.count() == 0) {
            Value area;
            if (!consumePositionArea(stream, area) || area.isKeyword(Keyword::None))
                return false;
            entry.add(makeFunction(stream.arena(), Keyword::PositionArea, &area, 1));
        }
        if (!items.add(entry.count() == 1 ? entry[0] : entry.list(stream.arena(), ListSeparator::Space)))
            return false;
    } while (stream.consumeComma());
    value = items.list(stream.arena(), ListSeparator::Comma);
    return true;
}

bool consumeMathDepth(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::AutoAdd, value) || consumeInteger(stream, value))
        return true;
    const Token& token = stream.peek();
    if (!token.isFunction("add"))
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    Value amount;
    if (!consumeInteger(inner, amount) || !inner.atEnd())
        return rewind(stream, saved);
    value = makeFunction(stream.arena(), Keyword::Add, &amount, 1);
    return true;
}

bool consumeInitialLetter(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::Normal, value))
        return true;
    Value size;
    if (!consumeNumber(stream, size, NumberRange::Positive))
        return false;
    Value sink;
    if (consumeInteger(stream, sink, 1) || consumeOneOf(stream, { Keyword::Drop, Keyword::Raise }, sink))
        value = makePair(stream.arena(), size, sink);
    else
        value = size;
    return true;
}

bool consumePaint(ValueStream& stream, PropertyId property, Value& value)
{
    if (consumeOneOf(stream, { Keyword::None, Keyword::ContextFill, Keyword::ContextStroke }, value) || consumeColor(stream, value))
        return true;
    Value url;
    if (!consumeUrl(stream, url))
        return false;
    Value fallback;
    if (consumeIdent(stream, Keyword::None, fallback) || consumeColor(stream, fallback))
        value = makePair(stream.arena(), url, fallback);
    else
        value = url;
    return true;
}

bool consumeSvgLength(ValueStream& stream, Value& value, NumberRange range)
{
    if (consumeLengthPercentage(stream, value, range))
        return true;
    Value number;
    if (!consumeNumber(stream, number, range))
        return false;
    value = number.kind == ValueKind::Number ? Value::dimension(number.number, Unit::Px) : number;
    return true;
}

bool consumeStrokeDasharray(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    ValueBuilder<128> items;
    while (true) {
        Value item;
        if (!consumeSvgLength(stream, item, NumberRange::NonNegative))
            break;
        if (!items.add(item))
            return false;
        stream.consumeComma();
    }
    if (items.count() == 0)
        return false;
    value = items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeMarker(ValueStream& stream, Value& value)
{
    return consumeIdent(stream, Keyword::None, value) || consumeUrl(stream, value);
}

bool consumePaintOrder(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::Normal, value))
        return true;
    ValueBuilder<3> items;
    Value item;
    while (consumeOneOf(stream, { Keyword::Fill, Keyword::Stroke, Keyword::Markers }, item)) {
        for (u32 index = 0; index < items.count(); ++index) {
            if (items[index].keywordValue() == item.keywordValue())
                return false;
        }
        items.add(item);
    }
    if (items.count() == 0)
        return false;
    value = items.count() == 1 ? items[0] : items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumePathFunction(ValueStream& stream, Value& value, bool allowRule)
{
    const Token& token = stream.peek();
    if (!token.isFunction("path"))
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    Value rule;
    bool hasRule = allowRule && consumeOneOf(inner, { Keyword::Nonzero, Keyword::Evenodd }, rule);
    if (hasRule && !inner.consumeComma())
        return rewind(stream, saved);
    const Token& data = inner.peek();
    if (data.type != TokenType::String || !validatePathData(data.value))
        return rewind(stream, saved);
    Value text;
    consumeString(inner, text);
    if (!inner.atEnd())
        return rewind(stream, saved);
    Value arguments[2] = { hasRule ? rule : Value::keyword(Keyword::Nonzero), text };
    value = makeFunction(stream.arena(), Keyword::Path, arguments, 2);
    return true;
}

bool consumeTextOverflow(ValueStream& stream, Value& value)
{
    return consumeOneOf(stream, { Keyword::Clip, Keyword::Ellipsis }, value) || consumeString(stream, value);
}

bool consumeFeatureSettings(ValueStream& stream, bool variation, Value& value)
{
    if (consumeIdent(stream, Keyword::Normal, value))
        return true;
    ValueBuilder<64> items;
    do {
        const Token& tag = stream.peek();
        if (tag.type != TokenType::String || tag.value.length() != 4)
            return false;
        for (char c : tag.value) {
            if (c < 0x20 || c > 0x7e)
                return false;
        }
        stream.next();
        Value name = makeText(stream.arena(), ValueKind::String, tag.value);
        Value amount;
        if (variation) {
            if (!consumeNumber(stream, amount))
                return false;
        } else if (!consumeInteger(stream, amount, 0)) {
            Value keyword;
            if (consumeIdent(stream, Keyword::On, keyword))
                amount = Value::integerValue(1);
            else if (consumeIdent(stream, Keyword::Off, keyword))
                amount = Value::integerValue(0);
            else
                amount = Value::integerValue(1);
        }
        if (!items.add(makePair(stream.arena(), name, amount)))
            return false;
    } while (stream.consumeComma());
    value = items.list(stream.arena(), ListSeparator::Comma);
    return true;
}

bool consumeFontVariantAlternates(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::Normal, value))
        return true;
    ValueBuilder<8> items;
    u32 seen = 0;
    while (true) {
        const Token& token = stream.peek();
        if (token.isIdent("historical-forms")) {
            if (seen & 1)
                return false;
            seen |= 1;
            stream.next();
            items.add(Value::keyword(Keyword::HistoricalForms));
            continue;
        }
        if (token.type != TokenType::Function)
            break;
        struct Entry {
            StringView name;
            Keyword keyword;
            bool list;
        };
        static constexpr Entry kFunctions[] = {
            { "stylistic", Keyword::Stylistic, false },
            { "styleset", Keyword::Styleset, true },
            { "character-variant", Keyword::CharacterVariant, true },
            { "swash", Keyword::Swash, false },
            { "ornaments", Keyword::Ornaments, false },
            { "annotation", Keyword::Annotation, false },
        };
        u32 index = 0;
        while (index < 6 && !token.value.equalsIgnoringAsciiCase(kFunctions[index].name))
            ++index;
        if (index == 6 || (seen & (2u << index)))
            return false;
        seen |= 2u << index;
        stream.next();
        ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
        ValueBuilder<16> arguments;
        do {
            Value name;
            if (!consumeCustomIdent(inner, name) || !arguments.add(name))
                return false;
        } while (kFunctions[index].list && inner.consumeComma());
        if (!inner.atEnd())
            return false;
        items.add(arguments.function(stream.arena(), kFunctions[index].keyword));
    }
    if (items.count() == 0)
        return false;
    value = items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeFontSizeAdjust(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    Value metric;
    bool hasMetric = consumeOneOf(stream, { Keyword::ExHeight, Keyword::CapHeight, Keyword::ChWidth, Keyword::IcWidth, Keyword::IcHeight }, metric);
    Value amount;
    if (!consumeIdent(stream, Keyword::FromFont, amount) && !consumeNumber(stream, amount, NumberRange::NonNegative))
        return false;
    value = hasMetric ? makePair(stream.arena(), metric, amount) : amount;
    return true;
}

bool consumeLanguageTag(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::String || token.value.isEmpty() || token.value.length() > 4)
        return false;
    for (char c : token.value) {
        if (c < 0x20 || c > 0x7e)
            return false;
    }
    return consumeString(stream, value);
}

bool consumeFontPalette(ValueStream& stream, Value& value)
{
    return consumeOneOf(stream, { Keyword::Normal, Keyword::Light, Keyword::Dark }, value) || consumeDashedIdent(stream, value);
}

bool consumeTimeListItem(ValueStream& stream, PropertyId property, Value& value)
{
    bool nonNegative = property == PropertyId::TransitionDuration || property == PropertyId::AnimationDuration;
    if (property == PropertyId::AnimationDuration && consumeIdent(stream, Keyword::Auto, value))
        return true;
    return consumeTimeValue(stream, value, nonNegative);
}

bool consumeEasingItem(ValueStream& stream, PropertyId, Value& value)
{
    return consumeEasing(stream, value);
}

bool consumeIterationItem(ValueStream& stream, PropertyId, Value& value)
{
    return consumeIdent(stream, Keyword::Infinite, value) || consumeNumber(stream, value, NumberRange::NonNegative);
}

bool consumeAnimationNameItem(ValueStream& stream, PropertyId, Value& value)
{
    if (stream.peek().type == TokenType::String && stream.peek().value.isEmpty())
        return false;
    return consumeIdent(stream, Keyword::None, value) || consumeString(stream, value) || consumeCustomIdent(stream, value);
}

bool consumeTransitionPropertyItem(ValueStream& stream, PropertyId, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Ident)
        return false;
    Keyword keyword = lookupKeyword(token.value);
    if (keyword == Keyword::All || keyword == Keyword::None) {
        stream.next();
        value = Value::keyword(keyword);
        return true;
    }
    PropertyId target = lookupProperty(token.value);
    if (target != PropertyId::Invalid) {
        stream.next();
        value = Value::integerValue(static_cast<i32>(target));
        return true;
    }
    return consumeCustomIdent(stream, value);
}

bool consumeTimelineFunction(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    bool scroll = token.isFunction("scroll");
    if (!scroll && !token.isFunction("view"))
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    ValueBuilder<4> arguments;
    for (u32 round = 0; round < 3; ++round) {
        Value item;
        if (consumeOneOf(inner, { Keyword::Block, Keyword::Inline, Keyword::X, Keyword::Y }, item)) {
            arguments.add(item);
            continue;
        }
        if (scroll && consumeOneOf(inner, { Keyword::Nearest, Keyword::Root, Keyword::Self }, item)) {
            arguments.add(item);
            continue;
        }
        if (!scroll && (consumeIdent(inner, Keyword::Auto, item) || consumeLengthPercentage(inner, item))) {
            Value second;
            if (consumeIdent(inner, Keyword::Auto, second) || consumeLengthPercentage(inner, second))
                item = makePair(stream.arena(), item, second);
            arguments.add(item);
            continue;
        }
        break;
    }
    if (!inner.atEnd())
        return rewind(stream, saved);
    value = arguments.function(stream.arena(), scroll ? Keyword::Scroll : Keyword::View);
    return true;
}

bool consumeAnimationTimelineItem(ValueStream& stream, PropertyId, Value& value)
{
    return consumeOneOf(stream, { Keyword::Auto, Keyword::None }, value) || consumeDashedIdent(stream, value) || consumeTimelineFunction(stream, value);
}

bool consumeAnimationRangeItem(ValueStream& stream, PropertyId, Value& value)
{
    if (consumeIdent(stream, Keyword::Normal, value) || consumeLengthPercentage(stream, value))
        return true;
    Value name;
    if (!consumeOneOf(stream, { Keyword::Cover, Keyword::Contain, Keyword::Entry, Keyword::Exit, Keyword::EntryCrossing, Keyword::ExitCrossing }, name))
        return false;
    Value offset;
    value = consumeLengthPercentage(stream, offset) ? makePair(stream.arena(), name, offset) : name;
    return true;
}

bool consumeViewTimelineInsetItem(ValueStream& stream, PropertyId, Value& value)
{
    Value first;
    if (!consumeIdent(stream, Keyword::Auto, first) && !consumeLengthPercentage(stream, first))
        return false;
    Value second;
    if (consumeIdent(stream, Keyword::Auto, second) || consumeLengthPercentage(stream, second))
        value = makePair(stream.arena(), first, second);
    else
        value = first;
    return true;
}

bool consumeViewTransitionName(ValueStream& stream, Value& value)
{
    return consumeOneOf(stream, { Keyword::None, Keyword::Auto, Keyword::MatchElement }, value) || consumeCustomIdent(stream, value);
}

bool consumeRadiusAuto(ValueStream& stream, Value& value)
{
    return consumeIdent(stream, Keyword::Auto, value) || consumeLengthPercentage(stream, value, NumberRange::NonNegative);
}

bool consumeBaselineShift(ValueStream& stream, PropertyId property, Value& value)
{
    return consumeKeywordFrom(stream, property, value) || consumeLengthPercentage(stream, value);
}

bool consumeTransformList(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    ValueBuilder<64> items;
    Value item;
    while (consumeTransformFunction(stream, item)) {
        if (!items.add(item))
            return false;
    }
    if (items.count() == 0)
        return false;
    value = items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeFilterList(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    ValueBuilder<32> items;
    while (true) {
        Value item;
        if (!consumeFilterFunction(stream, item) && !consumeUrl(stream, item))
            break;
        if (!items.add(item))
            return false;
    }
    if (items.count() == 0)
        return false;
    value = items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeGeometryBox(ValueStream& stream, Value& value, bool shapeBox)
{
    if (shapeBox)
        return consumeOneOf(stream, { Keyword::MarginBox, Keyword::BorderBox, Keyword::PaddingBox, Keyword::ContentBox }, value);
    return consumeOneOf(stream, { Keyword::MarginBox, Keyword::BorderBox, Keyword::PaddingBox, Keyword::ContentBox, Keyword::FillBox, Keyword::StrokeBox, Keyword::ViewBox }, value);
}

bool consumeShapeWithBox(ValueStream& stream, Value& value, bool shapeOutside)
{
    Value shape;
    Value box;
    bool hasShape = consumeBasicShape(stream, shape);
    bool hasBox = consumeGeometryBox(stream, box, shapeOutside);
    if (!hasShape && hasBox)
        hasShape = consumeBasicShape(stream, shape);
    if (!hasShape && !hasBox)
        return false;
    if (hasShape && hasBox)
        value = makePair(stream.arena(), shape, box);
    else
        value = hasShape ? shape : box;
    return true;
}

bool consumeClipPath(ValueStream& stream, Value& value)
{
    return consumeIdent(stream, Keyword::None, value) || consumeUrl(stream, value) || consumeShapeWithBox(stream, value, false);
}

bool consumeShapeOutside(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value) || consumeShapeWithBox(stream, value, true))
        return true;
    return consumeImage(stream, value);
}

bool consumeObjectViewBox(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    const Token& token = stream.peek();
    if (!token.isFunction("inset") && !token.isFunction("rect") && !token.isFunction("xywh"))
        return false;
    return consumeBasicShape(stream, value);
}

bool consumeRay(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.isFunction("ray")) {
        u32 saved = stream.mark();
        stream.next();
        ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
        Value angle;
        Value size = Value::keyword(Keyword::ClosestSide);
        Value contain;
        Value x;
        Value y;
        bool hasAngle = false;
        bool hasSize = false;
        bool hasContain = false;
        bool hasAt = false;
        for (u32 round = 0; round < 4; ++round) {
            if (!hasAngle && consumeAngle(inner, angle, false)) {
                hasAngle = true;
                continue;
            }
            if (!hasSize && consumeOneOf(inner, { Keyword::ClosestSide, Keyword::ClosestCorner, Keyword::FarthestSide, Keyword::FarthestCorner, Keyword::Sides }, size)) {
                hasSize = true;
                continue;
            }
            if (!hasContain && consumeIdent(inner, Keyword::Contain, contain)) {
                hasContain = true;
                continue;
            }
            if (!hasAt && inner.peek().isIdent("at")) {
                inner.next();
                if (!consumePosition(inner, x, y))
                    return rewind(stream, saved);
                hasAt = true;
                continue;
            }
            break;
        }
        if (!hasAngle || !inner.atEnd())
            return rewind(stream, saved);
        Value arguments[5] = { angle, size, hasContain ? contain : Value(), x, y };
        value = makeFunction(stream.arena(), Keyword::Ray, arguments, 5);
        return true;
    }
    return false;
}

bool consumeOffsetPathShape(ValueStream& stream, Value& value)
{
    if (stream.peek().isFunction("path"))
        return consumePathFunction(stream, value, false);
    return consumeUrl(stream, value) || consumeRay(stream, value) || consumeBasicShape(stream, value);
}

bool consumeOffsetPath(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    Value path;
    Value box;
    bool hasPath = consumeOffsetPathShape(stream, path);
    bool hasBox = consumeGeometryBox(stream, box, false);
    if (!hasPath && hasBox)
        hasPath = consumeOffsetPathShape(stream, path);
    if (!hasPath && !hasBox)
        return false;
    if (hasPath && hasBox)
        value = makePair(stream.arena(), path, box);
    else
        value = hasPath ? path : box;
    return true;
}

bool consumeOffsetRotate(ValueStream& stream, Value& value)
{
    Value keyword;
    Value angle;
    bool hasKeyword = consumeOneOf(stream, { Keyword::Auto, Keyword::Reverse }, keyword);
    bool hasAngle = consumeAngle(stream, angle, false);
    if (!hasKeyword && hasAngle)
        hasKeyword = consumeOneOf(stream, { Keyword::Auto, Keyword::Reverse }, keyword);
    if (!hasKeyword && !hasAngle)
        return false;
    if (hasKeyword && hasAngle)
        value = makePair(stream.arena(), keyword, angle);
    else
        value = hasKeyword ? keyword : angle;
    return true;
}

bool consumePositionValue(ValueStream& stream, Value& value)
{
    Value x;
    Value y;
    if (!consumePosition(stream, x, y))
        return false;
    value = makePair(stream.arena(), x, y);
    return true;
}

bool consumeOriginComponent(ValueStream& stream, Value& value, Keyword& keyword)
{
    keyword = Keyword::Invalid;
    const Token& token = stream.peek();
    if (token.type == TokenType::Ident) {
        Keyword found = lookupKeyword(token.value);
        if (found != Keyword::Left && found != Keyword::Right && found != Keyword::Top && found != Keyword::Bottom && found != Keyword::Center)
            return false;
        stream.next();
        keyword = found;
        return true;
    }
    return consumeLengthPercentage(stream, value);
}

Value originKeywordValue(Keyword keyword)
{
    switch (keyword) {
    case Keyword::Left:
    case Keyword::Top:
        return Value::dimension(0, Unit::Percent);
    case Keyword::Right:
    case Keyword::Bottom:
        return Value::dimension(100, Unit::Percent);
    default:
        return Value::dimension(50, Unit::Percent);
    }
}

bool consumeTransformOrigin(ValueStream& stream, Value& value)
{
    Value first;
    Value second;
    Keyword firstKeyword;
    Keyword secondKeyword;
    if (!consumeOriginComponent(stream, first, firstKeyword))
        return false;
    Value x;
    Value y;
    Value z = Value::dimension(0, Unit::Px);
    if (!consumeOriginComponent(stream, second, secondKeyword)) {
        if (firstKeyword == Keyword::Top || firstKeyword == Keyword::Bottom) {
            x = Value::dimension(50, Unit::Percent);
            y = originKeywordValue(firstKeyword);
        } else {
            x = firstKeyword == Keyword::Invalid ? first : originKeywordValue(firstKeyword);
            y = Value::dimension(50, Unit::Percent);
        }
    } else {
        bool swap = firstKeyword == Keyword::Top || firstKeyword == Keyword::Bottom || secondKeyword == Keyword::Left || secondKeyword == Keyword::Right;
        if (swap) {
            if (firstKeyword == Keyword::Invalid || secondKeyword == Keyword::Invalid)
                return false;
            Keyword exchange = firstKeyword;
            firstKeyword = secondKeyword;
            secondKeyword = exchange;
        }
        if (firstKeyword == Keyword::Top || firstKeyword == Keyword::Bottom || secondKeyword == Keyword::Left || secondKeyword == Keyword::Right)
            return false;
        x = firstKeyword == Keyword::Invalid ? first : originKeywordValue(firstKeyword);
        y = secondKeyword == Keyword::Invalid ? second : originKeywordValue(secondKeyword);
        Value depth;
        if (consumeAnyLength(stream, depth))
            z = depth;
    }
    Value parts[3] = { x, y, z };
    value = makeList(stream.arena(), parts, 3, ListSeparator::Space);
    return true;
}

bool consumeTranslate(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    Value x;
    if (!consumeLengthPercentage(stream, x))
        return false;
    ValueBuilder<3> parts;
    parts.add(x);
    Value y;
    if (consumeLengthPercentage(stream, y)) {
        parts.add(y);
        Value z;
        if (consumeAnyLength(stream, z))
            parts.add(z);
    }
    value = parts.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeRotate(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    Value angle;
    Value axis[3];
    bool hasAngle = consumeAngle(stream, angle, false);
    bool hasAxis = false;
    Value keyword;
    if (consumeOneOf(stream, { Keyword::X, Keyword::Y, Keyword::Z }, keyword)) {
        hasAxis = true;
        axis[0] = Value::numberValue(keyword.isKeyword(Keyword::X) ? 1 : 0);
        axis[1] = Value::numberValue(keyword.isKeyword(Keyword::Y) ? 1 : 0);
        axis[2] = Value::numberValue(keyword.isKeyword(Keyword::Z) ? 1 : 0);
    } else if (consumeNumber(stream, axis[0])) {
        if (!consumeNumber(stream, axis[1]) || !consumeNumber(stream, axis[2]))
            return false;
        hasAxis = true;
    }
    if (!hasAngle)
        hasAngle = consumeAngle(stream, angle, false);
    if (!hasAngle)
        return false;
    if (!hasAxis) {
        value = angle;
        return true;
    }
    Value parts[4] = { axis[0], axis[1], axis[2], angle };
    value = makeList(stream.arena(), parts, 4, ListSeparator::Space);
    return true;
}

bool consumeScale(ValueStream& stream, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    ValueBuilder<3> parts;
    Value item;
    while (parts.count() < 3 && consumeAlpha(stream, item))
        parts.add(item);
    if (parts.count() == 0)
        return false;
    value = parts.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeShadowList(ValueStream& stream, bool box, Value& value)
{
    if (consumeIdent(stream, Keyword::None, value))
        return true;
    ValueBuilder<64> items;
    do {
        Value shadow;
        if (!consumeShadow(stream, box, shadow) || !items.add(shadow))
            return false;
    } while (stream.consumeComma());
    value = items.list(stream.arena(), ListSeparator::Comma);
    return true;
}

}

bool keywordSetValid(PropertyId property, const Keyword* keywords, u32 count)
{
    auto has = [&](Keyword keyword) {
        for (u32 index = 0; index < count; ++index) {
            if (keywords[index] == keyword)
                return true;
        }
        return false;
    };
    auto exclusiveGroup = [&]<usize N>(const Keyword (&group)[N]) {
        u32 found = 0;
        for (Keyword keyword : group)
            found += has(keyword) ? 1 : 0;
        return found <= 1;
    };
    for (u32 index = 0; index < count; ++index) {
        for (u32 other = index + 1; other < count; ++other) {
            if (keywords[index] == keywords[other])
                return false;
        }
        Keyword keyword = keywords[index];
        if ((keyword == Keyword::None || keyword == Keyword::Normal || keyword == Keyword::Auto) && count > 1)
            return false;
    }
    switch (property) {
    case PropertyId::FontVariantNumeric:
        return exclusiveGroup({ Keyword::LiningNums, Keyword::OldstyleNums }) && exclusiveGroup({ Keyword::ProportionalNums, Keyword::TabularNums }) && exclusiveGroup({ Keyword::DiagonalFractions, Keyword::StackedFractions });
    case PropertyId::FontVariantLigatures:
        return exclusiveGroup({ Keyword::CommonLigatures, Keyword::NoCommonLigatures }) && exclusiveGroup({ Keyword::DiscretionaryLigatures, Keyword::NoDiscretionaryLigatures }) && exclusiveGroup({ Keyword::HistoricalLigatures, Keyword::NoHistoricalLigatures }) && exclusiveGroup({ Keyword::Contextual, Keyword::NoContextual });
    case PropertyId::FontVariantEastAsian:
        return exclusiveGroup({ Keyword::Jis78, Keyword::Jis83, Keyword::Jis90, Keyword::Jis04, Keyword::Simplified, Keyword::Traditional }) && exclusiveGroup({ Keyword::FullWidth, Keyword::ProportionalWidth });
    case PropertyId::TextTransform:
        return exclusiveGroup({ Keyword::Capitalize, Keyword::Uppercase, Keyword::Lowercase, Keyword::MathAuto }) && !(has(Keyword::MathAuto) && count > 1);
    case PropertyId::TextUnderlinePosition:
        return exclusiveGroup({ Keyword::FromFont, Keyword::Under }) && exclusiveGroup({ Keyword::Left, Keyword::Right });
    case PropertyId::TextEmphasisPosition:
        return has(Keyword::Auto) || (exclusiveGroup({ Keyword::Over, Keyword::Under }) && exclusiveGroup({ Keyword::Left, Keyword::Right }) && (has(Keyword::Over) || has(Keyword::Under)));
    case PropertyId::PositionVisibility:
        return !(has(Keyword::Always) && count > 1) && exclusiveGroup({ Keyword::AnchorsValid, Keyword::AnchorValid }) && exclusiveGroup({ Keyword::AnchorsVisible, Keyword::AnchorVisible });
    default:
        return true;
    }
}

Value keywordSetValue(Arena& arena, const Keyword* keywords, u32 count)
{
    if (count == 1)
        return Value::keyword(keywords[0]);
    Value items[16];
    for (u32 index = 0; index < count; ++index)
        items[index] = Value::keyword(keywords[index]);
    return makeList(arena, items, count, ListSeparator::Space);
}

bool consumeAnimationRange(ValueStream& stream, Value& value)
{
    return consumeAnimationRangeItem(stream, PropertyId::AnimationRangeStart, value);
}

Value makePair(Arena& arena, const Value& first, const Value& second)
{
    Value parts[2] = { first, second };
    return makeList(arena, parts, 2, ListSeparator::Space);
}

bool consumeKeywordFrom(ValueStream& stream, PropertyId property, Value& value)
{
    const PropertyInfo& info = propertyInfo(property);
    return consumeAllowedKeyword(stream, kPropertyKeywords + info.keywordOffset, info.keywordCount, value);
}

bool consumeLengthPercentage(ValueStream& stream, Value& value, NumberRange range, bool quirk)
{
    LengthOptions options;
    options.range = range;
    options.allowPercent = true;
    options.allowQuirkUnitless = quirk;
    return consumeLength(stream, value, options);
}

bool consumeSize(ValueStream& stream, Value& value, bool allowAuto, bool allowNone)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Ident) {
        Keyword keyword = lookupKeyword(token.value);
        switch (keyword) {
        case Keyword::Auto:
            if (!allowAuto)
                return false;
            break;
        case Keyword::None:
            if (!allowNone)
                return false;
            break;
        case Keyword::MinContent:
        case Keyword::MaxContent:
        case Keyword::FitContent:
        case Keyword::Stretch:
            break;
        case Keyword::WebkitMinContent:
            keyword = Keyword::MinContent;
            break;
        case Keyword::WebkitMaxContent:
            keyword = Keyword::MaxContent;
            break;
        case Keyword::WebkitFitContent:
            keyword = Keyword::FitContent;
            break;
        case Keyword::WebkitFillAvailable:
        case Keyword::VendorMozAvailable:
            keyword = Keyword::WebkitFillAvailable;
            break;
        default:
            return false;
        }
        stream.next();
        value = Value::keyword(keyword);
        return true;
    }
    if (token.isFunction("fit-content") || token.isFunction("-webkit-fit-content")) {
        u32 saved = stream.mark();
        stream.next();
        ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
        Value limit;
        if (!consumeLengthPercentage(inner, limit, NumberRange::NonNegative) || !inner.atEnd())
            return rewind(stream, saved);
        value = makeFunction(stream.arena(), Keyword::FitContent, &limit, 1);
        return true;
    }
    if (consumeAnchorFunction(stream, true, value))
        return true;
    return consumeLengthPercentage(stream, value, NumberRange::NonNegative, stream.quirks);
}

bool consumeLineWidth(ValueStream& stream, Value& value, bool quirk)
{
    return consumeOneOf(stream, { Keyword::Thin, Keyword::Medium, Keyword::Thick }, value) || consumeNonNegativeLength(stream, value, quirk);
}

bool consumeCommaList(ValueStream& stream, bool (*item)(ValueStream&, PropertyId, Value&), PropertyId property, Value& value)
{
    ValueBuilder<64> items;
    do {
        Value entry;
        if (!item(stream, property, entry) || !items.add(entry))
            return false;
    } while (stream.consumeComma());
    value = items.list(stream.arena(), ListSeparator::Comma);
    return true;
}

bool consumeRepeatStyle(ValueStream& stream, Value& value)
{
    Value first;
    if (consumeIdent(stream, Keyword::RepeatX, first)) {
        value = makePair(stream.arena(), Value::keyword(Keyword::Repeat), Value::keyword(Keyword::NoRepeat));
        return true;
    }
    if (consumeIdent(stream, Keyword::RepeatY, first)) {
        value = makePair(stream.arena(), Value::keyword(Keyword::NoRepeat), Value::keyword(Keyword::Repeat));
        return true;
    }
    static constexpr Keyword allowed[] = { Keyword::Repeat, Keyword::Space, Keyword::Round, Keyword::NoRepeat };
    if (!consumeOneOf(stream, allowed, first))
        return false;
    Value second;
    if (!consumeOneOf(stream, allowed, second))
        second = first;
    value = makePair(stream.arena(), first, second);
    return true;
}

bool consumeBackgroundSizeItem(ValueStream& stream, Value& value)
{
    if (consumeOneOf(stream, { Keyword::Cover, Keyword::Contain }, value))
        return true;
    Value width;
    if (!consumeIdent(stream, Keyword::Auto, width) && !consumeLengthPercentage(stream, width, NumberRange::NonNegative))
        return false;
    Value height;
    if (!consumeIdent(stream, Keyword::Auto, height) && !consumeLengthPercentage(stream, height, NumberRange::NonNegative))
        height = Value::keyword(Keyword::Auto);
    value = makePair(stream.arena(), width, height);
    return true;
}

bool consumeAxisPosition(ValueStream& stream, bool horizontal, Value& value)
{
    if (consumeIdent(stream, Keyword::Center, value)) {
        value = Value::dimension(50, Unit::Percent);
        return true;
    }
    Value side;
    bool hasSide = horizontal ? consumeOneOf(stream, { Keyword::Left, Keyword::Right, Keyword::XStart, Keyword::XEnd }, side) : consumeOneOf(stream, { Keyword::Top, Keyword::Bottom, Keyword::YStart, Keyword::YEnd }, side);
    Value offset;
    bool hasOffset = consumeLengthPercentage(stream, offset, NumberRange::Any, stream.quirks);
    if (!hasSide && !hasOffset)
        return false;
    if (!hasSide) {
        value = offset;
        return true;
    }
    Keyword keyword = side.keywordValue();
    bool end = keyword == Keyword::Right || keyword == Keyword::Bottom || keyword == Keyword::XEnd || keyword == Keyword::YEnd;
    if (!end)
        value = hasOffset ? offset : Value::dimension(0, Unit::Percent);
    else
        value = hasOffset ? complementPercentage(stream.arena(), offset) : Value::dimension(100, Unit::Percent);
    return true;
}

bool consumeTimeValue(ValueStream& stream, Value& value, bool nonNegative)
{
    return consumeTime(stream, value, nonNegative ? NumberRange::NonNegative : NumberRange::Any);
}

bool consumeFamilyList(ValueStream& stream, Value& value)
{
    ValueBuilder<64> families;
    do {
        const Token& token = stream.peek();
        if (token.type == TokenType::String) {
            stream.next();
            if (!families.add(makeText(stream.arena(), ValueKind::String, token.value)))
                return false;
            continue;
        }
        if (token.type != TokenType::Ident)
            return false;
        Keyword keyword = lookupKeyword(token.value);
        u32 saved = stream.mark();
        stream.next();
        bool single = stream.peek().type != TokenType::Ident;
        stream.reset(saved);
        if (single) {
            switch (keyword) {
            case Keyword::Serif:
            case Keyword::SansSerif:
            case Keyword::Monospace:
            case Keyword::Cursive:
            case Keyword::Fantasy:
            case Keyword::SystemUi:
            case Keyword::UiSerif:
            case Keyword::UiSansSerif:
            case Keyword::UiMonospace:
            case Keyword::UiRounded:
            case Keyword::Emoji:
            case Keyword::Math:
            case Keyword::Fangsong:
            case Keyword::WebkitBody:
                stream.next();
                if (!families.add(Value::keyword(keyword)))
                    return false;
                continue;
            case Keyword::Initial:
            case Keyword::Inherit:
            case Keyword::Unset:
            case Keyword::Revert:
            case Keyword::RevertLayer:
            case Keyword::Default:
                return false;
            default:
                break;
            }
        }
        u32 first = stream.mark();
        u32 last = first;
        char buffer[256];
        usize length = 0;
        while (stream.peek().type == TokenType::Ident) {
            const Token& word = stream.next();
            Keyword wordKeyword = lookupKeyword(word.value);
            switch (wordKeyword) {
            case Keyword::Serif:
            case Keyword::SansSerif:
            case Keyword::Monospace:
            case Keyword::Cursive:
            case Keyword::Fantasy:
            case Keyword::SystemUi:
            case Keyword::Initial:
            case Keyword::Inherit:
            case Keyword::Unset:
            case Keyword::Default:
            case Keyword::Revert:
            case Keyword::RevertLayer:
                return false;
            default:
                break;
            }
            if (word.value.equalsIgnoringAsciiCase("revert-rule"))
                return false;
            if (length && length < sizeof(buffer))
                buffer[length++] = ' ';
            usize copy = word.value.length();
            if (length + copy > sizeof(buffer))
                copy = sizeof(buffer) - length;
            for (usize index = 0; index < copy; ++index)
                buffer[length + index] = word.value[index];
            length += copy;
            last = stream.mark();
        }
        if (last == first)
            return false;
        if (!families.add(makeText(stream.arena(), ValueKind::String, StringView(buffer, length))))
            return false;
    } while (stream.consumeComma());
    value = families.list(stream.arena(), ListSeparator::Comma);
    return true;
}

bool consumeFontSize(ValueStream& stream, Value& value, bool quirk)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Ident) {
        Keyword keyword = lookupKeyword(token.value);
        switch (keyword) {
        case Keyword::XxSmall:
        case Keyword::XSmall:
        case Keyword::Small:
        case Keyword::Medium:
        case Keyword::Large:
        case Keyword::XLarge:
        case Keyword::XxLarge:
        case Keyword::XxxLarge:
        case Keyword::Larger:
        case Keyword::Smaller:
        case Keyword::Math:
        case Keyword::WebkitXxxLarge:
            stream.next();
            value = Value::keyword(keyword == Keyword::WebkitXxxLarge ? Keyword::XxxLarge : keyword);
            return true;
        default:
            return false;
        }
    }
    return consumeLengthPercentage(stream, value, NumberRange::NonNegative, quirk);
}

bool consumeFontStyle(ValueStream& stream, Value& value)
{
    if (consumeOneOf(stream, { Keyword::Normal, Keyword::Italic }, value))
        return true;
    Value oblique;
    if (!consumeIdent(stream, Keyword::Oblique, oblique))
        return false;
    Value angle;
    u32 saved = stream.mark();
    bool literal = stream.peek().type == TokenType::Dimension;
    if (consumeAngle(stream, angle, false)) {
        if (literal && (angle.number < -90 || angle.number > 90)) {
            stream.reset(saved);
            return false;
        }
        value = makePair(stream.arena(), oblique, angle);
        return true;
    }
    value = oblique;
    return true;
}

bool consumeFontWeight(ValueStream& stream, Value& value)
{
    if (consumeOneOf(stream, { Keyword::Normal, Keyword::Bold, Keyword::Bolder, Keyword::Lighter }, value))
        return true;
    u32 saved = stream.mark();
    bool literal = stream.peek().type == TokenType::Number;
    if (!consumeNumber(stream, value))
        return false;
    if (literal && (value.number < 1 || value.number > 1000)) {
        stream.reset(saved);
        return false;
    }
    return true;
}

bool consumeFontStretch(ValueStream& stream, Value& value, bool keywordsOnly)
{
    if (consumeKeywordFrom(stream, PropertyId::FontStretch, value))
        return true;
    return !keywordsOnly && consumePercentage(stream, value, NumberRange::NonNegative);
}

bool consumeLineHeight(ValueStream& stream, Value& value, bool quirk)
{
    if (consumeIdent(stream, Keyword::Normal, value) || consumeNumber(stream, value, NumberRange::NonNegative))
        return true;
    return consumeLengthPercentage(stream, value, NumberRange::NonNegative, quirk);
}

bool parseLonghand(PropertyId property, ValueStream& stream, Value& value)
{
    const PropertyInfo& info = propertyInfo(property);
    bool quirk = info.quirk() && stream.quirks;
    switch (info.grammar) {
    case Grammar::Display:
        return consumeDisplay(stream, value);
    case Grammar::Keyword:
        return consumeKeywordFrom(stream, property, value);
    case Grammar::KeywordList:
        return consumeCommaList(stream, consumeKeywordListItem, property, value);
    case Grammar::KeywordSet:
        return consumeKeywordSet(stream, property, value);
    case Grammar::Inset:
        return consumeInset(stream, value, quirk);
    case Grammar::Size:
        return consumeSize(stream, value, true, false);
    case Grammar::MaxSize:
        return consumeSize(stream, value, false, true);
    case Grammar::Margin:
        return consumeMargin(stream, value, quirk);
    case Grammar::Padding:
        return consumeLengthPercentage(stream, value, NumberRange::NonNegative, quirk);
    case Grammar::BorderWidth:
        return consumeLineWidth(stream, value, quirk);
    case Grammar::Color:
        return consumeColor(stream, value, quirk);
    case Grammar::ColorAuto:
        return consumeIdent(stream, Keyword::Auto, value) || consumeColor(stream, value);
    case Grammar::Radius: {
        Value horizontal;
        if (!consumeLengthPercentage(stream, horizontal, NumberRange::NonNegative))
            return false;
        Value vertical;
        value = consumeLengthPercentage(stream, vertical, NumberRange::NonNegative) ? makePair(stream.arena(), horizontal, vertical) : horizontal;
        return true;
    }
    case Grammar::Image:
        return consumeImageOrNone(stream, property, value);
    case Grammar::ImageList:
        return consumeCommaList(stream, consumeImageOrNone, property, value);
    case Grammar::BorderImageSlice:
        return consumeBorderImageSlice(stream, value);
    case Grammar::BorderImageWidth:
        return consumeBorderImageQuad(stream, true, true, value);
    case Grammar::BorderImageOutset:
        return consumeBorderImageQuad(stream, false, false, value);
    case Grammar::BorderImageRepeat:
        return consumeBorderImageRepeat(stream, value);
    case Grammar::OverflowClipMargin:
        return consumeOverflowClipMargin(stream, value);
    case Grammar::ScrollbarGutter:
        return consumeScrollbarGutter(stream, value);
    case Grammar::ScrollbarColor:
        return consumeScrollbarColor(stream, value);
    case Grammar::IntegerAuto:
        return consumeIntegerAuto(stream, value, Keyword::Auto, property == PropertyId::ColumnCount ? 1 : -2147483647);
    case Grammar::VerticalAlign:
        return consumeVerticalAlign(stream, property, value, quirk);
    case Grammar::AlphaValue:
        return consumeAlpha(stream, value);
    case Grammar::PositionXList:
    case Grammar::PositionYList:
        return consumeCommaList(stream, consumeAxisPositionItem, property, value);
    case Grammar::BackgroundSize:
        return consumeCommaList(stream, consumeBackgroundSizeListItem, property, value);
    case Grammar::BackgroundRepeat:
        return consumeCommaList(stream, consumeRepeatListItem, property, value);
    case Grammar::BoxShadowList:
        return consumeShadowList(stream, true, value);
    case Grammar::TextShadowList:
        return consumeShadowList(stream, false, value);
    case Grammar::Length:
        return consumeAnyLength(stream, value);
    case Grammar::FontFamily:
        return consumeFamilyList(stream, value);
    case Grammar::FontSize:
        return consumeFontSize(stream, value, quirk);
    case Grammar::FontStyle:
        return consumeFontStyle(stream, value);
    case Grammar::FontWeight:
        return consumeFontWeight(stream, value);
    case Grammar::FontStretch:
        return consumeFontStretch(stream, value, false);
    case Grammar::FontVariantAlternates:
        return consumeFontVariantAlternates(stream, value);
    case Grammar::FeatureSettings:
        return consumeFeatureSettings(stream, false, value);
    case Grammar::VariationSettings:
        return consumeFeatureSettings(stream, true, value);
    case Grammar::FontSizeAdjust:
        return consumeFontSizeAdjust(stream, value);
    case Grammar::FontPalette:
        return consumeFontPalette(stream, value);
    case Grammar::FontLanguageOverride:
        return consumeIdent(stream, Keyword::Normal, value) || consumeLanguageTag(stream, value);
    case Grammar::LineHeight:
        return consumeLineHeight(stream, value, quirk);
    case Grammar::Spacing:
        return consumeSpacing(stream, value, quirk);
    case Grammar::TextIndent:
        return consumeTextIndent(stream, value, quirk);
    case Grammar::HyphenateCharacter:
        return consumeIdent(stream, Keyword::Auto, value) || consumeString(stream, value);
    case Grammar::HyphenateLimitChars:
        return consumeHyphenateLimitChars(stream, value);
    case Grammar::TabSize:
        return consumeTabSize(stream, value);
    case Grammar::TextDecorationLine:
        return consumeTextDecorationLine(stream, value);
    case Grammar::DecorationThickness:
        return consumeOneOf(stream, { Keyword::Auto, Keyword::FromFont }, value) || consumeLengthPercentage(stream, value);
    case Grammar::LengthPercentageAuto:
        return consumeIdent(stream, Keyword::Auto, value) || consumeLengthPercentage(stream, value);
    case Grammar::TextEmphasisStyle:
        return consumeTextEmphasisStyle(stream, value);
    case Grammar::TextOverflow:
        return consumeTextOverflow(stream, value);
    case Grammar::TextBoxEdge:
        return consumeTextBoxEdge(stream, value);
    case Grammar::ListStyleType:
        return consumeListStyleType(stream, property, value);
    case Grammar::Quotes:
        return consumeQuotes(stream, value);
    case Grammar::Content:
        return consumeContent(stream, value);
    case Grammar::CounterList:
        return consumeCounterList(stream, property, value);
    case Grammar::Cursor:
        return consumeCursor(stream, property, value);
    case Grammar::ColorScheme:
        return consumeColorScheme(stream, value);
    case Grammar::TextSizeAdjust:
        return consumeTextSizeAdjust(stream, value);
    case Grammar::Zoom:
        return consumeZoom(stream, value);
    case Grammar::BorderSpacing:
        return consumeBorderSpacing(stream, value, quirk);
    case Grammar::NonNegativeNumber:
        return consumeNumber(stream, value, NumberRange::NonNegative);
    case Grammar::Number:
        return consumeNumber(stream, value);
    case Grammar::FlexBasis:
        return consumeFlexBasis(stream, value);
    case Grammar::Integer:
        return consumeInteger(stream, value);
    case Grammar::PositiveInteger:
        return consumeInteger(stream, value, 1);
    case Grammar::IntegerNone:
        return consumeIntegerAuto(stream, value, Keyword::None, 1);
    case Grammar::ContentDistribution:
    case Grammar::ItemsAlignment:
    case Grammar::SelfAlignment:
        return consumeAlignment(stream, property, value);
    case Grammar::Gap:
        return consumeGap(stream, value);
    case Grammar::TrackList:
        return consumeTrackList(stream, value);
    case Grammar::GridAreas:
        return consumeGridAreas(stream, value);
    case Grammar::TrackSizes:
        return consumeTrackSizes(stream, value);
    case Grammar::GridAutoFlow:
        return consumeGridAutoFlow(stream, value);
    case Grammar::GridLine:
        return consumeGridLine(stream, value);
    case Grammar::LengthAuto:
        return consumeIdent(stream, Keyword::Auto, value) || consumeNonNegativeLength(stream, value);
    case Grammar::Page:
        return consumePage(stream, value);
    case Grammar::TransformList:
        return consumeTransformList(stream, value);
    case Grammar::TransformOrigin:
        return consumeTransformOrigin(stream, value);
    case Grammar::Perspective:
        return consumeIdent(stream, Keyword::None, value) || consumeNonNegativeLength(stream, value);
    case Grammar::Position:
        return consumePositionValue(stream, value);
    case Grammar::Translate:
        return consumeTranslate(stream, value);
    case Grammar::Rotate:
        return consumeRotate(stream, value);
    case Grammar::Scale:
        return consumeScale(stream, value);
    case Grammar::OffsetPath:
        return consumeOffsetPath(stream, value);
    case Grammar::LengthPercentage:
        return consumeLengthPercentage(stream, value);
    case Grammar::OffsetRotate:
        return consumeOffsetRotate(stream, value);
    case Grammar::PositionAuto:
        return consumeIdent(stream, Keyword::Auto, value) || consumePositionValue(stream, value);
    case Grammar::OffsetPosition:
        return consumeOneOf(stream, { Keyword::Normal, Keyword::Auto }, value) || consumePositionValue(stream, value);
    case Grammar::TransitionProperty:
        if (!consumeCommaList(stream, consumeTransitionPropertyItem, property, value))
            return false;
        if (value.count > 1) {
            for (u32 index = 0; index < value.count; ++index) {
                if (value.items()[index].isKeyword(Keyword::None))
                    return false;
            }
        }
        return true;
    case Grammar::TimeList:
    case Grammar::AnimationDuration:
        return consumeCommaList(stream, consumeTimeListItem, property, value);
    case Grammar::EasingList:
        return consumeCommaList(stream, consumeEasingItem, property, value);
    case Grammar::AnimationName:
        return consumeCommaList(stream, consumeAnimationNameItem, property, value);
    case Grammar::IterationList:
        return consumeCommaList(stream, consumeIterationItem, property, value);
    case Grammar::AnimationTimeline:
        return consumeCommaList(stream, consumeAnimationTimelineItem, property, value);
    case Grammar::AnimationRange:
        return consumeCommaList(stream, consumeAnimationRangeItem, property, value);
    case Grammar::TimelineName:
        return consumeCommaList(stream, consumeTimelineNameItem, property, value);
    case Grammar::ViewTimelineInset:
        return consumeCommaList(stream, consumeViewTimelineInsetItem, property, value);
    case Grammar::TimelineScope:
        return consumeDashedList(stream, value, { Keyword::None, Keyword::All });
    case Grammar::ViewTransitionName:
        return consumeViewTransitionName(stream, value);
    case Grammar::ViewTransitionClass:
        return consumeIdentSequence(stream, value, Keyword::None);
    case Grammar::ObjectViewBox:
        return consumeObjectViewBox(stream, value);
    case Grammar::AspectRatio:
        return consumeAspectRatio(stream, value);
    case Grammar::FilterList:
        return consumeFilterList(stream, value);
    case Grammar::ClipPath:
        return consumeClipPath(stream, value);
    case Grammar::Clip:
        return consumeClip(stream, value);
    case Grammar::ShapeOutside:
        return consumeShapeOutside(stream, value);
    case Grammar::NonNegativeLengthPercentage:
        return consumeLengthPercentage(stream, value, NumberRange::NonNegative);
    case Grammar::Contain:
        return consumeContain(stream, value);
    case Grammar::ContainIntrinsicSize:
        return consumeContainIntrinsicSize(stream, value);
    case Grammar::ContainerName:
        return consumeIdentSequence(stream, value, Keyword::None);
    case Grammar::WillChange:
        return consumeWillChange(stream, value);
    case Grammar::ScrollSnapType:
        return consumeScrollSnapType(stream, value);
    case Grammar::ScrollSnapAlign:
        return consumeScrollSnapAlign(stream, value);
    case Grammar::ScrollPadding:
        return consumeIdent(stream, Keyword::Auto, value) || consumeLengthPercentage(stream, value, NumberRange::NonNegative);
    case Grammar::TouchAction:
        return consumeTouchAction(stream, value);
    case Grammar::AnchorName:
        return consumeDashedList(stream, value, { Keyword::None });
    case Grammar::AnchorScope:
        return consumeDashedList(stream, value, { Keyword::None, Keyword::All });
    case Grammar::PositionAnchor:
        return consumeIdent(stream, Keyword::Auto, value) || consumeDashedIdent(stream, value);
    case Grammar::PositionArea:
        return consumePositionArea(stream, value);
    case Grammar::PositionTryFallbacks:
        return consumePositionTryFallbacks(stream, value);
    case Grammar::MathDepth:
        return consumeMathDepth(stream, value);
    case Grammar::InitialLetter:
        return consumeInitialLetter(stream, value);
    case Grammar::Paint:
        return consumePaint(stream, property, value);
    case Grammar::SvgLength:
        return consumeSvgLength(stream, value, property == PropertyId::StrokeWidth ? NumberRange::NonNegative : NumberRange::Any);
    case Grammar::StrokeDasharray:
        return consumeStrokeDasharray(stream, value);
    case Grammar::Marker:
        return consumeMarker(stream, value);
    case Grammar::PaintOrder:
        return consumePaintOrder(stream, value);
    case Grammar::BaselineShift:
        return consumeBaselineShift(stream, property, value);
    case Grammar::RadiusAuto:
        return consumeRadiusAuto(stream, value);
    case Grammar::Path:
        return consumeIdent(stream, Keyword::None, value) || consumePathFunction(stream, value, false);
    }
    return false;
}

}
