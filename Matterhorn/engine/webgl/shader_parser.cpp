#include "webgl/shader_parser.h"

#include <math.h>
#include <stdio.h>

namespace mh::webgl {

namespace {

struct TypeName {
    const char* name;
    Type type;
    bool inVersion100;
};

constexpr TypeName kTypeNames[] = {
    { "void", Type::scalar(Basic::Void), true },
    { "float", Type::scalar(Basic::Float), true },
    { "int", Type::scalar(Basic::Int), true },
    { "bool", Type::scalar(Basic::Bool), true },
    { "vec2", Type::vector(Basic::Float, 2), true },
    { "vec3", Type::vector(Basic::Float, 3), true },
    { "vec4", Type::vector(Basic::Float, 4), true },
    { "ivec2", Type::vector(Basic::Int, 2), true },
    { "ivec3", Type::vector(Basic::Int, 3), true },
    { "ivec4", Type::vector(Basic::Int, 4), true },
    { "bvec2", Type::vector(Basic::Bool, 2), true },
    { "bvec3", Type::vector(Basic::Bool, 3), true },
    { "bvec4", Type::vector(Basic::Bool, 4), true },
    { "mat2", Type::matrix(2, 2), true },
    { "mat3", Type::matrix(3, 3), true },
    { "mat4", Type::matrix(4, 4), true },
    { "sampler2D", Type::scalar(Basic::Sampler2D), true },
    { "samplerCube", Type::scalar(Basic::SamplerCube), true },
    { "uint", Type::scalar(Basic::Uint), false },
    { "uvec2", Type::vector(Basic::Uint, 2), false },
    { "uvec3", Type::vector(Basic::Uint, 3), false },
    { "uvec4", Type::vector(Basic::Uint, 4), false },
    { "mat2x2", Type::matrix(2, 2), false },
    { "mat2x3", Type::matrix(2, 3), false },
    { "mat2x4", Type::matrix(2, 4), false },
    { "mat3x2", Type::matrix(3, 2), false },
    { "mat3x3", Type::matrix(3, 3), false },
    { "mat3x4", Type::matrix(3, 4), false },
    { "mat4x2", Type::matrix(4, 2), false },
    { "mat4x3", Type::matrix(4, 3), false },
    { "mat4x4", Type::matrix(4, 4), false },
    { "sampler3D", Type::scalar(Basic::Sampler3D), false },
    { "sampler2DArray", Type::scalar(Basic::Sampler2DArray), false },
    { "sampler2DShadow", Type::scalar(Basic::Sampler2DShadow), false },
    { "samplerCubeShadow", Type::scalar(Basic::SamplerCubeShadow), false },
    { "sampler2DArrayShadow", Type::scalar(Basic::Sampler2DArrayShadow), false },
    { "isampler2D", Type::scalar(Basic::IntSampler2D), false },
    { "isamplerCube", Type::scalar(Basic::IntSamplerCube), false },
    { "isampler3D", Type::scalar(Basic::IntSampler3D), false },
    { "isampler2DArray", Type::scalar(Basic::IntSampler2DArray), false },
    { "usampler2D", Type::scalar(Basic::UintSampler2D), false },
    { "usamplerCube", Type::scalar(Basic::UintSamplerCube), false },
    { "usampler3D", Type::scalar(Basic::UintSampler3D), false },
    { "usampler2DArray", Type::scalar(Basic::UintSampler2DArray), false },
};

constexpr const char* kKeywords[] = {
    "attribute", "const", "uniform", "varying", "break", "continue", "do", "for", "while", "if", "else", "in", "out", "inout", "true", "false",
    "lowp", "mediump", "highp", "precision", "invariant", "discard", "return", "struct",
};

constexpr const char* kKeywordsInVersion300[] = { "centroid", "flat", "smooth", "layout", "switch", "case", "default" };

const TypeName* typeNamed(StringView name, bool old)
{
    for (const TypeName& candidate : kTypeNames) {
        if (name == StringView::fromCString(candidate.name))
            return !old || candidate.inVersion100 ? &candidate : nullptr;
    }
    return nullptr;
}

bool isKeyword(StringView name, bool old)
{
    for (const char* keyword : kKeywords) {
        if (name == StringView::fromCString(keyword))
            return true;
    }
    for (const char* keyword : kKeywordsInVersion300) {
        if (!old && name == StringView::fromCString(keyword))
            return true;
    }
    return typeNamed(name, old) != nullptr;
}

Precision precisionNamed(StringView name)
{
    return name == StringView("lowp") ? Precision::Low : name == StringView("mediump") ? Precision::Medium
        : name == StringView("highp") ? Precision::High : Precision::None;
}

bool containsSampler(const Type& type)
{
    return type.isSampler() || (type.structure && type.structure->hasSampler);
}

bool containsArray(const Type& type)
{
    return type.isArray() || (type.structure && type.structure->hasArray);
}

bool containsBoolean(const Type& type)
{
    if (type.basic == Basic::Bool)
        return true;
    for (u32 index = 0; type.structure && index < type.structure->count; ++index) {
        if (containsBoolean(type.structure->fields[index].type))
            return true;
    }
    return false;
}

}

ShaderParser::ShaderParser(const ShaderOptions& options, Arena& arena, ShaderLog& log, PreprocessedShader& input)
    : m_options(options)
    , m_arena(arena)
    , m_log(log)
    , m_input(input)
    , m_tokens(input.tokens)
    , m_old(input.version == 100)
{
    enterScope();
    Precision* const precisions = m_scopes.last().precisions;
    const bool vertex = options.stage == ShaderStage::Vertex;
    precisions[static_cast<u32>(Basic::Float)] = vertex ? Precision::High : Precision::None;
    precisions[static_cast<u32>(Basic::Int)] = vertex ? Precision::High : Precision::Medium;
    precisions[static_cast<u32>(Basic::Sampler2D)] = Precision::Low;
    precisions[static_cast<u32>(Basic::SamplerCube)] = Precision::Low;
    enterScope();
}

bool ShaderParser::fail(const char* message)
{
    return failAt(token(), message);
}

bool ShaderParser::failAt(const Token& where, const char* message)
{
    if (!m_failed)
        m_log.error(where.line, where.text, message);
    m_failed = true;
    return false;
}

void ShaderParser::advance()
{
    if (m_position + 1 < m_tokens.size())
        ++m_position;
}

bool ShaderParser::take(Symbol symbol)
{
    if (!at(symbol))
        return false;
    advance();
    return true;
}

bool ShaderParser::expect(Symbol symbol, const char* message)
{
    return take(symbol) || fail(message);
}

void ShaderParser::enterScope()
{
    Scope scope;
    if (!m_scopes.isEmpty())
        memcpy(scope.precisions, m_scopes.last().precisions, sizeof(scope.precisions));
    m_scopes.push(scope);
}

void ShaderParser::leaveScope()
{
    for (ShaderSymbol* symbol = m_scopes.last().symbols; symbol; symbol = symbol->previousInScope) {
        if (symbol->shadowed)
            m_symbols.set(symbol->name, symbol->shadowed);
        else
            m_symbols.remove(symbol->name);
    }
    m_scopes.pop();
}

ShaderSymbol* ShaderParser::find(StringView name)
{
    ShaderSymbol** const found = m_symbols.find(name);
    if (!found)
        return findBuiltin(name);
    if (!(*found)->driverName.isEmpty() && token().text.data() == name.data())
        m_renames.set(m_position, (*found)->driverName);
    return *found;
}

bool ShaderParser::checkName(const Token& name)
{
    if (!name.isIdentifier())
        return failAt(name, "expected a name");
    if (isKeyword(name.text, m_old) || isReservedWord(name.text, m_input.version))
        return failAt(name, "reserved word");
    if (name.text.startsWith("gl_") || name.text.startsWith("webgl_") || name.text.startsWith("_webgl_"))
        return failAt(name, "name uses a reserved prefix");
    for (usize index = 1; m_old && index < name.text.length(); ++index) {
        if (name.text[index] == '_' && name.text[index - 1] == '_')
            return failAt(name, "names with two consecutive underscores are reserved");
    }
    return true;
}

ShaderSymbol* ShaderParser::declare(const Token& name, ShaderSymbol::Kind kind)
{
    if (!checkName(name))
        return nullptr;
    const u32 scope = static_cast<u32>(m_scopes.size() - 1);
    ShaderSymbol** const existing = m_symbols.find(name.text);
    if (existing && (*existing)->scope == scope) {
        failAt(name, "name is already declared in this scope");
        return nullptr;
    }
    auto* symbol = m_arena.make<ShaderSymbol>();
    symbol->name = name.text;
    symbol->kind = kind;
    symbol->scope = scope;
    symbol->token = static_cast<u32>(&name - m_tokens.data());
    symbol->shadowed = existing ? *existing : nullptr;
    symbol->previousInScope = m_scopes.last().symbols;
    m_scopes.last().symbols = symbol;
    m_symbols.set(symbol->name, symbol);
    u32* const seen = m_seenNames.find(symbol->name);
    if (seen && scope > 1) {
        char number[24];
        Vector<char, Pool::Script> text;
        text.append(number, static_cast<usize>(snprintf(number, sizeof(number), "webgl_%ux", ++*seen)));
        const StringView own = driverName(symbol->name);
        text.append(own.data(), own.length());
        symbol->driverName = keep(text);
        m_renames.set(symbol->token, symbol->driverName);
    } else if (!seen) {
        m_seenNames.set(symbol->name, 0);
    }
    return symbol;
}

void ShaderParser::use(ShaderSymbol& symbol)
{
    symbol.used = true;
    if (symbol.block)
        symbol.block->used = true;
}

bool ShaderParser::run(CompiledShader& output)
{
    while (token().kind != TokenKind::End) {
        if (!externalDeclaration())
            return false;
    }
    return finish(output);
}

bool ShaderParser::externalDeclaration()
{
    if (at(Symbol::Semicolon)) {
        cut(m_position, m_position + 1);
        advance();
        return true;
    }
    if (atWord("precision"))
        return precisionStatement();
    if (atWord("invariant") && ahead().isIdentifier() && ahead(2).kind == TokenKind::Symbol && (ahead(2).is(Symbol::Semicolon) || ahead(2).is(Symbol::Comma)))
        return invariantStatement();
    const Token& first = token();
    Qualifiers qualifiers;
    if (!readQualifiers(qualifiers, false))
        return false;
    if (at(Symbol::Semicolon) && qualifiers.any && !m_old && qualifiers.hasStorage) {
        if (qualifiers.storage != Storage::Uniform || !qualifiers.hasBlockLayout)
            return failAt(first, "empty declaration");
        return failAt(first, "default uniform block layout is not supported here");
    }
    if (!m_old && qualifiers.storage == Storage::Uniform && token().isIdentifier() && ahead().is(Symbol::LeftBrace))
        return uniformBlock(qualifiers);
    if (qualifiers.hasBlockLayout)
        return failAt(first, "layout applies only to uniform blocks");
    Type type;
    if (!readTypeSpecifier(type, true))
        return false;
    if (token().isIdentifier() && ahead().is(Symbol::LeftParen)) {
        if (qualifiers.hasStorage || qualifiers.invariant || qualifiers.hasInterpolation || qualifiers.hasLayout)
            return failAt(first, "qualifier is not allowed on a function");
        return functionDeclaration(type, qualifiers);
    }
    return readDeclarators(qualifiers, type, true, false);
}

bool ShaderParser::precisionStatement()
{
    advance();
    const Precision precision = precisionNamed(token().text);
    if (precision == Precision::None)
        return fail("expected a precision qualifier");
    advance();
    const TypeName* const named = token().isIdentifier() ? typeNamed(token().text, m_old) : nullptr;
    if (!named || !(named->type.isSampler() || named->type == Type::scalar(Basic::Float) || named->type == Type::scalar(Basic::Int)))
        return fail("precision applies only to float, int and sampler types");
    Precision* const precisions = m_scopes.last().precisions;
    precisions[static_cast<u32>(named->type.basic)] = precision;
    if (named->type.basic == Basic::Int)
        precisions[static_cast<u32>(Basic::Uint)] = precision;
    advance();
    return expect(Symbol::Semicolon, "expected ';' after the precision statement");
}

bool ShaderParser::invariantStatement()
{
    do {
        advance();
        const Token& name = token();
        ShaderSymbol* const symbol = name.isIdentifier() ? find(name.text) : nullptr;
        if (!symbol || symbol->kind != ShaderSymbol::Kind::Variable)
            return fail("undeclared name in an invariant statement");
        const bool varying = symbol->storage == Storage::VaryingOutput || (m_old && symbol->storage == Storage::VaryingInput);
        const bool output = symbol->storage == Storage::FragmentOutput || symbol->storage == Storage::WritableBuiltin;
        const bool input = m_old && (name.text == StringView("gl_FragCoord") || name.text == StringView("gl_PointCoord"));
        if (!varying && !output && !input)
            return fail("only outputs and varyings can be invariant");
        symbol->invariant = true;
        advance();
    } while (at(Symbol::Comma));
    return expect(Symbol::Semicolon, "expected ';' after the invariant statement");
}

bool ShaderParser::readLayout(Qualifiers& qualifiers)
{
    advance();
    if (!expect(Symbol::LeftParen, "expected '(' after layout"))
        return false;
    do {
        const Token& name = token();
        const auto is = [&](const char* wanted) { return name.text == StringView::fromCString(wanted); };
        advance();
        if (is("location")) {
            if (!expect(Symbol::Assign, "expected '=' after location"))
                return false;
            Expression value;
            const Token& where = token();
            i64 location = 0;
            if (!literal(value) || !constantInteger(value, location) || location < 0 || location > 255)
                return failAt(where, "invalid location");
            qualifiers.location = static_cast<i32>(location);
            qualifiers.hasLayout = true;
        } else if (is("std140") || is("shared") || is("packed")) {
            qualifiers.layout = is("std140") ? 1 : 0;
            qualifiers.hasBlockLayout = true;
            if (!is("std140"))
                insertBefore(m_position - 1, "std140 "), cut(m_position - 1, m_position);
        } else if (is("row_major") || is("column_major")) {
            qualifiers.rowMajor = is("row_major");
            qualifiers.hasBlockLayout = true;
        } else {
            return failAt(name, "unknown layout qualifier");
        }
    } while (take(Symbol::Comma));
    return expect(Symbol::RightParen, "expected ')' after layout");
}

bool ShaderParser::readQualifiers(Qualifiers& qualifiers, bool parameter)
{
    const bool vertex = m_options.stage == ShaderStage::Vertex;
    const auto store = [&](Storage storage) {
        if (qualifiers.hasStorage && !(parameter && qualifiers.storage == Storage::ParameterConstant && storage == Storage::ParameterIn))
            return fail("conflicting storage qualifiers");
        if (!(parameter && qualifiers.storage == Storage::ParameterConstant))
            qualifiers.storage = storage;
        qualifiers.hasStorage = true;
        advance();
        return true;
    };
    while (token().isIdentifier()) {
        const Precision precision = precisionNamed(token().text);
        if (precision != Precision::None) {
            if (qualifiers.precision != Precision::None)
                return fail("duplicate precision qualifier");
            qualifiers.precision = precision;
            advance();
        } else if (atWord("const")) {
            if (!store(parameter ? Storage::ParameterConstant : Storage::Constant))
                return false;
        } else if (atWord("in") && (parameter || !m_old)) {
            if (!store(parameter ? Storage::ParameterIn : vertex ? Storage::Attribute : Storage::VaryingInput))
                return false;
        } else if (atWord("out") && (parameter || !m_old)) {
            if (!store(parameter ? Storage::ParameterOut : vertex ? Storage::VaryingOutput : Storage::FragmentOutput))
                return false;
        } else if (atWord("inout") && parameter) {
            if (!store(Storage::ParameterInOut))
                return false;
        } else if (atWord("uniform") && !parameter) {
            if (!store(Storage::Uniform))
                return false;
        } else if (atWord("attribute") && !parameter && m_old) {
            if (!vertex)
                return fail("attributes exist only in vertex shaders");
            if (!store(Storage::Attribute))
                return false;
        } else if (atWord("varying") && !parameter && m_old) {
            if (vertex && m_input.allInvariant && !qualifiers.invariant)
                insertBefore(m_position, "invariant ");
            if (!store(vertex ? Storage::VaryingOutput : Storage::VaryingInput))
                return false;
        } else if (atWord("invariant") && !parameter) {
            if (qualifiers.invariant || (m_old && qualifiers.hasStorage))
                return fail("misplaced invariant qualifier");
            qualifiers.invariant = true;
            advance();
        } else if (!m_old && !parameter && (atWord("flat") || atWord("smooth"))) {
            if (qualifiers.hasInterpolation)
                return fail("duplicate interpolation qualifier");
            qualifiers.interpolation = atWord("flat") ? Interpolation::Flat : Interpolation::Smooth;
            qualifiers.hasInterpolation = true;
            advance();
        } else if (!m_old && !parameter && atWord("centroid")) {
            qualifiers.centroid = true;
            advance();
        } else if (!m_old && !parameter && atWord("layout")) {
            if (!readLayout(qualifiers))
                return false;
        } else {
            return true;
        }
        qualifiers.any = true;
    }
    return true;
}

bool ShaderParser::startsType() const
{
    if (!token().isIdentifier())
        return false;
    if (typeNamed(token().text, m_old) || atWord("struct"))
        return true;
    ShaderSymbol* const* const found = m_symbols.find(token().text);
    return found && (*found)->kind == ShaderSymbol::Kind::Structure;
}

bool ShaderParser::atDeclaration() const
{
    if (atWord("const") || precisionNamed(token().text) != Precision::None)
        return true;
    if (!m_old && (atWord("flat") || atWord("smooth") || atWord("centroid") || atWord("in") || atWord("out") || atWord("uniform")))
        return true;
    return startsType() && !ahead().is(Symbol::LeftParen) && !(ahead().is(Symbol::LeftBracket) && [&] {
        u32 distance = 2;
        while (ahead(distance).kind != TokenKind::End && !ahead(distance).is(Symbol::RightBracket))
            ++distance;
        return ahead(distance + 1).is(Symbol::LeftParen);
    }());
}

bool ShaderParser::readTypeSpecifier(Type& type, bool allowStructure)
{
    if (!token().isIdentifier())
        return fail("expected a type");
    if (atWord("struct")) {
        if (!allowStructure)
            return fail("structure cannot be defined here");
        if (!readStructure(type))
            return false;
    } else if (const TypeName* named = typeNamed(token().text, m_old)) {
        type = named->type;
        advance();
    } else {
        if (isReservedWord(token().text, m_input.version))
            return fail("reserved word");
        ShaderSymbol* const symbol = find(token().text);
        if (!symbol || symbol->kind != ShaderSymbol::Kind::Structure)
            return fail("unknown type");
        type = symbol->type;
        advance();
    }
    return m_old || !at(Symbol::LeftBracket) || readArraySize(type, true);
}

bool ShaderParser::readStructure(Type& type)
{
    advance();
    auto* structure = m_arena.make<Structure>();
    const Token* name = nullptr;
    if (!at(Symbol::LeftBrace)) {
        name = &token();
        if (!checkName(*name))
            return false;
        structure->name = name->text;
        advance();
    }
    if (!expect(Symbol::LeftBrace, "expected '{' in a structure"))
        return false;
    Vector<Field, Pool::Script> fields;
    while (!at(Symbol::RightBrace)) {
        const Token& first = token();
        Qualifiers qualifiers;
        const Precision precision = precisionNamed(token().text);
        if (precision != Precision::None) {
            qualifiers.precision = precision;
            advance();
        }
        Type base;
        if (!readTypeSpecifier(base, false))
            return false;
        if (base.basic == Basic::Void)
            return failAt(first, "structure member cannot be void");
        if (!applyPrecision(base, qualifiers, first))
            return false;
        do {
            const Token& member = token();
            if (!checkName(member))
                return false;
            for (const Field& existing : fields) {
                if (existing.name == member.text)
                    return failAt(member, "duplicate structure member");
            }
            advance();
            Field field { member.text, base };
            if (at(Symbol::LeftBracket) && !readArraySize(field.type, false))
                return false;
            structure->hasSampler |= containsSampler(field.type);
            structure->hasArray |= containsArray(field.type);
            if (field.type.structure)
                structure->depth = max(structure->depth, field.type.structure->depth + 1);
            fields.push(field);
        } while (take(Symbol::Comma));
        if (!expect(Symbol::Semicolon, "expected ';' after a structure member"))
            return false;
    }
    if (fields.isEmpty())
        return fail("structure has no members");
    if (structure->depth > kMaximumStructureDepth)
        return fail("structures are nested too deeply");
    advance();
    auto* copy = m_arena.makeArray<Field>(fields.size());
    for (usize index = 0; index < fields.size(); ++index)
        copy[index] = fields[index];
    structure->fields = copy;
    structure->count = static_cast<u32>(fields.size());
    type = Type::scalar(Basic::Structure);
    type.structure = structure;
    if (name) {
        ShaderSymbol* const symbol = declare(*name, ShaderSymbol::Kind::Structure);
        if (!symbol)
            return false;
        symbol->type = type;
    }
    return true;
}

bool ShaderParser::readArraySize(Type& type, bool allowUnsized)
{
    const Token& bracket = token();
    if (type.isArray())
        return fail("arrays of arrays are not supported");
    advance();
    if (at(Symbol::RightBracket)) {
        if (!allowUnsized || m_old)
            return failAt(bracket, "array size is missing");
        advance();
        type.elements = ~0u;
        return true;
    }
    Expression size;
    i64 value = 0;
    if (!expression(size))
        return false;
    if (!size.type.isScalar() || !size.type.isInteger() || !size.constant || !constantInteger(size, value))
        return failAt(bracket, "array size must be a constant integer");
    if (value <= 0 || value > 65536)
        return failAt(bracket, "invalid array size");
    type.elements = static_cast<u32>(value);
    return expect(Symbol::RightBracket, "expected ']' after an array size");
}

bool ShaderParser::applyPrecision(Type& type, const Qualifiers& qualifiers, const Token& where)
{
    const bool qualified = type.basic == Basic::Float || type.isInteger() || type.isSampler();
    if (qualifiers.precision != Precision::None && !qualified)
        return failAt(where, "precision qualifier does not apply to this type");
    if (!qualified)
        return true;
    type.precision = qualifiers.precision;
    if (type.precision == Precision::None)
        type.precision = m_scopes.last().precisions[static_cast<u32>(type.basic == Basic::Uint ? Basic::Int : type.basic)];
    return type.precision != Precision::None || failAt(where, "no precision specified for this type");
}

bool ShaderParser::checkGlobalQualifiers(const Qualifiers& qualifiers, const Type& type, const Token& where)
{
    const bool varying = qualifiers.storage == Storage::VaryingInput || qualifiers.storage == Storage::VaryingOutput;
    const bool output = qualifiers.storage == Storage::FragmentOutput;
    if (qualifiers.invariant && !(m_old ? varying : qualifiers.storage == Storage::VaryingOutput || output))
        return failAt(where, "invariant applies only to varyings");
    if ((qualifiers.hasInterpolation || qualifiers.centroid) && !varying)
        return failAt(where, "interpolation applies only to varyings");
    if (qualifiers.storage == Storage::Attribute) {
        if (type.structure || type.isArray() || type.basic == Basic::Bool || type.isSampler() || (m_old && type.basic != Basic::Float))
            return failAt(where, "invalid attribute type");
    } else if (varying) {
        if (type.isSampler() || containsBoolean(type) || (m_old && (type.structure || type.basic != Basic::Float)))
            return failAt(where, "invalid varying type");
        const bool integral = type.isInteger() || type.structure;
        if (integral && qualifiers.interpolation != Interpolation::Flat && (type.isInteger() || !m_old) && !type.structure)
            return failAt(where, "integer varyings must be flat");
        if (type.structure && (type.isArray() || type.structure->depth > 1 || type.structure->hasArray || type.structure->hasSampler))
            return failAt(where, "invalid varying type");
    } else if (output) {
        if (type.structure || type.isMatrix() || type.basic == Basic::Bool || type.isSampler())
            return failAt(where, "invalid fragment output type");
    }
    if (qualifiers.hasLayout && qualifiers.storage != Storage::Attribute && !output)
        return failAt(where, "location applies only to vertex inputs and fragment outputs");
    return true;
}

bool ShaderParser::readDeclarators(const Qualifiers& qualifiers, const Type& type, bool global, bool loop)
{
    const u32 start = m_position;
    const Token& where = m_tokens[start ? start - 1 : 0];
    if (!global && qualifiers.storage != Storage::Temporary && qualifiers.storage != Storage::Constant)
        return failAt(where, "storage qualifier is not allowed here");
    Type base = type;
    if (at(Symbol::Semicolon) || at(Symbol::Comma)) {
        if (at(Symbol::Semicolon)) {
            if (!type.structure) {
                u32 first = start;
                while (first && !m_tokens[first - 1].is(Symbol::Semicolon) && !m_tokens[first - 1].is(Symbol::LeftBrace) && !m_tokens[first - 1].is(Symbol::RightBrace)
                    && !m_tokens[first - 1].is(Symbol::RightParen) && m_tokens[first - 1].text != StringView("else"))
                    --first;
                cut(first, global || m_inBlock ? start + 1 : start);
            }
            advance();
            return true;
        }
        cut(m_position, m_position + 1);
        advance();
    }
    if (type.basic == Basic::Void)
        return failAt(where, "variable cannot be void");
    if (!applyPrecision(base, qualifiers, where))
        return false;
    if (containsSampler(base) && qualifiers.storage != Storage::Uniform)
        return failAt(where, "samplers must be uniforms");
    if (global && !checkGlobalQualifiers(qualifiers, base, where))
        return false;
    do {
        const Token& name = token();
        if (!checkName(name))
            return false;
        advance();
        Type declared = base;
        if (at(Symbol::LeftBracket) && !readArraySize(declared, true))
            return false;
        if (declared.isArray() && qualifiers.storage == Storage::Attribute)
            return failAt(name, "attributes cannot be arrays");
        if (declared.isArray() && m_old && qualifiers.storage == Storage::Constant)
            return failAt(name, "constant arrays are not supported");
        Expression initial;
        const u32 assignment = m_position;
        const bool initialized = at(Symbol::Assign);
        if (initialized) {
            if (!readInitializer(initial, declared, qualifiers, global))
                return false;
        } else if (qualifiers.storage == Storage::Constant) {
            return failAt(name, "constant has no initializer");
        } else if (declared.elements == ~0u) {
            return failAt(name, "array size is missing");
        }
        ShaderSymbol* const symbol = declare(name, ShaderSymbol::Kind::Variable);
        if (!symbol)
            return false;
        symbol->storage = qualifiers.storage;
        symbol->type = declared;
        symbol->value = qualifiers.storage == Storage::Constant ? initial.value : nullptr;
        symbol->invariant = qualifiers.invariant || (m_input.allInvariant && qualifiers.storage == Storage::VaryingOutput);
        symbol->interpolation = qualifiers.interpolation;
        symbol->centroid = qualifiers.centroid;
        symbol->location = qualifiers.location;
        if (qualifiers.storage != Storage::Temporary && qualifiers.storage != Storage::Constant)
            m_interface.push(symbol);
        if (qualifiers.storage == Storage::Temporary && !initialized) {
            if (!global && at(Symbol::Comma) && (declared.isArray() || declared.structure)) {
                if (!initializeBeforeComma(*symbol, start))
                    return false;
            } else if (!loop) {
                initializeVariable(*symbol, m_position);
            }
        }
        if (initialized && global && !initial.constant) {
            m_deferred.push({ name.text, assignment + 1, m_position });
            cut(assignment, m_position);
        }
    } while (take(Symbol::Comma));
    return expect(Symbol::Semicolon, "expected ';' after a declaration");
}

bool ShaderParser::readInitializer(Expression& value, Type& type, const Qualifiers& qualifiers, bool global)
{
    const Token& where = token();
    if (qualifiers.storage != Storage::Temporary && qualifiers.storage != Storage::Constant)
        return fail("this variable cannot have an initializer");
    advance();
    m_inGlobalInitializer = global;
    const bool parsed = assignment(value);
    m_inGlobalInitializer = false;
    if (!parsed)
        return false;
    if (type.elements == ~0u)
        type.elements = value.type.elements;
    if (!(value.type == type))
        return failAt(where, "initializer has a different type");
    if (m_old && containsArray(type))
        return failAt(where, "arrays cannot be initialized");
    if (qualifiers.storage == Storage::Constant && !value.constant)
        return failAt(where, "constant initializer is not constant");
    if (global && !m_old && !value.constant)
        return failAt(where, "global initializer is not constant");
    return true;
}

bool ShaderParser::uniformBlock(const Qualifiers& qualifiers)
{
    const Token& name = token();
    if (!checkName(name))
        return false;
    if (qualifiers.invariant || qualifiers.hasInterpolation || qualifiers.centroid || qualifiers.hasLayout || qualifiers.precision != Precision::None)
        return failAt(name, "qualifier is not allowed on a uniform block");
    ShaderSymbol* const blockSymbol = declare(name, ShaderSymbol::Kind::Block);
    if (!blockSymbol)
        return false;
    advance();
    advance();
    auto* block = m_arena.make<ShaderBlock>();
    block->name = name.text;
    block->rowMajor = qualifiers.rowMajor;
    block->layout = qualifiers.layout;
    Vector<Field, Pool::Script> fields;
    Vector<const Token*, Pool::Script> names;
    while (!at(Symbol::RightBrace)) {
        const Token& first = token();
        Qualifiers member;
        if (!readQualifiers(member, false))
            return false;
        if ((member.hasStorage && member.storage != Storage::Uniform) || member.invariant || member.hasInterpolation || member.centroid || member.hasLayout)
            return failAt(first, "invalid qualifier in a uniform block");
        Type base;
        if (!readTypeSpecifier(base, false) || !applyPrecision(base, member, first))
            return false;
        if (containsSampler(base) || base.basic == Basic::Void)
            return failAt(first, "invalid type in a uniform block");
        do {
            const Token& field = token();
            if (!checkName(field))
                return false;
            for (const Field& existing : fields) {
                if (existing.name == field.text)
                    return failAt(field, "duplicate block member");
            }
            advance();
            Field entry { field.text, base };
            if (at(Symbol::LeftBracket) && !readArraySize(entry.type, false))
                return false;
            fields.push(entry);
            names.push(&field);
        } while (take(Symbol::Comma));
        if (!expect(Symbol::Semicolon, "expected ';' after a block member"))
            return false;
    }
    if (fields.isEmpty())
        return fail("uniform block has no members");
    advance();
    auto* copy = m_arena.makeArray<Field>(fields.size());
    for (usize index = 0; index < fields.size(); ++index)
        copy[index] = fields[index];
    block->fields = copy;
    block->count = static_cast<u32>(fields.size());
    if (at(Symbol::Semicolon)) {
        for (usize index = 0; index < fields.size(); ++index) {
            ShaderSymbol* const symbol = declare(*names[index], ShaderSymbol::Kind::Variable);
            if (!symbol)
                return false;
            symbol->storage = Storage::Uniform;
            symbol->type = fields[index].type;
            symbol->block = block;
        }
    } else {
        const Token& instance = token();
        ShaderSymbol* const symbol = declare(instance, ShaderSymbol::Kind::Variable);
        if (!symbol)
            return false;
        advance();
        auto* structure = m_arena.make<Structure>();
        structure->fields = copy;
        structure->count = block->count;
        structure->hasArray = true;
        symbol->storage = Storage::Uniform;
        symbol->type = Type::scalar(Basic::Structure);
        symbol->type.structure = structure;
        symbol->block = block;
        block->instance = instance.text;
        if (at(Symbol::LeftBracket) && !readArraySize(symbol->type, false))
            return false;
        block->elements = symbol->type.elements;
    }
    m_blocks.push(block);
    return expect(Symbol::Semicolon, "expected ';' after a uniform block");
}

bool ShaderParser::functionDeclaration(const Type& resultType, const Qualifiers& qualifiers)
{
    const Token& name = token();
    if (!checkName(name))
        return false;
    if (m_scopes.size() != 2)
        return fail("function can be declared only in the global scope");
    Type result = resultType;
    if (containsSampler(result) || (m_old && containsArray(result)))
        return failAt(name, "invalid function result type");
    if (result.basic != Basic::Void && !applyPrecision(result, qualifiers, name))
        return false;
    if (!m_old && builtinFunctions(name.text).first != builtinFunctions(name.text).last)
        return failAt(name, "built-in functions cannot be redeclared");
    advance();
    advance();
    Vector<ShaderFunction::Parameter, Pool::Script> parameters;
    Vector<const Token*, Pool::Script> names;
    if (atWord("void") && ahead().is(Symbol::RightParen)) {
        advance();
    } else if (!at(Symbol::RightParen)) {
        do {
            const Token& first = token();
            Qualifiers parameter;
            if (!readQualifiers(parameter, true))
                return false;
            ShaderFunction::Parameter entry { {}, parameter.hasStorage ? parameter.storage : Storage::ParameterIn };
            if (!readTypeSpecifier(entry.type, false))
                return false;
            if (entry.type.basic == Basic::Void)
                return failAt(first, "parameter cannot be void");
            if (!applyPrecision(entry.type, parameter, first))
                return false;
            if (containsSampler(entry.type) && entry.storage != Storage::ParameterIn && entry.storage != Storage::ParameterConstant)
                return failAt(first, "samplers cannot be output parameters");
            const Token* parameterName = nullptr;
            if (token().isIdentifier()) {
                parameterName = &token();
                if (!checkName(*parameterName))
                    return false;
                advance();
            }
            if (at(Symbol::LeftBracket) && !readArraySize(entry.type, false))
                return false;
            parameters.push(entry);
            names.push(parameterName);
        } while (take(Symbol::Comma));
    }
    if (!expect(Symbol::RightParen, "expected ')' after parameters"))
        return false;
    ShaderSymbol** const existing = m_symbols.find(name.text);
    ShaderSymbol* symbol = existing ? *existing : nullptr;
    if (symbol && symbol->kind != ShaderSymbol::Kind::Function)
        return failAt(name, "name is already declared in this scope");
    if (!symbol && !(symbol = declare(name, ShaderSymbol::Kind::Function)))
        return false;
    ShaderFunction* function = nullptr;
    for (ShaderFunction* candidate = symbol->functions; candidate && !function; candidate = candidate->next) {
        bool same = candidate->parameterCount == parameters.size();
        for (u32 index = 0; same && index < candidate->parameterCount; ++index)
            same = candidate->parameters[index].type == parameters[index].type;
        if (same)
            function = candidate;
    }
    const bool defines = at(Symbol::LeftBrace);
    if (function) {
        if (!(function->result == result))
            return failAt(name, "function is redeclared with a different result");
        for (u32 index = 0; index < function->parameterCount; ++index) {
            const auto normalized = [](Storage storage) { return storage == Storage::ParameterConstant ? Storage::ParameterIn : storage; };
            if (normalized(function->parameters[index].storage) != normalized(parameters[index].storage))
                return failAt(name, "function is redeclared with different parameter qualifiers");
        }
        if (defines ? function->defined : function->declared || function->defined)
            return failAt(name, "function is already declared");
    } else {
        function = m_arena.make<ShaderFunction>();
        auto* copy = static_cast<ShaderFunction::Parameter*>(m_arena.allocate(sizeof(ShaderFunction::Parameter) * (parameters.size() + 1), alignof(ShaderFunction::Parameter)));
        for (usize index = 0; index < parameters.size(); ++index)
            copy[index] = parameters[index];
        function->name = name.text;
        function->result = result;
        function->parameters = copy;
        function->parameterCount = static_cast<u32>(parameters.size());
        function->next = symbol->functions;
        function->line = name.line;
        symbol->functions = function;
        m_functions.push(function);
    }
    if (name.text == StringView("main")) {
        if (!parameters.isEmpty() || result.basic != Basic::Void)
            return failAt(name, "main must take no parameters and return nothing");
        m_main = function;
    }
    if (!defines) {
        function->declared = true;
        return expect(Symbol::Semicolon, "expected a function body or ';'");
    }
    function->defined = true;
    enterScope();
    for (usize index = 0; index < parameters.size(); ++index) {
        if (!names[index])
            continue;
        ShaderSymbol* const parameter = declare(*names[index], ShaderSymbol::Kind::Variable);
        if (!parameter)
            return false;
        parameter->storage = parameters[index].storage;
        parameter->type = parameters[index].type;
    }
    const bool parsed = functionBody(*function, static_cast<u32>(&name - m_tokens.data()));
    leaveScope();
    return parsed;
}

bool ShaderParser::functionBody(ShaderFunction& function, u32 name)
{
    const u32 body = m_position;
    m_function = &function;
    m_flow = {};
    if (&function == m_main)
        m_mainBody = m_position;
    const bool parsed = compoundStatement(false);
    m_function = nullptr;
    if (parsed && function.result.basic != Basic::Void && m_flow.returns.isEmpty()) {
        m_log.error(function.line, function.name, "function does not return a value");
        m_failed = true;
        return false;
    }
    if (parsed && m_old && &function != m_main && m_flow.branchesDeeply)
        unfoldReturns(function, name, body);
    return parsed;
}

bool ShaderParser::compoundStatement(bool ownScope)
{
    if (!expect(Symbol::LeftBrace, "expected '{'"))
        return false;
    if (ownScope)
        enterScope();
    const bool wasInBlock = m_inBlock;
    m_inBlock = true;
    bool parsed = true;
    Vector<u32, Pool::Script> remainders;
    while (parsed && !at(Symbol::RightBrace)) {
        const usize returns = m_flow.returns.size();
        if (token().kind == TokenKind::End)
            parsed = fail("expected '}'");
        else
            parsed = statement(true);
        if (!m_loops && m_flow.returns.size() != returns && !at(Symbol::RightBrace))
            remainders.push(m_position);
    }
    for (const u32 first : remainders)
        m_flow.remainders.push({ first, m_position });
    m_inBlock = wasInBlock;
    if (ownScope)
        leaveScope();
    if (parsed)
        advance();
    return parsed;
}

bool ShaderParser::statement(bool ownScope)
{
    Nesting nesting(*this);
    if (!nesting.allowed())
        return false;
    if (at(Symbol::LeftBrace))
        return compoundStatement(ownScope);
    if (take(Symbol::Semicolon))
        return true;
    if (atWord("if"))
        return conditionalStatement();
    if (atWord("for"))
        return forStatement();
    if (atWord("while"))
        return whileStatement();
    if (atWord("do"))
        return doStatement();
    if (!m_old && atWord("switch"))
        return switchStatement();
    if (atWord("break") || atWord("continue") || atWord("return") || atWord("discard"))
        return jumpStatement();
    if (atWord("precision"))
        return precisionStatement();
    if (atWord("invariant"))
        return fail("invariant is allowed only in the global scope");
    if (atDeclaration())
        return declarationStatement();
    Expression ignored;
    return expression(ignored) && expect(Symbol::Semicolon, "expected ';' after an expression");
}

bool ShaderParser::declarationStatement()
{
    Qualifiers qualifiers;
    Type type;
    if (!readQualifiers(qualifiers, false) || !readTypeSpecifier(type, true))
        return false;
    if (token().isIdentifier() && ahead().is(Symbol::LeftParen))
        return fail("function can be declared only in the global scope");
    if (qualifiers.invariant || qualifiers.hasInterpolation || qualifiers.centroid || qualifiers.hasLayout || qualifiers.hasBlockLayout)
        return fail("qualifier is not allowed on a local variable");
    return readDeclarators(qualifiers, type, false, m_loopHeader);
}

bool ShaderParser::condition()
{
    const Token& where = token();
    Expression value;
    if (!expression(value))
        return false;
    return value.type.isBoolean() || failAt(where, "condition must be a boolean");
}

bool ShaderParser::conditionalStatement()
{
    const bool wasInBlock = m_inBlock;
    advance();
    if (!expect(Symbol::LeftParen, "expected '(' after if") || !condition() || !expect(Symbol::RightParen, "expected ')' after a condition"))
        return false;
    m_inBlock = false;
    ++m_flow.branches;
    enterScope();
    bool parsed = statement(false);
    leaveScope();
    if (parsed && atWord("else")) {
        advance();
        enterScope();
        parsed = statement(false);
        leaveScope();
    }
    --m_flow.branches;
    m_inBlock = wasInBlock;
    return parsed;
}

bool ShaderParser::switchStatement()
{
    advance();
    const Token& where = token();
    Expression value;
    if (!expect(Symbol::LeftParen, "expected '(' after switch") || !expression(value) || !expect(Symbol::RightParen, "expected ')' after a switch value"))
        return false;
    if (!value.type.isScalar() || !value.type.isInteger())
        return failAt(where, "switch value must be an integer");
    if (!expect(Symbol::LeftBrace, "expected '{' after switch"))
        return false;
    enterScope();
    ++m_switches;
    const bool wasInBlock = m_inBlock;
    m_inBlock = true;
    Vector<i64, Pool::Script> labels;
    bool parsed = true, labelled = false, hasDefault = false, lastWasLabel = false;
    while (parsed && !at(Symbol::RightBrace)) {
        const Token& label = token();
        if (label.kind == TokenKind::End) {
            parsed = fail("expected '}'");
        } else if (atWord("case")) {
            advance();
            Expression constant;
            i64 number = 0;
            parsed = expression(constant);
            if (parsed && (!constant.constant || !(constant.type == value.type) || !constantInteger(constant, number)))
                parsed = failAt(label, "case label must be a constant of the switch type");
            for (usize index = 0; parsed && index < labels.size(); ++index) {
                if (labels[index] == number)
                    parsed = failAt(label, "duplicate case label");
            }
            labels.push(number);
            parsed = parsed && expect(Symbol::Colon, "expected ':' after a case label");
            labelled = lastWasLabel = true;
        } else if (atWord("default")) {
            advance();
            parsed = !hasDefault || failAt(label, "duplicate default label");
            parsed = parsed && expect(Symbol::Colon, "expected ':' after default");
            labelled = lastWasLabel = hasDefault = true;
        } else {
            parsed = (labelled || fail("statement before the first case label")) && statement(true);
            lastWasLabel = false;
        }
    }
    if (parsed && lastWasLabel)
        parsed = fail("the last case label has no statement");
    m_inBlock = wasInBlock;
    --m_switches;
    leaveScope();
    if (parsed)
        advance();
    return parsed;
}

bool ShaderParser::restrictedLoopHeader()
{
    const Token& start = token();
    const Precision precision = precisionNamed(start.text);
    if (precision != Precision::None)
        advance();
    if (!atWord("int") && !atWord("float"))
        return fail("loop must declare an int or float index");
    const bool integral = atWord("int");
    advance();
    const Token& name = token();
    if (!checkName(name))
        return false;
    advance();
    Expression first;
    if (!expect(Symbol::Assign, "loop index must be initialized") || !assignment(first))
        return false;
    const Type type = Type::scalar(integral ? Basic::Int : Basic::Float);
    if (!first.constant || !(first.type == type))
        return failAt(start, "loop index must be initialized with a constant");
    if (!expect(Symbol::Semicolon, "expected ';' in a loop header"))
        return false;
    ShaderSymbol* const symbol = declare(name, ShaderSymbol::Kind::Variable);
    if (!symbol)
        return false;
    symbol->type = type;
    symbol->type.precision = precision == Precision::None ? m_scopes.last().precisions[static_cast<u32>(type.basic)] : precision;
    if (symbol->type.precision == Precision::None)
        return failAt(name, "no precision specified for this type");
    symbol->loopIndex = true;
    if (find(token().text) != symbol)
        return fail("loop condition must start with the loop index");
    advance();
    const Token& relation = token();
    if (!at(Symbol::Less) && !at(Symbol::LessEqual) && !at(Symbol::Greater) && !at(Symbol::GreaterEqual) && !at(Symbol::Equal) && !at(Symbol::NotEqual))
        return fail("invalid loop condition");
    advance();
    Expression last;
    if (!binary(last, 9))
        return false;
    if (!last.constant || !(last.type == type))
        return failAt(relation, "loop limit must be a constant");
    if (!expect(Symbol::Semicolon, "expected ';' in a loop header"))
        return false;
    double step = 0;
    if (at(Symbol::Increment) || at(Symbol::Decrement)) {
        step = at(Symbol::Increment) ? 1 : -1;
        advance();
        if (find(token().text) != symbol)
            return fail("loop must change its index");
        advance();
    } else {
        if (find(token().text) != symbol)
            return fail("loop must change its index");
        advance();
        const Token& change = token();
        if (at(Symbol::Increment) || at(Symbol::Decrement)) {
            step = at(Symbol::Increment) ? 1 : -1;
            advance();
        } else if (at(Symbol::AddAssign) || at(Symbol::SubtractAssign)) {
            advance();
            Expression amount;
            if (!assignment(amount))
                return false;
            if (!amount.constant || !(amount.type == type))
                return failAt(change, "loop step must be a constant");
            step = amount.value ? (change.is(Symbol::AddAssign) ? amount.value[0] : -amount.value[0]) : 0;
        } else {
            return fail("invalid loop step");
        }
    }
    if (integral && first.value && last.value && step) {
        const double from = first.value[0], to = last.value[0];
        if (step > 0 && (relation.is(Symbol::Less) || relation.is(Symbol::LessEqual)))
            symbol->low = from, symbol->high = relation.is(Symbol::Less) ? to - 1 : to, symbol->ranged = true;
        else if (step < 0 && (relation.is(Symbol::Greater) || relation.is(Symbol::GreaterEqual)))
            symbol->low = relation.is(Symbol::Greater) ? to + 1 : to, symbol->high = from, symbol->ranged = true;
        symbol->ranged &= symbol->low <= symbol->high && fabs(symbol->low) < 1e9 && fabs(symbol->high) < 1e9;
    }
    return true;
}

bool ShaderParser::forStatement()
{
    const u32 first = m_position;
    const usize returns = m_flow.returns.size();
    advance();
    if (!expect(Symbol::LeftParen, "expected '(' after for"))
        return false;
    enterScope();
    const bool wasInBlock = m_inBlock;
    m_inBlock = false;
    bool parsed = true;
    if (m_old) {
        parsed = restrictedLoopHeader();
    } else {
        m_loopHeader = true;
        parsed = at(Symbol::Semicolon) ? take(Symbol::Semicolon) : statement(true);
        m_loopHeader = false;
        if (parsed && !at(Symbol::Semicolon)) {
            if (atDeclaration()) {
                Qualifiers qualifiers;
                Type type;
                Expression value;
                parsed = readQualifiers(qualifiers, false) && readTypeSpecifier(type, false);
                const Token& name = token();
                const bool boolean = type.isBoolean();
                advance();
                parsed = parsed && expect(Symbol::Assign, "expected '=' in a loop condition") && assignment(value);
                if (parsed && (!boolean || !value.type.isBoolean()))
                    parsed = failAt(name, "condition must be a boolean");
                if (ShaderSymbol* symbol = parsed ? declare(name, ShaderSymbol::Kind::Variable) : nullptr)
                    symbol->type = type;
                else
                    parsed = false;
            } else {
                parsed = condition();
            }
        }
        parsed = parsed && expect(Symbol::Semicolon, "expected ';' in a loop header");
        Expression ignored;
        if (parsed && !at(Symbol::RightParen))
            parsed = expression(ignored);
    }
    parsed = parsed && expect(Symbol::RightParen, "expected ')' after a loop header");
    ++m_loops;
    parsed = parsed && statement(false);
    --m_loops;
    if (m_loops && m_flow.returns.size() != returns)
        m_flow.innerLoops.push({ first, m_position });
    m_inBlock = wasInBlock;
    leaveScope();
    return parsed;
}

bool ShaderParser::whileStatement()
{
    if (m_old)
        return fail("while loops are not supported");
    advance();
    if (!expect(Symbol::LeftParen, "expected '(' after while"))
        return false;
    const bool wasInBlock = m_inBlock;
    m_inBlock = false;
    enterScope();
    bool parsed = true;
    if (atDeclaration()) {
        Qualifiers qualifiers;
        Type type;
        Expression value;
        parsed = readQualifiers(qualifiers, false) && readTypeSpecifier(type, false);
        const Token& name = token();
        advance();
        parsed = parsed && expect(Symbol::Assign, "expected '=' in a loop condition") && assignment(value);
        if (parsed && (!type.isBoolean() || !value.type.isBoolean()))
            parsed = failAt(name, "condition must be a boolean");
        if (ShaderSymbol* symbol = parsed ? declare(name, ShaderSymbol::Kind::Variable) : nullptr)
            symbol->type = type;
        else
            parsed = false;
    } else {
        parsed = condition();
    }
    parsed = parsed && expect(Symbol::RightParen, "expected ')' after a condition");
    ++m_loops;
    enterScope();
    parsed = parsed && statement(false);
    leaveScope();
    --m_loops;
    leaveScope();
    m_inBlock = wasInBlock;
    return parsed;
}

bool ShaderParser::doStatement()
{
    if (m_old)
        return fail("do loops are not supported");
    advance();
    const bool wasInBlock = m_inBlock;
    m_inBlock = false;
    ++m_loops;
    enterScope();
    bool parsed = statement(false);
    leaveScope();
    --m_loops;
    m_inBlock = wasInBlock;
    if (!parsed)
        return false;
    if (!atWord("while"))
        return fail("expected while after a do loop");
    advance();
    return expect(Symbol::LeftParen, "expected '(' after while") && condition() && expect(Symbol::RightParen, "expected ')' after a condition")
        && expect(Symbol::Semicolon, "expected ';' after a do loop");
}

bool ShaderParser::jumpStatement()
{
    const Token& word = token();
    const u32 first = m_position;
    advance();
    if (word.text == StringView("return")) {
        Expression value;
        const bool hasValue = !at(Symbol::Semicolon);
        if (hasValue && !expression(value))
            return false;
        const Type& expected = m_function->result;
        if (hasValue ? expected.basic == Basic::Void || !(value.type == expected) : expected.basic != Basic::Void)
            return failAt(word, "returned value does not match the function result");
        m_flow.returns.push({ first, m_position, m_loops != 0 });
        m_flow.branchesDeeply |= m_flow.branches > 1;
    } else if (word.text == StringView("discard")) {
        if (m_options.stage != ShaderStage::Fragment)
            return failAt(word, "discard is allowed only in fragment shaders");
    } else if (word.text == StringView("continue")) {
        if (!m_loops)
            return failAt(word, "continue outside of a loop");
    } else if (!m_loops && !m_switches) {
        return failAt(word, "break outside of a loop");
    }
    return expect(Symbol::Semicolon, "expected ';' after a jump statement");
}

}
