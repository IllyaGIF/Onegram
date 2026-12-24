#include "css/syntax.h"

namespace mh::css {

SyntaxParser::SyntaxParser(const TokenList& tokens)
    : m_tokens(tokens)
{
}

TokenType SyntaxParser::typeAt(u32 index, u32 end) const
{
    return index < end ? m_tokens[index].type : TokenType::EndOfFile;
}

u32 SyntaxParser::blockEnd(u32 open, u32 end) const
{
    u32 match = m_tokens[open].match;
    return match < end ? match : end;
}

u32 SyntaxParser::skipValue(u32 index, u32 end) const
{
    if (index >= end)
        return end;
    const Token& token = m_tokens[index];
    if (!token.opensBlock())
        return index + 1;
    u32 close = token.match;
    if (close >= end)
        return end;
    return m_tokens[close].type == TokenType::EndOfFile ? close : close + 1;
}

TokenRange SyntaxParser::trim(TokenRange range) const
{
    while (range.begin < range.end && m_tokens[range.begin].type == TokenType::Whitespace)
        ++range.begin;
    while (range.end > range.begin && m_tokens[range.end - 1].type == TokenType::Whitespace)
        --range.end;
    return range;
}

void SyntaxParser::parseStylesheet(SyntaxItems& items)
{
    m_position = 0;
    consumeRuleList(static_cast<u32>(m_tokens.size()), true, items);
}

void SyntaxParser::parseRuleList(TokenRange range, SyntaxItems& items)
{
    m_position = range.begin;
    consumeRuleList(range.end, false, items);
}

void SyntaxParser::parseBlockContents(TokenRange range, SyntaxItems& items)
{
    m_position = range.begin;
    consumeBlockContents(range.end, items);
}

bool SyntaxParser::parseDeclaration(TokenRange range, SyntaxItem& item)
{
    m_position = range.begin;
    while (typeAt(m_position, range.end) == TokenType::Whitespace)
        ++m_position;
    if (!consumeDeclaration(range.end, false, item))
        return false;
    while (typeAt(m_position, range.end) == TokenType::Whitespace)
        ++m_position;
    return typeAt(m_position, range.end) == TokenType::EndOfFile;
}

void SyntaxParser::consumeRuleList(u32 end, bool topLevel, SyntaxItems& items)
{
    while (true) {
        TokenType type = typeAt(m_position, end);
        switch (type) {
        case TokenType::Whitespace:
            ++m_position;
            continue;
        case TokenType::EndOfFile:
            return;
        case TokenType::Cdo:
        case TokenType::Cdc:
            if (topLevel) {
                ++m_position;
                continue;
            }
            break;
        case TokenType::AtKeyword: {
            SyntaxItem item {};
            consumeAtRule(end, false, item);
            items.push(item);
            continue;
        }
        default:
            break;
        }
        SyntaxItem item {};
        if (consumeQualifiedRule(end, false, false, item)) {
            items.push(item);
        } else {
            SyntaxItem invalid {};
            invalid.kind = SyntaxKind::Invalid;
            items.push(invalid);
        }
    }
}

bool SyntaxParser::consumeAtRule(u32 end, bool nested, SyntaxItem& item)
{
    item.kind = SyntaxKind::AtRule;
    item.name = m_tokens[m_position].value;
    ++m_position;
    item.prelude.begin = m_position;
    while (true) {
        TokenType type = typeAt(m_position, end);
        if (type == TokenType::Semicolon) {
            item.prelude.end = m_position;
            ++m_position;
            return true;
        }
        if (type == TokenType::EndOfFile) {
            item.prelude.end = m_position;
            return true;
        }
        if (type == TokenType::RightBrace && nested) {
            item.prelude.end = m_position;
            return true;
        }
        if (type == TokenType::LeftBrace) {
            item.prelude.end = m_position;
            item.hasBlock = true;
            u32 close = blockEnd(m_position, end);
            item.block = TokenRange { m_position + 1, close };
            m_position = skipValue(m_position, end);
            return true;
        }
        m_position = skipValue(m_position, end);
    }
}

bool SyntaxParser::consumeQualifiedRule(u32 end, bool nested, bool stopAtSemicolon, SyntaxItem& item)
{
    item.kind = SyntaxKind::QualifiedRule;
    item.prelude.begin = m_position;
    while (true) {
        TokenType type = typeAt(m_position, end);
        if (type == TokenType::EndOfFile)
            return false;
        if (type == TokenType::Semicolon && stopAtSemicolon)
            return false;
        if (type == TokenType::RightBrace) {
            if (nested)
                return false;
            ++m_position;
            continue;
        }
        if (type == TokenType::LeftBrace) {
            item.prelude.end = m_position;
            u32 close = blockEnd(m_position, end);
            TokenRange prelude = trim(item.prelude);
            bool customLooking = false;
            if (!prelude.isEmpty() && m_tokens[prelude.begin].type == TokenType::Ident && m_tokens[prelude.begin].value.startsWith("--")) {
                u32 next = prelude.begin + 1;
                while (next < prelude.end && m_tokens[next].type == TokenType::Whitespace)
                    ++next;
                customLooking = next < prelude.end && m_tokens[next].type == TokenType::Colon;
            }
            if (customLooking) {
                if (nested) {
                    m_position = item.prelude.begin;
                    consumeBadDeclaration(end, true);
                } else {
                    m_position = skipValue(m_position, end);
                }
                return false;
            }
            item.hasBlock = true;
            item.block = TokenRange { m_position + 1, close };
            m_position = skipValue(m_position, end);
            return true;
        }
        m_position = skipValue(m_position, end);
    }
}

void SyntaxParser::consumeBadDeclaration(u32 end, bool nested)
{
    while (true) {
        TokenType type = typeAt(m_position, end);
        if (type == TokenType::EndOfFile)
            return;
        if (type == TokenType::Semicolon) {
            ++m_position;
            return;
        }
        if (type == TokenType::RightBrace) {
            if (nested)
                return;
            ++m_position;
            continue;
        }
        m_position = skipValue(m_position, end);
    }
}

bool SyntaxParser::consumeDeclaration(u32 end, bool nested, SyntaxItem& item)
{
    if (typeAt(m_position, end) != TokenType::Ident) {
        consumeBadDeclaration(end, nested);
        return false;
    }
    item.kind = SyntaxKind::Declaration;
    item.name = m_tokens[m_position].value;
    ++m_position;
    while (typeAt(m_position, end) == TokenType::Whitespace)
        ++m_position;
    if (typeAt(m_position, end) != TokenType::Colon) {
        consumeBadDeclaration(end, nested);
        return false;
    }
    ++m_position;
    while (typeAt(m_position, end) == TokenType::Whitespace)
        ++m_position;
    u32 begin = m_position;
    while (true) {
        TokenType type = typeAt(m_position, end);
        if (type == TokenType::EndOfFile || type == TokenType::Semicolon || (type == TokenType::RightBrace && nested))
            break;
        m_position = skipValue(m_position, end);
    }
    TokenRange value { begin, m_position };
    if (typeAt(m_position, end) == TokenType::Semicolon)
        ++m_position;
    value = trim(value);
    item.important = false;
    if (!value.isEmpty() && m_tokens[value.end - 1].isIdent("important")) {
        u32 bang = value.end - 1;
        while (bang > value.begin && m_tokens[bang - 1].type == TokenType::Whitespace)
            --bang;
        if (bang > value.begin && m_tokens[bang - 1].isDelim('!')) {
            item.important = true;
            value.end = bang - 1;
            value = trim(value);
        }
    }
    item.prelude = value;
    if (!item.name.startsWith("--")) {
        bool hasBlock = false;
        bool hasOther = false;
        for (u32 index = value.begin; index < value.end; index = skipValue(index, value.end)) {
            TokenType type = m_tokens[index].type;
            if (type == TokenType::LeftBrace)
                hasBlock = true;
            else if (type != TokenType::Whitespace)
                hasOther = true;
        }
        if (hasBlock && hasOther)
            return false;
    }
    return true;
}

void SyntaxParser::consumeBlockContents(u32 end, SyntaxItems& items)
{
    while (true) {
        TokenType type = typeAt(m_position, end);
        if (type == TokenType::Whitespace || type == TokenType::Semicolon) {
            ++m_position;
            continue;
        }
        if (type == TokenType::EndOfFile || type == TokenType::RightBrace)
            return;
        if (type == TokenType::AtKeyword) {
            SyntaxItem item {};
            consumeAtRule(end, true, item);
            items.push(item);
            continue;
        }
        u32 mark = m_position;
        SyntaxItem declaration {};
        if (consumeDeclaration(end, true, declaration)) {
            items.push(declaration);
            continue;
        }
        m_position = mark;
        SyntaxItem rule {};
        if (consumeQualifiedRule(end, true, true, rule)) {
            items.push(rule);
        } else {
            SyntaxItem invalid {};
            invalid.kind = SyntaxKind::Invalid;
            items.push(invalid);
        }
    }
}

}
