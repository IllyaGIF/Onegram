#pragma once

#include "webgl/renderer.h"

namespace mh::webgl {

struct Task {
    enum class Kind : u8 { Commands, Create, Restore, Capture, Deliver, Refresh, Lose, Destroy };

    Kind kind { Kind::Commands };
    Vector<u32, Pool::Script> words;
    Vector<Payload, Pool::Script> payloads;
    u8* destination { nullptr };
    usize destinationSize { 0 };
    u32 width { 0 };
    u32 height { 0 };
    u32 frame { 0 };
    Ref<image::LiveSurface> surface;
};

class Channel final : private image::LiveSurfaceProducer {
public:
    static Ref<Channel> create(const DrawingBufferOptions& options);
    static void destroy(Channel* channel);

    explicit Channel(const DrawingBufferOptions& options);

    bool open(u32 width, u32 height);
    bool restore(u32 width, u32 height);
    void close();
    void submit(Task&& task);
    bool complete(Task&& task);
    Ref<image::LiveSurface> present(Task&& task, u32 width, u32 height);
    bool copyFrame(u32 serial, u32 width, u32 height, u32* output);
    bool isLost() const { return __atomic_load_n(&m_lost, __ATOMIC_ACQUIRE); }

    const Limits& limits() const { return m_limits; }
    u32 samples() const { return m_samples; }
    Result& result() { return m_result; }
    u32 lastFrame() const { return m_lastFrame; }

    AtomicRefCount refCount { 1 };

private:
    friend class Device;

    void refresh() override;

    const DrawingBufferOptions m_options;
    Ref<FrameStore> m_frames;
    Ref<image::LiveSurface> m_surface;
    Renderer* m_renderer { nullptr };
    Limits m_limits;
    Result m_result;
    u32 m_samples { 0 };
    u32 m_lastUse { 0 };
    usize m_queuedBytes { 0 };
    u32 m_submitted { 0 };
    u32 m_completed { 0 };
    u32 m_lastFrame { 0 };
    bool m_lost { true };
    bool m_closed { false };
};

void paceFrames();

}
