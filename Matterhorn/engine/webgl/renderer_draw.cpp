#include "webgl/renderer.h"

#include "base/utility.h"

namespace mh::webgl {

namespace {

constexpr u32 kUnlimited = ~0u;

bool overlaps(const Attachment& attachment, const Texture& texture)
{
    return attachment.texture.get() == &texture;
}

}

void Renderer::attributePointer(const u32* words)
{
    const u32 index = words[1];
    if (index >= static_cast<u32>(m_limits.shader.vertexAttributes))
        return fail(GL_INVALID_VALUE);
    const GLenum type = words[3];
    if ((type < GL_BYTE || type > GL_UNSIGNED_SHORT) && type != GL_FLOAT)
        return fail(GL_INVALID_ENUM);
    const u32 size = words[2], stride = words[5], offset = words[6];
    if (size < 1 || size > 4 || stride > 255 || static_cast<i32>(offset) < 0)
        return fail(GL_INVALID_VALUE);
    if ((stride | offset) & (componentBytes(type) - 1))
        return fail(GL_INVALID_OPERATION);
    Attribute& attribute = m_vertexArray->attributes[index];
    attribute.buffer = m_arrayBuffer;
    attribute.size = static_cast<GLint>(size);
    attribute.type = type;
    attribute.normalized = words[4] != 0;
    attribute.stride = stride;
    attribute.offset = offset;
    m_attributesDirty = true;
}

void Renderer::setAttributeEnabled(u32 index, bool enabled)
{
    if (index >= static_cast<u32>(m_limits.shader.vertexAttributes))
        return fail(GL_INVALID_VALUE);
    Attribute& attribute = m_vertexArray->attributes[index];
    if (attribute.enabled == enabled)
        return;
    attribute.enabled = enabled;
    m_attributesDirty = true;
}

bool Renderer::prepareAttributes()
{
    if (!m_attributesDirty)
        return m_attributesValid;
    m_attributesDirty = false;
    m_attributesValid = true;
    m_vertexLimit = m_instanceLimit = kUnlimited;
    const u32 count = static_cast<u32>(m_limits.shader.vertexAttributes);
    for (u32 index = 0; index < count; ++index) {
        const Attribute& attribute = m_vertexArray->attributes[index];
        DriverAttribute& driver = m_driverAttributes[index];
        if (attribute.enabled && !attribute.buffer) {
            m_attributesValid = false;
            return false;
        }
        const bool enabled = attribute.enabled && (m_program->consumed >> index & 1);
        if (driver.enabled != enabled) {
            driver.enabled = enabled;
            if (enabled)
                glEnableVertexAttribArray(index);
            else
                glDisableVertexAttribArray(index);
        }
        if (!enabled)
            continue;
        const u32 bytes = attribute.elementBytes(), stride = attribute.effectiveStride();
        const u32 size = attribute.buffer->size;
        const u32 available = attribute.offset + bytes > size ? 0 : (size - attribute.offset - bytes) / stride + 1;
        if (attribute.divisor)
            m_instanceLimit = min<u32>(m_instanceLimit, static_cast<u32>(min<u64>(static_cast<u64>(available) * attribute.divisor, kUnlimited)));
        else
            m_vertexLimit = min(m_vertexLimit, available);
        if (driver.divisor != attribute.divisor && m_vertexDivisor) {
            driver.divisor = attribute.divisor;
            m_vertexDivisor(index, attribute.divisor);
        }
        if (driver.buffer.get() == attribute.buffer.get() && driver.size == attribute.size && driver.type == attribute.type && driver.normalized == attribute.normalized
            && driver.stride == stride && driver.offset == attribute.offset)
            continue;
        driver.buffer = attribute.buffer;
        driver.size = attribute.size;
        driver.type = attribute.type;
        driver.normalized = attribute.normalized;
        driver.stride = stride;
        driver.offset = attribute.offset;
        bindDriverBuffer(GL_ARRAY_BUFFER, attribute.buffer->name);
        glVertexAttribPointer(index, attribute.size, attribute.type, attribute.normalized, static_cast<GLsizei>(stride), reinterpret_cast<const void*>(static_cast<uptr>(attribute.offset)));
    }
    return true;
}

bool Renderer::prepareTextures()
{
    if (!m_texturesDirty)
        return m_texturesValid;
    m_texturesDirty = false;
    m_texturesValid = true;
    const FilterSupport support { hasExtension(Extension::TextureFloatLinear), hasExtension(Extension::TextureHalfFloatLinear) };
    u32 used[2] {};
    for (const ActiveUniform& uniform : m_program->uniforms) {
        if (!uniform.isSampler())
            continue;
        const bool cube = uniform.type == GL_SAMPLER_CUBE;
        for (const GLint sampler : uniform.units) {
            const u32 unit = static_cast<u32>(sampler);
            used[cube] |= 1u << unit;
            Texture* const texture = cube ? m_units[unit].cube.get() : m_units[unit].flat.get();
            const bool complete = texture && texture->isComplete(support);
            if (complete && m_framebuffer && (overlaps(m_framebuffer->color, *texture) || overlaps(m_framebuffer->depth, *texture) || overlaps(m_framebuffer->depthStencil, *texture)))
                m_texturesValid = false;
            bindDriverTexture(unit, cube, complete ? texture->name : blackTexture(cube));
        }
    }
    if (used[0] & used[1])
        m_texturesValid = false;
    return m_texturesValid;
}

bool Renderer::stencilSidesMatch() const
{
    if (!(m_state.capabilities & capabilityBit(GL_STENCIL_TEST)))
        return true;
    if (m_framebuffer ? m_framebuffer->stencil.isEmpty() && m_framebuffer->depthStencil.isEmpty() : !m_options.stencil)
        return true;
    constexpr u32 bits = 255;
    const StencilSide& front = m_state.stencil[0];
    const StencilSide& back = m_state.stencil[1];
    return clamp(front.reference, 0, static_cast<i32>(bits)) == clamp(back.reference, 0, static_cast<i32>(bits)) && !((front.compareMask ^ back.compareMask) & bits) && !((front.writeMask ^ back.writeMask) & bits);
}

bool Renderer::supplyVertices(u32 count)
{
    if (m_vertexLimit != kUnlimited || m_instanceLimit != kUnlimited)
        return true;
    if (m_placeholderVertices < count) {
        constexpr u32 kLargestCount = 1u << 28;
        if (count > kLargestCount) {
            fail(GL_OUT_OF_MEMORY);
            return false;
        }
        const usize previous = m_placeholderVertices * usize { 4 }, size = max(count, 4096u) * usize { 4 };
        if (!reserveMemory(size, previous))
            return false;
        void* const zeros = memory::tryAllocateSizedZeroed(Pool::Script, size, 1);
        bool failed = !zeros;
        if (zeros) {
            if (!m_placeholderBuffer)
                glGenBuffers(1, &m_placeholderBuffer);
            bindDriverBuffer(GL_ARRAY_BUFFER, m_placeholderBuffer);
            glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(size), zeros, GL_STATIC_DRAW);
            memory::deallocateSized(Pool::Script, zeros);
            failed = allocationFailed();
        } else {
            fail(GL_OUT_OF_MEMORY);
        }
        m_placeholderVertices = failed ? 0 : static_cast<u32>(size / 4);
        if (failed) {
            m_usedMemory.remove(size);
            return false;
        }
    }
    DriverAttribute& driver = m_driverAttributes[0];
    if (driver.enabled)
        return true;
    driver.enabled = true;
    driver.buffer.reset();
    driver.size = 0;
    bindDriverBuffer(GL_ARRAY_BUFFER, m_placeholderBuffer);
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0, 4, GL_UNSIGNED_BYTE, GL_FALSE, 0, nullptr);
    return true;
}

bool Renderer::cullsEverything(GLenum mode) const
{
    return mode >= GL_TRIANGLES && m_state.cullFace == GL_FRONT_AND_BACK && (m_state.capabilities & capabilityBit(GL_CULL_FACE));
}

bool Renderer::prepareDraw(GLenum mode)
{
    if (mode > GL_TRIANGLE_FAN) {
        fail(GL_INVALID_ENUM);
        return false;
    }
    if (!m_program || !m_program->executable || !stencilSidesMatch()) {
        fail(GL_INVALID_OPERATION);
        return false;
    }
    if (!prepareTarget())
        return false;
    if (!prepareTextures() || !prepareAttributes()) {
        fail(GL_INVALID_OPERATION);
        return false;
    }
    return true;
}

bool Renderer::checkVertices(u32 end, i32 instances)
{
    const u32 needed = instances < 0 ? 1 : static_cast<u32>(instances);
    if (end > m_vertexLimit || needed > m_instanceLimit) {
        fail(GL_INVALID_OPERATION);
        return false;
    }
    if (instances >= 0 && m_vertexLimit == kUnlimited && m_instanceLimit != kUnlimited) {
        fail(GL_INVALID_OPERATION);
        return false;
    }
    return true;
}

void Renderer::drawArrays(GLenum mode, i32 first, i32 count, i32 instances)
{
    if (mode <= GL_TRIANGLE_FAN && (first < 0 || count < 0))
        return fail(GL_INVALID_VALUE);
    if (!prepareDraw(mode))
        return;
    if (static_cast<i64>(first) + count > 0x7fffffff)
        return fail(GL_INVALID_OPERATION);
    if (!count || !instances || !checkVertices(static_cast<u32>(first) + static_cast<u32>(count), instances) || cullsEverything(mode) || !supplyVertices(static_cast<u32>(first) + static_cast<u32>(count)))
        return;
    if (instances < 0)
        glDrawArrays(mode, first, count);
    else if (m_drawArraysInstanced)
        m_drawArraysInstanced(mode, first, count, instances);
}

void Renderer::drawElements(GLenum mode, i32 count, GLenum type, i32 offset, i32 instances)
{
    if (mode <= GL_TRIANGLE_FAN && (count < 0 || offset < 0))
        return fail(GL_INVALID_VALUE);
    const bool wide = type == GL_UNSIGNED_INT && hasExtension(Extension::ElementIndexUint);
    if (type != GL_UNSIGNED_BYTE && type != GL_UNSIGNED_SHORT && !wide)
        return fail(GL_INVALID_ENUM);
    const u32 bytes = componentBytes(type);
    Buffer* const elements = m_vertexArray->elements.get();
    if (static_cast<u32>(offset) % bytes || !elements)
        return fail(GL_INVALID_OPERATION);
    if (!prepareDraw(mode))
        return;
    if (!count || !instances)
        return;
    if (static_cast<u64>(offset) + static_cast<u64>(count) * bytes > elements->size)
        return fail(GL_INVALID_OPERATION);
    const u32 maximum = elements->maximumIndex(type, static_cast<u32>(offset), static_cast<u32>(count));
    if (maximum == kUnlimited)
        return fail(GL_INVALID_OPERATION);
    if (!checkVertices(maximum + 1, instances) || cullsEverything(mode) || !supplyVertices(maximum + 1))
        return;
    bindDriverBuffer(GL_ELEMENT_ARRAY_BUFFER, elements->name);
    const void* const start = reinterpret_cast<const void*>(static_cast<uptr>(offset));
    if (instances < 0)
        glDrawElements(mode, count, type, start);
    else if (m_drawElementsInstanced)
        m_drawElementsInstanced(mode, count, type, start, instances);
}

}
