#include "memory_guard.h"

#include "platform/clock.h"
#include "platform/trace.h"

namespace mh::app {

namespace {

constexpr u64 kLowShare = 5;
constexpr u64 kTabsShare = 3;
constexpr u64 kMediaShare = 3;
constexpr u64 kMediaStartShare = 2;
constexpr u64 kMediaFullShare = 4;
constexpr u64 kCalmShare = 10;
constexpr u64 kLimitedDevice = 768ull << 20;
constexpr u64 kOwnShare = 2;
constexpr u64 kLargeOwnShare = 4;
constexpr u64 kCriticalShare = 8;
constexpr u64 kFallShare = 64;
constexpr u64 kPlayingFallShare = 128;
constexpr u64 kClosingShare = 16;
constexpr u64 kEmergencyShare = 32;
constexpr u64 kOwnReserveShare = 12;
constexpr u64 kWorthClosingShare = 5;
constexpr u64 kSmallestDevice = 384ull << 20;
constexpr usize kAddressReserve = 8u << 20;

}

MemoryGuard::MemoryGuard(MemoryGuardClient& client)
    : m_client(client)
{
}

MemoryGuard::~MemoryGuard()
{
    stop();
}

void MemoryGuard::start()
{
    if (m_thread.isRunning())
        return;
    m_stopping = false;
    platform::SystemMemory memory;
    m_needsReserve = platform::readSystemMemory(memory) && memory.total >= kSmallestDevice;
    if (!m_thread.start(&run, this, 64u << 10, "matterhorn.memory"))
        return;
    platform::setShortageHandler(&shortageReported, this);
    memory::setPressureHandler(&pressureReported, this);
    memory::setGrowthHandler(&growthReported, this);
}

void MemoryGuard::stop()
{
    if (!m_thread.isRunning())
        return;
    memory::setGrowthHandler(nullptr, nullptr);
    memory::setPressureHandler(nullptr, nullptr);
    platform::setShortageHandler(nullptr, nullptr);
    {
        platform::MutexLocker locker(m_mutex);
        m_stopping = true;
        m_wake.signal();
    }
    m_thread.join();
}

void MemoryGuard::setWatching(bool watching)
{
    platform::MutexLocker locker(m_mutex);
    m_watching = watching;
    m_wake.signal();
}

void MemoryGuard::systemWarned()
{
    platform::MutexLocker locker(m_mutex);
    m_warned = true;
    m_wake.signal();
}

void MemoryGuard::mediaChanged(bool starts)
{
    platform::MutexLocker locker(m_mutex);
    if (!starts) {
        --m_playing;
        return;
    }
    ++m_playing;
    m_mediaStarting = true;
    m_wake.signal();
}

void MemoryGuard::growthReported(void* self)
{
    auto& guard = *static_cast<MemoryGuard*>(self);
    platform::MutexLocker locker(guard.m_mutex);
    guard.m_grown = true;
    guard.m_wake.signal();
}

void MemoryGuard::pageReleased()
{
    platform::SystemMemory memory;
    const bool holdsReserve = platform::readSystemMemory(memory) && memory.total >= kSmallestDevice;
    platform::MutexLocker locker(m_mutex);
    m_exhausted = false;
    m_releasing = false;
    m_needsReserve = holdsReserve;
    m_wake.signal();
}

void MemoryGuard::shortageReported(void* self)
{
    auto& guard = *static_cast<MemoryGuard*>(self);
    platform::MutexLocker locker(guard.m_mutex);
    if (guard.m_releasing)
        return;
    guard.m_exhausted = true;
    guard.m_releasing = true;
    guard.m_wake.signal();
}

usize MemoryGuard::pressureReported(Pool, PressureLevel level, usize growth, void*)
{
    return level == PressureLevel::Critical && platform::reportShortage(growth) ? kAddressReserve : 0;
}

void MemoryGuard::run(void* self)
{
    static_cast<MemoryGuard*>(self)->watch();
}

void MemoryGuard::watch()
{
    m_mutex.lock();
    while (!m_stopping) {
        if (!m_warned && !m_exhausted && !m_needsReserve && !m_mediaStarting && !m_grown) {
            if (m_watching)
                m_wake.waitFor(m_mutex, platform::monotonicMilliseconds() - m_lastRelief < kAlertTime ? kAlertInterval : kCheckInterval);
            else
                m_wake.wait(m_mutex);
        }
        const bool warned = m_warned, exhausted = m_exhausted, watching = m_watching, starting = m_mediaStarting;
        m_mediaStarting = false;
        m_grown = false;
        m_warned = false;
        m_exhausted = false;
        const bool needsReserve = m_needsReserve;
        m_needsReserve = false;
        if (m_stopping)
            break;
        m_mutex.unlock();
        if (needsReserve && !exhausted)
            platform::holdAddressReserve(kAddressReserve);
        if (exhausted) {
            relieve(MemoryRelief::Page, false);
            relieve(MemoryRelief::Tabs, true);
        } else if (warned || watching || starting) {
            check(warned, starting);
        }
        m_mutex.lock();
    }
    m_mutex.unlock();
}

void MemoryGuard::check(bool warned, bool starting)
{
    platform::SystemMemory memory;
    if (!platform::readSystemMemory(memory))
        return;
    const u64 now = platform::monotonicMilliseconds();
    const u32 page = static_cast<u32>(MemoryRelief::Page);
    const bool playing = __atomic_load_n(&m_playing, __ATOMIC_RELAXED);
    const u64 low = memory.total / (playing ? kMediaShare : kLowShare);
    if (memory.available < low || (memory.total >= kLimitedDevice && memory.used > memory.total / kLargeOwnShare)) {
        if (now - m_lastOwn >= kOwnInterval) {
            m_own = platform::readOwnMemory();
            m_lastOwn = now;
        }
        memory.used = m_own > memory.used ? m_own : memory.used;
    }
    const bool overLimit = memory.total >= kLimitedDevice && memory.used > memory.total / kOwnShare;
    const Level current = memory.available < memory.total / kCriticalShare || overLimit ? Level::Critical : memory.available < low ? Level::Low : Level::Enough;
    if (current == Level::Enough && memory.available >= low + memory.total / kCalmShare) {
        m_steps = 0;
        m_relieved = false;
        m_pageClosed = false;
    }
    if (memory.available >= memory.total / kTabsShare + memory.total / kCalmShare) {
        m_tabsClosed = false;
    } else if (memory.available < memory.total / kTabsShare && !m_tabsClosed) {
        relieve(MemoryRelief::Tabs, true);
        m_tabsClosed = true;
    }
    if (current == Level::Enough && !warned && !(starting && memory.available < memory.total / kMediaStartShare))
        return;
    platform::trace::event("memory.level", platform::trace::navigation(), "level=%u warned=%u starting=%u steps=%u used_kib=%llu available_kib=%llu",
        static_cast<unsigned>(current), warned ? 1u : 0u, starting ? 1u : 0u, m_steps, static_cast<unsigned long long>(memory.used >> 10),
        static_cast<unsigned long long>(memory.available >> 10));
    const bool rested = now - m_lastRelief >= kRepeatInterval;
    const bool exhausting = memory.available < memory.total / kEmergencyShare
        || (overLimit && memory.used > memory.total / kOwnShare + memory.total / kOwnReserveShare);
    const bool settled = exhausting || now - m_lastRelief >= kSettleInterval;
    const bool falling = now - m_lastRelief >= kFallingInterval && memory.available + memory.total / (playing ? kPlayingFallShare : kFallShare) < m_reliefAvailable;
    const bool scarce = memory.available < memory.total / kClosingShare;
    if (warned || current == Level::Critical) {
        if (warned || !m_relieved || rested) {
            for (m_steps = 0; m_steps < page; ++m_steps)
                relieve(static_cast<MemoryRelief>(m_steps), true);
            m_relieved = true;
            m_pageClosed = false;
            m_reliefAvailable = memory.available;
        } else if (!m_pageClosed && (overLimit ? settled || falling : memory.used > memory.total / kWorthClosingShare && (falling || (settled && scarce)))) {
            relieve(MemoryRelief::Page, true);
            m_pageClosed = true;
        } else {
            m_reliefAvailable = memory.available > m_reliefAvailable ? memory.available : m_reliefAvailable;
            return;
        }
    } else if (starting && rested) {
        const bool complete = memory.available < memory.total / kMediaFullShare;
        relieve(MemoryRelief::Caches, complete);
        relieve(MemoryRelief::Media, complete);
        if (complete)
            relieve(MemoryRelief::Scripts, true);
    } else if (current == Level::Low && m_steps < page) {
        relieve(static_cast<MemoryRelief>(m_steps++), false);
    } else if (current == Level::Low && rested) {
        if (playing) {
            relieve(MemoryRelief::Caches, false);
            relieve(MemoryRelief::Media, false);
        }
        relieve(MemoryRelief::Scripts, false);
    } else {
        return;
    }
    m_lastRelief = now;
}

void MemoryGuard::relieve(MemoryRelief relief, bool complete)
{
    platform::trace::event("memory.relief", platform::trace::navigation(), "step=%u complete=%u", static_cast<unsigned>(relief), complete ? 1u : 0u);
    m_client.relieveMemory(relief, complete);
}

}
