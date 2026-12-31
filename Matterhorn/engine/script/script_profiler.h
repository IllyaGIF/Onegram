#pragma once

#include "base/hash_map.h"
#include "base/vector.h"

#include "js/js.h"

namespace mh::script {

class ScriptProfiler {
public:
    ScriptProfiler() = default;
    ScriptProfiler(const ScriptProfiler&) = delete;
    ScriptProfiler& operator=(const ScriptProfiler&) = delete;

    void beginTask(u64 now);
    void endTask() { m_active = false; }
    void sample(js::Runtime* runtime, u64 now);
    void resume(u64 now);
    void report(u32 navigation, u64 now);
    void flush(u32 navigation, u64 now);
    void clear();

    static constexpr u64 kSampleIntervalMicroseconds = 2000;
    static constexpr u64 kReportIntervalMicroseconds = 5000000;

private:
    struct Entry {
        char name[96];
        char location[160];
        u64 selfTime;
        u64 totalTime;
        u32 samples;
    };

    static constexpr u32 kStackDepth = 48;
    static constexpr u32 kEntryLimit = 4096;
    static constexpr u32 kReportedEntries = 8;

    Entry* entryFor(const js::StackFrame& frame);
    void reportRanking(u32 navigation, const char* kind, bool bySelfTime);

    HashMap<u64, Entry, DefaultHash<u64>, Pool::Script> m_entries;
    u64 m_lastSample { 0 };
    u64 m_windowStart { 0 };
    u64 m_sampledTime { 0 };
    u64 m_untrackedTime { 0 };
    u32 m_sampleCount { 0 };
    bool m_active { false };
};

}
