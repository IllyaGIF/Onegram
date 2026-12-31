#include "webgl/drawing_buffer.h"

#include "base/memory.h"
#include "base/string_view.h"
#include "base/utility.h"

namespace mh::webgl {

Ref<FrameStore> FrameStore::create()
{
    return Ref<FrameStore>::adopt(constructAt<FrameStore>(memory::allocate(Pool::Raster, sizeof(FrameStore))));
}

void FrameStore::destroy(FrameStore* store)
{
    destroyAt(store);
    memory::deallocate(Pool::Raster, store, sizeof(FrameStore));
}

void FrameStore::publish(u32 serial, u32 width, u32 height, Vector<u32, Pool::Raster>&& pixels)
{
    platform::MutexLocker locker(m_mutex);
    store(width, height, move(pixels), false);
    __atomic_store_n(&m_serial, serial, __ATOMIC_RELEASE);
}

void FrameStore::announce(u32 serial, u32 width, u32 height)
{
    platform::MutexLocker locker(m_mutex);
    store(width, height, {}, true);
    __atomic_store_n(&m_serial, serial, __ATOMIC_RELEASE);
}

void FrameStore::deliver(u32 width, u32 height, Vector<u32, Pool::Raster>&& pixels)
{
    platform::MutexLocker locker(m_mutex);
    if (m_awaitsPixels)
        store(width, height, move(pixels), false);
}

void FrameStore::store(u32 width, u32 height, Vector<u32, Pool::Raster>&& pixels, bool awaitsPixels)
{
    m_pixels = move(pixels);
    m_width = width;
    m_height = height;
    m_awaitsPixels = awaitsPixels;
    m_requested = false;
    m_arrived.broadcast();
}

void FrameStore::setInterrupted(bool interrupted)
{
    platform::MutexLocker locker(m_mutex);
    m_interrupted = interrupted;
    m_arrived.broadcast();
}

void FrameStore::close()
{
    platform::MutexLocker locker(m_mutex);
    m_closed = true;
    m_arrived.broadcast();
}

bool FrameStore::copyPixels(u32 width, u32 height, u32* output) const
{
    if (m_width != width || m_height != height || m_pixels.size() != static_cast<usize>(width) * height)
        return false;
    memcpy(output, m_pixels.data(), m_pixels.size() * sizeof(u32));
    return true;
}

void DrawingBuffer::findProcedures(Display& display)
{
    const StringView version = StringView::fromCString(reinterpret_cast<const char*>(glGetString(GL_VERSION)));
    const char* const extensions = reinterpret_cast<const char*>(glGetString(GL_EXTENSIONS));
    if (version.startsWith("OpenGL ES 3")) {
        m_storage = reinterpret_cast<StorageMultisample>(display.procedure("glRenderbufferStorageMultisample"));
        m_blit = reinterpret_cast<Blit>(display.procedure("glBlitFramebuffer"));
        m_discard = reinterpret_cast<Discard>(display.procedure("glInvalidateFramebuffer"));
    } else {
        if (strstr(extensions, "GL_APPLE_framebuffer_multisample")) {
            m_storage = reinterpret_cast<StorageMultisample>(display.procedure("glRenderbufferStorageMultisampleAPPLE"));
            m_resolveApple = reinterpret_cast<ResolveApple>(display.procedure("glResolveMultisampleFramebufferAPPLE"));
        }
        if (strstr(extensions, "GL_EXT_discard_framebuffer"))
            m_discard = reinterpret_cast<Discard>(display.procedure("glDiscardFramebufferEXT"));
    }
}

bool DrawingBuffer::attachDepthStencil(const DrawingBufferOptions& options)
{
    const auto store = [&](GLuint& name, GLenum format) {
        glGenRenderbuffers(1, &name);
        glBindRenderbuffer(GL_RENDERBUFFER, name);
        if (m_samples)
            m_storage(GL_RENDERBUFFER, static_cast<GLsizei>(m_samples), format, static_cast<GLsizei>(m_width), static_cast<GLsizei>(m_height));
        else
            glRenderbufferStorage(GL_RENDERBUFFER, format, static_cast<GLsizei>(m_width), static_cast<GLsizei>(m_height));
    };
    if (options.depth && options.stencil) {
        store(m_depth, kDepth24Stencil8);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, m_depth);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_STENCIL_ATTACHMENT, GL_RENDERBUFFER, m_depth);
    } else if (options.depth) {
        store(m_depth, GL_DEPTH_COMPONENT24_OES);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, m_depth);
    } else if (options.stencil) {
        store(m_stencil, GL_STENCIL_INDEX8);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_STENCIL_ATTACHMENT, GL_RENDERBUFFER, m_stencil);
    }
    return glGetError() == GL_NO_ERROR && glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
}

bool DrawingBuffer::allocate(Display& display, const DrawingBufferOptions& options, u32 width, u32 height, i32 maximumSamples)
{
    release();
    if (!m_storage)
        findProcedures(display);
    constexpr u32 wantedSamples = 4;
    m_width = width;
    m_height = height;
    m_samples = options.antialias && m_storage ? min(wantedSamples, static_cast<u32>(max(maximumSamples, 0))) : 0;
    if (m_samples < 2)
        m_samples = 0;
    glGenFramebuffers(1, &m_framebuffer);
    glGenTextures(1, &m_color);
    glBindTexture(GL_TEXTURE_2D, m_color);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, static_cast<GLsizei>(width), static_cast<GLsizei>(height), 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
    glBindFramebuffer(GL_FRAMEBUFFER, m_framebuffer);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, m_color, 0);
    if (m_samples) {
        if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE)
            return false;
        glGenFramebuffers(1, &m_multisampled);
        glGenRenderbuffers(1, &m_multisampledColor);
        glBindRenderbuffer(GL_RENDERBUFFER, m_multisampledColor);
        m_storage(GL_RENDERBUFFER, static_cast<GLsizei>(m_samples), kRgba8, static_cast<GLsizei>(width), static_cast<GLsizei>(height));
        glBindFramebuffer(GL_FRAMEBUFFER, m_multisampled);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, m_multisampledColor);
    }
    return attachDepthStencil(options);
}

void DrawingBuffer::release()
{
    const GLuint framebuffers[] { m_framebuffer, m_multisampled };
    const GLuint renderbuffers[] { m_multisampledColor, m_depth, m_stencil };
    if (m_framebuffer) {
        glDeleteFramebuffers(2, framebuffers);
        glDeleteRenderbuffers(3, renderbuffers);
        glDeleteTextures(1, &m_color);
    }
    m_framebuffer = m_multisampled = m_color = m_multisampledColor = m_depth = m_stencil = 0;
    m_samples = 0;
}

void DrawingBuffer::resolve()
{
    if (!m_samples)
        return;
    const bool scissored = glIsEnabled(GL_SCISSOR_TEST);
    if (scissored)
        glDisable(GL_SCISSOR_TEST);
    glBindFramebuffer(kReadFramebuffer, m_multisampled);
    glBindFramebuffer(kDrawFramebuffer, m_framebuffer);
    if (m_resolveApple) {
        m_resolveApple();
    } else {
        const GLint width = static_cast<GLint>(m_width), height = static_cast<GLint>(m_height);
        m_blit(0, 0, width, height, 0, 0, width, height, GL_COLOR_BUFFER_BIT, GL_NEAREST);
    }
    if (scissored)
        glEnable(GL_SCISSOR_TEST);
}

void DrawingBuffer::discard()
{
    if (!m_discard)
        return;
    const GLenum attachments[] { GL_DEPTH_ATTACHMENT, GL_STENCIL_ATTACHMENT, GL_COLOR_ATTACHMENT0 };
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer());
    m_discard(GL_FRAMEBUFFER, m_samples ? 3 : 2, attachments);
}

}
