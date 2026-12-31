#include "webgl/shader_parser.h"

#include <float.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

namespace mh::webgl {

namespace {

constexpr u32 kEqualityPrecedence = 7;

u32 precedenceOf(Symbol symbol, bool old)
{
    switch (symbol) {
    case Symbol::Or: return 1;
    case Symbol::Xor: return 2;
    case Symbol::And: return 3;
    case Symbol::BitOr: return old ? 0 : 4;
    case Symbol::BitXor: return old ? 0 : 5;
    case Symbol::BitAnd: return old ? 0 : 6;
    case Symbol::Equal:
    case Symbol::NotEqual: return kEqualityPrecedence;
    case Symbol::Less:
    case Symbol::Greater:
    case Symbol::LessEqual:
    case Symbol::GreaterEqual: return 8;
    case Symbol::ShiftLeft:
    case Symbol::ShiftRight: return old ? 0 : 9;
    case Symbol::Plus:
    case Symbol::Minus: return 10;
    case Symbol::Star:
    case Symbol::Slash: return 11;
    case Symbol::Percent: return old ? 0 : 11;
    default: return 0;
    }
}

Symbol operationOf(Symbol assignment)
{
    switch (assignment) {
    case Symbol::AddAssign: return Symbol::Plus;
    case Symbol::SubtractAssign: return Symbol::Minus;
    case Symbol::MultiplyAssign: return Symbol::Star;
    case Symbol::DivideAssign: return Symbol::Slash;
    case Symbol::RemainderAssign: return Symbol::Percent;
    case Symbol::AndAssign: return Symbol::BitAnd;
    case Symbol::OrAssign: return Symbol::BitOr;
    case Symbol::XorAssign: return Symbol::BitXor;
    case Symbol::ShiftLeftAssign: return Symbol::ShiftLeft;
    case Symbol::ShiftRightAssign: return Symbol::ShiftRight;
    default: return Symbol::None;
    }
}

bool isAssignment(Symbol symbol)
{
    return symbol == Symbol::Assign || operationOf(symbol) != Symbol::None;
}

double wrapped(Basic basic, double value)
{
    if (basic == Basic::Int)
        return static_cast<i32>(static_cast<u32>(static_cast<i64>(value)));
    if (basic == Basic::Uint)
        return static_cast<u32>(static_cast<i64>(value));
    if (basic == Basic::Bool)
        return value != 0;
    return static_cast<float>(value);
}

double converted(Basic from, Basic to, double value)
{
    if (to == Basic::Bool)
        return value != 0;
    if (from == Basic::Float && (to == Basic::Int || to == Basic::Uint))
        return isfinite(value) ? wrapped(to, trunc(clamp(value, -9e15, 9e15))) : 0;
    return wrapped(to, value);
}

double folded(Symbol operation, Basic basic, double left, double right)
{
    const i64 a = basic == Basic::Float ? 0 : static_cast<i64>(left);
    const i64 b = basic == Basic::Float ? 0 : static_cast<i64>(right);
    switch (operation) {
    case Symbol::Plus: return left + right;
    case Symbol::Minus: return left - right;
    case Symbol::Star: return basic == Basic::Float ? left * right : static_cast<double>(static_cast<i64>(static_cast<u64>(a) * static_cast<u64>(b)) & 0xffffffffll);
    case Symbol::Slash: return basic == Basic::Float ? left / right : b ? static_cast<double>(a / b) : 0;
    case Symbol::Percent: return b ? static_cast<double>(a % b) : 0;
    case Symbol::BitAnd: return static_cast<double>(a & b);
    case Symbol::BitOr: return static_cast<double>(a | b);
    case Symbol::BitXor: return static_cast<double>(a ^ b);
    case Symbol::ShiftLeft: return static_cast<double>(static_cast<i64>(static_cast<u32>(a) << (b & 31)));
    case Symbol::ShiftRight: return static_cast<double>(a >> (b & 31));
    default: return 0;
    }
}

bool containsSampler(const Type& type)
{
    return type.isSampler() || (type.structure && type.structure->hasSampler);
}

bool containsArray(const Type& type)
{
    return type.isArray() || (type.structure && type.structure->hasArray);
}

struct FoldedFunction {
    const char* name;
    double (*one)(double);
    double (*two)(double, double);
};

double foldRadians(double value) { return value * (M_PI / 180); }
double foldDegrees(double value) { return value * (180 / M_PI); }
double foldSign(double value) { return value > 0 ? 1 : value < 0 ? -1 : 0; }
double foldFraction(double value) { return value - floor(value); }
double foldInverseRoot(double value) { return 1 / sqrt(value); }
double foldModulo(double left, double right) { return left - right * floor(left / right); }
double foldMinimum(double left, double right) { return right < left ? right : left; }
double foldMaximum(double left, double right) { return left < right ? right : left; }
double foldStep(double edge, double value) { return value < edge ? 0 : 1; }

constexpr FoldedFunction kFoldedFunctions[] = {
    { "abs", fabs, nullptr },
    { "sign", foldSign, nullptr },
    { "floor", floor, nullptr },
    { "ceil", ceil, nullptr },
    { "fract", foldFraction, nullptr },
    { "sqrt", sqrt, nullptr },
    { "inversesqrt", foldInverseRoot, nullptr },
    { "exp", exp, nullptr },
    { "exp2", exp2, nullptr },
    { "log", log, nullptr },
    { "log2", log2, nullptr },
    { "sin", sin, nullptr },
    { "cos", cos, nullptr },
    { "tan", tan, nullptr },
    { "asin", asin, nullptr },
    { "acos", acos, nullptr },
    { "atan", atan, atan2 },
    { "radians", foldRadians, nullptr },
    { "degrees", foldDegrees, nullptr },
    { "pow", nullptr, pow },
    { "mod", nullptr, foldModulo },
    { "min", nullptr, foldMinimum },
    { "max", nullptr, foldMaximum },
    { "step", nullptr, foldStep },
};

}

bool ShaderParser::constantInteger(const Expression& expression, i64& value) const
{
    if (!expression.value || !expression.type.isScalar() || !expression.type.isInteger())
        return false;
    value = static_cast<i64>(expression.value[0]);
    return true;
}

bool ShaderParser::write(const Expression& target, const Token& where)
{
    if (!target.assignable || !target.root)
        return failAt(where, "expression cannot be assigned");
    ++m_sideEffects;
    ShaderSymbol& symbol = *target.root;
    if (symbol.loopIndex)
        return failAt(where, "loop index cannot be changed inside the loop");
    switch (symbol.storage) {
    case Storage::Constant:
    case Storage::ParameterConstant:
        return failAt(where, "constant cannot be changed");
    case Storage::Attribute:
    case Storage::VaryingInput:
        return failAt(where, "shader input cannot be changed");
    case Storage::Uniform:
        return failAt(where, "uniform cannot be changed");
    case Storage::ReadOnlyBuiltin:
        return failAt(where, "built-in variable is read-only");
    default:
        break;
    }
    if (m_inGlobalInitializer)
        return failAt(where, "assignment is not allowed in a global initializer");
    symbol.written = true;
    return true;
}

bool ShaderParser::expression(Expression& result)
{
    if (!assignment(result))
        return false;
    while (at(Symbol::Comma)) {
        const Token& comma = token();
        advance();
        Expression next;
        if (!assignment(next))
            return false;
        if (containsArray(result.type) || containsArray(next.type) || result.type.basic == Basic::Void || next.type.basic == Basic::Void) {
            if (!m_old || containsArray(next.type) || containsArray(result.type))
                return failAt(comma, "invalid operand of the sequence operator");
        }
        const bool constant = m_old && result.constant && next.constant;
        const bool constantIndex = m_old && result.constantIndex && next.constantIndex;
        next.constant = constant;
        next.constantIndex = constantIndex;
        if (!constant)
            next.value = nullptr;
        next.assignable = false;
        next.ranged = false;
        result = next;
    }
    return true;
}

bool ShaderParser::assignment(Expression& result)
{
    Nesting nesting(*this);
    if (!nesting.allowed())
        return false;
    if (!ternary(result))
        return false;
    const Token& operation = token();
    if (!isAssignment(operation.symbol))
        return true;
    if (m_old && !operation.is(Symbol::Assign)) {
        const Symbol plain = operationOf(operation.symbol);
        if (plain != Symbol::Plus && plain != Symbol::Minus && plain != Symbol::Star && plain != Symbol::Slash)
            return fail("operator is reserved");
    }
    advance();
    Expression value;
    if (!assignment(value) || !write(result, operation))
        return false;
    Type produced = value.type;
    if (operation.is(Symbol::Assign)) {
        if (containsSampler(value.type) || (m_old && containsArray(value.type)))
            return failAt(operation, "this type cannot be assigned");
    } else if (!resultOfArithmetic(operationOf(operation.symbol), result.type, value.type, produced)) {
        return failAt(operation, "operands have incompatible types");
    }
    if (!(produced == result.type) || produced.basic == Basic::Void)
        return failAt(operation, "assigned value has a different type");
    Expression assigned;
    assigned.type = result.type;
    result = assigned;
    return true;
}

bool ShaderParser::ternary(Expression& result)
{
    if (!binary(result, 1))
        return false;
    if (!at(Symbol::Question))
        return true;
    const Token& question = token();
    if (!result.type.isBoolean())
        return failAt(question, "condition must be a boolean");
    advance();
    Expression first, second;
    if (!expression(first) || !expect(Symbol::Colon, "expected ':'") || !assignment(second))
        return false;
    if (!(first.type == second.type))
        return failAt(question, "results have different types");
    if (first.type.basic == Basic::Void || containsSampler(first.type) || containsArray(first.type))
        return failAt(question, "this type cannot be used in a conditional expression");
    Expression chosen;
    chosen.type = first.type;
    chosen.constant = result.constant && first.constant && second.constant;
    chosen.constantIndex = result.constantIndex && first.constantIndex && second.constantIndex;
    if (chosen.constant && result.value)
        chosen.value = result.value[0] ? first.value : second.value;
    if (first.ranged && second.ranged) {
        chosen.ranged = true;
        chosen.low = min(first.low, second.low);
        chosen.high = max(first.high, second.high);
    }
    result = chosen;
    return true;
}

bool ShaderParser::resultOfArithmetic(Symbol operation, const Type& left, const Type& right, Type& result) const
{
    if (left.isArray() || right.isArray() || !left.isNumeric() || !right.isNumeric())
        return false;
    const bool shift = operation == Symbol::ShiftLeft || operation == Symbol::ShiftRight;
    const bool bitwise = shift || operation == Symbol::BitAnd || operation == Symbol::BitOr || operation == Symbol::BitXor || operation == Symbol::Percent;
    if (bitwise && (!left.isInteger() || !right.isInteger()))
        return false;
    if (shift) {
        result = left.element();
        return right.isScalar() || left.rows == right.rows;
    }
    if (left.basic != right.basic)
        return false;
    if (operation == Symbol::Star && (left.isMatrix() || right.isMatrix()) && !left.isScalar() && !right.isScalar()) {
        if (left.isMatrix() && right.isMatrix()) {
            if (left.columns != right.rows)
                return false;
            result = Type::matrix(right.columns, left.rows);
        } else if (left.isMatrix()) {
            if (left.columns != right.rows)
                return false;
            result = Type::vector(Basic::Float, left.rows);
        } else {
            if (left.rows != right.rows)
                return false;
            result = Type::vector(Basic::Float, right.columns);
        }
        return true;
    }
    if (left.isScalar()) {
        result = right;
        return true;
    }
    result = left;
    return right.isScalar() || (left.columns == right.columns && left.rows == right.rows);
}

bool ShaderParser::combine(const Token& operation, const Expression& left, const Expression& right, Expression& result)
{
    Expression combined;
    combined.constant = left.constant && right.constant;
    combined.constantIndex = left.constantIndex && right.constantIndex;
    const bool known = combined.constant && left.value && right.value;
    switch (operation.symbol) {
    case Symbol::Or:
    case Symbol::And:
    case Symbol::Xor:
        if (!left.type.isBoolean() || !right.type.isBoolean())
            return failAt(operation, "logical operands must be booleans");
        combined.type = Type::scalar(Basic::Bool);
        if (known) {
            const bool a = left.value[0] != 0, b = right.value[0] != 0;
            double* const value = newValue(1);
            value[0] = operation.is(Symbol::Or) ? a || b : operation.is(Symbol::And) ? a && b : a != b;
            combined.value = value;
        }
        break;
    case Symbol::Equal:
    case Symbol::NotEqual:
        if (!(left.type == right.type) || left.type.basic == Basic::Void || containsSampler(left.type) || (m_old && containsArray(left.type)))
            return failAt(operation, "operands cannot be compared");
        combined.type = Type::scalar(Basic::Bool);
        if (known && !left.type.structure && !left.type.isArray()) {
            bool same = true;
            for (u32 index = 0; index < left.type.components(); ++index)
                same &= left.value[index] == right.value[index];
            double* const value = newValue(1);
            value[0] = same == operation.is(Symbol::Equal);
            combined.value = value;
        }
        break;
    case Symbol::Less:
    case Symbol::Greater:
    case Symbol::LessEqual:
    case Symbol::GreaterEqual:
        if (!left.type.isScalar() || !(left.type == right.type) || !left.type.isNumeric())
            return failAt(operation, "relational operands must be numbers of the same type");
        combined.type = Type::scalar(Basic::Bool);
        if (known) {
            const double a = left.value[0], b = right.value[0];
            double* const value = newValue(1);
            value[0] = operation.is(Symbol::Less) ? a < b : operation.is(Symbol::Greater) ? a > b : operation.is(Symbol::LessEqual) ? a <= b : a >= b;
            combined.value = value;
        }
        break;
    default:
        if (!resultOfArithmetic(operation.symbol, left.type, right.type, combined.type))
            return failAt(operation, "operands have incompatible types");
        combined.type.precision = max(left.type.precision, right.type.precision);
        if (known && !combined.type.isMatrix() && !left.type.isMatrix() && !right.type.isMatrix()) {
            const u32 count = combined.type.components();
            double* const value = newValue(count);
            for (u32 index = 0; index < count; ++index) {
                value[index] = wrapped(combined.type.basic, folded(operation.symbol, combined.type.basic,
                    left.value[left.type.isScalar() ? 0 : index], right.value[right.type.isScalar() ? 0 : index]));
            }
            combined.value = value;
        }
        if (left.ranged && right.ranged && combined.type.isScalar() && combined.type.basic == Basic::Int) {
            const double corners[] = {
                folded(operation.symbol, Basic::Float, left.low, right.low), folded(operation.symbol, Basic::Float, left.low, right.high),
                folded(operation.symbol, Basic::Float, left.high, right.low), folded(operation.symbol, Basic::Float, left.high, right.high),
            };
            combined.ranged = operation.is(Symbol::Plus) || operation.is(Symbol::Minus) || operation.is(Symbol::Star);
            combined.low = combined.high = corners[0];
            for (const double corner : corners) {
                combined.low = min(combined.low, corner);
                combined.high = max(combined.high, corner);
            }
            combined.ranged &= fabs(combined.low) < 1e9 && fabs(combined.high) < 1e9;
        }
        break;
    }
    result = combined;
    return true;
}

bool ShaderParser::binary(Expression& result, u32 precedence)
{
    const u32 start = m_position;
    if (!unary(result))
        return false;
    while (true) {
        const u32 position = m_position;
        const Token& operation = token();
        const u32 found = precedenceOf(operation.symbol, m_old);
        if (!found) {
            if (m_old && (at(Symbol::BitAnd) || at(Symbol::BitOr) || at(Symbol::BitXor) || at(Symbol::ShiftLeft) || at(Symbol::ShiftRight) || at(Symbol::Percent)))
                return fail("operator is reserved");
            return true;
        }
        if (found < precedence)
            return true;
        advance();
        Expression right;
        const u32 depth = result.depth, sideEffects = m_sideEffects;
        if (!binary(right, found + 1) || !combine(operation, result, right, result))
            return false;
        result.depth = max(depth, right.depth) + 1;
        if (result.depth > kMaximumExpressionDepth)
            return failAt(operation, "expression is too complex");
        if (sideEffects != m_sideEffects && !m_inGlobalInitializer && (operation.is(Symbol::Or) || operation.is(Symbol::And)))
            unfoldLogic(operation, start, position);
    }
}

bool ShaderParser::unary(Expression& result)
{
    const Token& operation = token();
    if (!at(Symbol::Plus) && !at(Symbol::Minus) && !at(Symbol::Not) && !at(Symbol::BitNot) && !at(Symbol::Increment) && !at(Symbol::Decrement))
        return postfix(result);
    Nesting nesting(*this);
    if (!nesting.allowed())
        return false;
    advance();
    if (!unary(result))
        return false;
    if (operation.is(Symbol::Increment) || operation.is(Symbol::Decrement)) {
        if (!result.type.isNumeric() || result.type.isArray())
            return failAt(operation, "operand must be a number");
        if (!write(result, operation))
            return false;
        Expression changed;
        changed.type = result.type;
        result = changed;
        return true;
    }
    if (operation.is(Symbol::Not)) {
        if (!result.type.isBoolean())
            return failAt(operation, "operand must be a boolean");
    } else if (operation.is(Symbol::BitNot)) {
        if (m_old || !result.type.isInteger() || result.type.isArray())
            return failAt(operation, "operand must be an integer");
    } else if (!result.type.isNumeric() || result.type.isArray()) {
        return failAt(operation, "operand must be a number");
    }
    Expression computed;
    computed.type = result.type;
    computed.constant = result.constant;
    computed.constantIndex = result.constantIndex;
    if (result.value && !result.type.structure) {
        const u32 count = result.type.components();
        double* const value = newValue(count);
        for (u32 index = 0; index < count; ++index) {
            const double source = result.value[index];
            value[index] = wrapped(result.type.basic, operation.is(Symbol::Not) ? !source : operation.is(Symbol::Minus) ? -source
                : operation.is(Symbol::BitNot) ? static_cast<double>(~static_cast<i64>(source)) : source);
        }
        computed.value = value;
    }
    if (result.ranged && (operation.is(Symbol::Minus) || operation.is(Symbol::Plus))) {
        const bool negative = operation.is(Symbol::Minus);
        computed.ranged = true;
        computed.low = negative ? -result.high : result.low;
        computed.high = negative ? -result.low : result.high;
    }
    result = computed;
    return true;
}

bool ShaderParser::postfix(Expression& result)
{
    if (!primary(result))
        return false;
    while (true) {
        const Token& operation = token();
        if (at(Symbol::LeftBracket)) {
            if (!index(result))
                return false;
        } else if (at(Symbol::Dot)) {
            if (!member(result))
                return false;
        } else if (at(Symbol::Increment) || at(Symbol::Decrement)) {
            if (!result.type.isNumeric() || result.type.isArray())
                return fail("operand must be a number");
            if (!write(result, operation))
                return false;
            advance();
            Expression changed;
            changed.type = result.type;
            result = changed;
        } else {
            return true;
        }
    }
}

bool ShaderParser::literal(Expression& result)
{
    const Token& number = token();
    constexpr usize kDriverDigits = 64;
    Vector<char, Pool::Script> copy;
    copy.append(number.text.data(), number.text.length());
    copy.push(0);
    const char* const digits = copy.data();
    double* const value = newValue(1);
    if (number.kind == TokenKind::Float) {
        result.type = Type::scalar(Basic::Float);
        value[0] = clamp(strtod(digits, nullptr), -static_cast<double>(FLT_MAX), static_cast<double>(FLT_MAX));
        if (value[0] == static_cast<double>(FLT_MAX))
            insertBefore(m_position, "3.402823466e38"), cut(m_position, m_position + 1);
        else if (number.text.length() > kDriverDigits)
            shorten(value[0]);
    } else if (number.kind == TokenKind::Integer || number.kind == TokenKind::Unsigned) {
        if (number.kind == TokenKind::Unsigned && m_old)
            return fail("unsigned numbers are not supported");
        char* end = nullptr;
        const unsigned long long parsed = strtoull(digits, &end, 0);
        const bool complete = !*end || ((*end | 0x20) == 'u' && !end[1]);
        if (!complete || parsed > 0xffffffffull)
            return fail("invalid integer");
        const bool isUnsigned = number.kind == TokenKind::Unsigned;
        result.type = Type::scalar(isUnsigned ? Basic::Uint : Basic::Int);
        value[0] = isUnsigned ? static_cast<double>(parsed) : static_cast<double>(static_cast<i32>(static_cast<u32>(parsed)));
        result.ranged = !isUnsigned;
        result.low = result.high = value[0];
    } else {
        return fail("expected a number");
    }
    result.value = value;
    result.constant = result.constantIndex = true;
    advance();
    return true;
}

bool ShaderParser::primary(Expression& result)
{
    const Token& first = token();
    if (first.kind == TokenKind::Integer || first.kind == TokenKind::Unsigned || first.kind == TokenKind::Float)
        return literal(result);
    if (take(Symbol::LeftParen)) {
        if (!expression(result) || !expect(Symbol::RightParen, "expected ')'"))
            return false;
        return true;
    }
    if (!first.isIdentifier())
        return fail("syntax error");
    if (atWord("true") || atWord("false")) {
        double* const value = newValue(1);
        value[0] = atWord("true");
        result.type = Type::scalar(Basic::Bool);
        result.value = value;
        result.constant = result.constantIndex = true;
        advance();
        return true;
    }
    if (startsType()) {
        if (atWord("struct") || !(ahead().is(Symbol::LeftParen) || (!m_old && ahead().is(Symbol::LeftBracket))))
            return fail("syntax error");
        return constructor(result);
    }
    if (isReservedWord(first.text, m_input.version))
        return fail("reserved word");
    if (ahead().is(Symbol::LeftParen))
        return functionCall(result);
    ShaderSymbol* const symbol = find(first.text);
    if (!symbol) {
        if (!first.text.startsWith("gl_") && !first.text.startsWith("webgl_") && !first.text.startsWith("_webgl_"))
            return fail("undeclared name");
        return fail("unknown reserved name");
    }
    if (symbol->kind != ShaderSymbol::Kind::Variable)
        return fail("name is not a variable");
    if (m_inGlobalInitializer && (symbol->storage == Storage::Attribute || symbol->storage == Storage::VaryingInput || symbol->storage == Storage::VaryingOutput
            || symbol->storage == Storage::ReadOnlyBuiltin || symbol->storage == Storage::WritableBuiltin))
        return fail("shader input cannot be used in a global initializer");
    use(*symbol);
    if (symbol == m_fragmentColor || symbol == m_fragmentData) {
        if (m_fragmentColor && m_fragmentData && m_fragmentColor->used && m_fragmentData->used)
            return fail("gl_FragColor and gl_FragData cannot be used together");
    }
    advance();
    result.type = symbol->type;
    result.root = symbol;
    result.assignable = true;
    result.constant = symbol->storage == Storage::Constant;
    result.constantIndex = result.constant || symbol->loopIndex;
    result.value = symbol->value;
    if (symbol->ranged) {
        result.ranged = true;
        result.low = symbol->low;
        result.high = symbol->high;
    } else if (result.value && result.type == Type::scalar(Basic::Int)) {
        result.ranged = true;
        result.low = result.high = result.value[0];
    }
    return true;
}

bool ShaderParser::index(Expression& result)
{
    const u32 open = m_position;
    const Token& bracket = token();
    advance();
    Expression position;
    if (!expression(position))
        return false;
    const u32 close = m_position;
    if (!expect(Symbol::RightBracket, "expected ']' after an index"))
        return false;
    if (!position.type.isScalar() || !position.type.isInteger())
        return failAt(bracket, "index must be an integer");
    u32 size = 0;
    Type element = result.type.element();
    if (result.type.isArray()) {
        size = result.type.elements;
    } else if (result.type.isMatrix()) {
        size = result.type.columns;
        element = Type::vector(Basic::Float, result.type.rows);
        element.precision = result.type.precision;
    } else if (result.type.isVector()) {
        size = result.type.rows;
        element.rows = 1;
    } else {
        return failAt(bracket, "value cannot be indexed");
    }
    i64 constant = 0;
    const bool known = position.constant && constantInteger(position, constant);
    if (known && (constant < 0 || constant >= static_cast<i64>(size)))
        return failAt(bracket, "index is out of range");
    const Storage storage = result.root ? result.root->storage : Storage::Temporary;
    if (m_old && !position.constantIndex) {
        const bool vertexUniform = storage == Storage::Uniform && m_options.stage == ShaderStage::Vertex && !containsSampler(result.type);
        if (!vertexUniform)
            return failAt(bracket, "index must be a constant or a loop index");
    }
    if (!m_old && !position.constant) {
        if (containsSampler(result.type))
            return failAt(bracket, "sampler index must be constant");
        if (storage == Storage::FragmentOutput)
            return failAt(bracket, "fragment output index must be constant");
        if (result.root && result.root->block && result.root->block->elements && result.root->type == result.type)
            return failAt(bracket, "uniform block index must be constant");
    }
    if (storage == Storage::WritableBuiltin && result.root == m_fragmentData && !position.constant)
        return failAt(bracket, "gl_FragData index must be constant");
    const bool inside = known || (position.ranged && position.low >= 0 && position.high < size);
    if (!inside) {
        char limit[48];
        if (m_old) {
            insertAfter(open, "int(clamp(float(");
            const int length = snprintf(limit, sizeof(limit), "),0.0,%u.0))", size - 1);
            insertBefore(close, StringView(m_arena.copyString(limit, static_cast<usize>(length)), static_cast<usize>(length)));
        } else {
            const bool isUnsigned = position.type.basic == Basic::Uint;
            insertAfter(open, "clamp(");
            const int length = snprintf(limit, sizeof(limit), isUnsigned ? ",0u,%uu)" : ",0,%u)", size - 1);
            insertBefore(close, StringView(m_arena.copyString(limit, static_cast<usize>(length)), static_cast<usize>(length)));
        }
    }
    Expression selected;
    selected.type = element;
    selected.root = result.root;
    selected.assignable = result.assignable;
    selected.constant = result.constant && position.constant;
    selected.constantIndex = result.constantIndex && position.constantIndex;
    if (known && result.value && !result.type.isArray() && !result.type.isMatrix()) {
        double* const value = newValue(1);
        value[0] = result.value[constant];
        selected.value = value;
    }
    result = selected;
    return true;
}

bool ShaderParser::member(Expression& result)
{
    advance();
    const Token& name = token();
    if (!name.isIdentifier())
        return fail("expected a member name");
    advance();
    if (!m_old && at(Symbol::LeftParen) && name.text == StringView("length")) {
        advance();
        if (!result.type.isArray())
            return failAt(name, "length applies only to arrays");
        Expression length;
        length.type = Type::scalar(Basic::Int);
        double* const value = newValue(1);
        value[0] = length.low = length.high = result.type.elements;
        length.value = value;
        length.constant = length.constantIndex = length.ranged = true;
        result = length;
        return expect(Symbol::RightParen, "expected ')'");
    }
    if (result.type.isArray())
        return failAt(name, "array has no members");
    Expression selected;
    selected.root = result.root;
    selected.assignable = result.assignable;
    selected.constant = result.constant;
    selected.constantIndex = result.constantIndex;
    if (result.type.structure) {
        for (u32 index = 0; index < result.type.structure->count; ++index) {
            const Field& field = result.type.structure->fields[index];
            if (field.name == name.text) {
                selected.type = field.type;
                result = selected;
                return true;
            }
        }
        return failAt(name, "structure has no such member");
    }
    if (!result.type.isVector())
        return failAt(name, "value has no members");
    const usize count = name.text.length();
    if (count > 4)
        return failAt(name, "invalid vector member");
    constexpr const char* sets[] = { "xyzw", "rgba", "stpq" };
    u32 components[4] {};
    const char* set = nullptr;
    for (const char* candidate : sets) {
        if (strchr(candidate, name.text[0]))
            set = candidate;
    }
    u32 seen = 0;
    for (usize index = 0; index < count; ++index) {
        const char* const found = set ? strchr(set, name.text[index]) : nullptr;
        if (!found || !name.text[index] || found - set >= result.type.rows)
            return failAt(name, "invalid vector member");
        components[index] = static_cast<u32>(found - set);
        if (seen & (1u << components[index]))
            selected.assignable = false;
        seen |= 1u << components[index];
    }
    selected.type = result.type;
    selected.type.rows = static_cast<u8>(count);
    if (result.value) {
        double* const value = newValue(static_cast<u32>(count));
        for (usize index = 0; index < count; ++index)
            value[index] = result.value[components[index]];
        selected.value = value;
    }
    result = selected;
    return true;
}

bool ShaderParser::readArguments(Vector<Expression, Pool::Script>& arguments)
{
    if (!expect(Symbol::LeftParen, "expected '('"))
        return false;
    if (atWord("void") && ahead().is(Symbol::RightParen))
        advance();
    if (take(Symbol::RightParen))
        return true;
    do {
        Expression argument;
        if (!assignment(argument))
            return false;
        arguments.push(argument);
    } while (take(Symbol::Comma));
    return expect(Symbol::RightParen, "expected ')' after arguments");
}

bool ShaderParser::functionCall(Expression& result)
{
    const Token& name = token();
    advance();
    Vector<Expression, Pool::Script> arguments;
    if (!readArguments(arguments))
        return false;
    for (const Expression& argument : arguments) {
        if (argument.type.basic == Basic::Void)
            return failAt(name, "argument has no value");
    }
    bool matched = false;
    if (!callUser(name, arguments, result, matched))
        return false;
    return matched || callBuiltin(name, arguments, result);
}

bool ShaderParser::callUser(const Token& name, const Vector<Expression, Pool::Script>& arguments, Expression& result, bool& matched)
{
    ShaderSymbol** const found = m_symbols.find(name.text);
    if (!found)
        return true;
    if ((*found)->kind != ShaderSymbol::Kind::Function)
        return failAt(name, "name is not a function");
    for (ShaderFunction* function = (*found)->functions; function; function = function->next) {
        bool same = function->parameterCount == arguments.size();
        for (u32 index = 0; same && index < function->parameterCount; ++index)
            same = function->parameters[index].type == arguments[index].type;
        if (!same)
            continue;
        ++m_sideEffects;
        if (m_inGlobalInitializer)
            return failAt(name, "functions cannot be called in a global initializer");
        for (u32 index = 0; index < function->parameterCount; ++index) {
            const Storage storage = function->parameters[index].storage;
            if ((storage == Storage::ParameterOut || storage == Storage::ParameterInOut) && !write(arguments[index], name))
                return false;
        }
        if (m_function) {
            auto* call = m_arena.make<ShaderFunction::Call>();
            call->target = function;
            call->next = m_function->calls;
            m_function->calls = call;
        }
        result = {};
        result.type = function->result;
        matched = true;
        return true;
    }
    return true;
}

bool ShaderParser::callBuiltin(const Token& name, const Vector<Expression, Pool::Script>& arguments, Expression& result)
{
    const BuiltinRange range = builtinFunctions(name.text);
    if (range.first == range.last)
        return failAt(name, "unknown function");
    constexpr u32 maximumArguments = 8;
    if (arguments.size() > maximumArguments)
        return failAt(name, "no matching function");
    Type types[maximumArguments];
    for (usize index = 0; index < arguments.size(); ++index)
        types[index] = arguments[index].type;
    const u32 count = static_cast<u32>(arguments.size());
    const BuiltinFunction* function = nullptr;
    Type produced;
    for (const BuiltinFunction* candidate = range.first; candidate != range.last; ++candidate) {
        if (!(candidate->availability & (m_old ? kInVersion100 : kInVersion300))
            || ((candidate->availability & kOnlyVertex) && m_options.stage != ShaderStage::Vertex)
            || ((candidate->availability & kOnlyFragment) && m_options.stage != ShaderStage::Fragment)
            || ((candidate->availability & kNeedsDerivatives) && !(m_input.enabledExtensions & kStandardDerivatives))
            || ((candidate->availability & kNeedsTextureLod) && !(m_input.enabledExtensions & kShaderTextureLod)))
            continue;
        if (matchesBuiltin(*candidate, types, count, produced)) {
            function = candidate;
            break;
        }
    }
    if (!function)
        return failAt(name, "no matching function");
    const bool texturing = name.text.startsWith("texture") || name.text.startsWith("texel");
    if (texturing && m_inGlobalInitializer)
        return failAt(name, "textures cannot be read in a global initializer");
    for (u32 index = 0; index < count; ++index) {
        const char code = function->signature[index + 1];
        if (code == 'G' && !write(arguments[index], name))
            return false;
        if (code == 'P' || code == 'Q') {
            if (!arguments[index].constant)
                return failAt(name, "texture offset must be constant");
            for (u32 component = 0; arguments[index].value && component < types[index].components(); ++component) {
                const double offset = arguments[index].value[component];
                if (offset < m_options.limits.minimumTexelOffset || offset > m_options.limits.maximumTexelOffset)
                    return failAt(name, "texture offset is out of range");
            }
        }
    }
    Expression call;
    call.type = produced;
    call.constant = call.constantIndex = !texturing && !name.text.startsWith("dFd") && name.text != StringView("fwidth");
    bool known = true;
    for (const Expression& argument : arguments) {
        call.type.precision = max(call.type.precision, argument.type.precision);
        call.constant &= argument.constant;
        call.constantIndex &= argument.constantIndex;
        known &= argument.value != nullptr && !argument.type.isMatrix();
    }
    if (call.constant && known) {
        const u32 size = produced.components();
        for (const FoldedFunction& folding : kFoldedFunctions) {
            if (name.text != StringView::fromCString(folding.name) || (count == 1 ? !folding.one : count != 2 || !folding.two))
                continue;
            double* const value = newValue(size);
            for (u32 component = 0; component < size; ++component) {
                const double first = arguments[0].value[types[0].isScalar() ? 0 : component];
                value[component] = wrapped(produced.basic, count == 1 ? folding.one(first) : folding.two(first, arguments[1].value[types[1].isScalar() ? 0 : component]));
            }
            call.value = value;
        }
        if (name.text == StringView("clamp")) {
            double* const value = newValue(size);
            for (u32 component = 0; component < size; ++component) {
                const u32 bound = types[1].isScalar() ? 0 : component;
                value[component] = min(max(arguments[0].value[component], arguments[1].value[bound]), arguments[2].value[bound]);
            }
            call.value = value;
        }
    }
    result = call;
    return true;
}

bool ShaderParser::constructor(Expression& result)
{
    const Token& where = token();
    Type type;
    if (!readTypeSpecifier(type, false))
        return false;
    Vector<Expression, Pool::Script> arguments;
    return readArguments(arguments) && constructValue(where, type, arguments, result);
}

bool ShaderParser::constructValue(const Token& where, const Type& type, const Vector<Expression, Pool::Script>& arguments, Expression& result)
{
    Expression built;
    built.type = type;
    built.constant = built.constantIndex = true;
    bool known = true;
    if (arguments.isEmpty())
        return failAt(where, "constructor has no arguments");
    for (const Expression& argument : arguments) {
        built.constant &= argument.constant;
        built.constantIndex &= argument.constantIndex;
        known &= argument.value != nullptr;
        built.type.precision = type.isValue() ? max(built.type.precision, argument.type.precision) : Precision::None;
    }
    if (type.isArray()) {
        if (type.elements == ~0u)
            built.type.elements = static_cast<u32>(arguments.size());
        if (built.type.elements != arguments.size())
            return failAt(where, "wrong number of array elements");
        for (const Expression& argument : arguments) {
            if (!(argument.type == type.element()))
                return failAt(where, "array element has a different type");
        }
        result = built;
        return true;
    }
    if (type.structure) {
        if (type.structure->count != arguments.size())
            return failAt(where, "wrong number of structure members");
        if (type.structure->hasSampler || (m_old && type.structure->hasArray))
            return failAt(where, "this structure cannot be constructed");
        for (u32 index = 0; index < type.structure->count; ++index) {
            if (!(arguments[index].type == type.structure->fields[index].type))
                return failAt(where, "structure member has a different type");
        }
        result = built;
        return true;
    }
    if (!type.isValue())
        return failAt(where, "this type cannot be constructed");
    const u32 needed = type.components();
    u32 provided = 0;
    bool matrices = false;
    for (const Expression& argument : arguments) {
        if (argument.type.isArray() || !argument.type.isValue())
            return failAt(where, "invalid constructor argument");
        if (provided >= needed)
            return failAt(where, "too many constructor arguments");
        provided += argument.type.components();
        matrices |= argument.type.isMatrix();
    }
    const Expression& first = arguments[0];
    const bool single = arguments.size() == 1;
    const bool spread = single && first.type.isScalar();
    if (type.isMatrix() && matrices && !single)
        return failAt(where, "matrix cannot be combined with other arguments");
    if (provided < needed && !spread && !(type.isMatrix() && matrices))
        return failAt(where, "not enough constructor arguments");
    if (known && !type.isMatrix() && !matrices) {
        double* const value = newValue(needed);
        u32 filled = 0;
        for (const Expression& argument : arguments) {
            for (u32 component = 0; component < argument.type.components() && filled < needed; ++component)
                value[filled++] = converted(argument.type.basic, type.basic, argument.value[component]);
        }
        while (filled < needed)
            value[filled++] = value[0];
        built.value = value;
    }
    if (type == Type::scalar(Basic::Int)) {
        if (first.ranged && first.type.isScalar())
            built.ranged = true, built.low = first.low, built.high = first.high;
        else if (built.value)
            built.ranged = true, built.low = built.high = built.value[0];
    }
    result = built;
    return true;
}

}
