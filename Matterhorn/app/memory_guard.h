#pragma once

#include "base/memory.h"
#include "platform/system_memory.h"
#include "platform/thread.h"

namespace mh::app {

enum class MemoryRelief : u8 {
    Caches,
    Media,
    Tabs,
    Scripts,
    Page,
    Count,
};

class MemoryGuardClient {
public:
    virtual void relieveMemory(MemoryRelief relief, bool complete) = 0;

protected:
    ~MemoryGuardClient() = default;
};

class MemoryGuard {
public:
    explicit MemoryGuard(MemoryGuardClient& client);
    ~MemoryGuard();

    MemoryGuard(const MemoryGuard&) = delete;
    MemoryGuard& operator=(const MemoryGuard&) = delete;

    void start();
    void stop();
    void setWatching(bool watching);
    void systemWarned();
    void mediaChanged(bool starts);
    void pageReleased();

private:
    enum class Level : u8 {
        Enough,
        Low,
        Critical,
    };

    static constexpr u32 kCheckInterval = 1000;
    static constexpr u32 kAlertInterval = 250;
    static constexpr u32 kAlertTime = 5000;
    static constexpr u32 kRepeatInterval = 10000;
    static constexpr u32 kSettleInterval = 3000;
    static constexpr u32 kFallingInterval = 1000;
    static constexpr u32 kOwnInterval = 1000;

    static void run(void* self);
    static void shortageReported(void* self);
    static usize pressureReported(Pool pool, PressureLevel level, usize growth, void* self);
    void watch();
    static void growthReported(void* self);
    void check(bool warned, bool starting);
    void relieve(MemoryRelief relief, bool complete);

    MemoryGuardClient& m_client;
    platform::Thread m_thread;
    platform::Mutex m_mutex;
    platform::ConditionVariable m_wake;
    u32 m_steps { 0 };
    u64 m_lastRelief { 0 };
    u64 m_reliefAvailable { 0 };
    u64 m_own { 0 };
    u64 m_lastOwn { 0 };
    u32 m_playing { 0 };
    bool m_relieved { false };
    bool m_pageClosed { false };
    bool m_tabsClosed { false };
    bool m_watching { true };
    bool m_warned { false };
    bool m_mediaStarting { false };
    bool m_grown { false };
    bool m_needsReserve { false };
    bool m_exhausted { false };
    bool m_releasing { false };
    bool m_stopping { false };
};

}
