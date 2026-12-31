#include "webgl/resources.h"

#include <stdio.h>

#include "base/utility.h"
#include "webgl/pixels.h"

namespace mh::webgl {

namespace {

template <typename T> u32 maximumOf(const u8* bytes, u32 count)
{
    const T* const values = reinterpret_cast<const T*>(bytes);
    T result = 0;
    for (u32 index = 0; index < count; ++index)
        result = values[index] > result ? values[index] : result;
    return result;
}

}

bool isPowerOfTwo(u32 value) { return value && !(value & (value - 1)); }

u32 mipmapLevels(u32 width, u32 height)
{
    u32 levels = 1;
    for (u32 size = max(width, height); size > 1; size >>= 1)
        ++levels;
    return levels;
}

Buffer::~Buffer()
{
    glDeleteBuffers(1, &name);
    if (indices)
        memory::deallocateSized(Pool::Script, indices);
}

void Buffer::changed()
{
    m_known = 0;
}

bool Buffer::copyIndices(const u8* data, usize length)
{
    if (indices)
        memory::deallocateSized(Pool::Script, indices);
    indices = nullptr;
    changed();
    if (!length)
        return true;
    indices = static_cast<u8*>(data ? memory::tryAllocateSized(Pool::Script, length) : memory::tryAllocateSizedZeroed(Pool::Script, length, 1));
    if (indices && data)
        memcpy(indices, data, length);
    return indices != nullptr;
}

u32 Buffer::maximumIndex(GLenum type, u32 offset, u32 count)
{
    const u32 slot = (offset * 2654435761u ^ count * 40503u ^ type) >> 7 & (kCachedRanges - 1);
    const Range range { offset, count, type };
    Cached& cached = m_ranges[slot];
    if ((m_known >> slot & 1) && cached.range == range)
        return cached.maximum;
    const u8* const first = indices + offset;
    cached.range = range;
    cached.maximum = type == GL_UNSIGNED_BYTE ? maximumOf<u8>(first, count) : type == GL_UNSIGNED_SHORT ? maximumOf<u16>(first, count) : maximumOf<u32>(first, count);
    m_known |= 1ull << slot;
    return cached.maximum;
}

Texture::~Texture()
{
    glDeleteTextures(1, &name);
}

bool Texture::hasCompleteFaces() const
{
    const TextureLevel& base = levels[0][0];
    if (!base.isDefined() || !base.width || !base.height)
        return false;
    for (u32 face = 1; face < faces(); ++face) {
        const TextureLevel& other = levels[face][0];
        if (other.width != base.width || other.height != base.height || other.format != base.format || other.type != base.type)
            return false;
    }
    return !isCube() || base.width == base.height;
}

bool Texture::computeCompleteness(const FilterSupport& support) const
{
    if (!hasCompleteFaces())
        return false;
    const TextureLevel& base = levels[0][0];
    const bool linear = magnificationFilter == GL_LINEAR || (minimumFilter != GL_NEAREST && minimumFilter != GL_NEAREST_MIPMAP_NEAREST);
    if (linear && ((base.type == GL_FLOAT && !support.floatLinear) || (base.type == kHalfFloat && !support.halfFloatLinear)))
        return false;
    const bool powerOfTwo = isPowerOfTwo(base.width) && isPowerOfTwo(base.height);
    if (!powerOfTwo && (isMipmapped() || wrapS != GL_CLAMP_TO_EDGE || wrapT != GL_CLAMP_TO_EDGE))
        return false;
    if (!isMipmapped())
        return true;
    const u32 count = mipmapLevels(base.width, base.height);
    for (u32 face = 0; face < faces(); ++face) {
        for (u32 index = 1; index < count; ++index) {
            const TextureLevel& other = levels[face][index];
            if (other.width != max(base.width >> index, 1u) || other.height != max(base.height >> index, 1u) || other.format != base.format || other.type != base.type)
                return false;
        }
    }
    return true;
}

bool Texture::isComplete(const FilterSupport& support)
{
    if (!completenessKnown) {
        m_complete = computeCompleteness(support);
        completenessKnown = true;
    }
    return m_complete;
}

Renderbuffer::~Renderbuffer()
{
    glDeleteRenderbuffers(1, &name);
}

Framebuffer::~Framebuffer()
{
    glDeleteFramebuffers(1, &name);
}

Attachment* Framebuffer::attachment(GLenum point)
{
    switch (point) {
    case GL_COLOR_ATTACHMENT0: return &color;
    case GL_DEPTH_ATTACHMENT: return &depth;
    case GL_STENCIL_ATTACHMENT: return &stencil;
    case kDepthStencilAttachment: return &depthStencil;
    default: return nullptr;
    }
}

Shader::~Shader()
{
    glDeleteShader(name);
}

Program::~Program()
{
    glDeleteProgram(name);
}

GLint Program::location(ActiveUniform& uniform, u32 element)
{
    constexpr GLint unknown = -2;
    if (uniform.locations.isEmpty()) {
        uniform.locations.resize(uniform.size);
        for (GLint& location : uniform.locations)
            location = unknown;
    }
    GLint& location = uniform.locations[element];
    if (location != unknown)
        return location;
    char text[1100];
    const int length = static_cast<int>(min<usize>(uniform.driverName.size(), 1024));
    if (element)
        snprintf(text, sizeof(text), "%.*s[%u]", length, uniform.driverName.data(), element);
    else
        snprintf(text, sizeof(text), "%.*s", length, uniform.driverName.data());
    location = glGetUniformLocation(name, text);
    return location;
}

u32 Attribute::elementBytes() const
{
    return static_cast<u32>(size) * componentBytes(type);
}

}
