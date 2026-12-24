#pragma once

#include "base/compiler.h"
#include "net/event_loop.h"
#include "script/script_memory.h"
#include "script/script_profiler.h"

#include <quickjs.h>

namespace mh::platform {
class Collator;
class NumberFormatter;
class DateFormatter;
}

namespace mh::script {

class ScriptDocument;
struct BroadcastRegistration;
struct BroadcastDelivery;
struct WindowMessage;
struct WebStorageArea;

enum class ScriptClass : u8 {
    Node,
    BlobUrl,
    WindowProperties,
    WindowIndices,
    Count,
};

class ScriptRuntime {
public:
    ScriptRuntime();
    ~ScriptRuntime();

    ScriptRuntime(const ScriptRuntime&) = delete;
    ScriptRuntime& operator=(const ScriptRuntime&) = delete;

    bool initialize(const char* backingDirectory = nullptr, const char* profile = nullptr);
    const char* profile() const { return m_profile; }
    JSRuntime* raw() const { return m_runtime; }
    JSClassID classId(ScriptClass kind) const { return m_classes[static_cast<u32>(kind)]; }

    void beginTask(u32 budgetMilliseconds);
    void endTask();
    void runMicrotasks(net::EventLoop& loop);
    bool isRunning() const { return m_depth != 0; }
    bool isYielding() const { return m_yielding; }
    u32 taskSequence() const { return m_taskSequence; }
    u64 allocateOpaqueOrigin() { return ++m_nextOpaqueOrigin; }
    void enterTermination() { ++m_terminationNesting; }
    void leaveTermination() { --m_terminationNesting; }
    bool isTerminating() const { return m_terminationNesting != 0; }
    void extendDeadline(u64 milliseconds)
    {
        if (m_deadline)
            m_deadline += milliseconds;
    }
    void collectGarbage();
    bool reserveWorker()
    {
        if (m_workerCount >= 8)
            return false;
        ++m_workerCount;
        return true;
    }
    void releaseWorker() { --m_workerCount; }
    void maintainMemory();
    bool isMeasuringJob() const { return m_measuringJob && !m_yielding; }
    void recordFullLayout(u64 elapsed)
    {
        ++m_jobLayout.fullCount;
        m_jobLayout.fullTime += elapsed;
    }
    void recordRestyle(u64 elapsed)
    {
        ++m_jobLayout.restyleCount;
        m_jobLayout.restyleTime += elapsed;
    }
    u32 requestInterruption();
    void clearInterruption(u32 sequence);
    usize mappedBytes() const { return m_memory.mappedBytes(); }

    static constexpr usize kThreadStackSize = 4u << 20;
    static constexpr usize kStackLimit = 3u << 20;
    static constexpr u32 kTaskBudget = 0;

private:
    friend class ScriptDocument;
    struct SessionStorage {
        Vector<char> origin;
        WebStorageArea* area;
    };
    Vector<ScriptDocument*, Pool::Script> m_windowDocuments;
    Vector<WindowMessage*, Pool::Script> m_windowMessages;
    usize m_windowMessageBytes { 0 };
    net::EventLoop* m_windowMessageLoop { nullptr };
    Vector<SessionStorage, Pool::Script> m_sessionStorage;
    Vector<ScriptDocument*, Pool::Script> m_storageDocuments;
    Vector<BroadcastRegistration*, Pool::Script> m_broadcastChannels;
    Vector<BroadcastDelivery*, Pool::Script> m_broadcastQueue;
    struct CachedCollator {
        Vector<char> key;
        platform::Collator* collator;
    };
    Vector<CachedCollator, Pool::Script> m_collators;
    struct CachedNumberFormatter {
        Vector<char> key;
        platform::NumberFormatter* formatter;
    };
    Vector<CachedNumberFormatter, Pool::Script> m_numberFormatters;
    struct CachedDateFormatter {
        Vector<char> key;
        platform::DateFormatter* formatter;
    };
    Vector<CachedDateFormatter, Pool::Script> m_dateFormatters;
    usize m_broadcastBytes { 0 };
    u32 m_nextBroadcastId { 1 };
    net::EventLoop* m_broadcastLoop { nullptr };
    net::TimerId m_broadcastTimer;

    static int interruptHandler(JSRuntime* runtime, void* opaque);
    static void prepareCollection(JSRuntime* runtime, void* opaque);
    static void resumeMicrotasks(void* opaque);
    void drainMicrotasks();
    void beginInterruptibleTask(net::EventLoop& loop);
    bool interruptionRequested() const;
    void runCollection(bool reclaimMappings);

    JSContext* m_windowProxyContext { nullptr };
    JSValue m_windowProxyFactory { JS_UNDEFINED };
    ScriptDocument* m_proxyCaller { nullptr };
    JSRuntime* m_runtime { nullptr };
    const char* m_profile { nullptr };
#if defined(__APPLE__)
    u8 m_scriptCacheKey[32] {};
    bool m_hasScriptCacheKey { false };
#endif
    u32 m_workerCount { 0 };
    ScriptMemory m_memory;
    ScriptProfiler m_profiler;
    JSClassID m_classes[static_cast<u32>(ScriptClass::Count)] {};
    net::EventLoop* m_microtaskLoop { nullptr };
    net::TimerId m_microtaskTimer;
    net::EventLoop* m_frameLoop { nullptr };
    u64 m_nextFrameCheck { 0 };
    u64 m_frameTime { 0 };
    u32 m_frameCount { 0 };
    bool m_yielding { false };
    u64 m_deadline { 0 };
    u32 m_depth { 0 };
    u32 m_taskSequence { 0 };
    u32 m_terminationNesting { 0 };
    u64 m_nextOpaqueOrigin { 0 };
    u32 m_collectionCount { 0 };
    usize m_lastCollectionSize { 0 };
    u64 m_lastCollectionTime { 0 };
    u64 m_nextJitReport { 0 };
    struct JobLayout {
        u64 fullTime { 0 };
        u64 restyleTime { 0 };
        u32 fullCount { 0 };
        u32 restyleCount { 0 };
    };
    JobLayout m_jobLayout;
    bool m_measuringJob { false };
    bool m_groupingWrappers { false };
    u32 m_interruptionSequence { 0 };
    u32 m_requestedInterruption { 0 };
};

}
