#include "css/value_parser.h"

#include <math.h>
#include <string.h>

namespace mh::css {

namespace {

constinit const Token kEndToken {};

bool inRange(double number, NumberRange range)
{
    switch (range) {
    case NumberRange::Any:
        return true;
    case NumberRange::NonNegative:
        return number >= 0;
    case NumberRange::Positive:
        return number > 0;
    }
    return true;
}

float toFloat(double value)
{
    if (value > 3.0e38)
        return 3.0e38f;
    if (value < -3.0e38)
        return -3.0e38f;
    return static_cast<float>(value);
}

bool isCanonicalUnit(Unit unit)
{
    return unit == Unit::Px || unit == Unit::Deg || unit == Unit::Ms || unit == Unit::Hz || unit == Unit::Dppx;
}

struct CalcType {
    UnitCategory category;
    bool percent;
    bool valid;
};

class CalcParser {
public:
    CalcParser(ValueStream& stream, UnitCategory category, bool allowPercent, const CalcConstant* constants, u32 constantCount)
        : m_stream(stream)
        , m_category(category)
        , m_allowPercent(allowPercent)
        , m_constants(constants)
        , m_constantCount(constantCount)
    {
    }

    const CalcNode* sum(TokenRange range, CalcType& type, u32 depth);

private:
    const CalcNode* product(TokenRange range, CalcType& type, u32 depth);
    const CalcNode* value(u32& index, u32 end, CalcType& type, u32 depth);
    const CalcNode* function(const Token& token, CalcType& type, u32 depth);
    const CalcNode* leaf(const Value& value);
    const CalcNode* node(CalcOp op, const CalcNode* const* children, u16 count, u8 rounding = 0);
    const CalcNode* fold(const CalcNode* node);
    bool combine(CalcType& into, const CalcType& add) const;
    bool constantValue(StringView name, double& value) const;
    const Token& at(u32 index) const { return m_stream.tokens()[index]; }
    u32 skipWhitespace(u32 index, u32 end) const
    {
        while (index < end && at(index).type == TokenType::Whitespace)
            ++index;
        return index;
    }

    ValueStream& m_stream;
    UnitCategory m_category;
    bool m_allowPercent;
    const CalcConstant* m_constants;
    u32 m_constantCount;
};

const CalcNode* CalcParser::leaf(const Value& value)
{
    CalcNode* result = m_stream.arena().make<CalcNode>();
    result->children = nullptr;
    result->leaf = value;
    result->childCount = 0;
    result->op = CalcOp::Leaf;
    result->rounding = 0;
    return result;
}

const CalcNode* CalcParser::node(CalcOp op, const CalcNode* const* children, u16 count, u8 rounding)
{
    CalcNode* result = m_stream.arena().make<CalcNode>();
    const CalcNode** storage = static_cast<const CalcNode**>(m_stream.arena().allocate(sizeof(CalcNode*) * count, alignof(CalcNode*)));
    for (u16 index = 0; index < count; ++index)
        storage[index] = children[index];
    result->children = storage;
    result->childCount = count;
    result->op = op;
    result->rounding = rounding;
    return fold(result);
}

bool CalcParser::constantValue(StringView name, double& value) const
{
    for (u32 index = 0; index < m_constantCount; ++index) {
        if (name.equalsIgnoringAsciiCase(m_constants[index].name)) {
            value = m_constants[index].value;
            return true;
        }
    }
    if (name.equalsIgnoringAsciiCase("e"))
        value = 2.718281828459045;
    else if (name.equalsIgnoringAsciiCase("pi"))
        value = 3.141592653589793;
    else if (name.equalsIgnoringAsciiCase("infinity"))
        value = 1e308;
    else if (name.equalsIgnoringAsciiCase("-infinity"))
        value = -1e308;
    else if (name.equalsIgnoringAsciiCase("nan"))
        value = NAN;
    else
        return false;
    return true;
}

bool CalcParser::combine(CalcType& into, const CalcType& add) const
{
    if (into.category == add.category) {
        into.percent = into.percent || add.percent;
        return true;
    }
    bool resolvable = m_allowPercent && m_category != UnitCategory::Number && m_category != UnitCategory::Percent;
    if (resolvable && ((into.category == UnitCategory::Percent && add.category == m_category) || (add.category == UnitCategory::Percent && into.category == m_category))) {
        into.category = m_category;
        into.percent = true;
        return true;
    }
    return false;
}

const CalcNode* CalcParser::fold(const CalcNode* current)
{
    if (current->op == CalcOp::Leaf || current->childCount > 32)
        return current;
    double values[32];
    Unit unit = Unit::Number;
    bool hasUnit = false;
    u32 dimensions = 0;
    for (u16 index = 0; index < current->childCount; ++index) {
        const CalcNode* child = current->children[index];
        if (child->op != CalcOp::Leaf)
            return current;
        const Value& value = child->leaf;
        if (value.kind == ValueKind::Dimension) {
            if (hasUnit && value.unit != unit)
                return current;
            unit = value.unit;
            hasUnit = true;
            ++dimensions;
        } else if (value.kind != ValueKind::Number) {
            return current;
        }
        values[index] = value.number;
    }
    bool linear = current->op == CalcOp::Sum || current->op == CalcOp::Product || current->op == CalcOp::Negate || current->op == CalcOp::Invert;
    if (hasUnit && !linear && !isCanonicalUnit(unit))
        return current;
    if (current->op == CalcOp::Product && dimensions > 1)
        return current;
    double result = 0;
    switch (current->op) {
    case CalcOp::Sum:
        for (u16 index = 0; index < current->childCount; ++index)
            result += values[index];
        break;
    case CalcOp::Product:
        result = 1;
        for (u16 index = 0; index < current->childCount; ++index)
            result *= values[index];
        break;
    case CalcOp::Negate:
        result = -values[0];
        break;
    case CalcOp::Invert:
        if (hasUnit)
            return current;
        result = 1.0 / values[0];
        break;
    case CalcOp::Min:
        result = values[0];
        for (u16 index = 1; index < current->childCount; ++index)
            result = values[index] < result || values[index] != values[index] ? values[index] : result;
        break;
    case CalcOp::Max:
        result = values[0];
        for (u16 index = 1; index < current->childCount; ++index)
            result = values[index] > result || values[index] != values[index] ? values[index] : result;
        break;
    case CalcOp::Clamp: {
        double low = values[0];
        double middle = values[1];
        double high = values[2];
        result = middle < high ? middle : high;
        result = low > result ? low : result;
        break;
    }
    case CalcOp::Abs:
        result = fabs(values[0]);
        break;
    case CalcOp::Sign:
        result = values[0] > 0 ? 1 : values[0] < 0 ? -1 : values[0];
        hasUnit = false;
        break;
    case CalcOp::Round: {
        double step = current->childCount > 1 ? values[1] : 1;
        double number = values[0];
        if (step == 0) {
            result = NAN;
            break;
        }
        double quotient = number / step;
        switch (current->rounding) {
        case 1:
            result = ceil(quotient) * step;
            break;
        case 2:
            result = floor(quotient) * step;
            break;
        case 3:
            result = trunc(quotient) * step;
            break;
        default:
            result = floor(quotient + 0.5) * step;
            break;
        }
        break;
    }
    case CalcOp::Mod:
        result = values[1] == 0 ? NAN : values[0] - values[1] * floor(values[0] / values[1]);
        break;
    case CalcOp::Rem:
        result = values[1] == 0 ? NAN : fmod(values[0], values[1]);
        break;
    case CalcOp::Leaf:
        return current;
    }
    return leaf(hasUnit ? Value::dimension(toFloat(result), unit) : Value::numberValue(toFloat(result)));
}

const CalcNode* CalcParser::function(const Token& token, CalcType& type, u32 depth)
{
    TokenRange inner = m_stream.blockContents(token);
    StringView name = token.value;
    if (name.equalsIgnoringAsciiCase("calc") || name.equalsIgnoringAsciiCase("-webkit-calc") || name.equalsIgnoringAsciiCase("-moz-calc"))
        return sum(inner, type, depth + 1);
    CalcOp op;
    u16 minimum = 1;
    u16 maximum = 32;
    u8 rounding = 0;
    if (name.equalsIgnoringAsciiCase("min")) {
        op = CalcOp::Min;
    } else if (name.equalsIgnoringAsciiCase("max")) {
        op = CalcOp::Max;
    } else if (name.equalsIgnoringAsciiCase("clamp")) {
        op = CalcOp::Clamp;
        minimum = maximum = 3;
    } else if (name.equalsIgnoringAsciiCase("abs")) {
        op = CalcOp::Abs;
        maximum = 1;
    } else if (name.equalsIgnoringAsciiCase("sign")) {
        op = CalcOp::Sign;
        maximum = 1;
    } else if (name.equalsIgnoringAsciiCase("mod")) {
        op = CalcOp::Mod;
        minimum = maximum = 2;
    } else if (name.equalsIgnoringAsciiCase("rem")) {
        op = CalcOp::Rem;
        minimum = maximum = 2;
    } else if (name.equalsIgnoringAsciiCase("round")) {
        op = CalcOp::Round;
        maximum = 2;
    } else {
        type.valid = false;
        return nullptr;
    }
    u32 start = inner.begin;
    if (op == CalcOp::Round) {
        u32 index = skipWhitespace(start, inner.end);
        if (index < inner.end && at(index).type == TokenType::Ident) {
            StringView strategy = at(index).value;
            bool known = true;
            if (strategy.equalsIgnoringAsciiCase("nearest"))
                rounding = 0;
            else if (strategy.equalsIgnoringAsciiCase("up"))
                rounding = 1;
            else if (strategy.equalsIgnoringAsciiCase("down"))
                rounding = 2;
            else if (strategy.equalsIgnoringAsciiCase("to-zero"))
                rounding = 3;
            else
                known = false;
            if (known) {
                index = skipWhitespace(index + 1, inner.end);
                if (index >= inner.end || at(index).type != TokenType::Comma) {
                    type.valid = false;
                    return nullptr;
                }
                start = index + 1;
            }
        }
    }
    const CalcNode* children[32];
    u16 count = 0;
    CalcType combined { UnitCategory::Number, false, true };
    u32 index = start;
    while (true) {
        u32 stop = index;
        while (stop < inner.end && at(stop).type != TokenType::Comma) {
            const Token& current = at(stop);
            stop = current.opensBlock() ? (current.match < inner.end ? current.match + 1 : inner.end) : stop + 1;
        }
        if (count >= maximum) {
            type.valid = false;
            return nullptr;
        }
        CalcType argumentType { UnitCategory::Number, false, true };
        const CalcNode* argument = sum(TokenRange { index, stop }, argumentType, depth + 1);
        if (!argument || !argumentType.valid || (count && op != CalcOp::Sign && !combine(combined, argumentType))) {
            type.valid = false;
            return nullptr;
        }
        if (!count)
            combined = argumentType;
        children[count++] = argument;
        if (stop >= inner.end)
            break;
        index = stop + 1;
    }
    if (count < minimum || (op == CalcOp::Round && count == 1 && combined.category != UnitCategory::Number)) {
        type.valid = false;
        return nullptr;
    }
    type = op == CalcOp::Sign ? CalcType { UnitCategory::Number, false, true } : combined;
    return node(op, children, count, rounding);
}

const CalcNode* CalcParser::value(u32& index, u32 end, CalcType& type, u32 depth)
{
    index = skipWhitespace(index, end);
    if (index >= end || depth > 32) {
        type.valid = false;
        return nullptr;
    }
    const Token& token = at(index);
    switch (token.type) {
    case TokenType::Number:
        ++index;
        type = CalcType { UnitCategory::Number, false, true };
        return leaf(Value::numberValue(toFloat(token.number)));
    case TokenType::Percentage:
        ++index;
        if (!m_allowPercent) {
            type.valid = false;
            return nullptr;
        }
        type = CalcType { UnitCategory::Percent, true, true };
        return leaf(Value::dimension(toFloat(token.number), Unit::Percent));
    case TokenType::Dimension: {
        ++index;
        Unit unit;
        if (!lookupUnit(token.value, unit) || unit == Unit::Percent || unit == Unit::Number) {
            type.valid = false;
            return nullptr;
        }
        UnitCategory category = unitCategory(unit);
        type = CalcType { category, false, true };
        double number = token.number;
        switch (category) {
        case UnitCategory::Length:
            if (isAbsoluteLengthUnit(unit)) {
                number = absoluteLengthToPixels(number, unit);
                unit = Unit::Px;
            }
            break;
        case UnitCategory::Angle:
            number = canonicalAngle(number, unit);
            unit = Unit::Deg;
            break;
        case UnitCategory::Time:
            number = canonicalTime(number, unit);
            unit = Unit::Ms;
            break;
        case UnitCategory::Frequency:
            if (unit == Unit::Khz)
                number *= 1000;
            unit = Unit::Hz;
            break;
        case UnitCategory::Resolution:
            number = unit == Unit::Dpi ? number / 96.0 : unit == Unit::Dpcm ? number * 2.54 / 96.0 : number;
            unit = Unit::Dppx;
            break;
        default:
            break;
        }
        return leaf(Value::dimension(toFloat(number), unit));
    }
    case TokenType::Ident: {
        ++index;
        double constant;
        if (!constantValue(token.value, constant)) {
            type.valid = false;
            return nullptr;
        }
        type = CalcType { UnitCategory::Number, false, true };
        return leaf(Value::numberValue(toFloat(constant)));
    }
    case TokenType::LeftParen: {
        TokenRange inner = m_stream.blockContents(token);
        index = token.match < end ? token.match + 1 : end;
        return sum(inner, type, depth + 1);
    }
    case TokenType::Function: {
        index = token.match < end ? token.match + 1 : end;
        return function(token, type, depth + 1);
    }
    default:
        type.valid = false;
        return nullptr;
    }
}

const CalcNode* CalcParser::product(TokenRange range, CalcType& type, u32 depth)
{
    u32 index = range.begin;
    CalcType result { UnitCategory::Number, false, true };
    const CalcNode* first = value(index, range.end, result, depth);
    if (!first || !result.valid) {
        type.valid = false;
        return nullptr;
    }
    const CalcNode* factors[32];
    u16 count = 0;
    factors[count++] = first;
    while (true) {
        index = skipWhitespace(index, range.end);
        if (index >= range.end)
            break;
        const Token& op = at(index);
        bool divide;
        if (op.isDelim('*')) {
            divide = false;
        } else if (op.isDelim('/')) {
            divide = true;
        } else {
            type.valid = false;
            return nullptr;
        }
        ++index;
        CalcType rightType { UnitCategory::Number, false, true };
        const CalcNode* right = value(index, range.end, rightType, depth);
        if (!right || !rightType.valid || count >= 32) {
            type.valid = false;
            return nullptr;
        }
        if (divide) {
            if (rightType.category != UnitCategory::Number) {
                type.valid = false;
                return nullptr;
            }
            const CalcNode* inverted[1] = { right };
            right = node(CalcOp::Invert, inverted, 1);
        } else if (rightType.category != UnitCategory::Number) {
            if (result.category != UnitCategory::Number) {
                type.valid = false;
                return nullptr;
            }
            result = rightType;
        }
        factors[count++] = right;
    }
    type = result;
    if (count == 1)
        return first;
    return node(CalcOp::Product, factors, count);
}

const CalcNode* CalcParser::sum(TokenRange range, CalcType& type, u32 depth)
{
    if (depth > 32) {
        type.valid = false;
        return nullptr;
    }
    u32 start = skipWhitespace(range.begin, range.end);
    u32 end = range.end;
    while (end > start && at(end - 1).type == TokenType::Whitespace)
        --end;
    if (start >= end) {
        type.valid = false;
        return nullptr;
    }
    const CalcNode* terms[32];
    u16 count = 0;
    CalcType result { UnitCategory::Number, false, true };
    bool negateNext = false;
    u32 termStart = start;
    u32 index = start;
    while (true) {
        bool boundary = index >= end;
        bool negate = false;
        if (!boundary) {
            const Token& token = at(index);
            if ((token.isDelim('+') || token.isDelim('-')) && index > start && at(index - 1).type == TokenType::Whitespace && index + 1 < end && at(index + 1).type == TokenType::Whitespace) {
                boundary = true;
                negate = token.isDelim('-');
            }
        }
        if (!boundary) {
            const Token& token = at(index);
            index = token.opensBlock() ? (token.match < end ? token.match + 1 : end) : index + 1;
            continue;
        }
        CalcType termType { UnitCategory::Number, false, true };
        const CalcNode* term = product(TokenRange { termStart, index }, termType, depth);
        if (!term || !termType.valid || count >= 32 || (count && !combine(result, termType))) {
            type.valid = false;
            return nullptr;
        }
        if (!count)
            result = termType;
        if (negateNext) {
            const CalcNode* negated[1] = { term };
            term = node(CalcOp::Negate, negated, 1);
        }
        terms[count++] = term;
        if (index >= end)
            break;
        negateNext = negate;
        ++index;
        termStart = index;
    }
    type = result;
    if (count == 1)
        return terms[0];
    return node(CalcOp::Sum, terms, count);
}

void describe(const CalcNode* current, bool& percent, bool& relative)
{
    if (current->op == CalcOp::Leaf) {
        if (current->leaf.kind == ValueKind::Dimension) {
            if (current->leaf.unit == Unit::Percent)
                percent = true;
            else if (!isCanonicalUnit(current->leaf.unit))
                relative = true;
        }
        return;
    }
    for (u16 index = 0; index < current->childCount; ++index)
        describe(current->children[index], percent, relative);
}

bool consumeDimensionToken(const Token& token, Unit& unit)
{
    return token.type == TokenType::Dimension && lookupUnit(token.value, unit);
}

}

ValueStream::ValueStream(const TokenList& tokens, StringView source, TokenRange range, Arena& arena)
    : m_tokens(tokens)
    , m_source(source)
    , m_arena(arena)
    , m_position(range.begin)
    , m_end(range.end)
{
}

void ValueStream::skipWhitespace()
{
    while (m_position < m_end && m_tokens[m_position].type == TokenType::Whitespace)
        ++m_position;
}

bool ValueStream::atEnd()
{
    skipWhitespace();
    return m_position >= m_end || m_tokens[m_position].type == TokenType::EndOfFile;
}

const Token& ValueStream::peek()
{
    skipWhitespace();
    if (m_position >= m_end)
        return kEndToken;
    return m_tokens[m_position];
}

const Token& ValueStream::next()
{
    skipWhitespace();
    if (m_position >= m_end)
        return kEndToken;
    const Token& token = m_tokens[m_position];
    if (token.opensBlock())
        m_position = token.match < m_end ? token.match + 1 : m_end;
    else
        ++m_position;
    return token;
}

TokenRange ValueStream::blockContents(const Token& opener) const
{
    u32 index = static_cast<u32>(&opener - m_tokens.data());
    u32 close = opener.match < m_end ? opener.match : m_end;
    return TokenRange { index + 1, close };
}

StringView ValueStream::text(u32 begin, u32 end) const
{
    if (begin >= end)
        return StringView();
    u32 first = m_tokens[begin].start;
    u32 last = m_tokens[end - 1].end;
    return m_source.substring(first, last - first);
}

void ValueStream::skipBlock(const Token& opener)
{
    m_position = opener.match < m_end ? opener.match + 1 : m_end;
}

bool ValueStream::consumeComma()
{
    if (peek().type != TokenType::Comma)
        return false;
    ++m_position;
    return true;
}

bool ValueStream::consumeDelim(u32 delim)
{
    if (!peek().isDelim(delim))
        return false;
    ++m_position;
    return true;
}

bool ValueStream::peekComma()
{
    return peek().type == TokenType::Comma;
}

bool ValueStream::peekDelim(u32 delim)
{
    return peek().isDelim(delim);
}

Value makeList(Arena& arena, const Value* items, u32 count, ListSeparator separator)
{
    Value value;
    value.kind = ValueKind::List;
    value.detail = static_cast<u16>(separator);
    value.count = count;
    Value* storage = count ? arena.makeArray<Value>(count) : nullptr;
    for (u32 index = 0; index < count; ++index)
        storage[index] = items[index];
    value.pointer = storage;
    return value;
}

Value makeFunction(Arena& arena, Keyword name, const Value* arguments, u32 count)
{
    Value value = makeList(arena, arguments, count, ListSeparator::Space);
    value.kind = ValueKind::Function;
    value.detail = static_cast<u16>(name);
    return value;
}

Value makeText(Arena& arena, ValueKind kind, StringView text)
{
    Value value;
    value.kind = kind;
    value.count = static_cast<u32>(text.length());
    value.pointer = text.isEmpty() ? "" : arena.copyString(text.data(), text.length());
    return value;
}

const CalcNode* calcOperand(Arena& arena, const Value& value)
{
    if (value.kind == ValueKind::Calc)
        return static_cast<const CalcValue*>(value.pointer)->root;
    CalcNode* leaf = arena.make<CalcNode>();
    leaf->children = nullptr;
    leaf->leaf = value;
    leaf->childCount = 0;
    leaf->op = CalcOp::Leaf;
    leaf->rounding = 0;
    return leaf;
}

Value makeCalcSum(Arena& arena, const Value& first, const Value& second, bool subtract, UnitCategory category)
{
    const CalcNode* right = calcOperand(arena, second);
    if (subtract) {
        CalcNode* negate = arena.make<CalcNode>();
        const CalcNode** child = static_cast<const CalcNode**>(arena.allocate(sizeof(CalcNode*), alignof(CalcNode*)));
        child[0] = right;
        negate->children = child;
        negate->childCount = 1;
        negate->op = CalcOp::Negate;
        negate->rounding = 0;
        right = negate;
    }
    CalcNode* sum = arena.make<CalcNode>();
    const CalcNode** children = static_cast<const CalcNode**>(arena.allocate(sizeof(CalcNode*) * 2, alignof(CalcNode*)));
    children[0] = calcOperand(arena, first);
    children[1] = right;
    sum->children = children;
    sum->childCount = 2;
    sum->op = CalcOp::Sum;
    sum->rounding = 0;
    CalcValue* calc = arena.make<CalcValue>();
    calc->root = sum;
    calc->category = category;
    calc->hasPercent = false;
    calc->hasRelative = false;
    describe(sum, calc->hasPercent, calc->hasRelative);
    Value value;
    value.kind = ValueKind::Calc;
    value.detail = static_cast<u16>(NumberRange::Any);
    value.pointer = calc;
    return value;
}

Value complementPercentage(Arena& arena, const Value& offset)
{
    if (offset.kind == ValueKind::Dimension && offset.unit == Unit::Percent)
        return Value::dimension(100 - offset.number, Unit::Percent);
    if (offset.kind == ValueKind::Dimension && offset.number == 0)
        return Value::dimension(100, Unit::Percent);
    return makeCalcSum(arena, Value::dimension(100, Unit::Percent), offset, true, UnitCategory::Length);
}

bool containsVariableReference(const TokenList& tokens, TokenRange range)
{
    for (u32 index = range.begin; index < range.end; ++index) {
        const Token& token = tokens[index];
        if (token.type == TokenType::Function && (token.value.equalsIgnoringAsciiCase("var") || token.value.equalsIgnoringAsciiCase("env")))
            return true;
    }
    return false;
}

bool consumeKeyword(ValueStream& stream, Keyword& keyword)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Ident)
        return false;
    Keyword found = lookupKeyword(token.value);
    if (found == Keyword::Invalid)
        return false;
    stream.next();
    keyword = found;
    return true;
}

bool consumeKeywordValue(ValueStream& stream, Value& value)
{
    Keyword keyword;
    if (!consumeKeyword(stream, keyword))
        return false;
    value = Value::keyword(keyword);
    return true;
}

bool consumeAllowedKeyword(ValueStream& stream, const Keyword* allowed, u32 count, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Ident)
        return false;
    Keyword found = lookupKeyword(token.value);
    if (found == Keyword::Invalid)
        return false;
    for (u32 index = 0; index < count; ++index) {
        if (allowed[index] == found) {
            stream.next();
            value = Value::keyword(found);
            return true;
        }
    }
    return false;
}

bool consumeCalc(ValueStream& stream, const Token& function, UnitCategory category, bool allowPercent, NumberRange range, Value& value, const CalcConstant* constants, u32 constantCount)
{
    CalcParser parser(stream, category, allowPercent, constants, constantCount);
    CalcType type { UnitCategory::Number, false, true };
    u32 functionIndex = static_cast<u32>(&function - stream.tokens().data());
    u32 end = function.match < stream.end() ? function.match + 1 : stream.end();
    const CalcNode* root = parser.sum(TokenRange { functionIndex, end }, type, 0);
    if (!root || !type.valid)
        return false;
    if (type.category != category && !(allowPercent && type.category == UnitCategory::Percent))
        return false;
    if (root->op == CalcOp::Leaf) {
        Value folded = root->leaf;
        if (folded.number != folded.number)
            folded.number = 0;
        if (range != NumberRange::Any && folded.number < 0)
            folded.number = 0;
        if (range == NumberRange::Positive && folded.number <= 0)
            return false;
        value = folded;
        return true;
    }
    CalcValue* calc = stream.arena().make<CalcValue>();
    calc->root = root;
    calc->category = type.category;
    calc->hasPercent = false;
    calc->hasRelative = false;
    describe(root, calc->hasPercent, calc->hasRelative);
    value = Value();
    value.kind = ValueKind::Calc;
    value.detail = static_cast<u16>(range);
    value.pointer = calc;
    return true;
}

bool consumeNumber(ValueStream& stream, Value& value, NumberRange range)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Number) {
        if (!inRange(token.number, range))
            return false;
        stream.next();
        value = Value::numberValue(toFloat(token.number));
        return true;
    }
    if (token.type == TokenType::Function) {
        u32 saved = stream.mark();
        stream.next();
        if (consumeCalc(stream, token, UnitCategory::Number, false, range, value))
            return true;
        stream.reset(saved);
    }
    return false;
}

bool consumeInteger(ValueStream& stream, Value& value, i32 minimum)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Number && token.isInteger()) {
        if (token.number < minimum)
            return false;
        stream.next();
        double number = token.number;
        value = Value::integerValue(number > 2147483647.0 ? 2147483647 : number < -2147483647.0 ? -2147483647 : static_cast<i32>(number));
        return true;
    }
    if (token.type == TokenType::Function) {
        u32 saved = stream.mark();
        stream.next();
        Value number;
        if (consumeCalc(stream, token, UnitCategory::Number, false, NumberRange::Any, number)) {
            if (number.kind == ValueKind::Calc) {
                value = number;
                value.unit = Unit::Number;
                return true;
            }
            double rounded = floor(number.number + 0.5);
            if (rounded < minimum)
                rounded = minimum;
            if (rounded > 2147483647.0)
                rounded = 2147483647.0;
            if (rounded < -2147483647.0)
                rounded = -2147483647.0;
            value = Value::integerValue(static_cast<i32>(rounded));
            return true;
        }
        stream.reset(saved);
    }
    return false;
}

bool consumeLength(ValueStream& stream, Value& value, const LengthOptions& options)
{
    const Token& token = stream.peek();
    switch (token.type) {
    case TokenType::Dimension: {
        Unit unit;
        if (!consumeDimensionToken(token, unit) || unitCategory(unit) != UnitCategory::Length)
            return false;
        if (!inRange(token.number, options.range))
            return false;
        stream.next();
        double number = token.number;
        if (isAbsoluteLengthUnit(unit)) {
            number = absoluteLengthToPixels(number, unit);
            unit = Unit::Px;
        }
        value = Value::dimension(toFloat(number), unit);
        return true;
    }
    case TokenType::Percentage:
        if (!options.allowPercent || !inRange(token.number, options.range))
            return false;
        stream.next();
        value = Value::dimension(toFloat(token.number), Unit::Percent);
        return true;
    case TokenType::Number:
        if (token.number == 0 && options.allowUnitlessZero) {
            stream.next();
            value = Value::dimension(0, Unit::Px);
            return true;
        }
        if (options.allowQuirkUnitless && stream.quirks && inRange(token.number, options.range)) {
            stream.next();
            value = Value::dimension(toFloat(token.number), Unit::Px);
            return true;
        }
        return false;
    case TokenType::Function: {
        u32 saved = stream.mark();
        stream.next();
        if (consumeCalc(stream, token, UnitCategory::Length, options.allowPercent, options.range, value))
            return true;
        stream.reset(saved);
        return false;
    }
    default:
        return false;
    }
}

bool consumePercentage(ValueStream& stream, Value& value, NumberRange range)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Percentage) {
        if (!inRange(token.number, range))
            return false;
        stream.next();
        value = Value::dimension(toFloat(token.number), Unit::Percent);
        return true;
    }
    if (token.type == TokenType::Function) {
        u32 saved = stream.mark();
        stream.next();
        if (consumeCalc(stream, token, UnitCategory::Percent, true, range, value) && (value.kind == ValueKind::Dimension || value.kind == ValueKind::Calc))
            return true;
        stream.reset(saved);
    }
    return false;
}

bool consumeAngle(ValueStream& stream, Value& value, bool allowUnitlessZero)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Dimension) {
        Unit unit;
        if (!consumeDimensionToken(token, unit) || unitCategory(unit) != UnitCategory::Angle)
            return false;
        stream.next();
        value = Value::dimension(toFloat(canonicalAngle(token.number, unit)), Unit::Deg);
        return true;
    }
    if (token.type == TokenType::Number && token.number == 0 && allowUnitlessZero) {
        stream.next();
        value = Value::dimension(0, Unit::Deg);
        return true;
    }
    if (token.type == TokenType::Function) {
        u32 saved = stream.mark();
        stream.next();
        if (consumeCalc(stream, token, UnitCategory::Angle, false, NumberRange::Any, value))
            return true;
        stream.reset(saved);
    }
    return false;
}

bool consumeTime(ValueStream& stream, Value& value, NumberRange range)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Dimension) {
        Unit unit;
        if (!consumeDimensionToken(token, unit) || unitCategory(unit) != UnitCategory::Time || !inRange(token.number, range))
            return false;
        stream.next();
        value = Value::dimension(toFloat(canonicalTime(token.number, unit)), Unit::Ms);
        return true;
    }
    if (token.type == TokenType::Function) {
        u32 saved = stream.mark();
        stream.next();
        if (consumeCalc(stream, token, UnitCategory::Time, false, range, value))
            return true;
        stream.reset(saved);
    }
    return false;
}

bool consumeResolution(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    Unit unit;
    if (!consumeDimensionToken(token, unit) || unitCategory(unit) != UnitCategory::Resolution || token.number < 0)
        return false;
    stream.next();
    double dppx = unit == Unit::Dpi ? token.number / 96.0 : unit == Unit::Dpcm ? token.number * 2.54 / 96.0 : token.number;
    value = Value::dimension(toFloat(dppx), Unit::Dppx);
    return true;
}

bool consumeFlex(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    Unit unit;
    if (!consumeDimensionToken(token, unit) || unit != Unit::Fr || token.number < 0)
        return false;
    stream.next();
    value = Value::dimension(toFloat(token.number), Unit::Fr);
    return true;
}

bool consumeString(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::String)
        return false;
    stream.next();
    value = makeText(stream.arena(), ValueKind::String, token.value);
    return true;
}

bool consumeUrl(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Url) {
        stream.next();
        value = makeText(stream.arena(), ValueKind::Url, token.value);
        return true;
    }
    if (token.type == TokenType::Function && (token.value.equalsIgnoringAsciiCase("url") || token.value.equalsIgnoringAsciiCase("src"))) {
        u32 saved = stream.mark();
        stream.next();
        ValueStream inner(stream.tokens(), stream.source(), stream.blockContents(token), stream.arena());
        const Token& text = inner.next();
        if (text.type == TokenType::String) {
            value = makeText(stream.arena(), ValueKind::Url, text.value);
            return true;
        }
        stream.reset(saved);
    }
    return false;
}

bool consumeCustomIdent(ValueStream& stream, Value& value)
{
    const Token& token = stream.peek();
    if (token.type != TokenType::Ident)
        return false;
    Keyword keyword = lookupKeyword(token.value);
    if (keyword == Keyword::Initial || keyword == Keyword::Inherit || keyword == Keyword::Unset || keyword == Keyword::Revert || keyword == Keyword::RevertLayer || token.value.equalsIgnoringAsciiCase("default"))
        return false;
    stream.next();
    value = makeText(stream.arena(), ValueKind::CustomIdent, token.value);
    return true;
}

namespace {

struct PositionPart {
    Value offset;
    Keyword keyword;
};

bool isPositionKeyword(Keyword keyword)
{
    return keyword == Keyword::Left || keyword == Keyword::Right || keyword == Keyword::Top || keyword == Keyword::Bottom || keyword == Keyword::Center;
}

bool isHorizontal(Keyword keyword)
{
    return keyword == Keyword::Left || keyword == Keyword::Right || keyword == Keyword::Center;
}

bool isVertical(Keyword keyword)
{
    return keyword == Keyword::Top || keyword == Keyword::Bottom || keyword == Keyword::Center;
}

bool consumePositionPart(ValueStream& stream, PositionPart& part)
{
    const Token& token = stream.peek();
    if (token.type == TokenType::Ident) {
        Keyword keyword = lookupKeyword(token.value);
        if (!isPositionKeyword(keyword))
            return false;
        stream.next();
        part.keyword = keyword;
        part.offset = Value();
        return true;
    }
    LengthOptions options;
    options.allowPercent = true;
    if (!consumeLength(stream, part.offset, options))
        return false;
    part.keyword = Keyword::Invalid;
    return true;
}

Value positionValue(Arena& arena, Keyword keyword, const Value* offset)
{
    switch (keyword) {
    case Keyword::Center:
        return Value::dimension(50, Unit::Percent);
    case Keyword::Right:
    case Keyword::Bottom:
        return offset ? complementPercentage(arena, *offset) : Value::dimension(100, Unit::Percent);
    default:
        return offset ? *offset : Value::dimension(0, Unit::Percent);
    }
}

bool resolvePosition(Arena& arena, const PositionPart* parts, u32 count, Value& x, Value& y)
{
    if (count == 1) {
        const PositionPart& part = parts[0];
        if (part.keyword == Keyword::Invalid) {
            x = part.offset;
            y = Value::dimension(50, Unit::Percent);
        } else if (part.keyword == Keyword::Top || part.keyword == Keyword::Bottom) {
            x = Value::dimension(50, Unit::Percent);
            y = positionValue(arena, part.keyword, nullptr);
        } else {
            x = positionValue(arena, part.keyword, nullptr);
            y = Value::dimension(50, Unit::Percent);
        }
        return true;
    }
    if (count == 2) {
        const PositionPart* first = &parts[0];
        const PositionPart* second = &parts[1];
        bool firstKeyword = first->keyword != Keyword::Invalid;
        bool secondKeyword = second->keyword != Keyword::Invalid;
        if (firstKeyword && secondKeyword) {
            if (first->keyword == Keyword::Top || first->keyword == Keyword::Bottom || second->keyword == Keyword::Left || second->keyword == Keyword::Right) {
                const PositionPart* swap = first;
                first = second;
                second = swap;
            }
            if (!isHorizontal(first->keyword) || !isVertical(second->keyword))
                return false;
            x = positionValue(arena, first->keyword, nullptr);
            y = positionValue(arena, second->keyword, nullptr);
            return true;
        }
        if (firstKeyword && !isHorizontal(first->keyword))
            return false;
        if (secondKeyword && !isVertical(second->keyword))
            return false;
        x = firstKeyword ? positionValue(arena, first->keyword, nullptr) : first->offset;
        y = secondKeyword ? positionValue(arena, second->keyword, nullptr) : second->offset;
        return true;
    }
    struct Group {
        Keyword keyword;
        const Value* offset;
    };
    Group groups[2];
    u32 groupCount = 0;
    u32 offsets = 0;
    for (u32 index = 0; index < count;) {
        if (parts[index].keyword == Keyword::Invalid || groupCount == 2)
            return false;
        Group& group = groups[groupCount++];
        group.keyword = parts[index].keyword;
        group.offset = nullptr;
        ++index;
        if (index < count && parts[index].keyword == Keyword::Invalid) {
            if (group.keyword == Keyword::Center)
                return false;
            group.offset = &parts[index].offset;
            ++offsets;
            ++index;
        }
    }
    if (groupCount != 2 || offsets != count - 2)
        return false;
    if (groups[0].keyword == Keyword::Top || groups[0].keyword == Keyword::Bottom || groups[1].keyword == Keyword::Left || groups[1].keyword == Keyword::Right) {
        Group swap = groups[0];
        groups[0] = groups[1];
        groups[1] = swap;
    }
    if (!isHorizontal(groups[0].keyword) || !isVertical(groups[1].keyword))
        return false;
    x = positionValue(arena, groups[0].keyword, groups[0].offset);
    y = positionValue(arena, groups[1].keyword, groups[1].offset);
    return true;
}

}

bool consumePosition(ValueStream& stream, Value& x, Value& y, bool allowThreeValue)
{
    PositionPart parts[4];
    u32 marks[5];
    marks[0] = stream.mark();
    u32 count = 0;
    while (count < 4 && consumePositionPart(stream, parts[count])) {
        ++count;
        marks[count] = stream.mark();
    }
    for (u32 used = count; used > 0; --used) {
        if (used == 3 && !allowThreeValue)
            continue;
        if (resolvePosition(stream.arena(), parts, used, x, y)) {
            stream.reset(marks[used]);
            return true;
        }
    }
    stream.reset(marks[0]);
    return false;
}

}
