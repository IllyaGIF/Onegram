#pragma once

#include "webgl/shader_compiler.h"

namespace mh::webgl {

enum class Storage : u8 {
    Temporary,
    Constant,
    Attribute,
    Uniform,
    VaryingOutput,
    VaryingInput,
    FragmentOutput,
    ReadOnlyBuiltin,
    WritableBuiltin,
    ParameterIn,
    ParameterConstant,
    ParameterOut,
    ParameterInOut,
};

struct ShaderFunction {
    struct Parameter {
        Type type;
        Storage storage;
    };

    struct Call {
        ShaderFunction* target;
        Call* next;
    };

    StringView name;
    Type result;
    const Parameter* parameters { nullptr };
    u32 parameterCount { 0 };
    Call* calls { nullptr };
    ShaderFunction* next { nullptr };
    u32 line { 0 };
    u32 depth { 0 };
    bool defined { false };
    bool declared { false };
    bool visiting { false };
};

struct ShaderSymbol {
    enum class Kind : u8 { Variable, Function, Structure, Block };

    StringView name;
    StringView driverName;
    Kind kind { Kind::Variable };
    Storage storage { Storage::Temporary };
    Type type;
    const double* value { nullptr };
    ShaderFunction* functions { nullptr };
    ShaderBlock* block { nullptr };
    ShaderSymbol* shadowed { nullptr };
    ShaderSymbol* previousInScope { nullptr };
    double low { 0 };
    double high { 0 };
    u32 scope { 0 };
    u32 token { 0 };
    i32 location { -1 };
    Interpolation interpolation { Interpolation::Smooth };
    bool centroid { false };
    bool invariant { false };
    bool used { false };
    bool written { false };
    bool loopIndex { false };
    bool ranged { false };
};

class ShaderParser {
public:
    ShaderParser(const ShaderOptions& options, Arena& arena, ShaderLog& log, PreprocessedShader& input);

    bool run(CompiledShader& output);

private:
    struct Expression {
        Type type;
        const double* value { nullptr };
        ShaderSymbol* root { nullptr };
        double low { 0 };
        double high { 0 };
        u32 depth { 0 };
        bool constant { false };
        bool constantIndex { false };
        bool assignable { false };
        bool ranged { false };
    };

    struct Qualifiers {
        Storage storage { Storage::Temporary };
        Precision precision { Precision::None };
        Interpolation interpolation { Interpolation::Smooth };
        i32 location { -1 };
        u8 layout { 0 };
        bool rowMajor { false };
        bool hasStorage { false };
        bool hasInterpolation { false };
        bool hasLayout { false };
        bool hasBlockLayout { false };
        bool centroid { false };
        bool invariant { false };
        bool any { false };
    };

    struct Scope {
        ShaderSymbol* symbols { nullptr };
        Precision precisions[24] {};
    };

    enum class EditPlace : u8 { AfterPrevious, BeforeExpression, BeforeToken };

    struct Edit {
        u32 token;
        u32 order;
        StringView text;
    };

    struct Cut {
        u32 first;
        u32 end;
    };

    struct DeferredInitializer {
        StringView name;
        u32 first;
        u32 end;
    };

    struct ReturnPoint {
        u32 first;
        u32 semicolon;
        bool inLoop;
    };

    struct TokenRange {
        u32 first;
        u32 end;
    };

    struct ReturnFlow {
        Vector<ReturnPoint, Pool::Script> returns;
        Vector<TokenRange, Pool::Script> remainders;
        Vector<TokenRange, Pool::Script> innerLoops;
        u32 branches { 0 };
        bool branchesDeeply { false };
    };

    class Nesting {
    public:
        explicit Nesting(ShaderParser& parser)
            : m_parser(parser)
        {
            ++m_parser.m_nesting;
        }
        ~Nesting() { --m_parser.m_nesting; }
        bool allowed() { return m_parser.m_nesting <= kMaximumNesting || m_parser.fail("shader is nested too deeply"); }

    private:
        ShaderParser& m_parser;
    };

    const Token& token() const { return m_tokens[m_position]; }
    const Token& ahead(u32 distance = 1) const { return m_tokens[min<usize>(m_position + distance, m_tokens.size() - 1)]; }
    void advance();
    bool at(Symbol symbol) const { return token().is(symbol); }
    bool atWord(const char* word) const { return token().isIdentifier() && token().text == StringView::fromCString(word); }
    bool take(Symbol symbol);
    bool expect(Symbol symbol, const char* message);
    bool fail(const char* message);
    bool failAt(const Token& where, const char* message);

    void enterScope();
    void leaveScope();
    ShaderSymbol* find(StringView name);
    ShaderSymbol* findBuiltin(StringView name);
    ShaderSymbol* declare(const Token& name, ShaderSymbol::Kind kind);
    bool checkName(const Token& name);

    bool externalDeclaration();
    bool precisionStatement();
    bool invariantStatement();
    bool readLayout(Qualifiers& qualifiers);
    bool readQualifiers(Qualifiers& qualifiers, bool parameter);
    bool startsType() const;
    bool readTypeSpecifier(Type& type, bool allowStructure);
    bool readStructure(Type& type);
    bool readArraySize(Type& type, bool allowUnsized);
    bool applyPrecision(Type& type, const Qualifiers& qualifiers, const Token& where);
    bool checkGlobalQualifiers(const Qualifiers& qualifiers, const Type& type, const Token& where);
    bool readDeclarators(const Qualifiers& qualifiers, const Type& type, bool global, bool loop);
    bool readInitializer(Expression& value, Type& type, const Qualifiers& qualifiers, bool global);
    void initializeVariable(const ShaderSymbol& symbol, u32 before);
    bool initializeBeforeComma(const ShaderSymbol& symbol, u32 typeEnd);
    StringView repeatedType(u32 end);
    bool uniformBlock(const Qualifiers& qualifiers);
    bool functionDeclaration(const Type& result, const Qualifiers& qualifiers);
    bool functionBody(ShaderFunction& function, u32 name);

    bool compoundStatement(bool ownScope);
    bool statement(bool ownScope);
    bool declarationStatement();
    bool conditionalStatement();
    bool switchStatement();
    bool forStatement();
    bool restrictedLoopHeader();
    bool whileStatement();
    bool doStatement();
    bool jumpStatement();
    bool condition();
    bool atDeclaration() const;

    bool expression(Expression& result);
    bool assignment(Expression& result);
    bool ternary(Expression& result);
    bool binary(Expression& result, u32 precedence);
    bool unary(Expression& result);
    bool postfix(Expression& result);
    bool primary(Expression& result);
    bool literal(Expression& result);
    bool index(Expression& result);
    bool member(Expression& result);
    bool functionCall(Expression& result);
    bool constructor(Expression& result);
    bool constructValue(const Token& where, const Type& type, const Vector<Expression, Pool::Script>& arguments, Expression& result);
    bool callUser(const Token& name, const Vector<Expression, Pool::Script>& arguments, Expression& result, bool& matched);
    bool callBuiltin(const Token& name, const Vector<Expression, Pool::Script>& arguments, Expression& result);
    bool readArguments(Vector<Expression, Pool::Script>& arguments);
    bool combine(const Token& operation, const Expression& left, const Expression& right, Expression& result);
    bool resultOfArithmetic(Symbol operation, const Type& left, const Type& right, Type& result) const;
    bool write(const Expression& target, const Token& where);
    bool constantInteger(const Expression& expression, i64& value) const;
    double* newValue(u32 components) { return m_arena.makeArray<double>(components); }
    void use(ShaderSymbol& symbol);

    void insertBefore(u32 token, StringView text) { insert(token, EditPlace::BeforeToken, text); }
    void insertAfter(u32 token, StringView text) { insert(token + 1, EditPlace::AfterPrevious, text); }
    void insert(u32 token, EditPlace place, StringView text);
    void unfoldReturns(const ShaderFunction& function, u32 name, u32 body);
    void unfoldLogic(const Token& operation, u32 first, u32 position);
    void cut(u32 first, u32 end) { m_cuts.push({ first, end }); }
    StringView keep(const Vector<char, Pool::Script>& text);
    StringView driverName(StringView name);
    StringView driverName(const ShaderSymbol& symbol) { return symbol.driverName.isEmpty() ? driverName(symbol.name) : symbol.driverName; }
    void shorten(double number);
    void render(u32 first, u32 end, bool honorCuts, Vector<char, Pool::Script>& output);
    void appendZero(const Type& type, Vector<char, Pool::Script>& output) const;
    void appendZeroStatements(StringView target, const Type& type, u32 depth, Vector<char, Pool::Script>& output) const;
    void appendEntryCode();
    bool finish(CompiledShader& output);
    bool checkCalls(ShaderFunction& function);
    void collect(CompiledShader& output);
    Type copyType(const Type& type, Arena& arena);
    StringView copyText(StringView text, Arena& arena);

    static constexpr u32 kMaximumNesting = 200;
    static constexpr u32 kMaximumExpressionDepth = 256;
    static constexpr u32 kMaximumCallDepth = 256;
    static constexpr u32 kMaximumStructureDepth = 4;

    const ShaderOptions& m_options;
    Arena& m_arena;
    ShaderLog& m_log;
    PreprocessedShader& m_input;
    Vector<Token, Pool::Script>& m_tokens;
    const bool m_old;
    u32 m_position { 0 };
    u32 m_nesting { 0 };
    u32 m_loops { 0 };
    u32 m_switches { 0 };
    bool m_failed { false };
    bool m_inGlobalInitializer { false };
    bool m_inBlock { false };
    bool m_loopHeader { false };
    ShaderFunction* m_function { nullptr };
    ShaderFunction* m_main { nullptr };
    ReturnFlow m_flow;
    u32 m_mainBody { 0 };
    ShaderSymbol* m_fragmentColor { nullptr };
    ShaderSymbol* m_fragmentData { nullptr };
    ShaderSymbol* m_vertexPosition { nullptr };
    Vector<Scope, Pool::Script> m_scopes;
    HashMap<StringView, ShaderSymbol*, DefaultHash<StringView>, Pool::Script> m_symbols;
    u32 m_sideEffects { 0 };
    HashMap<StringView, u32, DefaultHash<StringView>, Pool::Script> m_seenNames;
    HashMap<u32, StringView, DefaultHash<u32>, Pool::Script> m_renames;
    Vector<ShaderSymbol*, Pool::Script> m_interface;
    Vector<ShaderFunction*, Pool::Script> m_functions;
    Vector<ShaderBlock*, Pool::Script> m_blocks;
    Vector<Edit, Pool::Script> m_edits;
    Vector<Cut, Pool::Script> m_cuts;
    Vector<DeferredInitializer, Pool::Script> m_deferred;
    HashMap<const void*, const Structure*, DefaultHash<const void*>, Pool::Script> m_copiedStructures;
};

}
