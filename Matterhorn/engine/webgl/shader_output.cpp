#include "webgl/shader_parser.h"

#include <stdio.h>

namespace mh::webgl {

namespace {

struct BuiltinConstant {
    const char* name;
    i32 ShaderLimits::* value;
    bool inVersion100;
    bool inVersion300;
};

constexpr BuiltinConstant kConstants[] = {
    { "gl_MaxVertexAttribs", &ShaderLimits::vertexAttributes, true, true },
    { "gl_MaxVertexUniformVectors", &ShaderLimits::vertexUniformVectors, true, true },
    { "gl_MaxVaryingVectors", &ShaderLimits::varyingVectors, true, false },
    { "gl_MaxVertexTextureImageUnits", &ShaderLimits::vertexTextureUnits, true, true },
    { "gl_MaxCombinedTextureImageUnits", &ShaderLimits::combinedTextureUnits, true, true },
    { "gl_MaxTextureImageUnits", &ShaderLimits::textureUnits, true, true },
    { "gl_MaxFragmentUniformVectors", &ShaderLimits::fragmentUniformVectors, true, true },
    { "gl_MaxDrawBuffers", &ShaderLimits::drawBuffers, true, true },
    { "gl_MaxVertexOutputVectors", &ShaderLimits::vertexOutputVectors, false, true },
    { "gl_MaxFragmentInputVectors", &ShaderLimits::fragmentInputVectors, false, true },
    { "gl_MinProgramTexelOffset", &ShaderLimits::minimumTexelOffset, false, true },
    { "gl_MaxProgramTexelOffset", &ShaderLimits::maximumTexelOffset, false, true },
};

const BuiltinConstant* findConstant(StringView name)
{
    for (const BuiltinConstant& constant : kConstants) {
        if (name == StringView::fromCString(constant.name))
            return &constant;
    }
    return nullptr;
}

constexpr Field kDepthRangeFields[] = {
    { "near", { Basic::Float, 1, 1, Precision::High, 0, nullptr } },
    { "far", { Basic::Float, 1, 1, Precision::High, 0, nullptr } },
    { "diff", { Basic::Float, 1, 1, Precision::High, 0, nullptr } },
};

constexpr Structure kDepthRange { "gl_DepthRangeParameters", kDepthRangeFields, 3, 1, false, false };

struct BuiltinVariable {
    const char* name;
    Type type;
    Storage storage;
    ShaderStage stage;
    bool inVersion100;
    bool inVersion300;
    u32 extension;
};

constexpr BuiltinVariable kVariables[] = {
    { "gl_Position", { Basic::Float, 1, 4, Precision::High, 0, nullptr }, Storage::WritableBuiltin, ShaderStage::Vertex, true, true, 0 },
    { "gl_PointSize", { Basic::Float, 1, 1, Precision::Medium, 0, nullptr }, Storage::WritableBuiltin, ShaderStage::Vertex, true, true, 0 },
    { "gl_VertexID", { Basic::Int, 1, 1, Precision::High, 0, nullptr }, Storage::ReadOnlyBuiltin, ShaderStage::Vertex, false, true, 0 },
    { "gl_InstanceID", { Basic::Int, 1, 1, Precision::High, 0, nullptr }, Storage::ReadOnlyBuiltin, ShaderStage::Vertex, false, true, 0 },
    { "gl_FragCoord", { Basic::Float, 1, 4, Precision::Medium, 0, nullptr }, Storage::ReadOnlyBuiltin, ShaderStage::Fragment, true, true, 0 },
    { "gl_FrontFacing", { Basic::Bool, 1, 1, Precision::None, 0, nullptr }, Storage::ReadOnlyBuiltin, ShaderStage::Fragment, true, true, 0 },
    { "gl_PointCoord", { Basic::Float, 1, 2, Precision::Medium, 0, nullptr }, Storage::ReadOnlyBuiltin, ShaderStage::Fragment, true, true, 0 },
    { "gl_FragColor", { Basic::Float, 1, 4, Precision::Medium, 0, nullptr }, Storage::WritableBuiltin, ShaderStage::Fragment, true, false, 0 },
    { "gl_FragData", { Basic::Float, 1, 4, Precision::Medium, 1, nullptr }, Storage::WritableBuiltin, ShaderStage::Fragment, true, false, 0 },
    { "gl_FragDepth", { Basic::Float, 1, 1, Precision::High, 0, nullptr }, Storage::WritableBuiltin, ShaderStage::Fragment, false, true, 0 },
    { "gl_FragDepthEXT", { Basic::Float, 1, 1, Precision::High, 0, nullptr }, Storage::WritableBuiltin, ShaderStage::Fragment, true, false, kFragmentDepth },
};

const char* basicPrefix(Basic basic)
{
    return basic == Basic::Int ? "ivec" : basic == Basic::Uint ? "uvec" : basic == Basic::Bool ? "bvec" : "vec";
}

const char* basicZero(Basic basic)
{
    return basic == Basic::Int ? "0" : basic == Basic::Uint ? "0u" : basic == Basic::Bool ? "false" : "0.0";
}

void append(Vector<char, Pool::Script>& output, StringView text)
{
    output.append(text.data(), text.length());
}

void appendName(Vector<char, Pool::Script>& output, StringView name) { appendDriverName(name, output); }

bool joins(char left, char right)
{
    const auto word = [](char c) { return isAsciiAlpha(c) || isAsciiDigit(c) || c == '_' || c == '.'; };
    return (word(left) && word(right)) || (left == right && (left == '+' || left == '-' || left == '&' || left == '|' || left == '^' || left == '<' || left == '>'))
        || (right == '=' && left != '(' && left != ')' && !word(left)) || (left == '/' && (right == '*' || right == '/'));
}

}

ShaderSymbol* ShaderParser::findBuiltin(StringView name)
{
    if (!name.startsWith("gl_"))
        return nullptr;
    ShaderSymbol description;
    bool found = false;
    for (const BuiltinConstant& constant : kConstants) {
        if (name != StringView::fromCString(constant.name) || !(m_old ? constant.inVersion100 : constant.inVersion300))
            continue;
        double* const value = newValue(1);
        value[0] = m_options.limits.*constant.value;
        description.type = Type::scalar(Basic::Int);
        description.type.precision = Precision::Medium;
        description.storage = Storage::Constant;
        description.value = value;
        found = true;
    }
    for (const BuiltinVariable& variable : kVariables) {
        if (name != StringView::fromCString(variable.name) || variable.stage != m_options.stage || !(m_old ? variable.inVersion100 : variable.inVersion300)
            || (variable.extension & ~m_input.enabledExtensions))
            continue;
        description.type = variable.type;
        description.storage = variable.storage;
        if (variable.type.elements)
            description.type.elements = m_input.enabledExtensions & kDrawBuffers ? static_cast<u32>(m_options.limits.drawBuffers) : 1;
        found = true;
    }
    if (name == StringView("gl_DepthRange")) {
        description.type = Type::scalar(Basic::Structure);
        description.type.structure = &kDepthRange;
        description.storage = Storage::Uniform;
        found = true;
    }
    if (!found)
        return nullptr;
    auto* symbol = m_arena.make<ShaderSymbol>(description);
    symbol->name = name;
    symbol->scope = 0;
    symbol->previousInScope = m_scopes[0].symbols;
    m_scopes[0].symbols = symbol;
    m_symbols.set(name, symbol);
    if (name == StringView("gl_FragColor"))
        m_fragmentColor = symbol;
    else if (name == StringView("gl_FragData"))
        m_fragmentData = symbol;
    else if (name == StringView("gl_Position"))
        m_vertexPosition = symbol;
    return symbol;
}

void ShaderParser::insert(u32 token, EditPlace place, StringView text)
{
    constexpr u32 kPlaceSize = 1u << 30;
    const u32 count = static_cast<u32>(m_edits.size());
    const u32 order = static_cast<u32>(place) * kPlaceSize + (place == EditPlace::BeforeExpression ? kPlaceSize - 1 - count : count);
    m_edits.push({ token, order, text });
}

void ShaderParser::unfoldLogic(const Token& operation, u32 first, u32 position)
{
    const bool either = operation.is(Symbol::Or);
    insert(first, EditPlace::BeforeExpression, "(");
    insertBefore(position, either ? StringView("?true:") : StringView("?"));
    cut(position, position + 1);
    insertAfter(m_position - 1, either ? StringView(")") : StringView(":false)"));
}

void ShaderParser::unfoldReturns(const ShaderFunction& function, u32 name, u32 body)
{
    const bool hasResult = function.result.basic != Basic::Void;
    Vector<char, Pool::Script> text;
    if (hasResult) {
        append(text, repeatedType(name));
        append(text, " webgl_result;");
        appendZeroStatements("webgl_result", function.result, 0, text);
    }
    append(text, "bool webgl_returned=false;");
    insertAfter(body, keep(text));
    for (const ReturnPoint& point : m_flow.returns) {
        cut(point.first, point.first + 1);
        insertBefore(point.first, hasResult ? StringView("{webgl_result=(") : StringView("{"));
        if (hasResult)
            insertBefore(point.semicolon, ")");
        insertAfter(point.semicolon, point.inLoop ? StringView("webgl_returned=true;break;}") : StringView("webgl_returned=true;}"));
    }
    for (const TokenRange& loop : m_flow.innerLoops) {
        insertBefore(loop.first, "{");
        insertAfter(loop.end - 1, "if(webgl_returned)break;}");
    }
    for (const TokenRange& remainder : m_flow.remainders) {
        insertAfter(remainder.first - 1, "if(!webgl_returned){");
        insertBefore(remainder.end, "}");
    }
    if (hasResult)
        insertBefore(m_position - 1, "return webgl_result;");
}

StringView ShaderParser::keep(const Vector<char, Pool::Script>& text)
{
    return { m_arena.copyString(text.data(), text.size()), text.size() };
}

StringView ShaderParser::driverName(StringView name)
{
    if (!needsDriverName(name))
        return name;
    Vector<char, Pool::Script> text;
    appendName(text, name);
    return keep(text);
}

void ShaderParser::appendZero(const Type& type, Vector<char, Pool::Script>& output) const
{
    char text[64];
    int length = 0;
    if (type.isMatrix())
        length = type.columns == type.rows ? snprintf(text, sizeof(text), "mat%u(0.0)", type.columns) : snprintf(text, sizeof(text), "mat%ux%u(0.0)", type.columns, type.rows);
    else if (type.isVector())
        length = snprintf(text, sizeof(text), "%s%u(%s)", basicPrefix(type.basic), type.rows, basicZero(type.basic));
    else
        length = snprintf(text, sizeof(text), "%s", basicZero(type.basic));
    output.append(text, static_cast<usize>(length));
}

void ShaderParser::appendZeroStatements(StringView target, const Type& type, u32 depth, Vector<char, Pool::Script>& output) const
{
    if (type.isArray()) {
        char text[96];
        int length = snprintf(text, sizeof(text), "for(int webgl_%u=0;webgl_%u<%u;++webgl_%u){", depth, depth, type.elements, depth);
        output.append(text, static_cast<usize>(length));
        Vector<char, Pool::Script> element;
        append(element, target);
        length = snprintf(text, sizeof(text), "[webgl_%u]", depth);
        element.append(text, static_cast<usize>(length));
        appendZeroStatements({ element.data(), element.size() }, type.element(), depth + 1, output);
        output.push('}');
        return;
    }
    if (type.structure) {
        for (u32 index = 0; index < type.structure->count; ++index) {
            const Field& field = type.structure->fields[index];
            Vector<char, Pool::Script> member;
            append(member, target);
            member.push('.');
            appendName(member, field.name);
            appendZeroStatements({ member.data(), member.size() }, field.type, depth, output);
        }
        return;
    }
    append(output, target);
    output.push('=');
    appendZero(type, output);
    output.push(';');
}

void ShaderParser::initializeVariable(const ShaderSymbol& symbol, u32 before)
{
    Vector<char, Pool::Script> text;
    if (!symbol.type.isArray() && !symbol.type.structure) {
        text.push('=');
        appendZero(symbol.type, text);
        insertBefore(before, keep(text));
        return;
    }
    if (symbol.scope <= 1) {
        appendZeroStatements(driverName(symbol), symbol.type, 0, text);
        m_deferred.push({ keep(text), 0, 0 });
        return;
    }
    if (!m_inBlock)
        return;
    appendZeroStatements(driverName(symbol), symbol.type, 0, text);
    u32 end = before, nesting = 0;
    while (m_tokens[end].kind != TokenKind::End && (nesting || !m_tokens[end].is(Symbol::Semicolon))) {
        if (m_tokens[end].is(Symbol::LeftParen))
            ++nesting;
        else if (m_tokens[end].is(Symbol::RightParen) && nesting)
            --nesting;
        ++end;
    }
    insertAfter(end, keep(text));
}

StringView ShaderParser::repeatedType(u32 end)
{
    if (!m_tokens[end - 1].is(Symbol::RightBrace)) {
        u32 first = end - 1;
        while (first && m_tokens[first - 1].isIdentifier())
            --first;
        Vector<char, Pool::Script> text;
        render(first, end, false, text);
        return keep(text);
    }
    u32 open = end - 1;
    while (!m_tokens[open].is(Symbol::LeftBrace))
        --open;
    if (const StringView* renamed = m_renames.find(open - 1))
        return *renamed;
    if (m_tokens[open - 1].text != StringView("struct"))
        return driverName(m_tokens[open - 1].text);
    char name[32];
    Vector<char, Pool::Script> text;
    text.append(name, static_cast<usize>(snprintf(name, sizeof(name), "webgl_s%u", open)));
    const StringView kept = keep(text);
    insertBefore(open, kept);
    return kept;
}

bool ShaderParser::initializeBeforeComma(const ShaderSymbol& symbol, u32 typeEnd)
{
    if (!m_inBlock)
        return fail("this declaration needs its own block");
    Vector<char, Pool::Script> text;
    text.push(';');
    appendZeroStatements(driverName(symbol), symbol.type, 0, text);
    append(text, repeatedType(typeEnd));
    text.push(' ');
    insertBefore(m_position, keep(text));
    cut(m_position, m_position + 1);
    return true;
}

void ShaderParser::shorten(double number)
{
    char text[32];
    Vector<char, Pool::Script> copy;
    copy.append(text, static_cast<usize>(snprintf(text, sizeof(text), "%.9e", number)));
    insertBefore(m_position, keep(copy));
    cut(m_position, m_position + 1);
}

void ShaderParser::render(u32 first, u32 end, bool honorCuts, Vector<char, Pool::Script>& output)
{
    u32 low = 0, high = static_cast<u32>(m_edits.size());
    while (low < high) {
        const u32 middle = (low + high) / 2;
        if (m_edits[middle].token < first)
            low = middle + 1;
        else
            high = middle;
    }
    usize edit = low, cut = 0;
    u32 line = first < m_tokens.size() ? m_tokens[first].line : 1;
    if (!first && honorCuts)
        line = 1;
    const auto emit = [&](StringView text) {
        if (output.size() && text.length() && joins(output.last(), text[0]))
            output.push(' ');
        append(output, text);
    };
    for (u32 index = first; index <= end && index < m_tokens.size(); ++index) {
        while (honorCuts && cut < m_cuts.size() && m_cuts[cut].end <= index)
            ++cut;
        const bool hidden = honorCuts && cut < m_cuts.size() && index >= m_cuts[cut].first && index < m_cuts[cut].end;
        const bool inserting = index < end || honorCuts;
        while (edit < m_edits.size() && m_edits[edit].token == index) {
            const bool closes = m_edits[edit].token == end && !honorCuts;
            const bool insideCut = hidden && index != m_cuts[cut].first;
            if (inserting && !closes && !insideCut)
                emit(m_edits[edit].text);
            ++edit;
        }
        if (index == end || m_tokens[index].kind == TokenKind::End)
            break;
        if (honorCuts && line < m_tokens[index].line) {
            const u32 missing = min(m_tokens[index].line - line, 8u);
            for (u32 count = 0; count < missing; ++count)
                output.push('\n');
            line = m_tokens[index].line;
        }
        if (hidden)
            continue;
        const StringView text = m_tokens[index].text;
        if (m_tokens[index].isIdentifier()) {
            const StringView* const renamed = m_renames.find(index);
            if (renamed || needsDriverName(text)) {
                Vector<char, Pool::Script> name;
                if (renamed)
                    append(name, *renamed);
                else
                    appendDriverName(text, name);
                emit({ name.data(), name.size() });
                continue;
            }
        }
        const BuiltinConstant* const constant = text.startsWith("gl_M") ? findConstant(text) : nullptr;
        if (constant) {
            char number[16];
            emit({ number, static_cast<usize>(snprintf(number, sizeof(number), "%d", m_options.limits.*constant->value)) });
        } else {
            emit(text);
        }
    }
}

void ShaderParser::appendEntryCode()
{
    Vector<char, Pool::Script> text;
    const bool vertex = m_options.stage == ShaderStage::Vertex;
    if (vertex)
        append(text, "gl_Position=vec4(0.0);");
    else if (m_old && m_fragmentData && m_fragmentData->written)
        append(text, "gl_FragData[0]=vec4(0.0);");
    else if (m_old)
        append(text, "gl_FragColor=vec4(0.0);");
    for (const ShaderSymbol* symbol : m_interface) {
        if (!symbol->written && (symbol->storage == Storage::VaryingOutput || symbol->storage == Storage::FragmentOutput) && symbol->token < m_mainBody)
            appendZeroStatements(driverName(*symbol), symbol->type, 0, text);
    }
    for (const DeferredInitializer& initializer : m_deferred) {
        if (!initializer.end) {
            append(text, initializer.name);
            continue;
        }
        appendName(text, initializer.name);
        text.push('=');
        render(initializer.first, initializer.end, false, text);
        text.push(';');
    }
    if (!text.isEmpty())
        insertAfter(m_mainBody, keep(text));
}

bool ShaderParser::checkCalls(ShaderFunction& function)
{
    if (function.visiting) {
        m_log.error(function.line, function.name, "recursive function call");
        return false;
    }
    if (function.depth)
        return true;
    if (!function.defined) {
        m_log.error(function.line, function.name, "function has no body");
        return false;
    }
    function.visiting = true;
    u32 depth = 1;
    for (const ShaderFunction::Call* call = function.calls; call; call = call->next) {
        if (!checkCalls(*call->target))
            return false;
        depth = max(depth, call->target->depth + 1);
    }
    function.visiting = false;
    function.depth = depth;
    if (depth > kMaximumCallDepth) {
        m_log.error(function.line, function.name, "function calls are nested too deeply");
        return false;
    }
    return true;
}

StringView ShaderParser::copyText(StringView text, Arena& arena)
{
    return text.isEmpty() ? StringView() : StringView(arena.copyString(text.data(), text.length()), text.length());
}

Type ShaderParser::copyType(const Type& type, Arena& arena)
{
    Type result = type;
    if (!type.structure)
        return result;
    if (const Structure** known = m_copiedStructures.find(type.structure)) {
        result.structure = *known;
        return result;
    }
    auto* fields = arena.makeArray<Field>(type.structure->count);
    for (u32 index = 0; index < type.structure->count; ++index)
        fields[index] = { copyText(type.structure->fields[index].name, arena), copyType(type.structure->fields[index].type, arena) };
    auto* structure = arena.make<Structure>(*type.structure);
    structure->name = copyText(type.structure->name, arena);
    structure->fields = fields;
    m_copiedStructures.set(type.structure, structure);
    result.structure = structure;
    return result;
}

void ShaderParser::collect(CompiledShader& output)
{
    for (const ShaderSymbol* symbol : m_interface) {
        ShaderVariable variable;
        variable.name = copyText(symbol->name, output.arena);
        variable.type = copyType(symbol->type, output.arena);
        variable.location = symbol->location;
        variable.line = m_tokens[symbol->token].line;
        variable.used = symbol->used;
        variable.invariant = symbol->invariant;
        variable.centroid = symbol->centroid;
        variable.interpolation = symbol->interpolation;
        auto& list = symbol->storage == Storage::Attribute ? output.attributes : symbol->storage == Storage::Uniform ? output.uniforms
            : symbol->storage == Storage::FragmentOutput ? output.outputs : output.varyings;
        list.push(variable);
    }
    for (const ShaderBlock* source : m_blocks) {
        ShaderBlock block = *source;
        block.name = copyText(source->name, output.arena);
        block.instance = copyText(source->instance, output.arena);
        auto* fields = output.arena.makeArray<Field>(source->count);
        for (u32 index = 0; index < source->count; ++index)
            fields[index] = { copyText(source->fields[index].name, output.arena), copyType(source->fields[index].type, output.arena) };
        block.fields = fields;
        output.blocks.push(block);
    }
    const auto builtin = [&](const char* name) -> const ShaderSymbol* {
        ShaderSymbol** const found = m_symbols.find(StringView::fromCString(name));
        return found && ((*found)->used || (*found)->invariant) ? *found : nullptr;
    };
    if (const ShaderSymbol* symbol = builtin("gl_FragCoord")) {
        output.usesFragmentCoordinate = symbol->used;
        output.fragmentCoordinateInvariant = symbol->invariant;
    }
    if (const ShaderSymbol* symbol = builtin("gl_PointCoord")) {
        output.usesPointCoordinate = symbol->used;
        output.pointCoordinateInvariant = symbol->invariant;
    }
    output.usesFrontFacing = builtin("gl_FrontFacing") != nullptr;
    const ShaderSymbol* const position = builtin("gl_Position");
    const ShaderSymbol* const size = builtin("gl_PointSize");
    output.positionInvariant = m_options.stage == ShaderStage::Vertex && (m_input.allInvariant || (position && position->invariant));
    if (m_options.stage == ShaderStage::Vertex)
        output.pointCoordinateInvariant = m_input.allInvariant || (size && size->invariant);
}

bool ShaderParser::finish(CompiledShader& output)
{
    for (ShaderFunction* function : m_functions) {
        if (function->defined && !checkCalls(*function))
            return false;
    }
    if (!m_main || !m_main->defined) {
        m_log.error(m_tokens.last().line, "main", "main function is missing");
        return false;
    }
    const auto sort = [&] {
        for (usize index = 1; index < m_edits.size(); ++index) {
            const Edit edit = m_edits[index];
            usize position = index;
            while (position && (m_edits[position - 1].token > edit.token || (m_edits[position - 1].token == edit.token && m_edits[position - 1].order > edit.order))) {
                m_edits[position] = m_edits[position - 1];
                --position;
            }
            m_edits[position] = edit;
        }
    };
    sort();
    for (usize index = 1; index < m_cuts.size(); ++index) {
        const Cut moved = m_cuts[index];
        usize position = index;
        while (position && m_cuts[position - 1].first > moved.first) {
            m_cuts[position] = m_cuts[position - 1];
            --position;
        }
        m_cuts[position] = moved;
    }
    appendEntryCode();
    sort();
    struct Extension {
        u32 flag;
        const char* line;
    };
    constexpr Extension extensions[] = {
        { kStandardDerivatives, "#extension GL_OES_standard_derivatives:enable\n" },
        { kFragmentDepth, "#extension GL_EXT_frag_depth:enable\n" },
        { kDrawBuffers, "#extension GL_EXT_draw_buffers:enable\n" },
        { kShaderTextureLod, "#extension GL_EXT_shader_texture_lod:enable\n" },
    };
    append(output.code, m_old ? StringView("#version 100\n") : StringView("#version 300 es\n"));
    for (const Extension& extension : extensions) {
        if (m_input.enabledExtensions & extension.flag)
            append(output.code, StringView::fromCString(extension.line));
    }
    if (m_input.allInvariant)
        append(output.code, "#pragma STDGL invariant(all)\n");
    render(0, static_cast<u32>(m_tokens.size() - 1), true, output.code);
    output.code.push('\n');
    for (const Token& token : m_tokens) {
        if (token.isIdentifier() && token.text.length() > kLongestDriverName)
            output.longNames.push(copyText(token.text, output.arena));
    }
    output.hasMain = true;
    collect(output);
    return !m_failed;
}

CompiledShader::CompiledShader()
    : arena(Pool::Script, 2048)
{
}

void compileShader(StringView source, const ShaderOptions& options, CompiledShader& output)
{
    Arena arena(Pool::Script);
    ShaderLog log;
    const ShaderDialect dialect { options.stage, options.allowsVersion300, options.extensions, options.allowsVersion300 ? 1024u : 256u, options.highPrecisionFragments };
    PreprocessedShader input;
    output.stage = options.stage;
    ShaderPreprocessor preprocessor(dialect, arena, log);
    if (preprocessor.run(source, input)) {
        output.version = input.version;
        ShaderParser parser(options, arena, log, input);
        output.valid = parser.run(output) && !log.hasErrors();
    }
    if (!output.valid)
        output.code.clear();
    output.log = log.take();
}

}
