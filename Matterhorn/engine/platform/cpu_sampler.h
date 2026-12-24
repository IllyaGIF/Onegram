#pragma once

#include "platform/thread.h"

#if defined(__APPLE__) && (defined(__arm__) || defined(__arm64__))
#define MH_HAS_CPU_SAMPLER 1
#else
#define MH_HAS_CPU_SAMPLER 0
#endif

#if MH_HAS_CPU_SAMPLER

namespace mh::platform {

class CpuSampler {
public:
    CpuSampler() = default;
    ~CpuSampler() { stop(); }

    CpuSampler(const CpuSampler&) = delete;
    CpuSampler& operator=(const CpuSampler&) = delete;

    void startForCurrentThread();
    void stop();

private:
    static void run(void* self);
    void sample();

    static constexpr u32 kIntervalMilliseconds = 10;
    static constexpr usize kThreadStackSize = 64 * 1024;

    Mutex m_mutex;
    ConditionVariable m_wake;
    Thread m_thread;
    bool m_stopping { false };
    u32 m_target { 0 };
    uptr m_stackLow { 0 };
    uptr m_stackHigh { 0 };
    uptr m_textStart { 0 };
    uptr m_textEnd { 0 };
    uptr m_linkedTextStart { 0 };
    char m_line[600] {};
    usize m_lineLength { 0 };
};

}

#endif
