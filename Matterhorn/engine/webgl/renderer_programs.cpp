#include "webgl/renderer.h"

#include "base/utility.h"

namespace mh::webgl {

namespace {

constexpr usize kMaximumName = 1025;

u32 columnsOf(GLenum type)
{
    return type == GL_FLOAT_MAT2 ? 2 : type == GL_FLOAT_MAT3 ? 3 : type == GL_FLOAT_MAT4 ? 4 : 1;
}

struct UniformShape {
    GLenum base;
    u32 components;
};

UniformShape shapeOf(GLenum type)
{
    switch (type) {
    case GL_FLOAT: return { GL_FLOAT, 1 };
    case GL_FLOAT_VEC2: return { GL_FLOAT, 2 };
    case GL_FLOAT_VEC3: return { GL_FLOAT, 3 };
    case GL_FLOAT_VEC4: return { GL_FLOAT, 4 };
    case GL_FLOAT_MAT2: return { GL_FLOAT, 4 };
    case GL_FLOAT_MAT3: return { GL_FLOAT, 9 };
    case GL_FLOAT_MAT4: return { GL_FLOAT, 16 };
    case GL_INT: return { GL_INT, 1 };
    case GL_INT_VEC2: return { GL_INT, 2 };
    case GL_INT_VEC3: return { GL_INT, 3 };
    case GL_INT_VEC4: return { GL_INT, 4 };
    case GL_BOOL: return { GL_BOOL, 1 };
    case GL_BOOL_VEC2: return { GL_BOOL, 2 };
    case GL_BOOL_VEC3: return { GL_BOOL, 3 };
    case GL_BOOL_VEC4: return { GL_BOOL, 4 };
    default: return { GL_SAMPLER_2D, 1 };
    }
}

bool appendLongName(StringView driverPart, const CompiledShader& shader, Vector<char, Pool::Script>& output)
{
    for (const StringView& name : shader.longNames) {
        Vector<char, Pool::Script> candidate;
        appendDriverName(name, candidate);
        if (driverPart == StringView(candidate.data(), candidate.size())) {
            output.append(name.data(), name.length());
            return true;
        }
    }
    return false;
}

void appendPageName(StringView name, const Program& program, Vector<char, Pool::Script>& output)
{
    usize start = 0;
    while (start < name.length()) {
        usize end = start;
        while (end < name.length() && name[end] != '.' && name[end] != '[')
            ++end;
        const StringView part(name.data() + start, end - start);
        if (!part.startsWith(kDriverWordPrefix)) {
            output.append(part.data(), part.length());
        } else if (!appendLongName(part, program.vertex->compilation->shader, output) && !appendLongName(part, program.fragment->compilation->shader, output)) {
            output.append(part.data() + kDriverWordPrefix.length(), part.length() - kDriverWordPrefix.length());
        }
        start = end;
        while (start < name.length() && (start == end || name[start - 1] != '.'))
            output.push(name[start++]);
    }
}

bool isArrayVariable(const Vector<ShaderVariable, Pool::Script>& variables, StringView name)
{
    const auto nextPart = [](StringView text, usize start) {
        usize end = start;
        while (end < text.length() && text[end] != '.' && text[end] != '[')
            ++end;
        return end;
    };
    usize position = nextPart(name, 0);
    const Type* type = nullptr;
    for (const ShaderVariable& variable : variables) {
        if (variable.name == StringView(name.data(), position))
            type = &variable.type;
    }
    while (type) {
        bool indexed = false;
        if (position < name.length() && name[position] == '[') {
            while (position < name.length() && name[position] != ']')
                ++position;
            ++position;
            indexed = true;
        }
        if (position >= name.length())
            return type->isArray() || indexed;
        const usize start = position + 1;
        position = nextPart(name, start);
        const Structure* const structure = type->structure;
        type = nullptr;
        for (u32 index = 0; structure && index < structure->count; ++index) {
            if (structure->fields[index].name == StringView(name.data() + start, position - start))
                type = &structure->fields[index].type;
        }
    }
    return false;
}

template <typename Read> void appendLog(GLint length, Vector<char, Pool::Script>& log, Read&& read)
{
    if (length <= 1)
        return;
    const usize start = log.size();
    log.resize(start + static_cast<usize>(length));
    GLsizei written = 0;
    read(length, &written, log.data() + start);
    log.resize(start + static_cast<usize>(clamp(written, 0, length)));
}

}

void Renderer::shaderSource(u32 id, const Payload& payload)
{
    Shader* const shader = m_shaders.get(id);
    if (!shader)
        return;
    shader->source.clear();
    shader->source.append(payload.text().data(), payload.size);
}

void Renderer::compile(u32 id)
{
    Shader* const shader = m_shaders.get(id);
    if (!shader)
        return;
    ShaderOptions options;
    options.stage = shader->stage;
    options.limits = m_limits.shader;
    if (hasExtension(Extension::StandardDerivatives))
        options.extensions |= kStandardDerivatives;
    if (hasExtension(Extension::FragmentDepth))
        options.extensions |= kFragmentDepth;
    if (hasExtension(Extension::ShaderTextureLod))
        options.extensions |= kShaderTextureLod;
    shader->compiled = false;
    shader->compilation = Compilation::create();
    CompiledShader& compiled = shader->compilation->shader;
    compileShader({ shader->source.data(), shader->source.size() }, options, compiled);
    if (!compiled.valid)
        return;
    const GLchar* source = compiled.code.data();
    const GLint length = static_cast<GLint>(compiled.code.size());
    glShaderSource(shader->name, 1, &source, &length);
    glCompileShader(shader->name);
    GLint status = 0, logLength = 0;
    glGetShaderiv(shader->name, GL_COMPILE_STATUS, &status);
    if (status) {
        shader->compiled = true;
        return;
    }
    glGetShaderiv(shader->name, GL_INFO_LOG_LENGTH, &logLength);
    appendLog(logLength, compiled.log, [&](GLsizei size, GLsizei* written, char* text) { glGetShaderInfoLog(shader->name, size, written, text); });
}

void Renderer::link(u32 id)
{
    const Ref<Program> program = m_programs.find(id);
    if (!program)
        return;
    program->linked = program->validated = false;
    program->log.clear();
    program->linked = linkDriver(*program);
    if (!program->linked)
        return;
    program->executable = true;
    collectInterface(*program);
    if (m_program.get() == program.get()) {
        glUseProgram(program->name);
        m_texturesDirty = m_attributesDirty = true;
    }
}

bool Renderer::linkDriver(Program& program)
{
    const auto reject = [&](const char* message) {
        program.log.append(message, strlen(message));
        return false;
    };
    if (!program.vertex || !program.fragment)
        return reject("a vertex and a fragment shader must be attached\n");
    if (!program.vertex->compiled || !program.fragment->compiled)
        return reject("an attached shader is not compiled\n");
    Vector<AttributeBinding, Pool::Script> bindings, locations;
    for (const Program::Binding& binding : program.bindings)
        bindings.push({ { binding.name.data(), binding.name.size() }, binding.location });
    if (!linkShaders(program.vertex->compilation->shader, program.fragment->compilation->shader, m_limits.shader, { bindings.data(), bindings.size() }, locations, program.log))
        return false;
    GLuint attached[2] {};
    GLsizei count = 0;
    glGetAttachedShaders(program.name, 2, &count, attached);
    for (GLsizei index = 0; index < count; ++index)
        glDetachShader(program.name, attached[index]);
    glAttachShader(program.name, program.vertex->name);
    glAttachShader(program.name, program.fragment->name);
    char name[kMaximumName];
    for (const AttributeBinding& binding : locations) {
        Vector<char, Pool::Script> driverName;
        appendDriverName(binding.name, driverName);
        memcpy(name, driverName.data(), driverName.size());
        name[driverName.size()] = 0;
        glBindAttribLocation(program.name, binding.location, name);
    }
    glLinkProgram(program.name);
    GLint status = 0, length = 0;
    glGetProgramiv(program.name, GL_LINK_STATUS, &status);
    if (status)
        return true;
    glGetProgramiv(program.name, GL_INFO_LOG_LENGTH, &length);
    appendLog(length, program.log, [&](GLsizei size, GLsizei* written, char* text) { glGetProgramInfoLog(program.name, size, written, text); });
    return false;
}

void Renderer::collectInterface(Program& program)
{
    program.attributes.clear();
    program.uniforms.clear();
    program.consumed = 0;
    GLint attributes = 0, uniforms = 0;
    glGetProgramiv(program.name, GL_ACTIVE_ATTRIBUTES, &attributes);
    glGetProgramiv(program.name, GL_ACTIVE_UNIFORMS, &uniforms);
    char name[kMaximumName];
    for (GLint index = 0; index < attributes; ++index) {
        GLsizei length = 0;
        ActiveAttribute attribute {};
        glGetActiveAttrib(program.name, static_cast<GLuint>(index), sizeof(name), &length, &attribute.size, &attribute.type, name);
        attribute.location = glGetAttribLocation(program.name, name);
        if (attribute.location < 0)
            continue;
        appendPageName({ name, static_cast<usize>(length) }, program, attribute.name);
        program.consumed |= ((1u << columnsOf(attribute.type)) - 1) << attribute.location;
        program.attributes.push(move(attribute));
    }
    for (GLint index = 0; index < uniforms; ++index) {
        GLsizei length = 0;
        GLint size = 0;
        ActiveUniform uniform {};
        glGetActiveUniform(program.name, static_cast<GLuint>(index), sizeof(name), &length, &size, &uniform.type, name);
        StringView text(name, static_cast<usize>(length));
        if (text.startsWith("gl_") && !text.startsWith("gl_DepthRange."))
            continue;
        const bool suffixed = text.length() > 3 && !memcmp(text.data() + text.length() - 3, "[0]", 3);
        if (suffixed)
            text = { text.data(), text.length() - 3 };
        appendPageName(text, program, uniform.name);
        uniform.driverName.append(text.data(), text.length());
        const StringView pageName(uniform.name.data(), uniform.name.size());
        uniform.array = size > 1 || isArrayVariable(program.vertex->compilation->shader.uniforms, pageName) || isArrayVariable(program.fragment->compilation->shader.uniforms, pageName);
        if (uniform.array)
            uniform.name.append("[0]", 3);
        uniform.size = static_cast<u32>(max(size, 1));
        if (uniform.isSampler())
            uniform.units.resize(uniform.size);
        for (GLint& unit : uniform.units)
            unit = 0;
        program.uniforms.push(move(uniform));
    }
}

void Renderer::useProgram(u32 id)
{
    Ref<Program> program = m_programs.find(id);
    if (id && (!program || !program->linked))
        return fail(GL_INVALID_OPERATION);
    if (program.get() == m_program.get())
        return;
    m_program = move(program);
    glUseProgram(m_program ? m_program->name : 0);
    m_texturesDirty = m_attributesDirty = true;
}

void Renderer::validate(u32 id)
{
    Program* const program = m_programs.get(id);
    if (!program)
        return;
    program->validated = false;
    if (!program->linked)
        return;
    GLint status = 0;
    glValidateProgram(program->name);
    glGetProgramiv(program->name, GL_VALIDATE_STATUS, &status);
    program->validated = status != 0;
}

ActiveUniform* Renderer::uniformForWrite(u32 index, u32 element, u32& count)
{
    if (!m_program || index >= m_program->uniforms.size()) {
        fail(GL_INVALID_OPERATION);
        return nullptr;
    }
    ActiveUniform& uniform = m_program->uniforms[index];
    if (element >= uniform.size || (count > 1 && !uniform.array)) {
        fail(GL_INVALID_OPERATION);
        return nullptr;
    }
    count = min(count, uniform.size - element);
    return &uniform;
}

void Renderer::uniformNumbers(const u32* words, bool integers)
{
    const u32 element = words[2], components = words[4];
    u32 count = words[3];
    ActiveUniform* const uniform = uniformForWrite(words[1], element, count);
    if (!uniform)
        return;
    const UniformShape shape = shapeOf(uniform->type);
    const bool matches = shape.base == GL_BOOL || shape.base == (integers ? GL_INT : GL_FLOAT) || (integers && uniform->isSampler());
    if (!matches || shape.components != components || columnsOf(uniform->type) > 1)
        return fail(GL_INVALID_OPERATION);
    const auto* const values = reinterpret_cast<const GLint*>(words + 5);
    if (uniform->isSampler()) {
        for (u32 index = 0; index < count; ++index) {
            if (values[index] < 0 || values[index] >= m_limits.shader.combinedTextureUnits)
                return fail(GL_INVALID_VALUE);
        }
        bool changed = false;
        for (u32 index = 0; index < count; ++index) {
            changed |= uniform->units[element + index] != values[index];
            uniform->units[element + index] = values[index];
        }
        if (!changed)
            return;
        m_texturesDirty = true;
    }
    const GLint location = m_program->location(*uniform, element);
    const GLsizei size = static_cast<GLsizei>(count);
    if (integers) {
        switch (components) {
        case 1: return glUniform1iv(location, size, values);
        case 2: return glUniform2iv(location, size, values);
        case 3: return glUniform3iv(location, size, values);
        default: return glUniform4iv(location, size, values);
        }
    }
    const auto* const numbers = reinterpret_cast<const GLfloat*>(words + 5);
    switch (components) {
    case 1: return glUniform1fv(location, size, numbers);
    case 2: return glUniform2fv(location, size, numbers);
    case 3: return glUniform3fv(location, size, numbers);
    default: return glUniform4fv(location, size, numbers);
    }
}

void Renderer::uniformMatrices(const u32* words)
{
    u32 count = words[3];
    ActiveUniform* const uniform = uniformForWrite(words[1], words[2], count);
    if (!uniform)
        return;
    if (columnsOf(uniform->type) != words[4] || words[4] < 2)
        return fail(GL_INVALID_OPERATION);
    const GLint location = m_program->location(*uniform, words[2]);
    const auto* const numbers = reinterpret_cast<const GLfloat*>(words + 5);
    const GLsizei size = static_cast<GLsizei>(count);
    if (words[4] == 2)
        glUniformMatrix2fv(location, size, GL_FALSE, numbers);
    else if (words[4] == 3)
        glUniformMatrix3fv(location, size, GL_FALSE, numbers);
    else
        glUniformMatrix4fv(location, size, GL_FALSE, numbers);
}

void Renderer::getUniform(u32 programId, u32 index, u32 element)
{
    Program* const program = m_programs.get(programId);
    if (!program || !program->linked || index >= program->uniforms.size() || element >= program->uniforms[index].size)
        return fail(GL_INVALID_OPERATION);
    ActiveUniform& uniform = program->uniforms[index];
    const UniformShape shape = shapeOf(uniform.type);
    const GLint location = program->location(uniform, element);
    if (shape.base == GL_FLOAT) {
        GLfloat values[16] {};
        glGetUniformfv(program->name, location, values);
        setNumbers(values, shape.components);
    } else {
        GLint values[16] {};
        glGetUniformiv(program->name, location, values);
        setNumbers(values, shape.components);
        if (shape.base == GL_BOOL)
            m_result.kind = Result::Kind::Booleans;
    }
}

void Renderer::getInterface(u32 programId)
{
    m_result.kind = Result::Kind::Interface;
    const Program* const program = m_programs.get(programId);
    const bool linked = program && program->linked;
    auto& numbers = m_result.numbers;
    const auto add = [&](const Vector<char, Pool::Script>& name) {
        m_result.text.append(name.data(), name.size());
        m_result.text.push('\n');
    };
    numbers.push(linked);
    numbers.push(linked ? static_cast<double>(program->attributes.size()) : 0);
    if (!linked)
        return;
    for (const ActiveAttribute& attribute : program->attributes) {
        numbers.push(attribute.type);
        numbers.push(attribute.size);
        numbers.push(attribute.location);
        add(attribute.name);
    }
    for (const ActiveUniform& uniform : program->uniforms) {
        numbers.push(uniform.type);
        numbers.push(uniform.size);
        numbers.push(uniform.array);
        add(uniform.name);
    }
}

}
