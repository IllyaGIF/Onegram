#include "css/tokenizer.h"

#include "base/decimal.h"
#include "base/utf8.h"

#include <stdlib.h>
#include <string.h>

namespace mh::css {

namespace {

constexpr u32 kEof = 0xffffffffu;
constexpr u32 kReplacement = 0xfffd;

MH_ALWAYS_INLINE bool isNewline(u32 c)
{
    return c == '\n' || c == '\r' || c == '\f';
}

MH_ALWAYS_INLINE bool isWhitespace(u32 c)
{
    return c == ' ' || c == '\t' || isNewline(c);
}

MH_ALWAYS_INLINE bool isDigit(u32 c)
{
    return c >= '0' && c <= '9';
}

MH_ALWAYS_INLINE bool isHex(u32 c)
{
    return isDigit(c) || ((c | 0x20) >= 'a' && (c | 0x20) <= 'f');
}

MH_ALWAYS_INLINE u32 hexValue(u32 c)
{
    return isDigit(c) ? c - '0' : (c | 0x20) - 'a' + 10;
}

MH_ALWAYS_INLINE bool isNameStart(u32 c)
{
    return ((c | 0x20) >= 'a' && (c | 0x20) <= 'z') || c == '_' || (c >= 0x80 && c != kEof) || c == 0;
}

MH_ALWAYS_INLINE bool isName(u32 c)
{
    return isNameStart(c) || isDigit(c) || c == '-';
}

MH_ALWAYS_INLINE bool isNonPrintable(u32 c)
{
    return c <= 8 || c == 0x0b || (c >= 0x0e && c <= 0x1f) || c == 0x7f;
}

class Tokenizer {
public:
    Tokenizer(StringView input, Arena& arena, TokenList& tokens)
        : m_data(reinterpret_cast<const u8*>(input.data()))
        , m_length(input.length())
        , m_arena(arena)
        , m_tokens(tokens)
    {
    }

    void run();

private:
    MH_ALWAYS_INLINE u32 at(usize offset) const
    {
        usize index = m_position + offset;
        return index < m_length ? m_data[index] : kEof;
    }

    u32 codePointAt(usize index, usize& size) const;
    bool validEscape(usize offset) const;
    bool startsIdentifier(usize offset) const;
    bool startsNumber(usize offset) const;
    void consumeComments();
    void consumeNewline();
    u32 consumeEscape();
    StringView consumeName();
    double consumeNumber(u8& flags);
    void consumeNumeric(Token& token);
    void consumeIdentLike(Token& token);
    void consumeString(Token& token, u32 quote);
    void consumeUrl(Token& token);
    void consumeBadUrlRemnants();
    void appendCodePoint(u32 codePoint);
    StringView finishScratch();
    void emit(Token& token);

    const u8* m_data;
    usize m_length;
    usize m_position { 0 };
    Arena& m_arena;
    TokenList& m_tokens;
    Vector<char, Pool::Style> m_scratch;
};

u32 Tokenizer::codePointAt(usize index, usize& size) const
{
    u8 lead = m_data[index];
    if (lead < 0x80) {
        size = 1;
        return lead;
    }
    usize count = lead >= 0xf0 ? 4 : lead >= 0xe0 ? 3 : 2;
    if (index + count > m_length) {
        size = 1;
        return kReplacement;
    }
    u32 value = lead & (0x7f >> count);
    for (usize offset = 1; offset < count; ++offset)
        value = (value << 6) | (m_data[index + offset] & 0x3f);
    size = count;
    return value;
}

bool Tokenizer::validEscape(usize offset) const
{
    return at(offset) == '\\' && !isNewline(at(offset + 1));
}

bool Tokenizer::startsIdentifier(usize offset) const
{
    u32 first = at(offset);
    if (first == '-') {
        u32 second = at(offset + 1);
        return isNameStart(second) || second == '-' || validEscape(offset + 1);
    }
    if (isNameStart(first))
        return true;
    return validEscape(offset);
}

bool Tokenizer::startsNumber(usize offset) const
{
    u32 first = at(offset);
    if (first == '+' || first == '-') {
        u32 second = at(offset + 1);
        return isDigit(second) || (second == '.' && isDigit(at(offset + 2)));
    }
    if (first == '.')
        return isDigit(at(offset + 1));
    return isDigit(first);
}

void Tokenizer::consumeComments()
{
    while (at(0) == '/' && at(1) == '*') {
        const void* close = nullptr;
        usize search = m_position + 2;
        while (search + 1 < m_length) {
            close = memchr(m_data + search, '*', m_length - search - 1);
            if (!close)
                break;
            usize star = static_cast<usize>(static_cast<const u8*>(close) - m_data);
            if (m_data[star + 1] == '/') {
                m_position = star + 2;
                break;
            }
            search = star + 1;
            close = nullptr;
        }
        if (!close) {
            m_position = m_length;
            return;
        }
    }
}

void Tokenizer::consumeNewline()
{
    if (at(0) == '\r' && at(1) == '\n')
        m_position += 2;
    else
        m_position += 1;
}

u32 Tokenizer::consumeEscape()
{
    u32 c = at(0);
    if (c == kEof)
        return kReplacement;
    if (isHex(c)) {
        u32 value = 0;
        usize digits = 0;
        while (digits < 6 && isHex(at(0))) {
            value = value * 16 + hexValue(at(0));
            ++m_position;
            ++digits;
        }
        if (isWhitespace(at(0)))
            consumeNewline();
        if (value == 0 || (value >= 0xd800 && value <= 0xdfff) || value > 0x10ffff)
            return kReplacement;
        return value;
    }
    usize size;
    u32 value = codePointAt(m_position, size);
    m_position += size;
    return value == 0 ? kReplacement : value;
}

void Tokenizer::appendCodePoint(u32 codePoint)
{
    u8 buffer[4];
    usize length = encodeUtf8(codePoint, buffer);
    m_scratch.append(reinterpret_cast<const char*>(buffer), length);
}

StringView Tokenizer::finishScratch()
{
    if (m_scratch.isEmpty())
        return StringView("", 0);
    char* copy = m_arena.copyString(m_scratch.data(), m_scratch.size());
    return StringView(copy, m_scratch.size());
}

StringView Tokenizer::consumeName()
{
    usize start = m_position;
    while (m_position < m_length) {
        u8 c = m_data[m_position];
        if (c == '\\' || c == 0)
            break;
        if (!isName(c))
            return StringView(reinterpret_cast<const char*>(m_data + start), m_position - start);
        ++m_position;
    }
    if (m_position >= m_length)
        return StringView(reinterpret_cast<const char*>(m_data + start), m_position - start);
    m_scratch.clear();
    m_scratch.append(reinterpret_cast<const char*>(m_data + start), m_position - start);
    while (true) {
        u32 c = at(0);
        if (c == 0) {
            appendCodePoint(kReplacement);
            ++m_position;
        } else if (c != kEof && c != '\\' && isName(c)) {
            m_scratch.push(static_cast<char>(c));
            ++m_position;
        } else if (validEscape(0)) {
            ++m_position;
            appendCodePoint(consumeEscape());
        } else {
            break;
        }
    }
    return finishScratch();
}

double Tokenizer::consumeNumber(u8& flags)
{
    usize start = m_position;
    flags = kTokenInteger;
    if (at(0) == '+' || at(0) == '-') {
        flags |= kTokenSigned;
        ++m_position;
    }
    while (isDigit(at(0)))
        ++m_position;
    if (at(0) == '.' && isDigit(at(1))) {
        m_position += 2;
        while (isDigit(at(0)))
            ++m_position;
        flags &= static_cast<u8>(~kTokenInteger);
    }
    u32 e = at(0);
    if ((e == 'e' || e == 'E') && (isDigit(at(1)) || ((at(1) == '+' || at(1) == '-') && isDigit(at(2))))) {
        m_position += isDigit(at(1)) ? 1 : 2;
        while (isDigit(at(0)))
            ++m_position;
        flags &= static_cast<u8>(~kTokenInteger);
    }
    usize length = m_position - start;
    double value;
    if (parseDecimal(reinterpret_cast<const char*>(m_data + start), length, value))
        return value;
    char buffer[64];
    if (length >= sizeof(buffer)) {
        Vector<char, Pool::Style> copy;
        copy.append(reinterpret_cast<const char*>(m_data + start), length);
        copy.push('\0');
        return strtod(copy.data(), nullptr);
    }
    memcpy(buffer, m_data + start, length);
    buffer[length] = '\0';
    return strtod(buffer, nullptr);
}

void Tokenizer::consumeNumeric(Token& token)
{
    token.number = consumeNumber(token.flags);
    if (startsIdentifier(0)) {
        token.type = TokenType::Dimension;
        token.value = consumeName();
    } else if (at(0) == '%') {
        ++m_position;
        token.type = TokenType::Percentage;
    } else {
        token.type = TokenType::Number;
    }
}

void Tokenizer::consumeBadUrlRemnants()
{
    while (true) {
        u32 c = at(0);
        if (c == kEof)
            return;
        if (c == ')') {
            ++m_position;
            return;
        }
        if (validEscape(0)) {
            ++m_position;
            consumeEscape();
            continue;
        }
        ++m_position;
    }
}

void Tokenizer::consumeUrl(Token& token)
{
    token.type = TokenType::Url;
    while (isWhitespace(at(0)))
        ++m_position;
    m_scratch.clear();
    while (true) {
        u32 c = at(0);
        if (c == ')') {
            ++m_position;
            break;
        }
        if (c == kEof)
            break;
        if (isWhitespace(c)) {
            while (isWhitespace(at(0)))
                ++m_position;
            if (at(0) == ')') {
                ++m_position;
                break;
            }
            if (at(0) == kEof)
                break;
            consumeBadUrlRemnants();
            token.type = TokenType::BadUrl;
            return;
        }
        if (c == 0) {
            appendCodePoint(kReplacement);
            ++m_position;
            continue;
        }
        if (c == '"' || c == '\'' || c == '(' || isNonPrintable(c)) {
            consumeBadUrlRemnants();
            token.type = TokenType::BadUrl;
            return;
        }
        if (c == '\\') {
            if (!validEscape(0)) {
                consumeBadUrlRemnants();
                token.type = TokenType::BadUrl;
                return;
            }
            ++m_position;
            appendCodePoint(consumeEscape());
            continue;
        }
        m_scratch.push(static_cast<char>(c));
        ++m_position;
    }
    token.value = finishScratch();
}

void Tokenizer::consumeIdentLike(Token& token)
{
    StringView name = consumeName();
    if (name.equalsIgnoringAsciiCase("url") && at(0) == '(') {
        ++m_position;
        usize probe = 0;
        while (isWhitespace(at(probe)) && isWhitespace(at(probe + 1)))
            ++probe;
        u32 next = at(probe);
        u32 after = at(probe + 1);
        if (next == '"' || next == '\'' || (isWhitespace(next) && (after == '"' || after == '\''))) {
            m_position += probe;
            token.type = TokenType::Function;
            token.value = name;
            return;
        }
        consumeUrl(token);
        return;
    }
    if (at(0) == '(') {
        ++m_position;
        token.type = TokenType::Function;
        token.value = name;
        return;
    }
    token.type = TokenType::Ident;
    token.value = name;
}

void Tokenizer::consumeString(Token& token, u32 quote)
{
    ++m_position;
    usize start = m_position;
    token.type = TokenType::String;
    while (m_position < m_length) {
        u8 c = m_data[m_position];
        if (c == quote) {
            token.value = StringView(reinterpret_cast<const char*>(m_data + start), m_position - start);
            ++m_position;
            return;
        }
        if (c == '\\' || c == 0 || isNewline(c))
            break;
        ++m_position;
    }
    if (m_position >= m_length) {
        token.value = StringView(reinterpret_cast<const char*>(m_data + start), m_position - start);
        return;
    }
    m_scratch.clear();
    m_scratch.append(reinterpret_cast<const char*>(m_data + start), m_position - start);
    while (true) {
        u32 c = at(0);
        if (c == quote) {
            ++m_position;
            break;
        }
        if (c == kEof)
            break;
        if (isNewline(c)) {
            token.type = TokenType::BadString;
            break;
        }
        if (c == '\\') {
            u32 next = at(1);
            if (next == kEof) {
                ++m_position;
                continue;
            }
            if (isNewline(next)) {
                ++m_position;
                consumeNewline();
                continue;
            }
            ++m_position;
            appendCodePoint(consumeEscape());
            continue;
        }
        if (c == 0) {
            appendCodePoint(kReplacement);
            ++m_position;
            continue;
        }
        m_scratch.push(static_cast<char>(c));
        ++m_position;
    }
    token.value = token.type == TokenType::BadString ? StringView("", 0) : finishScratch();
}

void Tokenizer::emit(Token& token)
{
    token.end = static_cast<u32>(m_position);
    m_tokens.push(token);
}

void Tokenizer::run()
{
    m_tokens.clear();
    while (true) {
        consumeComments();
        Token token {};
        token.start = static_cast<u32>(m_position);
        u32 c = at(0);
        if (c == kEof) {
            token.type = TokenType::EndOfFile;
            emit(token);
            return;
        }
        switch (c) {
        case ' ':
        case '\t':
        case '\n':
        case '\r':
        case '\f':
            while (isWhitespace(at(0)))
                ++m_position;
            token.type = TokenType::Whitespace;
            break;
        case '"':
        case '\'':
            consumeString(token, c);
            break;
        case '#':
            if (isName(at(1)) || validEscape(1)) {
                ++m_position;
                token.type = TokenType::Hash;
                if (startsIdentifier(0))
                    token.flags = kTokenIdHash;
                token.value = consumeName();
            } else {
                ++m_position;
                token.type = TokenType::Delim;
                token.delim = '#';
            }
            break;
        case '(':
            ++m_position;
            token.type = TokenType::LeftParen;
            break;
        case ')':
            ++m_position;
            token.type = TokenType::RightParen;
            break;
        case '[':
            ++m_position;
            token.type = TokenType::LeftBracket;
            break;
        case ']':
            ++m_position;
            token.type = TokenType::RightBracket;
            break;
        case '{':
            ++m_position;
            token.type = TokenType::LeftBrace;
            break;
        case '}':
            ++m_position;
            token.type = TokenType::RightBrace;
            break;
        case ',':
            ++m_position;
            token.type = TokenType::Comma;
            break;
        case ':':
            ++m_position;
            token.type = TokenType::Colon;
            break;
        case ';':
            ++m_position;
            token.type = TokenType::Semicolon;
            break;
        case '+':
        case '.':
            if (startsNumber(0)) {
                consumeNumeric(token);
            } else {
                ++m_position;
                token.type = TokenType::Delim;
                token.delim = c;
            }
            break;
        case '-':
            if (startsNumber(0)) {
                consumeNumeric(token);
            } else if (at(1) == '-' && at(2) == '>') {
                m_position += 3;
                token.type = TokenType::Cdc;
            } else if (startsIdentifier(0)) {
                consumeIdentLike(token);
            } else {
                ++m_position;
                token.type = TokenType::Delim;
                token.delim = '-';
            }
            break;
        case '<':
            if (at(1) == '!' && at(2) == '-' && at(3) == '-') {
                m_position += 4;
                token.type = TokenType::Cdo;
            } else {
                ++m_position;
                token.type = TokenType::Delim;
                token.delim = '<';
            }
            break;
        case '@':
            if (startsIdentifier(1)) {
                ++m_position;
                token.type = TokenType::AtKeyword;
                token.value = consumeName();
            } else {
                ++m_position;
                token.type = TokenType::Delim;
                token.delim = '@';
            }
            break;
        case '\\':
            if (validEscape(0)) {
                consumeIdentLike(token);
            } else {
                ++m_position;
                token.type = TokenType::Delim;
                token.delim = '\\';
            }
            break;
        default:
            if (isDigit(c)) {
                consumeNumeric(token);
            } else if (isNameStart(c)) {
                consumeIdentLike(token);
            } else {
                usize size;
                token.delim = codePointAt(m_position, size);
                m_position += size;
                token.type = TokenType::Delim;
            }
            break;
        }
        emit(token);
    }
}

}

TokenType closerFor(TokenType opener)
{
    switch (opener) {
    case TokenType::Function:
    case TokenType::LeftParen:
        return TokenType::RightParen;
    case TokenType::LeftBracket:
        return TokenType::RightBracket;
    case TokenType::LeftBrace:
        return TokenType::RightBrace;
    default:
        return TokenType::EndOfFile;
    }
}

void tokenize(StringView input, Arena& arena, TokenList& tokens)
{
    Tokenizer(input, arena, tokens).run();
    Vector<u32, Pool::Style> open;
    u32 count = static_cast<u32>(tokens.size());
    for (u32 index = 0; index < count; ++index) {
        Token& token = tokens[index];
        token.match = 0;
        if (token.opensBlock()) {
            open.push(index);
            continue;
        }
        if (open.isEmpty())
            continue;
        if (token.type == closerFor(tokens[open.last()].type))
            tokens[open.takeLast()].match = index;
    }
    u32 end = count - 1;
    while (!open.isEmpty())
        tokens[open.takeLast()].match = end;
}

}
