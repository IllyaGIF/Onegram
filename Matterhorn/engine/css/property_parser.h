#pragma once

#include "base/atom.h"
#include "css/value_parser.h"

namespace mh::css {

enum DeclarationFlag : u8 {
    kDeclarationImportant = 1,
    kDeclarationPending = 2,
    kDeclarationCustom = 4,
};

struct Declaration {
    Value value;
    PropertyId property;
    u8 flags;
    u8 reserved;
    Atom name;
};

struct PropertySink {
    static constexpr u32 kCapacity = 48;

    Declaration items[kCapacity];
    u32 count { 0 };
    bool asksForAbsent { false };

    void add(PropertyId property, const Value& value, u8 flags)
    {
        MH_DCHECK(count < kCapacity);
        Declaration& declaration = items[count++];
        declaration.value = value;
        declaration.property = property;
        declaration.flags = flags;
        declaration.reserved = 0;
        declaration.name = Atom();
    }
};

template <u32 Capacity> class ValueBuilder {
public:
    bool add(const Value& value)
    {
        if (m_count == Capacity)
            return false;
        m_items[m_count++] = value;
        return true;
    }

    u32 count() const { return m_count; }
    Value& operator[](u32 index) { return m_items[index]; }
    const Value* data() const { return m_items; }
    Value list(Arena& arena, ListSeparator separator) const { return makeList(arena, m_items, m_count, separator); }
    Value function(Arena& arena, Keyword name) const { return makeFunction(arena, name, m_items, m_count); }

private:
    Value m_items[Capacity];
    u32 m_count { 0 };
};

struct PropertyParserContext {
    Arena& arena;
    bool quirks;
};

bool parseLonghand(PropertyId property, ValueStream& stream, Value& value);
bool parseShorthand(PropertyId property, ValueStream& stream, PropertySink& sink);
bool parseProperty(PropertyId property, const TokenList& tokens, StringView source, TokenRange range, bool important, const PropertyParserContext& context, PropertySink& sink);
bool parseInitialValue(PropertyId property, Arena& arena, Value& value);
Keyword cssWideKeyword(const TokenList& tokens, TokenRange range);

bool consumeKeywordFrom(ValueStream& stream, PropertyId property, Value& value);
bool consumeLengthPercentage(ValueStream& stream, Value& value, NumberRange range = NumberRange::Any, bool quirk = false);
bool consumeSize(ValueStream& stream, Value& value, bool allowAuto, bool allowNone);
bool consumeLineWidth(ValueStream& stream, Value& value, bool quirk);
bool consumeShadow(ValueStream& stream, bool box, Value& value);
bool consumeEasing(ValueStream& stream, Value& value);
bool consumeBasicShape(ValueStream& stream, Value& value);
bool consumeTransformFunction(ValueStream& stream, Value& value);
bool consumeFilterFunction(ValueStream& stream, Value& value);
bool consumeCommaList(ValueStream& stream, bool (*item)(ValueStream&, PropertyId, Value&), PropertyId property, Value& value);
bool consumeFamilyList(ValueStream& stream, Value& value);
bool consumeRepeatStyle(ValueStream& stream, Value& value);
bool consumeBackgroundSizeItem(ValueStream& stream, Value& value);
bool consumeAxisPosition(ValueStream& stream, bool horizontal, Value& value);
bool consumeTrackList(ValueStream& stream, Value& value);
bool consumeGridAreas(ValueStream& stream, Value& value);
bool validateGridAreas(const StringView* rows, u32 count, u32* columns);
bool consumeLineNamesValue(ValueStream& stream, Value& value);
bool consumeTrackSizeValue(ValueStream& stream, Value& value, bool& fixed);
bool consumeAnimationRange(ValueStream& stream, Value& value);
bool consumeTrackSizes(ValueStream& stream, Value& value);
bool consumeGridLine(ValueStream& stream, Value& value);
bool consumeAlignment(ValueStream& stream, PropertyId property, Value& value);
bool consumeFontSize(ValueStream& stream, Value& value, bool quirk);
bool consumeFontStyle(ValueStream& stream, Value& value);
bool consumeFontWeight(ValueStream& stream, Value& value);
bool consumeFontStretch(ValueStream& stream, Value& value, bool keywordsOnly);
bool consumeLineHeight(ValueStream& stream, Value& value, bool quirk);
bool consumeTimeValue(ValueStream& stream, Value& value, bool nonNegative);
bool consumeSingleTransition(ValueStream& stream, PropertySink& sink);

Value makePair(Arena& arena, const Value& first, const Value& second);
bool keywordSetValid(PropertyId property, const Keyword* keywords, u32 count);
Value keywordSetValue(Arena& arena, const Keyword* keywords, u32 count);

}
