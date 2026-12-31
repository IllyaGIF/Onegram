#include "css/property_parser.h"

namespace mh::css {

namespace {

Value noTime()
{
    Value value = Value::dimension(0, Unit::Ms);
    value.detail = 1;
    return value;
}

Value initialKeyword()
{
    Value value = Value::keyword(Keyword::Initial);
    value.count = 2;
    return value;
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

const PropertyId* members(PropertyId shorthand, u32& count)
{
    const ShorthandInfo& info = shorthandInfo(shorthand);
    count = info.longhandCount;
    return kShorthandLonghands + info.longhandOffset;
}

bool consumeUnordered(ValueStream& stream, const PropertyId* ids, u32 count, Value* values, bool* found)
{
    u32 consumed = 0;
    while (true) {
        bool progress = false;
        for (u32 index = 0; index < count; ++index) {
            if (found[index])
                continue;
            if (parseLonghand(ids[index], stream, values[index])) {
                found[index] = true;
                progress = true;
                ++consumed;
                break;
            }
        }
        if (!progress)
            break;
    }
    return consumed > 0;
}

void addAll(PropertySink& sink, const PropertyId* ids, const Value* values, const bool* found, u32 count)
{
    for (u32 index = 0; index < count; ++index)
        sink.add(ids[index], found[index] ? values[index] : initialKeyword(), 0);
}

bool parseBoxSides(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value values[4];
    u32 count = 0;
    while (count < 4 && parseLonghand(ids[count], stream, values[count]))
        ++count;
    if (count == 0)
        return false;
    Value top = values[0];
    Value right = count > 1 ? values[1] : top;
    Value bottom = count > 2 ? values[2] : top;
    Value left = count > 3 ? values[3] : right;
    sink.add(ids[0], top, 0);
    sink.add(ids[1], right, 0);
    sink.add(ids[2], bottom, 0);
    sink.add(ids[3], left, 0);
    return true;
}

bool parsePair(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value first;
    if (!parseLonghand(ids[0], stream, first))
        return false;
    Value second;
    if (!parseLonghand(ids[1], stream, second))
        second = first;
    sink.add(ids[0], first, 0);
    sink.add(ids[1], second, 0);
    return true;
}

bool parseLineShorthand(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value values[3];
    bool found[3] = { false, false, false };
    if (!consumeUnordered(stream, ids, 3, values, found))
        return false;
    addAll(sink, ids, values, found, 3);
    return true;
}

bool parseBorderAll(ValueStream& stream, PropertyId shorthand, PropertySink& sink)
{
    u32 count;
    const PropertyId* ids = members(shorthand, count);
    PropertyId probe[3] = { ids[0], ids[4], ids[8] };
    Value values[3];
    bool found[3] = { false, false, false };
    if (!consumeUnordered(stream, probe, 3, values, found))
        return false;
    for (u32 group = 0; group < 3; ++group) {
        for (u32 side = 0; side < 4; ++side)
            sink.add(ids[group * 4 + side], found[group] ? values[group] : initialKeyword(), 0);
    }
    for (u32 index = 12; index < count; ++index)
        sink.add(ids[index], initialKeyword(), 0);
    return true;
}

bool parseBorderLogicalAxis(ValueStream& stream, PropertyId shorthand, PropertySink& sink)
{
    u32 count;
    const PropertyId* ids = members(shorthand, count);
    PropertyId probe[3] = { ids[0], ids[2], ids[4] };
    Value values[3];
    bool found[3] = { false, false, false };
    if (!consumeUnordered(stream, probe, 3, values, found))
        return false;
    for (u32 group = 0; group < 3; ++group) {
        sink.add(ids[group * 2], found[group] ? values[group] : initialKeyword(), 0);
        sink.add(ids[group * 2 + 1], found[group] ? values[group] : initialKeyword(), 0);
    }
    return true;
}

bool parseBorderRadius(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value horizontal[4];
    Value vertical[4];
    u32 horizontalCount = 0;
    u32 verticalCount = 0;
    while (horizontalCount < 4 && consumeLengthPercentage(stream, horizontal[horizontalCount], NumberRange::NonNegative))
        ++horizontalCount;
    if (horizontalCount == 0)
        return false;
    if (stream.consumeDelim('/')) {
        while (verticalCount < 4 && consumeLengthPercentage(stream, vertical[verticalCount], NumberRange::NonNegative))
            ++verticalCount;
        if (verticalCount == 0)
            return false;
    } else {
        for (u32 index = 0; index < horizontalCount; ++index)
            vertical[index] = horizontal[index];
        verticalCount = horizontalCount;
    }
    auto expand = [](Value* values, u32 count) {
        if (count < 2)
            values[1] = values[0];
        if (count < 3)
            values[2] = values[0];
        if (count < 4)
            values[3] = values[1];
    };
    expand(horizontal, horizontalCount);
    expand(vertical, verticalCount);
    for (u32 index = 0; index < 4; ++index)
        sink.add(ids[index], makePair(stream.arena(), horizontal[index], vertical[index]), 0);
    return true;
}

bool parseBorderImage(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value values[5];
    bool found[5] = { false, false, false, false, false };
    bool progress = true;
    while (progress) {
        progress = false;
        if (!found[0] && parseLonghand(ids[0], stream, values[0])) {
            found[0] = progress = true;
            continue;
        }
        if (!found[1] && parseLonghand(ids[1], stream, values[1])) {
            found[1] = progress = true;
            if (stream.consumeDelim('/')) {
                bool hasWidth = parseLonghand(ids[2], stream, values[2]);
                found[2] = hasWidth;
                if (stream.consumeDelim('/')) {
                    if (!parseLonghand(ids[3], stream, values[3]))
                        return false;
                    found[3] = true;
                } else if (!hasWidth) {
                    return false;
                }
            }
            continue;
        }
        if (!found[4] && parseLonghand(ids[4], stream, values[4])) {
            found[4] = progress = true;
            continue;
        }
    }
    if (!found[0] && !found[1] && !found[4])
        return false;
    addAll(sink, ids, values, found, 5);
    return true;
}

struct LayerDefaults {
    Value image;
    Value positionX;
    Value positionY;
    Value size;
    Value repeat;
    Value attachment;
    Value origin;
    Value clip;
    Value composite;
    Value mode;
};

bool parseLayers(ValueStream& stream, bool mask, const PropertyId* ids, PropertySink& sink)
{
    constexpr u32 kMaxLayers = 64;
    ValueBuilder<kMaxLayers> images;
    ValueBuilder<kMaxLayers> positionsX;
    ValueBuilder<kMaxLayers> positionsY;
    ValueBuilder<kMaxLayers> sizes;
    ValueBuilder<kMaxLayers> repeats;
    ValueBuilder<kMaxLayers> attachments;
    ValueBuilder<kMaxLayers> origins;
    ValueBuilder<kMaxLayers> clips;
    ValueBuilder<kMaxLayers> composites;
    ValueBuilder<kMaxLayers> modes;
    Value color;
    bool hasColor = false;
    Arena& arena = stream.arena();
    Value autoPair = makePair(arena, Value::keyword(Keyword::Auto), Value::keyword(Keyword::Auto));
    Value repeatPair = makePair(arena, Value::keyword(Keyword::Repeat), Value::keyword(Keyword::Repeat));
    do {
        if (hasColor)
            return false;
        Value image = Value::keyword(Keyword::None);
        Value x = Value::dimension(0, Unit::Percent);
        Value y = Value::dimension(0, Unit::Percent);
        Value size = autoPair;
        Value repeat = repeatPair;
        Value attachment = Value::keyword(Keyword::Scroll);
        Value origin = Value::keyword(mask ? Keyword::BorderBox : Keyword::PaddingBox);
        Value clip = Value::keyword(Keyword::BorderBox);
        Value composite = Value::keyword(Keyword::Add);
        Value mode = Value::keyword(Keyword::MatchSource);
        bool hasImage = false;
        bool hasPosition = false;
        bool hasRepeat = false;
        bool hasAttachment = false;
        bool hasComposite = false;
        bool hasMode = false;
        u32 boxes = 0;
        bool noClip = false;
        bool any = false;
        while (true) {
            Value item;
            if (!hasImage && (takeKeyword(stream, Keyword::None) || consumeImage(stream, item))) {
                if (item.kind != ValueKind::Empty)
                    image = item;
                hasImage = true;
                any = true;
                continue;
            }
            if (!hasPosition && consumePosition(stream, x, y, !mask)) {
                hasPosition = true;
                any = true;
                if (stream.consumeDelim('/')) {
                    if (!consumeBackgroundSizeItem(stream, size))
                        return false;
                }
                continue;
            }
            if (!hasRepeat && consumeRepeatStyle(stream, item)) {
                repeat = item;
                hasRepeat = true;
                any = true;
                continue;
            }
            Keyword keyword = peekKeyword(stream);
            if (!mask && !hasAttachment && (keyword == Keyword::Scroll || keyword == Keyword::Fixed || keyword == Keyword::Local)) {
                stream.next();
                attachment = Value::keyword(keyword);
                hasAttachment = true;
                any = true;
                continue;
            }
            bool box = keyword == Keyword::BorderBox || keyword == Keyword::PaddingBox || keyword == Keyword::ContentBox;
            if (mask)
                box = box || keyword == Keyword::FillBox || keyword == Keyword::StrokeBox || keyword == Keyword::ViewBox;
            if (mask && keyword == Keyword::NoClip && !noClip && boxes < 2) {
                stream.next();
                clip = Value::keyword(keyword);
                noClip = true;
                any = true;
                continue;
            }
            if (box && noClip && boxes == 0) {
                stream.next();
                origin = Value::keyword(keyword);
                boxes = 2;
                any = true;
                continue;
            }
            if (boxes < 2 && !noClip && (box || (boxes == 1 && !mask && keyword == Keyword::Text))) {
                stream.next();
                if (boxes == 0) {
                    origin = Value::keyword(keyword);
                    clip = Value::keyword(keyword);
                } else {
                    clip = Value::keyword(keyword);
                }
                ++boxes;
                any = true;
                continue;
            }
            if (!mask && boxes == 0 && keyword == Keyword::Text) {
                stream.next();
                clip = Value::keyword(keyword);
                boxes = 2;
                any = true;
                continue;
            }
            if (mask && !hasComposite && (keyword == Keyword::Add || keyword == Keyword::Subtract || keyword == Keyword::Intersect || keyword == Keyword::Exclude)) {
                stream.next();
                composite = Value::keyword(keyword);
                hasComposite = true;
                any = true;
                continue;
            }
            if (mask && !hasMode && (keyword == Keyword::Alpha || keyword == Keyword::Luminance || keyword == Keyword::MatchSource)) {
                stream.next();
                mode = Value::keyword(keyword);
                hasMode = true;
                any = true;
                continue;
            }
            if (!mask && !hasColor && consumeColor(stream, color)) {
                hasColor = true;
                any = true;
                continue;
            }
            break;
        }
        if (!any)
            return false;
        if (!images.add(image) || !positionsX.add(x) || !positionsY.add(y) || !sizes.add(size) || !repeats.add(repeat) || !attachments.add(attachment) || !origins.add(origin) || !clips.add(clip) || !composites.add(composite) || !modes.add(mode))
            return false;
    } while (stream.consumeComma());
    if (!mask) {
        sink.add(ids[0], images.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[1], positionsX.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[2], positionsY.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[3], sizes.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[4], repeats.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[5], attachments.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[6], origins.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[7], clips.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[8], hasColor ? color : initialKeyword(), 0);
    } else {
        sink.add(ids[0], images.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[1], positionsX.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[2], positionsY.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[3], sizes.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[4], repeats.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[5], origins.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[6], clips.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[7], composites.list(arena, ListSeparator::Comma), 0);
        sink.add(ids[8], modes.list(arena, ListSeparator::Comma), 0);
    }
    return true;
}

bool parsePositionShorthand(ValueStream& stream, bool allowThree, const PropertyId* ids, PropertySink& sink)
{
    ValueBuilder<64> xs;
    ValueBuilder<64> ys;
    do {
        Value x;
        Value y;
        if (!consumePosition(stream, x, y, allowThree) || !xs.add(x) || !ys.add(y))
            return false;
    } while (stream.consumeComma());
    sink.add(ids[0], xs.list(stream.arena(), ListSeparator::Comma), 0);
    sink.add(ids[1], ys.list(stream.arena(), ListSeparator::Comma), 0);
    return true;
}

bool isSystemFont(Keyword keyword)
{
    return keyword == Keyword::Caption || keyword == Keyword::Icon || keyword == Keyword::Menu || keyword == Keyword::MessageBox || keyword == Keyword::SmallCaption || keyword == Keyword::StatusBar;
}

bool parseFont(ValueStream& stream, const PropertyId* ids, u32 count, PropertySink& sink)
{
    Keyword system = peekKeyword(stream);
    if (isSystemFont(system)) {
        stream.next();
        Value family = Value::keyword(Keyword::SystemUi);
        for (u32 index = 0; index < count; ++index) {
            Value value = initialKeyword();
            if (ids[index] == PropertyId::FontSize)
                value = Value::dimension(13, Unit::Px);
            else if (ids[index] == PropertyId::FontFamily)
                value = makeList(stream.arena(), &family, 1, ListSeparator::Comma);
            sink.add(ids[index], value, 0);
        }
        return true;
    }
    Value style = initialKeyword();
    Value caps = initialKeyword();
    Value weight = initialKeyword();
    Value stretch = initialKeyword();
    bool hasStyle = false;
    bool hasCaps = false;
    bool hasWeight = false;
    bool hasStretch = false;
    u32 normals = 0;
    for (u32 round = 0; round < 4; ++round) {
        if (takeKeyword(stream, Keyword::Normal)) {
            ++normals;
            continue;
        }
        if (!hasStyle && consumeFontStyle(stream, style)) {
            hasStyle = true;
            continue;
        }
        if (!hasCaps && takeKeyword(stream, Keyword::SmallCaps)) {
            caps = Value::keyword(Keyword::SmallCaps);
            hasCaps = true;
            continue;
        }
        if (!hasWeight && consumeFontWeight(stream, weight)) {
            hasWeight = true;
            continue;
        }
        if (!hasStretch && consumeFontStretch(stream, stretch, true)) {
            hasStretch = true;
            continue;
        }
        break;
    }
    if (normals + hasStyle + hasCaps + hasWeight + hasStretch > 4)
        return false;
    Value size;
    if (!consumeFontSize(stream, size, false))
        return false;
    Value lineHeight = initialKeyword();
    if (stream.consumeDelim('/')) {
        if (!consumeLineHeight(stream, lineHeight, false))
            return false;
    }
    Value family;
    if (!consumeFamilyList(stream, family))
        return false;
    for (u32 index = 0; index < count; ++index) {
        Value value = initialKeyword();
        switch (ids[index]) {
        case PropertyId::FontStyle:
            value = style;
            break;
        case PropertyId::FontVariantCaps:
            value = caps;
            break;
        case PropertyId::FontWeight:
            value = weight;
            break;
        case PropertyId::FontStretch:
            value = stretch;
            break;
        case PropertyId::FontSize:
            value = size;
            break;
        case PropertyId::LineHeight:
            value = lineHeight;
            break;
        case PropertyId::FontFamily:
            value = family;
            break;
        default:
            break;
        }
        sink.add(ids[index], value, 0);
    }
    return true;
}

bool parseFontVariant(ValueStream& stream, const PropertyId* ids, u32 count, PropertySink& sink)
{
    Keyword first = peekKeyword(stream);
    if (first == Keyword::Normal || first == Keyword::None) {
        stream.next();
        for (u32 index = 0; index < count; ++index) {
            Value value = initialKeyword();
            if (first == Keyword::None && ids[index] == PropertyId::FontVariantLigatures)
                value = Value::keyword(Keyword::None);
            sink.add(ids[index], value, 0);
        }
        return true;
    }
    Keyword numeric[8];
    Keyword ligatures[8];
    Keyword eastAsian[8];
    u32 numericCount = 0;
    u32 ligatureCount = 0;
    u32 eastAsianCount = 0;
    Value caps = initialKeyword();
    Value alternates = initialKeyword();
    Value position = initialKeyword();
    Value emoji = initialKeyword();
    bool hasCaps = false;
    bool hasAlternates = false;
    bool hasPosition = false;
    bool hasEmoji = false;
    bool any = false;
    while (true) {
        Value item;
        Keyword next = peekKeyword(stream);
        if (next == Keyword::Normal || next == Keyword::None)
            return false;
        if (!hasCaps && consumeKeywordFrom(stream, PropertyId::FontVariantCaps, item)) {
            caps = item;
            hasCaps = true;
        } else if (numericCount < 8 && consumeKeywordFrom(stream, PropertyId::FontVariantNumeric, item)) {
            numeric[numericCount++] = item.keywordValue();
        } else if (ligatureCount < 8 && consumeKeywordFrom(stream, PropertyId::FontVariantLigatures, item)) {
            ligatures[ligatureCount++] = item.keywordValue();
        } else if (eastAsianCount < 8 && consumeKeywordFrom(stream, PropertyId::FontVariantEastAsian, item)) {
            eastAsian[eastAsianCount++] = item.keywordValue();
        } else if (!hasAlternates && parseLonghand(PropertyId::FontVariantAlternates, stream, item)) {
            alternates = item;
            hasAlternates = true;
        } else if (!hasPosition && consumeKeywordFrom(stream, PropertyId::FontVariantPosition, item)) {
            position = item;
            hasPosition = true;
        } else if (!hasEmoji && consumeKeywordFrom(stream, PropertyId::FontVariantEmoji, item)) {
            emoji = item;
            hasEmoji = true;
        } else {
            break;
        }
        any = true;
    }
    if (!any)
        return false;
    if ((numericCount && !keywordSetValid(PropertyId::FontVariantNumeric, numeric, numericCount)) || (ligatureCount && !keywordSetValid(PropertyId::FontVariantLigatures, ligatures, ligatureCount)) || (eastAsianCount && !keywordSetValid(PropertyId::FontVariantEastAsian, eastAsian, eastAsianCount)))
        return false;
    for (u32 index = 0; index < count; ++index) {
        Value value = initialKeyword();
        switch (ids[index]) {
        case PropertyId::FontVariantCaps:
            value = caps;
            break;
        case PropertyId::FontVariantNumeric:
            if (numericCount)
                value = keywordSetValue(stream.arena(), numeric, numericCount);
            break;
        case PropertyId::FontVariantLigatures:
            if (ligatureCount)
                value = keywordSetValue(stream.arena(), ligatures, ligatureCount);
            break;
        case PropertyId::FontVariantEastAsian:
            if (eastAsianCount)
                value = keywordSetValue(stream.arena(), eastAsian, eastAsianCount);
            break;
        case PropertyId::FontVariantAlternates:
            value = alternates;
            break;
        case PropertyId::FontVariantPosition:
            value = position;
            break;
        case PropertyId::FontVariantEmoji:
            value = emoji;
            break;
        default:
            break;
        }
        sink.add(ids[index], value, 0);
    }
    return true;
}

bool parseFontSynthesis(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value none = Value::keyword(Keyword::None);
    Value automatic = Value::keyword(Keyword::Auto);
    bool weight = false;
    bool style = false;
    bool smallCaps = false;
    bool position = false;
    if (!takeKeyword(stream, Keyword::None)) {
        bool any = false;
        while (true) {
            const Token& token = stream.peek();
            if (!weight && token.isIdent("weight"))
                weight = true;
            else if (!style && token.isIdent("style"))
                style = true;
            else if (!smallCaps && token.isIdent("small-caps"))
                smallCaps = true;
            else if (!position && token.isIdent("position"))
                position = true;
            else
                break;
            stream.next();
            any = true;
        }
        if (!any)
            return false;
    }
    sink.add(ids[0], weight ? automatic : none, 0);
    sink.add(ids[1], style ? automatic : none, 0);
    sink.add(ids[2], smallCaps ? automatic : none, 0);
    sink.add(ids[3], position ? automatic : none, 0);
    return true;
}

bool parseWhiteSpace(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Keyword keyword = peekKeyword(stream);
    Keyword collapse = Keyword::Invalid;
    Keyword mode = Keyword::Invalid;
    switch (keyword) {
    case Keyword::Normal:
        collapse = Keyword::Collapse;
        mode = Keyword::Wrap;
        break;
    case Keyword::Pre:
        collapse = Keyword::Preserve;
        mode = Keyword::Nowrap;
        break;
    case Keyword::Nowrap:
        collapse = Keyword::Collapse;
        mode = Keyword::Nowrap;
        break;
    case Keyword::PreWrap:
        collapse = Keyword::Preserve;
        mode = Keyword::Wrap;
        break;
    case Keyword::PreLine:
        collapse = Keyword::PreserveBreaks;
        mode = Keyword::Wrap;
        break;
    default:
        break;
    }
    if (collapse != Keyword::Invalid) {
        stream.next();
        sink.add(ids[0], Value::keyword(collapse), 0);
        sink.add(ids[1], Value::keyword(mode), 0);
        return true;
    }
    Value values[2];
    bool found[2] = { false, false };
    if (!consumeUnordered(stream, ids, 2, values, found))
        return false;
    addAll(sink, ids, values, found, 2);
    return true;
}

bool parseFlex(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Keyword keyword = peekKeyword(stream);
    if (keyword == Keyword::None || keyword == Keyword::Auto) {
        stream.next();
        Value grow = Value::numberValue(keyword == Keyword::None ? 0 : 1);
        sink.add(ids[0], grow, 0);
        sink.add(ids[1], grow, 0);
        sink.add(ids[2], Value::keyword(Keyword::Auto), 0);
        return true;
    }
    Value grow;
    Value shrink = Value::numberValue(1);
    Value basis = Value::dimension(0, Unit::Percent);
    bool hasGrow = false;
    bool hasBasis = false;
    for (u32 round = 0; round < 2; ++round) {
        if (!hasGrow && consumeNumber(stream, grow, NumberRange::NonNegative)) {
            hasGrow = true;
            Value second;
            if (consumeNumber(stream, second, NumberRange::NonNegative))
                shrink = second;
            continue;
        }
        if (!hasBasis && parseLonghand(ids[2], stream, basis)) {
            hasBasis = true;
            continue;
        }
        break;
    }
    if (!hasGrow && !hasBasis)
        return false;
    sink.add(ids[0], hasGrow ? grow : Value::numberValue(1), 0);
    sink.add(ids[1], shrink, 0);
    sink.add(ids[2], basis, 0);
    return true;
}

bool isCustomIdentLine(const Value& value)
{
    return value.kind == ValueKind::CustomIdent;
}

bool parseGridLines(ValueStream& stream, const PropertyId* ids, u32 count, PropertySink& sink)
{
    Value lines[4];
    u32 parsed = 0;
    do {
        if (parsed == count || !consumeGridLine(stream, lines[parsed]))
            return false;
        ++parsed;
    } while (stream.consumeDelim('/'));
    if (count == 2) {
        if (parsed == 1)
            lines[1] = isCustomIdentLine(lines[0]) ? lines[0] : Value::keyword(Keyword::Auto);
    } else {
        if (parsed < 2)
            lines[1] = isCustomIdentLine(lines[0]) ? lines[0] : Value::keyword(Keyword::Auto);
        if (parsed < 3)
            lines[2] = isCustomIdentLine(lines[0]) ? lines[0] : Value::keyword(Keyword::Auto);
        if (parsed < 4)
            lines[3] = isCustomIdentLine(lines[1]) ? lines[1] : Value::keyword(Keyword::Auto);
    }
    for (u32 index = 0; index < count; ++index)
        sink.add(ids[index], lines[index], 0);
    return true;
}

bool parsePlace(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value first;
    if (!consumeAlignment(stream, ids[0], first))
        return false;
    Value second;
    if (!consumeAlignment(stream, ids[1], second)) {
        bool baseline = first.isKeyword(Keyword::Baseline) || (first.kind == ValueKind::List && first.count == 2 && first.items()[1].isKeyword(Keyword::Baseline));
        second = ids[0] == PropertyId::AlignContent && baseline ? Value::keyword(Keyword::Start) : first;
    }
    sink.add(ids[0], first, 0);
    sink.add(ids[1], second, 0);
    return true;
}

bool parseColumns(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value width = Value::keyword(Keyword::Auto);
    Value count = Value::keyword(Keyword::Auto);
    bool hasWidth = false;
    bool hasCount = false;
    u32 autos = 0;
    for (u32 round = 0; round < 2; ++round) {
        if (takeKeyword(stream, Keyword::Auto)) {
            ++autos;
            continue;
        }
        Value item;
        if (!hasWidth && parseLonghand(ids[0], stream, item)) {
            width = item;
            hasWidth = true;
            continue;
        }
        if (!hasCount && consumeInteger(stream, item, 1)) {
            count = item;
            hasCount = true;
            continue;
        }
        break;
    }
    if (!autos && !hasWidth && !hasCount)
        return false;
    sink.add(ids[0], width, 0);
    sink.add(ids[1], count, 0);
    return true;
}

bool parseContainer(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value name;
    if (!parseLonghand(ids[0], stream, name))
        return false;
    Value type = initialKeyword();
    if (stream.consumeDelim('/') && !parseLonghand(ids[1], stream, type))
        return false;
    sink.add(ids[0], name, 0);
    sink.add(ids[1], type, 0);
    return true;
}

bool parseListStyle(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value position = initialKeyword();
    Value image;
    Value type;
    bool hasPosition = false;
    bool hasImage = false;
    bool hasType = false;
    u32 nones = 0;
    while (true) {
        if (takeKeyword(stream, Keyword::None)) {
            ++nones;
            continue;
        }
        Value item;
        if (!hasPosition && parseLonghand(ids[0], stream, item)) {
            position = item;
            hasPosition = true;
            continue;
        }
        if (!hasImage && consumeImage(stream, item)) {
            image = item;
            hasImage = true;
            continue;
        }
        if (const Keyword repeated = peekKeyword(stream); repeated == Keyword::Inside || repeated == Keyword::Outside)
            return false;
        if (!hasType && parseLonghand(ids[2], stream, item)) {
            type = item;
            hasType = true;
            continue;
        }
        break;
    }
    if (!hasPosition && !hasImage && !hasType && !nones)
        return false;
    u32 slots = (hasImage ? 0 : 1) + (hasType ? 0 : 1);
    if (nones > slots)
        return false;
    Value none = Value::keyword(Keyword::None);
    if (nones) {
        if (!hasImage)
            image = none;
        if (!hasType && (nones == 2 || hasImage || !hasType))
            type = none;
        hasImage = hasType = true;
    }
    sink.add(ids[0], position, 0);
    sink.add(ids[1], hasImage ? image : initialKeyword(), 0);
    sink.add(ids[2], hasType ? type : initialKeyword(), 0);
    return true;
}

bool parseTransition(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    constexpr u32 kMax = 64;
    ValueBuilder<kMax> properties;
    ValueBuilder<kMax> durations;
    ValueBuilder<kMax> easings;
    ValueBuilder<kMax> delays;
    ValueBuilder<kMax> behaviors;
    u32 items = 0;
    bool sawNone = false;
    do {
        Value property = Value::keyword(Keyword::All);
        Value duration = noTime();
        Value easing = Value::keyword(Keyword::Ease);
        Value delay = noTime();
        Value behavior = Value::keyword(Keyword::Normal);
        bool hasProperty = false;
        bool hasDuration = false;
        bool hasEasing = false;
        bool hasDelay = false;
        bool hasBehavior = false;
        bool any = false;
        while (true) {
            Value item;
            if (!hasDuration && consumeTimeValue(stream, item, true)) {
                duration = item;
                hasDuration = true;
            } else if (hasDuration && !hasDelay && consumeTimeValue(stream, item, false)) {
                delay = item;
                hasDelay = true;
            } else if (!hasEasing && consumeEasing(stream, item)) {
                easing = item;
                hasEasing = true;
            } else if (!hasBehavior && (peekKeyword(stream) == Keyword::Normal || peekKeyword(stream) == Keyword::AllowDiscrete)) {
                behavior = Value::keyword(peekKeyword(stream));
                stream.next();
                hasBehavior = true;
            } else if (!hasProperty && stream.peek().type == TokenType::Ident) {
                const Token& token = stream.peek();
                Keyword keyword = lookupKeyword(token.value);
                if (keyword == Keyword::None) {
                    sawNone = true;
                    property = Value::keyword(Keyword::None);
                    stream.next();
                } else if (keyword == Keyword::All) {
                    stream.next();
                } else if (keyword == Keyword::Initial || keyword == Keyword::Inherit || keyword == Keyword::Unset || keyword == Keyword::Default || keyword == Keyword::Revert || keyword == Keyword::RevertLayer) {
                    return false;
                } else {
                    PropertyId target = lookupProperty(token.value);
                    stream.next();
                    property = target != PropertyId::Invalid ? Value::integerValue(static_cast<i32>(target)) : makeText(stream.arena(), ValueKind::CustomIdent, token.value);
                }
                hasProperty = true;
            } else {
                break;
            }
            any = true;
        }
        if (!any)
            return false;
        ++items;
        if (!properties.add(property) || !durations.add(duration) || !easings.add(easing) || !delays.add(delay) || !behaviors.add(behavior))
            return false;
    } while (stream.consumeComma());
    if (sawNone && items > 1)
        return false;
    Arena& arena = stream.arena();
    sink.add(ids[0], properties.list(arena, ListSeparator::Comma), 0);
    sink.add(ids[1], durations.list(arena, ListSeparator::Comma), 0);
    sink.add(ids[2], easings.list(arena, ListSeparator::Comma), 0);
    sink.add(ids[3], delays.list(arena, ListSeparator::Comma), 0);
    sink.add(ids[4], behaviors.list(arena, ListSeparator::Comma), 0);
    return true;
}

bool parseAnimation(ValueStream& stream, const PropertyId* ids, u32 count, PropertySink& sink)
{
    constexpr u32 kMax = 64;
    ValueBuilder<kMax> lists[8];
    do {
        Value values[8] = {
            noTime(),
            Value::keyword(Keyword::Ease),
            noTime(),
            Value::numberValue(1),
            Value::keyword(Keyword::Normal),
            Value::keyword(Keyword::None),
            Value::keyword(Keyword::Running),
            Value::keyword(Keyword::None),
        };
        bool found[8] = { false, false, false, false, false, false, false, false };
        bool any = false;
        while (true) {
            Value item;
            Keyword keyword = peekKeyword(stream);
            if (!found[0] && consumeTimeValue(stream, item, true)) {
                values[0] = item;
                found[0] = true;
            } else if (found[0] && !found[2] && consumeTimeValue(stream, item, false)) {
                values[2] = item;
                found[2] = true;
            } else if (!found[1] && consumeEasing(stream, item)) {
                values[1] = item;
                found[1] = true;
            } else if (!found[3] && (keyword == Keyword::Infinite || stream.peek().type == TokenType::Number || stream.peek().isFunction("calc"))) {
                if (keyword == Keyword::Infinite) {
                    stream.next();
                    values[3] = Value::keyword(Keyword::Infinite);
                } else if (!consumeNumber(stream, values[3], NumberRange::NonNegative)) {
                    return false;
                }
                found[3] = true;
            } else if (!found[4] && (keyword == Keyword::Normal || keyword == Keyword::Reverse || keyword == Keyword::Alternate || keyword == Keyword::AlternateReverse)) {
                stream.next();
                values[4] = Value::keyword(keyword);
                found[4] = true;
            } else if (!found[5] && (keyword == Keyword::None || keyword == Keyword::Forwards || keyword == Keyword::Backwards || keyword == Keyword::Both)) {
                stream.next();
                values[5] = Value::keyword(keyword);
                found[5] = true;
            } else if (!found[6] && (keyword == Keyword::Running || keyword == Keyword::Paused)) {
                stream.next();
                values[6] = Value::keyword(keyword);
                found[6] = true;
            } else if (!found[7] && keyword == Keyword::None) {
                stream.next();
                values[7] = Value::keyword(Keyword::None);
                found[7] = true;
            } else if (!found[7] && (consumeString(stream, item) || consumeCustomIdent(stream, item))) {
                values[7] = item;
                found[7] = true;
            } else {
                break;
            }
            any = true;
        }
        if (!any)
            return false;
        for (u32 index = 0; index < 8; ++index) {
            if (!lists[index].add(values[index]))
                return false;
        }
    } while (stream.consumeComma());
    for (u32 index = 0; index < count; ++index) {
        if (index < 8)
            sink.add(ids[index], lists[index].list(stream.arena(), ListSeparator::Comma), 0);
        else
            sink.add(ids[index], initialKeyword(), 0);
    }
    return true;
}

bool parseAnimationRange(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    ValueBuilder<64> starts;
    ValueBuilder<64> ends;
    do {
        Value start;
        if (!consumeAnimationRange(stream, start))
            return false;
        Value end;
        if (!consumeAnimationRange(stream, end)) {
            if (start.kind == ValueKind::Keyword && !start.isKeyword(Keyword::Normal))
                end = start;
            else if (start.kind == ValueKind::List && start.count == 2)
                end = start.items()[0];
            else
                end = Value::keyword(Keyword::Normal);
        }
        if (!starts.add(start) || !ends.add(end))
            return false;
    } while (stream.consumeComma());
    sink.add(ids[0], starts.list(stream.arena(), ListSeparator::Comma), 0);
    sink.add(ids[1], ends.list(stream.arena(), ListSeparator::Comma), 0);
    return true;
}

bool parseTimeline(ValueStream& stream, bool view, const PropertyId* ids, PropertySink& sink)
{
    ValueBuilder<64> names;
    ValueBuilder<64> axes;
    ValueBuilder<64> insets;
    do {
        Value name;
        const Token& token = stream.peek();
        if (token.isIdent("none")) {
            stream.next();
            name = Value::keyword(Keyword::None);
        } else if (token.type == TokenType::Ident && token.value.startsWith("--") && token.value.length() > 2) {
            stream.next();
            name = makeText(stream.arena(), ValueKind::CustomIdent, token.value);
        } else {
            return false;
        }
        Value axis = Value::keyword(Keyword::Block);
        Value inset = Value::keyword(Keyword::Auto);
        bool hasAxis = false;
        bool hasInset = false;
        for (u32 round = 0; round < 2; ++round) {
            Keyword keyword = peekKeyword(stream);
            if (!hasAxis && (keyword == Keyword::Block || keyword == Keyword::Inline || keyword == Keyword::X || keyword == Keyword::Y)) {
                stream.next();
                axis = Value::keyword(keyword);
                hasAxis = true;
                continue;
            }
            Value item;
            if (view && !hasInset && (keyword == Keyword::Auto || stream.peek().type == TokenType::Dimension || stream.peek().type == TokenType::Percentage || stream.peek().type == TokenType::Number || stream.peek().type == TokenType::Function)) {
                Value first;
                if (keyword == Keyword::Auto) {
                    stream.next();
                    first = Value::keyword(Keyword::Auto);
                } else if (!consumeLengthPercentage(stream, first)) {
                    return false;
                }
                Value second;
                if (takeKeyword(stream, Keyword::Auto))
                    inset = makePair(stream.arena(), first, Value::keyword(Keyword::Auto));
                else if (consumeLengthPercentage(stream, second))
                    inset = makePair(stream.arena(), first, second);
                else
                    inset = first;
                hasInset = true;
                continue;
            }
            break;
        }
        if (!names.add(name) || !axes.add(axis) || !insets.add(inset))
            return false;
    } while (stream.consumeComma());
    sink.add(ids[0], names.list(stream.arena(), ListSeparator::Comma), 0);
    sink.add(ids[1], axes.list(stream.arena(), ListSeparator::Comma), 0);
    if (view)
        sink.add(ids[2], insets.list(stream.arena(), ListSeparator::Comma), 0);
    return true;
}

bool parseOffset(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value values[5] = { initialKeyword(), initialKeyword(), initialKeyword(), initialKeyword(), initialKeyword() };
    bool any = false;
    if (parseLonghand(ids[0], stream, values[0]))
        any = true;
    if (parseLonghand(ids[1], stream, values[1])) {
        any = true;
        bool hasDistance = false;
        bool hasRotate = false;
        for (u32 round = 0; round < 2; ++round) {
            if (!hasDistance && parseLonghand(ids[2], stream, values[2])) {
                hasDistance = true;
                continue;
            }
            if (!hasRotate && parseLonghand(ids[3], stream, values[3])) {
                hasRotate = true;
                continue;
            }
            break;
        }
    }
    if (!any)
        return false;
    if (stream.consumeDelim('/') && !parseLonghand(ids[4], stream, values[4]))
        return false;
    for (u32 index = 0; index < 5; ++index)
        sink.add(ids[index], values[index], 0);
    return true;
}

bool parseTextBox(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    if (takeKeyword(stream, Keyword::Normal)) {
        sink.add(ids[0], Value::keyword(Keyword::None), 0);
        sink.add(ids[1], Value::keyword(Keyword::Auto), 0);
        return true;
    }
    Value values[2];
    bool found[2] = { false, false };
    if (!consumeUnordered(stream, ids, 2, values, found))
        return false;
    if (!found[0])
        values[0] = Value::keyword(Keyword::TrimBoth);
    found[0] = true;
    addAll(sink, ids, values, found, 2);
    return true;
}

bool parsePositionTry(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value order = initialKeyword();
    Value parsedOrder;
    if (parseLonghand(ids[0], stream, parsedOrder))
        order = parsedOrder;
    Value fallbacks;
    if (!parseLonghand(ids[1], stream, fallbacks))
        return false;
    sink.add(ids[0], order, 0);
    sink.add(ids[1], fallbacks, 0);
    return true;
}

bool parseLegacyBreak(ValueStream& stream, PropertyId shorthand, const PropertyId* ids, PropertySink& sink)
{
    bool column = shorthand == PropertyId::WebkitColumnBreakBefore || shorthand == PropertyId::WebkitColumnBreakAfter || shorthand == PropertyId::WebkitColumnBreakInside;
    bool inside = shorthand == PropertyId::PageBreakInside || shorthand == PropertyId::WebkitColumnBreakInside;
    Keyword keyword = peekKeyword(stream);
    Keyword mapped = Keyword::Invalid;
    switch (keyword) {
    case Keyword::Auto:
        mapped = Keyword::Auto;
        break;
    case Keyword::Avoid:
        mapped = column ? Keyword::AvoidColumn : Keyword::Avoid;
        break;
    case Keyword::Always:
        if (!inside)
            mapped = column ? Keyword::Column : Keyword::Page;
        break;
    case Keyword::Left:
    case Keyword::Right:
        if (!inside && !column)
            mapped = keyword;
        break;
    default:
        break;
    }
    if (mapped == Keyword::Invalid)
        return false;
    stream.next();
    sink.add(ids[0], Value::keyword(mapped), 0);
    return true;
}

bool parseMarker(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    Value value;
    if (!parseLonghand(ids[0], stream, value))
        return false;
    for (u32 index = 0; index < 3; ++index)
        sink.add(ids[index], value, 0);
    return true;
}

bool parseContainIntrinsicSize(ValueStream& stream, const PropertyId* ids, PropertySink& sink)
{
    return parsePair(stream, ids, sink);
}

bool appendLineNames(ValueBuilder<512>& items, Arena& arena, const Value& names)
{
    if (items.count() && items[items.count() - 1].kind == ValueKind::List && items[items.count() - 1].separator() == ListSeparator::Bracket) {
        const Value& previous = items[items.count() - 1];
        ValueBuilder<64> merged;
        for (u32 index = 0; index < previous.count; ++index)
            merged.add(previous.items()[index]);
        for (u32 index = 0; index < names.count; ++index) {
            if (!merged.add(names.items()[index]))
                return false;
        }
        items[items.count() - 1] = merged.list(arena, ListSeparator::Bracket);
        return true;
    }
    return items.add(names);
}

bool parseGridTemplateAreasForm(ValueStream& stream, Value& rows, Value& columns, Value& areas)
{
    ValueBuilder<512> rowItems;
    ValueBuilder<256> strings;
    StringView texts[256];
    Arena& arena = stream.arena();
    while (true) {
        u32 saved = stream.mark();
        Value names;
        bool leading = consumeLineNamesValue(stream, names);
        if (stream.peek().type != TokenType::String) {
            stream.reset(saved);
            break;
        }
        if (leading && !appendLineNames(rowItems, arena, names))
            return false;
        const Token& area = stream.next();
        if (strings.count() == 256)
            return false;
        texts[strings.count()] = area.value;
        strings.add(makeText(arena, ValueKind::String, area.value));
        Value size;
        bool fixed = false;
        if (!consumeTrackSizeValue(stream, size, fixed))
            size = Value::keyword(Keyword::Auto);
        if (!rowItems.add(size))
            return false;
        if (consumeLineNamesValue(stream, names) && !rowItems.add(names))
            return false;
    }
    if (strings.count() == 0 || !validateGridAreas(texts, strings.count(), nullptr))
        return false;
    rows = rowItems.list(arena, ListSeparator::Space);
    areas = strings.list(arena, ListSeparator::Space);
    columns = Value::keyword(Keyword::None);
    if (stream.consumeDelim('/')) {
        if (!consumeTrackList(stream, columns) || columns.kind != ValueKind::List)
            return false;
        for (u32 index = 0; index < columns.count; ++index) {
            const Value& item = columns.items()[index];
            if (item.isKeyword(Keyword::Subgrid) || (item.kind == ValueKind::Function && item.functionName() == Keyword::Repeat))
                return false;
        }
    }
    return true;
}

bool parseGridTemplate(ValueStream& stream, Value& rows, Value& columns, Value& areas)
{
    u32 saved = stream.mark();
    if (takeKeyword(stream, Keyword::None) && stream.atEnd()) {
        rows = columns = areas = Value::keyword(Keyword::None);
        return true;
    }
    stream.reset(saved);
    if (consumeTrackList(stream, rows) && stream.consumeDelim('/') && consumeTrackList(stream, columns)) {
        areas = Value::keyword(Keyword::None);
        return true;
    }
    stream.reset(saved);
    return parseGridTemplateAreasForm(stream, rows, columns, areas);
}

}

bool parseShorthand(PropertyId property, ValueStream& stream, PropertySink& sink)
{
    u32 count;
    const PropertyId* ids = members(property, count);
    switch (property) {
    case PropertyId::Margin:
    case PropertyId::Padding:
    case PropertyId::Inset:
    case PropertyId::BorderWidth:
    case PropertyId::BorderStyle:
    case PropertyId::BorderColor:
    case PropertyId::ScrollMargin:
    case PropertyId::ScrollPadding:
        return parseBoxSides(stream, ids, sink);
    case PropertyId::MarginBlock:
    case PropertyId::MarginInline:
    case PropertyId::PaddingBlock:
    case PropertyId::PaddingInline:
    case PropertyId::InsetBlock:
    case PropertyId::InsetInline:
    case PropertyId::BorderBlockWidth:
    case PropertyId::BorderBlockStyle:
    case PropertyId::BorderBlockColor:
    case PropertyId::BorderInlineWidth:
    case PropertyId::BorderInlineStyle:
    case PropertyId::BorderInlineColor:
    case PropertyId::ScrollMarginBlock:
    case PropertyId::ScrollMarginInline:
    case PropertyId::ScrollPaddingBlock:
    case PropertyId::ScrollPaddingInline:
    case PropertyId::Overflow:
    case PropertyId::OverscrollBehavior:
    case PropertyId::Gap:
        return parsePair(stream, ids, sink);
    case PropertyId::ContainIntrinsicSize:
        return parseContainIntrinsicSize(stream, ids, sink);
    case PropertyId::BorderTop:
    case PropertyId::BorderRight:
    case PropertyId::BorderBottom:
    case PropertyId::BorderLeft:
    case PropertyId::BorderBlockStart:
    case PropertyId::BorderBlockEnd:
    case PropertyId::BorderInlineStart:
    case PropertyId::BorderInlineEnd:
    case PropertyId::Outline:
    case PropertyId::ColumnRule:
        return parseLineShorthand(stream, ids, sink);
    case PropertyId::Border:
        return parseBorderAll(stream, property, sink);
    case PropertyId::BorderBlock:
    case PropertyId::BorderInline:
        return parseBorderLogicalAxis(stream, property, sink);
    case PropertyId::BorderRadius:
        return parseBorderRadius(stream, ids, sink);
    case PropertyId::BorderImage:
        return parseBorderImage(stream, ids, sink);
    case PropertyId::Background:
        return parseLayers(stream, false, ids, sink);
    case PropertyId::Mask:
        return parseLayers(stream, true, ids, sink);
    case PropertyId::BackgroundPosition:
        return parsePositionShorthand(stream, true, ids, sink);
    case PropertyId::MaskPosition:
        return parsePositionShorthand(stream, false, ids, sink);
    case PropertyId::Font:
        return parseFont(stream, ids, count, sink);
    case PropertyId::FontVariant:
        return parseFontVariant(stream, ids, count, sink);
    case PropertyId::FontSynthesis:
        return parseFontSynthesis(stream, ids, sink);
    case PropertyId::WhiteSpace:
        return parseWhiteSpace(stream, ids, sink);
    case PropertyId::TextWrap:
    case PropertyId::TextDecoration:
    case PropertyId::TextEmphasis:
    case PropertyId::FlexFlow:
    case PropertyId::WebkitTextStroke: {
        Value values[4];
        bool found[4] = { false, false, false, false };
        if (!consumeUnordered(stream, ids, count, values, found))
            return false;
        addAll(sink, ids, values, found, count);
        return true;
    }
    case PropertyId::TextBox:
        return parseTextBox(stream, ids, sink);
    case PropertyId::ListStyle:
        return parseListStyle(stream, ids, sink);
    case PropertyId::Flex:
        return parseFlex(stream, ids, sink);
    case PropertyId::PlaceContent:
    case PropertyId::PlaceItems:
    case PropertyId::PlaceSelf:
        return parsePlace(stream, ids, sink);
    case PropertyId::GridRow:
    case PropertyId::GridColumn:
        return parseGridLines(stream, ids, 2, sink);
    case PropertyId::GridArea:
        return parseGridLines(stream, ids, 4, sink);
    case PropertyId::GridTemplate: {
        Value rows;
        Value columns;
        Value areas;
        if (!parseGridTemplate(stream, rows, columns, areas))
            return false;
        sink.add(ids[0], rows, 0);
        sink.add(ids[1], columns, 0);
        sink.add(ids[2], areas, 0);
        return true;
    }
    case PropertyId::Grid: {
        u32 saved = stream.mark();
        Value rows;
        Value columns;
        Value areas;
        if (parseGridTemplate(stream, rows, columns, areas) && stream.atEnd()) {
            sink.add(ids[0], rows, 0);
            sink.add(ids[1], columns, 0);
            sink.add(ids[2], areas, 0);
            for (u32 index = 3; index < count; ++index)
                sink.add(ids[index], initialKeyword(), 0);
            return true;
        }
        stream.reset(saved);
        Value flow;
        Value autoSizes = Value::keyword(Keyword::Auto);
        bool dense = false;
        auto consumeAutoFlow = [&]() {
            bool found = false;
            for (u32 round = 0; round < 2; ++round) {
                if (!found && stream.peek().isIdent("auto-flow")) {
                    stream.next();
                    found = true;
                    continue;
                }
                if (!dense && takeKeyword(stream, Keyword::Dense)) {
                    dense = true;
                    continue;
                }
                break;
            }
            return found;
        };
        if (consumeAutoFlow()) {
            Value sizes;
            if (consumeTrackSizes(stream, sizes))
                autoSizes = sizes;
            if (!stream.consumeDelim('/') || !consumeTrackList(stream, columns))
                return false;
            flow = Value::keyword(Keyword::Row);
            sink.add(ids[0], Value::keyword(Keyword::None), 0);
            sink.add(ids[1], columns, 0);
            sink.add(ids[2], Value::keyword(Keyword::None), 0);
            sink.add(ids[3], autoSizes, 0);
            sink.add(ids[4], Value::keyword(Keyword::Auto), 0);
        } else {
            if (!consumeTrackList(stream, rows) || !stream.consumeDelim('/') || !consumeAutoFlow())
                return false;
            Value sizes;
            if (consumeTrackSizes(stream, sizes))
                autoSizes = sizes;
            flow = Value::keyword(Keyword::Column);
            sink.add(ids[0], rows, 0);
            sink.add(ids[1], Value::keyword(Keyword::None), 0);
            sink.add(ids[2], Value::keyword(Keyword::None), 0);
            sink.add(ids[3], Value::keyword(Keyword::Auto), 0);
            sink.add(ids[4], autoSizes, 0);
        }
        sink.add(ids[5], dense ? makePair(stream.arena(), flow, Value::keyword(Keyword::Dense)) : flow, 0);
        return true;
    }
    case PropertyId::Transition:
        return parseTransition(stream, ids, sink);
    case PropertyId::Animation:
        return parseAnimation(stream, ids, count, sink);
    case PropertyId::AnimationRange:
        return parseAnimationRange(stream, ids, sink);
    case PropertyId::ScrollTimeline:
        return parseTimeline(stream, false, ids, sink);
    case PropertyId::ViewTimeline:
        return parseTimeline(stream, true, ids, sink);
    case PropertyId::Columns:
        return parseColumns(stream, ids, sink);
    case PropertyId::Container:
        return parseContainer(stream, ids, sink);
    case PropertyId::Offset:
        return parseOffset(stream, ids, sink);
    case PropertyId::Marker:
        return parseMarker(stream, ids, sink);
    case PropertyId::PositionTry:
        return parsePositionTry(stream, ids, sink);
    case PropertyId::PageBreakBefore:
    case PropertyId::PageBreakAfter:
    case PropertyId::PageBreakInside:
    case PropertyId::WebkitColumnBreakBefore:
    case PropertyId::WebkitColumnBreakAfter:
    case PropertyId::WebkitColumnBreakInside:
        return parseLegacyBreak(stream, property, ids, sink);
    default:
        return false;
    }
}

Keyword cssWideKeyword(const TokenList& tokens, TokenRange range)
{
    u32 begin = range.begin;
    u32 end = range.end;
    while (begin < end && tokens[begin].type == TokenType::Whitespace)
        ++begin;
    while (end > begin && (tokens[end - 1].type == TokenType::Whitespace || tokens[end - 1].type == TokenType::EndOfFile))
        --end;
    if (end != begin + 1 || tokens[begin].type != TokenType::Ident)
        return Keyword::Invalid;
    Keyword keyword = lookupKeyword(tokens[begin].value);
    switch (keyword) {
    case Keyword::Initial:
    case Keyword::Inherit:
    case Keyword::Unset:
    case Keyword::Revert:
    case Keyword::RevertLayer:
        return keyword;
    default:
        return Keyword::Invalid;
    }
}

static bool isInitialKeyword(PropertyId property, const Value& value)
{
    if (value.kind == ValueKind::List) {
        for (u32 index = 0; index < value.count; ++index) {
            if (!isInitialKeyword(property, value.items()[index]))
                return false;
        }
        return value.count > 0;
    }
    return value.isOmitted() || (value.isKeyword() && keywordName(value.keywordValue()) == StringView::fromCString(propertyInfo(property).initial));
}

static bool namesAbsentValue(PropertyId property, const Value& value)
{
    if (value.kind == ValueKind::List) {
        for (u32 index = 0; index < value.count; ++index) {
            if (namesAbsentValue(property, value.items()[index]))
                return true;
        }
        return false;
    }
    if (!value.isKeyword())
        return false;
    const Keyword keyword = value.keywordValue();
    switch (property) {
    case PropertyId::ImageRendering:
        return keyword == Keyword::Pixelated || keyword == Keyword::CrispEdges;
    case PropertyId::ImageOrientation:
        return keyword == Keyword::None;
    case PropertyId::TextDecorationLine:
        return keyword == Keyword::SpellingError || keyword == Keyword::GrammarError;
    case PropertyId::TextUnderlinePosition:
        return keyword == Keyword::Under || keyword == Keyword::Left || keyword == Keyword::Right;
    case PropertyId::TextTransform:
        return keyword == Keyword::MathAuto;
    case PropertyId::Appearance:
        return keyword == Keyword::BaseSelect;
    default:
        return false;
    }
}

static bool parseWritten(PropertyId property, const TokenList& tokens, StringView source, TokenRange range, bool important, const PropertyParserContext& context, PropertySink& sink)
{
    u8 flags = important ? kDeclarationImportant : 0;
    u32 begin = range.begin;
    u32 end = range.end;
    while (begin < end && tokens[begin].type == TokenType::Whitespace)
        ++begin;
    while (end > begin && (tokens[end - 1].type == TokenType::Whitespace || tokens[end - 1].type == TokenType::EndOfFile))
        --end;
    if (begin >= end)
        return false;
    u32 start = sink.count;
    Keyword wide = cssWideKeyword(tokens, TokenRange { begin, end });
    bool shorthand = isShorthand(property);
    if (wide != Keyword::Invalid) {
        Value value = Value::keyword(wide);
        if (!shorthand || property == PropertyId::All) {
            sink.add(property, value, flags);
            return true;
        }
        u32 count;
        const PropertyId* ids = members(property, count);
        for (u32 index = 0; index < count; ++index)
            sink.add(ids[index], value, flags);
        return true;
    }
    if (property == PropertyId::All)
        return false;
    ValueStream stream(tokens, source, TokenRange { begin, end }, context.arena);
    stream.quirks = context.quirks;
    if (containsVariableReference(tokens, TokenRange { begin, end })) {
        Value text = makeText(context.arena, ValueKind::Unparsed, stream.text(begin, end));
        if (!shorthand) {
            sink.add(property, text, flags | kDeclarationPending);
            return true;
        }
        text.detail = static_cast<u16>(property);
        u32 count;
        const PropertyId* ids = members(property, count);
        for (u32 index = 0; index < count; ++index)
            sink.add(ids[index], text, flags | kDeclarationPending);
        return true;
    }
    if (!shorthand) {
        Value value;
        if (!parseLonghand(property, stream, value) || !stream.atEnd())
            return false;
        sink.add(property, value, flags);
        return true;
    }
    if (!parseShorthand(property, stream, sink) || !stream.atEnd()) {
        sink.count = start;
        return false;
    }
    for (u32 index = start; index < sink.count; ++index)
        sink.items[index].flags = flags;
    return true;
}

bool parseProperty(PropertyId property, const TokenList& tokens, StringView source, TokenRange range, bool important, const PropertyParserContext& context, PropertySink& sink)
{
    const u32 start = sink.count;
    if (!parseWritten(property, tokens, source, range, important, context, sink))
        return false;
    u32 kept = start;
    for (u32 index = start; index < sink.count; ++index) {
        const Declaration& declaration = sink.items[index];
        if (namesAbsentValue(declaration.property, declaration.value)) {
            sink.count = start;
            return false;
        }
        if (isAvailable(declaration.property)) {
            if (kept != index)
                sink.items[kept] = declaration;
            ++kept;
        } else if (!(declaration.flags & kDeclarationPending) && cssWideKeyword(tokens, range) == Keyword::Invalid) {
            sink.asksForAbsent = sink.asksForAbsent || !isInitialKeyword(declaration.property, declaration.value);
        }
    }
    sink.count = kept;
    return true;
}

bool parseInitialValue(PropertyId property, Arena& arena, Value& value)
{
    StringView text = StringView::fromCString(propertyInfo(property).initial);
    TokenList tokens;
    tokenize(text, arena, tokens);
    ValueStream stream(tokens, text, TokenRange { 0, static_cast<u32>(tokens.size()) }, arena);
    return parseLonghand(property, stream, value) && stream.atEnd();
}

}
