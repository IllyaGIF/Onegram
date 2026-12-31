#include "image/live_surface.h"

#include "base/memory.h"
#include "base/utility.h"

namespace mh::image {

Ref<LiveSurface> LiveSurface::create(u32 width, u32 height, bool opaque)
{
    return Ref<LiveSurface>::adopt(constructAt<LiveSurface>(memory::allocate(Pool::Image, sizeof(LiveSurface)), width, height, opaque));
}

void LiveSurface::destroy(LiveSurface* surface)
{
    destroyAt(surface);
    memory::deallocate(Pool::Image, surface, sizeof(LiveSurface));
}

LiveSurface::LiveSurface(u32 width, u32 height, bool opaque)
    : m_width(width)
    , m_height(height)
    , m_opaque(opaque)
{
}

LiveSurface::~LiveSurface()
{
    if (m_layer)
        m_release(m_layer);
}

void LiveSurface::adoptLayer(void* layer, void (*release)(void*))
{
    m_layer = layer;
    m_release = release;
}

bool LiveSurface::place()
{
    u32 current = flags();
    for (;;) {
        const u32 next = kWanted | (current & kReady ? kReady | kComposited : 0);
        if (__atomic_compare_exchange_n(&m_flags, &current, next, false, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
            return next & kComposited;
    }
}

void LiveSurface::withdraw()
{
    __atomic_fetch_and(&m_flags, ~static_cast<u32>(kWanted | kComposited), __ATOMIC_ACQ_REL);
}

void LiveSurface::setReady(bool ready)
{
    if (ready)
        __atomic_fetch_or(&m_flags, static_cast<u32>(kReady), __ATOMIC_ACQ_REL);
    else
        __atomic_fetch_and(&m_flags, ~static_cast<u32>(kReady | kComposited), __ATOMIC_ACQ_REL);
}

bool LiveSurface::retire()
{
    u32 current = flags();
    while (!(current & kWanted)) {
        if (__atomic_compare_exchange_n(&m_flags, &current, 0, false, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
            return true;
    }
    return false;
}

void LiveSurface::setProducer(LiveSurfaceProducer* producer)
{
    platform::MutexLocker locker(m_mutex);
    m_producer = producer;
}

void LiveSurface::setAttached(bool attached)
{
    __atomic_store_n(&m_attached, attached, __ATOMIC_RELEASE);
    if (attached)
        refresh();
}

void LiveSurface::setBackdrop(u32 color)
{
    if (__atomic_exchange_n(&m_backdrop, color, __ATOMIC_ACQ_REL) != color && isAttached())
        refresh();
}

void LiveSurface::refresh()
{
    platform::MutexLocker locker(m_mutex);
    if (m_producer)
        m_producer->refresh();
}

}
