#include "css/property_parser.h"

#include <string.h>

namespace mh::css {

namespace {

bool rewind(ValueStream& stream, u32 mark)
{
    stream.reset(mark);
    return false;
}

Keyword peekKeyword(ValueStream& stream)
{
    const Token& token = stream.peek();
    return token.type == TokenType::Ident ? lookupKeyword(token.value) : Keyword::Invalid;
}

bool takeKeyword(ValueStream& stream, Keyword keyword)
{
    if (peekKeyword(stream) != keyword)
        return false;
    stream.next();
    return true;
}

bool isContentPosition(Keyword keyword)
{
    return keyword == Keyword::Center || keyword == Keyword::Start || keyword == Keyword::End || keyword == Keyword::FlexStart || keyword == Keyword::FlexEnd;
}

bool isSelfPosition(Keyword keyword)
{
    return isContentPosition(keyword) || keyword == Keyword::SelfStart || keyword == Keyword::SelfEnd;
}

bool isDistribution(Keyword keyword)
{
    return keyword == Keyword::SpaceBetween || keyword == Keyword::SpaceAround || keyword == Keyword::SpaceEvenly || keyword == Keyword::Stretch;
}

bool consumeBaselinePosition(ValueStream& stream, Value& value)
{
    u32 saved = stream.mark();
    Keyword first = peekKeyword(stream);
    if (first == Keyword::Baseline) {
        stream.next();
        value = Value::keyword(Keyword::Baseline);
        return true;
    }
    if (first != Keyword::First && first != Keyword::Last)
        return false;
    stream.next();
    if (!takeKeyword(stream, Keyword::Baseline))
        return rewind(stream, saved);
    value = first == Keyword::First ? Value::keyword(Keyword::Baseline) : makePair(stream.arena(), Value::keyword(Keyword::Last), Value::keyword(Keyword::Baseline));
    return true;
}

bool consumePositional(ValueStream& stream, bool self, bool allowLeftRight, Value& value)
{
    u32 saved = stream.mark();
    Keyword overflow = peekKeyword(stream);
    bool hasOverflow = overflow == Keyword::Safe || overflow == Keyword::Unsafe;
    if (hasOverflow)
        stream.next();
    Keyword position = peekKeyword(stream);
    bool valid = self ? isSelfPosition(position) : isContentPosition(position);
    if (!valid && allowLeftRight)
        valid = position == Keyword::Left || position == Keyword::Right;
    if (!valid)
        return rewind(stream, saved);
    stream.next();
    value = hasOverflow ? makePair(stream.arena(), Value::keyword(overflow), Value::keyword(position)) : Value::keyword(position);
    return true;
}

bool consumeLineNamesInternal(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::LeftBracket)
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    ValueBuilder<32> names;
    while (!inner.atEnd()) {
        const Token& name = inner.peek();
        if (name.type != TokenType::Ident)
            return rewind(stream, saved);
        Keyword keyword = lookupKeyword(name.value);
        if (keyword == Keyword::Span || keyword == Keyword::Auto || keyword == Keyword::Initial || keyword == Keyword::Inherit || keyword == Keyword::Unset || keyword == Keyword::Default || keyword == Keyword::Revert || keyword == Keyword::RevertLayer)
            return rewind(stream, saved);
        Value item;
        if (!consumeCustomIdent(inner, item) || !names.add(item))
            return rewind(stream, saved);
    }
    value = names.list(stream.arena(), ListSeparator::Bracket);
    return true;
}

enum TrackFlags : u8 {
    kTrackFixed = 1,
    kTrackFlexible = 2,
    kTrackIntrinsic = 4,
};

bool consumeBreadth(ValueStream& stream, bool inflexible, Value& value, u8& flags)
{
    Keyword keyword = peekKeyword(stream);
    if (keyword == Keyword::MinContent || keyword == Keyword::MaxContent || keyword == Keyword::Auto) {
        stream.next();
        value = Value::keyword(keyword);
        flags = kTrackIntrinsic;
        return true;
    }
    if (!inflexible && consumeFlex(stream, value)) {
        flags = kTrackFlexible;
        return true;
    }
    if (consumeLengthPercentage(stream, value, NumberRange::NonNegative)) {
        flags = kTrackFixed;
        return true;
    }
    return false;
}

bool consumeTrackSizeInternal(ValueStream& stream, Value& value, bool& fixed)
{
    const Token& token = stream.peek();
    u8 flags = 0;
    if (token.isFunction("minmax")) {
        u32 saved = stream.mark();
        stream.next();
        ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
        Value minimum;
        Value maximum;
        u8 minimumFlags = 0;
        u8 maximumFlags = 0;
        if (!consumeBreadth(inner, true, minimum, minimumFlags) || !inner.consumeComma() || !consumeBreadth(inner, false, maximum, maximumFlags) || !inner.atEnd())
            return rewind(stream, saved);
        Value arguments[2] = { minimum, maximum };
        value = makeFunction(stream.arena(), Keyword::Minmax, arguments, 2);
        fixed = (minimumFlags & kTrackFixed) || (maximumFlags & kTrackFixed);
        return true;
    }
    if (token.isFunction("fit-content")) {
        u32 saved = stream.mark();
        stream.next();
        ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
        Value limit;
        if (!consumeLengthPercentage(inner, limit, NumberRange::NonNegative) || !inner.atEnd())
            return rewind(stream, saved);
        value = makeFunction(stream.arena(), Keyword::FitContent, &limit, 1);
        fixed = false;
        return true;
    }
    if (!consumeBreadth(stream, false, value, flags))
        return false;
    fixed = flags == kTrackFixed;
    return true;
}

struct TrackListState {
    bool hasAutoRepeat { false };
    bool allFixed { true };
};

bool consumeRepeat(ValueStream& stream, bool subgrid, TrackListState& state, Value& value)
{
    const Token& token = stream.peek();
    if (!token.isFunction("repeat"))
        return false;
    u32 saved = stream.mark();
    stream.next();
    ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
    ValueBuilder<256> items;
    Value count;
    bool automatic = false;
    Keyword keyword = peekKeyword(inner);
    if (keyword == Keyword::AutoFill || (!subgrid && keyword == Keyword::AutoFit)) {
        inner.next();
        count = Value::keyword(keyword);
        automatic = true;
    } else if (!consumeInteger(inner, count, 1)) {
        return rewind(stream, saved);
    }
    if (!inner.consumeComma())
        return rewind(stream, saved);
    items.add(count);
    u32 tracks = 0;
    bool allFixed = true;
    while (!inner.atEnd()) {
        Value item;
        if (consumeLineNamesInternal(inner, item)) {
            if (!items.add(item))
                return rewind(stream, saved);
            continue;
        }
        if (subgrid)
            return rewind(stream, saved);
        bool fixed = false;
        if (!consumeTrackSizeInternal(inner, item, fixed) || !items.add(item))
            return rewind(stream, saved);
        allFixed = allFixed && fixed;
        ++tracks;
    }
    if (subgrid ? items.count() < 2 : tracks == 0)
        return rewind(stream, saved);
    if (automatic) {
        if (state.hasAutoRepeat || (!subgrid && !allFixed))
            return rewind(stream, saved);
        state.hasAutoRepeat = true;
    }
    state.allFixed = state.allFixed && allFixed;
    value = items.function(stream.arena(), Keyword::Repeat);
    return true;
}

bool isAreaCodePoint(u8 c)
{
    return c >= 0x80 || isAsciiAlpha(static_cast<char>(c)) || isAsciiDigit(static_cast<char>(c)) || c == '-' || c == '_';
}

}

bool consumeAlignment(ValueStream& stream, PropertyId property, Value& value)
{
    Keyword keyword = peekKeyword(stream);
    bool isJustify = property == PropertyId::JustifyContent || property == PropertyId::JustifyItems || property == PropertyId::JustifySelf;
    switch (property) {
    case PropertyId::JustifyContent:
    case PropertyId::AlignContent:
        if (keyword == Keyword::Normal || isDistribution(keyword)) {
            stream.next();
            value = Value::keyword(keyword);
            return true;
        }
        if (!isJustify && consumeBaselinePosition(stream, value))
            return true;
        return consumePositional(stream, false, isJustify, value);
    case PropertyId::AlignItems:
    case PropertyId::JustifyItems:
    case PropertyId::AlignSelf:
    case PropertyId::JustifySelf: {
        bool self = property == PropertyId::AlignSelf || property == PropertyId::JustifySelf;
        if (keyword == Keyword::Normal || keyword == Keyword::Stretch || (self && keyword == Keyword::Auto)) {
            stream.next();
            value = Value::keyword(keyword);
            return true;
        }
        if (property == PropertyId::JustifyItems) {
            u32 saved = stream.mark();
            if (takeKeyword(stream, Keyword::Legacy)) {
                Keyword side = peekKeyword(stream);
                if (side == Keyword::Left || side == Keyword::Right || side == Keyword::Center) {
                    stream.next();
                    value = makePair(stream.arena(), Value::keyword(Keyword::Legacy), Value::keyword(side));
                } else {
                    value = Value::keyword(Keyword::Legacy);
                }
                return true;
            }
            Keyword side = peekKeyword(stream);
            if (side == Keyword::Left || side == Keyword::Right || side == Keyword::Center) {
                stream.next();
                if (takeKeyword(stream, Keyword::Legacy)) {
                    value = makePair(stream.arena(), Value::keyword(Keyword::Legacy), Value::keyword(side));
                    return true;
                }
                stream.reset(saved);
            }
        }
        if (consumeBaselinePosition(stream, value))
            return true;
        return consumePositional(stream, true, isJustify, value);
    }
    default:
        return false;
    }
}

bool consumeTrackList(ValueStream& stream, Value& value)
{
    Keyword keyword = peekKeyword(stream);
    if (keyword == Keyword::None) {
        stream.next();
        value = Value::keyword(keyword);
        return true;
    }
    ValueBuilder<512> items;
    TrackListState state;
    if (keyword == Keyword::Masonry)
        return false;
    if (keyword == Keyword::Subgrid) {
        stream.next();
        items.add(Value::keyword(keyword));
        while (true) {
            Value item;
            if (!consumeLineNamesInternal(stream, item) && !consumeRepeat(stream, true, state, item))
                break;
            if (!items.add(item))
                return false;
        }
        value = items.count() == 1 ? items[0] : items.list(stream.arena(), ListSeparator::Space);
        return true;
    }
    u32 tracks = 0;
    bool previousNames = false;
    while (true) {
        Value item;
        if (consumeLineNamesInternal(stream, item)) {
            if (previousNames || !items.add(item))
                return false;
            previousNames = true;
            continue;
        }
        previousNames = false;
        if (consumeRepeat(stream, false, state, item)) {
            if (!items.add(item))
                return false;
            ++tracks;
            continue;
        }
        bool fixed = false;
        if (consumeTrackSizeInternal(stream, item, fixed)) {
            if (!items.add(item))
                return false;
            state.allFixed = state.allFixed && fixed;
            ++tracks;
            continue;
        }
        break;
    }
    if (tracks == 0)
        return false;
    if (state.hasAutoRepeat && !state.allFixed)
        return false;
    value = items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeTrackSizes(ValueStream& stream, Value& value)
{
    ValueBuilder<128> items;
    while (true) {
        Value item;
        bool fixed = false;
        if (!consumeTrackSizeInternal(stream, item, fixed))
            break;
        if (!items.add(item))
            return false;
    }
    if (items.count() == 0)
        return false;
    value = items.count() == 1 ? items[0] : items.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool validateGridAreas(const StringView* rows, u32 rowTotal, u32* columnCount)
{
    struct Cell {
        const char* name;
        u32 length;
    };
    Vector<Cell, Pool::Style> cells;
    u32 columns = 0;
    for (u32 row = 0; row < rowTotal; ++row) {
        StringView text = rows[row];
        u32 count = 0;
        usize index = 0;
        while (index < text.length()) {
            u8 c = static_cast<u8>(text[index]);
            if (isAsciiWhitespace(static_cast<char>(c))) {
                ++index;
                continue;
            }
            usize start = index;
            if (c == '.') {
                while (index < text.length() && text[index] == '.')
                    ++index;
                cells.push(Cell { nullptr, 0 });
            } else if (isAreaCodePoint(c)) {
                while (index < text.length() && isAreaCodePoint(static_cast<u8>(text[index])))
                    ++index;
                cells.push(Cell { text.data() + start, static_cast<u32>(index - start) });
            } else {
                return false;
            }
            ++count;
        }
        if (count == 0 || (columns && count != columns))
            return false;
        columns = count;
    }
    if (rowTotal == 0)
        return false;
    usize total = cells.size();
    Vector<u8, Pool::Style> visited;
    visited.resize(total);
    memset(visited.data(), 0, total);
    for (usize cell = 0; cell < total; ++cell) {
        if (!cells[cell].name || visited[cell])
            continue;
        StringView name(cells[cell].name, cells[cell].length);
        u32 top = static_cast<u32>(cell / columns);
        u32 left = static_cast<u32>(cell % columns);
        u32 right = left;
        while (right + 1 < columns) {
            const Cell& next = cells[top * columns + right + 1];
            if (!next.name || StringView(next.name, next.length) != name)
                break;
            ++right;
        }
        u32 bottom = top;
        while (bottom + 1 < rowTotal) {
            const Cell& next = cells[(bottom + 1) * columns + left];
            if (!next.name || StringView(next.name, next.length) != name)
                break;
            ++bottom;
        }
        u32 area = 0;
        for (u32 row = top; row <= bottom; ++row) {
            for (u32 column = left; column <= right; ++column) {
                const Cell& inside = cells[row * columns + column];
                if (!inside.name || StringView(inside.name, inside.length) != name)
                    return false;
                visited[row * columns + column] = 1;
                ++area;
            }
        }
        u32 occurrences = 0;
        for (usize other = 0; other < total; ++other) {
            if (cells[other].name && StringView(cells[other].name, cells[other].length) == name)
                ++occurrences;
        }
        if (occurrences != area)
            return false;
    }
    if (columnCount)
        *columnCount = columns;
    return true;
}

bool consumeGridAreas(ValueStream& stream, Value& value)
{
    if (takeKeyword(stream, Keyword::None)) {
        value = Value::keyword(Keyword::None);
        return true;
    }
    ValueBuilder<256> rows;
    StringView texts[256];
    while (stream.peek().type == TokenType::String) {
        if (rows.count() == 256)
            return false;
        const Token& token = stream.next();
        texts[rows.count()] = token.value;
        rows.add(makeText(stream.arena(), ValueKind::String, token.value));
    }
    if (!validateGridAreas(texts, rows.count(), nullptr))
        return false;
    value = rows.list(stream.arena(), ListSeparator::Space);
    return true;
}

bool consumeLineNamesValue(ValueStream& stream, Value& value)
{
    return consumeLineNamesInternal(stream, value);
}

bool consumeTrackSizeValue(ValueStream& stream, Value& value, bool& fixed)
{
    return consumeTrackSizeInternal(stream, value, fixed);
}

bool consumeGridLine(ValueStream& stream, Value& value)
{
    if (takeKeyword(stream, Keyword::Auto)) {
        value = Value::keyword(Keyword::Auto);
        return true;
    }
    Value number;
    Value name;
    bool hasSpan = false;
    bool hasNumber = false;
    bool hasName = false;
    bool literalNegative = false;
    u32 items = 0;
    u32 spanIndex = 0;
    for (u32 round = 0; round < 3; ++round) {
        if (!hasSpan && peekKeyword(stream) == Keyword::Span) {
            stream.next();
            hasSpan = true;
            spanIndex = items++;
            continue;
        }
        bool literal = stream.peek().type == TokenType::Number;
        if (!hasNumber && consumeInteger(stream, number)) {
            hasNumber = true;
            literalNegative = literal && number.kind == ValueKind::Integer && number.integer < 0;
            if (literal && number.kind == ValueKind::Integer && number.integer == 0)
                return false;
            ++items;
            continue;
        }
        Keyword keyword = peekKeyword(stream);
        if (!hasName && keyword != Keyword::Span && keyword != Keyword::Auto && consumeCustomIdent(stream, name)) {
            hasName = true;
            ++items;
            continue;
        }
        break;
    }
    if (!hasNumber && !hasName)
        return false;
    if (hasSpan && (literalNegative || (spanIndex != 0 && spanIndex != items - 1)))
        return false;
    if (!hasSpan && !hasNumber && hasName) {
        value = name;
        return true;
    }
    Value parts[3] = { hasSpan ? Value::keyword(Keyword::Span) : Value(), hasNumber ? number : Value(), hasName ? name : Value() };
    value = makeList(stream.arena(), parts, 3, ListSeparator::Space);
    return true;
}

}
