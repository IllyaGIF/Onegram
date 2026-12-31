#include "webgl/renderer.h"

#include "base/utility.h"

#include <math.h>

namespace mh::webgl {

namespace {

constexpr i32 kMaximumUniformVectors = 1024;

constexpr u32 kCommandWords[] = {
#define X(name, words) words,
    MH_WEBGL_COMMANDS(X)
#undef X
};

float number(u32 word)
{
    float result;
    memcpy(&result, &word, sizeof(result));
    return result;
}

constexpr GLenum kCapabilities[] = {
    GL_BLEND, GL_CULL_FACE, GL_DEPTH_TEST, GL_DITHER, GL_POLYGON_OFFSET_FILL, GL_SAMPLE_ALPHA_TO_COVERAGE, GL_SAMPLE_COVERAGE, GL_SCISSOR_TEST, GL_STENCIL_TEST,
};

bool isBlendFactor(GLenum factor)
{
    return factor <= GL_ONE || (factor >= GL_SRC_COLOR && factor <= GL_SRC_ALPHA_SATURATE) || (factor >= GL_CONSTANT_COLOR && factor <= GL_ONE_MINUS_CONSTANT_ALPHA);
}

bool isComparison(GLenum function) { return function >= GL_NEVER && function <= GL_ALWAYS; }

bool isStencilOperation(GLenum operation)
{
    return operation == GL_ZERO || operation == GL_KEEP || operation == GL_REPLACE || operation == GL_INCR || operation == GL_DECR || operation == GL_INVERT
        || operation == GL_INCR_WRAP || operation == GL_DECR_WRAP;
}

bool isFace(GLenum face) { return face == GL_FRONT || face == GL_BACK || face == GL_FRONT_AND_BACK; }

}

Payload::Payload(Payload&& other)
    : bytes(other.bytes)
    , size(other.size)
    , image(move(other.image))
    , width(other.width)
    , height(other.height)
    , bitmapAlpha(other.bitmapAlpha)
{
    other.bytes = nullptr;
}

Payload& Payload::operator=(Payload&& other)
{
    if (this != &other) {
        destroyAt(this);
        constructAt<Payload>(this, move(other));
    }
    return *this;
}

Payload::~Payload()
{
    if (bytes)
        memory::deallocateSized(Pool::Script, bytes);
}

void Result::clear()
{
    kind = Kind::Null;
    numbers.clear();
    text.clear();
}

void Result::set(bool value)
{
    kind = Kind::Boolean;
    numbers.push(value);
}

void Result::set(double value)
{
    kind = Kind::Number;
    numbers.push(value);
}

void Result::setText(StringView value)
{
    kind = Kind::Text;
    text.append(value.data(), value.length());
}

void fitDrawingBuffer(const Limits& limits, u32& width, u32& height)
{
    const double size = min(limits.renderbufferSize, min(limits.viewport[0], limits.viewport[1]));
    const double columns = max(width, 1u), rows = max(height, 1u);
    const double scale = min(1.0, min(size / max(columns, rows), sqrt(kMaximumDrawingArea / (columns * rows))));
    width = max(static_cast<u32>(columns * scale), 1u);
    height = max(static_cast<u32>(rows * scale), 1u);
}

Renderer::Renderer(const DrawingBufferOptions& options, const Ref<FrameStore>& frames)
    : m_options(options)
    , m_frames(frames)
{
}

Renderer::~Renderer()
{
    lose();
    m_frames->close();
}

bool Renderer::initialize(u32 width, u32 height)
{
    m_display = createDisplay();
    if (!m_display)
        return false;
    m_budget = m_display->memoryBudget();
    if (!m_display->makeCurrent()) {
        lose();
        return false;
    }
    readLimits();
    readExtensions();
    resetState();
    fitDrawingBuffer(m_limits, width, height);
    if (!allocateDrawingBuffer(width, height)) {
        lose();
        return false;
    }
    setViewport(0, 0, static_cast<i32>(width), static_cast<i32>(height));
    setScissor(0, 0, static_cast<i32>(width), static_cast<i32>(height));
    m_needsClear = true;
    m_defaultVertexArray = VertexArray::create();
    m_vertexArray = m_defaultVertexArray;
    bindForDrawing();
    return true;
}

void Renderer::releaseObjects()
{
    m_arrayBuffer.reset();
    m_renderbuffer.reset();
    m_framebuffer.reset();
    m_program.reset();
    m_defaultVertexArray.reset();
    m_vertexArray.reset();
    for (Unit& unit : m_units)
        unit = {};
    m_framebuffers.clear();
    m_vertexArrays.clear();
    m_programs.clear();
    m_shaders.clear();
    m_textures.clear();
    m_renderbuffers.clear();
    m_buffers.clear();
    for (DriverAttribute& attribute : m_driverAttributes)
        attribute.buffer.reset();
    glDeleteTextures(2, m_blackTextures);
    glDeleteBuffers(1, &m_placeholderBuffer);
    m_output.release();
    m_drawing.release();
}

void Renderer::lose()
{
    if (!m_display)
        return;
    m_display->makeCurrent();
    if (m_output.isSolid())
        showFrame(0);
    releaseObjects();
    m_display->release();
    m_display = nullptr;
    m_usedMemory.set(0);
}

void Renderer::readLimits()
{
    const auto read = [](GLenum name) {
        GLint value = 0;
        glGetIntegerv(name, &value);
        return static_cast<i32>(value);
    };
    ShaderLimits& shader = m_limits.shader;
    shader.vertexAttributes = min<i32>(read(GL_MAX_VERTEX_ATTRIBS), kMaximumAttributes);
    shader.vertexUniformVectors = min(read(GL_MAX_VERTEX_UNIFORM_VECTORS), kMaximumUniformVectors);
    shader.fragmentUniformVectors = min(read(GL_MAX_FRAGMENT_UNIFORM_VECTORS), kMaximumUniformVectors);
    shader.varyingVectors = read(GL_MAX_VARYING_VECTORS);
    shader.vertexTextureUnits = min<i32>(read(GL_MAX_VERTEX_TEXTURE_IMAGE_UNITS), kMaximumTextureUnits);
    shader.textureUnits = min<i32>(read(GL_MAX_TEXTURE_IMAGE_UNITS), kMaximumTextureUnits);
    shader.combinedTextureUnits = min<i32>(read(GL_MAX_COMBINED_TEXTURE_IMAGE_UNITS), kMaximumTextureUnits);
    shader.drawBuffers = 1;
    constexpr i32 maximumSize = 1 << (kMaximumLevels - 1);
    m_limits.textureSize = min(read(GL_MAX_TEXTURE_SIZE), maximumSize);
    m_limits.cubeSize = min(read(GL_MAX_CUBE_MAP_TEXTURE_SIZE), maximumSize);
    m_limits.renderbufferSize = min(read(GL_MAX_RENDERBUFFER_SIZE), maximumSize);
    m_limits.levels = mipmapLevels(static_cast<u32>(m_limits.textureSize), 1);
    m_limits.cubeLevels = mipmapLevels(static_cast<u32>(m_limits.cubeSize), 1);
    GLint viewport[2] {};
    glGetIntegerv(GL_MAX_VIEWPORT_DIMS, viewport);
    m_limits.viewport[0] = viewport[0];
    m_limits.viewport[1] = viewport[1];
    glGetFloatv(GL_ALIASED_POINT_SIZE_RANGE, m_limits.pointSizes);
    glGetFloatv(GL_ALIASED_LINE_WIDTH_RANGE, m_limits.lineWidths);
}

static bool rendersFloatTextures()
{
    GLuint texture = 0, framebuffer = 0;
    glGenTextures(1, &texture);
    glBindTexture(GL_TEXTURE_2D, texture);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 1, 1, 0, GL_RGBA, GL_FLOAT, nullptr);
    glGenFramebuffers(1, &framebuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, texture, 0);
    const bool complete = glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
    glDeleteFramebuffers(1, &framebuffer);
    glDeleteTextures(1, &texture);
    while (glGetError() != GL_NO_ERROR) { }
    return complete;
}

void Renderer::readExtensions()
{
    const char* const list = reinterpret_cast<const char*>(glGetString(GL_EXTENSIONS));
    const auto has = [&](const char* name) {
        const usize length = strlen(name);
        for (const char* found = strstr(list, name); found; found = strstr(found + length, name)) {
            if ((found == list || found[-1] == ' ') && (found[length] == ' ' || !found[length]))
                return true;
        }
        return false;
    };
    u32& extensions = m_limits.extensions;
    extensions = bit(Extension::VertexArrayObject) | bit(Extension::LoseContext) | bit(Extension::DebugRendererInfo) | bit(Extension::DebugShaders);
    const auto allow = [&](Extension extension, bool available) {
        if (available)
            extensions |= bit(extension);
    };
    const bool modern = StringView::fromCString(reinterpret_cast<const char*>(glGetString(GL_VERSION))).startsWith("OpenGL ES 3");
    m_vertexDivisor = nullptr;
    if (modern || has("GL_EXT_instanced_arrays")) {
        const auto find = [&](const char* core, const char* extension) { return m_display->procedure(modern ? core : extension); };
        m_vertexDivisor = reinterpret_cast<decltype(m_vertexDivisor)>(find("glVertexAttribDivisor", "glVertexAttribDivisorEXT"));
        m_drawArraysInstanced = reinterpret_cast<decltype(m_drawArraysInstanced)>(find("glDrawArraysInstanced", "glDrawArraysInstancedEXT"));
        m_drawElementsInstanced = reinterpret_cast<decltype(m_drawElementsInstanced)>(find("glDrawElementsInstanced", "glDrawElementsInstancedEXT"));
    }
    allow(Extension::InstancedArrays, m_vertexDivisor && m_drawArraysInstanced && m_drawElementsInstanced);
    allow(Extension::BlendMinMax, modern || has("GL_EXT_blend_minmax"));
    allow(Extension::TextureFloat, has("GL_OES_texture_float"));
    allow(Extension::TextureFloatLinear, has("GL_OES_texture_float") && has("GL_OES_texture_float_linear"));
    allow(Extension::TextureHalfFloat, has("GL_OES_texture_half_float"));
    allow(Extension::TextureHalfFloatLinear, has("GL_OES_texture_half_float") && has("GL_OES_texture_half_float_linear"));
    allow(Extension::ColorBufferHalfFloat, has("GL_OES_texture_half_float") && has("GL_EXT_color_buffer_half_float"));
    allow(Extension::ColorBufferFloat, has("GL_OES_texture_float") && has("GL_EXT_color_buffer_float") && rendersFloatTextures());
    allow(Extension::FragmentDepth, has("GL_EXT_frag_depth"));
    allow(Extension::ShaderTextureLod, has("GL_EXT_shader_texture_lod"));
    allow(Extension::Srgb, has("GL_EXT_sRGB"));
    allow(Extension::Anisotropy, has("GL_EXT_texture_filter_anisotropic"));
    allow(Extension::ElementIndexUint, modern || has("GL_OES_element_index_uint"));
    allow(Extension::RenderMipmap, modern || has("GL_OES_fbo_render_mipmap"));
    allow(Extension::StandardDerivatives, has("GL_OES_standard_derivatives"));
    allow(Extension::CompressedPvrtc, has("GL_IMG_texture_compression_pvrtc"));
    allow(Extension::CompressedS3tc, has("GL_EXT_texture_compression_s3tc"));
    allow(Extension::DepthTexture, has("GL_OES_depth_texture") && has("GL_OES_packed_depth_stencil"));
    m_limits.anisotropy = 1;
    if (extensions & bit(Extension::Anisotropy))
        glGetFloatv(kMaximumAnisotropy, &m_limits.anisotropy);
}

void Renderer::resetState()
{
    m_state = {};
    for (auto& attribute : m_state.attributes) {
        attribute[0] = attribute[1] = attribute[2] = 0;
        attribute[3] = 1;
    }
    m_state.capabilities = capabilityBit(GL_DITHER);
    m_enabledExtensions = 0;
    m_errors = 0;
    m_usedMemory.set(0);
    m_unit = m_driverUnit = 0;
    m_driverArrayBuffer = m_driverElementBuffer = m_driverProgram = 0;
    memset(m_driverTextures, 0, sizeof(m_driverTextures));
    memset(m_blackTextures, 0, sizeof(m_blackTextures));
    m_placeholderBuffer = m_placeholderVertices = 0;
    for (DriverAttribute& attribute : m_driverAttributes)
        attribute = {};
    m_attributesDirty = m_texturesDirty = true;
    m_frameDirty = false;
}

void Renderer::fail(GLenum error)
{
    if (error == kContextLost)
        m_errors |= 1u << 31;
    else if (error >= GL_INVALID_ENUM && error <= GL_INVALID_FRAMEBUFFER_OPERATION)
        m_errors |= 1u << (error - GL_INVALID_ENUM);
}

bool Renderer::allocationFailed()
{
    const GLenum error = glGetError();
    if (error == GL_NO_ERROR)
        return false;
    fail(error);
    while (glGetError() != GL_NO_ERROR) { }
    return true;
}

bool Renderer::reserveMemory(usize bytes, usize replaced)
{
    const usize used = MemoryMeter::total() - replaced;
    if (bytes > m_budget - min(used, m_budget)) {
        fail(GL_OUT_OF_MEMORY);
        return false;
    }
    m_usedMemory.remove(replaced);
    m_usedMemory.add(bytes);
    return true;
}

bool Renderer::allocateDrawingBuffer(u32 width, u32 height)
{
    m_usedMemory.remove(m_drawing.bytes());
    m_drawing.release();
    const usize available = m_budget - min(MemoryMeter::total(), m_budget);
    if (DrawingBuffer::bytesFor(width, height, 0) > available)
        return false;
    const i32 samples = DrawingBuffer::bytesFor(width, height, kMaximumSamples) > available ? 0 : kMaximumSamples;
    const bool allocated = m_drawing.allocate(*m_display, m_options, width, height, samples);
    glBindTexture(GL_TEXTURE_2D, m_driverTextures[m_driverUnit][0]);
    if (!allocated)
        return false;
    m_usedMemory.add(m_drawing.bytes());
    return true;
}

void Renderer::setDestination(u8* bytes, usize size)
{
    m_destination = bytes;
    m_destinationSize = size;
}

bool Renderer::execute(const u32* words, usize count, Vector<Payload, Pool::Script>& payloads)
{
    m_result.clear();
    usize position = 0;
    while (position < count) {
        const u32 code = words[position];
        if (code >= static_cast<u32>(Command::Count))
            return false;
        const Command command = static_cast<Command>(code);
        usize length = kCommandWords[code];
        if (length > count - position)
            return false;
        if (command == Command::UniformFloats || command == Command::UniformIntegers || command == Command::UniformMatrices) {
            const u32* const uniform = words + position;
            const u64 values = command == Command::UniformMatrices ? static_cast<u64>(uniform[3]) * uniform[4] * uniform[4] : static_cast<u64>(uniform[3]) * uniform[4];
            if (uniform[4] > 4 || values > count - position - length)
                return false;
            length += static_cast<usize>(values);
        }
        if (m_display || command == Command::GetError)
            runCommand(command, words + position, payloads);
        position += length;
    }
    return true;
}

void Renderer::runCommand(Command command, const u32* words, Vector<Payload, Pool::Script>& payloads)
{
    const auto integer = [&](u32 index) { return static_cast<i32>(words[index]); };
    const auto payload = [&](u32 index) -> Payload* { return words[index] < payloads.size() ? &payloads[words[index]] : nullptr; };
    switch (command) {
    case Command::Error:
        fail(words[1]);
        break;
    case Command::ActiveTexture:
        if (words[1] < static_cast<u32>(m_limits.shader.combinedTextureUnits))
            m_unit = words[1];
        break;
    case Command::AttachShader: {
        Program* const program = m_programs.get(words[1]);
        const Ref<Shader> shader = m_shaders.find(words[2]);
        if (program && shader)
            (shader->stage == ShaderStage::Vertex ? program->vertex : program->fragment) = shader;
        break;
    }
    case Command::DetachShader: {
        Program* const program = m_programs.get(words[1]);
        if (program && words[2] < 2)
            (words[2] ? program->fragment : program->vertex).reset();
        break;
    }
    case Command::BindAttributeLocation: {
        Program* const program = m_programs.get(words[1]);
        const Payload* const name = payload(3);
        if (!program || !name)
            break;
        for (Program::Binding& binding : program->bindings) {
            if (StringView(binding.name.data(), binding.name.size()) == name->text()) {
                binding.location = words[2];
                return;
            }
        }
        Program::Binding& binding = program->bindings.emplace();
        binding.name.append(name->text().data(), name->size);
        binding.location = words[2];
        break;
    }
    case Command::BindBuffer: {
        Ref<Buffer> buffer = m_buffers.find(words[2]);
        if (buffer && !buffer->target)
            buffer->target = words[1];
        if (words[1] == GL_ARRAY_BUFFER)
            m_arrayBuffer = move(buffer);
        else
            m_vertexArray->elements = move(buffer);
        break;
    }
    case Command::BindFramebuffer:
        bindFramebuffer(words[2]);
        break;
    case Command::BindRenderbuffer:
        m_renderbuffer = m_renderbuffers.find(words[1]);
        if (m_renderbuffer)
            m_renderbuffer->bound = true;
        break;
    case Command::BindTexture: {
        Ref<Texture> texture = m_textures.find(words[2]);
        if (texture && !texture->target) {
            texture->target = words[1];
            bindDriverTexture(m_unit, texture->isCube(), texture->name);
        }
        Unit& unit = m_units[m_unit];
        (words[1] == GL_TEXTURE_CUBE_MAP ? unit.cube : unit.flat) = move(texture);
        m_texturesDirty = true;
        break;
    }
    case Command::BindVertexArray:
        m_vertexArray = words[1] ? m_vertexArrays.find(words[1]) : m_defaultVertexArray;
        if (!m_vertexArray)
            m_vertexArray = m_defaultVertexArray;
        m_attributesDirty = true;
        break;
    case Command::BlendColor:
        for (u32 index = 0; index < 4; ++index)
            m_state.blendColor[index] = number(words[index + 1]);
        glBlendColor(m_state.blendColor[0], m_state.blendColor[1], m_state.blendColor[2], m_state.blendColor[3]);
        break;
    case Command::BlendEquation:
        blendEquation(words[1], words[2]);
        break;
    case Command::BlendFunction:
        blendFunction(words[1], words[2], words[3], words[4]);
        break;
    case Command::BufferData:
        bufferData(words[1], integer(2), words[3], payload(4));
        break;
    case Command::BufferSubData:
        if (const Payload* data = payload(3))
            bufferSubData(words[1], integer(2), *data);
        break;
    case Command::Clear:
        clear(words[1]);
        break;
    case Command::ClearColor:
        for (u32 index = 0; index < 4; ++index)
            m_state.clearColor[index] = number(words[index + 1]);
        glClearColor(m_state.clearColor[0], m_state.clearColor[1], m_state.clearColor[2], m_state.clearColor[3]);
        break;
    case Command::ClearDepth:
        m_state.clearDepth = clamp(number(words[1]), 0.f, 1.f);
        glClearDepthf(m_state.clearDepth);
        break;
    case Command::ClearStencil:
        m_state.clearStencil = integer(1);
        glClearStencil(m_state.clearStencil);
        break;
    case Command::ColorMask:
        for (u32 index = 0; index < 4; ++index)
            m_state.colorMask[index] = words[index + 1] != 0;
        applyColorMask();
        break;
    case Command::CompileShader:
        compile(words[1]);
        break;
    case Command::CompressedTexImage:
        if (const Payload* data = payload(7))
            compressedTexImage(words, *data);
        break;
    case Command::CompressedTexSubImage:
        if (const Payload* data = payload(8))
            compressedTexSubImage(words, *data);
        break;
    case Command::CopyTexImage:
        copyTexImage(words);
        break;
    case Command::CopyTexSubImage:
        copyTexSubImage(words);
        break;
    case Command::CreateBuffer:
        if (Buffer* buffer = m_buffers.add(words[1]))
            glGenBuffers(1, &buffer->name);
        break;
    case Command::CreateFramebuffer:
        if (Framebuffer* framebuffer = m_framebuffers.add(words[1]))
            glGenFramebuffers(1, &framebuffer->name);
        break;
    case Command::CreateProgram:
        if (Program* program = m_programs.add(words[1]))
            program->name = glCreateProgram();
        break;
    case Command::CreateRenderbuffer:
        if (Renderbuffer* renderbuffer = m_renderbuffers.add(words[1])) {
            glGenRenderbuffers(1, &renderbuffer->name);
            glBindRenderbuffer(GL_RENDERBUFFER, renderbuffer->name);
        }
        break;
    case Command::CreateShader:
        if (Shader* shader = m_shaders.add(words[1])) {
            shader->stage = words[2] == GL_VERTEX_SHADER ? ShaderStage::Vertex : ShaderStage::Fragment;
            shader->name = glCreateShader(shader->stage == ShaderStage::Vertex ? GL_VERTEX_SHADER : GL_FRAGMENT_SHADER);
        }
        break;
    case Command::CreateTexture:
        if (Texture* texture = m_textures.add(words[1]))
            glGenTextures(1, &texture->name);
        break;
    case Command::CreateVertexArray:
        m_vertexArrays.add(words[1]);
        break;
    case Command::CullFace:
        if (!isFace(words[1]))
            return fail(GL_INVALID_ENUM);
        m_state.cullFace = words[1];
        glCullFace(words[1]);
        break;
    case Command::DeleteBuffer:
        deleteBuffer(words[1]);
        break;
    case Command::DeleteFramebuffer:
        deleteFramebuffer(words[1]);
        break;
    case Command::DeleteProgram:
        m_programs.remove(words[1]);
        break;
    case Command::DeleteRenderbuffer:
        deleteRenderbuffer(words[1]);
        break;
    case Command::DeleteShader:
        m_shaders.remove(words[1]);
        break;
    case Command::DeleteTexture:
        deleteTexture(words[1]);
        break;
    case Command::DeleteVertexArray:
        if (m_vertexArray.get() == m_vertexArrays.get(words[1])) {
            m_vertexArray = m_defaultVertexArray;
            m_attributesDirty = true;
        }
        m_vertexArrays.remove(words[1]);
        break;
    case Command::DepthFunction:
        if (!isComparison(words[1]))
            return fail(GL_INVALID_ENUM);
        if (m_state.depthFunction != words[1]) {
            m_state.depthFunction = words[1];
            glDepthFunc(words[1]);
        }
        break;
    case Command::DepthMask:
        if (m_state.depthMask != (words[1] != 0)) {
            m_state.depthMask = words[1] != 0;
            glDepthMask(m_state.depthMask);
        }
        break;
    case Command::DepthRange:
        if (number(words[1]) > number(words[2]))
            return fail(GL_INVALID_OPERATION);
        m_state.depthRange[0] = clamp(number(words[1]), 0.f, 1.f);
        m_state.depthRange[1] = clamp(number(words[2]), 0.f, 1.f);
        glDepthRangef(m_state.depthRange[0], m_state.depthRange[1]);
        break;
    case Command::Disable:
        setCapability(words[1], false);
        break;
    case Command::Enable:
        setCapability(words[1], true);
        break;
    case Command::DisableAttribute:
        setAttributeEnabled(words[1], false);
        break;
    case Command::EnableAttribute:
        setAttributeEnabled(words[1], true);
        break;
    case Command::DrawArrays:
        drawArrays(words[1], integer(2), integer(3), -1);
        break;
    case Command::DrawArraysInstanced:
        drawArrays(words[1], integer(2), integer(3), max(integer(4), 0));
        if (integer(4) < 0)
            fail(GL_INVALID_VALUE);
        break;
    case Command::DrawElements:
        drawElements(words[1], integer(2), words[3], integer(4), -1);
        break;
    case Command::DrawElementsInstanced:
        drawElements(words[1], integer(2), words[3], integer(4), max(integer(5), 0));
        if (integer(5) < 0)
            fail(GL_INVALID_VALUE);
        break;
    case Command::EnableExtension:
        if (words[1] < static_cast<u32>(Extension::Count)) {
            m_enabledExtensions |= 1u << words[1] & m_limits.extensions;
            m_texturesDirty = true;
            ++m_storageVersion;
        }
        break;
    case Command::Flush:
        glFlush();
        break;
    case Command::FramebufferRenderbuffer:
        framebufferRenderbuffer(words[2], words[3], words[4]);
        break;
    case Command::FramebufferTexture:
        framebufferTexture(words[2], words[3], words[4], integer(5));
        break;
    case Command::FrontFace:
        if (words[1] != GL_CW && words[1] != GL_CCW)
            return fail(GL_INVALID_ENUM);
        m_state.frontFace = words[1];
        glFrontFace(words[1]);
        break;
    case Command::GenerateMipmap:
        generateMipmap(words[1]);
        break;
    case Command::Hint:
        hint(words[1], words[2]);
        break;
    case Command::LineWidth: {
        const float width = number(words[1]);
        if (!(width > 0))
            return fail(GL_INVALID_VALUE);
        m_state.lineWidth = width;
        glLineWidth(clamp(width, m_limits.lineWidths[0], m_limits.lineWidths[1]));
        break;
    }
    case Command::LinkProgram:
        link(words[1]);
        break;
    case Command::PixelStore:
        pixelStore(words[1], integer(2));
        break;
    case Command::PolygonOffset:
        m_state.polygonOffset[0] = number(words[1]);
        m_state.polygonOffset[1] = number(words[2]);
        glPolygonOffset(m_state.polygonOffset[0], m_state.polygonOffset[1]);
        break;
    case Command::RenderbufferStorage:
        renderbufferStorage(words[2], integer(3), integer(4));
        break;
    case Command::SampleCoverage:
        m_state.sampleCoverage = clamp(number(words[1]), 0.f, 1.f);
        m_state.sampleInvert = words[2] != 0;
        glSampleCoverage(m_state.sampleCoverage, m_state.sampleInvert);
        break;
    case Command::Scissor:
        if (integer(3) < 0 || integer(4) < 0)
            return fail(GL_INVALID_VALUE);
        setScissor(integer(1), integer(2), integer(3), integer(4));
        break;
    case Command::ShaderSource:
        if (const Payload* source = payload(2))
            shaderSource(words[1], *source);
        break;
    case Command::StencilFunction:
        stencilFunction(words[1], words[2], integer(3), words[4]);
        break;
    case Command::StencilMask:
        stencilMask(words[1], words[2]);
        break;
    case Command::StencilOperation:
        stencilOperation(words[1], words[2], words[3], words[4]);
        break;
    case Command::TexImage:
        texImage(words, payload(9));
        break;
    case Command::TexSubImage:
        texSubImage(words, payload(9));
        break;
    case Command::TexParameter:
        texParameter(words[1], words[2], number(words[3]));
        break;
    case Command::UniformFloats:
        uniformNumbers(words, false);
        break;
    case Command::UniformIntegers:
        uniformNumbers(words, true);
        break;
    case Command::UniformMatrices:
        uniformMatrices(words);
        break;
    case Command::UseProgram:
        useProgram(words[1]);
        break;
    case Command::ValidateProgram:
        validate(words[1]);
        break;
    case Command::VertexAttribute:
        if (words[1] < static_cast<u32>(m_limits.shader.vertexAttributes)) {
            float* const values = m_state.attributes[words[1]];
            for (u32 index = 0; index < 4; ++index)
                values[index] = number(words[index + 2]);
            glVertexAttrib4fv(words[1], values);
        }
        break;
    case Command::AttributeDivisor:
        if (words[1] < static_cast<u32>(m_limits.shader.vertexAttributes)) {
            m_vertexArray->attributes[words[1]].divisor = words[2];
            m_attributesDirty = true;
        }
        break;
    case Command::AttributePointer:
        attributePointer(words);
        break;
    case Command::Viewport:
        if (integer(3) < 0 || integer(4) < 0)
            return fail(GL_INVALID_VALUE);
        setViewport(integer(1), integer(2), min(integer(3), m_limits.viewport[0]), min(integer(4), m_limits.viewport[1]));
        break;
    case Command::Resize:
        resize(words[1], words[2]);
        break;
    case Command::LoseContext:
        lose();
        break;
    default:
        runQuery(command, words);
        break;
    }
}

u32 Renderer::capabilityBit(GLenum capability) const
{
    for (u32 index = 0; index < sizeof(kCapabilities) / sizeof(kCapabilities[0]); ++index) {
        if (kCapabilities[index] == capability)
            return 1u << index;
    }
    return 0;
}

void Renderer::setCapability(GLenum capability, bool enabled)
{
    const u32 flag = capabilityBit(capability);
    if (!flag)
        return fail(GL_INVALID_ENUM);
    if (((m_state.capabilities & flag) != 0) == enabled)
        return;
    m_state.capabilities ^= flag;
    if (capability == GL_DEPTH_TEST || capability == GL_STENCIL_TEST)
        applyDepthStencil();
    else if (enabled)
        glEnable(capability);
    else
        glDisable(capability);
}

void Renderer::applyDepthStencil()
{
    const auto apply = [&](GLenum capability, bool present) {
        if (present && (m_state.capabilities & capabilityBit(capability)))
            glEnable(capability);
        else
            glDisable(capability);
    };
    apply(GL_DEPTH_TEST, m_framebuffer || m_options.depth);
    apply(GL_STENCIL_TEST, m_framebuffer || m_options.stencil);
}

void Renderer::blendEquation(GLenum color, GLenum alpha)
{
    const auto valid = [&](GLenum mode) {
        return mode == GL_FUNC_ADD || mode == GL_FUNC_SUBTRACT || mode == GL_FUNC_REVERSE_SUBTRACT || (hasExtension(Extension::BlendMinMax) && (mode == kMinimum || mode == kMaximum));
    };
    if (!valid(color) || !valid(alpha))
        return fail(GL_INVALID_ENUM);
    if (m_state.blendEquations[0] == color && m_state.blendEquations[1] == alpha)
        return;
    m_state.blendEquations[0] = color;
    m_state.blendEquations[1] = alpha;
    glBlendEquationSeparate(color, alpha);
}

void Renderer::blendFunction(GLenum sourceColor, GLenum targetColor, GLenum sourceAlpha, GLenum targetAlpha)
{
    const GLenum factors[] { sourceColor, targetColor, sourceAlpha, targetAlpha };
    for (const GLenum factor : factors) {
        if (!isBlendFactor(factor))
            return fail(GL_INVALID_ENUM);
    }
    if (targetColor == GL_SRC_ALPHA_SATURATE || targetAlpha == GL_SRC_ALPHA_SATURATE)
        return fail(GL_INVALID_ENUM);
    const auto isColor = [](GLenum factor) { return factor == GL_CONSTANT_COLOR || factor == GL_ONE_MINUS_CONSTANT_COLOR; };
    const auto isAlpha = [](GLenum factor) { return factor == GL_CONSTANT_ALPHA || factor == GL_ONE_MINUS_CONSTANT_ALPHA; };
    if ((isColor(sourceColor) && isAlpha(targetColor)) || (isAlpha(sourceColor) && isColor(targetColor)))
        return fail(GL_INVALID_OPERATION);
    if (!memcmp(m_state.blendFactors, factors, sizeof(factors)))
        return;
    memcpy(m_state.blendFactors, factors, sizeof(factors));
    glBlendFuncSeparate(sourceColor, targetColor, sourceAlpha, targetAlpha);
}

void Renderer::applyColorMask()
{
    const bool* const mask = m_state.colorMask;
    glColorMask(mask[0], mask[1], mask[2], mask[3] && (m_framebuffer || m_options.alpha));
}

void Renderer::stencilFunction(GLenum face, GLenum function, i32 reference, u32 mask)
{
    if (!isFace(face) || !isComparison(function))
        return fail(GL_INVALID_ENUM);
    for (u32 side = 0; side < 2; ++side) {
        if (face == (side ? GL_FRONT : GL_BACK))
            continue;
        m_state.stencil[side].function = function;
        m_state.stencil[side].reference = reference;
        m_state.stencil[side].compareMask = mask;
    }
    glStencilFuncSeparate(face, function, reference, mask);
}

void Renderer::stencilMask(GLenum face, u32 mask)
{
    if (!isFace(face))
        return fail(GL_INVALID_ENUM);
    for (u32 side = 0; side < 2; ++side) {
        if (face != (side ? GL_FRONT : GL_BACK))
            m_state.stencil[side].writeMask = mask;
    }
    glStencilMaskSeparate(face, mask);
}

void Renderer::stencilOperation(GLenum face, GLenum failing, GLenum depthFail, GLenum pass)
{
    if (!isFace(face) || !isStencilOperation(failing) || !isStencilOperation(depthFail) || !isStencilOperation(pass))
        return fail(GL_INVALID_ENUM);
    for (u32 side = 0; side < 2; ++side) {
        if (face == (side ? GL_FRONT : GL_BACK))
            continue;
        m_state.stencil[side].fail = failing;
        m_state.stencil[side].depthFail = depthFail;
        m_state.stencil[side].pass = pass;
    }
    glStencilOpSeparate(face, failing, depthFail, pass);
}

void Renderer::pixelStore(GLenum name, i32 value)
{
    const auto isAlignment = [&] { return value == 1 || value == 2 || value == 4 || value == 8; };
    switch (name) {
    case GL_PACK_ALIGNMENT:
        if (!isAlignment())
            return fail(GL_INVALID_VALUE);
        m_state.packAlignment = static_cast<u32>(value);
        break;
    case GL_UNPACK_ALIGNMENT:
        if (!isAlignment())
            return fail(GL_INVALID_VALUE);
        m_state.unpack.alignment = static_cast<u32>(value);
        glPixelStorei(GL_UNPACK_ALIGNMENT, value);
        break;
    case kUnpackFlipY:
        m_state.unpack.flipY = value != 0;
        break;
    case kUnpackPremultiplyAlpha:
        m_state.unpack.premultiplyAlpha = value != 0;
        break;
    case kUnpackColorSpaceConversion:
        if (value != static_cast<i32>(kBrowserDefault) && value != GL_NONE)
            return fail(GL_INVALID_VALUE);
        m_state.colorSpaceConversion = static_cast<GLenum>(value);
        break;
    default:
        fail(GL_INVALID_ENUM);
        break;
    }
}

void Renderer::hint(GLenum target, GLenum mode)
{
    const bool derivative = target == kDerivativeHint && hasExtension(Extension::StandardDerivatives);
    if ((target != GL_GENERATE_MIPMAP_HINT && !derivative) || (mode != GL_FASTEST && mode != GL_NICEST && mode != GL_DONT_CARE))
        return fail(GL_INVALID_ENUM);
    (derivative ? m_state.derivativeHint : m_state.mipmapHint) = mode;
    glHint(target, mode);
}

void Renderer::setViewport(i32 x, i32 y, i32 width, i32 height)
{
    const i32 values[] { x, y, width, height };
    if (!memcmp(m_state.viewport, values, sizeof(values)))
        return;
    memcpy(m_state.viewport, values, sizeof(values));
    glViewport(x, y, width, height);
}

void Renderer::setScissor(i32 x, i32 y, i32 width, i32 height)
{
    const i32 values[] { x, y, width, height };
    if (!memcmp(m_state.scissor, values, sizeof(values)))
        return;
    memcpy(m_state.scissor, values, sizeof(values));
    glScissor(x, y, width, height);
}

void Renderer::bindDriverBuffer(GLenum target, GLuint name)
{
    GLuint& bound = target == GL_ARRAY_BUFFER ? m_driverArrayBuffer : m_driverElementBuffer;
    if (bound == name)
        return;
    bound = name;
    glBindBuffer(target, name);
}

Buffer* Renderer::boundBuffer(GLenum target) const
{
    return target == GL_ARRAY_BUFFER ? m_arrayBuffer.get() : target == GL_ELEMENT_ARRAY_BUFFER ? m_vertexArray->elements.get() : nullptr;
}

void Renderer::bufferData(GLenum target, i32 size, GLenum usage, const Payload* data)
{
    if ((target != GL_ARRAY_BUFFER && target != GL_ELEMENT_ARRAY_BUFFER) || (usage != GL_STREAM_DRAW && usage != GL_STATIC_DRAW && usage != GL_DYNAMIC_DRAW))
        return fail(GL_INVALID_ENUM);
    if (size < 0)
        return fail(GL_INVALID_VALUE);
    Buffer* const buffer = boundBuffer(target);
    if (!buffer)
        return fail(GL_INVALID_OPERATION);
    if (data && data->size < static_cast<usize>(size))
        return fail(GL_INVALID_VALUE);
    if (!reserveMemory(static_cast<usize>(size), buffer->size))
        return;
    const u32 previous = buffer->size;
    bindDriverBuffer(target, buffer->name);
    const u8* bytes = data ? data->bytes : nullptr;
    u8* zeros = nullptr;
    if (!bytes && size) {
        zeros = static_cast<u8*>(memory::tryAllocateSizedZeroed(Pool::Script, static_cast<usize>(size), 1));
        if (!zeros) {
            m_usedMemory.remove(static_cast<usize>(size));
            m_usedMemory.add(previous);
            return fail(GL_OUT_OF_MEMORY);
        }
        bytes = zeros;
    }
    glBufferData(target, size, bytes, usage);
    const bool failed = allocationFailed();
    const bool copied = failed || target != GL_ELEMENT_ARRAY_BUFFER || buffer->copyIndices(bytes, static_cast<usize>(size));
    if (zeros)
        memory::deallocateSized(Pool::Script, zeros);
    m_attributesDirty = true;
    if (failed || !copied) {
        if (!copied)
            fail(GL_OUT_OF_MEMORY);
        buffer->copyIndices(nullptr, 0);
        buffer->size = 0;
        m_usedMemory.remove(static_cast<usize>(size));
        return;
    }
    buffer->size = static_cast<u32>(size);
    buffer->usage = usage;
}

void Renderer::bufferSubData(GLenum target, i32 offset, const Payload& data)
{
    if (target != GL_ARRAY_BUFFER && target != GL_ELEMENT_ARRAY_BUFFER)
        return fail(GL_INVALID_ENUM);
    if (offset < 0)
        return fail(GL_INVALID_VALUE);
    Buffer* const buffer = boundBuffer(target);
    if (!buffer)
        return fail(GL_INVALID_OPERATION);
    if (static_cast<u32>(offset) > buffer->size || data.size > buffer->size - static_cast<u32>(offset))
        return fail(GL_INVALID_VALUE);
    if (!data.size)
        return;
    bindDriverBuffer(target, buffer->name);
    glBufferSubData(target, offset, static_cast<GLsizeiptr>(data.size), data.bytes);
    if (target == GL_ELEMENT_ARRAY_BUFFER) {
        memcpy(buffer->indices + offset, data.bytes, data.size);
        buffer->changed();
    }
}

void Renderer::deleteBuffer(u32 id)
{
    Buffer* const buffer = m_buffers.get(id);
    if (!buffer)
        return;
    if (m_arrayBuffer.get() == buffer)
        m_arrayBuffer.reset();
    if (m_vertexArray->elements.get() == buffer)
        m_vertexArray->elements.reset();
    for (Attribute& attribute : m_vertexArray->attributes) {
        if (attribute.buffer.get() == buffer)
            attribute.buffer.reset();
    }
    for (DriverAttribute& attribute : m_driverAttributes) {
        if (attribute.buffer.get() == buffer)
            attribute.buffer.reset();
    }
    if (m_driverArrayBuffer == buffer->name)
        bindDriverBuffer(GL_ARRAY_BUFFER, 0);
    if (m_driverElementBuffer == buffer->name)
        bindDriverBuffer(GL_ELEMENT_ARRAY_BUFFER, 0);
    m_usedMemory.remove(buffer->size);
    m_attributesDirty = true;
    m_buffers.remove(id);
}

}
