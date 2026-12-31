#include "webgl/shader_tokens.h"

#include <stdio.h>
#include <stdlib.h>

namespace mh::webgl {

namespace {

struct SymbolText {
    const char* text;
    Symbol symbol;
};

constexpr SymbolText kSymbols[] = {
    { "<<=", Symbol::ShiftLeftAssign },
    { ">>=", Symbol::ShiftRightAssign },
    { "++", Symbol::Increment },
    { "--", Symbol::Decrement },
    { "+=", Symbol::AddAssign },
    { "-=", Symbol::SubtractAssign },
    { "*=", Symbol::MultiplyAssign },
    { "/=", Symbol::DivideAssign },
    { "%=", Symbol::RemainderAssign },
    { "&=", Symbol::AndAssign },
    { "|=", Symbol::OrAssign },
    { "^=", Symbol::XorAssign },
    { "<<", Symbol::ShiftLeft },
    { ">>", Symbol::ShiftRight },
    { "<=", Symbol::LessEqual },
    { ">=", Symbol::GreaterEqual },
    { "==", Symbol::Equal },
    { "!=", Symbol::NotEqual },
    { "&&", Symbol::And },
    { "||", Symbol::Or },
    { "^^", Symbol::Xor },
    { "##", Symbol::DoubleHash },
    { "(", Symbol::LeftParen },
    { ")", Symbol::RightParen },
    { "[", Symbol::LeftBracket },
    { "]", Symbol::RightBracket },
    { "{", Symbol::LeftBrace },
    { "}", Symbol::RightBrace },
    { ".", Symbol::Dot },
    { ",", Symbol::Comma },
    { ";", Symbol::Semicolon },
    { ":", Symbol::Colon },
    { "?", Symbol::Question },
    { "+", Symbol::Plus },
    { "-", Symbol::Minus },
    { "*", Symbol::Star },
    { "/", Symbol::Slash },
    { "%", Symbol::Percent },
    { "<", Symbol::Less },
    { ">", Symbol::Greater },
    { "=", Symbol::Assign },
    { "!", Symbol::Not },
    { "&", Symbol::BitAnd },
    { "|", Symbol::BitOr },
    { "^", Symbol::BitXor },
    { "~", Symbol::BitNot },
    { "#", Symbol::Hash },
};

struct ExtensionName {
    const char* name;
    u32 flag;
};

constexpr ExtensionName kExtensions[] = {
    { "GL_OES_standard_derivatives", kStandardDerivatives },
    { "GL_EXT_frag_depth", kFragmentDepth },
    { "GL_EXT_draw_buffers", kDrawBuffers },
    { "GL_EXT_shader_texture_lod", kShaderTextureLod },
};

bool isNameStart(char c)
{
    return isAsciiAlpha(c) || c == '_';
}

bool isNamePart(char c)
{
    return isNameStart(c) || isAsciiDigit(c);
}

bool isHexDigit(char c)
{
    return isAsciiDigit(c) || ((c | 0x20) >= 'a' && (c | 0x20) <= 'f');
}

u32 precedenceOf(Symbol symbol)
{
    switch (symbol) {
    case Symbol::Or: return 1;
    case Symbol::And: return 2;
    case Symbol::BitOr: return 3;
    case Symbol::BitXor: return 4;
    case Symbol::BitAnd: return 5;
    case Symbol::Equal:
    case Symbol::NotEqual: return 6;
    case Symbol::Less:
    case Symbol::Greater:
    case Symbol::LessEqual:
    case Symbol::GreaterEqual: return 7;
    case Symbol::ShiftLeft:
    case Symbol::ShiftRight: return 8;
    case Symbol::Plus:
    case Symbol::Minus: return 9;
    case Symbol::Star:
    case Symbol::Slash:
    case Symbol::Percent: return 10;
    default: return 0;
    }
}

}

void ShaderLog::error(u32 line, StringView token, const char* message)
{
    if (++m_errors > kMaximumReported)
        return;
    char head[32];
    const int length = snprintf(head, sizeof(head), "ERROR: 0:%u: '", line);
    m_text.append(head, static_cast<usize>(length));
    const StringView shown = token.substring(0, 64);
    m_text.append(shown.data(), shown.length());
    m_text.append("' : ", 4);
    m_text.append(message, strlen(message));
    m_text.push('\n');
}

void ShaderLog::clear()
{
    m_text.clear();
    m_errors = 0;
}

Vector<char, Pool::Script> ShaderLog::take()
{
    m_errors = 0;
    return move(m_text);
}

ShaderPreprocessor::ShaderPreprocessor(const ShaderDialect& dialect, Arena& arena, ShaderLog& log)
    : m_dialect(dialect)
    , m_arena(arena)
    , m_log(log)
{
}

bool ShaderPreprocessor::fail(const Token& token, const char* message)
{
    m_log.error(static_cast<u32>(token.line + m_lineShift), token.text, message);
    return false;
}

bool ShaderPreprocessor::tokenize(StringView source)
{
    const char* cursor = source.begin();
    const char* const end = source.end();
    u32 line = 1;
    bool startsLine = true, spaced = false;
    while (cursor < end) {
        const char c = *cursor;
        if (c == '\n' || c == '\r') {
            cursor += c == '\r' && cursor + 1 < end && cursor[1] == '\n' ? 2 : 1;
            ++line;
            startsLine = true;
            continue;
        }
        if (c == ' ' || c == '\t' || c == '\v' || c == '\f') {
            spaced = true;
            ++cursor;
            continue;
        }
        if (c == '\\' && cursor + 1 < end && (cursor[1] == '\n' || cursor[1] == '\r')) {
            cursor += cursor[1] == '\r' && cursor + 2 < end && cursor[2] == '\n' ? 3 : 2;
            ++line;
            continue;
        }
        if (c == '/' && cursor + 1 < end && cursor[1] == '/') {
            while (cursor < end && *cursor != '\n' && *cursor != '\r') {
                if (*cursor == '\\' && cursor + 1 < end && (cursor[1] == '\n' || cursor[1] == '\r')) {
                    cursor += cursor[1] == '\r' && cursor + 2 < end && cursor[2] == '\n' ? 2 : 1;
                    ++line;
                }
                ++cursor;
            }
            spaced = true;
            continue;
        }
        if (c == '/' && cursor + 1 < end && cursor[1] == '*') {
            const u32 opened = line;
            cursor += 2;
            while (cursor + 1 < end && !(cursor[0] == '*' && cursor[1] == '/')) {
                if (*cursor == '\n' || (*cursor == '\r' && cursor[1] != '\n'))
                    ++line;
                ++cursor;
            }
            if (cursor + 1 >= end) {
                m_log.error(opened, "/*", "unterminated comment");
                return false;
            }
            cursor += 2;
            spaced = true;
            continue;
        }
        Token token;
        token.line = line;
        token.startsLine = startsLine;
        token.spaced = spaced;
        const char* const start = cursor;
        if (isNameStart(c)) {
            while (cursor < end && isNamePart(*cursor))
                ++cursor;
            token.kind = TokenKind::Identifier;
        } else if (isAsciiDigit(c) || (c == '.' && cursor + 1 < end && isAsciiDigit(cursor[1]))) {
            token.kind = TokenKind::Integer;
            if (c == '0' && cursor + 1 < end && (cursor[1] | 0x20) == 'x') {
                cursor += 2;
                while (cursor < end && isHexDigit(*cursor))
                    ++cursor;
                if (cursor == start + 2)
                    token.kind = TokenKind::Invalid;
            } else {
                while (cursor < end && isAsciiDigit(*cursor))
                    ++cursor;
                if (cursor < end && *cursor == '.') {
                    token.kind = TokenKind::Float;
                    ++cursor;
                    while (cursor < end && isAsciiDigit(*cursor))
                        ++cursor;
                }
                if (cursor < end && (*cursor | 0x20) == 'e') {
                    const char* exponent = cursor + 1;
                    if (exponent < end && (*exponent == '+' || *exponent == '-'))
                        ++exponent;
                    if (exponent < end && isAsciiDigit(*exponent)) {
                        token.kind = TokenKind::Float;
                        while (exponent < end && isAsciiDigit(*exponent))
                            ++exponent;
                        cursor = exponent;
                    }
                }
            }
            if (cursor < end && token.kind == TokenKind::Integer && (*cursor | 0x20) == 'u') {
                token.kind = TokenKind::Unsigned;
                ++cursor;
            } else if (cursor < end && token.kind == TokenKind::Float && (*cursor | 0x20) == 'f') {
                token.kind = m_dialect.allowsVersion300 ? TokenKind::Float : TokenKind::Invalid;
                ++cursor;
            }
            if (cursor < end && isNamePart(*cursor)) {
                token.kind = TokenKind::Invalid;
                while (cursor < end && isNamePart(*cursor))
                    ++cursor;
            }
        } else {
            token.kind = TokenKind::Invalid;
            for (const SymbolText& candidate : kSymbols) {
                const usize length = strlen(candidate.text);
                if (static_cast<usize>(end - cursor) >= length && !memcmp(cursor, candidate.text, length)) {
                    token.kind = TokenKind::Symbol;
                    token.symbol = candidate.symbol;
                    cursor += length;
                    break;
                }
            }
            if (token.kind == TokenKind::Invalid)
                ++cursor;
        }
        token.text = StringView(start, static_cast<usize>(cursor - start));
        if (m_raw.size() >= kMaximumTokens)
            return fail(token, "shader is too long");
        m_raw.push(token);
        startsLine = spaced = false;
    }
    return true;
}

void ShaderPreprocessor::define(const char* name, i32 value)
{
    char digits[16];
    const int length = snprintf(digits, sizeof(digits), "%d", value);
    auto* body = m_arena.make<Token>();
    body->kind = TokenKind::Integer;
    body->text = StringView(m_arena.copyString(digits, static_cast<usize>(length)), static_cast<usize>(length));
    auto* macro = m_arena.make<Macro>();
    macro->name = StringView::fromCString(name);
    macro->body = body;
    macro->bodyLength = 1;
    macro->predefined = true;
    m_macros.set(macro->name, macro);
}

bool ShaderPreprocessor::run(StringView source, PreprocessedShader& output)
{
    if (!tokenize(source))
        return false;
    define("GL_ES", 1);
    define("__LINE__", 0);
    define("__FILE__", 0);
    if (m_dialect.stage == ShaderStage::Vertex || m_dialect.highPrecisionFragments)
        define("GL_FRAGMENT_PRECISION_HIGH", 1);
    const u32 count = static_cast<u32>(m_raw.size());
    if (count > 2 && m_raw[0].is(Symbol::Hash) && m_raw[1].text == StringView("version") && !m_raw[1].startsLine) {
        u32 length = 2;
        while (length < count && !m_raw[length].startsLine)
            ++length;
        if (!readVersion(m_raw.data() + 2, length - 2, 0, output))
            return false;
    }
    m_version = output.version;
    define("__VERSION__", static_cast<i32>(m_version));
    if (m_version == 100) {
        for (const ExtensionName& extension : kExtensions) {
            if (m_dialect.availableExtensions & extension.flag)
                define(extension.name, 1);
        }
    }
    u32 index = 0;
    bool sawCode = false;
    while (index < count) {
        if (m_raw[index].startsLine && m_raw[index].is(Symbol::Hash)) {
            if (!runDirective(index, output, sawCode))
                return false;
            continue;
        }
        u32 end = index;
        while (end < count && !(m_raw[end].startsLine && m_raw[end].is(Symbol::Hash)))
            ++end;
        if (isActive()) {
            sawCode = true;
            if (!expand({ m_raw.data() + index, end - index, 0, nullptr }, output.tokens, 0))
                return false;
        }
        index = end;
    }
    if (!m_conditions.isEmpty()) {
        m_log.error(m_conditions.last().line, "#if", "unterminated conditional directive");
        return false;
    }
    for (Token& token : output.tokens) {
        if (token.kind == TokenKind::Invalid || token.is(Symbol::Hash) || token.is(Symbol::DoubleHash))
            return fail(token, "invalid character or number");
        if (token.text.length() > m_dialect.maximumTokenLength)
            return fail(token, "token is too long");
    }
    Token end;
    end.line = count ? m_raw[count - 1].line : 1;
    end.text = "end of source";
    output.tokens.push(end);
    return true;
}

bool ShaderPreprocessor::readVersion(const Token* line, u32 count, u32 index, PreprocessedShader& output)
{
    const Token& number = count ? line[0] : m_raw[index];
    if (!count || number.kind != TokenKind::Integer)
        return fail(number, "invalid version directive");
    if (count == 1 && number.text == StringView("100")) {
        output.version = 100;
        return true;
    }
    if (count == 2 && number.text == StringView("300") && line[1].text == StringView("es") && m_dialect.allowsVersion300) {
        if (m_raw[index].line != 1)
            return fail(number, "version directive must be on the first line");
        output.version = 300;
        return true;
    }
    return fail(number, "unsupported shader version");
}

bool ShaderPreprocessor::readExtension(const Token* line, u32 count, PreprocessedShader& output, bool sawCode)
{
    if (count != 3 || !line[0].isIdentifier() || !line[1].is(Symbol::Colon) || !line[2].isIdentifier())
        return fail(count ? line[0] : m_raw[0], "invalid extension directive");
    if (sawCode && m_version >= 300)
        return fail(line[0], "extension directive must precede all other code");
    const StringView behavior = line[2].text;
    const bool required = behavior == StringView("require");
    const bool enabled = required || behavior == StringView("enable") || behavior == StringView("warn");
    if (!enabled && behavior != StringView("disable"))
        return fail(line[2], "invalid extension behavior");
    if (line[0].text == StringView("all")) {
        if (required || behavior == StringView("enable"))
            return fail(line[0], "extension 'all' cannot be enabled");
        if (!enabled)
            output.enabledExtensions = 0;
        return true;
    }
    for (const ExtensionName& extension : kExtensions) {
        if (m_version != 100 || line[0].text != StringView::fromCString(extension.name) || !(m_dialect.availableExtensions & extension.flag))
            continue;
        if (enabled)
            output.enabledExtensions |= extension.flag;
        else
            output.enabledExtensions &= ~extension.flag;
        return true;
    }
    return !required || fail(line[0], "extension is not supported");
}

bool ShaderPreprocessor::runDirective(u32& index, PreprocessedShader& output, bool sawCode)
{
    const u32 start = index;
    const u32 count = static_cast<u32>(m_raw.size());
    u32 end = index + 1;
    while (end < count && !m_raw[end].startsLine)
        ++end;
    index = end;
    if (end == start + 1)
        return true;
    const Token& name = m_raw[start + 1];
    const Token* const line = m_raw.data() + start + 2;
    const u32 length = end - start - 2;
    const auto is = [&](const char* wanted) { return name.text == StringView::fromCString(wanted); };
    if (is("if") || is("ifdef") || is("ifndef")) {
        Condition condition { isActive(), false, false, false, name.line };
        if (condition.parentActive) {
            bool value = false;
            if (is("if")) {
                if (!evaluateCondition(name, line, length, value))
                    return false;
            } else {
                if (length != 1 || !line[0].isIdentifier())
                    return fail(name, "expected one macro name");
                value = m_macros.contains(line[0].text) == is("ifdef");
            }
            condition.active = condition.taken = value;
        }
        if (m_conditions.size() >= kMaximumDepth)
            return fail(name, "conditional directives are nested too deeply");
        m_conditions.push(condition);
        return true;
    }
    if (is("elif") || is("else") || is("endif")) {
        if (m_conditions.isEmpty())
            return fail(name, "directive without a matching #if");
        Condition& condition = m_conditions.last();
        if (is("endif")) {
            if (length && condition.parentActive)
                return fail(line[0], "unexpected token after #endif");
            m_conditions.pop();
            return true;
        }
        if (condition.sawElse)
            return fail(name, "directive after #else");
        if (is("else")) {
            if (length && condition.parentActive)
                return fail(line[0], "unexpected token after #else");
            condition.sawElse = true;
            condition.active = condition.parentActive && !condition.taken;
            condition.taken = true;
            return true;
        }
        bool value = false;
        if (condition.parentActive && !condition.taken && !evaluateCondition(name, line, length, value))
            return false;
        condition.active = value;
        condition.taken |= value;
        return true;
    }
    if (!isActive())
        return true;
    if (is("define"))
        return defineMacro(line, length) || (length == 0 && fail(name, "expected a macro name"));
    if (is("undef")) {
        if (length != 1 || !line[0].isIdentifier())
            return fail(name, "expected one macro name");
        if (Macro** found = m_macros.find(line[0].text)) {
            if ((*found)->predefined)
                return fail(line[0], "predefined macro cannot be undefined");
            m_macros.remove(line[0].text);
        }
        return true;
    }
    if (is("error")) {
        const char* const from = length ? line[0].text.begin() : name.text.begin();
        const char* const to = length ? line[length - 1].text.end() : name.text.end();
        return fail({ StringView(from, static_cast<usize>(to - from)), name.line }, "#error");
    }
    if (is("pragma")) {
        output.allInvariant |= length == 5 && line[0].text == StringView("STDGL") && line[1].text == StringView("invariant")
            && line[2].is(Symbol::LeftParen) && line[3].text == StringView("all") && line[4].is(Symbol::RightParen);
        return true;
    }
    if (is("extension"))
        return readExtension(line, length, output, sawCode);
    if (is("version")) {
        if (start)
            return fail(name, "version directive must come first");
        return true;
    }
    if (is("line")) {
        Tokens expanded;
        if (!expand({ line, length, 0, nullptr }, expanded, 0))
            return false;
        u32 position = 0;
        i64 value = 0, file = 0;
        if (!expressionBinary(expanded, position, 1, true, value, 0))
            return fail(name, "invalid line directive");
        if (position < expanded.size() && (!expressionBinary(expanded, position, 1, true, file, 0) || position < expanded.size()))
            return fail(name, "invalid line directive");
        if (value < 0 || value > 0x7fffffff)
            return fail(name, "invalid line number");
        m_lineShift = value - static_cast<i64>(name.line) - 1;
        return true;
    }
    return fail(name, "unknown directive");
}

bool ShaderPreprocessor::sameMacro(const Macro& a, const Macro& b) const
{
    if (a.takesArguments != b.takesArguments || a.parameterCount != b.parameterCount || a.bodyLength != b.bodyLength)
        return false;
    for (u32 index = 0; index < a.parameterCount; ++index) {
        if (a.parameters[index] != b.parameters[index])
            return false;
    }
    for (u32 index = 0; index < a.bodyLength; ++index) {
        if (a.body[index].text != b.body[index].text || (index && a.body[index].spaced != b.body[index].spaced))
            return false;
    }
    return true;
}

bool ShaderPreprocessor::defineMacro(const Token* line, u32 count)
{
    if (!count)
        return false;
    const Token& name = line[0];
    if (!name.isIdentifier())
        return fail(name, "expected a macro name");
    if (name.text == StringView("defined") || name.text.startsWith("GL_"))
        return fail(name, "macro name is reserved");
    if (name.text.length() > m_dialect.maximumTokenLength)
        return fail(name, "macro name is too long");
    auto* macro = m_arena.make<Macro>();
    macro->name = name.text;
    u32 index = 1;
    if (index < count && line[index].is(Symbol::LeftParen) && !line[index].spaced) {
        macro->takesArguments = true;
        Vector<StringView, Pool::Script> parameters;
        ++index;
        while (index < count && !line[index].is(Symbol::RightParen)) {
            if (!parameters.isEmpty()) {
                if (!line[index].is(Symbol::Comma))
                    return fail(line[index], "expected a comma in macro parameters");
                ++index;
            }
            if (index >= count || !line[index].isIdentifier())
                return fail(name, "invalid macro parameters");
            for (StringView existing : parameters) {
                if (existing == line[index].text)
                    return fail(line[index], "duplicate macro parameter");
            }
            parameters.push(line[index++].text);
        }
        if (index >= count)
            return fail(name, "unterminated macro parameters");
        ++index;
        auto* copy = m_arena.makeArray<StringView>(parameters.size());
        for (usize i = 0; i < parameters.size(); ++i)
            copy[i] = parameters[i];
        macro->parameters = copy;
        macro->parameterCount = static_cast<u32>(parameters.size());
    }
    for (u32 part = index; part < count; ++part) {
        if (line[part].text.length() > m_dialect.maximumTokenLength)
            return fail(line[part], "token is too long");
    }
    macro->body = line + index;
    macro->bodyLength = count - index;
    if (Macro** existing = m_macros.find(name.text)) {
        if ((*existing)->predefined)
            return fail(name, "predefined macro cannot be redefined");
        if (!sameMacro(**existing, *macro))
            return fail(name, "macro is redefined differently");
        return true;
    }
    m_macros.set(macro->name, macro);
    return true;
}

bool ShaderPreprocessor::evaluateCondition(const Token& directive, const Token* line, u32 count, bool& result)
{
    Tokens resolved;
    for (u32 index = 0; index < count; ++index) {
        if (line[index].text != StringView("defined")) {
            resolved.push(line[index]);
            continue;
        }
        const bool wrapped = index + 1 < count && line[index + 1].is(Symbol::LeftParen);
        const u32 name = index + (wrapped ? 2 : 1);
        if (name >= count || !line[name].isIdentifier() || (wrapped && (name + 1 >= count || !line[name + 1].is(Symbol::RightParen))))
            return fail(line[index], "invalid use of 'defined'");
        Token value = line[index];
        value.kind = TokenKind::Integer;
        value.text = m_macros.contains(line[name].text) ? StringView("1") : StringView("0");
        resolved.push(value);
        index = name + (wrapped ? 1 : 0);
    }
    Tokens expanded;
    if (!expand({ resolved.data(), static_cast<u32>(resolved.size()), 0, nullptr }, expanded, 0))
        return false;
    u32 position = 0;
    i64 value = 0;
    if (!expressionBinary(expanded, position, 1, true, value, 0))
        return m_log.hasErrors() ? false : fail(directive, "invalid conditional expression");
    if (position != expanded.size())
        return fail(expanded[position], "unexpected token in conditional expression");
    result = value != 0;
    return true;
}

bool ShaderPreprocessor::expressionOperand(const Tokens& tokens, u32& position, bool evaluated, i64& value, u32 depth)
{
    if (position >= tokens.size() || depth > kMaximumDepth)
        return false;
    const Token& token = tokens[position++];
    if (token.is(Symbol::LeftParen)) {
        if (!expressionBinary(tokens, position, 1, evaluated, value, depth + 1) || position >= tokens.size() || !tokens[position].is(Symbol::RightParen))
            return false;
        ++position;
        return true;
    }
    if (token.is(Symbol::Plus) || token.is(Symbol::Minus) || token.is(Symbol::Not) || token.is(Symbol::BitNot)) {
        if (!expressionOperand(tokens, position, evaluated, value, depth + 1))
            return false;
        value = token.is(Symbol::Minus) ? -value : token.is(Symbol::Not) ? !value : token.is(Symbol::BitNot) ? ~value : value;
        return true;
    }
    if (token.kind == TokenKind::Integer) {
        char digits[24];
        if (token.text.length() >= sizeof(digits))
            return fail(token, "integer is too large");
        memcpy(digits, token.text.data(), token.text.length());
        digits[token.text.length()] = 0;
        const unsigned long long parsed = strtoull(digits, nullptr, 0);
        if (parsed > 0xffffffffull)
            return fail(token, "integer is too large");
        value = static_cast<i32>(static_cast<u32>(parsed));
        return true;
    }
    if (token.isIdentifier() && !evaluated) {
        value = 0;
        return true;
    }
    return fail(token, token.isIdentifier() ? "undefined macro in conditional expression" : "unexpected token in conditional expression");
}

bool ShaderPreprocessor::expressionBinary(const Tokens& tokens, u32& position, u32 precedence, bool evaluated, i64& value, u32 depth)
{
    if (!expressionOperand(tokens, position, evaluated, value, depth))
        return false;
    while (position < tokens.size()) {
        const Token& operation = tokens[position];
        const u32 found = precedenceOf(operation.symbol);
        if (!found || found < precedence)
            return true;
        ++position;
        const bool needed = evaluated && !(operation.is(Symbol::Or) && value) && !(operation.is(Symbol::And) && !value);
        i64 right = 0;
        if (!expressionBinary(tokens, position, found + 1, needed, right, depth + 1))
            return false;
        switch (operation.symbol) {
        case Symbol::Or: value = value || right; break;
        case Symbol::And: value = value && right; break;
        case Symbol::BitOr: value |= right; break;
        case Symbol::BitXor: value ^= right; break;
        case Symbol::BitAnd: value &= right; break;
        case Symbol::Equal: value = value == right; break;
        case Symbol::NotEqual: value = value != right; break;
        case Symbol::Less: value = value < right; break;
        case Symbol::Greater: value = value > right; break;
        case Symbol::LessEqual: value = value <= right; break;
        case Symbol::GreaterEqual: value = value >= right; break;
        case Symbol::ShiftLeft:
        case Symbol::ShiftRight:
            if (right < 0 || right > 31) {
                if (needed)
                    return fail(operation, "invalid shift in conditional expression");
                right = 0;
            }
            value = operation.is(Symbol::ShiftLeft) ? static_cast<i64>(static_cast<u64>(value) << right) : value >> right;
            break;
        case Symbol::Plus: value += right; break;
        case Symbol::Minus: value -= right; break;
        case Symbol::Star: value *= right; break;
        default:
            if (!right) {
                if (needed)
                    return fail(operation, "division by zero in conditional expression");
                right = 1;
            }
            value = operation.is(Symbol::Slash) ? value / right : value % right;
            break;
        }
        value = static_cast<i32>(static_cast<u32>(value));
    }
    return true;
}

bool ShaderPreprocessor::collectArguments(Vector<Source, Pool::Script>& sources, const Token& name, const Macro& macro, Vector<Tokens, Pool::Script>& arguments)
{
    u32 nesting = 0;
    arguments.emplace();
    while (true) {
        while (!sources.isEmpty() && sources.last().position >= sources.last().count) {
            if (sources.size() == 1)
                return fail(name, "unterminated macro invocation");
            if (sources.last().macro)
                sources.last().macro->active = false;
            sources.pop();
        }
        Token token = sources.last().tokens[sources.last().position++];
        Macro** const named = token.isIdentifier() ? m_macros.find(token.text) : nullptr;
        token.frozen |= named && (*named)->active;
        if (token.is(Symbol::RightParen) && !nesting)
            break;
        if (token.is(Symbol::LeftParen))
            ++nesting;
        else if (token.is(Symbol::RightParen))
            --nesting;
        if (token.is(Symbol::Comma) && !nesting)
            arguments.emplace();
        else
            arguments.last().push(token);
        if (++m_produced > kMaximumTokens)
            return fail(name, "macro expansion is too long");
    }
    if (!macro.parameterCount && arguments.size() == 1 && arguments[0].isEmpty())
        arguments.clear();
    if (arguments.size() != macro.parameterCount)
        return fail(name, arguments.size() < macro.parameterCount ? "too few macro arguments" : "too many macro arguments");
    return true;
}

bool ShaderPreprocessor::substitute(const Macro& macro, const Token& name, Vector<Tokens, Pool::Script>& arguments, u32 depth, Tokens& output)
{
    Vector<Tokens, Pool::Script> expanded;
    expanded.resize(arguments.size());
    for (usize index = 0; index < arguments.size(); ++index) {
        if (!expand({ arguments[index].data(), static_cast<u32>(arguments[index].size()), 0, nullptr }, expanded[index], depth + 1))
            return false;
    }
    for (u32 index = 0; index < macro.bodyLength; ++index) {
        const Token& token = macro.body[index];
        u32 parameter = macro.parameterCount;
        for (u32 candidate = 0; token.isIdentifier() && candidate < macro.parameterCount; ++candidate) {
            if (macro.parameters[candidate] == token.text)
                parameter = candidate;
        }
        const usize first = output.size();
        if (parameter < macro.parameterCount)
            output.append(expanded[parameter].data(), expanded[parameter].size());
        else
            output.push(token);
        for (usize produced = first; produced < output.size(); ++produced) {
            output[produced].line = name.line;
            output[produced].startsLine = false;
        }
        if (first < output.size())
            output[first].spaced = token.spaced;
        m_produced += static_cast<u32>(output.size() - first);
        if (m_produced > kMaximumTokens)
            return fail(name, "macro expansion is too long");
    }
    return true;
}

bool ShaderPreprocessor::expand(Source input, Tokens& output, u32 depth)
{
    if (depth > kMaximumDepth)
        return fail(input.count ? input.tokens[0] : Token {}, "macros are nested too deeply");
    Vector<Source, Pool::Script> sources;
    sources.push(input);
    while (true) {
        Source& source = sources.last();
        if (source.position >= source.count) {
            if (source.macro)
                source.macro->active = false;
            sources.pop();
            if (sources.isEmpty())
                return true;
            continue;
        }
        Token token = source.tokens[source.position++];
        Macro** const found = token.isIdentifier() && !token.frozen ? m_macros.find(token.text) : nullptr;
        if (!found) {
            if (output.size() >= kMaximumTokens)
                return fail(token, "shader is too long");
            output.push(token);
            continue;
        }
        Macro& macro = **found;
        if (macro.active) {
            token.frozen = true;
            output.push(token);
            continue;
        }
        if (macro.takesArguments) {
            const Token* next = nullptr;
            usize level = sources.size();
            while (level && !next) {
                const Source& candidate = sources[--level];
                if (candidate.position < candidate.count)
                    next = candidate.tokens + candidate.position;
            }
            if (!next || !next->is(Symbol::LeftParen)) {
                output.push(token);
                continue;
            }
            while (sources.size() > level + 1) {
                if (sources.last().macro)
                    sources.last().macro->active = false;
                sources.pop();
            }
            ++sources.last().position;
        }
        Tokens replacement;
        if (macro.predefined) {
            Token value = macro.body[0];
            value.line = token.line;
            value.spaced = token.spaced;
            if (macro.name == StringView("__LINE__")) {
                char digits[16];
                const int length = snprintf(digits, sizeof(digits), "%u", static_cast<u32>(token.line + m_lineShift));
                value.text = StringView(m_arena.copyString(digits, static_cast<usize>(length)), static_cast<usize>(length));
            }
            replacement.push(value);
        } else {
            Vector<Tokens, Pool::Script> arguments;
            if (macro.takesArguments && !collectArguments(sources, token, macro, arguments))
                return false;
            if (!substitute(macro, token, arguments, depth, replacement))
                return false;
        }
        if (replacement.isEmpty())
            continue;
        replacement[0].startsLine = token.startsLine;
        replacement[0].spaced = token.spaced;
        if (sources.size() >= kMaximumDepth)
            return fail(token, "macros are nested too deeply");
        auto* copy = static_cast<Token*>(m_arena.allocate(replacement.size() * sizeof(Token), alignof(Token)));
        memcpy(static_cast<void*>(copy), replacement.data(), replacement.size() * sizeof(Token));
        macro.active = true;
        sources.push({ copy, static_cast<u32>(replacement.size()), 0, &macro });
    }
}

}
