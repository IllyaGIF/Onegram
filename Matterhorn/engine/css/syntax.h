#pragma once

#include "css/tokenizer.h"

namespace mh::css {

struct TokenRange {
    u32 begin;
    u32 end;

    bool isEmpty() const { return begin >= end; }
};

enum class SyntaxKind : u8 {
    Declaration,
    QualifiedRule,
    AtRule,
    Invalid,
};

struct SyntaxItem {
    StringView name;
    TokenRange prelude;
    TokenRange block;
    SyntaxKind kind;
    bool important;
    bool hasBlock;
};

using SyntaxItems = Vector<SyntaxItem, Pool::Style>;

class SyntaxParser {
public:
    explicit SyntaxParser(const TokenList& tokens);

    void parseStylesheet(SyntaxItems& items);
    void parseRuleList(TokenRange range, SyntaxItems& items);
    void parseBlockContents(TokenRange range, SyntaxItems& items);
    bool parseDeclaration(TokenRange range, SyntaxItem& item);

    const Token& token(u32 index) const { return m_tokens[index]; }
    u32 skipValue(u32 index, u32 end) const;
    TokenRange trim(TokenRange range) const;

private:
    void consumeRuleList(u32 end, bool topLevel, SyntaxItems& items);
    bool consumeAtRule(u32 end, bool nested, SyntaxItem& item);
    bool consumeQualifiedRule(u32 end, bool nested, bool stopAtSemicolon, SyntaxItem& item);
    bool consumeDeclaration(u32 end, bool nested, SyntaxItem& item);
    void consumeBadDeclaration(u32 end, bool nested);
    void consumeBlockContents(u32 end, SyntaxItems& items);
    u32 blockEnd(u32 open, u32 end) const;
    TokenType typeAt(u32 index, u32 end) const;

    const TokenList& m_tokens;
    u32 m_position { 0 };
};

}
