#include "webgl/renderer.h"

#include "base/utility.h"

namespace mh::webgl {

void Renderer::setNumbers(const float* values, u32 count)
{
    m_result.kind = count == 1 ? Result::Kind::Number : Result::Kind::Numbers;
    for (u32 index = 0; index < count; ++index)
        m_result.numbers.push(static_cast<double>(values[index]));
}

void Renderer::setNumbers(const i32* values, u32 count)
{
    m_result.kind = count == 1 ? Result::Kind::Number : Result::Kind::Numbers;
    for (u32 index = 0; index < count; ++index)
        m_result.numbers.push(static_cast<double>(values[index]));
}

void Renderer::runQuery(Command command, const u32* words)
{
    const auto text = [&](const Vector<char, Pool::Script>& value) { m_result.setText({ value.data(), value.size() }); };
    switch (command) {
    case Command::Finish:
        glFinish();
        break;
    case Command::GetError:
        for (u32 index = 0; index < 32; ++index) {
            if (m_errors >> index & 1) {
                m_errors &= ~(1u << index);
                return m_result.set(static_cast<double>(index == 31 ? kContextLost : GL_INVALID_ENUM + index));
            }
        }
        m_result.set(0.0);
        break;
    case Command::GetParameter:
        getParameter(words[1]);
        break;
    case Command::GetBufferParameter: {
        if (words[1] != GL_ARRAY_BUFFER && words[1] != GL_ELEMENT_ARRAY_BUFFER)
            return fail(GL_INVALID_ENUM);
        const Buffer* const buffer = boundBuffer(words[1]);
        if (words[2] != GL_BUFFER_SIZE && words[2] != GL_BUFFER_USAGE)
            return fail(GL_INVALID_ENUM);
        if (!buffer)
            return fail(GL_INVALID_OPERATION);
        m_result.set(static_cast<double>(words[2] == GL_BUFFER_SIZE ? buffer->size : buffer->usage));
        break;
    }
    case Command::GetFramebufferParameter:
        getFramebufferParameter(words[2], words[3]);
        break;
    case Command::CheckFramebuffer:
        if (words[1] != GL_FRAMEBUFFER)
            return fail(GL_INVALID_ENUM);
        m_result.set(static_cast<double>(framebufferStatus()));
        break;
    case Command::GetRenderbufferParameter:
        getRenderbufferParameter(words[1]);
        break;
    case Command::GetTexParameter:
        getTexParameter(words[1], words[2]);
        break;
    case Command::GetVertexAttribute:
        getVertexAttribute(words[1], words[2]);
        break;
    case Command::GetUniform:
        getUniform(words[1], words[2], words[3]);
        break;
    case Command::GetProgramParameter: {
        const Program* const program = m_programs.get(words[1]);
        if (!program)
            return;
        if (words[2] == GL_LINK_STATUS)
            m_result.set(program->linked);
        else if (words[2] == GL_VALIDATE_STATUS)
            m_result.set(program->validated);
        else if (words[2] == GL_ACTIVE_ATTRIBUTES)
            m_result.set(program->linked ? static_cast<double>(program->attributes.size()) : 0.0);
        else if (words[2] == GL_ACTIVE_UNIFORMS)
            m_result.set(program->linked ? static_cast<double>(program->uniforms.size()) : 0.0);
        else
            fail(GL_INVALID_ENUM);
        break;
    }
    case Command::GetProgramInterface:
        getInterface(words[1]);
        break;
    case Command::GetProgramLog:
        if (const Program* program = m_programs.get(words[1]))
            text(program->log);
        break;
    case Command::GetShaderParameter:
        if (const Shader* shader = m_shaders.get(words[1])) {
            if (words[2] == GL_COMPILE_STATUS)
                m_result.set(shader->compiled);
            else
                fail(GL_INVALID_ENUM);
        }
        break;
    case Command::GetShaderLog:
        if (const Shader* shader = m_shaders.get(words[1])) {
            if (shader->compilation)
                text(shader->compilation->shader.log);
            else
                m_result.setText({});
        }
        break;
    case Command::GetTranslatedSource:
        if (const Shader* shader = m_shaders.get(words[1])) {
            if (shader->compilation)
                text(shader->compilation->shader.code);
            else
                m_result.setText({});
        }
        break;
    case Command::GetPrecision:
        getPrecision(words[1], words[2]);
        break;
    case Command::ReadPixels:
        readPixels(words);
        break;
    default:
        break;
    }
}

void Renderer::getPrecision(GLenum shader, GLenum precision)
{
    if ((shader != GL_VERTEX_SHADER && shader != GL_FRAGMENT_SHADER) || precision < GL_LOW_FLOAT || precision > GL_HIGH_INT)
        return fail(GL_INVALID_ENUM);
    GLint values[3] {};
    glGetShaderPrecisionFormat(shader, precision, values, values + 2);
    if (precision == GL_LOW_FLOAT) {
        values[0] = max(values[0], 1);
        values[1] = max(values[1], 1);
    }
    setNumbers(values, 3);
}

void Renderer::getVertexAttribute(u32 index, GLenum name)
{
    if (index >= static_cast<u32>(m_limits.shader.vertexAttributes))
        return fail(GL_INVALID_VALUE);
    const Attribute& attribute = m_vertexArray->attributes[index];
    switch (name) {
    case GL_VERTEX_ATTRIB_ARRAY_ENABLED: return m_result.set(attribute.enabled);
    case GL_VERTEX_ATTRIB_ARRAY_SIZE: return m_result.set(static_cast<double>(attribute.size));
    case GL_VERTEX_ATTRIB_ARRAY_STRIDE: return m_result.set(static_cast<double>(attribute.stride));
    case GL_VERTEX_ATTRIB_ARRAY_TYPE: return m_result.set(static_cast<double>(attribute.type));
    case GL_VERTEX_ATTRIB_ARRAY_NORMALIZED: return m_result.set(attribute.normalized);
    case GL_VERTEX_ATTRIB_ARRAY_POINTER: return m_result.set(static_cast<double>(attribute.offset));
    case GL_CURRENT_VERTEX_ATTRIB: return setNumbers(m_state.attributes[index], 4);
    case kAttributeDivisor:
        if (hasExtension(Extension::InstancedArrays))
            return m_result.set(static_cast<double>(attribute.divisor));
        break;
    default:
        break;
    }
    fail(GL_INVALID_ENUM);
}

void Renderer::getParameter(GLenum name)
{
    const auto number = [&](auto value) { m_result.set(static_cast<double>(value)); };
    const auto text = [&](const char* value) { m_result.setText(StringView::fromCString(value ? value : "")); };
    const State& state = m_state;
    if (const u32 flag = capabilityBit(name))
        return m_result.set((state.capabilities & flag) != 0);
    const auto bits = [&](GLenum driverName, bool present) {
        GLint value = 0;
        if (present)
            glGetIntegerv(driverName, &value);
        number(value);
    };
    switch (name) {
    case GL_ACTIVE_TEXTURE: return number(GL_TEXTURE0 + m_unit);
    case GL_ALIASED_LINE_WIDTH_RANGE: return setNumbers(m_limits.lineWidths, 2);
    case GL_ALIASED_POINT_SIZE_RANGE: return setNumbers(m_limits.pointSizes, 2);
    case GL_RED_BITS:
    case GL_GREEN_BITS:
    case GL_BLUE_BITS:
        return bits(name, true);
    case GL_ALPHA_BITS: return bits(name, m_framebuffer || m_options.alpha);
    case GL_DEPTH_BITS: return bits(name, m_framebuffer || m_options.depth);
    case GL_STENCIL_BITS: return bits(name, m_framebuffer || m_options.stencil);
    case GL_BLEND_COLOR: return setNumbers(state.blendColor, 4);
    case GL_BLEND_SRC_RGB: return number(state.blendFactors[0]);
    case GL_BLEND_DST_RGB: return number(state.blendFactors[1]);
    case GL_BLEND_SRC_ALPHA: return number(state.blendFactors[2]);
    case GL_BLEND_DST_ALPHA: return number(state.blendFactors[3]);
    case GL_BLEND_EQUATION_RGB: return number(state.blendEquations[0]);
    case GL_BLEND_EQUATION_ALPHA: return number(state.blendEquations[1]);
    case GL_COLOR_CLEAR_VALUE: return setNumbers(state.clearColor, 4);
    case GL_COLOR_WRITEMASK:
        m_result.kind = Result::Kind::Booleans;
        for (const bool channel : state.colorMask)
            m_result.numbers.push(channel);
        return;
    case GL_COMPRESSED_TEXTURE_FORMATS:
        m_result.kind = Result::Kind::Numbers;
        for (u32 format = 0x83f0; format <= 0x8c03; ++format) {
            if (compressedFormatAllowed(format))
                m_result.numbers.push(format);
        }
        return;
    case GL_CULL_FACE_MODE: return number(state.cullFace);
    case GL_DEPTH_CLEAR_VALUE: return number(state.clearDepth);
    case GL_DEPTH_FUNC: return number(state.depthFunction);
    case GL_DEPTH_RANGE: return setNumbers(state.depthRange, 2);
    case GL_DEPTH_WRITEMASK: return m_result.set(state.depthMask);
    case GL_FRONT_FACE: return number(state.frontFace);
    case GL_GENERATE_MIPMAP_HINT: return number(state.mipmapHint);
    case kDerivativeHint:
        if (hasExtension(Extension::StandardDerivatives))
            return number(state.derivativeHint);
        break;
    case GL_IMPLEMENTATION_COLOR_READ_FORMAT:
    case GL_IMPLEMENTATION_COLOR_READ_TYPE: {
        ReadTarget target {};
        if (framebufferStatus() != GL_FRAMEBUFFER_COMPLETE)
            return fail(GL_INVALID_OPERATION);
        if (!readTarget(target))
            return;
        if (name == GL_IMPLEMENTATION_COLOR_READ_FORMAT)
            return number(GL_RGBA);
        return number(target.type == GL_FLOAT || target.type == kHalfFloat ? GL_FLOAT : GL_UNSIGNED_BYTE);
    }
    case GL_LINE_WIDTH: return number(state.lineWidth);
    case GL_MAX_COMBINED_TEXTURE_IMAGE_UNITS: return number(m_limits.shader.combinedTextureUnits);
    case GL_MAX_CUBE_MAP_TEXTURE_SIZE: return number(m_limits.cubeSize);
    case GL_MAX_FRAGMENT_UNIFORM_VECTORS: return number(m_limits.shader.fragmentUniformVectors);
    case GL_MAX_RENDERBUFFER_SIZE: return number(m_limits.renderbufferSize);
    case GL_MAX_TEXTURE_IMAGE_UNITS: return number(m_limits.shader.textureUnits);
    case GL_MAX_TEXTURE_SIZE: return number(m_limits.textureSize);
    case GL_MAX_VARYING_VECTORS: return number(m_limits.shader.varyingVectors);
    case GL_MAX_VERTEX_ATTRIBS: return number(m_limits.shader.vertexAttributes);
    case GL_MAX_VERTEX_TEXTURE_IMAGE_UNITS: return number(m_limits.shader.vertexTextureUnits);
    case GL_MAX_VERTEX_UNIFORM_VECTORS: return number(m_limits.shader.vertexUniformVectors);
    case GL_MAX_VIEWPORT_DIMS: return setNumbers(m_limits.viewport, 2);
    case GL_PACK_ALIGNMENT: return number(state.packAlignment);
    case GL_POLYGON_OFFSET_FACTOR: return number(state.polygonOffset[0]);
    case GL_POLYGON_OFFSET_UNITS: return number(state.polygonOffset[1]);
    case GL_SAMPLE_BUFFERS: return number(!m_framebuffer && m_drawing.samples() ? 1 : 0);
    case GL_SAMPLES: return number(m_framebuffer ? 0 : m_drawing.samples());
    case GL_SAMPLE_COVERAGE_INVERT: return m_result.set(state.sampleInvert);
    case GL_SAMPLE_COVERAGE_VALUE: return number(state.sampleCoverage);
    case GL_SCISSOR_BOX: return setNumbers(state.scissor, 4);
    case GL_VIEWPORT: return setNumbers(state.viewport, 4);
    case GL_STENCIL_BACK_FAIL: return number(state.stencil[1].fail);
    case GL_STENCIL_BACK_FUNC: return number(state.stencil[1].function);
    case GL_STENCIL_BACK_PASS_DEPTH_FAIL: return number(state.stencil[1].depthFail);
    case GL_STENCIL_BACK_PASS_DEPTH_PASS: return number(state.stencil[1].pass);
    case GL_STENCIL_BACK_REF: return number(state.stencil[1].reference);
    case GL_STENCIL_BACK_VALUE_MASK: return number(state.stencil[1].compareMask);
    case GL_STENCIL_BACK_WRITEMASK: return number(state.stencil[1].writeMask);
    case GL_STENCIL_CLEAR_VALUE: return number(state.clearStencil);
    case GL_STENCIL_FAIL: return number(state.stencil[0].fail);
    case GL_STENCIL_FUNC: return number(state.stencil[0].function);
    case GL_STENCIL_PASS_DEPTH_FAIL: return number(state.stencil[0].depthFail);
    case GL_STENCIL_PASS_DEPTH_PASS: return number(state.stencil[0].pass);
    case GL_STENCIL_REF: return number(state.stencil[0].reference);
    case GL_STENCIL_VALUE_MASK: return number(state.stencil[0].compareMask);
    case GL_STENCIL_WRITEMASK: return number(state.stencil[0].writeMask);
    case GL_SUBPIXEL_BITS: return bits(name, true);
    case GL_UNPACK_ALIGNMENT: return number(state.unpack.alignment);
    case kUnpackFlipY: return m_result.set(state.unpack.flipY);
    case kUnpackPremultiplyAlpha: return m_result.set(state.unpack.premultiplyAlpha);
    case kUnpackColorSpaceConversion: return number(state.colorSpaceConversion);
    case kMaximumAnisotropy:
        if (hasExtension(Extension::Anisotropy))
            return number(m_limits.anisotropy);
        break;
    case kUnmaskedVendor:
        if (hasExtension(Extension::DebugRendererInfo))
            return text(reinterpret_cast<const char*>(glGetString(GL_VENDOR)));
        break;
    case kUnmaskedRenderer:
        if (hasExtension(Extension::DebugRendererInfo))
            return text(reinterpret_cast<const char*>(glGetString(GL_RENDERER)));
        break;
    default:
        break;
    }
    fail(GL_INVALID_ENUM);
}

}
