#pragma once

#include "base/arena.h"
#include "base/string_view.h"
#include "base/vector.h"

namespace mh::css {

enum class TokenType : u8 {
    EndOfFile,
    Ident,
    Function,
    AtKeyword,
    Hash,
    String,
    BadString,
    Url,
    BadUrl,
    Delim,
    Number,
    Percentage,
    Dimension,
    Whitespace,
    Cdo,
    Cdc,
    Colon,
    Semicolon,
    Comma,
    LeftBracket,
    RightBracket,
    LeftParen,
    RightParen,
    LeftBrace,
    RightBrace,
};

enum TokenFlag : u8 {
    kTokenInteger = 1,
    kTokenIdHash = 2,
    kTokenSigned = 4,
};

struct Token {
    StringView value;
    double number;
    u32 start;
    u32 end;
    u32 match;
    u32 delim;
    TokenType type;
    u8 flags;

    bool is(TokenType kind) const { return type == kind; }
    bool isDelim(u32 codepoint) const { return type == TokenType::Delim && delim == codepoint; }
    bool isIdent(StringView name) const { return type == TokenType::Ident && value.equalsIgnoringAsciiCase(name); }
    bool isFunction(StringView name) const { return type == TokenType::Function && value.equalsIgnoringAsciiCase(name); }
    bool isInteger() const { return flags & kTokenInteger; }
    bool opensBlock() const { return type == TokenType::Function || type == TokenType::LeftParen || type == TokenType::LeftBracket || type == TokenType::LeftBrace; }
};

using TokenList = Vector<Token, Pool::Style>;

void tokenize(StringView input, Arena& arena, TokenList& tokens);
TokenType closerFor(TokenType opener);

}
