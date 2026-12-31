#pragma once

#include "base/arena.h"
#include "base/hash_map.h"
#include "base/string_view.h"
#include "base/vector.h"

namespace mh::webgl {

enum class ShaderStage : u8 { Vertex, Fragment };

enum ShaderExtension : u32 {
    kStandardDerivatives = 1u << 0,
    kFragmentDepth = 1u << 1,
    kDrawBuffers = 1u << 2,
    kShaderTextureLod = 1u << 3,
};

enum class TokenKind : u8 { End, Identifier, Integer, Unsigned, Float, Symbol, Invalid };

enum class Symbol : u8 {
    None,
    LeftParen,
    RightParen,
    LeftBracket,
    RightBracket,
    LeftBrace,
    RightBrace,
    Dot,
    Comma,
    Semicolon,
    Colon,
    Question,
    Plus,
    Minus,
    Star,
    Slash,
    Percent,
    Less,
    Greater,
    LessEqual,
    GreaterEqual,
    Equal,
    NotEqual,
    And,
    Or,
    Xor,
    Not,
    BitAnd,
    BitOr,
    BitXor,
    BitNot,
    ShiftLeft,
    ShiftRight,
    Assign,
    AddAssign,
    SubtractAssign,
    MultiplyAssign,
    DivideAssign,
    RemainderAssign,
    AndAssign,
    OrAssign,
    XorAssign,
    ShiftLeftAssign,
    ShiftRightAssign,
    Increment,
    Decrement,
    Hash,
    DoubleHash,
};

struct Token {
    StringView text;
    u32 line { 0 };
    TokenKind kind { TokenKind::End };
    Symbol symbol { Symbol::None };
    bool startsLine { false };
    bool spaced { false };
    bool frozen { false };

    bool is(Symbol wanted) const { return symbol == wanted; }
    bool isIdentifier() const { return kind == TokenKind::Identifier; }
};

class ShaderLog {
public:
    void error(u32 line, StringView token, const char* message);
    bool hasErrors() const { return m_errors != 0; }
    void clear();
    StringView text() const { return { m_text.data(), m_text.size() }; }
    Vector<char, Pool::Script> take();

private:
    static constexpr u32 kMaximumReported = 32;

    Vector<char, Pool::Script> m_text;
    u32 m_errors { 0 };
};

struct ShaderDialect {
    ShaderStage stage;
    bool allowsVersion300;
    u32 availableExtensions;
    u32 maximumTokenLength;
    bool highPrecisionFragments;
};

struct PreprocessedShader {
    Vector<Token, Pool::Script> tokens;
    u32 version { 100 };
    u32 enabledExtensions { 0 };
    bool allInvariant { false };
};

class ShaderPreprocessor {
public:
    ShaderPreprocessor(const ShaderDialect& dialect, Arena& arena, ShaderLog& log);

    bool run(StringView source, PreprocessedShader& output);

private:
    struct Macro {
        StringView name;
        const Token* body { nullptr };
        u32 bodyLength { 0 };
        const StringView* parameters { nullptr };
        u32 parameterCount { 0 };
        bool takesArguments { false };
        bool predefined { false };
        bool active { false };
    };

    struct Condition {
        bool parentActive;
        bool active;
        bool taken;
        bool sawElse;
        u32 line;
    };

    struct Source {
        const Token* tokens;
        u32 count;
        u32 position;
        Macro* macro;
    };

    struct Expression {
        i32 value;
        bool valid;
    };

    using Tokens = Vector<Token, Pool::Script>;

    bool tokenize(StringView source);
    void define(const char* name, i32 value);
    bool fail(const Token& token, const char* message);
    bool runDirective(u32& index, PreprocessedShader& output, bool sawCode);
    bool defineMacro(const Token* line, u32 count);
    bool sameMacro(const Macro& a, const Macro& b) const;
    bool readVersion(const Token* line, u32 count, u32 index, PreprocessedShader& output);
    bool readExtension(const Token* line, u32 count, PreprocessedShader& output, bool sawCode);
    bool evaluateCondition(const Token& directive, const Token* line, u32 count, bool& result);
    bool expressionOperand(const Tokens& tokens, u32& position, bool evaluated, i64& value, u32 depth);
    bool expressionBinary(const Tokens& tokens, u32& position, u32 precedence, bool evaluated, i64& value, u32 depth);
    bool expand(Source input, Tokens& output, u32 depth);
    bool collectArguments(Vector<Source, Pool::Script>& sources, const Token& name, const Macro& macro, Vector<Tokens, Pool::Script>& arguments);
    bool substitute(const Macro& macro, const Token& name, Vector<Tokens, Pool::Script>& arguments, u32 depth, Tokens& output);
    bool isActive() const { return m_conditions.isEmpty() || m_conditions[m_conditions.size() - 1].active; }

    static constexpr u32 kMaximumTokens = 400000;
    static constexpr u32 kMaximumDepth = 128;

    const ShaderDialect& m_dialect;
    Arena& m_arena;
    ShaderLog& m_log;
    Tokens m_raw;
    HashMap<StringView, Macro*, DefaultHash<StringView>, Pool::Script> m_macros;
    Vector<Condition, Pool::Script> m_conditions;
    i64 m_lineShift { 0 };
    u32 m_produced { 0 };
    u32 m_version { 100 };
};

}
