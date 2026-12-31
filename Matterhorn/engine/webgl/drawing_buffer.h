#pragma once

#include "base/ref.h"
#include "base/vector.h"
#include "platform/thread.h"
#include "webgl/display.h"
#include "webgl/gl.h"

namespace mh::webgl {

inline constexpr i32 kMaximumSamples = 4;

struct DrawingBufferOptions {
    bool alpha { true };
    bool depth { true };
    bool stencil { false };
    bool antialias { true };
    bool premultipliedAlpha { true };
    bool preserveDrawingBuffer { false };
};

class FrameStore {
public:
    static Ref<FrameStore> create();
    static void destroy(FrameStore* store);

    void publish(u32 serial, u32 width, u32 height, Vector<u32, Pool::Raster>&& pixels);
    void announce(u32 serial, u32 width, u32 height);
    void deliver(u32 width, u32 height, Vector<u32, Pool::Raster>&& pixels);
    void close();
    void setInterrupted(bool interrupted);
    template <class Fetch> bool copy(u32 serial, u32 width, u32 height, u32* output, Fetch fetch)
    {
        platform::MutexLocker locker(m_mutex);
        while (!m_closed && !m_interrupted && (static_cast<i32>(m_serial - serial) < 0 || m_awaitsPixels)) {
            if (m_awaitsPixels && !m_requested && static_cast<i32>(m_serial - serial) >= 0) {
                m_requested = true;
                m_mutex.unlock();
                fetch();
                m_mutex.lock();
                continue;
            }
            m_arrived.wait(m_mutex);
        }
        return copyPixels(width, height, output);
    }

    AtomicRefCount refCount { 1 };

private:
    bool copyPixels(u32 width, u32 height, u32* output) const;
    void store(u32 width, u32 height, Vector<u32, Pool::Raster>&& pixels, bool awaitsPixels);

    platform::Mutex m_mutex;
    platform::ConditionVariable m_arrived;
    Vector<u32, Pool::Raster> m_pixels;
    u32 m_width { 0 };
    u32 m_height { 0 };
    u32 m_serial { 0 };
    bool m_closed { false };
    bool m_interrupted { false };
    bool m_awaitsPixels { false };
    bool m_requested { false };
};

class DrawingBuffer {
public:
    bool allocate(Display& display, const DrawingBufferOptions& options, u32 width, u32 height, i32 maximumSamples);
    void release();

    u32 width() const { return m_width; }
    u32 height() const { return m_height; }
    u32 samples() const { return m_samples; }
    GLuint framebuffer() const { return m_samples ? m_multisampled : m_framebuffer; }
    GLuint resolvedFramebuffer() const { return m_framebuffer; }
    GLuint colorTexture() const { return m_color; }
    void resolve();
    void discard();
    usize bytes() const { return m_framebuffer ? bytesFor(m_width, m_height, m_samples) : 0; }
    static usize bytesFor(u32 width, u32 height, u32 samples) { return static_cast<usize>(width) * height * (8 + 8 * samples); }

private:
    using StorageMultisample = void (*)(GLenum, GLsizei, GLenum, GLsizei, GLsizei);
    using ResolveApple = void (*)();
    using Blit = void (*)(GLint, GLint, GLint, GLint, GLint, GLint, GLint, GLint, GLbitfield, GLenum);
    using Discard = void (*)(GLenum, GLsizei, const GLenum*);

    void findProcedures(Display& display);
    bool attachDepthStencil(const DrawingBufferOptions& options);

    GLuint m_framebuffer { 0 };
    GLuint m_multisampled { 0 };
    GLuint m_color { 0 };
    GLuint m_multisampledColor { 0 };
    GLuint m_depth { 0 };
    GLuint m_stencil { 0 };
    u32 m_width { 0 };
    u32 m_height { 0 };
    u32 m_samples { 0 };
    StorageMultisample m_storage { nullptr };
    ResolveApple m_resolveApple { nullptr };
    Blit m_blit { nullptr };
    Discard m_discard { nullptr };
};

}
