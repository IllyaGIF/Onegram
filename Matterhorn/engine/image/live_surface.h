#pragma once

#include "base/ref.h"
#include "platform/thread.h"

namespace mh::image {

class LiveSurfaceProducer {
public:
    virtual void refresh() = 0;

protected:
    ~LiveSurfaceProducer() = default;
};

class LiveSurface {
public:
    static Ref<LiveSurface> create(u32 width, u32 height, bool opaque);
    static void destroy(LiveSurface* surface);

    LiveSurface(u32 width, u32 height, bool opaque);
    ~LiveSurface();

    LiveSurface(const LiveSurface&) = delete;
    LiveSurface& operator=(const LiveSurface&) = delete;

    u32 width() const { return m_width; }
    u32 height() const { return m_height; }
    bool isOpaque() const { return m_opaque; }

    void* layer() const { return m_layer; }
    void adoptLayer(void* layer, void (*release)(void*));

    bool isWanted() const { return flags() & kWanted; }
    bool isReady() const { return flags() & kReady; }
    bool isAttached() const { return __atomic_load_n(&m_attached, __ATOMIC_ACQUIRE); }
    bool isComposited() const { return flags() & kComposited; }
    bool place();
    void withdraw();
    void setReady(bool ready);
    bool retire();
    void setProducer(LiveSurfaceProducer* producer);
    void setAttached(bool attached);
    u32 backdrop() const { return __atomic_load_n(&m_backdrop, __ATOMIC_ACQUIRE); }
    void setBackdrop(u32 color);

    AtomicRefCount refCount { 1 };
    u32 serial { 0 };

private:
    enum Flag : u32 { kWanted = 1, kReady = 2, kComposited = 4 };

    void refresh();
    u32 flags() const { return __atomic_load_n(&m_flags, __ATOMIC_ACQUIRE); }

    const u32 m_width;
    const u32 m_height;
    const bool m_opaque;
    u32 m_flags { 0 };
    bool m_attached { false };
    u32 m_backdrop { 0 };
    platform::Mutex m_mutex;
    LiveSurfaceProducer* m_producer { nullptr };
    void* m_layer { nullptr };
    void (*m_release)(void*) { nullptr };
};

}
