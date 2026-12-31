#pragma once

#include "base/hash_map.h"
#include "base/ref.h"
#include "webgl/gl.h"
#include "webgl/shader_compiler.h"

namespace mh::webgl {

inline constexpr u32 kMaximumAttributes = 16;
inline constexpr u32 kMaximumTextureUnits = 32;
inline constexpr u32 kMaximumLevels = 15;
inline constexpr u32 kCubeFaces = 6;

template <typename T> struct Resource {
    static void destroy(T* resource)
    {
        destroyAt(resource);
        memory::deallocate(Pool::Script, resource, sizeof(T));
    }
    static Ref<T> create() { return Ref<T>::adopt(constructAt<T>(memory::allocate(Pool::Script, sizeof(T)))); }

    u32 refCount { 1 };
};

struct Buffer : Resource<Buffer> {
    struct Range {
        u32 offset;
        u32 count;
        GLenum type;

        bool operator==(const Range& other) const { return offset == other.offset && count == other.count && type == other.type; }
    };

    ~Buffer();

    void changed();
    bool copyIndices(const u8* data, usize length);
    u32 maximumIndex(GLenum type, u32 offset, u32 count);

    GLuint name { 0 };
    GLenum target { 0 };
    GLenum usage { GL_STATIC_DRAW };
    u32 size { 0 };
    u8* indices { nullptr };

private:
    struct Cached {
        Range range;
        u32 maximum;
    };

    static constexpr u32 kCachedRanges = 64;

    Cached m_ranges[kCachedRanges] {};
    u64 m_known { 0 };
};

struct TextureLevel {
    u32 width { 0 };
    u32 height { 0 };
    GLenum format { 0 };
    GLenum type { 0 };
    u32 bytes { 0 };
    bool compressed { false };

    bool isDefined() const { return format != 0; }
    bool isSrgb() const { return format == kSrgb || format == kSrgbAlpha; }
};

struct FilterSupport {
    bool floatLinear;
    bool halfFloatLinear;
};

struct Texture : Resource<Texture> {
    ~Texture();

    bool isCube() const { return target == GL_TEXTURE_CUBE_MAP; }
    u32 faces() const { return isCube() ? kCubeFaces : 1; }
    TextureLevel& level(u32 face, u32 index) { return levels[face][index]; }
    bool isMipmapped() const { return minimumFilter != GL_NEAREST && minimumFilter != GL_LINEAR; }
    bool isComplete(const FilterSupport& support);
    bool hasCompleteFaces() const;

    GLuint name { 0 };
    GLenum target { 0 };
    GLint minimumFilter { GL_NEAREST_MIPMAP_LINEAR };
    GLint magnificationFilter { GL_LINEAR };
    GLint wrapS { GL_REPEAT };
    GLint wrapT { GL_REPEAT };
    float anisotropy { 1 };
    TextureLevel levels[kCubeFaces][kMaximumLevels];
    bool completenessKnown { false };

private:
    bool computeCompleteness(const FilterSupport& support) const;

    bool m_complete { false };
};

struct Renderbuffer : Resource<Renderbuffer> {
    ~Renderbuffer();

    GLuint name { 0 };
    GLenum format { GL_RGBA4 };
    u32 width { 0 };
    u32 height { 0 };
    u32 bytes { 0 };
    bool bound { false };
};

struct Attachment {
    Ref<Renderbuffer> renderbuffer;
    Ref<Texture> texture;
    u32 face { 0 };
    u32 level { 0 };

    bool isEmpty() const { return !renderbuffer && !texture; }
    u32 width() const { return renderbuffer ? renderbuffer->width : texture ? texture->levels[face][level].width : 0; }
    u32 height() const { return renderbuffer ? renderbuffer->height : texture ? texture->levels[face][level].height : 0; }
};

struct Framebuffer : Resource<Framebuffer> {
    ~Framebuffer();

    Attachment* attachment(GLenum point);

    GLuint name { 0 };
    Attachment color;
    Attachment depth;
    Attachment stencil;
    Attachment depthStencil;
    GLenum status { 0 };
    u32 checkedVersion { 0 };
};

struct Shader : Resource<Shader> {
    ~Shader();

    GLuint name { 0 };
    ShaderStage stage { ShaderStage::Vertex };
    Vector<char, Pool::Script> source;
    Ref<struct Compilation> compilation;
    bool compiled { false };
};

struct Compilation : Resource<Compilation> {
    CompiledShader shader;
};

struct ActiveAttribute {
    Vector<char, Pool::Script> name;
    GLenum type;
    GLint size;
    GLint location;
};

struct ActiveUniform {
    Vector<char, Pool::Script> name;
    Vector<char, Pool::Script> driverName;
    GLenum type;
    u32 size;
    bool array;
    Vector<GLint, Pool::Script> locations;
    Vector<GLint, Pool::Script> units;

    bool isSampler() const { return type == GL_SAMPLER_2D || type == GL_SAMPLER_CUBE; }
};

struct Program : Resource<Program> {
    struct Binding {
        Vector<char, Pool::Script> name;
        u32 location;
    };

    ~Program();

    GLint location(ActiveUniform& uniform, u32 element);

    GLuint name { 0 };
    Ref<Shader> vertex;
    Ref<Shader> fragment;
    Vector<Binding, Pool::Script> bindings;
    Vector<char, Pool::Script> log;
    Vector<ActiveAttribute, Pool::Script> attributes;
    Vector<ActiveUniform, Pool::Script> uniforms;
    u32 consumed { 0 };
    bool linked { false };
    bool executable { false };
    bool validated { false };
};

struct Attribute {
    Ref<Buffer> buffer;
    GLint size { 4 };
    GLenum type { GL_FLOAT };
    bool normalized { false };
    bool enabled { false };
    u32 stride { 0 };
    u32 offset { 0 };
    u32 divisor { 0 };

    u32 elementBytes() const;
    u32 effectiveStride() const { return stride ? stride : elementBytes(); }
};

struct VertexArray : Resource<VertexArray> {
    Attribute attributes[kMaximumAttributes];
    Ref<Buffer> elements;
};

template <typename T> class Table {
public:
    T* get(u32 id) const { return id < m_items.size() ? m_items[id].get() : nullptr; }
    Ref<T> find(u32 id) const { return Ref<T>::retain(get(id)); }
    T* add(u32 id)
    {
        if (id >= kMaximumIdentifiers)
            return nullptr;
        if (id >= m_items.size())
            m_items.resize(id + 1);
        m_items[id] = T::create();
        return m_items[id].get();
    }
    void remove(u32 id)
    {
        if (id < m_items.size())
            m_items[id].reset();
    }
    void clear() { m_items.clear(); }

private:
    static constexpr u32 kMaximumIdentifiers = 1u << 20;

    Vector<Ref<T>, Pool::Script> m_items;
};

u32 mipmapLevels(u32 width, u32 height);
bool isPowerOfTwo(u32 value);

}
