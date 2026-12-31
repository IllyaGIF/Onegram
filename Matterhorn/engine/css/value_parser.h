#pragma once

#include "css/value.h"

namespace mh::css {

class ValueStream {
public:
    ValueStream(const TokenList& tokens, StringView source, TokenRange range, Arena& arena);

    void skipWhitespace();
    bool atEnd();
    const Token& peek();
    const Token& next();
    u32 mark() const { return m_position; }
    void reset(u32 position) { m_position = position; }
    u32 end() const { return m_end; }
    TokenRange remaining() const { return TokenRange { m_position, m_end }; }
    TokenRange blockContents(const Token& opener) const;
    void skipBlock(const Token& opener);
    bool consumeComma();
    bool consumeDelim(u32 delim);
    bool peekComma();
    bool peekDelim(u32 delim);
    Arena& arena() { return m_arena; }
    const TokenList& tokens() const { return m_tokens; }
    StringView source() const { return m_source; }
    StringView text(u32 begin, u32 end) const;
    bool quirks { false };

private:
    const TokenList& m_tokens;
    StringView m_source;
    Arena& m_arena;
    u32 m_position;
    u32 m_end;
};

enum class NumberRange : u8 {
    Any,
    NonNegative,
    Positive,
    FiniteNonNegative,
};

inline constexpr float kInfinity = 3.0e38f;

inline bool isFinite(double number)
{
    return number > -kInfinity && number < kInfinity;
}

struct LengthOptions {
    NumberRange range { NumberRange::Any };
    bool allowPercent { false };
    bool allowUnitlessZero { true };
    bool allowQuirkUnitless { false };
};

bool consumeKeyword(ValueStream& stream, Keyword& keyword);
bool consumeKeywordValue(ValueStream& stream, Value& value);
bool consumeAllowedKeyword(ValueStream& stream, const Keyword* allowed, u32 count, Value& value);
bool consumeNumber(ValueStream& stream, Value& value, NumberRange range = NumberRange::Any);
bool consumeInteger(ValueStream& stream, Value& value, i32 minimum = -2147483647);
bool consumeLength(ValueStream& stream, Value& value, const LengthOptions& options);
bool consumePercentage(ValueStream& stream, Value& value, NumberRange range = NumberRange::Any);
bool consumeAngle(ValueStream& stream, Value& value, bool allowUnitlessZero = false);
bool consumeTime(ValueStream& stream, Value& value, NumberRange range = NumberRange::Any);
bool consumeResolution(ValueStream& stream, Value& value);
bool consumeFlex(ValueStream& stream, Value& value);
bool consumeString(ValueStream& stream, Value& value);
bool consumeUrl(ValueStream& stream, Value& value);
bool consumeCustomIdent(ValueStream& stream, Value& value);
bool consumeColor(ValueStream& stream, Value& value, bool allowQuirk = false);
bool consumeImage(ValueStream& stream, Value& value);
bool consumePosition(ValueStream& stream, Value& x, Value& y, bool allowThreeValue = false);
struct CalcConstant {
    StringView name;
    double value;
};

bool consumeCalc(ValueStream& stream, const Token& function, UnitCategory category, bool allowPercent, NumberRange range, Value& value, const CalcConstant* constants = nullptr, u32 constantCount = 0);


Value makeList(Arena& arena, const Value* items, u32 count, ListSeparator separator);
Value makeFunction(Arena& arena, Keyword name, const Value* arguments, u32 count);
Value makeText(Arena& arena, ValueKind kind, StringView text);
Value complementPercentage(Arena& arena, const Value& offset);
Value makeCalcSum(Arena& arena, const Value& first, const Value& second, bool subtract, UnitCategory category);

bool containsVariableReference(const TokenList& tokens, TokenRange range);

}
