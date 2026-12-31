#include "script/script_profiler.h"

#include "platform/trace.h"

#include <stdlib.h>
#include <string.h>

namespace mh::script {

void ScriptProfiler::beginTask(u64 now)
{
    static const bool requested = getenv("MH_JSPROFILE") != nullptr;
    if (!requested)
        return;
    m_active = true;
    m_lastSample = now;
    if (!m_windowStart)
        m_windowStart = now;
}

void ScriptProfiler::resume(u64 now)
{
    if (m_active)
        m_lastSample = now;
}

ScriptProfiler::Entry* ScriptProfiler::entryFor(const js::StackFrame& frame)
{
    if (Entry* existing = m_entries.find(frame.identity))
        return existing;
    if (m_entries.size() >= kEntryLimit)
        return nullptr;
    Entry entry {};
    memcpy(entry.name, frame.function, sizeof(entry.name));
    memcpy(entry.location, frame.location, sizeof(entry.location));
    return m_entries.add(frame.identity, entry).value;
}

void ScriptProfiler::sample(js::Runtime* runtime, u64 now)
{
    if (!m_active || now - m_lastSample < kSampleIntervalMicroseconds)
        return;
    const u64 elapsed = now - m_lastSample;
    m_lastSample = now;
    m_sampledTime += elapsed;
    ++m_sampleCount;
    js::StackFrame stack[kStackDepth];
    const int depth = js::captureStack(runtime, stack, kStackDepth);
    if (depth <= 0) {
        m_untrackedTime += elapsed;
        return;
    }
    for (int index = 0; index < depth; ++index) {
        bool repeated = false;
        for (int previous = 0; previous < index && !repeated; ++previous)
            repeated = stack[previous].identity == stack[index].identity;
        if (repeated)
            continue;
        Entry* entry = entryFor(stack[index]);
        if (!entry) {
            if (index == 0)
                m_untrackedTime += elapsed;
            continue;
        }
        entry->totalTime += elapsed;
        if (index == 0) {
            entry->selfTime += elapsed;
            ++entry->samples;
        }
    }
}

void ScriptProfiler::reportRanking(u32 navigation, const char* kind, bool bySelfTime)
{
    auto timeOf = [bySelfTime](const Entry& entry) { return bySelfTime ? entry.selfTime : entry.totalTime; };
    const Entry* ranked[kReportedEntries] {};
    u32 count = 0;
    m_entries.forEach([&](const u64&, const Entry& entry) {
        const u64 time = timeOf(entry);
        if (!time)
            return;
        u32 position = count;
        if (count < kReportedEntries)
            ++count;
        else if (time <= timeOf(*ranked[count - 1]))
            return;
        else
            position = count - 1;
        while (position > 0 && timeOf(*ranked[position - 1]) < time) {
            ranked[position] = ranked[position - 1];
            --position;
        }
        ranked[position] = &entry;
    });
    for (u32 index = 0; index < count; ++index) {
        const char* name = ranked[index]->name;
        const char* location = ranked[index]->location;
        const char* lastSlash = strrchr(location, '/');
        const u64 time = timeOf(*ranked[index]);
        platform::trace::event(kind, navigation, "rank=%u ms=%.1f share=%.1f samples=%u fn=%s at=%s",
            index + 1, time / 1000.0, m_sampledTime ? time * 100.0 / m_sampledTime : 0.0, ranked[index]->samples,
            name[0] ? name : "(anonymous)", lastSlash ? lastSlash + 1 : location);
    }
}

void ScriptProfiler::report(u32 navigation, u64 now)
{
    if (m_windowStart && now - m_windowStart >= kReportIntervalMicroseconds)
        flush(navigation, now);
}

void ScriptProfiler::flush(u32 navigation, u64 now)
{
    if (m_sampleCount) {
        platform::trace::event("js.profile", navigation,
            "window_ms=%.1f sampled_ms=%.1f samples=%u functions=%u untracked_ms=%.1f",
            (now - m_windowStart) / 1000.0, m_sampledTime / 1000.0, m_sampleCount, m_entries.size(), m_untrackedTime / 1000.0);
        reportRanking(navigation, "js.profile.self", true);
        reportRanking(navigation, "js.profile.total", false);
    }
    clear();
    m_windowStart = now;
}

void ScriptProfiler::clear()
{
    m_entries.clear();
    m_sampledTime = 0;
    m_untrackedTime = 0;
    m_sampleCount = 0;
}

}
